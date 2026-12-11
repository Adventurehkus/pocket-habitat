--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local EconomyRules = require(Shared:WaitForChild("EconomyRules"))
local CreatureRules = require(Shared:WaitForChild("CreatureRules"))

local QuestRules = {}

local validTargets = table.freeze({
    gather = true,
    plant = true,
    water = true,
    harvest = true,
    discover = true,
    upgrade = true,
    friendship = true,
    friendship_multi = true,
    play = true,
    play_multi = true,
    favorite_play = true,
    furniture = true,
    vitality = true,
    vitality_multi = true,
})
QuestRules.validTargets = validTargets

local function isInteger(value: any, allowZero: boolean): boolean
    return type(value) == "number"
        and value == value
        and value > -math.huge
        and value < math.huge
        and value % 1 == 0
        and (if allowZero then value >= 0 else value > 0)
end

local function getUpgradeLevel(data: any, upgradeId: any): number?
    if type(data) ~= "table" or type(data.upgrades) ~= "table" or type(upgradeId) ~= "string" then
        return nil
    end

    local upgradeDef = Constants.UPGRADES[upgradeId]
    if not upgradeDef then
        return nil
    end

    local level = data.upgrades[upgradeId]
    if level == nil then
        level = 1
    end
    if not isInteger(level, false) or level > upgradeDef.maxLevel then
        return nil
    end
    return level
end

local function progressKey(targetType: any, targetId: any?): string?
    if type(targetType) ~= "string" or not validTargets[targetType] then
        return nil
    end
    if targetId ~= nil then
        if
            type(targetId) ~= "string"
            or targetId == ""
            or #targetId > 64
            or not string.match(targetId, "^[%w_%-]+$")
        then
            return nil
        end
    end
    return targetType .. ":" .. (targetId or "")
end

local function isValidProgressValue(targetType: string, targetId: string?, value: number): boolean
    if targetType == "upgrade" then
        local upgradeDef = if targetId then Constants.UPGRADES[targetId] else nil
        return upgradeDef ~= nil and value <= upgradeDef.maxLevel
    end
    if targetType == "friendship" or targetType == "friendship_multi" then
        return value <= Constants.CREATURE_FRIENDSHIP.MAX_LEVEL
    end
    if targetType == "play" or targetType == "play_multi" or targetType == "favorite_play" then
        return value <= 100 -- Reasonable cap for play actions
    end
    if targetType == "vitality" or targetType == "vitality_multi" then
        return value <= 100 -- Vitality is tracked in percentages
    end
    return true
end

function QuestRules.isValidProgress(progress: any): boolean
    if type(progress) ~= "table" then
        return false
    end

    for key, value in pairs(progress) do
        if type(key) ~= "string" or #key == 0 or #key > 128 or not isInteger(value, true) then
            return false
        end
        local separator = string.find(key, ":", 1, true)
        if not separator or string.find(key, ":", separator + 1, true) then
            return false
        end
        local targetType = string.sub(key, 1, separator - 1)
        local targetId = string.sub(key, separator + 1)
        local normalizedTargetId = if targetId == "" then nil else targetId
        if
            progressKey(targetType, normalizedTargetId) ~= key
            or not isValidProgressValue(targetType, normalizedTargetId, value)
        then
            return false
        end
    end

    return true
end

function QuestRules.recordProgress(
    progress: any,
    targetType: any,
    targetId: any?,
    amount: any
): boolean
    local key = progressKey(targetType, targetId)
    if not key or not QuestRules.isValidProgress(progress) or not isInteger(amount, false) then
        return false
    end

    local total = (progress[key] or 0) + amount
    if not isInteger(total, true) or not isValidProgressValue(targetType, targetId, total) then
        return false
    end

    progress[key] = total
    return true
end

function QuestRules.setProgress(
    progress: any,
    targetType: any,
    targetId: any?,
    amount: any
): boolean
    local key = progressKey(targetType, targetId)
    if
        not key
        or not QuestRules.isValidProgress(progress)
        or not isInteger(amount, true)
        or not isValidProgressValue(targetType, targetId, amount)
    then
        return false
    end

    progress[key] = amount
    return true
end

function QuestRules.getProgress(progress: any, targetType: any, targetId: any?): number?
    local key = progressKey(targetType, targetId)
    if not key or not QuestRules.isValidProgress(progress) then
        return nil
    end
    if targetId ~= nil then
        return progress[key] or 0
    end

    local total = 0
    local prefix = targetType .. ":"
    for currentKey, amount in pairs(progress) do
        if string.sub(currentKey, 1, #prefix) == prefix then
            total += amount
            if not isInteger(total, true) then
                return nil
            end
        end
    end
    return total
end

function QuestRules.recordFavoritePlayProgress(data: any, creatureId: any): boolean
    if
        type(data) ~= "table"
        or type(data.creaturesDiscovered) ~= "table"
        or type(creatureId) ~= "string"
        or Constants.CREATURES[creatureId] == nil
        or data.creaturesDiscovered[creatureId] ~= true
    then
        return false
    end

    local progress = QuestRules.getProgress(data.questProgress, "favorite_play", creatureId)
    if progress == nil then
        return false
    end
    if progress >= 100 then
        return true
    end
    return QuestRules.recordProgress(data.questProgress, "favorite_play", creatureId, 1)
end

function QuestRules.getCreatureCountAtProgress(
    data: any,
    targetType: any,
    targetCount: any
): number?
    if
        type(data) ~= "table"
        or type(data.creaturesDiscovered) ~= "table"
        or not QuestRules.isValidProgress(data.questProgress)
        or type(targetType) ~= "string"
        or targetType ~= "favorite_play"
        or not isInteger(targetCount, false)
    then
        return nil
    end

    local count = 0
    for creatureId, discovered in pairs(data.creaturesDiscovered) do
        if discovered == true and Constants.CREATURES[creatureId] ~= nil then
            local progress = QuestRules.getProgress(data.questProgress, targetType, creatureId)
            if progress == nil then
                return nil
            end
            if progress >= targetCount then
                count += 1
            end
        end
    end
    return count
end

local function getFavoritePlayProgress(
    data: any,
    creatureId: string,
    includeLegacy: boolean
): number?
    local favoriteProgress = QuestRules.getProgress(data.questProgress, "favorite_play", creatureId)
    if favoriteProgress == nil or not includeLegacy then
        return favoriteProgress
    end
    if type(data.creatures) ~= "table" then
        return nil
    end

    local legacyProgress = QuestRules.getProgress(data.questProgress, "play", creatureId)
    if legacyProgress == nil then
        return nil
    end

    local playCount = 0
    local creature = data.creatures[creatureId]
    if type(creature) == "table" and type(creature.care) == "table" then
        local savedPlayCount = creature.care.playCount
        if savedPlayCount ~= nil then
            if not isInteger(savedPlayCount, true) then
                return nil
            end
            playCount = savedPlayCount
        end
    end

    local migratedProgress = math.min(math.max(legacyProgress, playCount), 100)
    return math.max(favoriteProgress, migratedProgress)
end

function QuestRules.getQuestProgress(data: any, questId: any): number?
    if
        type(data) ~= "table"
        or type(questId) ~= "string"
        or not QuestRules.isValidProgress(data.questProgress)
    then
        return nil
    end

    local questDef = Constants.QUESTS[questId]
    if not questDef then
        return nil
    end

    local targetType = questDef.targetType
    if targetType == "discover" then
        local discovered = data.creaturesDiscovered
        if type(discovered) ~= "table" then
            return nil
        end
        if questDef.targetItemId then
            return if discovered[questDef.targetItemId] == true then 1 else 0
        end

        local count = 0
        for creatureId, isDiscovered in pairs(discovered) do
            if isDiscovered == true and Constants.CREATURES[creatureId] ~= nil then
                count += 1
            end
        end
        return count
    elseif targetType == "upgrade" then
        local level = getUpgradeLevel(data, questDef.targetItemId)
        if level == nil or not isInteger(questDef.targetCount, false) then
            return nil
        end
        return math.min(level, questDef.targetCount)
    elseif targetType == "friendship" then
        if type(data.creatures) ~= "table" or type(data.creaturesDiscovered) ~= "table" then
            return nil
        end

        local highestLevel = 0
        for creatureId, isDiscovered in pairs(data.creaturesDiscovered) do
            if isDiscovered == true and Constants.CREATURES[creatureId] ~= nil then
                local creature = data.creatures[creatureId]
                if type(creature) == "table" and isInteger(creature.friendshipLevel, true) then
                    highestLevel = math.max(highestLevel, creature.friendshipLevel)
                end
            end
        end
        if not isInteger(questDef.targetCount, false) then
            return nil
        end
        return math.min(highestLevel, questDef.targetCount)
    elseif targetType == "friendship_multi" then
        local count = CreatureRules.getCreaturesAtFriendshipLevel(data, questDef.targetCount)
        if count == nil or not isInteger(questDef.targetCount, false) then
            return nil
        end
        return math.min(count, questDef.targetCount)
    elseif targetType == "play" then
        if
            type(data.creaturesDiscovered) ~= "table"
            or not isInteger(questDef.targetCount, false)
        then
            return nil
        end

        local includeLegacy = data.legacyPlayQuestCompatibility == true
            and (questId == "q14_playtime" or questId == "q15_toy_collector")
        local highestProgress = 0
        for creatureId, isDiscovered in pairs(data.creaturesDiscovered) do
            if isDiscovered == true and Constants.CREATURES[creatureId] ~= nil then
                local progress = getFavoritePlayProgress(data, creatureId, includeLegacy)
                if progress == nil then
                    return nil
                end
                highestProgress = math.max(highestProgress, progress)
            end
        end
        return math.min(highestProgress, questDef.targetCount)
    elseif targetType == "vitality" then
        if type(data.creatures) ~= "table" or type(data.creaturesDiscovered) ~= "table" then
            return nil
        end

        local maxVitality = 0
        for creatureId, isDiscovered in pairs(data.creaturesDiscovered) do
            if isDiscovered == true and Constants.CREATURES[creatureId] ~= nil then
                local creature = data.creatures[creatureId]
                if type(creature) == "table" and creature.vitality then
                    local wellbeing = creature.vitality.wellbeing or 0
                    local hydration = creature.vitality.hydration or 0
                    local health = creature.vitality.healthPercent or 0

                    local maxCritterVitality = math.max(wellbeing, health, hydration)
                    maxVitality = math.max(maxVitality, maxCritterVitality)
                end
            end
        end
        if not isInteger(questDef.targetCount, false) then
            return nil
        end
        return math.min(math.floor(maxVitality), questDef.targetCount)
    elseif targetType == "vitality_multi" then
        if type(data.creatures) ~= "table" or type(data.creaturesDiscovered) ~= "table" then
            return nil
        end

        local healthyCreatures = 0
        for creatureId, isDiscovered in pairs(data.creaturesDiscovered) do
            if isDiscovered == true and Constants.CREATURES[creatureId] ~= nil then
                local creature = data.creatures[creatureId]
                if type(creature) == "table" and creature.vitality then
                    local wellbeing = creature.vitality.wellbeing or 0
                    local health = creature.vitality.healthPercent or 0

                    if health >= 50 and wellbeing >= 40 then
                        healthyCreatures += 1
                    end
                end
            end
        end
        if not isInteger(questDef.targetCount, false) then
            return nil
        end
        return math.min(healthyCreatures, questDef.targetCount)
    elseif targetType == "play_multi" then
        if
            type(data.creaturesDiscovered) ~= "table"
            or not isInteger(questDef.targetCount, false)
        then
            return nil
        end

        local includeLegacy = data.legacyPlayQuestCompatibility == true
            and (questId == "q14_playtime" or questId == "q15_toy_collector")
        local count = 0
        for creatureId, isDiscovered in pairs(data.creaturesDiscovered) do
            if isDiscovered == true and Constants.CREATURES[creatureId] ~= nil then
                local progress = getFavoritePlayProgress(data, creatureId, includeLegacy)
                if progress == nil then
                    return nil
                end
                if progress >= questDef.targetCount then
                    count += 1
                end
            end
        end
        return math.min(count, questDef.targetCount)
    end

    return QuestRules.getProgress(data.questProgress, targetType, questDef.targetItemId)
end

function QuestRules.resolveLegacyPlayProgressCompatibility(
    currentQuest: string?,
    compatibility: boolean?
): (boolean, boolean)
    local currentQuestIndex = if currentQuest
        then table.find(Constants.QUEST_ORDER, currentQuest)
        else nil
    local playtimeQuestIndex = table.find(Constants.QUEST_ORDER, "q14_playtime")
    local toyCollectorQuestIndex = table.find(Constants.QUEST_ORDER, "q15_toy_collector")

    if not currentQuestIndex or not playtimeQuestIndex or not toyCollectorQuestIndex then
        return false, false
    end

    local eligibleForCompatibility = if compatibility == nil
        then currentQuestIndex <= toyCollectorQuestIndex
        else compatibility and currentQuestIndex <= toyCollectorQuestIndex
    local isLegacyPlayQuest = currentQuest == "q14_playtime" or currentQuest == "q15_toy_collector"
    local shouldMigrate = eligibleForCompatibility and isLegacyPlayQuest
    local compatibilityPending = eligibleForCompatibility and currentQuestIndex < playtimeQuestIndex
    return shouldMigrate, compatibilityPending
end

function QuestRules.migrateLegacyPlayProgress(data: any): boolean
    if
        type(data) ~= "table"
        or type(data.creatures) ~= "table"
        or type(data.creaturesDiscovered) ~= "table"
        or not QuestRules.isValidProgress(data.questProgress)
    then
        return false
    end

    local migratedProgress = table.clone(data.questProgress)
    for creatureId in pairs(Constants.CREATURES) do
        if data.creaturesDiscovered[creatureId] == true then
            local progress = QuestRules.getProgress(migratedProgress, "play", creatureId)
            local creature = data.creatures[creatureId]
            local playCount = 0
            if type(creature) == "table" and type(creature.care) == "table" then
                local savedPlayCount = creature.care.playCount
                if savedPlayCount ~= nil then
                    if not isInteger(savedPlayCount, true) then
                        return false
                    end
                    playCount = savedPlayCount
                end
            end
            local favoritePlayProgress =
                QuestRules.getProgress(migratedProgress, "favorite_play", creatureId)
            if progress == nil or favoritePlayProgress == nil then
                return false
            end
            local legacyProgress = math.min(math.max(progress, playCount), 100)
            if legacyProgress > favoritePlayProgress then
                local recorded = QuestRules.setProgress(
                    migratedProgress,
                    "favorite_play",
                    creatureId,
                    legacyProgress
                )
                if not recorded then
                    return false
                end
            end
        end
    end

    data.questProgress = migratedProgress
    data.legacyPlayQuestCompatibility = false
    return true
end

function QuestRules.hasCrossedProgressMilestone(
    previousProgress: number,
    currentProgress: number,
    targetCount: number
): boolean
    if
        not isInteger(previousProgress, true)
        or not isInteger(currentProgress, true)
        or not isInteger(targetCount, false)
        or currentProgress <= previousProgress
    then
        return false
    end

    for milestone = 1, 3 do
        local threshold = math.ceil(targetCount * milestone / 4)
        if previousProgress < threshold and currentProgress >= threshold then
            return true
        end
    end

    return previousProgress < targetCount and currentProgress >= targetCount
end

function QuestRules.isComplete(progress: any, questDef: any): boolean
    if
        type(questDef) ~= "table"
        or not isInteger(questDef.targetCount, false)
        or not progressKey(questDef.targetType, questDef.targetItemId)
    then
        return false
    end

    if questDef.targetType == "friendship" then
        -- For friendship quests, we check the creature friendship levels from player data
        -- This will be validated in tryClaim where we have access to full player data
        return true -- Delegate to tryClaim for actual validation
    end

    if questDef.targetType == "friendship_multi" then
        -- For friendship_multi quests, we check how many creatures are at target level
        -- This will be validated in tryClaim where we have access to full player data
        return true -- Delegate to tryClaim for actual validation
    end

    if questDef.targetType == "play" or questDef.targetType == "play_multi" then
        -- For play quests, we check play progress from player data
        -- This will be validated in tryClaim where we have access to full player data
        return true -- Delegate to tryClaim for actual validation
    end

    if questDef.targetType == "vitality" or questDef.targetType == "vitality_multi" then
        -- For vitality quests, validation will be processed in tryClaim where we have player data
        return true -- Delegate to tryClaim
    end

    local current = QuestRules.getProgress(progress, questDef.targetType, questDef.targetItemId)
    return current ~= nil and current >= questDef.targetCount
end

function QuestRules.nextQuest(questsCompleted: any): string?
    if type(questsCompleted) ~= "table" then
        return nil
    end

    for _, questId in ipairs(Constants.QUEST_ORDER) do
        if questsCompleted[questId] ~= true then
            return questId
        end
    end

    return nil
end

function QuestRules.tryClaim(data: any, questId: any): (boolean, string?)
    if
        type(data) ~= "table"
        or type(data.questsCompleted) ~= "table"
        or type(data.inventory) ~= "table"
        or type(data.upgrades) ~= "table"
        or type(data.creaturesDiscovered) ~= "table"
        or type(data.creatures) ~= "table"
        or not QuestRules.isValidProgress(data.questProgress)
        or not isInteger(data.bells, true)
    then
        return false, "Invalid player data"
    end
    if
        type(questId) ~= "string"
        or data.currentQuest ~= questId
        or QuestRules.nextQuest(data.questsCompleted) ~= questId
    then
        return false, "Not current quest"
    end
    if data.questsCompleted[questId] then
        return false, "Already completed"
    end

    local questDef = Constants.QUESTS[questId]
    if not questDef then
        return false, "Invalid quest"
    end
    if
        data.legacyPlayQuestCompatibility == true
        and (questId == "q14_playtime" or questId == "q15_toy_collector")
        and not QuestRules.migrateLegacyPlayProgress(data)
    then
        return false, "Invalid legacy play progress"
    end

    local completed = false
    if questDef.targetType == "discover" then
        if questDef.targetItemId then
            completed = data.creaturesDiscovered[questDef.targetItemId] == true
        else
            local discoveredCount = 0
            for creatureId, discovered in pairs(data.creaturesDiscovered) do
                if discovered == true and Constants.CREATURES[creatureId] ~= nil then
                    discoveredCount += 1
                end
            end
            completed = discoveredCount >= questDef.targetCount
        end
    elseif questDef.targetType == "upgrade" then
        local upgradeId = questDef.targetItemId
        local level = getUpgradeLevel(data, upgradeId)
        if level == nil then
            return false, "Invalid upgrade data"
        end
        completed = level >= questDef.targetCount
    elseif questDef.targetType == "friendship" then
        -- Check if any creature has reached the target friendship level
        local targetLevel = questDef.targetCount
        local count, err = CreatureRules.getCreaturesAtFriendshipLevel(data, targetLevel)
        if not count or err then
            return false, err or "Invalid friendship data"
        end
        completed = count >= 1
    elseif questDef.targetType == "friendship_multi" then
        -- Check if targetCount different creatures have reached the target friendship level
        local targetLevel = questDef.targetCount
        local count, err = CreatureRules.getCreaturesAtFriendshipLevel(data, targetLevel)
        if not count or err then
            return false, err or "Invalid friendship data"
        end
        completed = count >= questDef.targetCount
    elseif questDef.targetType == "vitality" then
        -- Check if any creature has reached the target vitality percentage
        local targetPercent = questDef.targetCount
        local hasVitality = false
        for creatureId, discovered in pairs(data.creaturesDiscovered) do
            if discovered == true and Constants.CREATURES[creatureId] ~= nil then
                local creature = data.creatures[creatureId]
                if type(creature) == "table" and creature.vitality then
                    local maxVitality = math.max(
                        creature.vitality.wellbeing or 0,
                        creature.vitality.hydration or 0,
                        creature.vitality.healthPercent or 0
                    )
                    if maxVitality >= targetPercent then
                        hasVitality = true
                        break
                    end
                end
            end
        end
        completed = hasVitality
    elseif questDef.targetType == "vitality_multi" then
        -- Check if targetCount creatures have healthy vitality (health >= 50%, wellbeing >= 40%)
        local maxForMulti = questDef.targetCount
        local healthyCreatures = 0
        for creatureId, discovered in pairs(data.creaturesDiscovered) do
            if discovered == true and Constants.CREATURES[creatureId] ~= nil then
                local creature = data.creatures[creatureId]
                if type(creature) == "table" and creature.vitality then
                    local wellbeing = creature.vitality.wellbeing or 0
                    local health = creature.vitality.healthPercent or 0

                    if health >= 50 and wellbeing >= 40 then
                        healthyCreatures += 1
                        if healthyCreatures >= maxForMulti then
                            break
                        end
                    end
                end
            end
        end
        completed = healthyCreatures >= maxForMulti
    elseif questDef.targetType == "play" then
        local targetCount = questDef.targetCount
        local count = QuestRules.getCreatureCountAtProgress(data, "favorite_play", targetCount)
        if count == nil then
            return false, "Invalid play progress"
        end
        completed = count >= 1
    elseif questDef.targetType == "play_multi" then
        local targetCount = questDef.targetCount
        local count = QuestRules.getCreatureCountAtProgress(data, "favorite_play", targetCount)
        if count == nil then
            return false, "Invalid play progress"
        end
        completed = count >= questDef.targetCount
    else
        completed = QuestRules.isComplete(data.questProgress, questDef)
    end

    if not completed then
        return false, "Quest objectives not met"
    end

    local rewardItems = questDef.rewardItems or {}
    if type(rewardItems) ~= "table" then
        return false, "Invalid quest rewards"
    end
    local projectedInventory = table.clone(data.inventory)
    for itemId, amount in pairs(rewardItems) do
        local canAdd, reason =
            EconomyRules.canAddItem(projectedInventory, data.upgrades, itemId, amount)
        if not canAdd then
            return false, reason or "Quest reward unavailable"
        end
        projectedInventory[itemId] = (projectedInventory[itemId] or 0) + amount
    end

    local rewardBells = questDef.rewardBells
    if not isInteger(rewardBells, false) or not isInteger(data.bells + rewardBells, true) then
        return false, "Invalid quest reward"
    end

    for itemId, amount in pairs(rewardItems) do
        data.inventory[itemId] = (data.inventory[itemId] or 0) + amount
    end
    data.bells += rewardBells
    data.questsCompleted[questId] = true
    data.currentQuest = QuestRules.nextQuest(data.questsCompleted)
    return true, nil
end

return QuestRules
