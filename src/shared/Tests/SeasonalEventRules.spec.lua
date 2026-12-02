--!strict

local SeasonalEventRules = require(script.Parent.Parent.SeasonalEventRules)

return function()
    describe("SeasonalEventRules", function()
        it("calculates UTC event windows from the Unix epoch", function()
            local startDate, endDate = SeasonalEventRules.getAnnualWindow(0, 1, 1, 60)

            expect(startDate).to.equal(0)
            expect(endDate).to.equal(60)
        end)

        it("keeps leap-day events on the UTC calendar date", function()
            local januaryFirst2024 = 28_401_120
            local startDate, endDate =
                SeasonalEventRules.getAnnualWindow(januaryFirst2024, 2, 29, 60)

            expect(startDate).to.equal(januaryFirst2024 + 59 * 24 * 60)
            expect(endDate).to.equal(startDate + 60)
        end)

        it("does not roll a February 29 event into March in non-leap years", function()
            local januaryFirst2023 = 27_875_520
            local startDate, endDate =
                SeasonalEventRules.getAnnualWindow(januaryFirst2023, 2, 29, 60)

            expect(startDate).to.equal(nil)
            expect(endDate).to.equal(nil)
        end)

        it("uses leap-aware UTC months for seasonal boundaries", function()
            local januaryFirst2024 = 28_401_120

            expect(SeasonalEventRules.getUtcMonth(januaryFirst2024)).to.equal(1)
            expect(SeasonalEventRules.getUtcMonth(januaryFirst2024 + 59 * 24 * 60)).to.equal(2)
            expect(SeasonalEventRules.getUtcMonth(januaryFirst2024 + 60 * 24 * 60)).to.equal(3)
        end)

        it("requires a quest completion before claiming the event bonus", function()
            local participation = {
                activationId = 123,
                questCompleted = false,
                rewardsClaimed = {},
            }

            expect(SeasonalEventRules.canClaimQuestBonus(participation, 123)).to.equal(false)

            participation.questCompleted = true
            expect(SeasonalEventRules.canClaimQuestBonus(participation, 123)).to.equal(true)
        end)

        it("prevents claiming the event quest bonus more than once", function()
            local participation = {
                activationId = 123,
                questCompleted = true,
                rewardsClaimed = { quest_bonus = true },
            }

            expect(SeasonalEventRules.canClaimQuestBonus(participation, 123)).to.equal(false)
        end)

        it("does not reuse quest completion from an older event activation", function()
            local participation = {
                activationId = 122,
                questCompleted = true,
                rewardsClaimed = {},
            }

            expect(SeasonalEventRules.canClaimQuestBonus(participation, 123)).to.equal(false)
        end)

        it("allows event creature rewards for discovered configured bonus species", function()
            local event = {
                creatureBonuses = { leafling = 1.5 },
            }

            expect(SeasonalEventRules.hasDiscoveredEventCreature(event, { leafling = true })).to.equal(
                true
            )
            expect(SeasonalEventRules.hasDiscoveredEventCreature(event, { bunny = true })).to.equal(
                false
            )
        end)
    end)
end
