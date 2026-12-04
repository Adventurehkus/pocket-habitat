--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local CreatureRules = {}

type CreatureCare = {
    fedCount: number,
    totalFeedings: number,
    fedDaily: number, -- Meals today
    playCount: number?,
    musicCount: number?, -- Add musicCount
    danceCount: number?, -- Add danceCount
    groomCount: number?, -- Add groomCount
    napCount: number?, -- Add napCount
    readCount: number?, -- Add readCount
    groomDaily: number, -- Groomings today
    napDaily: number, -- Naps taken today
}

type CreatureVitality = {
    healthPercent: number, -- 0-100%
    healthLevel: number, -- 1-10
    wellbeing: number, -- 0-100%
    hydration: number, -- 0-100%
}

type CreatureData = {
    id: string,
    name: string,
    description: string?,
    favoriteFood: string,
    bellReward: number,
    care: CreatureCare?,
    friendship: CreatureFriendshipData?,
    vitality: CreatureVitality?,
}

type CreatureFriendshipData = {
    friendshipLevel: number,
    friendshipXP: number,
    totalInteractions: number,
    lastInteractionTime: number,
}

type CreatureActionResult = {
    success: boolean,
    creature: CreatureData,
    action: string,
    careProgress: number,
    friendshipProgress: number?,
    friendshipLevelUp: boolean?,
    friendshipRewards: { bells: number, items: { [string]: number } }?,
}

type CreatureActionResult = {
    success: boolean,
    creature: CreatureData,
    action: string,
    careProgress: number,
    friendshipProgress: number?,
    friendshipLevelUp: boolean?,
    friendshipRewards: { bells: number, items: { [string]: number } }?,
}

local function isFiniteNumber(value: any): boolean
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isInteger(value: any): boolean
    return type(value) == "number"
        and value == value
        and value > -math.huge
        and value < math.huge
        and value % 1 == 0
        and value > 0
end

local function isNonNegativeInteger(value: any): boolean
    return type(value) == "number"
        and value == value
        and value > -math.huge
        and value < math.huge
        and value % 1 == 0
        and value >= 0
end

local function isNonEmptyString(value: any): boolean
    return type(value) == "string" and #value > 0 and #value <= 256
end

local function getCreature(creatureId: any): (CreatureData?, string?)
    if not isNonEmptyString(creatureId) then
        return nil, "Invalid creature ID"
    end

    local creatureDef = Constants.CREATURES[creatureId]
    if not creatureDef then
        return nil, "Creature not found"
    end

    -- Validate creature definition structure
    if
        not isFiniteNumber(creatureDef.bellReward)
        or creatureDef.bellReward < 0
        or creatureDef.bellReward > 1_000_000
    then
        return nil, "Creature has invalid bell reward"
    end

    if not isNonEmptyString(creatureDef.favoriteFood) then
        return nil, "Creature has invalid favorite food"
    end

    if not isNonEmptyString(creatureDef.favoriteToy) then
        return nil, "Creature has invalid favorite toy"
    end

    return creatureDef, nil
end

local function initializeCreatureData(playerData: any, creatureId: string): CreatureData
    local creature = playerData.creatures[creatureId]
    if
        not creature
        or type(creature) ~= "table"
        or not isNonNegativeInteger(creature.friendshipLevel or 0)
        or not isNonNegativeInteger(creature.friendshipXP or 0)
        or not isNonNegativeInteger(creature.totalInteractions or 0)
        or not isFiniteNumber(creature.lastInteractionTime or 0)
    then
        creature = {
            id = creatureId,
            friendshipLevel = 0,
            friendshipXP = 0,
            totalInteractions = 0,
            lastInteractionTime = 0,
            care = {
                fedCount = 0,
                totalFeedings = 0,
                fedDaily = 0,
                playCount = 0,
                musicCount = 0,
                danceCount = 0,
                groomCount = 0,
                groomDaily = 0,
                napCount = 0,
                napDaily = 0,
                readCount = 0,
            },
            vitality = initializeVitality(creatureId),
        }
        playerData.creatures[creatureId] = creature
    else
        -- Ensure playCount and musicCount exist for existing creatures
        if creature.care and creature.care.playCount == nil then
            creature.care.playCount = 0
        end
        if creature.care and creature.care.musicCount == nil then
            creature.care.musicCount = 0
        end
        if creature.care and creature.care.danceCount == nil then
            creature.care.danceCount = 0
        end
        if creature.care and creature.care.groomCount == nil then
            creature.care.groomCount = 0
        end
        if creature.care and creature.care.napCount == nil then
            creature.care.napCount = 0
        end
        if creature.care and creature.care.readCount == nil then
            creature.care.readCount = 0
        end
        if creature.care and creature.care.fedDaily == nil then
            creature.care.fedDaily = 0
        end
        if creature.care and creature.care.groomDaily == nil then
            creature.care.groomDaily = 0
        end
        if creature.care and creature.care.napDaily == nil then
            creature.care.napDaily = 0
        end
        -- Ensure vitality exists for existing creatures
        if creature.vitality == nil or not validateVitality(creature.vitality) then
            creature.vitality = initializeVitality(creatureId)
        end
    end
    return creature
end

local function calculateFriendshipRewards(
    newLevel: number
): { bells: number, items: { [string]: number } }?
    local rewards = Constants.CREATURE_FRIENDSHIP.REWARDS
    if rewards and rewards[newLevel] then
        return rewards[newLevel]
    end
    return nil
end

local function addFriendshipXP(
    playerData: any,
    creatureId: string,
    xpAmount: number,
    now: number
): (number?, boolean?, { bells: number, items: { [string]: number } }?)
    local creature = initializeCreatureData(playerData, creatureId)

    local maxLevel = Constants.CREATURE_FRIENDSHIP.MAX_LEVEL
    local xpPerLevel = Constants.CREATURE_FRIENDSHIP.XP_PER_LEVEL

    creature.friendshipXP += xpAmount
    creature.totalInteractions += 1
    creature.lastInteractionTime = now

    local oldLevel = creature.friendshipLevel
    local newLevel = math.min(
        maxLevel,
        math.floor(creature.friendshipXP / xpPerLevel)
            + (creature.friendshipXP % xpPerLevel == 0 and 0 or 1)
    )
    newLevel = math.max(1, newLevel)

    if newLevel > maxLevel then
        newLevel = maxLevel
    end

    creature.friendshipLevel = newLevel

    local leveledUp = newLevel > oldLevel
    local rewards = nil
    if leveledUp then
        rewards = calculateFriendshipRewards(newLevel)
    end

    return newLevel, leveledUp, rewards
end

local function validateFeeding(
    playerData: any,
    creatureId: string,
    now: number?
): (CreatureActionResult?, string?)
    -- Validate player data structure
    if
        type(playerData) ~= "table"
        or type(playerData.creatures) ~= "table"
        or type(playerData.creaturesDiscovered) ~= "table"
        or type(playerData.inventory) ~= "table"
        or type(playerData.bells) ~= "number"
    then
        return nil, "Invalid player data"
    end

    -- Validate creature definition
    local creatureDef, creatureError = getCreature(creatureId)
    if not creatureDef then
        return nil, creatureError or "Invalid creature"
    end

    -- Validate creature ownership/validity
    local discovered = playerData.creaturesDiscovered[creatureId]
    if discovered ~= true then
        return nil, "Creature not discovered"
    end

    -- Check if creature exists in creatures table
    local creature = playerData.creatures[creatureId]
    if
        not creature
        or type(creature) ~= "table"
        or not creature.care
        or type(creature.care) ~= "table"
        or not isFiniteNumber(creature.care.fedCount or 0)
        or not isFiniteNumber(creature.care.totalFeedings or 0)
    then
        -- Initialize care tracking
        creature = {
            id = creatureId,
            care = { fedCount = 0, totalFeedings = 0 },
        }
        playerData.creatures[creatureId] = creature
    end

    -- Validate now timestamp
    local validationTime = isFiniteNumber(now) and now >= 0
    if not validationTime then
        now = os.time() * 1000
    end

    -- Check if player has favorite food in inventory
    local favoriteFood = creatureDef.favoriteFood
    local foodAmount = playerData.inventory[favoriteFood] or 0

    if not isInteger(foodAmount) or foodAmount <= 0 then
        return nil, "No " .. favoriteFood .. " available"
    end

    -- Validate current feeding interval (minimum 10 minutes between feedings)
    local lastFed = creature.care.lastFed or 0
    local cooldown = Constants.CREATURE_COOLDOWN_MINUTES * 60 * 1000 or 10 * 60 * 1000

    if creature.care.fedCount > 0 and validationTime and now < lastFed + cooldown then
        local remainingCooldown = math.ceil((lastFed + cooldown - now) / 60_000)
        return nil, "Creature feeding on cooldown. " .. remainingCooldown .. " minutes remaining"
    end

    -- Deduct favorite food from inventory
    local newFoodAmount = foodAmount - 1
    playerData.inventory[favoriteFood] = newFoodAmount

    -- Reset food to 0 if negative
    if newFoodAmount < 0 then
        newFoodAmount = 0
    end

    -- Increment care stats
    creature.care.totalFeedings += 1
    creature.care.fedCount += 1
    creature.care.lastFed = now

    -- Add friendship XP for feeding
    local isFavorite = favoriteFood == creatureDef.favoriteFood
    local feedXP = Constants.CREATURE_FRIENDSHIP.FEED_XP
    if isFavorite then
        feedXP += Constants.CREATURE_FRIENDSHIP.FAVORITE_FOOD_BONUS_XP
    end

    local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, feedXP, now)

    -- If max level friendship and favorite food, add bonus rare item (e.g., Moonflower seed)
    if isFavorite and newLevel >= Constants.CREATURE_FRIENDSHIP.MAX_LEVEL then
        if not rewards then
            rewards = { bells = 0, items = {} }
        end
        if not rewards.items then
            rewards.items = {}
        end
        rewards.items[Constants.RESOURCES.SEED_MOONFLOWER] = (
            rewards.items[Constants.RESOURCES.SEED_MOONFLOWER] or 0
        ) + 1
    end

    return {
        success = true,
        creature = creatureDef,
        action = "feed",
        careProgress = creature.care.fedCount,
        friendshipProgress = newLevel,
        friendshipLevelUp = leveledUp,
        friendshipRewards = rewards,
    },
        nil
end

local function validatePlaying(
    playerData: any,
    creatureId: string,
    toyId: string,
    now: number?
): (CreatureActionResult?, string?)
    -- Validate player data structure
    if
        type(playerData) ~= "table"
        or type(playerData.creatures) ~= "table"
        or type(playerData.creaturesDiscovered) ~= "table"
        or type(playerData.inventory) ~= "table"
        or type(playerData.bells) ~= "number"
    then
        return nil, "Invalid player data"
    end

    -- Validate creature definition
    local creatureDef, creatureError = getCreature(creatureId)
    if not creatureDef then
        return nil, creatureError or "Invalid creature"
    end

    -- Validate creature ownership/validity
    local discovered = playerData.creaturesDiscovered[creatureId]
    if discovered ~= true then
        return nil, "Creature not discovered"
    end

    -- Check if creature exists in creatures table
    local creature = playerData.creatures[creatureId]
    if
        not creature
        or type(creature) ~= "table"
        or not creature.care
        or type(creature.care) ~= "table"
        or not isFiniteNumber(creature.care.fedCount or 0)
        or not isFiniteNumber(creature.care.totalFeedings or 0)
    then
        return nil, "Creature not properly initialized"
    end

    -- Validate now timestamp
    local validationTime = isFiniteNumber(now) and now >= 0
    if not validationTime then
        now = os.time() * 1000
    end

    -- Validate toy ID
    if not isNonEmptyString(toyId) then
        return nil, "Invalid toy ID"
    end

    -- Check if player has the toy in inventory
    local toyAmount = playerData.inventory[toyId] or 0
    if not isInteger(toyAmount) or toyAmount <= 0 then
        return nil, "No " .. toyId .. " available"
    end

    -- Check if it's the creature's favorite toy
    local favoriteToy = creatureDef.favoriteToy
    local isFavoriteToy = toyId == favoriteToy

    -- Deduct toy from inventory (toys are consumed on play)
    local newToyAmount = toyAmount - 1
    playerData.inventory[toyId] = newToyAmount
    if newToyAmount < 0 then
        newToyAmount = 0
    end

    -- Increment care stats
    creature.care.playCount = (creature.care.playCount or 0) + 1
    -- Add friendship XP for playing
    local playXP = Constants.CREATURE_FRIENDSHIP.PLAY_XP
    if isFavoriteToy then
        playXP += Constants.CREATURE_FRIENDSHIP.FAVORITE_TOY_BONUS_XP
    end

    local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, playXP, now)

    -- If max level friendship and favorite toy, add bonus rare item
    if isFavoriteToy and newLevel >= Constants.CREATURE_FRIENDSHIP.MAX_LEVEL then
        if not rewards then
            rewards = { bells = 0, items = {} }
        end
        if not rewards.items then
            rewards.items = {}
        end
        rewards.items[Constants.RESOURCES.SEED_GLOWCAP] = (
            rewards.items[Constants.RESOURCES.SEED_GLOWCAP] or 0
        ) + 1
    end

    return {
        success = true,
        creature = creatureDef,
        action = "play",
        careProgress = creature.care.fedCount,
        friendshipProgress = newLevel,
        friendshipLevelUp = leveledUp,
        friendshipRewards = rewards,
    },
        nil
end

local function careForCreature(
    playerData: any,
    creatureId: string,
    action: string,
    now: number?,
    toyId: string?
): (CreatureActionResult?, string?)
    if not isFiniteNumber(now) or now < 0 then
        return nil, "Invalid timestamp"
    end

    local creatureDef, creatureError = getCreature(creatureId)
    if not creatureDef then
        return nil, creatureError or "Invalid creature"
    end

    local creature = playerData.creatures[creatureId]
    if
        not creature
        or type(creature) ~= "table"
        or not creature.care
        or type(creature.care) ~= "table"
        or not isFiniteNumber(creature.care.fedCount or 0)
        or not isFiniteNumber(creature.care.totalFeedings or 0)
    then
        return nil, "Creature not properly initialized"
    end

    local outcome: CreatureActionResult = {
        success = false,
        creature = creatureDef,
        action = action,
    }

    if action == "feed" then
        local result, reason = validateFeeding(playerData, creatureId, now)
        if result then
            outcome.success = true
            outcome.careProgress = result.careProgress
            outcome.friendshipProgress = result.friendshipProgress
            outcome.friendshipLevelUp = result.friendshipLevelUp
            outcome.friendshipRewards = result.friendshipRewards

            -- Apply vitality improvements for feeding
            if not creature.vitality then
                creature.vitality = initializeVitality(creatureId)
            end

            local healthChanges: { [string]: number } = {}
            local healthSuccess, _ = validateHealthFeed(creature, healthChanges)
            if healthSuccess then
                creature.vitality.healthPercent = math.clamp(
                    (creature.vitality.healthPercent or 100) + (healthChanges.health or 0),
                    0,
                    100
                )
                creature.vitality.hydration = math.clamp(
                    (creature.vitality.hydration or 100) + (healthChanges.hydration or 0),
                    0,
                    100
                )
                creature.vitality.wellbeing = math.clamp(
                    (creature.vitality.wellbeing or 100) + (healthChanges.wellbeing or 0),
                    0,
                    100
                )
                creature.care.fedDaily = (creature.care.fedDaily or 0) + 1
            end
        else
            outcome.success = false
            return outcome, reason
        end
    elseif action == "care" then
        -- Generic care action for UI interaction (petting)
        -- Add friendship XP for petting
        local petXP = Constants.CREATURE_FRIENDSHIP.PET_XP
        local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, petXP, now)

        outcome.success = true
        outcome.careProgress = creature.care.fedCount
        outcome.friendshipProgress = newLevel
        outcome.friendshipLevelUp = leveledUp
        outcome.friendshipRewards = rewards
    elseif action == "nap" then
        -- Creature takes a nap
        local napXP = Constants.CREATURE_FRIENDSHIP.NAP_XP or 2
        local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, napXP, now)

        creature.care.napCount = (creature.care.napCount or 0) + 1
        creature.care.napDaily = (creature.care.napDaily or 0) + 1

        -- Apply vitality improvements for nap
        if not creature.vitality then
            creature.vitality = initializeVitality(creatureId)
        end
        creature.vitality.healthPercent =
            math.clamp((creature.vitality.healthPercent or 100) + 10, 0, 100)
        creature.vitality.hydration = math.clamp((creature.vitality.hydration or 100) + 25, 0, 100)
        creature.vitality.wellbeing = math.clamp((creature.vitality.wellbeing or 100) + 15, 0, 100)

        outcome.success = true
        outcome.careProgress = creature.care.napCount
        outcome.friendshipProgress = newLevel
        outcome.friendshipLevelUp = leveledUp
        outcome.friendshipRewards = rewards
    elseif action == "music" then
        -- Creature listens to music
        local musicXP = Constants.CREATURE_FRIENDSHIP.MUSIC_XP or 3
        local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, musicXP, now)

        creature.care.musicCount = (creature.care.musicCount or 0) + 1

        -- Apply vitality improvements for music
        if not creature.vitality then
            creature.vitality = initializeVitality(creatureId)
        end
        creature.vitality.wellbeing = math.clamp((creature.vitality.wellbeing or 100) + 8, 0, 100)
        creature.vitality.hydration = math.clamp((creature.vitality.hydration or 100) + 5, 0, 100)

        outcome.success = true
        outcome.careProgress = creature.care.musicCount
        outcome.friendshipProgress = newLevel
        outcome.friendshipLevelUp = leveledUp
        outcome.friendshipRewards = rewards
    elseif action == "read" then
        -- Creature listens to a story
        local readXP = Constants.CREATURE_FRIENDSHIP.READ_XP or 4
        local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, readXP, now)

        creature.care.readCount = (creature.care.readCount or 0) + 1

        -- Apply vitality improvements for reading
        if not creature.vitality then
            creature.vitality = initializeVitality(creatureId)
        end
        creature.vitality.healthPercent =
            math.clamp((creature.vitality.healthPercent or 100) + 3, 0, 100)
        creature.vitality.wellbeing = math.clamp((creature.vitality.wellbeing or 100) + 12, 0, 100)
        creature.vitality.hydration = math.clamp((creature.vitality.hydration or 100) + 5, 0, 100)

        outcome.success = true
        outcome.careProgress = creature.care.readCount
        outcome.friendshipProgress = newLevel
        outcome.friendshipLevelUp = leveledUp
        outcome.friendshipRewards = rewards
    elseif action == "groom" then
        -- Creature grooming
        local groomXP = Constants.CREATURE_FRIENDSHIP.GROOM_XP or 3
        local newLevel, leveledUp, rewards = addFriendshipXP(playerData, creatureId, groomXP, now)

        creature.care.groomCount = (creature.care.groomCount or 0) + 1
        creature.care.groomDaily = (creature.care.groomDaily or 0) + 1

        -- Apply vitality improvements for grooming
        if not creature.vitality then
            creature.vitality = initializeVitality(creatureId)
        end
        creature.vitality.healthPercent =
            math.clamp((creature.vitality.healthPercent or 100) + 8, 0, 100)
        creature.vitality.wellbeing = math.clamp((creature.vitality.wellbeing or 100) + 10, 0, 100)

        outcome.success = true
        outcome.careProgress = creature.care.groomCount
        outcome.friendshipProgress = newLevel
        outcome.friendshipLevelUp = leveledUp
        outcome.friendshipRewards = rewards
    elseif action == "play" then
        if not toyId then
            outcome.success = false
            return outcome, "Toy ID required for play action"
        end
        local result, reason = validatePlaying(playerData, creatureId, toyId, now)
        if result then
            outcome.success = true
            outcome.careProgress = result.careProgress
            outcome.friendshipProgress = result.friendshipProgress
            outcome.friendshipLevelUp = result.friendshipLevelUp
            outcome.friendshipRewards = result.friendshipRewards
        else
            outcome.success = false
            return outcome, reason
        end
    else
        outcome.success = false
        return outcome, "Invalid action. Use 'feed', 'care', 'play', 'nap', 'music', or 'read'"
    end

    return outcome, nil
end

function CreatureRules.getCreatureDef(creatureId: any): (CreatureData?, string?)
    return getCreature(creatureId)
end

function CreatureRules.canFeed(playerData: any, creatureId: string): boolean
    local _, reason = validateFeeding(playerData, creatureId, os.time() * 1000)
    local success = reason == nil
    return success
end

function CreatureRules.canPlay(playerData: any, creatureId: string, toyId: string): boolean
    local _, reason = validatePlaying(playerData, creatureId, toyId, os.time() * 1000)
    local success = reason == nil
    return success
end

function CreatureRules.getCareProgress(playerData: any, creatureId: string): (number?, string?)
    if
        type(playerData) ~= "table"
        or type(playerData.creatures) ~= "table"
        or type(playerData.creatures[creatureId]) ~= "table"
        or not playerData.creatures[creatureId].care
        or type(playerData.creatures[creatureId].care) ~= "table"
    then
        return nil, "Invalid player data or creature"
    end

    local creature = playerData.creatures[creatureId]
    return creature.care.fedCount, nil
end

function CreatureRules.getFriendshipProgress(
    playerData: any,
    creatureId: string
): (number?, number?, string?)
    if
        type(playerData) ~= "table"
        or type(playerData.creatures) ~= "table"
        or type(playerData.creatures[creatureId]) ~= "table"
    then
        return nil, nil, "Invalid player data or creature"
    end

    local creature = playerData.creatures[creatureId]
    if
        not isNonNegativeInteger(creature.friendshipLevel)
        or not isNonNegativeInteger(creature.friendshipXP)
    then
        return nil, nil, "Invalid friendship data"
    end

    return creature.friendshipLevel, creature.friendshipXP, nil
end

function CreatureRules.getFavoriteFood(creatureId: string): (string?, string?)
    local creatureDef, error = getCreature(creatureId)
    if not creatureDef then
        return nil, error or "Invalid creature"
    end
    return creatureDef.favoriteFood, nil
end

function CreatureRules.getFavoriteToy(creatureId: string): (string?, string?)
    local creatureDef, error = getCreature(creatureId)
    if not creatureDef then
        return nil, error or "Invalid creature"
    end
    return creatureDef.favoriteToy, nil
end

function CreatureRules.validateInteraction(
    playerData: any,
    creatureId: string,
    action: string,
    now: number?,
    toyId: string?
): (CreatureActionResult?, string?)
    if type(action) ~= "string" then
        return nil, "Invalid action type"
    end

    return careForCreature(playerData, creatureId, action, now, toyId)
end

function CreatureRules.getCreaturesWithPlayCount(
    playerData: any,
    targetCount: number
): (number?, string?)
    if type(playerData) ~= "table" or type(playerData.creatures) ~= "table" then
        return nil, "Invalid player data"
    end

    if not isNonNegativeInteger(targetCount) then
        return nil, "Invalid target count"
    end

    local count = 0
    for _, creature in pairs(playerData.creatures) do
        if
            type(creature) == "table"
            and creature.care
            and isNonNegativeInteger(creature.care.playCount or 0)
            and creature.care.playCount >= targetCount
        then
            count += 1
        end
    end

    return count, nil
end

function CreatureRules.getCreaturesAtFriendshipLevel(
    playerData: any,
    targetLevel: number
): (number?, string?)
    if
        type(playerData) ~= "table"
        or type(playerData.creatures) ~= "table"
        or type(playerData.creaturesDiscovered) ~= "table"
    then
        return nil, "Invalid player data"
    end

    if not isNonNegativeInteger(targetLevel) or targetLevel < 1 then
        return nil, "Invalid target level"
    end

    local count = 0
    for creatureId, creature in pairs(playerData.creatures) do
        if
            playerData.creaturesDiscovered[creatureId] == true
            and Constants.CREATURES[creatureId] ~= nil
            and type(creature) == "table"
            and isNonNegativeInteger(creature.friendshipLevel)
            and creature.friendshipLevel >= targetLevel
        then
            count += 1
        end
    end

    return count, nil
end

function CreatureRules.getTotalFriendshipInteractions(playerData: any): (number?, string?)
    if type(playerData) ~= "table" or type(playerData.creatures) ~= "table" then
        return nil, "Invalid player data"
    end

    local total = 0
    for _, creature in pairs(playerData.creatures) do
        if type(creature) == "table" and isNonNegativeInteger(creature.totalInteractions) then
            total += creature.totalInteractions
        end
    end

    return total, nil
end

-- Validate creature vitality data structure (reserved for future use)
local function _validateVitality(vitality: any): boolean
    if type(vitality) ~= "table" then
        return false
    end

    local validity = isFiniteNumber(vitality.healthPercent)
        and vitality.healthPercent >= 0
        and vitality.healthPercent <= 100
        and isFiniteNumber(vitality.healthLevel)
        and vitality.healthLevel >= 1
        and vitality.healthLevel <= 10
        and isFiniteNumber(vitality.wellbeing)
        and vitality.wellbeing >= 0
        and vitality.wellbeing <= 100
        and isFiniteNumber(vitality.hydration)
        and vitality.hydration >= 0
        and vitality.hydration <= 100

    return validity
end

-- Create and validate initial vitality data for a new creature (reserved for future use)
local function _initializeVitality(creatureId: string): CreatureVitality
    local def = Constants.CREATURES[creatureId]
    if not def then
        return {
            healthPercent = 100,
            healthLevel = 1,
            wellbeing = 100,
            hydration = 100,
        }
    end

    local autonomyBonus = def.willMode == "autonomous" and (def.behavior.hoverHeight or 0) > 0
    local initialHealth = autonomyBonus and 85 or 100
    local initialWellbeing = autonomyBonus and 70 or 100
    local initialHydration = autonomyBonus and 65 or 100

    return {
        healthPercent = initialHealth,
        healthLevel = 1,
        wellbeing = initialWellbeing,
        hydration = initialHydration,
    }
end

-- Validate health improvement for a valid feeding action (reserved for future use)
local function _validateHealthFeed(creature: any, healthChanges: { [string]: number }): boolean
    if not creature.care then
        return false
    end

    local fedToday = creature.care.fedDaily or 0
    local hydration = creature.vitality and creature.vitality.hydration or 100
    local wellbeing = creature.vitality and creature.vitality.wellbeing or 100

    if hydration < 30 then
        return false, "Creature is too dehydrated to accept food"
    end

    if wellbeing < 20 then
        return false, "Creature is too unhappy to accept food"
    end

    if fedToday >= 4 then
        return false, "Creature has already eaten 4 times today"
    end

    healthChanges.health = (healthChanges.health or 0) + 5
    healthChanges.hydration = (healthChanges.hydration or 0) + 15
    healthChanges.wellbeing = (healthChanges.wellbeing or 0) + 3

    return true, nil
end

-- If creature cooldown constant exists, validate it; otherwise set default
if Constants.CREATURE_COOLDOWN_MINUTES then
    if
        type(Constants.CREATURE_COOLDOWN_MINUTES) ~= "number"
        or Constants.CREATURE_COOLDOWN_MINUTES < 1
    then
        Constants.CREATURE_COOLDOWN_MINUTES = 10
    end
else
    Constants.CREATURE_COOLDOWN_MINUTES = 10
end

return CreatureRules
