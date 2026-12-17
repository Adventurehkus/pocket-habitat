--!strict

local PathStyleRules = {}

export type PathStyle = {
    name: string,
    material: Enum.Material,
    brickColor: BrickColor,
}

local styles: { PathStyle } = {
    {
        name = "Sandstone",
        material = Enum.Material.Cobblestone,
        brickColor = BrickColor.new("Sand red"),
    },
    {
        name = "Mossy Slate",
        material = Enum.Material.Slate,
        brickColor = BrickColor.new("Earth green"),
    },
    {
        name = "Cedar Boardwalk",
        material = Enum.Material.WoodPlanks,
        brickColor = BrickColor.new("Reddish brown"),
    },
    {
        name = "Crystal Path",
        material = Enum.Material.Glass,
        brickColor = BrickColor.new("Institutional white"),
    },
}

function PathStyleRules.getStyle(level: any): PathStyle?
    if type(level) ~= "number" or level < 1 or level > #styles or level % 1 ~= 0 then
        return nil
    end
    return styles[level]
end

function PathStyleRules.getStyleCount(): number
    return #styles
end

-- Validates an upgrade purchase for path style progression
-- Returns true if purchase is allowed, false and error message if invalid
function PathStyleRules.isUpgradePurchaseValid(level: any): (boolean, string?)
    -- Reject non-numeric input
    if type(level) ~= "number" then
        return false, "Invalid level: expected number, got " .. tostring(type(level))
    end
    -- Reject zero or negative levels
    if level < 1 then
        return false, "Invalid level: must be at least 1"
    end
    -- Reject floating-point levels
    if not (level % 1 == 0) then
        return false, "Invalid level: must be an integer"
    end
    -- Reject levels beyond available styles
    if level > #styles then
        return false, "Invalid level: maximum available is " .. tostring(#styles)
    end
    -- Valid purchase
    return true, nil
end

return PathStyleRules
