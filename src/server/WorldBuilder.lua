--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local HabitatRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HabitatRules"))
local PathStyleRules =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PathStyleRules"))
local PlantRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlantRules"))
local SeasonalManager = require(script.Parent:WaitForChild("SeasonalManager"))

local WorldBuilder = {}

local plotPositions = {
    Vector3.new(4, 0.2, 4),
    Vector3.new(-4, 0.2, 4),
    Vector3.new(4, 0.2, -4),
    Vector3.new(-4, 0.2, -4),
    Vector3.new(-12, 0.2, -4),
    Vector3.new(12, 0.2, -4),
    Vector3.new(-12, 0.2, 4),
}

local decorativeTilePositions = {
    Vector3.new(8, 0.66, 8),
    Vector3.new(-8, 0.66, 8),
    Vector3.new(8, 0.66, -8),
    Vector3.new(-8, 0.66, -8),
    Vector3.new(16, 0.66, 0),
    Vector3.new(-16, 0.66, 0),
    Vector3.new(0, 0.66, 16),
    Vector3.new(0, 0.66, -16),
}

local seasonalDecorPositions = {
    Vector3.new(0, 0.33, 0),
    Vector3.new(0, 0.33, 6),
    Vector3.new(0, 0.33, -6),
    Vector3.new(6, 0.33, 0),
    Vector3.new(-6, 0.33, 0),
    Vector3.new(12, 0.33, 12),
    Vector3.new(-12, 0.33, -12),
    Vector3.new(12, 0.33, -12),
    Vector3.new(-12, 0.33, 12),
}

local SEED_NODE_COLORS = {
    [Constants.RESOURCES.SEED_FLOWER] = Constants.PLANTS.flower.color,
    [Constants.RESOURCES.SEED_SUNPETAL] = Constants.PLANTS.sunpetal.color,
    [Constants.RESOURCES.SEED_MOONFLOWER] = Constants.PLANTS.moonflower.color,
    [Constants.RESOURCES.SEED_GLOWCAP] = Constants.PLANTS.glowcap.color,
}

local TOY_NODE_COLORS = {
    [Constants.RESOURCES.TOY_BALL] = Color3.fromRGB(255, 100, 100),
    [Constants.RESOURCES.TOY_FEATHER] = Color3.fromRGB(200, 200, 255),
    [Constants.RESOURCES.TOY_BELL] = Color3.fromRGB(255, 220, 100),
    [Constants.RESOURCES.TOY_MIRROR] = Color3.fromRGB(180, 255, 255),
    [Constants.RESOURCES.TOY_RING] = Color3.fromRGB(255, 150, 255),
}

local function getPlotPosition(index: number): Vector3?
    return plotPositions[index]
end

-- Decode a persisted furniture position, tolerating legacy raw Vector3 values.
local function decodeFurniturePosition(pos: any): Vector3
    if typeof(pos) == "Vector3" then
        return pos
    end
    if type(pos) ~= "table" then
        return Vector3.new(0, 0, 10)
    end
    return Vector3.new(pos.x or pos[1] or 0, pos.y or pos[2] or 0, pos.z or pos[3] or 0)
end

local function createPathSegment(
    folder: Folder,
    position: Vector3,
    baseOffset: Vector3,
    pathStyle: PathStyleRules.PathStyle
)
    local pathPart = Instance.new("Part")
    pathPart.Name = "PathSegment"
    pathPart.Size = Vector3.new(1, 0.2, position.Magnitude)
    pathPart.Position = (position + Vector3.new(0, 0.15, 0)) / 2 + baseOffset
    pathPart.Anchored = true
    pathPart.BrickColor = pathStyle.brickColor
    pathPart.Material = pathStyle.material
    pathPart.CFrame = CFrame.lookAt(pathPart.Position, Vector3.new(0, 0.15, 0) + baseOffset)
    pathPart.Parent = folder
end

local function addProximityPrompt(
    parent: BasePart?,
    actionText: string,
    objectText: string,
    holdDuration: number,
    keyCode: Enum.KeyCode
)
    local prompt = Instance.new("ProximityPrompt")
    prompt.ActionText = actionText
    prompt.ObjectText = objectText
    prompt.HoldDuration = holdDuration
    prompt.KeyboardKeyCode = keyCode
    prompt.GamepadKeyCode = keyCode
    prompt.MaxActivationDistance = 12
    prompt.RequiresLineOfSight = false
    prompt.Parent = parent
    return prompt
end

local function createDecorativeTile(folder: Folder, index: number, position: Vector3)
    local tilePart = Instance.new("Part")
    tilePart.Name = "DecorativeTile_" .. tostring(index)
    tilePart.Size = Vector3.new(2, 0.4, 2)
    tilePart.Position = position
    tilePart.Anchored = true
    tilePart.BrickColor = BrickColor.new("Sandstone")
    tilePart.Material = Enum.Material.Sand
    tilePart.Parent = folder
    return tilePart
end

local function createResourceNode(
    folder: Folder,
    name: string,
    position: Vector3,
    color: BrickColor,
    resourceType: string
)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = Vector3.new(3, 5, 3)
    part.Position = position
    part:SetAttribute("NodeId", name:lower())
    part.Anchored = true
    part.BrickColor = color
    part.Material = Enum.Material.Wood
    part.Shape = Enum.PartType.Cylinder
    part.Parent = folder

    -- Add a trunk-like appearance
    if resourceType == Constants.RESOURCES.WOOD then
        part.Material = Enum.Material.Wood
        part.Color = Color3.fromRGB(120, 80, 40)
        -- Add leaves on top
        local leaves = Instance.new("Part")
        leaves.Name = "Leaves"
        leaves.Size = Vector3.new(6, 4, 6)
        leaves.Position = position + Vector3.new(0, 4.5, 0)
        leaves.Anchored = true
        leaves.BrickColor = BrickColor.new("Forest green")
        leaves.Material = Enum.Material.LeafyGrass
        leaves.Shape = Enum.PartType.Ball
        leaves.Parent = folder
    elseif resourceType == Constants.RESOURCES.STONE then
        part.Material = Enum.Material.Slate
        part.Color = Color3.fromRGB(130, 130, 130)
        part.Shape = Enum.PartType.Block
    elseif resourceType == Constants.RESOURCES.DEWDROP then
        part.Material = Enum.Material.Neon
        part.Color = Color3.fromRGB(100, 200, 255)
        part.Shape = Enum.PartType.Ball
        part.Size = Vector3.new(2, 2, 2)
        -- Add a sparkle effect
        local sparkle = Instance.new("ParticleEmitter")
        sparkle.Color = ColorSequence.new(Color3.fromRGB(200, 255, 255))
        sparkle.Size = NumberSequence.new(0.5)
        sparkle.Transparency = NumberSequence.new(0.5)
        sparkle.Lifetime = NumberRange.new(0.5, 1)
        sparkle.Rate = 10
        sparkle.Speed = NumberRange.new(1, 2)
        sparkle.SpreadAngle = Vector2.new(180, 180)
        sparkle.Parent = part
    elseif resourceType == Constants.RESOURCES.SEED_BERRY then
        part.Material = Enum.Material.Grass
        part.Color = Color3.fromRGB(60, 140, 60)
        part.Shape = Enum.PartType.Ball
        part.Size = Vector3.new(2.5, 2.5, 2.5)
        -- Add berries
        local berries = Instance.new("Part")
        berries.Name = "Berries"
        berries.Size = Vector3.new(1.5, 1.5, 1.5)
        berries.Position = position + Vector3.new(0, 2, 0)
        berries.Anchored = true
        berries.BrickColor = BrickColor.new("Bright red")
        berries.Material = Enum.Material.Neon
        berries.Shape = Enum.PartType.Ball
        berries.Parent = folder
    elseif SEED_NODE_COLORS[resourceType] then
        part.Material = Enum.Material.Neon
        part.Color = SEED_NODE_COLORS[resourceType]
        part.Shape = Enum.PartType.Ball
        part.Size = Vector3.new(2.5, 2.5, 2.5)
    elseif TOY_NODE_COLORS[resourceType] then
        part.Material = Enum.Material.Neon
        part.Color = TOY_NODE_COLORS[resourceType]
        part.Shape = Enum.PartType.Ball
        part.Size = Vector3.new(1.5, 1.5, 1.5)
        -- Add a sparkle effect for toys
        local sparkle = Instance.new("ParticleEmitter")
        sparkle.Color = ColorSequence.new(TOY_NODE_COLORS[resourceType])
        sparkle.Size = NumberSequence.new(0.4)
        sparkle.Transparency = NumberSequence.new(0.3, 0.9)
        sparkle.Lifetime = NumberRange.new(0.3, 0.8)
        sparkle.Rate = 8
        sparkle.Speed = NumberRange.new(0.5, 1.5)
        sparkle.SpreadAngle = Vector2.new(180, 180)
        sparkle.Parent = part
    end

    -- Add proximity prompt
    local prompt = addProximityPrompt(part, "Gather", name:gsub("_", " "), 1.5, Enum.KeyCode.E)
    prompt:SetAttribute("NodeId", name:lower())

    return part
end

local function createGardenPlot(folder: Folder, index: number, position: Vector3)
    local plotPart = Instance.new("Part")
    plotPart.Name = "Plot_" .. tostring(index)
    plotPart.Size = Vector3.new(5, 0.4, 5)
    plotPart.Position = position
    plotPart.Anchored = true
    plotPart.BrickColor = BrickColor.new("Dirt brown")
    plotPart.Material = Enum.Material.Slate
    plotPart.Parent = folder

    -- Add a border
    local border = Instance.new("Part")
    border.Name = "Border"
    border.Size = Vector3.new(5.4, 0.2, 5.4)
    border.Position = position + Vector3.new(0, 0.3, 0)
    border.Anchored = true
    border.BrickColor = BrickColor.new("Dark stone grey")
    border.Material = Enum.Material.Concrete
    border.Transparency = 0.5
    border.Parent = folder

    -- Add proximity prompt for planting/watering/harvesting
    local prompt =
        addProximityPrompt(plotPart, "Plant Seed", "Garden Plot " .. index, 0.75, Enum.KeyCode.E)
    prompt:SetAttribute("PlotIndex", index)
    prompt:SetAttribute("PlotAction", "interact")

    return plotPart
end

local function restorePlotState(folder: Folder, plotData: any, plotIndex: number)
    local plotName = "Plot_" .. tostring(plotIndex)
    local plotsFolder = folder:FindFirstChild("GardenPlots") or folder
    local plotPart = plotsFolder:FindFirstChild(plotName)
    if not plotPart or not plotPart:IsA("BasePart") then
        return
    end

    for _, child in ipairs(plotPart:GetChildren()) do
        if child.Name == "Plant" or child.Name == "WaterDrops" then
            child:Destroy()
        end
    end

    local prompt = plotPart:FindFirstChildOfClass("ProximityPrompt")

    if
        type(plotData) ~= "table"
        or type(plotData.seedId) ~= "string"
        or plotData.plantedTime == nil
    then
        if prompt then
            prompt.ActionText = "Plant Seed"
        end
        return
    end

    local plantDef = PlantRules.getPlantDef(plotData.seedId)
    if plantDef and plotData.plantedTime > 0 then
        local waterCount = plotData.waterCount or 0
        local isMature = PlantRules.isMature(plotData, os.time())
        local stage = isMature and 2 or 1

        local plant = Instance.new("Part")
        plant.Name = "Plant"
        plant.Size = Vector3.new(2, stage * 1.5, 2)
        plant.Position = plotPart.Position + Vector3.new(0, (stage * 1.5) / 2 + 0.2, 0)
        plant.Anchored = true
        plant.Color = plantDef.color
        plant.Material = Enum.Material.SmoothPlastic
        plant.Parent = plotPart

        if waterCount > 0 then
            local waterIndicator = Instance.new("Part")
            waterIndicator.Name = "WaterDrops"
            waterIndicator.Size = Vector3.new(1, 0.5, 1)
            waterIndicator.Position = plant.Position + Vector3.new(0, plant.Size.Y / 2 + 0.5, 0)
            waterIndicator.Anchored = true
            waterIndicator.BrickColor = BrickColor.new("Cyan")
            waterIndicator.Material = Enum.Material.Neon
            waterIndicator.Shape = Enum.PartType.Cylinder
            waterIndicator.Transparency = 0.5
            waterIndicator.Parent = plotPart
        end

        if prompt then
            if isMature then
                prompt.ActionText = "Harvest " .. plantDef.name
            elseif waterCount < plantDef.waterNeeded then
                prompt.ActionText = "Water ("
                    .. tostring(waterCount)
                    .. "/"
                    .. tostring(plantDef.waterNeeded)
                    .. ")"
            else
                prompt.ActionText = "Growing..."
            end
        end
    elseif prompt then
        prompt.ActionText = "Plant Seed"
    end
end

function WorldBuilder.updatePlotVisual(habitat: Folder, plotData: any, plotIndex: number)
    restorePlotState(habitat, plotData, plotIndex)
end

function WorldBuilder.addGardenPlot(habitat: Folder, index: number, plotData: any?): BasePart?
    local position = getPlotPosition(index)
    local plotsFolder = habitat:FindFirstChild("GardenPlots")
    if not position or not plotsFolder or not plotsFolder:IsA("Folder") then
        return nil
    end
    if plotsFolder:FindFirstChild("Plot_" .. tostring(index)) then
        return nil
    end

    local pathStyle = PathStyleRules.getStyle(habitat:GetAttribute("PathStyle") or 1)
    if not pathStyle then
        return nil
    end

    local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.zero
    local plotPart = createGardenPlot(plotsFolder, index, position + baseOffset)
    local pathsFolder = habitat:FindFirstChild("Paths")
    if pathsFolder and pathsFolder:IsA("Folder") then
        createPathSegment(pathsFolder, position, baseOffset, pathStyle)
    end
    if plotData then
        restorePlotState(habitat, plotData, index)
    end
    return plotPart
end

function WorldBuilder.applyPathStyle(habitat: Folder, level: number): boolean
    local pathStyle = PathStyleRules.getStyle(level)
    local pathsFolder = habitat:FindFirstChild("Paths")
    if not pathStyle or not pathsFolder or not pathsFolder:IsA("Folder") then
        return false
    end

    habitat:SetAttribute("PathStyle", level)
    for _, instance in ipairs(pathsFolder:GetChildren()) do
        if instance:IsA("BasePart") and instance.Name == "PathSegment" then
            instance.BrickColor = pathStyle.brickColor
            instance.Material = pathStyle.material
        end
    end
    return true
end

function WorldBuilder.addDecorativeTiles(habitat: Folder, level: number)
    if type(level) ~= "number" or level < 1 or math.floor(level) ~= level then
        return {}
    end

    local folder = habitat:FindFirstChild("Decorations")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "Decorations"
        folder.Parent = habitat
    end

    if level > #decorativeTilePositions then
        level = #decorativeTilePositions
    end

    local createdTiles = {}
    for i = 1, level do
        if not folder:FindFirstChild("DecorativeTile_" .. tostring(i)) then
            local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)
            local tile = createDecorativeTile(folder, i, decorativeTilePositions[i] + baseOffset)
            createdTiles[i] = tile
        end
    end

    return createdTiles
end

function WorldBuilder.addFurniture(habitat: Folder, furnitureType: string, position: Vector3)
    local furnitureDef = Constants.FURNITURE[furnitureType]
    if not furnitureDef then
        return nil
    end

    local folder = habitat:FindFirstChild("Furniture")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "Furniture"
        folder.Parent = habitat
    end

    local furniturePart = Instance.new("Part")
    furniturePart.Name = "Furniture_" .. furnitureType
    furniturePart:SetAttribute("FurnitureType", furnitureType)
    furniturePart.Anchored = true
    furniturePart.Parent = folder
    furniturePart.Position = position + (habitat:GetAttribute("BaseOffset") or Vector3.zero)

    local prompt = WorldBuilder.addFurniturePrompt(furnitureType)
    prompt.Parent = furniturePart

    if furnitureType == "chair" then
        furniturePart.Size = Vector3.new(2, 3, 2)
        furniturePart.BrickColor = BrickColor.new("Brown")
    elseif furnitureType == "bench" then
        furniturePart.Size = Vector3.new(4, 2, 2)
        furniturePart.BrickColor = BrickColor.new("Dark stone grey")
    elseif furnitureType == "table" then
        furniturePart.Size = Vector3.new(2, 1, 2)
        furniturePart.BrickColor = BrickColor.new("Bright yellow")
    elseif furnitureType == "birdbath" then
        furniturePart.Size = Vector3.new(2, 2, 2)
        furniturePart.BrickColor = BrickColor.new("Mid stone grey")
        local basin = Instance.new("Part")
        basin.Size = Vector3.new(1.5, 0.2, 1.5)
        basin.Position = furniturePart.Position + Vector3.new(0, 1.1, 0)
        basin.Anchored = true
        basin.BrickColor = BrickColor.new("Bright blue")
        basin.Material = Enum.Material.Water
        basin.Parent = furniturePart.Parent
    elseif furnitureType == "birdhouse" then
        furniturePart.Size = Vector3.new(1.5, 2.5, 1.5)
        furniturePart.BrickColor = BrickColor.new("Reddish brown")
        local roof = Instance.new("WedgePart")
        roof.Size = Vector3.new(2, 1, 2)
        roof.Position = furniturePart.Position + Vector3.new(0, 1.75, 0)
        roof.Rotation = Vector3.new(0, 0, 0)
        roof.Anchored = true
        roof.BrickColor = BrickColor.new("Dark brown")
        roof.Parent = furniturePart.Parent
    elseif furnitureType == "seasonal_decor" then
        furniturePart.Size = Vector3.new(2, 4, 2)
        furniturePart.BrickColor = BrickColor.new("Bright yellow")
        furniturePart.Material = Enum.Material.Neon
        -- Add some decorations
        local topper = Instance.new("Part")
        topper.Size = Vector3.new(1, 1, 1)
        topper.Position = furniturePart.Position + Vector3.new(0, 2.5, 0)
        topper.Anchored = true
        topper.BrickColor = BrickColor.new("Bright orange")
        topper.Material = Enum.Material.Neon
        topper.Shape = Enum.PartType.Ball
        topper.Parent = furniturePart.Parent
    end

    return furniturePart
end

-- Add a ProximityPrompt to furniture for interaction
function WorldBuilder.addFurniturePrompt(furnitureType: string)
    local prompt = addProximityPrompt(nil, "Interact", "Furniture", 0.5, Enum.KeyCode.E)
    prompt:SetAttribute("FurnitureType", furnitureType)
    return prompt
end

-- Generate a random position for seasonal decoration placement
function WorldBuilder.generateSeasonalDecorPosition(habitat: Folder, _decorType: string): Vector3?
    local positions = seasonalDecorPositions
    local occupied = { Vector3.zero }
    local decorationsFolder = habitat:FindFirstChild("SeasonalDecorations")
    if decorationsFolder then
        for _, descendant in ipairs(decorationsFolder:GetDescendants()) do
            if descendant:IsA("Part") then
                table.insert(
                    occupied,
                    descendant.Position - (habitat:GetAttribute("BaseOffset") or Vector3.zero)
                )
            end
        end
    end
    for _, position in ipairs(positions) do
        local occupiedAtPosition = false
        for _, occupiedPosition in ipairs(occupied) do
            if (occupiedPosition - position).Magnitude < 2 then
                occupiedAtPosition = true
                break
            end
        end
        if not occupiedAtPosition and position.Magnitude <= 25 then
            return position
        end
    end
    return nil
end

-- Add a seasonal decoration to the habitat
function WorldBuilder.addSeasonalDecor(
    habitat: Folder,
    decorType: string,
    position: Vector3
): (boolean, string)
    -- Validate inputs
    if typeof(decorType) ~= "string" or typeof(position) ~= "Vector3" then
        return false, "Invalid parameters"
    end

    -- Get decoration definition
    local decorDef = Constants.FURNITURE[decorType]
    if not decorDef then
        return false, "Decoration type not found"
    end

    -- Validate that the habitat is a Folder instance
    if not habitat or not typeof(habitat) == "Folder" then
        return false, "Invalid habitat instance"
    end

    -- Get habitat BaseOffset for validation and positioning
    local baseOffset = habitat:GetAttribute("BaseOffset")
    if not baseOffset or typeof(baseOffset) ~= "Vector3" then
        return false, "Habitat BaseOffset attribute missing"
    end

    -- Validate seasonal decoration position is within habitat bounds
    -- Using the seasonalDecorPositions array (-16 to +16 range) as reference
    local boundsLimit = 16
    local xValid = math.abs(position.X) <= boundsLimit
    local zValid = math.abs(position.Z) <= boundsLimit
    if not (xValid and zValid) then
        return false, "Seasonal decoration position outside habitat bounds"
    end

    -- Validate decoration is not too close to habitat boundaries
    local minClearance = 4
    if math.abs(position.X) < minClearance or math.abs(position.Z) < minClearance then
        return false, "Seasonal decoration too close to edge of habitat"
    end

    -- Create decoration folder
    local folder = habitat:FindFirstChild("SeasonalDecorations")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "SeasonalDecorations"
        folder.Parent = habitat
    end
    local decorInstance = Instance.new("Folder")
    decorInstance.Name = "SeasonalDecor_" .. decorType
    decorInstance.Parent = folder

    -- Create main decoration part
    local part = Instance.new("Part")
    part.Name = "Seasonal_" .. decorType
    part.Size = Vector3.new(3, 0.2, 3)

    -- Apply BaseOffset to get the final absolute position
    -- The position parameter is already in habitat-relative coordinates
    part.Position = position + baseOffset + Vector3.new(0, 0.4, 0)
    part.Anchored = true

    -- Use a neutral default color if no season-specific color is set
    part.BrickColor = BrickColor.new("Bright blue")
    part.Material = Enum.Material.SmoothPlastic
    part.Transparency = 0

    -- Apply season-specific decorations (visual effects)
    local season = SeasonalManager.getCurrentSeason()
    local seasonColors = {
        spring = BrickColor.new("Bright green"),
        summer = BrickColor.new("Bright yellow"),
        fall = BrickColor.new("Bright orange"),
        winter = BrickColor.new("Bright white"),
    }
    part.BrickColor = seasonColors[season] or BrickColor.new("Bright blue")

    -- Add seasonal decorations based on current season
    if season == "spring" then
        part.BrickColor = BrickColor.new("Bright green")
    elseif season == "summer" then
        part.BrickColor = BrickColor.new("Bright yellow")
    elseif season == "fall" then
        part.BrickColor = BrickColor.new("Bright orange")
    elseif season == "winter" then
        part.BrickColor = BrickColor.new("Bright white")
    end

    part.Parent = decorInstance

    -- Create ProximityPrompt
    local prompt = WorldBuilder.addSeasonalDecorPrompt(decorType)
    prompt.Parent = part

    -- Add a subtle animation for decorative effects
    if part.Anchored then
        part.CanTouch = false
    end

    return true, "Seasonal decoration added"
end

-- Add ProximityPrompt to seasonal decoration
function WorldBuilder.addSeasonalDecorPrompt(decorType: string)
    local prompt = addProximityPrompt(nil, "Seasonal", "Decoration", 0.5, Enum.KeyCode.E)
    prompt:SetAttribute("DecorType", decorType)
    return prompt
end

function WorldBuilder.buildHabitat(folder: Folder, _owner: Player, sessionData: any?)
    -- Get the habitat's BaseOffset once for consistent application
    local baseOffset = folder:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)

    -- Baseplate
    local baseplate = Instance.new("Part")
    baseplate.Name = "Baseplate"
    baseplate.Size = Vector3.new(100, 1, 100)
    baseplate.Position = Vector3.new(0, -0.5, 0) + baseOffset
    baseplate.Anchored = true
    baseplate.BrickColor = BrickColor.new("Dark green")
    baseplate.Material = Enum.Material.Grass
    baseplate.Parent = folder

    -- Resource node positions, identifiers, and rewards share one definition.
    for _, node in ipairs(Constants.RESOURCE_NODES) do
        createResourceNode(
            folder,
            node.name,
            node.position + baseOffset,
            BrickColor.new("Forest green"),
            node.type
        )
    end

    -- Register resource positions with ResourceManager for creature attraction
    local ResourceManager = require(scriptParent:WaitForChild("ResourceManager"))
    for _, node in ipairs(Constants.RESOURCE_NODES) do
        ResourceManager.trackResourcePosition(node.name:lower(), node.position + baseOffset)
    end

    -- Garden Plots with ProximityPrompts
    local plotsFolder = Instance.new("Folder")
    plotsFolder.Name = "GardenPlots"
    plotsFolder.Parent = folder

    local plotCount = HabitatRules.INITIAL_PLOT_COUNT
    if sessionData then
        local savedPlotCount = HabitatRules.getPlotCount(sessionData.upgrades)
        if not savedPlotCount then
            error("Invalid saved plot expansion state")
        end
        plotCount = savedPlotCount
    end

    for i = 1, plotCount do
        local pos = getPlotPosition(i)
        if pos then
            createGardenPlot(plotsFolder, i, pos + baseOffset)
        end
    end

    -- Restore saved plot state if session data provided
    if sessionData and sessionData.plots then
        for i = 1, plotCount do
            restorePlotState(folder, sessionData.plots[i], i)
        end
    end

    -- Add some decorative elements
    -- Path from center to plots
    local pathFolder = Instance.new("Folder")
    pathFolder.Name = "Paths"
    pathFolder.Parent = folder

    local pathStyleLevel = if sessionData and sessionData.upgrades
        then sessionData.upgrades.path_style or 1
        else 1
    local pathStyle = PathStyleRules.getStyle(pathStyleLevel)
    if not pathStyle then
        error("Invalid saved path style")
    end
    folder:SetAttribute("PathStyle", pathStyleLevel)

    for index = 1, plotCount do
        local pos = getPlotPosition(index)
        if pos then
            createPathSegment(pathFolder, pos, baseOffset, pathStyle)
        end
    end

    -- Add a small pond/water feature
    local pond = Instance.new("Part")
    pond.Name = "Pond"
    pond.Size = Vector3.new(12, 0.5, 12)
    pond.Position = Vector3.new(0, 0.25, 0) + baseOffset
    pond.Anchored = true
    pond.BrickColor = BrickColor.new("Bright blue")
    pond.Material = Enum.Material.Water
    pond.Transparency = 0.3
    pond.Shape = Enum.PartType.Cylinder
    pond.Parent = folder

    -- Restore decorative tiles
    if sessionData then
        local tileCount = sessionData.decorativeTileCount or 0
        if tileCount > 0 then
            WorldBuilder.addDecorativeTiles(folder, tileCount)
        end
    end

    -- Add and restore furniture
    local furnitureFolder = Instance.new("Folder")
    furnitureFolder.Name = "Furniture"
    furnitureFolder.Parent = folder

    if sessionData and sessionData.furniture then
        for furnitureType, positions in pairs(sessionData.furniture) do
            for _, pos in ipairs(positions) do
                WorldBuilder.addFurniture(folder, furnitureType, decodeFurniturePosition(pos))
            end
        end
    end

    -- Add and restore seasonal decorations
    local seasonalDecorFolder = Instance.new("Folder")
    seasonalDecorFolder.Name = "SeasonalDecorations"
    seasonalDecorFolder.Parent = folder

    if sessionData and sessionData.seasonalDecorations then
        for decorType, positions in pairs(sessionData.seasonalDecorations) do
            for _, pos in ipairs(positions) do
                WorldBuilder.addSeasonalDecor(folder, decorType, decodeFurniturePosition(pos))
            end
        end
    end
end

function WorldBuilder.init()
    print("[WorldBuilder] Initialized")

    -- Create global Workspace structures if they don't exist
    local Workspace = game:GetService("Workspace")

    -- Ensure Creatures folder exists for creature runtime instances
    local creaturesFolder = Workspace:FindFirstChild("Creatures")
    if not creaturesFolder then
        creaturesFolder = Instance.new("Folder")
        creaturesFolder.Name = "Creatures"
        creaturesFolder.Parent = Workspace
    end

    -- Ensure Habitats folder exists (created by HabitatManager but ensure it exists)
    local habitatsFolder = Workspace:FindFirstChild("Habitats")
    if not habitatsFolder then
        habitatsFolder = Instance.new("Folder")
        habitatsFolder.Name = "Habitats"
        habitatsFolder.Parent = Workspace
    end

    print("[WorldBuilder] Global world structures initialized")
end

return WorldBuilder
