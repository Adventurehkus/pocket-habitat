--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local QuestRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("QuestRules"))
local CreatureRules =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CreatureRules"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local SeasonalManager = require(script.Parent:WaitForChild("SeasonalManager"))

local QuestManager = {}

local function getCreatureManager()
    return require(script.Parent:WaitForChild("CreatureManager"))
end

local function getSeasonalEventManager()
    return require(script.Parent:WaitForChild("SeasonalEventManager"))
end

local function getNotificationProgress(
    data: any,
    questDef: any,
    targetType: string,
    targetId: string?
): number?
    if
        questDef.targetType ~= targetType
        or (questDef.targetItemId ~= nil and questDef.targetItemId ~= targetId)
    then
        return nil
    end

    if targetType == "friendship" then
        local highestLevel = 0
        for creatureId in pairs(data.creatures) do
            local level, _, reason = CreatureRules.getFriendshipProgress(data, creatureId)
            if level == nil then
                warn("Unable to read friendship progress: " .. tostring(reason))
                return nil
            end
            highestLevel = math.max(highestLevel, level)
        end
        return highestLevel
    elseif targetType == "friendship_multi" then
        local count, reason =
            CreatureRules.getCreaturesAtFriendshipLevel(data, questDef.targetCount)
        if count == nil then
            warn("Unable to read multi-creature friendship progress: " .. tostring(reason))
        end
        return count
    elseif targetType == "play" then
        return QuestRules.getProgress(data.questProgress, "favorite_play", targetId)
    elseif targetType == "play_multi" then
        return QuestRules.getCreatureCountAtProgress(data, "favorite_play", questDef.targetCount)
    end

    local progressTargetId = targetId
    if not questDef.targetItemId and (targetType == "discover" or targetType == "furniture") then
        progressTargetId = nil
    end
    return QuestRules.getProgress(data.questProgress, targetType, progressTargetId)
end

local function getCurrentQuestProgress(data: any, targetType: string, targetId: string?): number?
    local currentQuest = data.currentQuest
    local questDef = if currentQuest then Constants.QUESTS[currentQuest] else nil
    if not questDef then
        return nil
    end
    return getNotificationProgress(data, questDef, targetType, targetId)
end

-- Notifies when an action crosses a quarter milestone or completes the quest.
local function sendProgressNotification(
    player: Player,
    data: any,
    targetType: string,
    targetId: string?,
    previousProgress: number?
)
    local currentQuest = data.currentQuest
    if not currentQuest then
        return
    end

    local questDef = Constants.QUESTS[currentQuest]
    if not questDef then
        return
    end

    local totalProgress = getNotificationProgress(data, questDef, targetType, targetId)
    local target = questDef.targetCount
    if
        type(totalProgress) ~= "number"
        or type(previousProgress) ~= "number"
        or type(target) ~= "number"
        or target < 1
        or totalProgress <= previousProgress
    then
        return
    end

    local completed = previousProgress < target and totalProgress >= target
    if not QuestRules.hasCrossedProgressMilestone(previousProgress, totalProgress, target) then
        return
    end

    local targetName = questDef.itemName
        or table.concat({
            targetType:sub(1, 1):upper(),
            targetType:sub(2),
        }, "")

    local progressText = if completed
        then "Complete!"
        else string.format("Quest progress: %d/%d %s", totalProgress, target, targetName)

    RemoteEvents.Notification:FireClient(player, progressText)
end

function QuestManager.init()
    RemoteEvents.ClaimQuest.OnServerInvoke = function(
        player: Player,
        questId: any
    ): (boolean, string)
        if typeof(questId) ~= "string" then
            return false, "Invalid argument"
        end

        local data = DataStoreManager.getSession(player)
        if not data then
            return false, "No session"
        end

        local questDef = Constants.QUESTS[questId]
        if not questDef then
            return false, "Invalid quest"
        end

        local claimed, claimError = QuestRules.tryClaim(data, questId)
        if not claimed then
            return false, claimError or "Quest claim failed"
        end

        getSeasonalEventManager().recordQuestCompletion(player)

        -- Apply seasonal event bonus to quest rewards
        local baseRewardBells = questDef.rewardBells
        local combinedConfig = SeasonalManager.getCombinedConfig(player)
        local seasonConfig = SeasonalManager.getCurrentSeasonConfig(player)
        local seasonExtraBells = seasonConfig.questRewards.extraBells or 0
        local finalRewardBells = math.floor(
            baseRewardBells * (combinedConfig.questRewards.multiplier or 1)
        ) + seasonExtraBells

        -- If bonus was applied, adjust the Bells granted
        if finalRewardBells ~= baseRewardBells then
            local bonus = finalRewardBells - baseRewardBells
            data.bells += bonus
        end

        -- Quest rewards (especially seeds) may satisfy creature discovery requirements.
        -- Trigger discovery check so new creatures spawn immediately rather than waiting
        -- for the player's next gameplay action.
        getCreatureManager().checkDiscoveries(player)

        -- Clear quest progress cache after claim
        data.qmQuestProgressCache = nil

        RemoteEvents.SyncData:FireClient(player, data)

        -- Send completion notification
        local targetName = questDef.itemName
            or table.concat({
                questDef.targetType:sub(1, 1):upper(),
                questDef.targetType:sub(2),
            }, "")
        RemoteEvents.Notification:FireClient(
            player,
            "Completed quest: "
                .. questDef.title
                .. " (+ "
                .. tostring(finalRewardBells)
                .. " Bells)! "
                .. "(Goal: "
                .. targetName
                .. " x"
                .. tostring(questDef.targetCount)
                .. ")"
        )
        return true, "Success"
    end
end

-- Public helper to check if an action progress applies to the current quest and notify appropriately
function QuestManager.checkAndNotifyProgress(
    player: Player,
    targetType: string,
    targetId: string?,
    amount: number?
): boolean
    local data = DataStoreManager.getSession(player)
    if not data then
        return false
    end

    local previousProgress = getCurrentQuestProgress(data, targetType, targetId)
    local recorded =
        QuestRules.recordProgress(data.questProgress, targetType, targetId, amount or 1)
    if not recorded then
        return false
    end

    -- Notify player of quest progress milestone
    sendProgressNotification(player, data, targetType, targetId, previousProgress)

    -- Send updated data to client
    RemoteEvents.SyncData:FireClient(player, data)

    return true
end

function QuestManager.getCurrentProgress(
    player: Player,
    targetType: string,
    targetId: string?
): number?
    local data = DataStoreManager.getSession(player)
    if not data then
        return nil
    end
    return getCurrentQuestProgress(data, targetType, targetId)
end

function QuestManager.notifyProgress(
    player: Player,
    targetType: string,
    targetId: string?,
    previousProgress: number?
): boolean
    local data = DataStoreManager.getSession(player)
    if not data then
        return false
    end

    sendProgressNotification(player, data, targetType, targetId, previousProgress)
    return true
end

-- Records favorite-toy play progress separately from all valid play actions.
function QuestManager.checkPlayProgress(
    player: Player,
    creatureId: string,
    isFavoriteToy: boolean
): boolean
    local data = DataStoreManager.getSession(player)
    if not data then
        return false
    end

    if not isFavoriteToy then
        return true
    end

    local currentQuest = data.currentQuest
    local questDef = if currentQuest then Constants.QUESTS[currentQuest] else nil
    local currentTargetType = if questDef
            and (questDef.targetType == "play" or questDef.targetType == "play_multi")
        then questDef.targetType
        else nil
    local previousProgress = if currentTargetType
        then getCurrentQuestProgress(data, currentTargetType, creatureId)
        else nil

    local favoritePlayProgress =
        QuestRules.getProgress(data.questProgress, "favorite_play", creatureId)
    if favoritePlayProgress == nil then
        return false
    end
    if favoritePlayProgress < 100 then
        local recorded =
            QuestRules.recordProgress(data.questProgress, "favorite_play", creatureId, 1)
        if not recorded then
            return false
        end
    end

    if currentTargetType then
        sendProgressNotification(player, data, currentTargetType, creatureId, previousProgress)
    end

    RemoteEvents.SyncData:FireClient(player, data)
    return true
end

return QuestManager
