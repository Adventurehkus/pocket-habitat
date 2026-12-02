--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local CreatureRules =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CreatureRules"))

return function()
    describe("Creature vitality mechanics -- integrated interactions", function()
        local function makePlayerData()
            return {
                bells = 100,
                inventory = {},
                creatures = {},
                creaturesDiscovered = {},
                questProgress = {},
                questsCompleted = {},
                currentQuest = "q1_gather",
                upgrades = { storage_expansion = 1 },
            }
        end

        it("initializes vitality data for new creatures", function()
            local data = makePlayerData()
            local bunnyDef = Constants.CREATURES.bunny

            local valid = CreatureRules.canFeed(data, bunnyDef.id)
            expect(valid).to.equal(true)

            local creature = data.creatures[bunnyDef.id]
            expect(creature).to.be.ok()
            expect(creature.vitality).to.be.ok()
            expect(type(creature.vitality.healthPercent)).to.equal("number")
            expect(creature.vitality.healthPercent >= 0).to.equal(true)
            expect(type(creature.vitality.healthLevel)).to.equal("number")
            expect(creature.vitality.healthLevel >= 1).to.equal(true)
            expect(type(creature.vitality.wellbeing)).to.equal("number")
            expect(creature.vitality.wellbeing >= 0).to.equal(true)
            expect(type(creature.vitality.hydration)).to.equal("number")
            expect(creature.vitality.hydration >= 0).to.equal(true)
        end)

        it("validates feeding improves health and hydration", function()
            local data = makePlayerData()
            data.creaturesDiscovered["bunny"] = true
            data.inventory["crop_berry"] = 10

            local initialHealth = (data.creatures.bunny.vitality or {}).healthPercent or 100
            local initialHydration = (data.creatures.bunny.vitality or {}).hydration or 100
            local initialWellbeing = (data.creatures.bunny.vitality or {}).wellbeing or 100

            local result, err =
                CreatureRules.validateInteraction(data, "bunny", "feed", os.time() * 1000)

            expect(result).to.be.ok()
            expect(err).to.equal(nil)

            local newHealth = data.creatures.bunny.vitality.healthPercent
            expect(newHealth > initialHealth).to.equal(true)
            expect(newHealth <= 100).to.equal(true)

            local newHydration = data.creatures.bunny.vitality.hydration
            expect(newHydration > initialHydration).to.equal(true)
            expect(newHydration <= 100).to.equal(true)

            local newWellbeing = data.creatures.bunny.vitality.wellbeing
            expect(newWellbeing > initialWellbeing).to.equal(true)
            expect(newWellbeing <= 100).to.equal(true)
        end)

        it("validates nap improves hydration and wellbeing", function()
            local data = makePlayerData()
            data.creatures.bunny = {
                id = "bunny",
                friendshipLevel = 1,
                friendshipXP = 0,
                totalInteractions = 0,
                lastInteractionTime = 0,
                care = {
                    fedCount = 0,
                    totalFeedings = 0,
                    fedDaily = 0,
                    napCount = 0,
                    napDaily = 0,
                },
                vitality = {
                    healthPercent = 50,
                    healthLevel = 1,
                    wellbeing = 40,
                    hydration = 30,
                },
            }

            local initialHydration = data.creatures.bunny.vitality.hydration
            local initialWellbeing = data.creatures.bunny.vitality.wellbeing

            local result, err =
                CreatureRules.validateInteraction(data, "bunny", "nap", os.time() * 1000)

            expect(result).to.be.ok()
            expect(err).to.equal(nil)

            local newHydration = data.creatures.bunny.vitality.hydration
            expect(newHydration > initialHydration).to.equal(true)

            local newWellbeing = data.creatures.bunny.vitality.wellbeing
            expect(newWellbeing > initialWellbeing).to.equal(true)
        end)

        it("validates grooming improves wellbeing", function()
            local data = makePlayerData()
            data.creatures.bunny = {
                id = "bunny",
                friendshipLevel = 1,
                friendshipXP = 0,
                totalInteractions = 0,
                lastInteractionTime = 0,
                care = {
                    fedCount = 0,
                    totalFeedings = 0,
                    fedDaily = 0,
                    groomCount = 0,
                    groomDaily = 0,
                },
                vitality = {
                    healthPercent = 70,
                    healthLevel = 1,
                    wellbeing = 30,
                    hydration = 80,
                },
            }

            local initialWellbeing = data.creatures.bunny.vitality.wellbeing

            local result, err =
                CreatureRules.validateInteraction(data, "bunny", "groom", os.time() * 1000)

            expect(result).to.be.ok()
            expect(err).to.equal(nil)

            local newWellbeing = data.creatures.bunny.vitality.wellbeing
            expect(newWellbeing > initialWellbeing).to.equal(true)
        end)

        it("validates reading improves health and wellbeing", function()
            local data = makePlayerData()
            data.creatures.bunny = {
                id = "bunny",
                friendshipLevel = 1,
                friendshipXP = 0,
                totalInteractions = 0,
                lastInteractionTime = 0,
                care = {
                    fedCount = 0,
                    totalFeedings = 0,
                    fedWeekly = 0,
                    readCount = 0,
                },
                vitality = {
                    healthPercent = 60,
                    healthLevel = 1,
                    wellbeing = 40,
                    hydration = 90,
                },
            }

            local initialHealth = data.creatures.bunny.vitality.healthPercent
            local initialWellbeing = data.creatures.bunny.vitality.wellbeing

            local result, err =
                CreatureRules.validateInteraction(data, "bunny", "read", os.time() * 1000)

            expect(result).to.be.ok()
            expect(err).to.equal(nil)

            local newHealth = data.creatures.bunny.vitality.healthPercent
            expect(newHealth > initialHealth).to.equal(true)

            local newWellbeing = data.creatures.bunny.vitality.wellbeing
            expect(newWellbeing > initialWellbeing).to.equal(true)
        end)

        it("tracks care daily counts for feeding", function()
            local data = makePlayerData()
            data.creaturesDiscovered["bunny"] = true
            data.inventory["crop_berry"] = 10

            for i = 1, 3 do
                local result, _err = CreatureRules.validateInteraction(
                    data,
                    "bunny",
                    "feed",
                    os.time() * 1000 + i * 60_000
                )
                expect(result).to.be.ok()
            end

            expect(data.creatures.bunny.care.fedDaily).to.equal(3)
        end)

        it("tracks care daily counts for nap actions", function()
            local data = makePlayerData()
            data.creatures.bunny = {
                id = "bunny",
                friendshipLevel = 1,
                friendshipXP = 0,
                totalInteractions = 0,
                lastInteractionTime = 0,
                care = {
                    fedCount = 0,
                    totalFeedings = 0,
                    fedDaily = 0,
                    napCount = 0,
                    napDaily = 0,
                },
                vitality = {
                    healthPercent = 80,
                    healthLevel = 1,
                    wellbeing = 50,
                    hydration = 80,
                },
            }

            for i = 1, 2 do
                local result, _err = CreatureRules.validateInteraction(
                    data,
                    "bunny",
                    "nap",
                    os.time() * 1000 + i * 60_000
                )
                expect(result).to.be.ok()
            end

            expect(data.creatures.bunny.care.napDaily).to.equal(2)
        end)

        it("tracks care daily counts for grooming", function()
            local data = makePlayerData()
            data.creatures.bunny = {
                id = "bunny",
                friendshipLevel = 1,
                friendshipXP = 0,
                totalInteractions = 0,
                lastInteractionTime = 0,
                care = {
                    fedCount = 0,
                    totalFeedings = 0,
                    fedDaily = 0,
                    groomCount = 0,
                    groomDaily = 0,
                },
                vitality = {
                    healthPercent = 70,
                    healthLevel = 1,
                    wellbeing = 40,
                    hydration = 90,
                },
            }

            for i = 1, 2 do
                local result, _err = CreatureRules.validateInteraction(
                    data,
                    "bunny",
                    "groom",
                    os.time() * 1000 + i * 60_000
                )
                expect(result).to.be.ok()
            end

            expect(data.creatures.bunny.care.groomDaily).to.equal(2)
        end)
    end)
end
