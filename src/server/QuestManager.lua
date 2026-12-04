--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local QuestRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("QuestRules"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local CreatureManager = require(script.Parent:WaitForChild("CreatureManager"))
local SeasonalManager = require(script.Parent:WaitForChild("SeasonalManager"))
local SeasonalEventManager = require(script.Parent:WaitForChild("SeasonalEventManager"))

local QuestManager = {}

-- Sends a quest progress notification when meaningful progress is made toward completing the current quest
-- Notifies every 25% of the progress target, or when reaching the target
local function sendProgressNotification(player: Player, data: any, targetType: string, targetId: string?)
    local currentQuest = data.currentQuest
    if not currentQuest then
        return
    end

    local questDef = Constants.QUESTS[currentQuest]
    if not questDef then
        return
    end

    -- Only notify for the correct quest and target
    if
        questDef.targetType ~= targetType
        or (targetId and questDef.targetItemId and questDef.targetItemId ~= targetId)
    then
        return
    end

    local totalProgress = QuestRules.getProgress(data.questProgress, targetType, targetId) or 0
    local target = questDef.targetCount
    if type(totalProgress) ~= "number" or type(target) ~= "number" or totalProgress >= target then
        return
    end

    -- Calculate progress percentage
    local progressPercent = totalProgress / target

    -- Notify at 25%, 50%, 75%, and 100% milestones
    -- Skip notification if already notified at this percentage
    local previousProgress = math.floor((progressPercent - 0.25) * 4)
    local currentProgress = math.floor(progressPercent * 4)

    local targetName = questDef.itemName or table.concat({
        targetType:sub(1, 1):upper(),
        targetType:sub(2),
    }, "")

    if currentProgress > previousProgress then
        -- Show progress percent or "Complete!"
        local progressText = if totalProgress >= target
            then "Complete!"
            else string.format("Quest progress: %d/%d %s", totalProgress, target, targetName)

        RemoteEvents.Notification:FireClient(
            player,
            progressText
        )
    end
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

        SeasonalEventManager.recordQuestCompletion(player)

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
        CreatureManager.checkDiscoveries(player)

        -- Clear quest progress cache after claim
        data.qmQuestProgressCache = nil

        RemoteEvents.SyncData:FireClient(player, data)

        -- Send completion notification
        local targetName = questDef.itemName or table.concat({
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
                .. targetName .. " x"
                .. tostring(questDef.targetCount)
                .. ")"
        )
        return true, "Success"
    end
end

-- Public helper to check if an action progress applies to the current quest and notify appropriately
function QuestManager.checkAndNotifyProgress(player: Player, targetType: string, targetId: string?): boolean
    local data = DataStoreManager.getSession(player)
    if not data then
        return false
    end

    local success, err = QuestRules.recordProgress(data.questProgress, targetType, targetId, 1)
    if not success then
        return false
    end

    -- Notify player of quest progress milestone
    sendProgressNotification(player, data, targetType, targetId)

    -- If this action qualified for creature discovery or created new discoveries, trigger them
    if targetType == "discover" then
        CreatureManager.checkDiscoveries(player)
    end

    -- Send updated data to client
    RemoteEvents.SyncData:FireClient(player, data)

    return true
end

-- Public helper to check friendship play progress for quests and notify appropriately
function QuestManager.checkPlayProgress(player: Player, creatureId: string, success: boolean): boolean
    local data = DataStoreManager.getSession(player)
    if not data then
        return false
    end

    if success then
        local success, err = QuestRules.recordProgress(data.questProgress, "play", creatureId, 1)
        if not success then
            return false
        end

        -- Notify player of quest progress milestone (play progresses 100% at 100 plays per creature with favorite toy)
        sendProgressNotification(player, data, "play", creatureId)

        -- Trigger discovery check if new creature discovered
        CreatureManager.checkDiscoveries(player)
    else
        -- Only notify on success; failures won't count for quests and can't trigger discovery
    end

    RemoteEvents.SyncData:FireClient(player, data)
    return true
end

return QuestManager
