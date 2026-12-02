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

return PathStyleRules
