--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Constants = require(Shared:WaitForChild("Constants"))
local PlantRules = require(Shared:WaitForChild("PlantRules"))
local QuestManager = require(script.Parent:WaitForChild("QuestManager"))
local RemoteEvents = require(Shared:WaitForChild("RemoteEvents"))

local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local EconomyManager = require(script.Parent:WaitForChild("EconomyManager"))
local CreatureManager = require(script.Parent:WaitForChild("CreatureManager"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))

local PlantManager = {}

local PLANT_REQUEST_INTERVAL = 0.25
local lastPlantRequestAt: { [number]: number } = {}
local maturityGenerations: { [Player]: { [number]: number } } = {}
local maturityCancelledPlayers: { [Player]: boolean } = {}
local nextMaturityGeneration = 0

-- These positions mirror WorldBuilder's initial garden plot positions.
-- Keep this declaration above the handler so every reference resolves to
-- this local table rather than an undeclared global.
local PLOT_POSITIONS: { [number]: Vector3 } = {
    [1] = Vector3.new(4, 0.2, 4),
    [2] = Vector3.new(-4, 0.2, 4),
    [3] = Vector3.new(4, 0.2, -4),
    [4] = Vector3.new(-4, 0.2, -4),
}

local function getPlotPosition(plotIndex: number): Vector3
    return PLOT_POSITIONS[plotIndex] or Vector3.new(0, 0.2, 0)
end

local function batchPlantSeedsImpl(
    player: Player,
    data: any,
    seedId: string,
    plotIndices: { number },
    habitat: Folder
)
    local results = {}
    local plantCount = 0

    local plantDef = PlantRules.getPlantDef(seedId)
    if not plantDef then
        for _, plotIndex in pairs(plotIndices) do
            results[plotIndex] = { false, 0 }
        end
        return results, "Seed not available"
    end

    -- Remove seeds
    local removeSuccess = EconomyManager.removeItem(player, seedId, #plotIndices)
    if not removeSuccess then
        for _, plotIndex in pairs(plotIndices) do
            results[plotIndex] = { false, 0 }
        end
        return results, "Inventory check failed"
    end

    -- Plant per plot
    local plotIndicesCopy = table.clone(plotIndices)
    for plotIndex, plot in pairs(data.plots) do
        if #plotIndicesCopy > 0 then
            local index = table.remove(plotIndicesCopy, 1)
            if not index then
                break
            end

            if index == plotIndex and plot.seedId == nil then
                plot.seedId = seedId
                plot.plantedTime = os.time()
                plot.waterCount = 0
                plot.stage = 1

                if habitat then
                    WorldBuilder.updatePlotVisual(habitat, plot, plotIndex)
                end

                scheduleMaturity(player, data, plot, plotIndex, habitat)

                if not QuestManager.checkAndNotifyProgress(player, "plant", seedId) then
                    warn(
                        "Failed to record planting quest progress for user "
                            .. tostring(player.UserId)
                    )
                end

                CreatureManager.checkDiscoveries(player)
                plantCount = plantCount + 1

                results[plotIndex] = { true, 1 }
            else
                results[plotIndex] = { false, 0 }
            end
        end
    end

    -- Notify player
    if plantCount > 0 then
        local message = "Planted " .. plantCount .. " " .. plantDef.name .. "!"
        RemoteEvents.SyncData:FireClient(player, data)
        RemoteEvents.Notification:FireClient(player, message)
    end

    return results, nil
end

local function syncAndNotify(player: Player, data: any, message: string)
    RemoteEvents.SyncData:FireClient(player, data)
    RemoteEvents.Notification:FireClient(player, message)
end

local function cancelMaturity(player: Player, plotIndex: number)
    local generations = maturityGenerations[player]
    if generations then
        generations[plotIndex] = nil
    end
end

local function scheduleMaturity(
    player: Player,
    data: any,
    plot: any,
    plotIndex: number,
    habitat: Folder?
)
    if
        maturityCancelledPlayers[player]
        or not habitat
        or type(plot) ~= "table"
        or type(plot.seedId) ~= "string"
        or type(plot.plantedTime) ~= "number"
        or plot.plantedTime ~= plot.plantedTime
        or plot.plantedTime < 0
        or plot.plantedTime == math.huge
        or type(plot.waterCount) ~= "number"
        or plot.waterCount % 1 ~= 0
        or plot.waterCount < 0
    then
        return
    end

    local plantDef = PlantRules.getPlantDef(plot.seedId)
    if not plantDef then
        return
    end

    local seedId = plot.seedId
    local plantedTime = plot.plantedTime
    nextMaturityGeneration += 1
    local generation = nextMaturityGeneration
    local generations = maturityGenerations[player]
    if not generations then
        generations = {}
        maturityGenerations[player] = generations
    end
    generations[plotIndex] = generation

    task.delay(math.max(0, plantedTime + plantDef.growthTime - os.time()), function()
        if
            not player.Parent
            or maturityCancelledPlayers[player]
            or DataStoreManager.getSession(player) ~= data
            or not habitat.Parent
            or HabitatManager.getHabitat(player) ~= habitat
            or maturityGenerations[player] ~= generations
            or generations[plotIndex] ~= generation
            or plot.seedId ~= seedId
            or plot.plantedTime ~= plantedTime
            or not PlantRules.isMature(plot, os.time())
        then
            return
        end

        if plot.stage ~= 2 then
            plot.stage = 2
            WorldBuilder.updatePlotVisual(habitat, plot, plotIndex)

            -- Celebrate plant maturity with visual effects
            local plotPosition = plotInstance and plotInstance.Position
                or getPlotPosition(plotIndex)
            RemoteEvents.PlantMatureEffect:FireClient(player, plotPosition, plantDef.name)

            syncAndNotify(player, data, "Your " .. plantDef.name .. " is ready to harvest!")
        end
    end)
end

local function plantSeed(player: Player, data: any, plan: any): (boolean, string)
    local seedId = plan.seedId
    if type(seedId) ~= "string" or not plan.plantDef then
        return false, "Invalid seed type"
    end

    if not EconomyManager.removeItem(player, seedId, 1) then
        return false, "Failed to remove seed"
    end

    local plot = plan.plot
    plot.seedId = seedId
    plot.plantedTime = os.time()
    plot.waterCount = 0
    plot.stage = 1

    if plan.habitat then
        WorldBuilder.updatePlotVisual(plan.habitat, plot, plan.plotIndex)
    end
    scheduleMaturity(player, data, plot, plan.plotIndex, plan.habitat)

    if not QuestManager.checkAndNotifyProgress(player, "plant", seedId) then
        warn("Failed to record planting quest progress for user " .. tostring(player.UserId))
    end

    CreatureManager.checkDiscoveries(player)

    -- Use actual plot Instance position for effects
    local plotPosition = plan.plotInstance and plan.plotInstance.Position
        or getPlotPosition(plan.plotIndex)
    RemoteEvents.PlantEffect:FireClient(player, plotPosition, seedId)

    local message = if plan.automatic then "Planted seed automatically!" else "Planted seed!"
    syncAndNotify(player, data, message)

    if plan.automatic then
        return true, "Planted automatically"
    end
    return true, "Success"
end

local function waterPlant(player: Player, data: any, plan: any): (boolean, string)
    local plantDef = plan.plantDef
    if not plantDef then
        return false, "Invalid plant"
    end

    local dewdropCost = plan.dewdropCost
    if type(dewdropCost) ~= "number" or dewdropCost < 0 or dewdropCost % 1 ~= 0 then
        return false, "Invalid watering cost"
    end

    if
        dewdropCost > 0
        and not EconomyManager.removeItem(player, Constants.RESOURCES.DEWDROP, dewdropCost)
    then
        return false, "Failed to use dewdrop"
    end

    local plot = plan.plot
    plot.waterCount += 1

    if PlantRules.isMature(plot, os.time()) then
        plot.stage = 2
    end

    if plan.habitat then
        WorldBuilder.updatePlotVisual(plan.habitat, plot, plan.plotIndex)
    end

    if not QuestManager.checkAndNotifyProgress(player, "water", nil) then
        warn("Failed to record watering quest progress for user " .. tostring(player.UserId))
    end

    CreatureManager.checkDiscoveries(player)

    -- Use actual plot Instance position for effects
    local plotPosition = plan.plotInstance and plan.plotInstance.Position
        or getPlotPosition(plan.plotIndex)
    RemoteEvents.WaterEffect:FireClient(player, plotPosition, plot.waterCount, plantDef.waterNeeded)

    local message = if plot.stage == 2
        then "Watered plant! Ready to harvest!"
        elseif dewdropCost == 0 then "Watered plant without using a dewdrop!"
        else "Watered plant!"
    syncAndNotify(player, data, message)
    return true, "Success"
end

local function harvestPlant(player: Player, data: any, plan: any): (boolean, string)
    local plantDef = plan.plantDef
    if not plantDef then
        return false, "Invalid plant"
    end

    local reward = plantDef.harvestReward
    local rewardQty = math.random(reward.min, reward.max)

    if not EconomyManager.addItem(player, reward.itemId, rewardQty) then
        return false, "Inventory full"
    end

    -- Both operations are synchronous and the session is checked by each
    -- economy helper. Roll back the item grant if the Bells grant fails.
    if not EconomyManager.addBells(player, plantDef.bellReward) then
        EconomyManager.removeItem(player, reward.itemId, rewardQty)
        return false, "Failed to award Bells"
    end

    local plot = plan.plot
    plot.seedId = nil
    plot.plantedTime = 0
    plot.waterCount = 0
    plot.stage = 0
    cancelMaturity(player, plan.plotIndex)

    if plan.habitat then
        WorldBuilder.updatePlotVisual(plan.habitat, plot, plan.plotIndex)
    end

    if not QuestManager.checkAndNotifyProgress(player, "harvest", reward.itemId, rewardQty) then
        warn("Failed to record harvest quest progress for user " .. tostring(player.UserId))
    end

    -- Use actual plot Instance position for effects
    local plotPosition = plan.plotInstance and plan.plotInstance.Position
        or getPlotPosition(plan.plotIndex)
    RemoteEvents.HarvestEffect:FireClient(
        player,
        plotPosition,
        reward.itemId,
        rewardQty,
        plantDef.bellReward
    )

    CreatureManager.checkDiscoveries(player)
    syncAndNotify(
        player,
        data,
        "Harvested "
            .. tostring(rewardQty)
            .. " crops and earned "
            .. tostring(plantDef.bellReward)
            .. " Bells!"
    )

    return true, "Success"
end

local function handleInteraction(
    player: Player,
    plotIndex: any,
    action: any,
    seedId: any?
): (boolean, string)
    if typeof(player) ~= "Instance" or not player:IsA("Player") then
        return false, "Invalid player"
    end

    local nowClock = os.clock()
    local lastRequestAt = lastPlantRequestAt[player.UserId]
    if lastRequestAt and nowClock - lastRequestAt < PLANT_REQUEST_INTERVAL then
        return false, "Plot request rate limited"
    end
    lastPlantRequestAt[player.UserId] = nowClock

    local data = DataStoreManager.getSession(player)
    if type(data) ~= "table" then
        return false, "No session"
    end

    local character = player.Character
    local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
    local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
    if
        not character
        or not character.Parent
        or not humanoid
        or humanoid.Health <= 0
        or not rootPart
        or not rootPart:IsA("BasePart")
    then
        return false, "Invalid character"
    end

    local plan, validationError =
        PlantRules.validateInteraction(data, plotIndex, action, seedId, os.time())
    if not plan then
        return false, validationError or "Invalid interaction"
    end

    -- Server-side validation: Verify actual plot Instance ownership and distance
    local habitat = HabitatManager.getHabitat(player)

    if not habitat then
        return false, "Player habitat not found"
    end

    -- Find the actual plot Instance in the player's habitat
    local plotInstance = nil
    local plotsFolder = habitat:FindFirstChild("GardenPlots")
    if plotsFolder then
        local plotName = "Plot_" .. tostring(plotIndex)
        plotInstance = plotsFolder:FindFirstChild(plotName)
    end

    if not plotInstance or not plotInstance:IsA("BasePart") then
        return false, "Plot not found in player habitat"
    end

    local distance = (rootPart.Position - plotInstance.Position).Magnitude
    if distance > 12 then
        return false, "Too far away from plot"
    end

    -- Update plan with actual plot Instance and habitat for visuals and effects
    plan.plotInstance = plotInstance
    plan.habitat = habitat

    if plan.action == "plant" then
        return plantSeed(player, data, plan)
    elseif plan.action == "water" then
        return waterPlant(player, data, plan)
    elseif plan.action == "harvest" then
        return harvestPlant(player, data, plan)
    end

    return false, "Invalid action"
end

function PlantManager.init()
    -- One authoritative handler owns every plot interaction. Legacy remotes
    -- call it directly; RemoteFunction:InvokeServer is client-only and must
    -- never be called from another server callback.
    RemoteEvents.InteractWithPlot.OnServerInvoke = handleInteraction

    RemoteEvents.PlantSeed.OnServerInvoke = function(
        player: Player,
        plotIndex: any,
        seedId: any
    ): (boolean, string)
        return handleInteraction(player, plotIndex, "plant", seedId)
    end

    RemoteEvents.WaterPlot.OnServerInvoke = function(
        player: Player,
        plotIndex: any
    ): (boolean, string)
        return handleInteraction(player, plotIndex, "water")
    end

    RemoteEvents.HarvestPlot.OnServerInvoke = function(
        player: Player,
        plotIndex: any
    ): (boolean, string)
        return handleInteraction(player, plotIndex, "harvest")
    end
end

function PlantManager.cancelMaturityForPlayer(player: Player)
    maturityCancelledPlayers[player] = true
    maturityGenerations[player] = nil
end

function PlantManager.schedulePlantMaturityForPlayer(player: Player, data: any, habitat: Folder)
    if
        maturityCancelledPlayers[player]
        or DataStoreManager.getSession(player) ~= data
        or type(data.plots) ~= "table"
    then
        return
    end

    for plotIndex, plot in pairs(data.plots) do
        if type(plotIndex) == "number" and plotIndex % 1 == 0 and plotIndex > 0 then
            scheduleMaturity(player, data, plot, plotIndex, habitat)
        end
    end
end

function PlantManager.removePlayer(player: Player)
    lastPlantRequestAt[player.UserId] = nil
    maturityGenerations[player] = nil
    maturityCancelledPlayers[player] = nil
end

function PlantManager.batchPlant(
    player: Player,
    data: any,
    seedId: string,
    plotIndices: { number },
    habitat: Folder
)
    if typeof(player) ~= "Instance" or not player:IsA("Player") then
        return nil, "Invalid player"
    end

    local habitatFinal = habitat or HabitatManager.getHabitat(player)
    if not habitatFinal then
        return nil, "Player habitat not found"
    end

    local plantDef = PlantRules.getPlantDef(seedId)

    -- Validate plots
    local results: any = {}
    local anyValid = false

    if type(data) ~= "table" or type(data.plots) ~= "table" or type(data.inventory) ~= "table" then
        for _, plotIndex in pairs(plotIndices) do
            results[plotIndex] = { false, 0 }
        end
        return results, "Invalid player data"
    end

    for _, plotIndex in pairs(plotIndices) do
        local valid = true

        local plotData = data.plots[plotIndex]
        local hasSeed = plotData and plotData.seedId ~= nil and plantDef
        local inventoryCount = data.inventory
            and type(plantDef) == "table"
            and data.inventory[seedId]

        local plotIndexValid = type(plotIndex) ~= "number" or plotIndex < 1
        local plotDataValid = not plotData
        local seedValid = hasSeed
        local inventoryValid = type(inventoryCount) ~= "number" or inventoryCount < 1

        if plotIndexValid or plotDataValid or seedValid or inventoryValid then
            valid = false
        end

        if valid then
            results[plotIndex] = { true, 1 }
            anyValid = true
        else
            results[plotIndex] = { false, 0 }
        end
    end

    if not anyValid then
        return nil, "No valid plots for batch planting"
    end

    return batchPlantSeedsImpl(player, data, seedId, plotIndices, habitatFinal)
end

return PlantManager
