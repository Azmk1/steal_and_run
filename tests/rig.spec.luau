--[[
	rig.spec.luau — R15 facing gate for every rig in the built place.

	What: protects the hard rule "R15 rigs only with the facing test". It checks
	every rig model in the built place: a Humanoid, a HumanoidRootPart, exactly
	15 canonical R15 body parts built from Roblox mesh parts, exactly 15
	canonical Motor6D joints linking the rig parts, a Head whose look direction
	matches the torso, and accessories kept to 10 box parts or fewer in an
	Accessories folder. The place must contain at least one rig, so the gate
	cannot pass by finding nothing. Self-tests prove each bad-rig case fails.
	Reads: build/game.rbxl; set STEAL_PLACE_PATH to test another place copy.
	Calls: no project modules. Uses @lune/fs, @lune/roblox and @lune/process.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local config = require("../config")
local WorldPlan = require("../src/shared/WorldPlan")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Enum = roblox.Enum

local PLACE_PATH = process.env.STEAL_PLACE_PATH or "build/game.rbxl"
local BINARY_MAGIC = "<roblox!"
local REQUIRED_BODY_PARTS = 15
local REQUIRED_JOINTS = 15
local MAX_ACCESSORY_PARTS = 10
local MIN_ACCESSORY_SIZE = 0.5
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

local BODY_PART_SET: { [string]: boolean } = {}
for _, name in BODY_PART_NAMES do
	BODY_PART_SET[name] = true
end

-- Canonical R15 Motor6D joint names and the body parts each one joins.
local JOINT_NAMES = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}
local JOINT_SET: { [string]: boolean } = {}
for _, name in JOINT_NAMES do
	JOINT_SET[name] = true
end

local JOINT_LINKS: { [string]: { string } } = {
	Root = { "HumanoidRootPart", "LowerTorso" },
	Waist = { "LowerTorso", "UpperTorso" },
	Neck = { "UpperTorso", "Head" },
	LeftShoulder = { "UpperTorso", "LeftUpperArm" },
	LeftElbow = { "LeftUpperArm", "LeftLowerArm" },
	LeftWrist = { "LeftLowerArm", "LeftHand" },
	RightShoulder = { "UpperTorso", "RightUpperArm" },
	RightElbow = { "RightUpperArm", "RightLowerArm" },
	RightWrist = { "RightLowerArm", "RightHand" },
	LeftHip = { "LowerTorso", "LeftUpperLeg" },
	LeftKnee = { "LeftUpperLeg", "LeftLowerLeg" },
	LeftAnkle = { "LeftLowerLeg", "LeftFoot" },
	RightHip = { "LowerTorso", "RightUpperLeg" },
	RightKnee = { "RightUpperLeg", "RightLowerLeg" },
	RightAnkle = { "RightLowerLeg", "RightFoot" },
}

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
end

local function isInsideAccessoriesFolder(item: Instance, rig: Instance): boolean
	local node = item.Parent
	while node ~= nil and node ~= rig do
		if node.Name == "Accessories" and node.Parent == rig then
			return true
		end
		node = node.Parent
	end
	return false
end

local function isMeshLikeBodyPart(part: Instance): boolean
	if part.ClassName == "MeshPart" then
		return true
	end
	if part.ClassName == "Part" and part:FindFirstChildOfClass("SpecialMesh") ~= nil then
		return true
	end
	return false
end

-- Returns a report for one rig: errors plus counts and the facing dot.
local function inspectRig(rig: Instance)
	local errors = {}
	local humanoid: Instance? = nil
	local rootPart: Instance? = nil
	local bodyParts: { [Instance]: boolean } = {}
	local rigParts: { [Instance]: boolean } = {}
	local seenBodyNames: { [string]: boolean } = {}
	local bodyPartCount = 0
	local meshLikeBodyParts = 0
	local joints: { Instance } = {}
	local jointsByName: { [string]: Instance } = {}
	local accessoryParts: { Instance } = {}
	local facingDot = -2
	local totalPartCount = 0
	local minX, maxX = math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge

	for _, item in rig:GetDescendants() do
		if item.ClassName == "Humanoid" then
			humanoid = item
		elseif item.ClassName == "Motor6D" then
			table.insert(joints, item)
			if jointsByName[item.Name] == nil then
				jointsByName[item.Name] = item
			end
		elseif item:IsA("BasePart") then
			totalPartCount += 1
			local position = item.CFrame.Position
			local size = item.Size
			minX = math.min(minX, position.X - size.X / 2)
			maxX = math.max(maxX, position.X + size.X / 2)
			minY = math.min(minY, position.Y - size.Y / 2)
			maxY = math.max(maxY, position.Y + size.Y / 2)
			if item.Parent == rig and item.Name == "HumanoidRootPart" then
				rootPart = item
				rigParts[item] = true
			elseif item.Parent == rig and BODY_PART_SET[item.Name] then
				bodyParts[item] = true
				rigParts[item] = true
				seenBodyNames[item.Name] = true
				bodyPartCount += 1
				if isMeshLikeBodyPart(item) then
					meshLikeBodyParts += 1
				end
			else
				table.insert(accessoryParts, item)
			end
		end
	end

	if humanoid == nil then
		table.insert(errors, "rig has no Humanoid (R15 rigs need one Humanoid)")
	end

	if rootPart == nil then
		table.insert(errors, "rig has no HumanoidRootPart")
	end

	local missingParts = {}
	for _, name in BODY_PART_NAMES do
		if not seenBodyNames[name] then
			table.insert(missingParts, name)
		end
	end
	if bodyPartCount ~= REQUIRED_BODY_PARTS or #missingParts > 0 then
		local detail = string.format(
			"rig has %d body parts; R15 rule needs exactly %d (HumanoidRootPart does not count)",
			bodyPartCount,
			REQUIRED_BODY_PARTS
		)
		if #missingParts > 0 then
			detail ..= " missing: " .. table.concat(missingParts, ", ")
		end
		table.insert(errors, detail)
	end

	if meshLikeBodyParts ~= REQUIRED_BODY_PARTS then
		table.insert(
			errors,
			string.format(
				"rig body has %d mesh parts; R15 body parts must be Roblox mesh parts, not parts built by hand",
				meshLikeBodyParts
			)
		)
	end

	if #joints ~= REQUIRED_JOINTS then
		table.insert(
			errors,
			string.format("rig has %d Motor6D joints; needs exactly %d canonical joints", #joints, REQUIRED_JOINTS)
		)
	end
	local missingJoints = {}
	for _, name in JOINT_NAMES do
		if jointsByName[name] == nil then
			table.insert(missingJoints, name)
		end
	end
	if #missingJoints > 0 then
		table.insert(errors, "rig is missing Motor6D joints: " .. table.concat(missingJoints, ", "))
	end
	for _, joint in joints do
		if not JOINT_SET[joint.Name] then
			table.insert(errors, string.format("rig has an unknown Motor6D joint: %s", joint.Name))
		end
		local part0 = joint.Part0
		local part1 = joint.Part1
		if part0 == nil or part1 == nil or not rigParts[part0] or not rigParts[part1] then
			table.insert(errors, string.format("Motor6D joint %s does not link two parts in this rig", joint.Name))
		end
		local expected = JOINT_LINKS[joint.Name]
		if expected ~= nil and part0 ~= nil and part1 ~= nil then
			if part0.Name ~= expected[1] or part1.Name ~= expected[2] then
				table.insert(
					errors,
					string.format(
						"Motor6D joint %s links %s to %s; standard R15 links %s to %s",
						joint.Name,
						part0.Name,
						part1.Name,
						expected[1],
						expected[2]
					)
				)
			end
		end
	end

	if #accessoryParts > MAX_ACCESSORY_PARTS then
		table.insert(
			errors,
			string.format(
				"rig has %d accessory parts; keep accessories to %d parts or fewer",
				#accessoryParts,
				MAX_ACCESSORY_PARTS
			)
		)
	end
	for _, item in accessoryParts do
		if not isInsideAccessoriesFolder(item, rig) then
			table.insert(
				errors,
				"rig has a part outside the 15 body parts and HumanoidRootPart; put accessories in the Accessories folder"
			)
			break
		end
	end
	for _, item in accessoryParts do
		if item.ClassName ~= "Part" then
			table.insert(
				errors,
				string.format("accessory %s is a %s; accessories must be plain box Parts", item.Name, item.ClassName)
			)
		else
			local shapeText = string.lower(tostring(item.Shape))
			if string.find(shapeText, "block", 1, true) == nil then
				table.insert(errors, string.format("accessory %s is not a box Block part", item.Name))
			end
			local size = item.Size
			local smallest = math.min(size.X, size.Y, size.Z)
			if smallest < MIN_ACCESSORY_SIZE - 1e-9 then
				table.insert(
					errors,
					string.format(
						"accessory %s is %.2f studs on its smallest axis; keep parts at %.1f studs or more",
						item.Name,
						smallest,
						MIN_ACCESSORY_SIZE
					)
				)
			end
		end
	end

	local head = rig:FindFirstChild("Head")
	local torso = rig:FindFirstChild("UpperTorso") or rig:FindFirstChild("LowerTorso")
	if head == nil or not head:IsA("BasePart") then
		table.insert(errors, "rig has no Head part for the facing test")
	elseif torso == nil or not torso:IsA("BasePart") then
		table.insert(errors, "rig has no UpperTorso or LowerTorso for the facing test")
	else
		local headLook = head.CFrame.LookVector
		local torsoLook = torso.CFrame.LookVector
		facingDot = headLook.X * torsoLook.X + headLook.Y * torsoLook.Y + headLook.Z * torsoLook.Z
		if facingDot < FACING_DOT_MIN then
			table.insert(
				errors,
				string.format(
					"Head faces away from the torso: facing dot is %.3f, needs %.2f or more",
					facingDot,
					FACING_DOT_MIN
				)
			)
		end
	end

	return {
		errors = errors,
		bodyPartCount = bodyPartCount,
		meshLikeBodyParts = meshLikeBodyParts,
		jointCount = #joints,
		facingDot = facingDot,
		accessoryCount = #accessoryParts,
		totalPartCount = totalPartCount,
		boundsWidth = if totalPartCount > 0 then maxX - minX else 0,
		boundsHeight = if totalPartCount > 0 then maxY - minY else 0,
	}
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
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.CFrame = CFrame.new()
	root.Parent = rig
	parts.HumanoidRootPart = root

	for _, name in BODY_PART_NAMES do
		if options.missingPart ~= name then
			local part = Instance.new(if options.partBody then "Part" else "MeshPart")
			part.Name = name
			part.CFrame = CFrame.new()
			part.Size = Vector3.new(1, 1, 1)
			part.Parent = rig
			if not options.partBody then
				part.MeshId = "rbxassetid://532219996"
			end
			parts[name] = part
		end
	end

	if options.headTurned and parts.Head then
		parts.Head.CFrame = CFrame.new(Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.pi, 0)
	end

	if not options.noJoints then
		for _, name in JOINT_NAMES do
			local links = JOINT_LINKS[name]
			local part0 = parts[links[1]]
			local part1 = parts[links[2]]
			if part0 ~= nil and part1 ~= nil then
				local joint = Instance.new("Motor6D")
				joint.Name = name
				joint.Part0 = part0
				joint.Part1 = part1
				joint.Parent = rig
			end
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
local goodReport = inspectRig(goodRig)
check(
	"a correct fake R15 rig passes (protects: valid rigs are not blocked)",
	#goodReport.errors == 0,
	string.format("%d problems", #goodReport.errors)
)

local noHumanoid = inspectRig(makeFakeRig({ missingHumanoid = true }))
check(
	"a rig with no Humanoid fails (protects: R15 rigs always have a Humanoid)",
	hasError(noHumanoid.errors, "no Humanoid")
)

local shortRig = inspectRig(makeFakeRig({ missingPart = "LowerTorso" }))
check(
	"a rig with 14 body parts fails (protects: the 15-part R15 rule)",
	hasError(shortRig.errors, "body parts; R15 rule needs exactly 15")
)

local handBuiltBody = inspectRig(makeFakeRig({ partBody = true }))
check(
	"a body built from plain parts fails (protects: the body is Roblox's mesh R15 rig)",
	hasError(handBuiltBody.errors, "must be Roblox mesh parts")
)

local noJoints = inspectRig(makeFakeRig({ noJoints = true }))
check(
	"a rig with no Motor6D joints fails (protects: R15 limbs are joined by Motor6D)",
	hasError(noJoints.errors, "Motor6D joints")
)

local turnedHead = inspectRig(makeFakeRig({ headTurned = true }))
check(
	"a rig with the Head turned away from the torso fails (protects: the facing test)",
	hasError(turnedHead.errors, "Head faces away from the torso")
)

-- Place scan: every rig model in the built place must pass the same check.
local rigs = {}
for _, item in game:GetDescendants() do
	if item.ClassName == "Model" and item:FindFirstChildOfClass("Humanoid") then
		table.insert(rigs, item)
	end
end
local failedRigs = {}
local rigSummaries = {}
local reportsByName = {}
for _, rig in rigs do
	local report = inspectRig(rig)
	reportsByName[rig.Name] = report
	if #report.errors > 0 then
		table.insert(failedRigs, string.format("%s: %s", rig.Name, table.concat(report.errors, "; ")))
	else
		table.insert(
			rigSummaries,
			string.format(
				"%s: %d body parts, %d Motor6D joints, %d total parts, facing dot %.3f, %d accessory parts",
				rig.Name,
				report.bodyPartCount,
				report.jointCount,
				report.totalPartCount,
				report.facingDot,
				report.accessoryCount
			)
		)
	end
end
local rigWord = if #rigs == 1 then "rig" else "rigs"
check(
	"the built place has at least one R15 rig (protects: the gate actually sees a real rig)",
	#rigs >= 1,
	string.format("%d %s found", #rigs, rigWord)
)
local requiredGuardianNames = {}
for zoneIndex = 1, config.zoneCount do
	table.insert(requiredGuardianNames, WorldPlan.guardianRigName(zoneIndex))
end
local guardianMissing = {}
for _, rigName in requiredGuardianNames do
	local found = nil
	for _, rig in rigs do
		if rig.Name == rigName then
			found = rig
		end
	end
	if found == nil or found.Parent == nil or found.Parent.Name ~= "ServerStorage" then
		table.insert(guardianMissing, rigName)
	end
end
check(
	string.format("the built place has all %d guardian R15 rigs under ServerStorage (protects: every zone guardian rig is in the place)", #requiredGuardianNames),
	#guardianMissing == 0,
	if #guardianMissing == 0 then table.concat(requiredGuardianNames, ", ") else "missing: " .. table.concat(guardianMissing, ", ")
)
local zone1Report = reportsByName[WorldPlan.guardianRigName(1)]
local zone2Report = reportsByName[WorldPlan.guardianRigName(2)]
local zone3Report = reportsByName[WorldPlan.guardianRigName(3)]
local silhouetteOk = zone1Report ~= nil and zone2Report ~= nil and zone3Report ~= nil
	and zone2Report.boundsWidth > zone1Report.boundsWidth + 1
	and zone2Report.boundsHeight > zone1Report.boundsHeight
	and zone3Report.boundsHeight > zone1Report.boundsHeight
	and zone3Report.boundsHeight > zone2Report.boundsHeight
	and zone3Report.boundsWidth < zone1Report.boundsWidth
	and zone3Report.boundsWidth < zone2Report.boundsWidth
local silhouetteDetail = "missing guardian report"
if zone1Report ~= nil and zone2Report ~= nil and zone3Report ~= nil then
	silhouetteDetail = string.format(
		"zone 1 %.2f x %.2f, zone 2 %.2f x %.2f, zone 3 %.2f x %.2f (width x height studs)",
		zone1Report.boundsWidth,
		zone1Report.boundsHeight,
		zone2Report.boundsWidth,
		zone2Report.boundsHeight,
		zone3Report.boundsWidth,
		zone3Report.boundsHeight
	)
end
check(
	"guardian accessories give each zone its own silhouette (zone 2 wider and bigger; zone 3 tallest and thinnest)",
	silhouetteOk,
	silhouetteDetail
)
local summary = if #failedRigs > 0
	then table.concat(failedRigs, " | ")
	else string.format("%d %s: %s", #rigs, rigWord, table.concat(rigSummaries, " | "))
check(
	"every custom rig in the built place passes the R15 facing gate (protects: no bad rig ships)",
	#failedRigs == 0 and #rigs >= 1,
	summary
)

print(string.format("PASS: %d rig checks", checks))
