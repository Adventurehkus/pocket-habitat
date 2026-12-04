--!strict
-- selene: allow(undefined_variable)

local ServerScriptService = game:GetService("ServerScriptService")
local Server = ServerScriptService:WaitForChild("Server")
local HabitatManager = require(Server:WaitForChild("HabitatManager"))
local WorldBuilder = require(Server:WaitForChild("WorldBuilder"))
local Workspace = game:GetService("Workspace")

return function()
    describe("Habitat allocation", function()
        it("cleans partial builds and returns the reserved slot on failure", function()
            local player = { UserId = 900000001 } :: any
            local habitats = Workspace:WaitForChild("Habitats")
            local baseline = HabitatManager.allocateHabitat(player, {})
            local expectedOffset = baseline:GetAttribute("BaseOffset")
            HabitatManager.removeHabitat(player)

            local originalBuildHabitat = WorldBuilder.buildHabitat
            WorldBuilder.buildHabitat = function(folder: Folder, _owner: Player, _sessionData: any?)
                local partial = Instance.new("Folder")
                partial.Name = "PartialBuild"
                partial.Parent = folder
                error("Simulated habitat build failure")
            end
            local built = pcall(function()
                HabitatManager.allocateHabitat(player, {})
            end)
            WorldBuilder.buildHabitat = originalBuildHabitat
            local orphan = habitats:FindFirstChild("Habitat_900000001")
            local restored = HabitatManager.allocateHabitat(player, {})
            local actualOffset = restored:GetAttribute("BaseOffset")
            HabitatManager.removeHabitat(player)
            if orphan then
                orphan:Destroy()
            end

            expect(built).to.equal(false)
            expect(orphan).to.equal(nil)
            expect(actualOffset).to.equal(expectedOffset)
        end)
    end)
end
