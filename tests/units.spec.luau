--[[
	units.spec.luau — unit looks: R15 body untouched, accessories only.

	What: checks the three unit variants in config.units.accessories (hair or
	headgear, a torso piece and one small detail per variant, every part a box
	with a weld target, a size and an offset), builds each variant rig from
	assets/GuardianR15.rbxm with the same UnitLook.apply the server calls, and
	checks: R15 rig type, Humanoid, 15 body parts, 15 Motor6D joints, R6 never;
	every accessory is a plain box Part in the Accessories folder, welded with
	a WeldConstraint to its configured R15 body part; no body part is resized,
	moved or replaced; accessory count matches config; the three variants have
	different colours and different silhouettes; and the part count after 20
	spawn/despawn cycles returns to the same number. Also checks that Hatch.luau
	hardcodes no accessory and destroys the whole rig on clear, and that config
	validation rejects bad accessories.
	Reads: config.luau, assets/GuardianR15.rbxm, src/shared/UnitLook.luau,
	src/shared/Rules.luau, src/server/Hatch.luau.
	Calls: UnitLook.apply, UnitLook.accessoryCount, Rules.validateConfig,
	Rules.R15_BODY_PARTS, Rules.unitRigVariants. No Roblox engine needed.
	Run: lune run tests/units.spec.luau
	Headless checks cannot prove how the accessories look on a phone.
]]--

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local config = require("../config")
local Rules = require("../src/shared/Rules")
local UnitLook = require("../src/shared/UnitLook")

local API = {
	Instance = roblox.Instance,
	CFrame = roblox.CFrame,
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
}

local MAX_ACCESSORIES = 10
local MIN_SIZE = 0.5
local BODY_COLOUR_DISTANCE = 90

local checks = 0

local function check(name: string, condition: boolean, detail: string?): boolean
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
	return true
end

local function countIn(source: string, needle: string): number
	local total = 0
	local start = 1
	while true do
		local first, last = string.find(source, needle, start, true)
		if first == nil then
			return total
		end
		total += 1
		start = last + 1
	end
end

local function maxDim(size): number
	return math.max(size.x, size.y, size.z)
end

local function minDim(size): number
	return math.min(size.x, size.y, size.z)
end

local function colourDistance(a, b): number
	return math.sqrt((a.r - b.r) ^ 2 + (a.g - b.g) ^ 2 + (a.b - b.b) ^ 2)
end

local function close(a: number, b: number): boolean
	return math.abs(a - b) < 1e-3
end

local function sameSize(size, spec): boolean
	return close(size.X, spec.x) and close(size.Y, spec.y) and close(size.Z, spec.z)
end

local function sameColor(itemColor, spec): boolean
	return math.abs(itemColor.R * 255 - spec.r) < 0.6
		and math.abs(itemColor.G * 255 - spec.g) < 0.6
		and math.abs(itemColor.B * 255 - spec.b) < 0.6
end

local BODY_SET = {}
for _, name in Rules.R15_BODY_PARTS do
	BODY_SET[name] = true
end

local hatchSource = fs.readFile("src/server/Hatch.luau")
local unitLookSource = fs.readFile("src/shared/UnitLook.luau")
local template = roblox.deserializeModel(fs.readFile("assets/GuardianR15.rbxm"))[1]

local function countParts(model: Instance): number
	local total = 0
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			total += 1
		end
	end
	return total
end

local function bodySnapshot(rig: Instance)
	local snapshot = {}
	for _, name in Rules.R15_BODY_PARTS do
		local part = rig:FindFirstChild(name)
		if part ~= nil and part:IsA("BasePart") then
			local pos = part.CFrame.Position
			snapshot[name] = {
				size = part.Size,
				pos = pos,
				look = part.CFrame.LookVector,
				class = part.ClassName,
			}
		end
	end
	return snapshot
end

-- Build one variant rig exactly as Hatch.luau does: clone the template, apply
-- the config look.
local function buildRig(variant): Instance
	local rig = template:Clone()
	UnitLook.apply(rig, variant, API)
	return rig
end

print("Steal-and-run unit looks checks")

-- 1. Config looks: every variant has accessories with valid fields and roles.
local configProblems = {}
local roleSummary = {}
for _, unit in config.units do
	local accessories = unit.accessories
	if type(accessories) ~= "table" or #accessories < 1 then
		table.insert(configProblems, tostring(unit.id) .. " has no accessories")
		continue
	end
	if #accessories > MAX_ACCESSORIES then
		table.insert(configProblems, string.format("%s has %d accessories; keep at most %d", tostring(unit.id), #accessories, MAX_ACCESSORIES))
	end
	local seen = {}
	local hasHeadgear = false
	local hasTorsoPiece = false
	local hasDetail = false
	for _, spec in accessories do
		if type(spec.name) ~= "string" or spec.name == "" or seen[spec.name] then
			table.insert(configProblems, tostring(unit.id) .. " has a bad or duplicate accessory name " .. tostring(spec.name))
		end
		seen[spec.name] = true
		if BODY_SET[spec.name] then
			table.insert(configProblems, tostring(unit.id) .. " accessory " .. spec.name .. " uses a standard R15 body part name")
		end
		if not BODY_SET[spec.weldTo] then
			table.insert(configProblems, string.format("%s accessory %s welds to %s, not an R15 body part", tostring(unit.id), tostring(spec.name), tostring(spec.weldTo)))
		end
		if type(spec.size) ~= "table" or minDim(spec.size) < MIN_SIZE - 1e-9 then
			table.insert(configProblems, tostring(unit.id) .. " accessory " .. tostring(spec.name) .. " is under 0.5 studs on an axis")
		end
		if type(spec.offset) ~= "table" or type(spec.offset.x) ~= "number" or type(spec.offset.y) ~= "number" or type(spec.offset.z) ~= "number" then
			table.insert(configProblems, tostring(unit.id) .. " accessory " .. tostring(spec.name) .. " has a bad offset")
		end
		if type(spec.color) ~= "table" or type(spec.color.r) ~= "number" or type(spec.color.g) ~= "number" or type(spec.color.b) ~= "number" then
			table.insert(configProblems, tostring(unit.id) .. " accessory " .. tostring(spec.name) .. " has a bad colour")
		end
		if type(spec.size) == "table" then
			if spec.weldTo == "Head" and spec.offset.y >= 0.3 then
				hasHeadgear = true
			end
			if (spec.weldTo == "UpperTorso" or spec.weldTo == "LowerTorso") and maxDim(spec.size) >= 1.5 then
				hasTorsoPiece = true
			end
			if maxDim(spec.size) <= 0.75 then
				hasDetail = true
			end
		end
	end
	if not hasHeadgear then
		table.insert(configProblems, tostring(unit.id) .. " has no hair or headgear on the Head")
	end
	if not hasTorsoPiece then
		table.insert(configProblems, tostring(unit.id) .. " has no torso piece (coat, cape or armour plate)")
	end
	if not hasDetail then
		table.insert(configProblems, tostring(unit.id) .. " has no small readable detail")
	end
	table.insert(roleSummary, string.format("%s: %d parts (headgear %s, torso %s, detail %s)", unit.id, #accessories, tostring(hasHeadgear), tostring(hasTorsoPiece), tostring(hasDetail)))
end
check(
	"config.units gives each variant 1 to 10 accessories with a unique name, an R15 weld target, a size 0.5+ studs, an offset and a colour, including hair or headgear, a torso piece and a small detail",
	#configProblems == 0 and #config.units == 3,
	if #configProblems == 0 then table.concat(roleSummary, "; ") else table.concat(configProblems, "; ")
)

-- 2. Each built rig is R15: RigType R15, Humanoid, 15 body parts, 15 joints, never R6.
local rigProblems = {}
local rigSummaries = {}
local lookup = {}
for _, unit in config.units do
	local rig = buildRig(unit)
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		table.insert(rigProblems, tostring(unit.id) .. " has no Humanoid")
		continue
	end
	if humanoid.RigType ~= roblox.Enum.HumanoidRigType.R15 then
		table.insert(rigProblems, string.format("%s Humanoid.RigType is %s, not R15", tostring(unit.id), tostring(humanoid.RigType)))
	end
	if humanoid.RigType == roblox.Enum.HumanoidRigType.R6 then
		table.insert(rigProblems, tostring(unit.id) .. " is an R6 rig")
	end
	for _, r6Name in { "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		if rig:FindFirstChild(r6Name) ~= nil then
			table.insert(rigProblems, tostring(unit.id) .. " has R6 part " .. r6Name)
		end
	end
	if rig:FindFirstChild("HumanoidRootPart") == nil then
		table.insert(rigProblems, tostring(unit.id) .. " has no HumanoidRootPart")
	end

	local bodyCount = 0
	for _, name in Rules.R15_BODY_PARTS do
		local part = rig:FindFirstChild(name)
		if part == nil or not part:IsA("BasePart") or part.Parent ~= rig then
			table.insert(rigProblems, tostring(unit.id) .. " is missing R15 body part " .. name)
		else
			bodyCount += 1
			local isMesh = part.ClassName == "MeshPart" or (part.ClassName == "Part" and part:FindFirstChildOfClass("SpecialMesh") ~= nil)
			if not isMesh then
				table.insert(rigProblems, tostring(unit.id) .. " body part " .. name .. " is not a Roblox R15 mesh part")
			end
		end
	end
	local directParts = 0
	for _, child in rig:GetChildren() do
		if child:IsA("BasePart") then
			directParts += 1
			if child.Name ~= "HumanoidRootPart" and not BODY_SET[child.Name] then
				table.insert(rigProblems, tostring(unit.id) .. " has extra body part " .. child.Name)
			end
		end
	end
	if directParts ~= 16 then
		table.insert(rigProblems, string.format("%s has %d direct parts; R15 needs 15 body parts plus HumanoidRootPart", tostring(unit.id), directParts))
	end
	if bodyCount ~= 15 then
		table.insert(rigProblems, string.format("%s has %d R15 body parts, expected 15", tostring(unit.id), bodyCount))
	end
	local jointCount = 0
	for _, item in rig:GetDescendants() do
		if item.ClassName == "Motor6D" then
			jointCount += 1
		end
	end
	if jointCount ~= 15 then
		table.insert(rigProblems, string.format("%s has %d Motor6D joints, expected 15", tostring(unit.id), jointCount))
	end
	table.insert(rigSummaries, string.format("%s %s, %d body parts, %d joints, %d accessories", unit.id, tostring(humanoid.RigType), bodyCount, jointCount, #unit.accessories))
	lookup[unit.id] = rig
end
check(
	"every unit variant rig is R15, never R6: RigType R15, Humanoid, HumanoidRootPart, 15 mesh body parts and 15 Motor6D joints",
	#rigProblems == 0 and lookup[config.units[1].id] ~= nil and lookup[config.units[2].id] ~= nil and lookup[config.units[3].id] ~= nil,
	if #rigProblems == 0 then table.concat(rigSummaries, "; ") else table.concat(rigProblems, "; ")
)

-- 3. Accessories: from config, in Accessories, welded to the right body part, no body part changed.
local weldProblems = {}
local weldSummary = {}
for _, unit in config.units do
	local rig = lookup[unit.id]
	if rig == nil then
		continue
	end
	local folder = rig:FindFirstChild("Accessories")
	if folder == nil or not folder:IsA("Folder") then
		table.insert(weldProblems, tostring(unit.id) .. " has no Accessories folder")
		continue
	end
	local body = bodySnapshot(rig)
	local accessories = {}
	for _, child in folder:GetChildren() do
		table.insert(accessories, child.Name)
	end
	if #accessories ~= #unit.accessories then
		table.insert(weldProblems, string.format("%s has %d accessories in Accessories; config lists %d", tostring(unit.id), #accessories, #unit.accessories))
	end
	for _, spec in unit.accessories do
		local accessory = folder:FindFirstChild(spec.name)
		if accessory == nil then
			table.insert(weldProblems, tostring(unit.id) .. " is missing accessory " .. spec.name)
			continue
		end
		if accessory.ClassName ~= "Part" or accessory.Shape ~= roblox.Enum.PartType.Block then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " is not a plain Block Part")
		end
		if accessory.Material ~= roblox.Enum.Material.SmoothPlastic then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " is not SmoothPlastic")
		end
		if accessory.Transparency ~= 0 then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " is not fully opaque")
		end
		if accessory.Anchored ~= false or accessory.CanCollide ~= false or accessory.Massless ~= true then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " must be unanchored, massless and non-colliding")
		end
		if not sameSize(accessory.Size, spec.size) then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " size does not match config")
		end
		if not sameColor(accessory.Color, spec.color) then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " colour does not match config")
		end
		local weld = accessory:FindFirstChildOfClass("WeldConstraint")
		local limb = rig:FindFirstChild(spec.weldTo)
		if weld == nil then
			table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " has no WeldConstraint")
		else
			if weld.Part0 ~= limb or weld.Part1 ~= accessory then
				table.insert(weldProblems, string.format("%s accessory %s is not welded to %s", tostring(unit.id), spec.name, spec.weldTo))
			end
			local parentPart = weld.Part0
			if parentPart == nil or not BODY_SET[parentPart.Name] then
				table.insert(weldProblems, tostring(unit.id) .. " accessory " .. spec.name .. " is welded to something that is not an R15 body part")
			end
		end
		if limb ~= nil and limb:IsA("BasePart") then
			local base = limb.CFrame.Position
			local expected = roblox.Vector3.new(base.X + spec.offset.x, base.Y + spec.offset.y, base.Z + spec.offset.z)
			local pos = accessory.CFrame.Position
			local gap = (roblox.Vector3.new(pos.X, pos.Y, pos.Z) - expected).Magnitude
			if gap > 1e-3 then
				table.insert(weldProblems, string.format("%s accessory %s sits %.2f studs from its offset", tostring(unit.id), spec.name, gap))
			end
		end
	end
	-- Body untouched: sizes, positions, facing and class match the template.
	for _, name in Rules.R15_BODY_PARTS do
		local before = body[name]
		local after = rig:FindFirstChild(name)
		if before == nil or after == nil or not after:IsA("BasePart") then
			table.insert(weldProblems, tostring(unit.id) .. " lost body part " .. name)
		elseif not sameSize(after.Size, { x = before.size.X, y = before.size.Y, z = before.size.Z })
			or (after.CFrame.Position - before.pos).Magnitude > 1e-3
			or (after.CFrame.LookVector - before.look).Magnitude > 1e-3
			or after.ClassName ~= before.class
		then
			table.insert(weldProblems, tostring(unit.id) .. " changed body part " .. name)
		end
		local templatePart = template:FindFirstChild(name)
		if templatePart ~= nil and templatePart:IsA("BasePart") and after ~= nil and after:IsA("BasePart") then
			if not sameSize(after.Size, { x = templatePart.Size.X, y = templatePart.Size.Y, z = templatePart.Size.Z })
				or (after.CFrame.Position - templatePart.CFrame.Position).Magnitude > 1e-3
			then
				table.insert(weldProblems, tostring(unit.id) .. " body part " .. name .. " differs from the R15 template")
			end
		end
		if after ~= nil and after:IsA("BasePart") then
			if not sameColor(after.Color, unit.color) then
				table.insert(weldProblems, tostring(unit.id) .. " body part " .. name .. " is not tinted to the variant colour")
			end
		end
	end
	table.insert(weldSummary, string.format("%s: %d welded (%s)", unit.id, #unit.accessories, table.concat(accessories, ", ")))
end
check(
	"every accessory is a box Part in Accessories welded with WeldConstraint to its configured R15 body part; no body part is resized, moved, recoloured wrong or replaced",
	#weldProblems == 0 and #weldSummary == #config.units,
	if #weldProblems == 0 then table.concat(weldSummary, " | ") else table.concat(weldProblems, "; ")
)

-- 4. Variants read as different characters: body colours, accessory names, colours and bounds differ.
local lookProblems = {}
local boundsSummary = {}
local signatures = {}
for _, unit in config.units do
	local rig = lookup[unit.id]
	if rig == nil then
		continue
	end
	local names = {}
	local colours = {}
	for _, spec in unit.accessories do
		table.insert(names, spec.name)
		table.insert(colours, string.format("%d,%d,%d", spec.color.r, spec.color.g, spec.color.b))
	end
	signatures[unit.id] = {
		names = table.concat(names, ","),
		colours = table.concat(colours, "|"),
	}
	local minX, maxX, minY, maxY, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
	for _, item in rig:GetDescendants() do
		if item:IsA("BasePart") and item.Parent ~= nil and item.Name ~= "HumanoidRootPart" then
			local p = item.CFrame.Position
			local s = item.Size
			minX = math.min(minX, p.X - s.X / 2)
			maxX = math.max(maxX, p.X + s.X / 2)
			minY = math.min(minY, p.Y - s.Y / 2)
			maxY = math.max(maxY, p.Y + s.Y / 2)
			minZ = math.min(minZ, p.Z - s.Z / 2)
			maxZ = math.max(maxZ, p.Z + s.Z / 2)
		end
	end
	local width = maxX - minX
	local height = maxY - minY
	local depth = maxZ - minZ
	table.insert(boundsSummary, string.format("%s %.2f x %.2f x %.2f (w x d x h)", unit.id, width, depth, height))
	for otherIndex = 1, #config.units do
		local other = config.units[otherIndex]
		if other.id > unit.id then
			local distance = colourDistance(unit.color, other.color)
			if distance < BODY_COLOUR_DISTANCE then
				table.insert(lookProblems, string.format("%s and %s body colours are too close (%.0f)", unit.id, other.id, distance))
			end
		end
	end
end
local ids = {}
for _, unit in config.units do
	table.insert(ids, unit.id)
end
for first = 1, #ids do
	for second = first + 1, #ids do
		local a = signatures[ids[first]]
		local b = signatures[ids[second]]
		if a == nil or b == nil then
			table.insert(lookProblems, "missing signature")
		else
			if a.names == b.names then
				table.insert(lookProblems, string.format("%s and %s share the same accessory names", ids[first], ids[second]))
			end
			if a.colours == b.colours then
				table.insert(lookProblems, string.format("%s and %s share the same accessory colours", ids[first], ids[second]))
			end
		end
	end
end
if boundsSummary[1] ~= nil and boundsSummary[2] ~= nil and boundsSummary[3] ~= nil then
	local seenBounds = {}
	for _, text in boundsSummary do
		local shape = string.match(text, "(%d+%.%d+ x %d+%.%d+ x %d+%.%d+)")
		if shape ~= nil then
			if seenBounds[shape] then
				table.insert(lookProblems, "two variants have the same silhouette " .. shape)
			end
			seenBounds[shape] = true
		end
	end
end
check(
	"the three variants look different: body colours at least 90 RGB apart, different accessory sets and colours, and different silhouettes",
	#lookProblems == 0 and #config.units == 3,
	if #lookProblems == 0 then table.concat(boundsSummary, "; ") else table.concat(lookProblems, "; ")
)

-- 5. Spawn/despawn cycles: 20 cycles add and remove the same part count, no leak.
local folder = roblox.Instance.new("Folder")
local cycleCounts = {}
local cycleProblems = {}
local cycleVariant = config.units[1]
for _, unit in config.units do
	if #unit.accessories > #cycleVariant.accessories then
		cycleVariant = unit
	end
end
local baseParts = countParts(template)
local expectedCycleParts = 16 + UnitLook.accessoryCount(cycleVariant)
for cycle = 1, 20 do
	local rig = buildRig(cycleVariant)
	rig.Parent = folder
	local parts = countParts(folder)
	table.insert(cycleCounts, parts)
	if parts ~= expectedCycleParts then
		table.insert(cycleProblems, string.format("cycle %d has %d parts, expected %d", cycle, parts, expectedCycleParts))
	end
	rig:Destroy()
	if #folder:GetChildren() ~= 0 then
		table.insert(cycleProblems, string.format("cycle %d left %d models in the folder", cycle, #folder:GetChildren()))
	end
end
local leakedParts = countParts(folder)
local templateAfter = countParts(template)
if leakedParts ~= 0 then
	table.insert(cycleProblems, string.format("%d parts left after 20 cycles", leakedParts))
end
if templateAfter ~= baseParts then
	table.insert(cycleProblems, string.format("template changed from %d to %d parts", baseParts, templateAfter))
end
if cycleCounts[1] ~= cycleCounts[20] then
	table.insert(cycleProblems, string.format("cycle 1 had %d parts and cycle 20 had %d", cycleCounts[1], cycleCounts[20]))
end
check(
	"20 spawn/despawn cycles of a unit rig keep the same part count and leave 0 parts behind; the template is unchanged",
	#cycleProblems == 0 and #cycleCounts == 20,
	if #cycleProblems == 0
		then string.format("%d parts each cycle (%s, %d accessories), 0 left after 20 cycles, template %d parts", expectedCycleParts, cycleVariant.id, #cycleVariant.accessories, templateAfter)
		else table.concat(cycleProblems, "; ")
)

-- 6. Server wiring: Hatch uses UnitLook, hardcodes no accessory, destroys the unit model on clear.
local hatchTemplateAccessories = 0
local templateAccessoriesFolder = template:FindFirstChild("Accessories")
if templateAccessoriesFolder ~= nil then
	for _, item in templateAccessoriesFolder:GetDescendants() do
		if item:IsA("BasePart") then
			hatchTemplateAccessories += 1
		end
	end
end
local hardcoded = false
for _, unit in config.units do
	for _, spec in unit.accessories do
		if string.find(hatchSource, spec.name, 1, true) ~= nil then
			hardcoded = true
		end
	end
end
local wiringOk = countIn(hatchSource, "UnitLook.apply(") == 1
	and string.find(hatchSource, 'require(Shared:WaitForChild("UnitLook"))', 1, true) ~= nil
	and string.find(hatchSource, "unit.model:Destroy()", 1, true) ~= nil
	and string.find(hatchSource, "ShoulderPad", 1, true) == nil
	and not hardcoded
	and string.find(unitLookSource, "WeldConstraint", 1, true) ~= nil
	and string.find(unitLookSource, "Transparency = 0", 1, true) ~= nil
	and string.find(unitLookSource, "child:Destroy()", 1, true) ~= nil
	and string.find(unitLookSource, "weld.Part0 = limb", 1, true) ~= nil
	and string.find(unitLookSource, "weld.Part1 = accessory", 1, true) ~= nil
check(
	"Hatch applies the look through UnitLook.apply once, hardcodes no accessory name, and destroys the whole unit rig on clear; UnitLook replaces template accessories and welds every part with Transparency 0",
	wiringOk,
	string.format("UnitLook.apply sites %d; template carries %d guardian accessories replaced at spawn; hardcoded names %s", countIn(hatchSource, "UnitLook.apply("), hatchTemplateAccessories, tostring(hardcoded))
)

-- 7. Config validation rejects bad accessories.
local function deepCopyUnits()
	local copy = table.clone(config)
	copy.units = {}
	for index, unit in config.units do
		local unitCopy = table.clone(unit)
		unitCopy.color = table.clone(unit.color)
		unitCopy.accessories = {}
		for accessoryIndex, spec in unit.accessories do
			local specCopy = table.clone(spec)
			specCopy.size = table.clone(spec.size)
			specCopy.offset = table.clone(spec.offset)
			specCopy.color = table.clone(spec.color)
			unitCopy.accessories[accessoryIndex] = specCopy
		end
		copy.units[index] = unitCopy
	end
	return copy
end
local noAccessories = deepCopyUnits()
noAccessories.units[1].accessories = {}
local badLimb = deepCopyUnits()
badLimb.units[1].accessories[1].weldTo = "Tail"
local badSize = deepCopyUnits()
badSize.units[1].accessories[1].size.x = 0.4
local bodyName = deepCopyUnits()
bodyName.units[1].accessories[1].name = "Head"
local badColour = deepCopyUnits()
badColour.units[1].accessories[1].color.r = "purple"
local tooMany = deepCopyUnits()
for index = 1, MAX_ACCESSORIES + 1 do
	local spec = table.clone(tooMany.units[1].accessories[1])
	spec.name = "Extra" .. index
	tooMany.units[1].accessories[index] = spec
end
local e1 = Rules.validateConfig(noAccessories)
local e2 = Rules.validateConfig(badLimb)
local e3 = Rules.validateConfig(badSize)
local e4 = Rules.validateConfig(bodyName)
local e5 = Rules.validateConfig(badColour)
local e6 = Rules.validateConfig(tooMany)
check(
	"config validation rejects a unit with no accessories, an accessory welded to a non-R15 part, an accessory under 0.5 studs, a body part name, a bad colour and more than 10 accessories",
	e1 ~= nil and string.find(e1, "needs at least one accessory", 1, true) ~= nil
		and e2 ~= nil and string.find(e2, "must weld to a standard R15 body part", 1, true) ~= nil
		and e3 ~= nil and string.find(e3, "at least 0.5 studs on every axis", 1, true) ~= nil
		and e4 ~= nil and string.find(e4, "must not be a standard R15 body part name", 1, true) ~= nil
		and e5 ~= nil and string.find(e5, "needs an rgb color", 1, true) ~= nil
		and e6 ~= nil and string.find(e6, "more than 10 accessories", 1, true) ~= nil,
	tostring(e1) .. " / " .. tostring(e2)
)

print(string.format("PASS: %d unit looks checks", checks))
