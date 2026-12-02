local TestEZ = require(game.ReplicatedStorage.DevPackages.TestEZ)
local tests = game.ReplicatedStorage.Shared.Tests
local results = TestEZ.TestBootstrap:run(tests)
if results.failureCount > 0 then
    error("Tests failed")
end
