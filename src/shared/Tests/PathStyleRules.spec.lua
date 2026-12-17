--!strict

local Constants = require(script.Parent.Parent.Constants)
local PathStyleRules = require(script.Parent.Parent.PathStyleRules)

return function()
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
            expect(PathStyleRules.getStyle(Constants.UPGRADES.path_style.maxLevel + 1)).to.equal(
                nil
            )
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
end
