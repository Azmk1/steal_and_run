--[[
	build_guardian_rig.luau — build assets/GuardianR15.rbxm from the example rig.

	Run from the game folder:
	    lune run tools/build_guardian_rig.luau

	What: loads assets/ExampleR15.rbxm as the R15 pattern, moves the rig to the
	origin (root at 0, 3, 0), removes the example hat and backpack, and adds
	9 box-part guardian accessories in the Accessories folder: two horns, an
	angry brow, two eyes, two shoulder pads, a chest plate and a back fin.
	Body parts are standard R15 and are tinted the sleeping green. Runtime code
	recolors the body and shoulder pads green at rest and red when awake.
	Writes: assets/GuardianR15.rbxm.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local SOURCE = "assets/ExampleR15.rbxm"
local TARGET = "assets/GuardianR15.rbxm"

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

local game = roblox.deserializePlace(fs.readFile(SOURCE))
local rig = game:FindFirstChild("ExampleR15")
assert(rig ~= nil and rig:IsA("Model"), "ExampleR15 model not found in " .. SOURCE)
rig.Name = "GuardianR15"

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

-- Replace the example accessories with the guardian accessories.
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

local head = rig:FindFirstChild("Head")
local upperTorso = rig:FindFirstChild("UpperTorso")
local leftUpperArm = rig:FindFirstChild("LeftUpperArm")
local rightUpperArm = rig:FindFirstChild("RightUpperArm")

-- Horns: two tall dark blocks tilted outward on top of the head.
local horns = Instance.new("Model")
horns.Name = "Horns"
horns.Parent = accessories
addAccessoryPart(
	horns,
	"HornLeft",
	Vector3.new(0.6, 1.4, 0.6),
	CFrame.new(-0.65, 5.55, 0) * CFrame.Angles(0, 0, math.rad(14)),
	DARK,
	head
)
addAccessoryPart(
	horns,
	"HornRight",
	Vector3.new(0.6, 1.4, 0.6),
	CFrame.new(0.65, 5.55, 0) * CFrame.Angles(0, 0, math.rad(-14)),
	DARK,
	head
)

-- Face: dark angry brow over two white eyes.
local face = Instance.new("Model")
face.Name = "Face"
face.Parent = accessories
addAccessoryPart(
	face,
	"Brow",
	Vector3.new(1.8, 0.5, 0.5),
	CFrame.new(0, 4.93, -0.72),
	DARK,
	head
)
addAccessoryPart(face, "EyeLeft", Vector3.new(0.5, 0.5, 0.5), CFrame.new(-0.42, 4.5, -0.72), WHITE, head)
addAccessoryPart(face, "EyeRight", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0.42, 4.5, -0.72), WHITE, head)

-- Armor: shoulder pads that follow the arms, gold chest plate and dark back fin.
local armor = Instance.new("Model")
armor.Name = "Armor"
armor.Parent = accessories
addAccessoryPart(armor, "ShoulderPadLeft", Vector3.new(1.5, 0.6, 1.5), CFrame.new(-1.5, 4.15, 0), SLEEP_GREEN, leftUpperArm)
addAccessoryPart(armor, "ShoulderPadRight", Vector3.new(1.5, 0.6, 1.5), CFrame.new(1.5, 4.15, 0), SLEEP_GREEN, rightUpperArm)
addAccessoryPart(armor, "ChestPlate", Vector3.new(1.6, 1.2, 0.5), CFrame.new(0, 3.35, -0.72), GOLD, upperTorso)
addAccessoryPart(armor, "BackFin", Vector3.new(0.6, 1.4, 0.5), CFrame.new(0, 4.0, 0.72), DARK, upperTorso)

rig.PrimaryPart = root

-- Count parts for the build report.
local bodyCount = 0
local accessoryCount = 0
for _, item in rig:GetDescendants() do
	if item:IsA("BasePart") then
		if item.Parent == rig and BODY_SET[item.Name] then
			bodyCount += 1
		elseif item:IsA("Part") and item.Name ~= "HumanoidRootPart" then
			accessoryCount += 1
		end
	end
end
assert(bodyCount == 15, "guardian rig must keep exactly 15 body parts, got " .. tostring(bodyCount))
assert(accessoryCount <= 10, "guardian accessories must be 10 parts or fewer, got " .. tostring(accessoryCount))

fs.writeFile(TARGET, roblox.serializePlace(game))
print(string.format("wrote %s (%d bytes, 15 body parts, %d accessory parts)", TARGET, fs.readFile(TARGET):len(), accessoryCount))
