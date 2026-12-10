--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local SeasonConstants =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SeasonConstants"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))
local CharacterSpawnData =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterSpawnData"))

local SeasonalDecorationsManager = {}

local seasonalDecorTypes = {
    spring_wreath = true,
    summer_lantern = true,
    fall_pumpkin = true,
    winter_snowman = true,
}

-- Purchase and place a seasonal decoration in the habitat
function SeasonalDecorationsManager.handlePurchase(
    player: Player,
    decorType: string
): (boolean, string)
    -- Type validation
    if typeof(decorType) ~= "string" then
        return false, "Invalid decoration type"
    end

    -- Validate decoration exists in constants
    local decorDef = seasonalDecorTypes[decorType] and Constants.FURNITURE[decorType]
    if not decorDef then
        return false, "Invalid decoration"
    end

    -- Check player session
    local data = DataStoreManager.getSession(player)
    if not data then
        return false, "No session"
    end

    -- Check Bells balance
    if data.bells < decorDef.cost then
        return false, "Not enough Bells"
    end

    -- Get and verify player habitat owner-scoping
    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return false, "Player habitat not found"
    end

    -- Verify habitat ownership
    local habitatOwner = habitat:GetAttribute("OwnerUserId")
    if not habitatOwner or typeof(habitatOwner) ~= "number" or habitatOwner ~= player.UserId then
        return false, "Habitat ownership mismatch"
    end

    -- Verify habitat has required BaseOffset for valid positioning
    local baseOffset = habitat:GetAttribute("BaseOffset")
    if not baseOffset or typeof(baseOffset) ~= "Vector3" then
        return false, "Invalid habitat configuration"
    end

    -- Generate valid placement position within habitat bounds
    local position = WorldBuilder.generateSeasonalDecorPosition(habitat, decorType)
    if not position then
        return false, "Unable to find valid placement location within bounds"
    end

    -- Create decoration instance
    local success, message = WorldBuilder.addSeasonalDecor(habitat, decorType, position)
    if not success then
        return false, message
    end

    -- Deduct Bells
    data.seasonalDecorations = data.seasonalDecorations or {}
    data.seasonalDecorations[decorType] = data.seasonalDecorations[decorType] or {}
    table.insert(data.seasonalDecorations[decorType], CharacterSpawnData.encodeVector3(position))
    data.bells -= decorDef.cost
    RemoteEvents.SyncData:FireClient(player, data)
    RemoteEvents.Notification:FireClient(player, "Purchased " .. decorDef.name .. "!")

    return true, "Success"
end

local lastDecorRequestAt: { [number]: number } = {}
local DECOR_REQUEST_INTERVAL = 0.25

-- Interaction function
function SeasonalDecorationsManager.handleInteraction(
    player: Player,
    decorType: any,
    eventId: any?,
    decorationPrompt: any
): (boolean, string)
    if typeof(decorType) ~= "string" then
        return false, "Invalid decoration type"
    end

    local event
    if eventId ~= nil then
        if typeof(eventId) ~= "string" or #eventId == 0 or #eventId > 64 then
            return false, "Invalid event"
        end
        for _, activeEvent in ipairs(SeasonConstants.getActiveEvents()) do
            if
                activeEvent.id == eventId
                and activeEvent.decorations
                and activeEvent.decorations[decorType] == true
            then
                event = activeEvent
                break
            end
        end
        if not event then
            return false, "Event decoration is not active"
        end
    end

    local decorDef = seasonalDecorTypes[decorType] and Constants.FURNITURE[decorType]
    if not event and not decorDef then
        return false, "Invalid decoration"
    end

    if not DataStoreManager.getSession(player) then
        return false, "No session"
    end

    local nowClock = os.clock()
    local lastRequestAt = lastDecorRequestAt[player.UserId]
    if lastRequestAt and nowClock - lastRequestAt < DECOR_REQUEST_INTERVAL then
        return false, "Decoration request rate limited"
    end
    lastDecorRequestAt[player.UserId] = nowClock

    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return false, "Habitat ownership mismatch"
    end

    -- Validate habitat ownership for interaction
    local habitatOwner = habitat:GetAttribute("OwnerUserId")
    if not habitatOwner or typeof(habitatOwner) ~= "number" or habitatOwner ~= player.UserId then
        return false, "Habitat ownership mismatch"
    end

    local playerCharacter = player.Character
    local playerRoot = if playerCharacter
        then playerCharacter:FindFirstChild("HumanoidRootPart")
        else nil
    if not playerRoot or not playerRoot:IsA("BasePart") then
        return false, "No character root"
    end

    local decorFolder = habitat:FindFirstChild("SeasonalDecorations")
    if not decorFolder or not decorFolder:IsA("Folder") then
        return false, "Decorations folder not found"
    end

    if typeof(decorationPrompt) ~= "Instance" or not decorationPrompt:IsA("ProximityPrompt") then
        return false, "Invalid decoration prompt"
    end
    if
        not decorationPrompt:IsDescendantOf(decorFolder)
        or decorationPrompt:GetAttribute("DecorType") ~= decorType
    then
        return false, "Decoration not found"
    end

    local promptEventId = decorationPrompt:GetAttribute("EventId")
    if (event and promptEventId ~= event.id) or (not event and promptEventId ~= nil) then
        return false, "Decoration event mismatch"
    end

    local decorPart = decorationPrompt.Parent
    if not decorPart or not decorPart:IsA("BasePart") then
        return false, "Invalid decoration instance"
    end

    local distance = playerRoot.Position:Distance(decorPart.Position)
    if distance <= 12 then
        local name = if decorDef then decorDef.name else decorType
        RemoteEvents.Notification:FireClient(player, "You interacted with " .. name .. "!")
        return true, "Success"
    end

    return false, "Decoration not found nearby"
end

function SeasonalDecorationsManager.removePlayer(player: Player)
    lastDecorRequestAt[player.UserId] = nil
end

-- Initialize the seasonal decorations manager
function SeasonalDecorationsManager.init()
    RemoteEvents.PurchaseSeasonalDecor.OnServerInvoke = function(player: Player, decorType: string)
        return SeasonalDecorationsManager.handlePurchase(player, decorType)
    end
    RemoteEvents.InteractSeasonalDecor.OnServerInvoke = function(
        player: Player,
        decorType: any,
        eventId: any?,
        decorationPrompt: any?
    )
        return SeasonalDecorationsManager.handleInteraction(
            player,
            decorType,
            eventId,
            decorationPrompt
        )
    end
end

return SeasonalDecorationsManager
