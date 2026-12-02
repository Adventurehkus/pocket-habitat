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
        end)
    end)
end
