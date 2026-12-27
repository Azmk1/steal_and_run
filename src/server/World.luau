--[[
	World — builds the static world from WorldPlan.

	What: creates the base field (one bright green studded slab), checker walls
	with square tiles and lane end caps, base corner blocks, the full-width red
	safe line, spawn point, plots with borders and signs, zone floors with
	tone-step border strips and entry labels, sparse per-zone clutter, nests and
	guardian base rings. Packs and guardians are built by
	Items and Guardians from the same
	WorldPlan tables. Top studs are a Roblox SurfaceType, not extra parts.
	Reads: config (plot, lane, zone, label and geometry settings); WorldPlan.
	Calls: Rules.validateConfig, WorldPlan.build. No meshes or asset textures:
	checkers are code-built SurfaceGui tiles on one slab.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local WorldPlan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldPlan"))

local World = {}

local FACE = {
	Top = Enum.NormalId.Top,
	Bottom = Enum.NormalId.Bottom,
	Right = Enum.NormalId.Right,
	Left = Enum.NormalId.Left,
	Front = Enum.NormalId.Front,
	Back = Enum.NormalId.Back,
}

local function color3(value)
	return Color3.fromRGB(value.r, value.g, value.b)
end

local function vector3(value)
	return Vector3.new(value.x, value.y, value.z)
end

local function material(name: string)
	if name == "Neon" then
		return Enum.Material.Neon
	end
	return Enum.Material.SmoothPlastic
end

local function newPart(spec, parent: Instance): BasePart
	local isSpawn = spec.shape == "SpawnLocation"
	local part = Instance.new(if isSpawn then "SpawnLocation" else "Part")
	part.Name = spec.name
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = if spec.topSurface == "Studs" then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = material(spec.material)
	part.Size = vector3(spec.size)
	part.Position = vector3(spec.position)
	part.Color = color3(spec.color)
	if isSpawn then
		local spawn = part :: SpawnLocation
		spawn.Neutral = true
		spawn.Duration = 0
	else
		(part :: Part).Shape = Enum.PartType.Block
	end
	part.Parent = parent
	return part
end

local function addChecker(part: BasePart, spec)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Checker"
	gui.Face = FACE[spec.face]
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 4
	gui.AlwaysOnTop = false
	gui.Parent = part

	local tiles = Instance.new("Frame")
	tiles.Name = "Tiles"
	tiles.Size = UDim2.fromScale(1, 1)
	tiles.BackgroundTransparency = 1
	tiles.BorderSizePixel = 0
	tiles.Parent = gui

	for row = 0, spec.rows - 1 do
		for column = 0, spec.columns - 1 do
			local cell = Instance.new("Frame")
			cell.Name = string.format("Tile_%d_%d", row, column)
			cell.Position = UDim2.fromScale(column / spec.columns, row / spec.rows)
			cell.Size = UDim2.fromScale(1 / spec.columns, 1 / spec.rows)
			cell.BackgroundColor3 = color3(spec.colors[(column + row) % #spec.colors + 1])
			cell.BackgroundTransparency = 0
			cell.BorderSizePixel = 0
			cell.Parent = tiles
		end
	end
end

local function addBillboard(part: BasePart, spec): TextLabel
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromScale(spec.width, 1)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, spec.height, 0)
	billboard.MaxDistance = config.labelMaxDistance
	billboard.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = color3(spec.bg)
	label.BackgroundTransparency = 0
	label.BorderSizePixel = 0
	label.Text = spec.text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = color3(spec.fg)
	label.TextStrokeTransparency = config.labelTextStrokeTransparency
	label.Parent = billboard
	return label
end

local function addSurfaceText(part: BasePart, spec): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Label"
	gui.Face = FACE[spec.face]
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 4
	gui.AlwaysOnTop = false
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Text = spec.text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = color3(spec.fg)
	label.TextStrokeTransparency = config.labelTextStrokeTransparency
	label.Rotation = spec.rotation or 0
	label.Position = UDim2.fromScale(spec.region.x, spec.region.y)
	label.Size = UDim2.fromScale(spec.region.width, spec.region.height)
	label.Parent = gui
	return label
end

function World.build()
	local problem = Rules.validateConfig(config)
	assert(problem == nil, problem or "bad config")

	local plan = WorldPlan.build(config)

	local folder = Instance.new("Folder")
	folder.Name = "World"
	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = folder
	local laneFolder = Instance.new("Folder")
	laneFolder.Name = "Lane"
	laneFolder.Parent = folder

	local plotLabels: { [number]: TextLabel } = {}
	for _, prop in plan.props do
		if prop.kind ~= "Pack" and prop.kind ~= "Guardian" then
			local parent: Instance = folder
			if prop.kind == "Plot" then
				parent = plotsFolder
			elseif prop.kind == "ZoneFloor"
				or prop.kind == "Nest"
				or prop.kind == "GuardianBase"
				or prop.kind == "LaneEnd"
				or prop.kind == "Clutter"
			then
				parent = laneFolder
			end

			local made: { [string]: BasePart } = {}
			for _, spec in prop.parts do
				made[spec.name] = newPart(spec, parent)
			end
			for _, checker in prop.checkers or {} do
				local part = made[checker.partName]
				if part then
					addChecker(part, checker)
				end
			end
			for _, text in prop.texts or {} do
				local part = made[text.partName]
				if part then
					local label
					if text.style == "billboard" then
						label = addBillboard(part, text)
					else
						label = addSurfaceText(part, text)
					end
					if prop.kind == "Plot" and text.role == "plotLabel" then
						plotLabels[prop.index] = label
					end
				end
			end
		end
	end

	folder.Parent = workspace

	local plots = {}
	for index = 1, config.plotCount do
		plots[index] = { label = plotLabels[index] }
	end

	local zones = {}
	for zoneIndex = 1, config.zoneCount do
		local zoneData = plan.zones[zoneIndex]
		local homes = {}
		for guardianIndex, home in zoneData.guardianHomes do
			homes[guardianIndex] = vector3(home)
		end
		zones[zoneIndex] = {
			name = zoneData.name,
			nestPosition = vector3(zoneData.nestPosition),
			guardianHomes = homes,
		}
	end

	return {
		folder = folder,
		plots = plots,
		zones = zones,
	}
end

return World
