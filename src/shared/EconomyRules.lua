--!strict

local Constants = require(game:GetService("ReplicatedStorage").Shared.Constants)

local EconomyRules = {}

local function isFiniteInteger(value: any, minimum: number): boolean
    return type(value) == "number"
        and value == value
        and value > -math.huge
        and value < math.huge
        and value % 1 == 0
        and value >= minimum
end

function EconomyRules.canAddItem(
    inventory: any,
    upgrades: any,
    itemId: any,
    amount: any
): (boolean, string?)
    if type(inventory) ~= "table" or type(upgrades) ~= "table" then
        return false, "Invalid inventory data"
    end

    if type(itemId) ~= "string" or itemId == "" then
        return false, "Invalid item"
    end

    if not isFiniteInteger(amount, 1) then
        return false, "Invalid item amount"
    end

    local itemLimit = Constants.ITEM_CAPACITY_LIMITS[itemId]
    if not itemLimit then
        return false, "Unknown item"
    end

    local storageLevel = upgrades.storage_expansion or 1
    if not isFiniteInteger(storageLevel, 1) then
        return false, "Invalid upgrade data"
    end

    local totalItems = 0
    for _, quantity in pairs(inventory) do
        if not isFiniteInteger(quantity, 0) then
            return false, "Invalid inventory data"
        end
        totalItems += quantity
    end

    local currentQuantity = inventory[itemId] or 0
    if not isFiniteInteger(currentQuantity, 0) then
        return false, "Invalid inventory data"
    end

    if currentQuantity + amount > itemLimit then
        return false, "Item limit reached"
    end

    local maxCapacity = 50 + storageLevel * 25
    if totalItems + amount > maxCapacity then
        return false, "Inventory full"
    end

    return true, nil
end

-- Validates that an upgrade can be purchased by the player
-- Returns true if purchase is allowed, false and error message if invalid
function EconomyRules.isUpgradePurchaseValid(
    upgradeId: any,
    currentLevel: number,
    upgrades: any?
): (boolean, string?)
    upgrades = upgrades or {}

    -- Validate upgradeId is a string
    if typeof(upgradeId) ~= "string" then
        return false, "Invalid upgrade ID type: expected string"
    end

    -- Validate upgrade exists in Constants
    local upgradeDef = Constants.UPGRADES[upgradeId]
    if not upgradeDef then
        return false, "Invalid upgrade: " .. tostring(upgradeId)
    end

    -- Validate currentLevel is a valid integer at least 1
    if not isFiniteInteger(currentLevel, 1) then
        return false, "Invalid current level: expected integer >= 1"
    end

    -- Validate upgrade is in the purchasable whitelist
    local isPurchasable = upgradeId == "plot_expansion"
        or upgradeId == "storage_expansion"
        or upgradeId == "watering_can"
        or upgradeId == "decorative_tile"
        or upgradeId == "path_style"
        or upgradeId == "resource_efficiency"
        or upgradeId == "harvest_efficiency"

    if not isPurchasable then
        return false, "Upgrade is not available yet: " .. upgradeId
    end

    -- Check if maximum level has been reached
    if currentLevel >= upgradeDef.maxLevel then
        return false,
            "Max level (" .. tostring(upgradeDef.maxLevel) .. ") reached for " .. upgradeId
    end

    -- Valid purchase
    return true, nil
end

return EconomyRules
