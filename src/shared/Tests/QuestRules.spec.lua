--!strict
local QuestRules = require(script.Parent.Parent.QuestRules)
local Constants = require(script.Parent.Parent.Constants)

describe("QuestRules — tryClaim logic", function()
    local function makePlayerData()
        return {
            bells = 100,
            inventory = {},
            upgrades = { storage_expansion = 1 },
            creaturesDiscovered = {},
            creatures = {},
            questProgress = {},
            questsCompleted = {},
            currentQuest = "q1_wood",
            legacyPlayQuestCompatibility = false,
        }
    end

    local function setCurrentQuest(data: any, questId: string)
        for _, previousQuestId in ipairs(Constants.QUEST_ORDER) do
            if previousQuestId == questId then
                break
            end
            data.questsCompleted[previousQuestId] = true
        end
        data.currentQuest = questId
    end

    it("prevents claiming non-current quest", function()
        local data = makePlayerData()
        local success, reason = QuestRules.tryClaim(data, "q2_plant")
        expect(success).to.equal(false)
        expect(reason).to.equal("Not current quest")
    end)

    it("prevents claiming incomplete quest", function()
        local data = makePlayerData()
        local success, reason = QuestRules.tryClaim(data, "q1_wood")
        expect(success).to.equal(false)
        expect(reason).to.equal("Quest objectives not met")
    end)

    it("allows claiming completed quest", function()
        local data = makePlayerData()
        local questId = "q1_wood"
        local questDef = Constants.QUESTS[questId]

        data.questProgress[questDef.targetType .. ":" .. questDef.targetItemId] =
            questDef.targetCount

        local success, reason = QuestRules.tryClaim(data, questId)
        expect(success).to.equal(true)
        expect(reason).to.equal(nil)
        expect(data.questsCompleted[questId]).to.equal(true)
    end)

    it("records favorite-toy progress only for discovered creatures", function()
        local data = makePlayerData()

        expect(QuestRules.recordFavoritePlayProgress(data, "bunny")).to.equal(false)
        expect(data.questProgress["favorite_play:bunny"]).to.equal(nil)

        data.creaturesDiscovered.bunny = true
        expect(QuestRules.recordFavoritePlayProgress(data, "bunny")).to.equal(true)
        expect(data.questProgress["favorite_play:bunny"]).to.equal(1)
    end)

    it("allows claiming discover quest", function()
        local data = makePlayerData()
        data.currentQuest = "q6_creature"
        data.creaturesDiscovered["bunny"] = true

        local success = QuestRules.tryClaim(data, "q6_creature")
        expect(success).to.equal(true)
    end)

    it("allows claiming friendship quest (q11_friendship)", function()
        local data = makePlayerData()
        data.currentQuest = "q11_friendship"
        data.creaturesDiscovered["bunny"] = true
        -- Set bunny to friendship level 2
        data.creatures.bunny = {
            friendshipLevel = 2,
            friendshipXP = 200,
            totalInteractions = 5,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }

        local success, reason = QuestRules.tryClaim(data, "q11_friendship")
        expect(success).to.equal(true)
        expect(reason).to.equal(nil)
        expect(data.questsCompleted.q11_friendship).to.equal(true)
        expect(data.currentQuest).to.equal("q12_deep_bond")
        expect(data.bells).to.equal(175) -- 100 + 75 reward
        expect(data.inventory.crop_flower).to.equal(1)
    end)

    it("prevents claiming friendship quest without required friendship level", function()
        local data = makePlayerData()
        data.currentQuest = "q11_friendship"
        data.creaturesDiscovered["bunny"] = true
        -- Bunny at level 1, need level 2
        data.creatures.bunny = {
            friendshipLevel = 1,
            friendshipXP = 50,
            totalInteractions = 3,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }

        local success, reason = QuestRules.tryClaim(data, "q11_friendship")
        expect(success).to.equal(false)
        expect(reason).to.equal("Quest objectives not met")
    end)

    it("prevents claiming friendship quests with undiscovered creatures", function()
        local friendshipData = makePlayerData()
        friendshipData.currentQuest = "q11_friendship"
        friendshipData.creaturesDiscovered.bunny = false
        friendshipData.creatures.bunny = {
            friendshipLevel = 5,
            friendshipXP = 500,
            totalInteractions = 20,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 5, totalFeedings = 5 },
        }

        local success, reason = QuestRules.tryClaim(friendshipData, "q11_friendship")
        expect(success).to.equal(false)
        expect(reason).to.equal("Quest objectives not met")

        local multiData = makePlayerData()
        multiData.currentQuest = "q13_creature_caretaker"
        multiData.creaturesDiscovered.bunny = true
        multiData.creaturesDiscovered.sprite = true
        multiData.creaturesDiscovered.leafling = false
        for _, creatureId in ipairs({ "bunny", "sprite", "leafling" }) do
            multiData.creatures[creatureId] = {
                friendshipLevel = 3,
                friendshipXP = 300,
                totalInteractions = 10,
                lastInteractionTime = os.time() * 1000,
                care = { fedCount = 0, totalFeedings = 0 },
            }
        end

        success, reason = QuestRules.tryClaim(multiData, "q13_creature_caretaker")
        expect(success).to.equal(false)
        expect(reason).to.equal("Quest objectives not met")
    end)

    it("allows claiming deep bond quest (q12_deep_bond)", function()
        local data = makePlayerData()
        data.currentQuest = "q12_deep_bond"
        data.creaturesDiscovered["bunny"] = true
        -- Set bunny to friendship level 5 (max)
        data.creatures.bunny = {
            friendshipLevel = 5,
            friendshipXP = 500,
            totalInteractions = 20,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }

        local success, reason = QuestRules.tryClaim(data, "q12_deep_bond")
        expect(success).to.equal(true)
        expect(reason).to.equal(nil)
        expect(data.questsCompleted.q12_deep_bond).to.equal(true)
        expect(data.currentQuest).to.equal("q13_creature_caretaker")
        expect(data.bells).to.equal(350) -- 100 + 250 reward
        expect(data.inventory.seed_moonflower).to.equal(1)
    end)

    it("allows claiming creature caretaker quest (q13_creature_caretaker)", function()
        local data = makePlayerData()
        data.currentQuest = "q13_creature_caretaker"
        data.creaturesDiscovered["bunny"] = true
        data.creaturesDiscovered["sprite"] = true
        data.creaturesDiscovered["leafling"] = true
        -- Three creatures at friendship level 3
        data.creatures.bunny = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }
        data.creatures.sprite = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }
        data.creatures.leafling = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }

        local success, reason = QuestRules.tryClaim(data, "q13_creature_caretaker")
        expect(success).to.equal(true)
        expect(reason).to.equal(nil)
        expect(data.questsCompleted.q13_creature_caretaker).to.equal(true)
        expect(data.currentQuest).to.equal("q14_playtime")
        expect(data.bells).to.equal(400) -- 100 + 300 reward
        expect(data.inventory.seed_glowcap).to.equal(1)
    end)

    it("prevents claiming creature caretaker quest with insufficient creatures at level", function()
        local data = makePlayerData()
        data.currentQuest = "q13_creature_caretaker"
        data.creaturesDiscovered["bunny"] = true
        data.creaturesDiscovered["sprite"] = true
        -- Only two creatures at level 3, need three
        data.creatures.bunny = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }
        data.creatures.sprite = {
            friendshipLevel = 2,
            friendshipXP = 200,
            totalInteractions = 5,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }

        local success, reason = QuestRules.tryClaim(data, "q13_creature_caretaker")
        expect(success).to.equal(false)
        expect(reason).to.equal("Quest objectives not met")
    end)

    it("rejects quest claim with invalid creatures data", function()
        local data = makePlayerData()
        data.currentQuest = "q11_friendship"
        data.creaturesDiscovered["bunny"] = true
        data.creatures = "not a table"

        local success, reason = QuestRules.tryClaim(data, "q11_friendship")
        expect(success).to.equal(false)
        expect(reason).to.equal("Invalid player data")
    end)

    it("validates all quest definitions have required fields including new types", function()
        for _, questId in ipairs(Constants.QUEST_ORDER) do
            local quest = Constants.QUESTS[questId]
            expect(quest).to.be.ok()
            expect(type(quest.id)).to.equal("string")
            expect(type(quest.title)).to.equal("string")
            expect(type(quest.description)).to.equal("string")
            expect(type(quest.targetType)).to.equal("string")
            expect(QuestRules.validTargets[quest.targetType]).to.equal(true)
            expect(type(quest.targetCount)).to.equal("number")
            expect(quest.targetCount > 0).to.equal(true)
            expect(type(quest.rewardBells)).to.equal("number")
            expect(quest.rewardBells >= 0).to.equal(true)
        end
    end)

    it("validates friendship quest definitions", function()
        local q11 = Constants.QUESTS.q11_friendship
        expect(q11.targetType).to.equal("friendship")
        expect(q11.targetCount).to.equal(2)
        expect(q11.rewardItems[Constants.RESOURCES.CROP_FLOWER]).to.equal(1)

        local q12 = Constants.QUESTS.q12_deep_bond
        expect(q12.targetType).to.equal("friendship")
        expect(q12.targetCount).to.equal(5)
        expect(q12.rewardItems[Constants.RESOURCES.SEED_MOONFLOWER]).to.equal(1)

        local q13 = Constants.QUESTS.q13_creature_caretaker
        expect(q13.targetType).to.equal("friendship_multi")
        expect(q13.targetCount).to.equal(3)
        expect(q13.rewardItems[Constants.RESOURCES.SEED_GLOWCAP]).to.equal(1)
    end)

    it("requires favorite-toy play progress for the playtime quest", function()
        local data = makePlayerData()
        setCurrentQuest(data, "q14_playtime")
        data.creaturesDiscovered.bunny = true
        data.creatures.bunny = {
            friendshipLevel = 1,
            friendshipXP = 0,
            totalInteractions = 5,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0, playCount = 5 },
        }

        local success = QuestRules.tryClaim(data, "q14_playtime")
        expect(success).to.equal(false)

        data.questProgress["favorite_play:bunny"] = 5
        success = QuestRules.tryClaim(data, "q14_playtime")
        expect(success).to.equal(true)
    end)

    it("requires favorite-toy progress from three creatures for the toy collector quest", function()
        local data = makePlayerData()
        setCurrentQuest(data, "q15_toy_collector")
        data.creaturesDiscovered.bunny = true
        data.creaturesDiscovered.sprite = true
        data.creaturesDiscovered.leafling = true
        data.questProgress["favorite_play:bunny"] = 3
        data.questProgress["favorite_play:sprite"] = 3
        data.questProgress["favorite_play:leafling"] = 2
        data.questProgress["favorite_play:unknown"] = 100

        local success = QuestRules.tryClaim(data, "q15_toy_collector")
        expect(success).to.equal(false)

        data.questProgress["favorite_play:leafling"] = 3
        success = QuestRules.tryClaim(data, "q15_toy_collector")
        expect(success).to.equal(true)
    end)

    it("migrates legacy play progress once and then requires favorite-toy progress", function()
        local data = makePlayerData()
        setCurrentQuest(data, "q14_playtime")
        data.legacyPlayQuestCompatibility = true
        data.creaturesDiscovered.bunny = true
        data.questProgress["play:bunny"] = 4
        data.creatures.bunny = { care = { playCount = 4 } }

        expect(QuestRules.migrateLegacyPlayProgress(data)).to.equal(true)
        expect(data.legacyPlayQuestCompatibility).to.equal(false)
        expect(data.questProgress["favorite_play:bunny"]).to.equal(4)

        data.creatures.bunny.care.playCount = 5
        local success = QuestRules.tryClaim(data, "q14_playtime")
        expect(success).to.equal(false)
        data.questProgress["favorite_play:bunny"] = 5
        success = QuestRules.tryClaim(data, "q14_playtime")
        expect(success).to.equal(true)

        setCurrentQuest(data, "q15_toy_collector")
        data.creaturesDiscovered.sprite = true
        data.creaturesDiscovered.leafling = true
        data.creatures.sprite = { care = { playCount = 3 } }
        data.creatures.leafling = { care = { playCount = 3 } }
        success = QuestRules.tryClaim(data, "q15_toy_collector")
        expect(success).to.equal(false)

        data.questProgress["favorite_play:sprite"] = 3
        data.questProgress["favorite_play:leafling"] = 3
        success = QuestRules.tryClaim(data, "q15_toy_collector")
        expect(success).to.equal(true)
    end)

    it("migrates pending legacy play progress after q13 advances to q14", function()
        local data = makePlayerData()
        setCurrentQuest(data, "q13_creature_caretaker")
        data.legacyPlayQuestCompatibility = true
        data.creaturesDiscovered.bunny = true
        data.creaturesDiscovered.sprite = true
        data.creaturesDiscovered.leafling = true
        data.creatures.bunny = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0, playCount = 5 },
        }
        data.creatures.sprite = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }
        data.creatures.leafling = {
            friendshipLevel = 3,
            friendshipXP = 300,
            totalInteractions = 10,
            lastInteractionTime = os.time() * 1000,
            care = { fedCount = 0, totalFeedings = 0 },
        }
        data.questProgress["play:bunny"] = 5

        local success = QuestRules.tryClaim(data, "q13_creature_caretaker")
        expect(success).to.equal(true)
        expect(data.currentQuest).to.equal("q14_playtime")
        expect(data.legacyPlayQuestCompatibility).to.equal(true)

        success = QuestRules.tryClaim(data, "q14_playtime")
        expect(success).to.equal(true)
        expect(data.legacyPlayQuestCompatibility).to.equal(false)
        expect(data.questProgress["favorite_play:bunny"]).to.equal(5)
    end)

    it("keeps legacy play compatibility pending until q14 and clears it after migration", function()
        local shouldMigrate, compatibilityPending =
            QuestRules.resolveLegacyPlayProgressCompatibility("q13_creature_caretaker", nil)
        expect(shouldMigrate).to.equal(false)
        expect(compatibilityPending).to.equal(true)

        shouldMigrate, compatibilityPending =
            QuestRules.resolveLegacyPlayProgressCompatibility("q14_playtime", true)
        expect(shouldMigrate).to.equal(true)
        expect(compatibilityPending).to.equal(false)

        shouldMigrate, compatibilityPending =
            QuestRules.resolveLegacyPlayProgressCompatibility("q16_furniture", true)
        expect(shouldMigrate).to.equal(false)
        expect(compatibilityPending).to.equal(false)
    end)

    it("records and claims furniture quest progress", function()
        local data = makePlayerData()
        setCurrentQuest(data, "q16_furniture")

        local recorded = QuestRules.recordProgress(data.questProgress, "furniture", "bench", 1)
        expect(recorded).to.equal(true)

        local success = QuestRules.tryClaim(data, "q16_furniture")
        expect(success).to.equal(true)
    end)

    it("crosses discrete quarter milestones without repeat notifications", function()
        expect(QuestRules.hasCrossedProgressMilestone(0, 1, 5)).to.equal(false)
        expect(QuestRules.hasCrossedProgressMilestone(0, 2, 5)).to.equal(true)
        expect(QuestRules.hasCrossedProgressMilestone(2, 3, 5)).to.equal(true)
        expect(QuestRules.hasCrossedProgressMilestone(3, 4, 5)).to.equal(true)
        expect(QuestRules.hasCrossedProgressMilestone(4, 5, 5)).to.equal(true)
        expect(QuestRules.hasCrossedProgressMilestone(5, 6, 5)).to.equal(false)
    end)

    it("reports item-specific and discovery objective progress", function()
        local data = makePlayerData()
        data.questProgress = {
            ["gather:wood"] = 2,
            ["gather:stone"] = 1,
        }
        data.creaturesDiscovered = {
            bunny = true,
            leafling = true,
            unknown_creature = true,
        }

        expect(QuestRules.getQuestProgress(data, "q1_wood")).to.equal(2)
        expect(QuestRules.getQuestProgress(data, "q9_leafling")).to.equal(1)
        expect(QuestRules.getQuestProgress(data, "q10_discovery")).to.equal(2)
        expect(QuestRules.getQuestProgress(data, "unknown_quest")).to.equal(nil)

        local claimData = makePlayerData()
        setCurrentQuest(claimData, "q10_discovery")
        claimData.creaturesDiscovered = { unknown_creature = true }
        local claimed = QuestRules.tryClaim(claimData, "q10_discovery")
        expect(claimed).to.equal(false)
    end)

    it("reports friendship and favorite-play progress for discovered creatures only", function()
        local data = makePlayerData()
        data.creaturesDiscovered = {
            bunny = true,
            leafling = true,
            tortoise = false,
            unknown_creature = true,
        }
        data.creatures = {
            bunny = { friendshipLevel = 4, friendshipXP = 0 },
            leafling = { friendshipLevel = 2, friendshipXP = 0 },
            tortoise = { friendshipLevel = 5, friendshipXP = 0 },
            unknown_creature = { friendshipLevel = 5, friendshipXP = 0 },
        }
        data.questProgress = {
            ["favorite_play:bunny"] = 5,
            ["favorite_play:leafling"] = 2,
            ["favorite_play:tortoise"] = 5,
        }

        expect(QuestRules.getQuestProgress(data, "q11_friendship")).to.equal(2)
        expect(QuestRules.getQuestProgress(data, "q13_creature_caretaker")).to.equal(1)
        expect(QuestRules.getQuestProgress(data, "q14_playtime")).to.equal(5)
        expect(QuestRules.getQuestProgress(data, "q15_toy_collector")).to.equal(1)
    end)

    it("includes pending legacy play data without mutating it", function()
        local data = makePlayerData()
        data.legacyPlayQuestCompatibility = true
        data.creaturesDiscovered = { bunny = true }
        data.creatures = { bunny = { care = { playCount = 3 } } }
        data.questProgress = {
            ["play:bunny"] = 4,
            ["favorite_play:bunny"] = 1,
        }

        expect(QuestRules.getQuestProgress(data, "q14_playtime")).to.equal(4)
        expect(QuestRules.getQuestProgress(data, "q15_toy_collector")).to.equal(1)
        expect(data.questProgress["favorite_play:bunny"]).to.equal(1)
    end)

    it("validates upgrade objective levels before display or claim", function()
        local data = makePlayerData()
        data.upgrades.plot_expansion = 2
        expect(QuestRules.getQuestProgress(data, "q8_owned_plots")).to.equal(2)

        data.upgrades.plot_expansion = "3"
        expect(QuestRules.getQuestProgress(data, "q8_owned_plots")).to.equal(nil)
        setCurrentQuest(data, "q8_owned_plots")
        local claimed, reason = QuestRules.tryClaim(data, "q8_owned_plots")
        expect(claimed).to.equal(false)
        expect(reason).to.equal("Invalid upgrade data")
    end)

    it("matches friendship progress display to claim eligibility", function()
        local data = makePlayerData()
        data.creaturesDiscovered = { bunny = true }
        data.creatures = {
            bunny = { friendshipLevel = 2, friendshipXP = "invalid" },
        }
        setCurrentQuest(data, "q11_friendship")

        expect(QuestRules.getQuestProgress(data, "q11_friendship")).to.equal(2)
        local claimed = QuestRules.tryClaim(data, "q11_friendship")
        expect(claimed).to.equal(true)
    end)
end)
