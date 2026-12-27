--[[
	build_guardian_rig.luau — build the three R15 guardian templates.

	Run from the game folder:
	    lune run tools/build_guardian_rig.luau

	What: loads assets/ExampleR15.rbxm as the standard R15 pattern for each
	guardian and moves the rig to the origin (root at 0, 3, 0). Every template
	keeps Roblox's 15 mesh body parts and 15 Motor6D joints, uses the sleeping
	green body, and adds only box-part accessories in the Accessories folder.
	Zone 1 keeps the original 9 accessories. Zone 2 adds 10 bigger, wider
	accessories. Zone 3 adds 10 tall, thin accessories.
	Writes: assets/GuardianR15.rbxm, assets/GuardianR15Zone2.rbxm,
	assets/GuardianR15Zone3.rbxm.
]]--

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local SOURCE = "assets/ExampleR15.rbxm"

local BODY_NAMES = {
	"Head", "UpperTorso", "LowerTorso",
	"LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
	"RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local BODY_SET = {}
for _, name in BODY_NAMES do
	BODY_SET[name] = true
end

local SLEEP_GREEN = Color3.fromRGB(84, 190, 110)
local DARK = Color3.fromRGB(28, 36, 50)
local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 214, 64)

local function buildGuardian(rigName: string, targetPath: string, addAccessories, expectedAccessoryCount: number)
	local game = roblox.deserializePlace(fs.readFile(SOURCE))
	local rig = game:FindFirstChild("ExampleR15")
	assert(rig ~= nil and rig:IsA("Model"), "ExampleR15 model not found in " .. SOURCE)
	rig.Name = rigName

	-- Move the rig so HumanoidRootPart sits at (0, 3, 0), feet on y = 0.
	local root = rig:FindFirstChild("HumanoidRootPart")
	assert(root ~= nil and root:IsA("BasePart"), "rig has no HumanoidRootPart")
	local oldPos = root.CFrame.Position
	local newPos = Vector3.new(0, 3, 0)
	local delta = newPos - oldPos
	for _, item in rig:GetChildren() do
		if item:IsA("BasePart") then
			item.CFrame = item.CFrame + delta
		end
	end

	-- Standard R15 body: tint green at rest and keep every body part anchored in the template.
	for _, name in BODY_NAMES do
		local part = rig:FindFirstChild(name)
		assert(part ~= nil and part:IsA("BasePart"), "missing R15 body part " .. name)
		part.Color = SLEEP_GREEN
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end
	root.Color = SLEEP_GREEN
	root.Transparency = 1
	root.Anchored = true

	-- Replace the example accessories with this guardian's accessories.
	local accessories = rig:FindFirstChild("Accessories")
	if accessories == nil then
		accessories = Instance.new("Folder")
		accessories.Name = "Accessories"
		accessories.Parent = rig
	end
	for _, child in accessories:GetChildren() do
		child:Destroy()
	end

	local function addAccessoryPart(parentModel, name, size, cframe, color, weldTarget)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = Enum.PartType.Block
		part.Size = size
		part.CFrame = cframe
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = parentModel

		local weld = Instance.new("WeldConstraint")
		weld.Name = name .. "To" .. weldTarget.Name
		weld.Part0 = weldTarget
		weld.Part1 = part
		weld.Parent = part
		return part
	end

	local target = {
		head = rig:FindFirstChild("Head"),
		upperTorso = rig:FindFirstChild("UpperTorso"),
		lowerTorso = rig:FindFirstChild("LowerTorso"),
		leftUpperArm = rig:FindFirstChild("LeftUpperArm"),
		rightUpperArm = rig:FindFirstChild("RightUpperArm"),
	}
	assert(target.head ~= nil and target.upperTorso ~= nil and target.lowerTorso ~= nil, "rig is missing torso or head")
	assert(target.leftUpperArm ~= nil and target.rightUpperArm ~= nil, "rig is missing upper arms")

	addAccessories(rig, accessories, target, addAccessoryPart)

	rig.PrimaryPart = root

	-- Count parts and bounds for the build report and silhouette checks.
	local bodyCount = 0
	local accessoryCount = 0
	local totalParts = 0
	local minX, maxX = math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge
	for _, item in rig:GetDescendants() do
		if item:IsA("BasePart") then
			totalParts += 1
			local position = item.CFrame.Position
			local size = item.Size
			minX = math.min(minX, position.X - size.X / 2)
			maxX = math.max(maxX, position.X + size.X / 2)
			minY = math.min(minY, position.Y - size.Y / 2)
			maxY = math.max(maxY, position.Y + size.Y / 2)
			if item.Parent == rig and BODY_SET[item.Name] then
				bodyCount += 1
			elseif item:IsA("Part") and item.Name ~= "HumanoidRootPart" then
				accessoryCount += 1
			end
		end
	end
	assert(bodyCount == 15, "guardian rig must keep exactly 15 body parts, got " .. tostring(bodyCount))
	assert(accessoryCount == expectedAccessoryCount, string.format("%s needs %d accessories, got %d", rigName, expectedAccessoryCount, accessoryCount))
	assert(accessoryCount <= 10, "guardian accessories must be 10 parts or fewer, got " .. tostring(accessoryCount))

	fs.writeFile(targetPath, roblox.serializePlace(game))
	print(string.format(
		"wrote %s (%d bytes, %d body parts, %d accessory parts, %d total parts, %.2f wide, %.2f tall)",
		targetPath,
		fs.readFile(targetPath):len(),
		bodyCount,
		accessoryCount,
		totalParts,
		maxX - minX,
		maxY - minY
	))
	return { width = maxX - minX, height = maxY - minY }
end

-- Zone 1: the original guardian silhouette, kept exactly as it was.
local function zone1Accessories(_rig, accessories, target, add)
	local horns = Instance.new("Model")
	horns.Name = "Horns"
	horns.Parent = accessories
	add(horns, "HornLeft", Vector3.new(0.6, 1.4, 0.6), CFrame.new(-0.65, 5.55, 0) * CFrame.Angles(0, 0, math.rad(14)), DARK, target.head)
	add(horns, "HornRight", Vector3.new(0.6, 1.4, 0.6), CFrame.new(0.65, 5.55, 0) * CFrame.Angles(0, 0, math.rad(-14)), DARK, target.head)

	local face = Instance.new("Model")
	face.Name = "Face"
	face.Parent = accessories
	add(face, "Brow", Vector3.new(1.8, 0.5, 0.5), CFrame.new(0, 4.93, -0.72), DARK, target.head)
	add(face, "EyeLeft", Vector3.new(0.5, 0.5, 0.5), CFrame.new(-0.42, 4.5, -0.72), WHITE, target.head)
	add(face, "EyeRight", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0.42, 4.5, -0.72), WHITE, target.head)

	local armor = Instance.new("Model")
	armor.Name = "Armor"
	armor.Parent = accessories
	add(armor, "ShoulderPadLeft", Vector3.new(1.5, 0.6, 1.5), CFrame.new(-1.5, 4.15, 0), SLEEP_GREEN, target.leftUpperArm)
	add(armor, "ShoulderPadRight", Vector3.new(1.5, 0.6, 1.5), CFrame.new(1.5, 4.15, 0), SLEEP_GREEN, target.rightUpperArm)
	add(armor, "ChestPlate", Vector3.new(1.6, 1.2, 0.5), CFrame.new(0, 3.35, -0.72), GOLD, target.upperTorso)
	add(armor, "BackFin", Vector3.new(0.6, 1.4, 0.5), CFrame.new(0, 4.0, 0.72), DARK, target.upperTorso)
end

-- Zone 2: bigger and wider. Broad horns, wide brow, big shoulder pads, wide
-- chest plate, wide back plate and a hip guard. 10 accessories, box parts only.
local function zone2Accessories(_rig, accessories, target, add)
	local horns = Instance.new("Model")
	horns.Name = "Horns"
	horns.Parent = accessories
	add(horns, "HornLeft", Vector3.new(0.8, 1.9, 0.8), CFrame.new(-0.75, 5.85, 0) * CFrame.Angles(0, 0, math.rad(12)), DARK, target.head)
	add(horns, "HornRight", Vector3.new(0.8, 1.9, 0.8), CFrame.new(0.75, 5.85, 0) * CFrame.Angles(0, 0, math.rad(-12)), DARK, target.head)

	local face = Instance.new("Model")
	face.Name = "Face"
	face.Parent = accessories
	add(face, "Brow", Vector3.new(2.6, 0.55, 0.55), CFrame.new(0, 4.93, -0.72), DARK, target.head)
	add(face, "EyeLeft", Vector3.new(0.5, 0.5, 0.5), CFrame.new(-0.6, 4.5, -0.72), WHITE, target.head)
	add(face, "EyeRight", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0.6, 4.5, -0.72), WHITE, target.head)

	local armor = Instance.new("Model")
	armor.Name = "Armor"
	armor.Parent = accessories
	add(armor, "ShoulderPadLeft", Vector3.new(2.4, 0.75, 2.0), CFrame.new(-2.25, 4.15, 0), SLEEP_GREEN, target.leftUpperArm)
	add(armor, "ShoulderPadRight", Vector3.new(2.4, 0.75, 2.0), CFrame.new(2.25, 4.15, 0), SLEEP_GREEN, target.rightUpperArm)
	add(armor, "ChestPlate", Vector3.new(2.6, 1.6, 0.5), CFrame.new(0, 3.4, -0.72), GOLD, target.upperTorso)
	add(armor, "BackPlate", Vector3.new(2.0, 1.8, 0.5), CFrame.new(0, 4.05, 0.72), DARK, target.upperTorso)
	add(armor, "HipGuard", Vector3.new(2.2, 0.55, 1.3), CFrame.new(0, 2.15, 0), GOLD, target.lowerTorso)
end

-- Zone 3: tallest and thinnest. Narrow horns and crown spire, thin brow and
-- chest plate, small shoulder pads and a tall thin back fin. 10 accessories.
local function zone3Accessories(_rig, accessories, target, add)
	local horns = Instance.new("Model")
	horns.Name = "Horns"
	horns.Parent = accessories
	add(horns, "HornLeft", Vector3.new(0.5, 2.2, 0.5), CFrame.new(-0.5, 6.0, 0), DARK, target.head)
	add(horns, "HornRight", Vector3.new(0.5, 2.2, 0.5), CFrame.new(0.5, 6.0, 0), DARK, target.head)

	local crown = Instance.new("Model")
	crown.Name = "Crown"
	crown.Parent = accessories
	add(crown, "CrownSpire", Vector3.new(0.5, 2.6, 0.5), CFrame.new(0, 6.25, 0), DARK, target.head)

	local face = Instance.new("Model")
	face.Name = "Face"
	face.Parent = accessories
	add(face, "Brow", Vector3.new(1.1, 0.5, 0.5), CFrame.new(0, 4.93, -0.72), DARK, target.head)
	add(face, "EyeLeft", Vector3.new(0.5, 0.5, 0.5), CFrame.new(-0.3, 4.5, -0.72), WHITE, target.head)
	add(face, "EyeRight", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0.3, 4.5, -0.72), WHITE, target.head)

	local armor = Instance.new("Model")
	armor.Name = "Armor"
	armor.Parent = accessories
	add(armor, "ShoulderPadLeft", Vector3.new(0.9, 0.5, 1.0), CFrame.new(-1.45, 4.15, 0), SLEEP_GREEN, target.leftUpperArm)
	add(armor, "ShoulderPadRight", Vector3.new(0.9, 0.5, 1.0), CFrame.new(1.45, 4.15, 0), SLEEP_GREEN, target.rightUpperArm)
	add(armor, "ChestPlate", Vector3.new(0.9, 1.4, 0.5), CFrame.new(0, 3.35, -0.72), GOLD, target.upperTorso)
	add(armor, "BackFin", Vector3.new(0.5, 2.2, 0.5), CFrame.new(0, 4.1, 0.72), DARK, target.upperTorso)
end

local zone1 = buildGuardian("GuardianR15", "assets/GuardianR15.rbxm", zone1Accessories, 9)
local zone2 = buildGuardian("GuardianR15Zone2", "assets/GuardianR15Zone2.rbxm", zone2Accessories, 10)
local zone3 = buildGuardian("GuardianR15Zone3", "assets/GuardianR15Zone3.rbxm", zone3Accessories, 10)

assert(zone2.width > zone1.width and zone2.height > zone1.height, "zone 2 must be wider and taller than zone 1")
assert(zone3.height > zone1.height and zone3.height > zone2.height, "zone 3 must be the tallest guardian")
assert(zone3.width < zone1.width and zone3.width < zone2.width, "zone 3 must be the thinnest guardian")
print("silhouette check: zone 2 wider and taller than zone 1; zone 3 tallest and thinnest")
