--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteEvents = {}

local function getOrCreateFolder(parent: Instance, name: string): Folder
    local found = parent:FindFirstChild(name)
    if found and found:IsA("Folder") then
        return found
    end

    local folder = Instance.new("Folder")
    folder.Name = name
    folder.Parent = parent
    return folder
end

local remotesFolder = getOrCreateFolder(ReplicatedStorage, "Remotes")

local function getOrCreateRemote(className: string, name: string): Instance
    local found = remotesFolder:FindFirstChild(name)
    if found and found:IsA(className) then
        return found
    end
    if found then
        found:Destroy()
    end

    local remote = Instance.new(className)
    remote.Name = name
    remote.Parent = remotesFolder
    return remote
end

RemoteEvents.GatherResource =
    getOrCreateRemote("RemoteFunction", "GatherResource") :: RemoteFunction
RemoteEvents.PlantSeed = getOrCreateRemote("RemoteFunction", "PlantSeed") :: RemoteFunction
RemoteEvents.WaterPlot = getOrCreateRemote("RemoteFunction", "WaterPlot") :: RemoteFunction
RemoteEvents.HarvestPlot = getOrCreateRemote("RemoteFunction", "HarvestPlot") :: RemoteFunction
RemoteEvents.InteractWithPlot =
    getOrCreateRemote("RemoteFunction", "InteractWithPlot") :: RemoteFunction
RemoteEvents.PurchaseUpgrade =
    getOrCreateRemote("RemoteFunction", "PurchaseUpgrade") :: RemoteFunction
RemoteEvents.PurchaseFurniture =
    getOrCreateRemote("RemoteFunction", "PurchaseFurniture") :: RemoteFunction
RemoteEvents.PurchaseSeasonalDecor =
    getOrCreateRemote("RemoteFunction", "PurchaseSeasonalDecor") :: RemoteFunction
RemoteEvents.InteractFurniture =
    getOrCreateRemote("RemoteFunction", "InteractFurniture") :: RemoteFunction
RemoteEvents.ClaimQuest = getOrCreateRemote("RemoteFunction", "ClaimQuest") :: RemoteFunction
RemoteEvents.InteractCreature =
    getOrCreateRemote("RemoteFunction", "InteractCreature") :: RemoteFunction
RemoteEvents.FeedCreature = getOrCreateRemote("RemoteFunction", "FeedCreature") :: RemoteFunction
RemoteEvents.PlayWithCreature =
    getOrCreateRemote("RemoteFunction", "PlayWithCreature") :: RemoteFunction
RemoteEvents.RemoveCreature =
    getOrCreateRemote("RemoteFunction", "RemoveCreature") :: RemoteFunction
RemoteEvents.DanceCreature = getOrCreateRemote("RemoteFunction", "DanceCreature") :: RemoteFunction
RemoteEvents.GroomCreature = getOrCreateRemote("RemoteFunction", "GroomCreature") :: RemoteFunction
RemoteEvents.NapCreature = getOrCreateRemote("RemoteFunction", "NapCreature") :: RemoteFunction
RemoteEvents.MusicCreature = getOrCreateRemote("RemoteFunction", "MusicCreature") :: RemoteFunction
RemoteEvents.ReadCreature = getOrCreateRemote("RemoteFunction", "ReadCreature") :: RemoteFunction
RemoteEvents.RequestSync = getOrCreateRemote("RemoteFunction", "RequestSync") :: RemoteFunction
RemoteEvents.ClaimEventReward =
    getOrCreateRemote("RemoteFunction", "ClaimEventReward") :: RemoteFunction
RemoteEvents.InteractSeasonalDecor =
    getOrCreateRemote("RemoteFunction", "InteractSeasonalDecor") :: RemoteFunction
RemoteEvents.GetActiveEvents =
    getOrCreateRemote("RemoteFunction", "GetActiveEvents") :: RemoteFunction

RemoteEvents.SyncData = getOrCreateRemote("RemoteEvent", "SyncData") :: RemoteEvent
RemoteEvents.EventStarted = getOrCreateRemote("RemoteEvent", "EventStarted") :: RemoteEvent
RemoteEvents.EventEnded = getOrCreateRemote("RemoteEvent", "EventEnded") :: RemoteEvent
RemoteEvents.EventCreatureSpawned =
    getOrCreateRemote("RemoteEvent", "EventCreatureSpawned") :: RemoteEvent
RemoteEvents.Notification = getOrCreateRemote("RemoteEvent", "Notification") :: RemoteEvent
RemoteEvents.CreatureDiscovered =
    getOrCreateRemote("RemoteEvent", "CreatureDiscovered") :: RemoteEvent
RemoteEvents.CreaturePlayEffect =
    getOrCreateRemote("RemoteEvent", "CreaturePlayEffect") :: RemoteEvent
RemoteEvents.RespawnCharacter = getOrCreateRemote("RemoteEvent", "RespawnCharacter") :: RemoteEvent
RemoteEvents.FurnitureInteractionEffect =
    getOrCreateRemote("RemoteEvent", "FurnitureInteractionEffect") :: RemoteEvent

RemoteEvents.GatherEffect = getOrCreateRemote("RemoteEvent", "GatherEffect") :: RemoteEvent
RemoteEvents.PlantEffect = getOrCreateRemote("RemoteEvent", "PlantEffect") :: RemoteEvent
RemoteEvents.WaterEffect = getOrCreateRemote("RemoteEvent", "WaterEffect") :: RemoteEvent
RemoteEvents.HarvestEffect = getOrCreateRemote("RemoteEvent", "HarvestEffect") :: RemoteEvent
RemoteEvents.PlantMatureEffect =
    getOrCreateRemote("RemoteEvent", "PlantMatureEffect") :: RemoteEvent
RemoteEvents.UpgradeEffect = getOrCreateRemote("RemoteEvent", "UpgradeEffect") :: RemoteEvent

return RemoteEvents
