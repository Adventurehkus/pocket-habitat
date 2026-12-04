--!strict

local Players = game:GetService("Players")
Players.CharacterAutoLoads = false

local HabitatManager = require(script.Parent.HabitatManager)
local DataStoreManager = require(script.Parent.DataStoreManager)
local CharacterSpawner = require(script.Parent.CharacterSpawner)
local WorldBuilder = require(script.Parent.WorldBuilder)
local ResourceManager = require(script.Parent.ResourceManager)
local PlantManager = require(script.Parent.PlantManager)
local QuestManager = require(script.Parent.QuestManager)
local CreatureManager = require(script.Parent.CreatureManager)
local EconomyManager = require(script.Parent.EconomyManager)
local FurnitureManager = require(script.Parent.FurnitureManager)
local SeasonalDecorationsManager = require(script.Parent.SeasonalDecorationsManager)
local SeasonalManager = require(script.Parent.SeasonalManager)
local SeasonalEventManager = require(script.Parent.SeasonalEventManager)

WorldBuilder.init()
HabitatManager.init()
DataStoreManager.init()
ResourceManager.init()
PlantManager.init()
QuestManager.init()
EconomyManager.init()
FurnitureManager.init()
SeasonalDecorationsManager.init()
SeasonalManager.init()
SeasonalEventManager.init()
CreatureManager.checkDiscoveries = CreatureManager.checkDiscoveries -- Ensure function is accessible

local initializingPlayers: { [Player]: boolean } = {}
local cleaningPlayers: { [Player]: boolean } = {}
local departingPlayers: { [Player]: boolean } = {}
local cleanupRequestedPlayers: { [Player]: boolean } = {}
local cleanupPlayer: (Player, number?) -> boolean

local function stopPlayerSession(player: Player, reason: string)
    warn("Unable to start a safe player session for " .. tostring(player.UserId) .. ": " .. reason)
    PlantManager.cancelMaturityForPlayer(player)
    DataStoreManager.releaseSession(player)
    CharacterSpawner.cleanupPlayer(player)
    ResourceManager.removePlayer(player)
    PlantManager.removePlayer(player)
    FurnitureManager.removePlayer(player)
    SeasonalDecorationsManager.removePlayer(player)
    HabitatManager.removeHabitat(player)
    if player.Parent then
        player:Kick("Your habitat could not be loaded safely. Please rejoin.")
    end
end

local function finishInitialization(player: Player)
    initializingPlayers[player] = nil
    if not cleaningPlayers[player] then
        departingPlayers[player] = nil
    end
end

local function onPlayerAdded(player: Player)
    if initializingPlayers[player] or departingPlayers[player] then
        return
    end
    initializingPlayers[player] = true

    local sessionData, loadError = DataStoreManager.loadPlayerData(player)
    if not sessionData then
        local isDeparting = departingPlayers[player] or not player.Parent
        finishInitialization(player)
        if not isDeparting then
            stopPlayerSession(player, tostring(loadError or "Data load failed"))
        end
        return
    end
    if departingPlayers[player] or not player.Parent then
        DataStoreManager.releaseSession(player)
        finishInitialization(player)
        return
    end

    local habitatAllocated, allocationError =
        pcall(HabitatManager.allocateHabitat, player, sessionData)
    if not habitatAllocated then
        local isDeparting = departingPlayers[player] or not player.Parent
        finishInitialization(player)
        if isDeparting then
            cleanupPlayer(player)
        else
            stopPlayerSession(player, tostring(allocationError))
        end
        return
    end
    local habitat = HabitatManager.getHabitat(player)
    if habitat then
        CreatureManager.restoreCreatures(player, habitat, sessionData)
        SeasonalEventManager.applyActiveEventsToPlayer(player)
    end
    if departingPlayers[player] or not player.Parent then
        finishInitialization(player)
        cleanupPlayer(player)
        return
    end

    if habitat then
        PlantManager.schedulePlantMaturityForPlayer(player, sessionData, habitat)
    end

    local spawned, character =
        pcall(CharacterSpawner.spawnOrRestoreCharacter, player, sessionData.characterSpawnData)
    if not spawned or not character then
        local isDeparting = departingPlayers[player] or not player.Parent
        finishInitialization(player)
        if isDeparting then
            cleanupPlayer(player)
        else
            stopPlayerSession(
                player,
                if spawned then "Character spawn failed" else tostring(character)
            )
        end
        return
    end

    if departingPlayers[player] or not player.Parent then
        finishInitialization(player)
        cleanupPlayer(player)
        return
    end

    if player.Parent then
        DataStoreManager.handleClientSessionRequest(player)
    end
    finishInitialization(player)
end

cleanupPlayer = function(player: Player, shutdownDeadline: number?): boolean
    departingPlayers[player] = true
    PlantManager.cancelMaturityForPlayer(player)
    if cleaningPlayers[player] then
        cleanupRequestedPlayers[player] = true
        while cleaningPlayers[player] do
            local remaining = if shutdownDeadline then shutdownDeadline - os.time() else 0.1
            if remaining <= 0 then
                warn("Timed out waiting for player cleanup during server shutdown")
                return false
            end
            task.wait(math.min(0.1, remaining))
        end
        if shutdownDeadline then
            return DataStoreManager.releaseSession(player, nil, shutdownDeadline)
        end
        return true
    end
    cleaningPlayers[player] = true

    -- Check if player is still being initialized
    if initializingPlayers[player] then
        -- Wait for initialization to complete, with shutdown deadline consideration
        local timeout = 10 -- Maximum time to wait for initialization
        local waitInterval = 0.1
        local waited = 0
        while initializingPlayers[player] and waited < timeout do
            local remaining = shutdownDeadline and math.max(0, shutdownDeadline - os.time())
                or waitInterval
            if remaining <= 0 then
                warn(
                    "Shutdown deadline reached before initialization could complete for "
                        .. tostring(player.UserId)
                )
                break
            end
            task.wait(math.min(waitInterval, remaining))
            waited += waitInterval
        end
        if initializingPlayers[player] then
            warn(
                "Player initialization timed out for "
                    .. tostring(player.UserId)
                    .. "; proceeding with cleanup anyway"
            )
        end
    end

    local sessionReleased = DataStoreManager.releaseSession(player, nil, shutdownDeadline)
    if not sessionReleased then
        warn("Session release failed during cleanup for " .. tostring(player.UserId))
    end

    repeat
        cleanupRequestedPlayers[player] = nil
        CreatureManager.cleanupPlayer(player)
        SeasonalEventManager.cleanupPlayer(player)
        CharacterSpawner.cleanupPlayer(player)
        ResourceManager.removePlayer(player)
        PlantManager.removePlayer(player)
        FurnitureManager.removePlayer(player)
        SeasonalDecorationsManager.removePlayer(player)
        HabitatManager.removeHabitat(player)
    until not cleanupRequestedPlayers[player]

    cleaningPlayers[player] = nil
    cleanupRequestedPlayers[player] = nil
    if not initializingPlayers[player] then
        departingPlayers[player] = nil
    end
    return sessionReleased
end

Players.PlayerAdded:Connect(function(player: Player)
    task.spawn(onPlayerAdded, player)
end)

Players.PlayerRemoving:Connect(cleanupPlayer)

for _, player in ipairs(Players:GetPlayers()) do
    task.spawn(onPlayerAdded, player)
end

game:BindToClose(function()
    local deadline = os.time() + 25
    local pending = 0
    for _, player in ipairs(Players:GetPlayers()) do
        pending += 1
        task.spawn(function()
            cleanupPlayer(player, deadline)
            pending -= 1
        end)
    end

    while pending > 0 do
        local remaining = deadline - os.time()
        if remaining <= 0 then
            break
        end
        task.wait(math.min(0.1, remaining))
    end
    if pending > 0 then
        warn("Timed out while releasing player sessions during server shutdown")
    end
end)
