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

        RemoteEvents.SyncData:FireClient(player, data)
        RemoteEvents.Notification:FireClient(
            player,
            "Completed quest: "
                .. questDef.title
                .. " (+ "
                .. tostring(finalRewardBells)
                .. " Bells)!"
        )
        return true, "Success"
    end
end

return QuestManager
