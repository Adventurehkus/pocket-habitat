--!strict

local SeasonConstants = {}

-- Helper function for time calculations (estimated server time in minutes)
function SeasonConstants.getMomentNow(): number
    local now = time()
    return math.floor(now / 60)
end

-- Calculate expiration timestamp (no need for external libraries in pure Luau)
local function moment_relative_to_now(offset: { days?: number, hours?: number }): number
    local now = SeasonConstants.getMomentNow()
    local minutes = now

    if offset.days then
        minutes = minutes + (offset.days * 60 * 24)
    end

    if offset.hours then
        minutes = minutes + (offset.hours * 60)
    end

    return minutes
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
        months = {3, 4, 5}, -- March, April, May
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
        months = {6, 7, 8}, -- June, July, August
        colorTheme = BrickColor.new("Bright yellow"),
        decorations = {
            ["sunflower_patch"] = true,
            ["wate_nd hose"] = true, -- water hose - adjust in WorldBuilder line 388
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
        months = {9, 10, 11}, -- September, October, November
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
        months = {12, 1, 2}, -- December, January, February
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

-- Seasonal events (temporary active events)
SeasonConstants.SEASONAL_EVENTS = {
    {
        id = "spring_festival",
        name = "Spring Festival",
        description = "A special celebration with bonus rewards!",
        durationMinutes = 60 * 24, -- 24 hours
        startDate = moment_relative_to_now({ days = 1 }), -- Start tomorrow
        endDate = moment_relative_to_now({ days = 2 }), -- End in 2 days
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
        durationMinutes = 120, -- 2 hours
        startDate = moment_relative_to_now({ days = 7 }), -- Start in 7 days
        endDate = moment_relative_to_now({ days = 7 }), -- Same day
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
        startDate = moment_relative_to_now({ days = 30 }), -- Start in 30 days
        endDate = moment_relative_to_now({ days = 32 }), -- End in 32 days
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

-- Helper function for time calculations (estimated server time in minutes)
function SeasonConstants.getMomentNow(): number
    local now = time()
    return math.floor(now / 60)
end

-- Calculate expiration timestamp (no need for external libraries in pure Luau)
local function moment_relative_to_now(offset: { days?: number, hours?: number }): number
    local now = SeasonConstants.getMomentNow()
    local minutes = now

    if offset.days then
        minutes = minutes + (offset.days * 60 * 24)
    end

    if offset.hours then
        minutes = minutes + (offset.hours * 60)
    end

    return minutes
end

-- Determine current season based on server time
function SeasonConstants.getCurrentSeason(serverTimeMinutes: number?): string
    local time = serverTimeMinutes or SeasonConstants.getMomentNow()
    local month = nil

    -- Months are roughly defined by 30-day chunks
    -- Adjust based on actual implementation's month calculation
    local daysInYear = 365
    local daysIntoYear = math.floor((time / 60 / 24) / (daysInYear / 12))

    month = math.floor(daysIntoYear / 30) + 1

    -- Clamp to valid range
    if month < 1 then month = 1 end
    if month > 12 then month = 12 end

    for seasonName, config in ipairs(SeasonConstants.SEASON_CONFIG) do
        local seasonMonths = type(config.months) == "table" and config.months or {}
        table.insert(seasonMonths, SeasonConstants.SEASONS.SPRING) -- Default fallback

        if table.find(seasonMonths, function(m: number): boolean
            return m == month
        end) then
            return seasonName
        end
    end

    return SeasonConstants.SEASONS.SPRING
end

-- Get season configuration
function SeasonConstants.getSeasonConfig(seasonName: string)
    return SeasonConstants.SEASON_CONFIG[seasonName]
end

-- Get active seasonal events
function SeasonConstants.getActiveEvents(serverTimeMinutes: number?): table
    local time = serverTimeMinutes or SeasonConstants.getMomentNow()
    local activeEvents = {}

    for _, event in ipairs(SeasonConstants.SEASONAL_EVENTS) do
        if time >= event.startDate and time <= event.endDate then
            table.insert(activeEvents, event)
        end
    end

    return activeEvents
end

-- Get combined seasonal configuration (base season + active events)
function SeasonConstants.getCombinedConfig(serverTimeMinutes: number?): table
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
                combinedConfig.questRewards.multiplier = (combinedConfig.questRewards.multiplier or 1)
                    * event.questRewards.multiplier
            end
            if event.questRewards.extraBells then
                combinedConfig.questRewards.extraBells = (combinedConfig.questRewards.extraBells or 0)
                    + event.questRewards.extraBells
            end
        end

        if event.creatureBonuses then
            for creatureId, bonus in pairs(event.creatureBonuses) do
                combinedConfig.creatureBonuses[creatureId] = (combinedConfig.creatureBonuses[creatureId] or 1)
                    * bonus
            end
        end
    end

    return combinedConfig
end

-- Check if a creature discovery is eligible for season bonus
function SeasonConstants.isCreatureEligibleForBonus(creatureId: string, serverTimeMinutes: number?): boolean
    local combinedConfig = SeasonConstants.getCombinedConfig(serverTimeMinutes)
    return combinedConfig.creatureBonuses[creatureId] ~= nil
end

-- Get creature discovery bonus multiplier
function SeasonConstants.getCreatureBonusMultiplier(creatureId: string, serverTimeMinutes: number?): number
    local combinedConfig = SeasonConstants.getCombinedConfig(serverTimeMinutes)
    return combinedConfig.creatureBonuses[creatureId] or 1.0
end

return SeasonConstants