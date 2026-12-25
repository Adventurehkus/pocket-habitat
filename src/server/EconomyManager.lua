--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local EconomyRules = require(Shared:WaitForChild("EconomyRules"))
local FurnitureRules = require(Shared:WaitForChild("FurnitureRules"))
local HabitatRules = require(Shared:WaitForChild("HabitatRules"))
local PathStyleRules = require(Shared:WaitForChild("PathStyleRules"))
local QuestRules = require(Shared:WaitForChild("QuestRules"))
local QuestManager = require(script.Parent:WaitForChild("QuestManager"))
local RemoteEvents = require(Shared:WaitForChild("RemoteEvents"))
local CharacterSpawnData = require(Shared:WaitForChild("CharacterSpawnData"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))

local EconomyManager = {}

function EconomyManager.addBells(player: Player, amount: number): boolean
    local data = DataStoreManager.getSession(player)
    if not data or amount <= 0 then
        return false
    end
    data.bells += amount
    RemoteEvents.SyncData:FireClient(player, data)
    return true
end

function EconomyManager.spendBells(player: Player, amount: number): boolean
    local data = DataStoreManager.getSession(player)
    if not data or amount <= 0 then
        return false
    end
    if data.bells < amount then
        return false
    end
    data.bells -= amount
    RemoteEvents.SyncData:FireClient(player, data)
    return true
end

function EconomyManager.addItem(
    player: Player,
    itemId: string,
    amount: number,
    shouldSync: boolean?
): boolean
    local data = DataStoreManager.getSession(player)
    if not data or amount <= 0 then
        return false
    end

    local canAdd, validationError =
        EconomyRules.canAddItem(data.inventory, data.upgrades, itemId, amount)
    if not canAdd then
        if validationError == "Inventory full" then
            RemoteEvents.Notification:FireClient(player, "Inventory full!")
        end
        return false
    end

    local currentQty = data.inventory[itemId] or 0
    data.inventory[itemId] = currentQty + amount
    if shouldSync ~= false then
        RemoteEvents.SyncData:FireClient(player, data)
    end
    return true
end

function EconomyManager.removeItem(player: Player, itemId: string, amount: number): boolean
    local data = DataStoreManager.getSession(player)
    if not data or amount <= 0 then
        return false
    end

    local currentQty = data.inventory[itemId] or 0
    if currentQty < amount then
        return false
    end

    data.inventory[itemId] = currentQty - amount
    if data.inventory[itemId] <= 0 then
        data.inventory[itemId] = nil
    end

    RemoteEvents.SyncData:FireClient(player, data)
    return true
end

function EconomyManager.purchaseUpgrade(player: Player, upgradeId: any): (boolean, string)
    local data = DataStoreManager.getSession(player)
    if not data then
        return false, "No session"
    end

    -- Defense in depth: reject non-string upgradeId before any player-data access,
    -- so a RemoteFunction exploit or buggy caller cannot mutate data.upgrades with
    -- a non-string key before centralized validation runs.
    if typeof(upgradeId) ~= "string" then
        return false, "Invalid upgrade ID type"
    end

    local currentLevel = data.upgrades[upgradeId] or 1

    -- Use centralized validation from EconomyRules
    local validator = require(Shared:WaitForChild("EconomyRules"))
    local isPurchaseValid, validationError =
        validator.isUpgradePurchaseValid(upgradeId, currentLevel, data.upgrades)
    if not isPurchaseValid then
        return false, validationError or "Invalid purchase"
    end

    local def = Constants.UPGRADES[upgradeId]

    local cost = math.floor(def.baseCost * (def.costMultiplier ^ (currentLevel - 1)))
    if data.bells < cost then
        return false, "Not enough Bells"
    end

    local nextLevel = currentLevel + 1
    local updatedQuestProgress = table.clone(data.questProgress)
    local previousUpgradeProgress = QuestRules.getProgress(
        updatedQuestProgress,
        "upgrade",
        upgradeId
    ) or 0
    if not QuestRules.setProgress(updatedQuestProgress, "upgrade", upgradeId, nextLevel) then
        return false, "Unable to record upgrade progress"
    end

    local newPlotIndex: number? = nil
    local newPlotData: any? = nil
    if upgradeId == "plot_expansion" then
        local currentPlotCount = HabitatRules.getPlotCount(data.upgrades)
        if not currentPlotCount or #data.plots ~= currentPlotCount then
            return false, "Habitat plot data is unavailable"
        end

        local habitat = HabitatManager.getHabitat(player)
        if not habitat then
            return false, "Player habitat not found"
        end
        newPlotIndex = currentPlotCount + 1
        newPlotData = data.lockedPlots[newPlotIndex]
            or { seedId = nil, plantedTime = 0, waterCount = 0, stage = 0 }
        newPlotData = table.clone(newPlotData)
        if not WorldBuilder.addGardenPlot(habitat, newPlotIndex, newPlotData) then
            return false, "Unable to expand habitat"
        end

        -- Add decorative tiles for the plot expansion upgrade
        local tileCount = 1 + math.floor((nextLevel - 1) * 1.5)
        WorldBuilder.addDecorativeTiles(habitat, tileCount)
        data.decorativeTileCount = math.max(data.decorativeTileCount or 0, tileCount)
    elseif upgradeId == "decorative_tile" then
        local habitat = HabitatManager.getHabitat(player)
        if not habitat then
            return false, "Player habitat not found"
        end
        WorldBuilder.addDecorativeTiles(habitat, nextLevel)
        data.decorativeTileCount = math.max(data.decorativeTileCount or 0, nextLevel)
    elseif upgradeId == "path_style" then
        -- Validate path style upgrade level against PathStyleRules
        local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(nextLevel)
        if not isValid then
            return false, errorMessage or "Invalid path style level"
        end

        local habitat = HabitatManager.getHabitat(player)
        if not habitat then
            return false, "Player habitat not found"
        end
        if not WorldBuilder.applyPathStyle(habitat, nextLevel) then
            return false, "Unable to update habitat paths"
        end
    end

    data.bells -= cost
    data.upgrades[upgradeId] = nextLevel
    data.questProgress = updatedQuestProgress

    if newPlotIndex then
        data.plots[newPlotIndex] = newPlotData
        data.lockedPlots[newPlotIndex] = nil
    end

    -- Fire visual effect
    RemoteEvents.UpgradeEffect:FireClient(player, upgradeId, nextLevel)

    -- Send upgrade progress notification for quests
    data.qmQuestProgressCache = nil
    QuestManager.notifyProgress(player, "upgrade", upgradeId, previousUpgradeProgress)

    RemoteEvents.SyncData:FireClient(player, data)
    RemoteEvents.Notification:FireClient(
        player,
        "Upgraded " .. def.name .. " to Level " .. tostring(nextLevel) .. "!"
    )
    return true, "Success"
end

function EconomyManager.purchaseFurniture(player: Player, furnitureId: string): (boolean, string)
    local data = DataStoreManager.getSession(player)
    if not data then
        return false, "No session"
    end

    -- Validate furniture purchase using centralized FurnitureRules validation
    local isValid, errorMessage = FurnitureRules.isPurchaseValid(player, furnitureId, data.bells)
    if not isValid then
        return false, errorMessage or "Invalid furniture purchase"
    end

    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return false, "Player habitat not found"
    end

    -- Validate furniture definition exists
    local furnitureDef = Constants.FURNITURE[furnitureId]
    if not furnitureDef then
        return false, "Invalid furniture ID"
    end

    -- Track saved placements per furniture type and offset each new instance
    -- so repeated purchases do not stack at the same fixed position.
    data.furniture = data.furniture or {}
    local furnitureList = data.furniture[furnitureId]
    if not furnitureList then
        furnitureList = {}
        data.furniture[furnitureId] = furnitureList
    end
    local instanceIndex = #furnitureList + 1
    local pos = Vector3.new(0, 0, 10) + Vector3.new((instanceIndex - 1) * 6, 0, 0)

    -- Validate furniture placement within habitat bounds (server-authoritative)
    if not FurnitureRules.isPlacingWithinBounds(pos) then
        return false, "Furniture placement outside habitat bounds"
    end

    if not WorldBuilder.addFurniture(habitat, furnitureId, pos) then
        return false, "Unable to place furniture"
    end

    table.insert(savedPositions, CharacterSpawnData.encodeVector3(pos))

    data.bells -= furnitureDef.cost
    if not QuestManager.checkAndNotifyProgress(player, "furniture", furnitureId) then
        warn("Failed to record furniture quest progress for user " .. tostring(player.UserId))
    end
    RemoteEvents.SyncData:FireClient(player, data)
    RemoteEvents.Notification:FireClient(player, "Purchased " .. furnitureDef.name .. "!")
    return true, "Success"
end

function EconomyManager.init()
    RemoteEvents.PurchaseUpgrade.OnServerInvoke = EconomyManager.purchaseUpgrade
    RemoteEvents.PurchaseFurniture.OnServerInvoke = EconomyManager.purchaseFurniture
end

return EconomyManager
