--!strict

local Constants = require(script.Parent:WaitForChild("Constants"))
local HabitatRules = require(script.Parent:WaitForChild("HabitatRules"))

local PlantRules = {}

local SEED_TO_PLANT: { [string]: string } = {}
for plantId, plantDef in pairs(Constants.PLANTS) do
    SEED_TO_PLANT[plantDef.seedId] = plantId
end

type InteractionPlan = {
    action: string,
    plot: any,
    plotIndex: number,
    seedId: string?,
    plantDef: any?,
    automatic: boolean?,
    dewdropCost: number?,
}

local function isFiniteNumber(value: any): boolean
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isIntegerAtLeast(value: any, minimum: number): boolean
    return isFiniteNumber(value) and value % 1 == 0 and value >= minimum
end

local function getPlot(data: any, plotIndex: any): (any?, string?)
    if
        type(data) ~= "table"
        or type(data.plots) ~= "table"
        or type(data.inventory) ~= "table"
        or (data.upgrades ~= nil and type(data.upgrades) ~= "table")
    then
        return nil, "Invalid player data"
    end

    if not isIntegerAtLeast(plotIndex, 1) then
        return nil, "Invalid plot"
    end
    if not HabitatRules.isPlotIndexUnlocked(data.upgrades or {}, plotIndex) then
        return nil, "Invalid plot"
    end

    local plot = data.plots[plotIndex]
    if type(plot) ~= "table" then
        return nil, "Invalid plot"
    end

    return plot, nil
end

function PlantRules.getPlantDef(seedId: any): any?
    if type(seedId) ~= "string" then
        return nil
    end

    local plantKey = SEED_TO_PLANT[seedId]
    if not plantKey then
        return nil
    end

    return Constants.PLANTS[plantKey]
end

function PlantRules.isMature(plot: any, now: any): boolean
    if type(plot) ~= "table" or type(plot.seedId) ~= "string" or not isFiniteNumber(now) then
        return false
    end

    local plantDef = PlantRules.getPlantDef(plot.seedId)
    if
        not plantDef
        or not isFiniteNumber(plot.plantedTime)
        or plot.plantedTime < 0
        or now < plot.plantedTime
        or not isIntegerAtLeast(plot.waterCount, plantDef.waterNeeded)
        or not isIntegerAtLeast(plantDef.growthTime, 1)
    then
        return false
    end

    return now - plot.plantedTime >= plantDef.growthTime
end

local function resolveSeed(
    data: any,
    requestedSeedId: any,
    allowAutomatic: boolean
): (string?, string?)
    if requestedSeedId ~= nil then
        if type(requestedSeedId) ~= "string" or not PlantRules.getPlantDef(requestedSeedId) then
            return nil, "Invalid seed type"
        end

        if not isIntegerAtLeast(data.inventory[requestedSeedId], 1) then
            return nil, "No seeds available"
        end

        return requestedSeedId, nil
    end

    if not allowAutomatic then
        return nil, "Invalid seed type"
    end

    local availableSeeds: { string } = {}
    for availableSeedId, quantity in pairs(data.inventory) do
        if PlantRules.getPlantDef(availableSeedId) and isIntegerAtLeast(quantity, 1) then
            table.insert(availableSeeds, availableSeedId)
        end
    end

    table.sort(availableSeeds)

    if #availableSeeds == 0 then
        return nil, "No seeds available for planting"
    end

    return availableSeeds[1], nil
end

local function validatePlant(
    data: any,
    plot: any,
    plotIndex: number,
    requestedSeedId: any,
    allowAutomatic: boolean
): (InteractionPlan?, string?)
    if plot.seedId ~= nil then
        return nil, "Plot already occupied"
    end

    local seedId, reason = resolveSeed(data, requestedSeedId, allowAutomatic)
    if not seedId then
        return nil, reason or "Invalid seed type"
    end

    return {
        action = "plant",
        plot = plot,
        plotIndex = plotIndex,
        seedId = seedId,
        plantDef = PlantRules.getPlantDef(seedId),
        automatic = allowAutomatic,
    },
        nil
end

local function validateWater(data: any, plot: any, plotIndex: number): (InteractionPlan?, string?)
    if type(plot.seedId) ~= "string" then
        return nil, "Nothing planted here"
    end

    local plantDef = PlantRules.getPlantDef(plot.seedId)
    if not plantDef then
        return nil, "Invalid plant"
    end

    if
        not isFiniteNumber(plot.plantedTime)
        or plot.plantedTime < 0
        or not isIntegerAtLeast(plot.waterCount, 0)
        or not isIntegerAtLeast(plantDef.waterNeeded, 1)
    then
        return nil, "Invalid plant state"
    end

    if plot.waterCount >= plantDef.waterNeeded then
        return nil, "Already fully watered"
    end

    local upgrades = data.upgrades or {}
    local wateringCanLevel = upgrades.watering_can or 1
    if
        not isIntegerAtLeast(wateringCanLevel, 1)
        or wateringCanLevel > Constants.UPGRADES.watering_can.maxLevel
    then
        return nil, "Invalid watering can upgrade"
    end

    local dewdropCost = math.ceil((plot.waterCount + 1) / wateringCanLevel)
        - math.ceil(plot.waterCount / wateringCanLevel)
    if
        dewdropCost > 0
        and not isIntegerAtLeast(data.inventory[Constants.RESOURCES.DEWDROP], dewdropCost)
    then
        return nil, "No dewdrops available"
    end

    return {
        action = "water",
        plot = plot,
        plotIndex = plotIndex,
        plantDef = plantDef,
        dewdropCost = dewdropCost,
    },
        nil
end

local function validateHarvest(
    data: any,
    plot: any,
    plotIndex: number,
    now: any
): (InteractionPlan?, string?)
    if type(plot.seedId) ~= "string" then
        return nil, "Nothing to harvest"
    end

    local plantDef = PlantRules.getPlantDef(plot.seedId)
    if not plantDef then
        return nil, "Invalid plant"
    end

    if
        not isFiniteNumber(now)
        or now < 0
        or not isFiniteNumber(plot.plantedTime)
        or plot.plantedTime < 0
        or now < plot.plantedTime
        or not isIntegerAtLeast(plot.waterCount, 0)
        or not isIntegerAtLeast(plantDef.growthTime, 1)
        or not isIntegerAtLeast(plantDef.waterNeeded, 1)
    then
        return nil, "Invalid plant state"
    end

    if now - plot.plantedTime < plantDef.growthTime or plot.waterCount < plantDef.waterNeeded then
        return nil, "Plant is still growing"
    end

    local reward = plantDef.harvestReward
    local efficiencyLevel = (data.upgrades or {}).harvest_efficiency or 1

    if
        type(reward) ~= "table"
        or type(reward.itemId) ~= "string"
        or reward.itemId == ""
        or not isIntegerAtLeast(reward.min, 1)
        or not isIntegerAtLeast(reward.max, reward.min)
        or not isIntegerAtLeast(plantDef.bellReward, 1)
    then
        return nil, "Invalid plant reward configuration"
    end

    local bonus = math.floor((efficiencyLevel - 1) * 0.5)
    local minHarvest = reward.min + bonus
    local maxHarvest = reward.max + bonus

    return {
        action = "harvest",
        plot = plot,
        plotIndex = plotIndex,
        plantDef = plantDef,
        minHarvest = minHarvest,
        maxHarvest = maxHarvest,
    },
        nil
end

function PlantRules.validateInteraction(
    data: any,
    plotIndex: any,
    action: any,
    seedId: any?,
    now: any?
): (InteractionPlan?, string?)
    if type(action) ~= "string" then
        return nil, "Invalid arguments"
    end

    local plot, plotError = getPlot(data, plotIndex)
    if not plot then
        return nil, plotError or "Invalid plot"
    end

    if action == "plant" then
        return validatePlant(data, plot, plotIndex, seedId, false)
    elseif action == "harvest_or_plant" then
        if plot.seedId == nil then
            return validatePlant(data, plot, plotIndex, seedId, true)
        end

        return validateHarvest(data, plot, plotIndex, now)
    elseif action == "interact" then
        if plot.seedId == nil then
            return validatePlant(data, plot, plotIndex, seedId, true)
        end

        local harvestPlan, harvestError = validateHarvest(data, plot, plotIndex, now)
        if harvestPlan then
            return harvestPlan, nil
        end

        local plantDef = PlantRules.getPlantDef(plot.seedId)
        if
            plantDef
            and isIntegerAtLeast(plot.waterCount, 0)
            and isIntegerAtLeast(plantDef.waterNeeded, 1)
            and plot.waterCount < plantDef.waterNeeded
        then
            return validateWater(data, plot, plotIndex)
        end

        return nil, harvestError or "Plant is still growing"
    elseif action == "water" then
        return validateWater(data, plot, plotIndex)
    elseif action == "harvest" then
        return validateHarvest(data, plot, plotIndex, now)
    end

    return nil, "Invalid action. Use 'plant', 'water', 'harvest', or 'harvest_or_plant'."
end

return PlantRules
