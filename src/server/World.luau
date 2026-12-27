--[[
	World — builds the static world.

	What: builds the base floor, red safe line, one spawn point, one row of
	plots and one straight lane of zones, each with a nest and guardian homes.
	Reads: config (plot, lane, zone, label and geometry settings).
	Calls: Rules.validateConfig, Rules.plotWidth, Rules.plotCenter,
	Rules.zoneBounds. Items and guardians are built by their own modules.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))

local World = {}

local PLOT_COLORS = {
	Color3.fromRGB(196, 228, 255),
	Color3.fromRGB(255, 232, 170),
	Color3.fromRGB(190, 240, 200),
	Color3.fromRGB(230, 200, 250),
}
local ZONE_COLORS = {
	Color3.fromRGB(176, 232, 178),
	Color3.fromRGB(244, 226, 166),
	Color3.fromRGB(160, 208, 246),
}

local function makeLabel(part: BasePart, text: string, height: number, width: number): TextLabel
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromScale(width, 1)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	billboard.MaxDistance = config.labelMaxDistance
	billboard.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = config.labelTextStrokeTransparency
	label.Parent = billboard
	return label
end

local function newPart(name: string, size: Vector3, position: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Size = size
	part.Position = position
	part.Color = color
	part.Parent = parent
	return part
end

function World.build()
	local problem = Rules.validateConfig(config)
	assert(problem == nil, problem or "bad config")

	local folder = Instance.new("Folder")
	folder.Name = "World"
	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = folder
	local laneFolder = Instance.new("Folder")
	laneFolder.Name = "Lane"
	laneFolder.Parent = folder

	local baseWidth = Rules.plotWidth(config)
	local baseDepth = config.plotSize.z + config.plotGap
	newPart(
		"BaseFloor",
		Vector3.new(baseWidth, config.baseFloorThickness, baseDepth),
		Vector3.new(0, -config.baseFloorThickness / 2, -baseDepth / 2),
		Color3.fromRGB(238, 242, 248),
		folder
	)
	local safeLine = newPart(
		"SafeLine",
		Vector3.new(config.laneWidth, config.safeLineThickness, config.safeLineDepth),
		Vector3.new(0, config.safeLineLift, 0),
		Color3.fromRGB(220, 45, 45),
		folder
	)
	makeLabel(safeLine, "SAFE LINE", config.safeLineLabelHeight, config.safeLineLabelWidth)

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "BaseSpawn"
	spawnLocation.Anchored = true
	spawnLocation.Size = Vector3.new(config.spawnPlatformSize, config.spawnPlatformThickness, config.spawnPlatformSize)
	spawnLocation.Position = Vector3.new(0, config.spawnPlatformLift, -config.plotSize.z / 2 - config.plotGap)
	spawnLocation.Color = Color3.fromRGB(120, 190, 255)
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.BottomSurface = Enum.SurfaceType.Smooth
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Parent = folder

	local plots = {}
	for index = 1, config.plotCount do
		local x, z = Rules.plotCenter(config, index)
		local floor = newPart(
			"Plot" .. index,
			Vector3.new(config.plotSize.x, config.plotThickness, config.plotSize.z),
			Vector3.new(x, config.plotLift, z),
			PLOT_COLORS[(index - 1) % #PLOT_COLORS + 1],
			plotsFolder
		)
		local label = makeLabel(floor, "Plot " .. index .. " • Free", config.plotLabelHeight, config.plotLabelWidth)
		plots[index] = { label = label }
	end

	local zones = {}
	for index = 1, config.zoneCount do
		local bounds = Rules.zoneBounds(config, index)
		newPart(
			"ZoneFloor" .. index,
			Vector3.new(config.laneWidth, config.baseFloorThickness, bounds.length),
			Vector3.new(0, -config.baseFloorThickness / 2, (bounds.startZ + bounds.endZ) / 2),
			ZONE_COLORS[(index - 1) % #ZONE_COLORS + 1],
			laneFolder
		)
		local nest = newPart(
			"Nest" .. index,
			Vector3.new(config.nestSize, config.nestThickness, config.nestSize),
			Vector3.new(0, config.nestLift, bounds.nestZ),
			Color3.fromRGB(120, 84, 58),
			laneFolder
		)
		makeLabel(
			nest,
			string.format("%s • %s coins • %s/s", bounds.name, tostring(config.prices[index]), tostring(config.incomePerSecond[index])),
			config.nestLabelHeight,
			config.nestLabelWidth
		)

		local guardianHomes = {}
		for guardianIndex = 1, config.guardianCount do
			local offsetX = (guardianIndex - (config.guardianCount + 1) / 2) * (config.guardianSize + config.guardianSpacing)
			guardianHomes[guardianIndex] = Vector3.new(offsetX, config.guardianSize / 2, bounds.nestZ + config.guardianHomeOffset)
		end

		zones[index] = {
			name = bounds.name,
			nestPosition = Vector3.new(0, config.nestTopY + config.itemSize / 2, bounds.nestZ),
			guardianHomes = guardianHomes,
		}
	end

	folder.Parent = workspace

	return {
		folder = folder,
		plots = plots,
		zones = zones,
	}
end

return World
