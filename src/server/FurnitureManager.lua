--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))

local FurnitureManager = {}

local furnitureDistance = 12

function FurnitureManager.init()
    RemoteEvents.InteractFurniture.OnServerInvoke = function(player: Player, furnitureType: string)
        return FurnitureManager.handleFurnitureInteraction(player, furnitureType)
    end
end

-- Get furniture interaction based on proximity and position
function FurnitureManager.handleFurnitureInteraction(
    player: Player,
    furnitureType: string
): (boolean, string)
    if typeof(furnitureType) ~= "string" then
        return false, "Invalid furniture type"
    end

    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return false, "Habitat not found"
    end

    local playerCharacter = player.Character
    if not playerCharacter then
        return false, "No character"
    end

    local playerRoot = playerCharacter:FindFirstChild("HumanoidRootPart")
    if not playerRoot then
        return false, "No character root"
    end

    -- Get the furniture instance
    local furnitureFolder = habitat:FindFirstChild("Furniture")
    if not furnitureFolder then
        return false, "Furniture folder not found"
    end

    local furniturePart = furnitureFolder:FindFirstChild("Furniture_" .. furnitureType)
    if not furniturePart then
        return false, "Furniture not found"
    end

    -- Calculate distance
    local distance = playerRoot.Position:Distance(furniturePart.Position)
    if distance > furnitureDistance then
        return false, "Too far to interact"
    end

    -- Check if the furniture is in the player's habitat
    if not furniturePart:IsDescendantOf(habitat) then
        return false, "Furniture not in your habitat"
    end

    -- Get furniture name safely
    local furnitureDef = Constants.FURNITURE[furnitureType]
    local furnitureName = furnitureDef and furnitureDef.name or furnitureType

    -- Successfully interacted with furniture
    -- TODO: Could add specific furniture actions (sit on chair, feed birdhouse, etc.)
    RemoteEvents.FurnitureInteractionEffect:FireClient(player, furnitureType, playerRoot.Position)

    return true, "Interacted with " .. furnitureName
end

return FurnitureManager
