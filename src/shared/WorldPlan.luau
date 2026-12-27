--[[
	WorldPlan — pure look and layout plan for every visible world prop.

	What: returns plain tables for the base field, checker walls, safe line,
	spawn, plots, zone floors, nests, guardian homes, packs and guardians.
	World, Items and Guardians build their instances from these tables, and
	tests/place.spec.luau checks the same data for part count, colours, sizes,
	text contrast, face gaps, labels and the safe line.
	Reads: config passed in by the caller. No Roblox APIs, so Lune can test it.
	Calls: no modules. Pure Luau math only.
]]--

local WorldPlan = {}

local function rgb(r: number, g: number, b: number)
	return { r = r, g = g, b = b }
end

local function vec(x: number, y: number, z: number)
	return { x = x, y = y, z = z }
end

-- Limits kept as named numbers so tests and docs name the same values.
WorldPlan.MIN_PART_SIZE = 0.5
WorldPlan.MIN_FACE_GAP = 0.005
WorldPlan.MIN_TEXT_CONTRAST = 4.5
WorldPlan.WALL_HEIGHT = 10
WorldPlan.WALL_THICKNESS = 1
-- Zone border strips are 4 studs deep: readable at player height and a clean tone
-- step at the start of each zone. Owner chose stage 2 map polish.
WorldPlan.ZONE_BORDER_DEPTH = 4
-- Wall checker tiles are 5 x 5 studs: 64 columns over the 320 stud lane, 2 rows over 10 studs.
-- Owner chose square checker tiles (stage 1 map polish).
WorldPlan.CHECKER_WALL_COLUMNS = 64
WorldPlan.CHECKER_WALL_ROWS = 2
-- The base top is a bright green studded slab, no painted checker overlay.
WorldPlan.BASE_TOP_SURFACE = "Studs"
WorldPlan.PLOT_BORDER_HEIGHT = 0.6
WorldPlan.PLOT_BORDER_WIDTH = 1
WorldPlan.PLOT_SIGN_DEPTH = 0.5
WorldPlan.GUARDIAN_RING_COUNT = 12
WorldPlan.GUARDIAN_RING_RADIUS_FACTOR = 1.15
WorldPlan.GUARDIAN_RING_BLOCK = 1.1
WorldPlan.GUARDIAN_RING_HEIGHT = 0.5
WorldPlan.PACK_VISIBLE_DISTANCE = 60
WorldPlan.PACK_MIN_PIXELS_AT_60 = 24
WorldPlan.PACK_MAX_NEON_PARTS = 1
WorldPlan.R15_GUARDIAN_ZONE = 1
WorldPlan.GUARDIAN_RIG_BY_ZONE = { "GuardianR15", "GuardianR15Zone2", "GuardianR15Zone3" }
-- Unit rigs are standard R15 bodies cloned at run time from ServerStorage.
-- GuardianR15 is the shared unit template; Hatch tints its body parts and
-- shoulder pads to the unit variant colour.
WorldPlan.UNIT_RIG_NAME = "GuardianR15"

function WorldPlan.unitRigName(): string
	return WorldPlan.UNIT_RIG_NAME
end

-- Every zone uses its R15 guardian template from ServerStorage.
function WorldPlan.usesR15Guardian(zoneIndex: number): boolean
	return WorldPlan.GUARDIAN_RIG_BY_ZONE[zoneIndex] ~= nil
end

function WorldPlan.guardianRigName(zoneIndex: number): string
	return WorldPlan.GUARDIAN_RIG_BY_ZONE[zoneIndex] or WorldPlan.GUARDIAN_RIG_BY_ZONE[1]
end

local COLORS = {
	WHITE = rgb(255, 255, 255),
	LABEL_DARK = rgb(18, 22, 30),
	SIGN_DARK = rgb(28, 36, 50),
	-- Owner chose a brighter green base, a crisp near-white and charcoal checker wall
	-- and a bright red Safe Zone line (stage 1 map polish).
	BASE_GREEN = rgb(94, 208, 78),
	WALL_LIGHT = rgb(244, 246, 250),
	WALL_DARK = rgb(38, 44, 56),
	SAFE_RED = rgb(226, 40, 40),
	SPAWN_BLUE = rgb(70, 140, 225),
	NEST_BROWN = rgb(104, 72, 46),
	RING_GOLD = rgb(255, 214, 64),
	GUARDIAN_EYE = rgb(255, 255, 255),
	GUARDIAN_MOUTH = rgb(20, 24, 30),
}
WorldPlan.COLORS = COLORS

local PLOT_FLOORS = {
	rgb(86, 150, 235),
	rgb(232, 190, 72),
	rgb(112, 200, 135),
	rgb(185, 130, 230),
}
WorldPlan.PLOT_FLOORS = PLOT_FLOORS

-- The game's three locked colours from docs/VFX.md: green #5CA86E (calm),
-- gold #FFD040 (reward), red #DC4646 (danger). The lane uses no other hue.
WorldPlan.LOCKED_COLORS = {
	green = rgb(92, 168, 110),
	gold = rgb(255, 208, 64),
	red = rgb(220, 70, 70),
}
-- Zone floor tones are darker shades of the locked colours so the white entry
-- label stays at 4.5:1 or better and each pack stays at 3:1 or better. Zone 1
-- starts in calm green, zone 2 steps to gold, zone 3 ends in danger red.
local ZONE_FLOORS = {
	rgb(44, 104, 68),
	rgb(130, 92, 20),
	rgb(132, 34, 38),
}
WorldPlan.ZONE_FLOORS = ZONE_FLOORS
-- Each zone starts with a full-width border strip in its locked colour.
local ZONE_BORDERS = {
	WorldPlan.LOCKED_COLORS.green,
	WorldPlan.LOCKED_COLORS.gold,
	WorldPlan.LOCKED_COLORS.red,
}
WorldPlan.ZONE_BORDERS = ZONE_BORDERS

local PACK_PALETTES = {
	{ body = rgb(255, 214, 64), band = rgb(84, 52, 30), accent = rgb(255, 255, 255) },
	{ body = rgb(64, 224, 240), band = rgb(20, 64, 84), accent = rgb(255, 255, 255) },
	{ body = rgb(255, 96, 176), band = rgb(92, 34, 82), accent = rgb(255, 255, 255) },
	{ body = rgb(255, 80, 80), band = rgb(96, 24, 24), accent = rgb(255, 255, 255) },
}
WorldPlan.PACK_PALETTES = PACK_PALETTES

WorldPlan.GUARDIAN_STATES = {
	asleep = { color = rgb(84, 190, 110) },
	awake = { color = rgb(230, 64, 64) },
	returning = { color = rgb(160, 170, 190) },
}

WorldPlan.FORBIDDEN_TEXT_WORDS = { "lock", "gate", "need", "speed", "unlock", "require" }

local function part(name: string, size, position, color, material: string?, shape: string?, topSurface: string?)
	return {
		name = name,
		size = size,
		position = position,
		color = color,
		material = material or "SmoothPlastic",
		shape = shape or "Block",
		topSurface = topSurface or "Smooth",
	}
end

local function baseWidth(config): number
	return config.plotCount * (config.plotSize.x + config.plotGap) + config.plotGap
end

local function plotCenter(config, plotIndex: number)
	local spacing = config.plotSize.x + config.plotGap
	local x = (plotIndex - (config.plotCount + 1) / 2) * spacing
	local z = -config.plotSize.z / 2 - config.plotGap
	return x, z
end

local function zoneBounds(config, zoneIndex: number)
	local length = config.laneLength / config.zoneCount
	local startZ = (zoneIndex - 1) * length
	local endZ = zoneIndex * length
	return {
		startZ = startZ,
		endZ = endZ,
		length = length,
		nestZ = startZ + length * config.nestQuarter,
	}
end

local function guardianHomes(config, zoneIndex: number)
	local bounds = zoneBounds(config, zoneIndex)
	local homes = {}
	for guardianIndex = 1, config.guardianCount do
		local offsetX = (guardianIndex - (config.guardianCount + 1) / 2) * (config.guardianSize + config.guardianSpacing)
		homes[guardianIndex] = vec(offsetX, config.guardianSize / 2, bounds.nestZ + config.guardianHomeOffset)
	end
	return homes
end

local function baseProp(config)
	local width = baseWidth(config)
	local depth = config.plotSize.z + config.plotGap
	return {
		kind = "Base",
		name = "Base",
		parts = {
			part(
				"BaseFloor",
				vec(width, config.baseFloorThickness, depth),
				vec(0, -config.baseFloorThickness / 2, -depth / 2),
				COLORS.BASE_GREEN,
				"SmoothPlastic",
				"Block",
				WorldPlan.BASE_TOP_SURFACE
			),
		},
		checkers = {},
		texts = {},
	}
end

local function wallsProp(config)
	local thickness = WorldPlan.WALL_THICKNESS
	local height = WorldPlan.WALL_HEIGHT
	local halfX = config.laneWidth / 2 + thickness / 2
	-- Walls start flush against the back edge of the red safe line so no base slab
	-- shows through between the line and the wall.
	local startZ = config.safeLineDepth / 2
	local centerZ = startZ + config.laneLength / 2
	return {
		kind = "Wall",
		name = "Walls",
		parts = {
			part(
				"WallLeft",
				vec(thickness, height, config.laneLength),
				vec(-halfX, height / 2, centerZ),
				COLORS.WALL_LIGHT
			),
			part(
				"WallRight",
				vec(thickness, height, config.laneLength),
				vec(halfX, height / 2, centerZ),
				COLORS.WALL_LIGHT
			),
		},
		checkers = {
			{
				partName = "WallLeft",
				face = "Right",
				columns = WorldPlan.CHECKER_WALL_COLUMNS,
				rows = WorldPlan.CHECKER_WALL_ROWS,
				colors = { COLORS.WALL_LIGHT, COLORS.WALL_DARK },
			},
			{
				partName = "WallRight",
				face = "Left",
				columns = WorldPlan.CHECKER_WALL_COLUMNS,
				rows = WorldPlan.CHECKER_WALL_ROWS,
				colors = { COLORS.WALL_LIGHT, COLORS.WALL_DARK },
			},
		},
		texts = {},
	}
end

local function safeLineProp(config)
	-- The red line marks the whole base edge, not only the 24 stud lane mouth.
	return {
		kind = "SafeLine",
		name = "SafeLine",
		parts = {
			part(
				"SafeLine",
				vec(baseWidth(config), config.safeLineThickness, config.safeLineDepth),
				vec(0, config.safeLineLift, 0),
				COLORS.SAFE_RED
			),
		},
		checkers = {},
		texts = {
			{
				partName = "SafeLine",
				style = "billboard",
				text = "SAFE LINE",
				fg = COLORS.WHITE,
				bg = COLORS.LABEL_DARK,
				height = config.safeLineLabelHeight,
				width = config.safeLineLabelWidth,
			},
		},
	}
end

local function spawnProp(config)
	return {
		kind = "Spawn",
		name = "Spawn",
		parts = {
			part(
				"BaseSpawn",
				vec(config.spawnPlatformSize, config.spawnPlatformThickness, config.spawnPlatformSize),
				vec(0, config.spawnPlatformLift, -config.plotSize.z / 2 - config.plotGap),
				COLORS.SPAWN_BLUE,
				"SmoothPlastic",
				"SpawnLocation"
			),
		},
		checkers = {},
		texts = {},
	}
end

local function plotProp(config, plotIndex: number)
	local x, z = plotCenter(config, plotIndex)
	local floorTop = config.plotLift + config.plotThickness / 2
	local borderH = WorldPlan.PLOT_BORDER_HEIGHT
	local borderW = WorldPlan.PLOT_BORDER_WIDTH
	local borderY = floorTop + borderH / 2
	local signDepth = WorldPlan.PLOT_SIGN_DEPTH
	local signZ = z - config.plotSize.z / 2 + borderW / 2
	local floorColor = PLOT_FLOORS[(plotIndex - 1) % #PLOT_FLOORS + 1]
	return {
		kind = "Plot",
		name = "Plot" .. plotIndex,
		index = plotIndex,
		parts = {
			part("PlotFloor" .. plotIndex, vec(config.plotSize.x, config.plotThickness, config.plotSize.z), vec(x, config.plotLift, z), floorColor),
			part(
				"PlotBorderBack" .. plotIndex,
				vec(config.plotSize.x, borderH, borderW),
				vec(x, borderY, z - config.plotSize.z / 2 + borderW / 2),
				COLORS.SIGN_DARK
			),
			part(
				"PlotBorderLeft" .. plotIndex,
				vec(borderW, borderH, config.plotSize.z - borderW),
				vec(x - config.plotSize.x / 2 + borderW / 2, borderY, z + borderW / 2),
				COLORS.SIGN_DARK
			),
			part(
				"PlotBorderRight" .. plotIndex,
				vec(borderW, borderH, config.plotSize.z - borderW),
				vec(x + config.plotSize.x / 2 - borderW / 2, borderY, z + borderW / 2),
				COLORS.SIGN_DARK
			),
			part(
				"PlotSign" .. plotIndex,
				vec(config.plotLabelWidth, config.plotLabelHeight, signDepth),
				vec(x, floorTop + borderH + config.plotLabelHeight / 2, signZ),
				COLORS.SIGN_DARK
			),
		},
		checkers = {},
		texts = {
			{
				partName = "PlotSign" .. plotIndex,
				style = "surface",
				face = "Back",
				text = string.format("PLOT %d - FREE", plotIndex),
				fg = COLORS.WHITE,
				bg = COLORS.SIGN_DARK,
				region = { x = 0.06, y = 0.1, width = 0.88, height = 0.8 },
				rotation = 0,
				role = "plotLabel",
			},
		},
	}
end

local function zoneFloorProp(config, zoneIndex: number)
	local bounds = zoneBounds(config, zoneIndex)
	local floorColor = ZONE_FLOORS[(zoneIndex - 1) % #ZONE_FLOORS + 1]
	local borderColor = ZONE_BORDERS[(zoneIndex - 1) % #ZONE_BORDERS + 1]
	local borderDepth = WorldPlan.ZONE_BORDER_DEPTH
	local floorStart = bounds.startZ + borderDepth
	local floorLength = bounds.length - borderDepth
	return {
		kind = "ZoneFloor",
		name = "ZoneFloor" .. zoneIndex,
		zoneIndex = zoneIndex,
		parts = {
			part(
				"ZoneFloor" .. zoneIndex,
				vec(config.laneWidth, config.baseFloorThickness, floorLength),
				vec(0, -config.baseFloorThickness / 2, (floorStart + bounds.endZ) / 2),
				floorColor
			),
			part(
				"ZoneBorder" .. zoneIndex,
				vec(config.laneWidth, config.baseFloorThickness, borderDepth),
				vec(0, -config.baseFloorThickness / 2, bounds.startZ + borderDepth / 2),
				borderColor
			),
		},
		checkers = {},
		texts = {
			{
				partName = "ZoneFloor" .. zoneIndex,
				style = "surface",
				face = "Top",
				text = string.upper(config.zoneNames[zoneIndex]),
				fg = COLORS.WHITE,
				bg = floorColor,
				region = { x = 0.08, y = 0.04, width = 0.84, height = 0.14 },
				rotation = 180,
				role = "zoneEntry",
			},
		},
	}
end

local function nestProp(config, zoneIndex: number)
	local bounds = zoneBounds(config, zoneIndex)
	return {
		kind = "Nest",
		name = "Nest" .. zoneIndex,
		zoneIndex = zoneIndex,
		parts = {
			part(
				"Nest" .. zoneIndex,
				vec(config.nestSize, config.nestThickness, config.nestSize),
				vec(0, config.nestLift, bounds.nestZ),
				COLORS.NEST_BROWN
			),
		},
		checkers = {},
		texts = {
			{
				partName = "Nest" .. zoneIndex,
				style = "billboard",
				text = string.format(
					"%s  %d coins  +%d/s",
					config.zoneNames[zoneIndex],
					config.prices[zoneIndex],
					config.incomePerSecond[zoneIndex]
				),
				fg = COLORS.WHITE,
				bg = COLORS.LABEL_DARK,
				height = config.nestLabelHeight,
				width = config.nestLabelWidth,
			},
		},
	}
end

function WorldPlan.packTemplate(config, zoneIndex: number)
	local size = config.itemSize
	local palette = PACK_PALETTES[(zoneIndex - 1) % #PACK_PALETTES + 1]
	local bodyH = size * 0.85
	local bandH = math.max(size * 0.22, WorldPlan.MIN_PART_SIZE)
	local accentH = math.max(size * 0.2, WorldPlan.MIN_PART_SIZE)
	local parts = {
		{
			name = "Body",
			role = "fixed",
			size = vec(size, bodyH, size * 0.7),
			offset = vec(0, 0, 0),
			color = palette.body,
			material = "SmoothPlastic",
			shape = "Block",
		},
		{
			name = "Band",
			role = "fixed",
			size = vec(size * 1.04, bandH, size * 0.78),
			offset = vec(0, 0, 0),
			color = palette.band,
			material = "SmoothPlastic",
			shape = "Block",
		},
		{
			name = "Accent",
			role = "fixed",
			size = vec(size * 0.34, accentH, size * 0.34),
			offset = vec(0, bodyH / 2 + accentH / 2, 0),
			color = palette.accent,
			material = "Neon",
			shape = "Block",
		},
	}
	local top = bodyH / 2 + accentH
	local bottom = -bodyH / 2
	return {
		kind = "Pack",
		zoneIndex = zoneIndex,
		parts = parts,
		palette = { palette.body, palette.band, palette.accent },
		primary = palette.body,
		height = top - bottom,
		top = top,
		bottom = bottom,
		width = size * 1.04,
		depth = size * 0.78,
	}
end

function WorldPlan.packRestPosition(config, nestZ: number, zoneIndex: number)
	local template = WorldPlan.packTemplate(config, zoneIndex)
	return vec(0, config.nestTopY - template.bottom, nestZ)
end

function WorldPlan.guardianTemplate(config)
	local size = config.guardianSize
	local headW = math.max(size * 0.75, WorldPlan.MIN_PART_SIZE)
	local headH = math.max(size * 0.55, WorldPlan.MIN_PART_SIZE)
	local headD = math.max(size * 0.65, WorldPlan.MIN_PART_SIZE)
	local eyeW = math.max(size * 0.15, WorldPlan.MIN_PART_SIZE)
	local eyeD = WorldPlan.MIN_PART_SIZE
	local mouthW = math.max(size * 0.35, WorldPlan.MIN_PART_SIZE)
	local mouthH = WorldPlan.MIN_PART_SIZE
	local headY = size / 2 + headH / 2
	local faceZ = -headD / 2 - eyeD / 2
	local parts = {
		{
			name = "Body",
			role = "state",
			size = vec(size, size, size * 0.9),
			offset = vec(0, 0, 0),
			material = "SmoothPlastic",
			shape = "Block",
		},
		{
			name = "Head",
			role = "state",
			size = vec(headW, headH, headD),
			offset = vec(0, headY, 0),
			material = "SmoothPlastic",
			shape = "Block",
		},
		{
			name = "EyeLeft",
			role = "fixed",
			size = vec(eyeW, eyeW, eyeD),
			offset = vec(-headW * 0.24, headY + headH * 0.25, faceZ),
			color = COLORS.GUARDIAN_EYE,
			material = "SmoothPlastic",
			shape = "Block",
		},
		{
			name = "EyeRight",
			role = "fixed",
			size = vec(eyeW, eyeW, eyeD),
			offset = vec(headW * 0.24, headY + headH * 0.25, faceZ),
			color = COLORS.GUARDIAN_EYE,
			material = "SmoothPlastic",
			shape = "Block",
		},
		{
			name = "Mouth",
			role = "fixed",
			size = vec(mouthW, mouthH, eyeD),
			offset = vec(0, headY - headH * 0.3, faceZ),
			color = COLORS.GUARDIAN_MOUTH,
			material = "SmoothPlastic",
			shape = "Block",
		},
	}
	return {
		kind = "Guardian",
		parts = parts,
		stateColors = WorldPlan.GUARDIAN_STATES,
		height = headY + headH / 2 - (-size / 2),
	}
end

local function ringProp(config, zoneIndex: number, guardianIndex: number, home)
	local radius = config.guardianSize * WorldPlan.GUARDIAN_RING_RADIUS_FACTOR
	local blockSize = WorldPlan.GUARDIAN_RING_BLOCK
	local ringHeight = WorldPlan.GUARDIAN_RING_HEIGHT
	local parts = {}
	for blockIndex = 0, WorldPlan.GUARDIAN_RING_COUNT - 1 do
		local angle = (blockIndex / WorldPlan.GUARDIAN_RING_COUNT) * math.pi * 2
		table.insert(parts, {
			name = string.format("RingBlock_%d_%d_%d", zoneIndex, guardianIndex, blockIndex + 1),
			size = vec(blockSize, ringHeight, blockSize),
			position = vec(home.x + math.cos(angle) * radius, ringHeight / 2, home.z + math.sin(angle) * radius),
			color = COLORS.RING_GOLD,
			material = "SmoothPlastic",
			shape = "Block",
		})
	end
	return {
		kind = "GuardianBase",
		name = string.format("GuardianBase_%d_%d", zoneIndex, guardianIndex),
		zoneIndex = zoneIndex,
		guardianIndex = guardianIndex,
		parts = parts,
		checkers = {},
		texts = {},
	}
end

local function packProp(config, zoneIndex: number, nestZ: number)
	local template = WorldPlan.packTemplate(config, zoneIndex)
	local rest = WorldPlan.packRestPosition(config, nestZ, zoneIndex)
	local parts = {}
	for _, item in template.parts do
		table.insert(parts, {
			name = string.format("%s_%d", item.name, zoneIndex),
			role = "fixed",
			size = item.size,
			position = vec(rest.x + item.offset.x, rest.y + item.offset.y, rest.z + item.offset.z),
			color = item.color,
			material = item.material,
			shape = item.shape,
		})
	end
	return {
		kind = "Pack",
		name = "Pack" .. zoneIndex,
		zoneIndex = zoneIndex,
		parts = parts,
		checkers = {},
		texts = {},
		palette = template.palette,
		primary = template.primary,
		width = template.width,
		depth = template.depth,
		height = template.height,
		bottom = template.bottom,
		top = template.top,
		restPosition = rest,
	}
end

function WorldPlan.promptAction(config): string
	return "Take " .. config.itemName
end

function WorldPlan.build(config)
	local props = {}
	table.insert(props, baseProp(config))
	table.insert(props, wallsProp(config))
	table.insert(props, safeLineProp(config))
	table.insert(props, spawnProp(config))

	for plotIndex = 1, config.plotCount do
		table.insert(props, plotProp(config, plotIndex))
	end

	local zones = {}
	for zoneIndex = 1, config.zoneCount do
		local bounds = zoneBounds(config, zoneIndex)
		table.insert(props, zoneFloorProp(config, zoneIndex))
		table.insert(props, nestProp(config, zoneIndex))
		table.insert(props, packProp(config, zoneIndex, bounds.nestZ))

		local homes = guardianHomes(config, zoneIndex)
		for guardianIndex, home in homes do
			table.insert(props, ringProp(config, zoneIndex, guardianIndex, home))
		end

		zones[zoneIndex] = {
			name = config.zoneNames[zoneIndex],
			nestPosition = WorldPlan.packRestPosition(config, bounds.nestZ, zoneIndex),
			guardianHomes = homes,
		}
	end

	local _, plotCenterZ = plotCenter(config, 1)
	return {
		props = props,
		zones = zones,
		placements = {
			safeLineZ = 0,
			plotFrontZ = plotCenterZ + config.plotSize.z / 2,
			plotBackZ = plotCenterZ - config.plotSize.z / 2,
		},
	}
end

function WorldPlan.countParts(config): number
	local plan = WorldPlan.build(config)
	local total = 0
	for _, prop in plan.props do
		total += #prop.parts
	end
	return total
end

return WorldPlan
