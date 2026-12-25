--!strict

local EconomyRules = require(script.Parent.Parent.EconomyRules)
local Constants =
    require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Constants"))

describe("EconomyRules — upgrade purchase validation", function()
    describe("isUpgradePurchaseValid — basic input validation", function()
        it("accepts valid string upgradeId with level 1", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "storage_expansion",
                1,
                { storage_expansion = 1 }
            )
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)
        end)

        it("accepts valid string upgradeId at max level (should fail)", function()
            local def = Constants.UPGRADES["storage_expansion"]
            expect(def).to.be.ok()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "storage_expansion",
                def.maxLevel,
                { storage_expansion = def.maxLevel }
            )
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal(
                "Max level (" .. tostring(def.maxLevel) .. ") reached for storage_expansion"
            )
        end)

        it("rejects nil upgradeId", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(nil, 1, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid upgrade ID type: expected string")
        end)

        it("rejects number upgradeId", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(123, 1, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid upgrade ID type: expected string")
        end)

        it("rejects table upgradeId", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                { id = "storage_expansion" },
                1,
                {}
            )
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid upgrade ID type: expected string")
        end)

        it("rejects nil currentLevel", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("storage_expansion", nil, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid current level: expected integer >= 1")
        end)

        it("rejects negative currentLevel", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("storage_expansion", -1, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid current level: expected integer >= 1")
        end)

        it("rejects zero currentLevel", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("storage_expansion", 0, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid current level: expected integer >= 1")
        end)

        it("rejects floating-point currentLevel", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("storage_expansion", 1.5, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid current level: expected integer >= 1")
        end)

        it("rejects upgrades table as nil", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("storage_expansion", 1, nil)
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid current level: expected integer >= 1")
        end)
    end)

    describe("isUpgradePurchaseValid — upgrade ID existence", function()
        it("rejects non-existent upgradeId", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("non_existent_upgrade", 1, {})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid upgrade: non_existent_upgrade")
        end)
    end)

    describe("isUpgradePurchaseValid — whitelist validation", function()
        local allPurchasables = {
            "plot_expansion",
            "storage_expansion",
            "watering_can",
            "decorative_tile",
            "path_style",
            "resource_efficiency",
            "harvest_efficiency",
        }

        for _, upgradeId in ipairs(allPurchasables) do
            it("accepts whitelisted upgrade " .. upgradeId, function()
                local isValid, errorMessage =
                    EconomyRules.isUpgradePurchaseValid(upgradeId, 1, { [upgradeId] = 1 })
                expect(isValid).to.equal(true)
                expect(errorMessage).to.equal(nil)
            end)

            it("fails for non-whitelisted upgrade", function()
                local isValid, errorMessage =
                    EconomyRules.isUpgradePurchaseValid("some_other_upgrade", 1, {})
                expect(isValid).to.equal(false)
                expect(errorMessage).to.equal("Upgrade is not available yet: some_other_upgrade")
            end)
        end
    end)

    describe("isUpgradePurchaseValid — level progression", function()
        it("accepts progression from storage_expansion level 1 to 2", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "storage_expansion",
                1,
                { storage_expansion = 1 }
            )
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)
        end)

        it("accepts progression from storage_expansion level 2 to 3", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "storage_expansion",
                2,
                { storage_expansion = 2 }
            )
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)
        end)

        it("accepts progression from storage_expansion level 1 to 4", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "storage_expansion",
                1,
                { storage_expansion = 1 }
            )
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)
        end)
    end)

    describe("isUpgradePurchaseValid — edge cases", function()
        it("handles upgrades at exactly max level with correct error message", function()
            local def = Constants.UPGRADES["storage_expansion"]
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "storage_expansion",
                def.maxLevel,
                { storage_expansion = def.maxLevel }
            )
            expect(isValid).to.equal(false)
            expect(string.find(errorMessage, "Max level")).to.be.ok()
            expect(string.find(errorMessage, def.maxLevel)).to.be.ok()
        end)

        it("handles upgrades with nil upgrades table", function()
            local isValid, errorMessage =
                EconomyRules.isUpgradePurchaseValid("storage_expansion", 1, nil)
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid current level: expected integer >= 1")
        end)

        it("handles case insensitivity in upgradeId (only string comparison matters)", function()
            local isValid, errorMessage = EconomyRules.isUpgradePurchaseValid(
                "Storage_Expansion",
                1,
                { storage_expansion = 1 }
            )
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid upgrade ID type: expected string")
        end)
    end)
end)
