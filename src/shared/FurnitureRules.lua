--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local FurnitureRules = {}

-- Check if a furniture type is valid (exists in Constants and is not seasonal decoration)
function FurnitureRules.isValidFurnitureType(furnitureId: unknown): boolean
    if type(furnitureId) ~= "string" then
        return false
    end
    -- Seasonal decorations have their own validation path
    if furnitureId == "seasonal_decor" then
        return false
    end
    local def = Constants.FURNITURE[furnitureId]
    if not def or type(def) ~= "table" then
        return false
    end
    return true
end

-- Validates a purchase for a furniture item
-- Returns true if purchase is allowed, false and error message if invalid
function FurnitureRules.isPurchaseValid(
    _player: Player,
    furnitureId: string,
    bellsBalance: number
): (boolean, string?)
    -- Validate furniture ID is a valid custom furniture type
    if not FurnitureRules.isValidFurnitureType(furnitureId) then
        return false, "Invalid furniture type"
    end

    -- Validate furniture definition exists
    local furnitureDef = Constants.FURNITURE[furnitureId]
    if not furnitureDef then
        return false, "Furniture definition not found"
    end

    -- Validate furniture cost format
    local furnitureCost = furnitureDef.cost
    if type(furnitureCost) ~= "number" or furnitureCost < 0 then
        return false, "Invalid furniture cost"
    end

    -- Validate player has sufficient Bells
    if bellsBalance < furnitureCost then
        return false, "Not enough Bells"
    end

    -- Valid purchase
    return true, nil
end

-- Validates that furniture purchases are within server interaction distance boundaries
-- Returns true if purchase can proceed, false with error message if invalid
function FurnitureRules.isPlacingWithinBounds(position: Vector3): (boolean, string?)
    -- Distance validation: furniture must be placed at reasonable ranges from habitat center
    local maxDistance = 50
    local minDistance = 2

    local distanceFromOrigin = position.Magnitude

    if distanceFromOrigin < minDistance then
        return false, "Furniture placement too close to habitat center"
    end

    if distanceFromOrigin > maxDistance then
        return false, "Furniture placement outside allowed habitat boundaries"
    end

    -- Valid placement
    return true, nil
end

return FurnitureRules
