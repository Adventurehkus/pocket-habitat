--!strict

local SeasonConstants = {}
local SeasonalEventRules = require(script.Parent:WaitForChild("SeasonalEventRules"))

-- Helper function for time calculations (estimated server time in minutes)
function SeasonConstants.getMomentNow(): number
    return math.floor(os.time() / 60)
end

-- Season definitions (enforced server-side)
SeasonConstants.SEASONS = {
    SPRING = "spring",
    SUMMER = "summer",
    FALL = "fall",
    WINTER = "winter",
}

-- Season configuration
SeasonConstants.SEASON_CONFIG = {
    [SeasonConstants.SEASONS.SPRING] = {
        name = "Spring",
        description = "Fresh blooms and new beginnings",
        months = { 3, 4, 5 }, -- March, April, May
        colorTheme = BrickColor.new("Bright green"),
        decorations = {
            ["spring_flower"] = true,
            ["tiny_blossom"] = true,
            ["butterfly_deco"] = true,
        },
        creatureBonuses = {
            ["leafling"] = 1.25, -- 25% bonus for discovering leaflings
        },
        questRewards = {
            multiplier = 1.15, -- 15% bonus quest rewards
        },
    },
    [SeasonConstants.SEASONS.SUMMER] = {
        name = "Summer",
        description = "Sunny days and vibrant energy",
        months = { 6, 7, 8 }, -- June, July, August
        colorTheme = BrickColor.new("Bright yellow"),
        decorations = {
            ["sunflower_patch"] = true,
            ["water_hose"] = true,
            ["breeze_chime"] = true,
        },
        creatureBonuses = {
            ["caterpillar"] = 1.2, -- 20% bonus for discovering caterpillar
            ["butterfly"] = 1.3, -- 30% bonus for discovering butterfly
        },
        questRewards = {
            multiplier = 1.1, -- 10% bonus quest rewards
        },
    },
    [SeasonConstants.SEASONS.FALL] = {
        name = "Fall",
        description = "Crisp air and falling leaves",
        months = { 9, 10, 11 }, -- September, October, November
        colorTheme = BrickColor.new("Bright orange"),
        decorations = {
            ["fallen_leaf"] = true,
            ["pumpkin_patch"] = true,
            ["autumn_windchime"] = true,
        },
        creatureBonuses = {
            ["squirrel"] = 1.3, -- 30% bonus for discovering squirrel
            ["raccoon"] = 1.2, -- 20% bonus for discovering raccoon
        },
        questRewards = {
            multiplier = 1.05, -- 5% bonus quest rewards
        },
    },
    [SeasonConstants.SEASONS.WINTER] = {
        name = "Winter",
        description = "Peaceful snow and cozy comfort",
        months = { 12, 1, 2 }, -- December, January, February
        colorTheme = BrickColor.new("Bright white"),
        decorations = {
            ["snowflake"] = true,
            ["hibernation_house"] = true,
            ["cold_rose"] = true,
        },
        creatureBonuses = {
            ["owl"] = 1.4, -- 40% bonus for discovering owl
            ["deer"] = 1.3, -- 30% bonus for discovering deer
        },
        questRewards = {
            multiplier = 1.0, -- No bonus (cozy reward)
        },
    },
}

-- Seasonal events use UTC calendar dates so every server shares the same window.
SeasonConstants.SEASONAL_EVENTS = {
    {
        id = "spring_festival",
        name = "Spring Festival",
        description = "A special celebration with bonus rewards!",
        durationMinutes = 60 * 24, -- 24 hours
        month = 3,
        day = 20,
        decorations = {
            ["extra_flower"] = true,
        },
        questRewards = {
            multiplier = 1.3, -- 30% bonus
            extraBells = 50,
        },
        creatureBonuses = { -- Temporary creature bonus
            ["leafling"] = 1.5, -- 50% bonus
        },
    },
    {
        id = "summer_solstice",
        name = "Summer Solstice",
        description = "Midnight sun party with extended hours!",
        durationMinutes = 120,
        month = 6,
        day = 21,
        decorations = {
            ["midnight_sun"] = true,
        },
        questRewards = {
            multiplier = 1.2, -- 20% bonus
            extraBells = 30,
        },
        creatureBonuses = {
            ["butterfly"] = 2.0, -- 100% bonus
        },
    },
    {
        id = "winter_holidays",
        name = "Winter Holidays",
        description = "Festive gift-giving season!",
        durationMinutes = 60 * 48, -- 48 hours
        month = 12,
        day = 24,
        decorations = {
            ["snowman"] = true,
            ["cocoa_stand"] = true,
        },
        questRewards = {
            multiplier = 1.25, -- 25% bonus
            extraBells = 75,
        },
        creatureBonuses = {
            ["owl"] = 1.6, -- 60% bonus
        },
    },
}

-- Determine current season based on server time
function SeasonConstants.getCurrentSeason(serverTimeMinutes: number?): string
    local time = serverTimeMinutes or SeasonConstants.getMomentNow()
    local month = SeasonalEventRules.getUtcMonth(time)

    for seasonName, config in pairs(SeasonConstants.SEASON_CONFIG) do
        local seasonMonths = type(config.months) == "table" and config.months or {}
        for _, seasonMonth in ipairs(seasonMonths) do
            if seasonMonth == month then
                return seasonName
            end
        end
    end

    return SeasonConstants.SEASONS.SPRING
end

-- Get season configuration
function SeasonConstants.getSeasonConfig(seasonName: string)
    return SeasonConstants.SEASON_CONFIG[seasonName]
end

-- Get active seasonal events
function SeasonConstants.getActiveEvents(serverTimeMinutes: number?): { [number]: any }
    local time = serverTimeMinutes or SeasonConstants.getMomentNow()
    local activeEvents = {}

    for _, event in ipairs(SeasonConstants.SEASONAL_EVENTS) do
        local startDate, endDate =
            SeasonalEventRules.getAnnualWindow(time, event.month, event.day, event.durationMinutes)
        if startDate and endDate and time >= startDate and time < endDate then
            local activeEvent = table.clone(event)
            activeEvent.startDate = startDate
            activeEvent.endDate = endDate
            table.insert(activeEvents, activeEvent)
        end
    end

    return activeEvents
end

-- Get combined seasonal configuration (base season + active events)
function SeasonConstants.getCombinedConfig(serverTimeMinutes: number?): { [string]: any }
    local time = serverTimeMinutes or SeasonConstants.getMomentNow()
    local activeEvents = SeasonConstants.getActiveEvents(time)
    local currentSeason = SeasonConstants.getCurrentSeason(time)
    local baseConfig = SeasonConstants.getSeasonConfig(currentSeason) or {}

    -- Start with base configuration
    local combinedConfig = {
        name = baseConfig.name or "Unknown",
        description = baseConfig.description or "",
        colorTheme = baseConfig.colorTheme or BrickColor.new("Bright green"),
        decorations = table.clone(baseConfig.decorations or {}),
        creatureBonuses = table.clone(baseConfig.creatureBonuses or {}),
        questRewards = table.clone(baseConfig.questRewards or {}),
    }

    -- Apply active event bonuses (events take precedence)
    for _, event in ipairs(activeEvents) do
        if event.decorations then
            for decoType, enabled in pairs(event.decorations) do
                if enabled then
                    combinedConfig.decorations[decoType] = true
                end
            end
        end

        if event.questRewards then
            if event.questRewards.multiplier then
                combinedConfig.questRewards.multiplier = (
                    combinedConfig.questRewards.multiplier or 1
                ) * event.questRewards.multiplier
            end
            if event.questRewards.extraBells then
                combinedConfig.questRewards.extraBells = (
                    combinedConfig.questRewards.extraBells or 0
                ) + event.questRewards.extraBells
            end
        end

        if event.creatureBonuses then
            for creatureId, bonus in pairs(event.creatureBonuses) do
                combinedConfig.creatureBonuses[creatureId] = (
                    combinedConfig.creatureBonuses[creatureId] or 1
                ) * bonus
            end
        end
    end

    return combinedConfig
end

-- Check if a creature discovery is eligible for season bonus
function SeasonConstants.isCreatureEligibleForBonus(
    creatureId: string,
    serverTimeMinutes: number?
): boolean
    local combinedConfig = SeasonConstants.getCombinedConfig(serverTimeMinutes)
    return combinedConfig.creatureBonuses[creatureId] ~= nil
end

-- Get creature discovery bonus multiplier
function SeasonConstants.getCreatureBonusMultiplier(
    creatureId: string,
    serverTimeMinutes: number?
): number
    local combinedConfig = SeasonConstants.getCombinedConfig(serverTimeMinutes)
    return combinedConfig.creatureBonuses[creatureId] or 1.0
end

return SeasonConstants
