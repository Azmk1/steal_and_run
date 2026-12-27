--[[
	place.spec.luau — place tree and world look checks for the built place file.

	What: first checks the built place script tree, so a stranger's AI can see
	what broke if a require path or Rojo mapping changes. Then checks the pure
	WorldPlan: part count, three colours per prop, part sizes, text contrast,
	face gaps, box packs visible from 60 studs, readable guardians with base
	rings, plots with signs and no billboards, zone entry labels with no gate or
	locked words, checker walls, the safe line in front of the plots, lane end
	caps, base corner blocks and sparse per-zone clutter with a clear centre
	corridor.
	Run after:  rojo build default.project.json -o build/game.rbxl
	Then:       lune run tests/place.spec.luau
	These checks prove the built tree and the layout plan. They do not prove
	Roblox engine rendering or text orientation in Studio.
	Reads: build/game.rbxl, config.luau, src/shared/WorldPlan.luau,
	src/shared/Rules.luau.
	Calls: no server or client modules. Uses @lune/fs and @lune/roblox only.
]]--

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local config = require("../config")
local Rules = require("../src/shared/Rules")
local WorldPlan = require("../src/shared/WorldPlan")

local PLACE_PATH = "build/game.rbxl"
local BINARY_MAGIC = "<roblox!"

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
end

print("Steal-and-run template place checks")

check("place file exists (protects: the gate ran after the build)", fs.isFile(PLACE_PATH))
local contents = fs.readFile(PLACE_PATH)
check("place file starts with the binary .rbxl header (protects: Studio can open the place)", string.sub(contents, 1, #BINARY_MAGIC) == BINARY_MAGIC)

local game = roblox.deserializePlace(contents)
check("place deserializes (protects: the place file is not corrupt)", game ~= nil)

local replicatedStorage = game:GetService("ReplicatedStorage")
local configModule = replicatedStorage:FindFirstChild("Config")
check("ReplicatedStorage.Config exists (protects: server and client can require the one settings file)", configModule ~= nil)
check("Config is a ModuleScript (protects: config.luau is mapped to Config)", configModule ~= nil and configModule.ClassName == "ModuleScript")
local shared = replicatedStorage:FindFirstChild("Shared")
check("ReplicatedStorage.Shared exists (protects: shared Rules path)", shared ~= nil)
check("Shared.Rules exists (protects: server can require Rules for math and validation)", shared ~= nil and shared:FindFirstChild("Rules") ~= nil)
check("Shared.WorldPlan exists (protects: world build and look checks share one layout plan)", shared ~= nil and shared:FindFirstChild("WorldPlan") ~= nil)
check("Shared.UnitLook exists (protects: the server and the tests build unit looks from one module)", shared ~= nil and shared:FindFirstChild("UnitLook") ~= nil)
check("Shared.UnitPanel exists (protects: the UNITS panel rows and footer come from one shared module)", shared ~= nil and shared:FindFirstChild("UnitPanel") ~= nil)

local serverScriptService = game:GetService("ServerScriptService")
local server = serverScriptService:FindFirstChild("Server")
check("ServerScriptService.Server exists (protects: the server entry point runs)", server ~= nil)
check("Server is a Script (protects: init.server.luau runs on the server)", server ~= nil and server.ClassName == "Script")
for _, moduleName in { "World", "PlayerData", "Plots", "Items", "Guardians", "Economy", "Hatch" } do
	check("Server." .. moduleName .. " exists (protects: server require path for " .. moduleName .. ")", server ~= nil and server:FindFirstChild(moduleName) ~= nil)
end

local starterPlayer = game:GetService("StarterPlayer")
local starterPlayerScripts = starterPlayer:FindFirstChild("StarterPlayerScripts")
local client = starterPlayerScripts and starterPlayerScripts:FindFirstChild("Client")
check("StarterPlayerScripts.Client exists (protects: the HUD starts for each player)", client ~= nil)
check("Client is a LocalScript (protects: init.client.luau runs on the client)", client ~= nil and client.ClassName == "LocalScript")

-- World look checks from the same WorldPlan the runtime uses.
local plan = WorldPlan.build(config)
local allParts = {}
for _, prop in plan.props do
	for _, part in prop.parts do
		table.insert(allParts, { prop = prop, part = part })
	end
end

local function colorKey(color)
	return string.format("%d,%d,%d", color.r, color.g, color.b)
end

local function collectColors(prop, stateKey: string)
	local seen = {}
	local function add(color)
		if color then
			seen[colorKey(color)] = true
		end
	end
	for _, part in prop.parts do
		if part.role == "state" and prop.stateColors then
			add(prop.stateColors[stateKey].color)
		else
			add(part.color)
		end
	end
	for _, checker in prop.checkers or {} do
		for _, color in checker.colors do
			add(color)
		end
	end
	for _, text in prop.texts or {} do
		add(text.fg)
		add(text.bg)
	end
	return seen
end

local function countKeys(map): number
	local total = 0
	for _ in map do
		total += 1
	end
	return total
end

local paletteProblems = {}
local maxPalette = 0
for _, prop in plan.props do
	local stateKeys = if prop.kind == "Guardian" then { "asleep", "awake", "returning" } else { "default" }
	for _, stateKey in stateKeys do
		local count = countKeys(collectColors(prop, stateKey))
		maxPalette = math.max(maxPalette, count)
		if count > 3 then
			table.insert(paletteProblems, string.format("%s(%s)=%d", prop.name, tostring(stateKey), count))
		end
	end
end
check(
	"every prop uses at most three colours (protects: simple three-colour props)",
	#paletteProblems == 0,
	string.format("max %d colours%s", maxPalette, if #paletteProblems > 0 then "; " .. table.concat(paletteProblems, ", ") else "")
)

local planPartCount = #allParts
check(
	"planned world stays under 3,000 parts (protects: the part budget)",
	planPartCount < 3000 and planPartCount == WorldPlan.countParts(config) and planPartCount == Rules.estimatedPartCount(config),
	string.format("%d parts; budget %d; Rules estimate %d", planPartCount, config.partBudget, Rules.estimatedPartCount(config))
)

local minDimension = math.huge
local minDimensionName = ""
local sizeProblems = {}
for _, entry in allParts do
	local part = entry.part
	local smallest = math.min(part.size.x, part.size.y, part.size.z)
	if smallest < minDimension then
		minDimension = smallest
		minDimensionName = entry.prop.name .. "." .. part.name
	end
	if smallest < WorldPlan.MIN_PART_SIZE - 1e-9 then
		table.insert(sizeProblems, string.format("%s.%s=%.2f", entry.prop.name, part.name, smallest))
	end
end
check(
	"no part is smaller than 0.5 studs on any axis (protects: chunky simple parts)",
	#sizeProblems == 0,
	string.format("smallest %.2f studs on %s%s", minDimension, minDimensionName, if #sizeProblems > 0 then "; bad: " .. table.concat(sizeProblems, ", ") else "")
)

local function channel(value: number): number
	local c = value / 255
	if c <= 0.03928 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function luminance(color): number
	return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
end

local function contrastRatio(a, b): number
	local la = luminance(a)
	local lb = luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

local worldTexts = {}
for _, prop in plan.props do
	for _, text in prop.texts or {} do
		table.insert(worldTexts, { prop = prop, text = text })
	end
end

local minContrast = math.huge
local minContrastName = ""
local contrastProblems = {}
for _, entry in worldTexts do
	local ratio = contrastRatio(entry.text.fg, entry.text.bg)
	local name = entry.prop.name .. "." .. entry.text.partName
	if ratio < minContrast then
		minContrast = ratio
		minContrastName = name
	end
	if ratio < WorldPlan.MIN_TEXT_CONTRAST - 1e-9 then
		table.insert(contrastProblems, string.format("%s=%.2f:1", name, ratio))
	end
end
check(
	"every world label has text contrast at least 4.5:1 (protects: readable text on every floor and sign)",
	#contrastProblems == 0,
	string.format("lowest %.2f:1 on %s%s", minContrast, minContrastName, if #contrastProblems > 0 then "; bad: " .. table.concat(contrastProblems, ", ") else "")
)

local function axisValue(vector, axis: number): number
	if axis == 1 then
		return vector.x
	elseif axis == 2 then
		return vector.y
	end
	return vector.z
end

local faceProblems = {}
for i = 1, #allParts do
	local a = allParts[i].part
	for j = i + 1, #allParts do
		local b = allParts[j].part
		for axis = 1, 3 do
			local centerA = axisValue(a.position, axis)
			local sizeA = axisValue(a.size, axis)
			local centerB = axisValue(b.position, axis)
			local sizeB = axisValue(b.size, axis)
			for _, sign in { 1, -1 } do
				local planeA = centerA + sign * sizeA / 2
				local planeB = centerB + sign * sizeB / 2
				if math.abs(planeA - planeB) < WorldPlan.MIN_FACE_GAP then
					local overlaps = true
					for other = 1, 3 do
						if other ~= axis then
							local aMin = axisValue(a.position, other) - axisValue(a.size, other) / 2
							local aMax = axisValue(a.position, other) + axisValue(a.size, other) / 2
							local bMin = axisValue(b.position, other) - axisValue(b.size, other) / 2
							local bMax = axisValue(b.position, other) + axisValue(b.size, other) / 2
							if math.min(aMax, bMax) - math.max(aMin, bMin) <= 1e-6 then
								overlaps = false
								break
							end
						end
					end
					if overlaps then
						table.insert(
							faceProblems,
							string.format(
								"%s.%s and %s.%s axis %d sign %d at %.4f",
								allParts[i].prop.name,
								a.name,
								allParts[j].prop.name,
								b.name,
								axis,
								sign,
								planeA
							)
						)
					end
				end
			end
		end
	end
end
check(
	"no two same-facing faces are closer than 0.005 studs (protects: no flickering or z-fighting faces)",
	#faceProblems == 0,
	if #faceProblems == 0
		then string.format("%d part pairs checked; gap limit %.3f studs", #allParts * (#allParts - 1) / 2, WorldPlan.MIN_FACE_GAP)
		else table.concat(faceProblems, "; ", 1, math.min(#faceProblems, 4))
)

local visibleTexts = {}
for _, entry in worldTexts do
	table.insert(visibleTexts, { label = entry.prop.name .. "." .. entry.text.partName, text = entry.text.text })
end
table.insert(visibleTexts, { label = "prompt action", text = WorldPlan.promptAction(config) })
for _, zoneName in config.zoneNames do
	table.insert(visibleTexts, { label = "prompt object", text = zoneName })
end
local forbiddenProblems = {}
for _, entry in visibleTexts do
	local lowerText = string.lower(entry.text)
	for _, word in WorldPlan.FORBIDDEN_TEXT_WORDS do
		if string.find(lowerText, word, 1, true) then
			table.insert(forbiddenProblems, string.format("%s contains '%s': %s", entry.label, word, entry.text))
			break
		end
	end
end
check(
	"no zone-gate sign or locked-zone text anywhere (protects: no locks, gates or speed signs in visible world text)",
	#forbiddenProblems == 0,
	string.format("%d visible texts checked%s", #visibleTexts, if #forbiddenProblems > 0 then "; " .. table.concat(forbiddenProblems, "; ") else "")
)

local zoneLabelProblems = {}
local zoneFloorColors = {}
for zoneIndex = 1, config.zoneCount do
	local found = false
	for _, prop in plan.props do
		if prop.kind == "ZoneFloor" and prop.zoneIndex == zoneIndex then
			for _, text in prop.texts or {} do
				if text.role == "zoneEntry" and string.lower(text.text) == string.lower(config.zoneNames[zoneIndex]) then
					found = true
				end
			end
			table.insert(zoneFloorColors, colorKey(prop.parts[1].color))
		end
	end
	if not found then
		table.insert(zoneLabelProblems, "ZoneFloor" .. zoneIndex)
	end
end
local uniqueZoneFloors = {}
for _, key in zoneFloorColors do
	uniqueZoneFloors[key] = true
end
check(
	"each zone has its own floor colour and one plain-text entry label on its floor (protects: players can tell where they are from far away)",
	#zoneLabelProblems == 0 and countKeys(uniqueZoneFloors) == config.zoneCount and #zoneFloorColors == config.zoneCount,
	string.format("%d zones, %d floor colours, labels: %s", #zoneFloorColors, countKeys(uniqueZoneFloors), if #zoneLabelProblems == 0 then "ok" else table.concat(zoneLabelProblems, ", "))
)

-- The lane uses only the three locked game colours (green, gold, red) and their
-- darker shades. Each zone starts with a full-width border strip in its locked
-- colour, then its floor continues in a darker shade of that same colour.
local LOCKED_ZONE_BORDERS = {
	{ name = "green", color = { r = 92, g = 168, b = 110 } },
	{ name = "gold", color = { r = 255, g = 208, b = 64 } },
	{ name = "red", color = { r = 220, g = 70, b = 70 } },
}
local zoneBorderProblems = {}
local zoneBorderCount = 0
for zoneIndex = 1, config.zoneCount do
	local bounds = Rules.zoneBounds(config, zoneIndex)
	local prop = nil
	for _, candidate in plan.props do
		if candidate.kind == "ZoneFloor" and candidate.zoneIndex == zoneIndex then
			prop = candidate
		end
	end
	local locked = LOCKED_ZONE_BORDERS[zoneIndex]
	if prop == nil or locked == nil or #prop.parts ~= 2 then
		table.insert(zoneBorderProblems, "ZoneFloor" .. zoneIndex .. " parts")
	else
		local floor = prop.parts[1]
		local border = prop.parts[2]
		local floorStart = floor.position.z - floor.size.z / 2
		local floorEnd = floor.position.z + floor.size.z / 2
		local borderStart = border.position.z - border.size.z / 2
		local borderEnd = border.position.z + border.size.z / 2
		local darker = floor.color.r <= locked.color.r
			and floor.color.g <= locked.color.g
			and floor.color.b <= locked.color.b
			and colorKey(floor.color) ~= colorKey(locked.color)
		zoneBorderCount += 1
		if floor.name ~= "ZoneFloor" .. zoneIndex
			or border.name ~= "ZoneBorder" .. zoneIndex
			or not darker
			or colorKey(border.color) ~= colorKey(locked.color)
			or border.size.x ~= config.laneWidth
			or border.size.x ~= floor.size.x
			or math.abs(border.size.z - WorldPlan.ZONE_BORDER_DEPTH) > 1e-9
			or math.abs(borderStart - bounds.startZ) > 1e-9
			or math.abs(borderEnd - floorStart) > 1e-9
			or math.abs(floorStart - (bounds.startZ + WorldPlan.ZONE_BORDER_DEPTH)) > 1e-9
			or math.abs(floorEnd - bounds.endZ) > 1e-9
			or border.size.y ~= config.baseFloorThickness
			or math.abs(border.position.y - floor.position.y) > 1e-9
		then
			table.insert(zoneBorderProblems, "ZoneFloor" .. zoneIndex .. " border")
		end
	end
end
check(
	"each zone starts with a full-width border strip in its locked colour and a floor in a darker shade of that colour (protects: zone borders read at player height and from the base with no fourth colour)",
	#zoneBorderProblems == 0 and zoneBorderCount == config.zoneCount,
	string.format(
		"%d zones, %s borders %s, strips %.1f studs deep, floors darker shades; %s",
		zoneBorderCount,
		if zoneBorderCount == 3 then "green/gold/red" else "check",
		if zoneBorderCount == 3 then "rgb(92,168,110)/rgb(255,208,64)/rgb(220,70,70)" else "",
		WorldPlan.ZONE_BORDER_DEPTH,
		if #zoneBorderProblems == 0 then "ok" else table.concat(zoneBorderProblems, ", ")
	)
)

-- Map stage 3: lane end caps close the far end, base corner blocks finish the
-- field edge, and sparse per-zone clutter sits only at the lane sides.
local laneEndProp = nil
local baseCornerProp = nil
for _, prop in plan.props do
	if prop.kind == "LaneEnd" then
		laneEndProp = prop
	elseif prop.kind == "BaseCorner" then
		baseCornerProp = prop
	end
end

local laneEndProblems = {}
local laneEndDetail = "missing LaneEnd prop"
if laneEndProp == nil or #laneEndProp.parts ~= 2 then
	table.insert(laneEndProblems, "LaneEnd needs 2 parts")
else
	local endZ = config.safeLineDepth / 2 + config.laneLength
	local expectedMinX = -config.laneWidth / 2
	local expectedMaxX = config.laneWidth / 2
	local minX = math.huge
	local maxX = -math.huge
	for _, cap in laneEndProp.parts do
		local capMinX = cap.position.x - cap.size.x / 2
		local capMaxX = cap.position.x + cap.size.x / 2
		minX = math.min(minX, capMinX)
		maxX = math.max(maxX, capMaxX)
		if math.abs(cap.position.z - endZ) > 1e-9
			or math.abs(cap.size.z - WorldPlan.LANE_END_CAP_DEPTH) > 1e-9
			or math.abs(cap.size.y - WorldPlan.WALL_HEIGHT) > 1e-9
			or math.abs(cap.position.y - WorldPlan.WALL_HEIGHT / 2) > 1e-9
			or cap.size.x <= 0
			or cap.shape ~= "Block"
		then
			table.insert(laneEndProblems, cap.name)
		end
	end
	if math.abs(minX - expectedMinX) > 1e-9 or math.abs(maxX - expectedMaxX) > 1e-9 then
		table.insert(laneEndProblems, string.format("x span %.1f to %.1f", minX, maxX))
	end
	if #laneEndProp.checkers ~= 0 or #laneEndProp.texts ~= 0 then
		table.insert(laneEndProblems, "end caps must be plain parts")
	end
	laneEndDetail = string.format(
		"2 caps, %.0f studs tall, z=%.1f, x %.0f to %.0f, no text or checker",
		WorldPlan.WALL_HEIGHT,
		endZ,
		minX,
		maxX
	)
end
check(
	"2 wall-height end caps at z=320.5 span the lane and close the far end (protects: the track reads as a closed box with no open lane end)",
	#laneEndProblems == 0,
	if #laneEndProblems == 0 then laneEndDetail else laneEndDetail .. "; bad: " .. table.concat(laneEndProblems, ", ")
)

local cornerProblems = {}
local cornerDetail = "missing BaseCorner prop"
if baseCornerProp == nil or #baseCornerProp.parts ~= 4 then
	table.insert(cornerProblems, "BaseCorner needs 4 parts")
else
	local size = WorldPlan.BASE_CORNER_SIZE
	local height = WorldPlan.BASE_CORNER_HEIGHT
	local halfWidth = (config.plotCount * (config.plotSize.x + config.plotGap) + config.plotGap) / 2
	local depth = config.plotSize.z + config.plotGap
	local expectedX = halfWidth - size / 2
	local backZ = -depth + size / 2
	local frontZ = -config.safeLineDepth / 2 - size / 2
	local seenCorners = {}
	for _, post in baseCornerProp.parts do
		local key = string.format("%.2f,%.2f", post.position.x, post.position.z)
		local onCorner = math.abs(math.abs(post.position.x) - expectedX) <= 1e-9
			and (math.abs(post.position.z - backZ) <= 1e-9 or math.abs(post.position.z - frontZ) <= 1e-9)
		if post.size.x ~= size
			or post.size.y ~= height
			or post.size.z ~= size
			or math.abs(post.position.y - height / 2) > 1e-9
			or post.shape ~= "Block"
			or not onCorner
			or seenCorners[key]
		then
			table.insert(cornerProblems, post.name)
		end
		seenCorners[key] = true
	end
	if countKeys(seenCorners) ~= 4 then
		table.insert(cornerProblems, "needs 4 different corners")
	end
	if #baseCornerProp.checkers ~= 0 or #baseCornerProp.texts ~= 0 then
		table.insert(cornerProblems, "corner blocks must be plain parts")
	end
	cornerDetail = string.format("4 blocks, %d x %d x %d studs on the base top, back z=%.1f, front z=%.1f, x=+/-%.1f", size, height, size, backZ, frontZ, expectedX)
end
check(
	"4 low corner blocks sit on the base corners (protects: the field edge reads as built)",
	#cornerProblems == 0,
	if #cornerProblems == 0 then cornerDetail else cornerDetail .. "; bad: " .. table.concat(cornerProblems, ", ")
)

local expectedClutter = { 6, 4, 3 }
local clutterPropsByZone = {}
local clutterParts = {}
local clutterCountProblems = {}
local clutterCountDetail = ""
for _, prop in plan.props do
	if prop.kind == "Clutter" then
		local zone = prop.zoneIndex
		if clutterPropsByZone[zone] ~= nil then
			table.insert(clutterCountProblems, "zone " .. tostring(zone) .. " has two clutter props")
		end
		clutterPropsByZone[zone] = prop
		for _, part in prop.parts do
			table.insert(clutterParts, { prop = prop, part = part })
		end
	end
end
local partTotal = 0
for zoneIndex = 1, config.zoneCount do
	local prop = clutterPropsByZone[zoneIndex]
	local wanted = expectedClutter[zoneIndex] or 3
	local bounds = Rules.zoneBounds(config, zoneIndex)
	if prop == nil then
		table.insert(clutterCountProblems, "zone " .. zoneIndex .. " has no clutter")
	else
		partTotal += #prop.parts
		if #prop.parts ~= wanted then
			table.insert(clutterCountProblems, string.format("zone %d has %d parts, wanted %d", zoneIndex, #prop.parts, wanted))
		end
		local minZ = math.huge
		local maxZ = -math.huge
		for _, part in prop.parts do
			minZ = math.min(minZ, part.position.z - part.size.z / 2)
			maxZ = math.max(maxZ, part.position.z + part.size.z / 2)
		end
		if maxZ - minZ < bounds.length * 0.4 - 1e-9 then
			table.insert(clutterCountProblems, string.format("zone %d clutter spans only %.1f studs", zoneIndex, maxZ - minZ))
		end
	end
end
clutterCountDetail = string.format(
	"%d clutter props, %d parts (zone counts %d/%d/%d), spread over each zone%s",
	#plan.props > 0 and countKeys(clutterPropsByZone) or 0,
	partTotal,
	#(clutterPropsByZone[1] and clutterPropsByZone[1].parts or {}),
	#(clutterPropsByZone[2] and clutterPropsByZone[2].parts or {}),
	#(clutterPropsByZone[3] and clutterPropsByZone[3].parts or {}),
	if #clutterCountProblems == 0 then "" else "; bad: " .. table.concat(clutterCountProblems, ", ")
)
check(
	"each zone has one sparse clutter cluster, total 13 parts (protects: small, sparse clutter that tells zones apart by density)",
	#clutterCountProblems == 0 and partTotal == 13 and countKeys(clutterPropsByZone) == config.zoneCount,
	clutterCountDetail
)

local clutterLookProblems = {}
local clutterLaneProblems = {}
local minClutterInner = math.huge
local clutterNames = {}
for _, entry in clutterParts do
	local prop = entry.prop
	local part = entry.part
	local bounds = Rules.zoneBounds(config, prop.zoneIndex)
	local locked = WorldPlan.LOCKED_COLORS[({ "green", "gold", "red" })[prop.zoneIndex] or "green"]
	local smallest = math.min(part.size.x, part.size.y, part.size.z)
	local largest = math.max(part.size.x, part.size.y, part.size.z)
	local inner = math.abs(part.position.x) - part.size.x / 2
	local outer = math.abs(part.position.x) + part.size.x / 2
	local minZ = part.position.z - part.size.z / 2
	local maxZ = part.position.z + part.size.z / 2
	clutterNames[prop.clutterName or "?"] = true
	minClutterInner = math.min(minClutterInner, inner)
	if maxZ > config.laneLength + 1e-9 or minZ < bounds.startZ - 1e-9 or maxZ > bounds.endZ + 1e-9 then
		table.insert(clutterLaneProblems, part.name .. " z outside its zone")
	end
	if inner < WorldPlan.LANE_CLEAR_HALF_WIDTH - 1e-9 then
		table.insert(clutterLaneProblems, string.format("%s inner x %.2f", part.name, inner))
	end
	if outer > config.laneWidth / 2 - WorldPlan.CLUTTER_WALL_GAP + 1e-9 then
		table.insert(clutterLaneProblems, string.format("%s outer x %.2f", part.name, outer))
	end
	if colorKey(part.color) ~= colorKey(locked) then
		table.insert(clutterLaneProblems, part.name .. " colour is not its locked zone colour")
	end
	if math.abs(part.position.y - part.size.y / 2) > 1e-9 then
		table.insert(clutterLaneProblems, part.name .. " is not resting on the lane floor")
	end
	if smallest < WorldPlan.CLUTTER_MIN_SIZE - 1e-9
		or largest > WorldPlan.CLUTTER_MAX_SIZE + 1e-9
		or part.shape ~= "Block"
		or part.material ~= "SmoothPlastic"
		or part.meshId ~= nil
		or part.texture ~= nil
		or part.script ~= nil
		then
		table.insert(clutterLookProblems, part.name)
	end
end
for _, zoneIndex in { 1, 2, 3 } do
	local prop = clutterPropsByZone[zoneIndex]
	if prop == nil or #prop.texts ~= 0 or #prop.checkers ~= 0 or prop.script ~= nil or prop.scripts ~= nil then
		table.insert(clutterLookProblems, "zone " .. zoneIndex .. " clutter has text, checker or script")
	end
end
check(
	"clutter is 2 to 4 studs on every axis, axis-aligned Block parts, SmoothPlastic, no mesh, texture, text, checker or script (protects: low-cost simple props)",
	#clutterLookProblems == 0 and #clutterParts > 0 and countKeys(clutterNames) == config.zoneCount,
	string.format("%d parts, shapes %s%s", #clutterParts, table.concat({ "Shrub", "Crate", "Rock" }, "/"), if #clutterLookProblems == 0 then "" else "; bad: " .. table.concat(clutterLookProblems, ", "))
)
check(
	"clutter stays inside its zone lane edge and uses only its locked zone colour (protects: no fourth colour and nothing on the walls or outside the lane)",
	#clutterLaneProblems == 0,
	string.format("%d parts, z inside each zone, outer x at lane edge minus %.1f studs, 3 locked colours%s", #clutterParts, WorldPlan.CLUTTER_WALL_GAP, if #clutterLaneProblems == 0 then "" else "; bad: " .. table.concat(clutterLaneProblems, ", "))
)

local corridorProblems = {}
local spawnZ = -config.plotSize.z / 2 - config.plotGap
for _, entry in clutterParts do
	local part = entry.part
	local minZ = part.position.z - part.size.z / 2
	local maxZ = part.position.z + part.size.z / 2
	local inner = math.abs(part.position.x) - part.size.x / 2
	for zoneIndex = 1, config.zoneCount do
		local nestZ = Rules.zoneBounds(config, zoneIndex).nestZ
		if maxZ >= spawnZ - 1e-9 and minZ <= nestZ + 1e-9 and inner < WorldPlan.LANE_CLEAR_HALF_WIDTH - 1e-9 then
			table.insert(corridorProblems, string.format("%s blocks spawn to zone %d nest", part.name, zoneIndex))
		end
	end
end
local clearGap = minClutterInner * 2
check(
	"clutter leaves a straight clear corridor of at least 15 studs from spawn to every nest (protects: a carrier can always run down the lane)",
	#corridorProblems == 0 and clearGap >= WorldPlan.LANE_CLEAR_HALF_WIDTH * 2 - 1e-9,
	if #corridorProblems == 0
		then string.format("narrowest inner face %.2f studs from centre, clear gap %.2f studs along the whole lane", minClutterInner, clearGap)
		else table.concat(corridorProblems, "; ")
)

check(
	"safe line stays in front of the plots (protects: the red line is still between base and lane)",
	plan.placements.safeLineZ > plan.placements.plotFrontZ and plan.placements.safeLineZ - plan.placements.plotFrontZ >= 1 - 1e-9,
	string.format("safe line z=%.2f, plot front z=%.2f", plan.placements.safeLineZ, plan.placements.plotFrontZ)
)

local baseProp = nil
local wallProp = nil
for _, prop in plan.props do
	if prop.kind == "Base" then
		baseProp = prop
	elseif prop.kind == "Wall" then
		wallProp = prop
	end
end
local baseColor = if baseProp then baseProp.parts[1].color else { r = 0, g = 0, b = 0 }
local expectedBaseWidth = config.plotCount * (config.plotSize.x + config.plotGap) + config.plotGap
local baseFloor = if baseProp then baseProp.parts[1] else nil
local baseDetail = "missing Base prop"
if baseProp and baseFloor then
	baseDetail = string.format(
		"1 slab, %.0f x %.0f studs, %s top, no checker overlay, rgb(%d,%d,%d)",
		baseFloor.size.x,
		baseFloor.size.z,
		baseFloor.topSurface,
		baseColor.r,
		baseColor.g,
		baseColor.b
	)
end
check(
	"base field is one wide bright green studded slab with no painted checker (protects: wide flat studded green base like the chosen layout)",
	baseProp ~= nil
		and baseFloor ~= nil
		and #baseProp.parts == 1
		and #baseProp.checkers == 0
		and baseFloor.size.x == expectedBaseWidth
		and baseFloor.size.z == config.plotSize.z + config.plotGap
		and baseFloor.topSurface == WorldPlan.BASE_TOP_SURFACE
		and baseColor.g >= 190
		and baseColor.g > baseColor.r + 60
		and baseColor.g > baseColor.b + 60,
	baseDetail
)

local wallOk = wallProp ~= nil and #wallProp.parts == 2 and #wallProp.checkers == 2
local wallHeight = 0
local wallTileDetail = "missing Wall prop"
if wallProp then
	wallHeight = wallProp.parts[1].size.y
	for _, part in wallProp.parts do
		local startZ = part.position.z - part.size.z / 2
		local endZ = part.position.z + part.size.z / 2
		if part.size.y < 9 - 1e-9
			or part.size.y > 10 + 1e-9
			or math.abs(startZ - config.safeLineDepth / 2) > 1e-9
			or endZ < config.laneLength - 1e-9
		then
			wallOk = false
		end
	end
	if #wallProp.checkers == 2 then
		local checker = wallProp.checkers[1]
		local tileWidth = config.laneLength / checker.columns
		local tileHeight = wallHeight / checker.rows
		local ratio = math.max(tileWidth / tileHeight, tileHeight / tileWidth)
		local colorsDiffer = colorKey(checker.colors[1]) ~= colorKey(checker.colors[2])
		if ratio > 1.05 or tileHeight < WorldPlan.MIN_PART_SIZE or not colorsDiffer then
			wallOk = false
		end
		wallTileDetail = string.format(
			"2 walls, %.2f studs tall, z %.1f to %.1f, %d x %d tiles of %.2f x %.2f studs, 2 checker overlays",
			wallHeight,
			config.safeLineDepth / 2,
			config.safeLineDepth / 2 + config.laneLength,
			checker.columns,
			checker.rows,
			tileWidth,
			tileHeight
		)
	end
end
check(
	"two flat checker walls sit flush against the safe line, are 9 to 10 studs tall and use square checker tiles (protects: no gap at the line, nobody can jump over the lane walls and the checker reads as a checker)",
	wallOk,
	wallTileDetail
)

local fullSafeLine = nil
for _, prop in plan.props do
	if prop.kind == "SafeLine" then
		fullSafeLine = prop
	end
end
local safeLineOk = false
local safeLineDetail = "missing SafeLine prop"
if fullSafeLine then
	local line = fullSafeLine.parts[1]
	local lineColor = line.color
	safeLineOk = line.size.x == expectedBaseWidth
		and line.size.z == config.safeLineDepth
		and math.abs(line.position.z - plan.placements.safeLineZ) < 1e-9
		and line.position.z - line.size.z / 2 >= plan.placements.plotFrontZ
		and lineColor.r > lineColor.g + 80
		and lineColor.r > lineColor.b + 80
	safeLineDetail = string.format(
		"%.0f x %.1f studs (base edge %.0f), z=%.2f, rgb(%d,%d,%d)",
		line.size.x,
		line.size.z,
		expectedBaseWidth,
		line.position.z,
		lineColor.r,
		lineColor.g,
		lineColor.b
	)
end
check(
	"the red Safe Zone line spans the full base edge in front of the plots (protects: every base exit is marked, not only the lane mouth)",
	safeLineOk,
	safeLineDetail
)

local packProblems = {}
local packPrimary = {}
local packMinPixels = math.huge
local packMinContrast = math.huge
local zoneFloorByIndex = {}
for _, prop in plan.props do
	if prop.kind == "ZoneFloor" then
		zoneFloorByIndex[prop.zoneIndex] = prop.parts[1].color
	elseif prop.kind == "Pack" then
		local neonCount = 0
		local boxOnly = true
		local minY = math.huge
		local maxY = -math.huge
		for _, part in prop.parts do
			if part.shape ~= "Block" then
				boxOnly = false
			end
			if part.material == "Neon" then
				neonCount += 1
			end
			minY = math.min(minY, part.position.y - part.size.y / 2)
			maxY = math.max(maxY, part.position.y + part.size.y / 2)
		end
		local height = maxY - minY
		local pixels = 1080 * height / (2 * WorldPlan.PACK_VISIBLE_DISTANCE * math.tan(math.rad(35)))
		packMinPixels = math.min(packMinPixels, pixels)
		local floorColor = zoneFloorByIndex[prop.zoneIndex]
		local packContrast = if floorColor then contrastRatio(prop.primary, floorColor) else 0
		packMinContrast = math.min(packMinContrast, packContrast)
		if not boxOnly or neonCount > WorldPlan.PACK_MAX_NEON_PARTS or pixels < WorldPlan.PACK_MIN_PIXELS_AT_60 or packContrast < 3 then
			table.insert(
				packProblems,
				string.format(
					"zone %d: boxes=%s neon=%d px=%.1f contrast=%.2f",
					prop.zoneIndex,
					tostring(boxOnly),
					neonCount,
					pixels,
					packContrast
				)
			)
		end
		table.insert(packPrimary, { zone = prop.zoneIndex, color = prop.primary })
	end
end
for i = 1, #packPrimary do
	for j = i + 1, #packPrimary do
		local a = packPrimary[i].color
		local b = packPrimary[j].color
		local distance = math.sqrt((a.r - b.r) ^ 2 + (a.g - b.g) ^ 2 + (a.b - b.b) ^ 2)
		if distance < 90 then
			table.insert(packProblems, string.format("zones %d and %d colours are too close (%.0f)", packPrimary[i].zone, packPrimary[j].zone, distance))
		end
	end
end
check(
	"each zone pack is box parts only, has at most one neon accent, is visible from 60 studs and differs from other zones (protects: packs are easy to spot and tell apart)",
	#packProblems == 0 and #packPrimary == config.zoneCount,
	string.format(
		"%d packs, min %.1f px tall at 60 studs (1080p, 70 deg FOV), min floor contrast %.2f:1%s",
		#packPrimary,
		packMinPixels,
		packMinContrast,
		if #packProblems > 0 then "; " .. table.concat(packProblems, "; ") else ""
	)
)

local boxGuardianCount = 0
local ringCount = 0
local ringZones = {}
local guardianProblems = {}
for _, prop in plan.props do
	if prop.kind == "Guardian" then
		boxGuardianCount += 1
	elseif prop.kind == "GuardianBase" then
		ringZones[prop.zoneIndex] = true
		ringCount = #prop.parts
		local onFloor = true
		for _, part in prop.parts do
			local top = part.position.y + part.size.y / 2
			if top > WorldPlan.GUARDIAN_RING_HEIGHT + 1e-9 then
				onFloor = false
			end
		end
		if #prop.parts < 8 or not onFloor then
			table.insert(guardianProblems, prop.name .. " ring is missing or not flat on the floor")
		end
	end
end
local rigNameSet = {}
for zoneIndex = 1, config.zoneCount do
	if not WorldPlan.usesR15Guardian(zoneIndex) then
		table.insert(guardianProblems, string.format("zone %d does not use an R15 guardian", zoneIndex))
	end
	rigNameSet[WorldPlan.guardianRigName(zoneIndex)] = true
	if not ringZones[zoneIndex] then
		table.insert(guardianProblems, string.format("zone %d guardian home ring is missing", zoneIndex))
	end
end
if boxGuardianCount ~= 0 then
	table.insert(guardianProblems, string.format("%d box guardian props remain; all zones must use R15 rigs", boxGuardianCount))
end
local uniqueRigCount = countKeys(rigNameSet)
check(
	"all zones use R15 guardian templates and keep flat home rings (no box guardian props)",
	#guardianProblems == 0 and boxGuardianCount == 0 and ringCount == WorldPlan.GUARDIAN_RING_COUNT and uniqueRigCount == config.zoneCount,
	string.format("%d zones, %d rig templates, 0 box guardian props, %d ring blocks around each home, ring height %.2f studs%s", config.zoneCount, uniqueRigCount, ringCount, WorldPlan.GUARDIAN_RING_HEIGHT, if #guardianProblems > 0 then "; " .. table.concat(guardianProblems, "; ") else "")
)
local asleepColor = WorldPlan.GUARDIAN_STATES.asleep.color
local awakeColor = WorldPlan.GUARDIAN_STATES.awake.color
check(
	"guardian colour turns from green at rest to red when awake (protects: the state cue is readable)",
	asleepColor.g > asleepColor.r and asleepColor.g > asleepColor.b and awakeColor.r > awakeColor.g and awakeColor.r > awakeColor.b,
	string.format("asleep rgb(%d,%d,%d), awake rgb(%d,%d,%d)", asleepColor.r, asleepColor.g, asleepColor.b, awakeColor.r, awakeColor.g, awakeColor.b)
)

local plotProblems = {}
local plotCount = 0
for _, prop in plan.props do
	if prop.kind == "Plot" then
		plotCount += 1
		local floorCount = 0
		local borderCount = 0
		local signCount = 0
		for _, part in prop.parts do
			if part.name == "PlotFloor" .. prop.index then
				floorCount += 1
			elseif part.name:match("^PlotBorder") or part.name:match("^PlotSign") then
				if part.name:match("^PlotBorder") and part.size.y <= 1 + 1e-9 then
					borderCount += 1
				elseif part.name:match("^PlotSign") then
					signCount += 1
				end
			end
		end
		local signLabelOk = false
		local hasBillboard = false
		for _, text in prop.texts or {} do
			if text.style == "billboard" then
				hasBillboard = true
			elseif text.style == "surface" and text.role == "plotLabel" and text.face == "Back" then
				signLabelOk = string.find(text.text, "PLOT " .. prop.index, 1, true) ~= nil
			end
		end
		if floorCount ~= 1 or borderCount ~= 3 or signCount ~= 1 or not signLabelOk or hasBillboard then
			table.insert(plotProblems, prop.name)
		end
	end
end
check(
	"every plot has a flat floor colour, a low border and its number on a plain sign with no billboard (protects: clear plots and an open camera view)",
	#plotProblems == 0 and plotCount == config.plotCount,
	string.format("%d plots, 3 low border parts each, border %.2f studs high, sign text on board faces%s", plotCount, WorldPlan.PLOT_BORDER_HEIGHT, if #plotProblems > 0 then "; bad: " .. table.concat(plotProblems, ", ") else "")
)

print(string.format("PASS: %d place checks", checks))
