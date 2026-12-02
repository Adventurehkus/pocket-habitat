--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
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

    -- Get player habitat
    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return false, "Player habitat not found"
    end

    -- Generate unique position (random offset within habitat bounds)
    local position = WorldBuilder.generateSeasonalDecorPosition(habitat, decorType)
    if not position then
        return false, "Unable to find placement location"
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

-- Initialize the seasonal decorations manager
function SeasonalDecorationsManager.init()
    RemoteEvents.PurchaseSeasonalDecor.OnServerInvoke = function(player: Player, decorType: string)
        return SeasonalDecorationsManager.handlePurchase(player, decorType)
    end
end

return SeasonalDecorationsManager
