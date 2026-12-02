--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local ResourceRules =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ResourceRules"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local EconomyManager = require(script.Parent:WaitForChild("EconomyManager"))

local FurnitureManager = {}

local furnitureDistance = 12
local FURNITURE_REQUEST_INTERVAL = 0.25
local lastFurnitureRequestAt: { [number]: number } = {}

function FurnitureManager.init()
    RemoteEvents.InteractFurniture.OnServerInvoke = function(
        player: Player,
        furnitureType: any,
        furniturePrompt: any
    )
        return FurnitureManager.handleFurnitureInteraction(player, furnitureType, furniturePrompt)
    end
end

-- Get furniture interaction based on proximity and position
function FurnitureManager.handleFurnitureInteraction(
    player: Player,
    furnitureType: any,
    furniturePrompt: any
): (boolean, string)
    if typeof(furnitureType) ~= "string" then
        return false, "Invalid furniture type"
    end
    if typeof(furniturePrompt) ~= "Instance" or not furniturePrompt:IsA("ProximityPrompt") then
        return false, "Invalid furniture prompt"
    end

    local furnitureDef = Constants.FURNITURE[furnitureType]
    if not furnitureDef then
        return false, "Invalid furniture type"
    end

    local session = DataStoreManager.getSession(player)
    if not session then
        return false, "Player session not found"
    end

    local nowClock = os.clock()
    local lastRequestAt = lastFurnitureRequestAt[player.UserId]
    if lastRequestAt and nowClock - lastRequestAt < FURNITURE_REQUEST_INTERVAL then
        return false, "Furniture request rate limited"
    end
    lastFurnitureRequestAt[player.UserId] = nowClock

    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return false, "Habitat not found"
    end

    local playerCharacter = player.Character
    if not playerCharacter then
        return false, "No character"
    end

    local playerRoot = playerCharacter:FindFirstChild("HumanoidRootPart")
    if not playerRoot then
        return false, "No character root"
    end

    -- Get the furniture instance
    local furnitureFolder = habitat:FindFirstChild("Furniture")
    if not furnitureFolder then
        return false, "Furniture folder not found"
    end

    local furniturePart = furniturePrompt.Parent
    if
        not furniturePart
        or not furniturePart:IsA("BasePart")
        or not furniturePrompt:IsDescendantOf(furnitureFolder)
        or furniturePrompt:GetAttribute("FurnitureType") ~= furnitureType
        or furniturePart:GetAttribute("FurnitureType") ~= furnitureType
    then
        return false, "Furniture not found"
    end

    -- Calculate distance
    local distance = playerRoot.Position:Distance(furniturePart.Position)
    if distance > furnitureDistance then
        return false, "Too far to interact"
    end

    -- Check if the furniture is in the player's habitat
    if not furniturePart:IsDescendantOf(habitat) then
        return false, "Furniture not in your habitat"
    end

    -- Get furniture name safely
    local furnitureName = furnitureDef.name

    local interactionReward = furnitureDef.interactionReward
    if interactionReward then
        local currentTimestamp = os.time()
        local granted, rewardError = ResourceRules.tryGrantReward(
            session.furnitureCooldowns,
            furnitureType,
            currentTimestamp,
            currentTimestamp + interactionReward.cooldownSeconds,
            function()
                return EconomyManager.addBells(player, interactionReward.bells)
            end
        )
        if not granted and rewardError ~= "Node on cooldown" then
            return false, rewardError or "Furniture reward failed"
        end
        if granted then
            RemoteEvents.Notification:FireClient(
                player,
                "Furniture reward: +" .. tostring(interactionReward.bells) .. " Bells!"
            )
        end
    end

    RemoteEvents.FurnitureInteractionEffect:FireClient(player, furnitureType, playerRoot.Position)

    return true, "Interacted with " .. furnitureName
end

function FurnitureManager.removePlayer(player: Player)
    lastFurnitureRequestAt[player.UserId] = nil
end

return FurnitureManager
