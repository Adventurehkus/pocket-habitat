--!strict

local Constants = require(script.Parent.Parent.Constants)
local PathStyleRules = require(script.Parent.Parent.PathStyleRules)

describe("PathStyleRules", function()
    it("provides one style per purchasable path level", function()
        local pathStyle = Constants.UPGRADES.path_style

        expect(pathStyle.maxLevel).to.equal(PathStyleRules.getStyleCount())
        for level = 1, pathStyle.maxLevel do
            expect(PathStyleRules.getStyle(level)).to.be.ok()
        end
    end)

    it("rejects invalid path style levels", function()
        expect(PathStyleRules.getStyle(0)).to.equal(nil)
        expect(PathStyleRules.getStyle(1.5)).to.equal(nil)
        expect(PathStyleRules.getStyle(math.huge)).to.equal(nil)
        expect(PathStyleRules.getStyle(Constants.UPGRADES.path_style.maxLevel + 1)).to.equal(nil)
        expect(PathStyleRules.getStyle(-1)).to.equal(nil)
        expect(PathStyleRules.getStyle("1")).to.equal(nil)
        expect(PathStyleRules.getStyle(nil)).to.equal(nil)
    end)

    it("returns valid style objects for valid levels", function()
        for level = 1, Constants.UPGRADES.path_style.maxLevel do
            local style = PathStyleRules.getStyle(level)
            expect(style).to.be.ok()
            expect(type(style)).to.equal("table")
            expect(type(style.name)).to.equal("string")
            expect(style.name).to.be.ok()
        end
    end)

    it("extracts style name correctly from style object", function()
        local style = PathStyleRules.getStyle(1)
        expect(style.name).to.equal("Sandstone")

        style = PathStyleRules.getStyle(2)
        expect(style.name).to.equal("Mossy Slate")

        style = PathStyleRules.getStyle(3)
        expect(style.name).to.equal("Cedar Boardwalk")

        style = PathStyleRules.getStyle(4)
        expect(style.name).to.equal("Crystal Path")
    end)

    it("returns style 0 as nil reference", function()
        local style = PathStyleRules.getStyle(0)
        expect(style).to.equal(nil)
    end)

    it("returns nil for floating-point level numbers", function()
        expect(PathStyleRules.getStyle(2.5)).to.equal(nil)
        expect(PathStyleRules.getStyle(3.0)).to.equal(nil)
    end)

    it("returns nil for negative level numbers", function()
        expect(PathStyleRules.getStyle(-1)).to.equal(nil)
        expect(PathStyleRules.getStyle(-5.5)).to.equal(nil)
    end)

    it("returns nil for non-numeric inputs", function()
        expect(PathStyleRules.getStyle("1")).to.equal(nil)
        expect(PathStyleRules.getStyle(nil)).to.equal(nil)
        expect(PathStyleRules.getStyle({})).to.equal(nil)
        expect(PathStyleRules.getStyle(true)).to.equal(nil)
        expect(PathStyleRules.getStyle(false)).to.equal(nil)
    end)

    it("supports style count reporting correctly", function()
        local styleCount = PathStyleRules.getStyleCount()
        expect(type(styleCount)).to.equal("number")
        expect(styleCount).to.equal(Constants.UPGRADES.path_style.maxLevel)
    end)

    it("matches all purchasable levels to existing style mappings", function()
        local maxLevel = Constants.UPGRADES.path_style.maxLevel
        for level = 1, maxLevel do
            local style = PathStyleRules.getStyle(level)
            expect(style).to.be.ok()
            expect(style.name).to.be.ok()
        end
    end)
end)

describe("PathStyleRules — purchase validation", function()
    describe("isUpgradePurchaseValid basic validation", function()
        it("accepts valid positive integer level", function()
            local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(1)
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(4)
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)
        end)

        it("rejects non-numeric input", function()
            local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid("1")
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid level: expected number, got string")

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(nil)
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid level: expected number, got nil")

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid({})
            expect(isValid).to.equal(false)
            expect(errorMessage).to.equal("Invalid level: expected number, got table")

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(true)
            expect(isValid).to.equal(false)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(false)
            expect(isValid).to.equal(false)
        end)

        it("rejects zero and negative levels", function()
            local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(0)
            expect(isValid).to.equal(false)
            expect(string.find(errorMessage, "at least 1") ~= nil).to.equal(true)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(-1)
            expect(isValid).to.equal(false)
            expect(string.find(errorMessage, "at least 1") ~= nil).to.equal(true)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(-100)
            expect(isValid).to.equal(false)
            expect(string.find(errorMessage, "at least 1") ~= nil).to.equal(true)
        end)

        it("rejects floating-point levels", function()
            local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(1.5)
            expect(isValid).to.equal(false)
            expect(string.find(errorMessage, "integer") ~= nil).to.equal(true)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(2.99)
            expect(isValid).to.equal(false)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(0.5)
            expect(isValid).to.equal(false)
        end)

        it("rejects levels beyond available styles", function()
            local maxLevel = Constants.UPGRADES.path_style.maxLevel
            local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(maxLevel + 1)
            expect(isValid).to.equal(false)
            expect(string.find(errorMessage, "maximum") ~= nil).to.equal(true)
            expect(string.find(errorMessage, "available") ~= nil).to.equal(true)

            isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(maxLevel + 10)
            expect(isValid).to.equal(false)
        end)

        it("accepts the maximum valid level", function()
            local maxLevel = Constants.UPGRADES.path_style.maxLevel
            local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(maxLevel)
            expect(isValid).to.equal(true)
            expect(errorMessage).to.equal(nil)
        end)
    end)

    describe("isUpgradePurchaseValid integration scenarios", function()
        it("validates sequential upgrade levels", function()
            -- Should pass for all valid levels
            for level = 1, Constants.UPGRADES.path_style.maxLevel do
                local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(level)
                expect(isValid).to.equal(true, "Level " .. tostring(level) .. " should be valid")
                expect(errorMessage).to.equal(
                    nil,
                    "Level " .. tostring(level) .. " should have no error message"
                )
            end
        end)

        it("responds differently to invalid vs valid levels", function()
            -- Mix of valid and invalid levels to ensure different responses
            local testCases = {
                { 1, true, nil }, -- valid
                { 2, true, nil }, -- valid
                { 4, true, nil }, -- valid
                { 0, false, "at least" }, -- invalid: zero
                { -1, false, "at least" }, -- invalid: negative
                { 2.5, false, "integer" }, -- invalid: float
                { 5, false, "maximum" }, -- invalid: too high
            }

            for idx, testCase in ipairs(testCases) do
                local level, expectedValid, expectedPattern = table.unpack(testCase)
                local isValid, errorMessage = PathStyleRules.isUpgradePurchaseValid(level)

                if expectedPattern and errorMessage then
                    expect(string.find(errorMessage, expectedPattern) ~= nil).to.equal(
                        true,
                        "Case "
                            .. tostring(idx)
                            .. " for level "
                            .. tostring(level)
                            .. ": expected error to contain '"
                            .. expectedPattern
                            .. "'"
                    )
                else
                    expect(errorMessage).to.equal(
                        expectedPattern,
                        "Case "
                            .. tostring(idx)
                            .. " for level "
                            .. tostring(level)
                            .. ": unexpected error message"
                    )
                end
            end
        end)

        it("rejects boundary values correctly", function()
            -- Zero
            local zeroValid, zeroError = PathStyleRules.isUpgradePurchaseValid(0)
            expect(zeroValid).to.equal(false)
            expect(zeroError).to.not_be_nil()

            -- Minimum valid
            local minValid, minError = PathStyleRules.isUpgradePurchaseValid(1)
            expect(minValid).to.equal(true)
            expect(minError).to.be_nil()

            -- Maximum valid
            local maxLevel = Constants.UPGRADES.path_style.maxLevel
            local maxValid, maxError = PathStyleRules.isUpgradePurchaseValid(maxLevel)
            expect(maxValid).to.equal(true)
            expect(maxError).to.be_nil()

            -- Maximum + 1
            local maxPlusOneValid, maxPlusOneError =
                PathStyleRules.isUpgradePurchaseValid(maxLevel + 1)
            expect(maxPlusOneValid).to.equal(false)
            expect(maxPlusOneError).to.not_be_nil()
        end)
    end)
end)
