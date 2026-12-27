--[[
	rig.spec.luau — R15 facing gate for custom rigs.

	What: protects the hard rule "R15 rigs only with the facing test". It checks
	every custom rig in the built place: a Humanoid, exactly 15 body parts
	(HumanoidRootPart does not count), Motor6D joints that link the parts, and a
	Head whose look direction matches the torso. Today the template has no
	custom rigs, so the place scan finds zero rigs and passes. The self-tests
	prove the checker fails a bad rig, so the gate is armed for the future.
	Reads: build/game.rbxl.
	Calls: no project modules. Uses @lune/fs and @lune/roblox only.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local PLACE_PATH = "build/game.rbxl"
local BINARY_MAGIC = "<roblox!"
local REQUIRED_BODY_PARTS = 15
local FACING_DOT_MIN = 0.99

-- Canonical R15 body parts. HumanoidRootPart is allowed but does not count
-- toward the 15 body parts.
local BODY_PART_NAMES = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
end

-- Returns a list of plain-word problems for one rig. An empty list means the
-- rig passes the R15 facing rule.
local function inspectRig(rig: Instance): { string }
	local errors = {}
	local humanoid: Instance? = nil
	local bodyParts: { [Instance]: boolean } = {}
	local bodyPartCount = 0
	local joints: { Instance } = {}

	for _, item in rig:GetDescendants() do
		if item.ClassName == "Humanoid" then
			humanoid = item
		elseif item.ClassName == "Motor6D" then
			table.insert(joints, item)
		elseif item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" then
			bodyParts[item] = true
			bodyPartCount += 1
		end
	end

	if humanoid == nil then
		table.insert(errors, "rig has no Humanoid (R15 rigs need one Humanoid)")
	end

	if bodyPartCount ~= REQUIRED_BODY_PARTS then
		table.insert(
			errors,
			string.format(
				"rig has %d body parts; R15 rule needs exactly %d (HumanoidRootPart does not count)",
				bodyPartCount,
				REQUIRED_BODY_PARTS
			)
		)
	end

	if #joints < REQUIRED_BODY_PARTS - 1 then
		table.insert(
			errors,
			string.format(
				"rig has %d Motor6D joints; needs at least %d to link %d body parts",
				#joints,
				REQUIRED_BODY_PARTS - 1,
				REQUIRED_BODY_PARTS
			)
		)
	end
	for _, joint in joints do
		local part0 = joint.Part0
		local part1 = joint.Part1
		if part0 == nil or part1 == nil or not bodyParts[part0] or not bodyParts[part1] then
			table.insert(errors, "rig has a Motor6D joint that does not link two body parts in this rig")
			break
		end
	end

	local head = rig:FindFirstChild("Head", true)
	local torso = rig:FindFirstChild("UpperTorso", true) or rig:FindFirstChild("LowerTorso", true)
	if head == nil or not head:IsA("BasePart") then
		table.insert(errors, "rig has no Head part for the facing test")
	elseif torso == nil or not torso:IsA("BasePart") then
		table.insert(errors, "rig has no UpperTorso or LowerTorso for the facing test")
	else
		local headLook = head.CFrame.LookVector
		local torsoLook = torso.CFrame.LookVector
		local dot = headLook.X * torsoLook.X + headLook.Y * torsoLook.Y + headLook.Z * torsoLook.Z
		if dot < FACING_DOT_MIN then
			table.insert(
				errors,
				string.format(
					"Head faces away from the torso: facing dot is %.3f, needs %.2f or more",
					dot,
					FACING_DOT_MIN
				)
			)
		end
	end

	return errors
end

local function makeFakeRig(options: { [string]: any }): Instance
	local rig = Instance.new("Model")
	rig.Name = "FakeRig"

	if not options.missingHumanoid then
		local humanoid = Instance.new("Humanoid")
		humanoid.Name = "Humanoid"
		humanoid.Parent = rig
	end

	local parts: { [string]: Instance } = {}
	local names = {}
	for _, name in BODY_PART_NAMES do
		if options.missingPart ~= name then
			table.insert(names, name)
			local part = Instance.new("Part")
			part.Name = name
			part.CFrame = CFrame.new()
			part.Parent = rig
			parts[name] = part
		end
	end

	if options.headTurned and parts.Head then
		parts.Head.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, 1))
	end

	if not options.noJoints then
		for index = 2, #names do
			local joint = Instance.new("Motor6D")
			joint.Name = "Joint" .. tostring(index)
			joint.Part0 = parts[names[index - 1]]
			joint.Part1 = parts[names[index]]
			joint.Parent = rig
		end
	end

	return rig
end

local function hasError(errors: { string }, needle: string): boolean
	for _, message in errors do
		if string.find(message, needle, 1, true) then
			return true
		end
	end
	return false
end

print("Steal-and-run template R15 rig facing checks")

check("place file exists so the rig scan can run (protects: gate runs after the build)", fs.isFile(PLACE_PATH))
local contents = fs.readFile(PLACE_PATH)
check(
	"place file starts with the binary .rbxl header (protects: the rig scan reads a real place)",
	string.sub(contents, 1, #BINARY_MAGIC) == BINARY_MAGIC
)

local game = roblox.deserializePlace(contents)
check("place deserializes for the rig scan (protects: the rig scan sees real instances)", game ~= nil)

-- Self-tests: a fake good rig passes and each bad rig fails for its own reason.
local goodRig = makeFakeRig({})
local goodErrors = inspectRig(goodRig)
check(
	"a correct fake R15 rig passes (protects: valid rigs are not blocked)",
	#goodErrors == 0,
	string.format("%d problems", #goodErrors)
)

local noHumanoid = inspectRig(makeFakeRig({ missingHumanoid = true }))
check(
	"a rig with no Humanoid fails (protects: R15 rigs always have a Humanoid)",
	hasError(noHumanoid, "no Humanoid")
)

local shortRig = inspectRig(makeFakeRig({ missingPart = "LowerTorso" }))
check(
	"a rig with 14 body parts fails (protects: the 15-part R15 rule)",
	hasError(shortRig, "body parts; R15 rule needs exactly 15")
)

local noJoints = inspectRig(makeFakeRig({ noJoints = true }))
check(
	"a rig with no Motor6D joints fails (protects: R15 limbs are joined by Motor6D)",
	hasError(noJoints, "Motor6D joints")
)

local turnedHead = inspectRig(makeFakeRig({ headTurned = true }))
check(
	"a rig with the Head turned away from the torso fails (protects: the facing test)",
	hasError(turnedHead, "Head faces away from the torso")
)

-- Place scan: every custom rig in the built place must pass the same check.
local rigs = {}
for _, item in game:GetDescendants() do
	if item.ClassName == "Model" and item:FindFirstChildOfClass("Humanoid") then
		table.insert(rigs, item)
	end
end
local failedRigs = {}
for _, rig in rigs do
	local errors = inspectRig(rig)
	if #errors > 0 then
		table.insert(failedRigs, string.format("%s: %s", rig.Name, table.concat(errors, "; ")))
	end
end
check(
	"every custom rig in the built place passes the R15 facing gate (protects: no bad rig ships)",
	#failedRigs == 0,
	string.format("%d rigs found today%s", #rigs, if #failedRigs > 0 then "; " .. table.concat(failedRigs, " | ") else "")
)

if #failedRigs > 0 then
	for _, line in failedRigs do
		print("  bad rig  " .. line)
	end
end

print(string.format("PASS: %d rig checks", checks))
