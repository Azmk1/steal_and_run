--[[
	animation.spec.luau — clip table and clip map consistency checks.

	What: loads docs/guardian_clips.json and docs/guardian_asset_ids.json and
	compares them with config.guardianClips and GuardianAnimations.CLIPS. It
	protects one role -> one clip id in the clip map, the uploaded asset ids,
	and the role order idle, wake, chase, strike, carry, run, celebrate.
	Reads: config.luau, src/shared/GuardianAnimations.luau, docs/guardian_clips.json,
	docs/guardian_asset_ids.json. Run: lune run tests/animation.spec.luau
]]

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local config = require("../config")
local GuardianAnimations = require("../src/shared/GuardianAnimations")

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
end

local clipTable = serde.decode("json", fs.readFile("docs/guardian_clips.json"))
local assetIds = serde.decode("json", fs.readFile("docs/guardian_asset_ids.json"))

print("Steal-and-run guardian animation table and clip map checks")

check("clip table rig is R15", clipTable.rig == "R15", tostring(clipTable.rig))
check("clip table has all seven roles", type(clipTable.clips) == "table" and #clipTable.clips == #GuardianAnimations.ROLE_ORDER)

local tableByRole = {}
local orderOk = true
for index, clip in clipTable.clips do
	tableByRole[clip.role] = clip
	if clip.role ~= GuardianAnimations.ROLE_ORDER[index] then
		orderOk = false
	end
end
check(
	"clip table order is idle, wake, chase, strike, carry, run, celebrate",
	orderOk,
	"table order: " .. table.concat(GuardianAnimations.ROLE_ORDER, ", ")
)

local assetByRole = {}
for _, entry in assetIds.clips or {} do
	assetByRole[entry.role] = entry
end

local mapProblems = {}
local metadataProblems = {}
local assetProblems = {}
for _, role in GuardianAnimations.ROLE_ORDER do
	local clipId = config.guardianClips[role]
	if type(clipId) ~= "string" or string.match(clipId, "^rbxassetid://%d+$") == nil then
		table.insert(mapProblems, role .. "=" .. tostring(clipId))
	end
	local clip = tableByRole[role]
	local meta = GuardianAnimations.CLIPS[role]
	if clip == nil or meta == nil then
		table.insert(metadataProblems, role .. " missing from table or module")
	else
		if clip.length_seconds ~= meta.length or clip.loop ~= meta.loop or clip.priority ~= meta.priority then
			table.insert(metadataProblems, string.format("%s table/module mismatch", role))
		end
	end
	local asset = assetByRole[role]
	if asset == nil or asset.assetId ~= clipId or asset.assetType ~= "Animation" or asset.moderationState ~= "Approved" then
		table.insert(assetProblems, role .. " not approved or id mismatch")
	elseif clip ~= nil and asset.name ~= clip.name then
		table.insert(assetProblems, role .. " asset name mismatch")
	end
end
check(
	"config.guardianClips has one rbxassetid per role (the clip map)",
	#mapProblems == 0,
	if #mapProblems == 0 then "7 roles" else table.concat(mapProblems, ", ")
)
check(
	"clip table metadata matches GuardianAnimations.CLIPS",
	#metadataProblems == 0,
	if #metadataProblems == 0 then "length, loop and priority match" else table.concat(metadataProblems, ", ")
)
check(
	"every clip map id matches an approved Animation asset in docs/guardian_asset_ids.json",
	#assetProblems == 0,
	if #assetProblems == 0 then "7 approved clips" else table.concat(assetProblems, ", ")
)

-- Every clip needs real keys and beats in the table.
local contentProblems = {}
for _, role in GuardianAnimations.ROLE_ORDER do
	local clip = tableByRole[role]
	if clip == nil or #clip.joints == 0 or #clip.keys < 3 or #clip.beats < 3 then
		table.insert(contentProblems, tostring(role))
	end
end
check(
	"every clip has joints, keys and beats for tools/animation_check.py",
	#contentProblems == 0,
	if #contentProblems == 0 then "7 clips" else table.concat(contentProblems, ", ")
)

-- Each guardian zone loads every role through GuardianAnimations with its zone
-- parameter. If one zone's clip map or wiring is broken, this gate fails.
local function makeTrackRuntime()
	local runtime = {}
	function runtime.findAnimator(humanoid)
		return humanoid.Animator
	end
	function runtime.createAnimator(humanoid)
		if humanoid.Animator ~= nil then
			return humanoid.Animator
		end
		local animator = { Parent = humanoid, loaded = {} }
		humanoid.Animator = animator
		return animator
	end
	function runtime.newAnimation(clipId: string)
		return { AnimationId = clipId }
	end
	function runtime.load(animator, animation)
		local track = { animationId = animation.AnimationId, priorityNumber = nil, Looped = nil, IsPlaying = false }
		table.insert(animator.loaded, track)
		return track
	end
	function runtime.setPriority(track, priority: number)
		track.priorityNumber = priority
	end
	function runtime.setLooped(track, looped: boolean)
		track.Looped = looped
	end
	return runtime
end

local zoneMapProblems = {}
for zoneIndex = 1, config.zoneCount do
	local runtime = makeTrackRuntime()
	local humanoid = { Name = "Humanoid", Animator = nil }
	local controller = GuardianAnimations.new(zoneIndex, humanoid, config.guardianClips, runtime)
	if controller.zoneIndex ~= zoneIndex then
		table.insert(zoneMapProblems, string.format("zone %d controller zone index", zoneIndex))
	end
	for _, role in GuardianAnimations.ROLE_ORDER do
		local track = controller:getTrack(role)
		local meta = GuardianAnimations.CLIPS[role]
		if track == nil
			or track.animationId ~= config.guardianClips[role]
			or track.priorityNumber ~= meta.priority
			or track.Looped ~= meta.loop
		then
			table.insert(zoneMapProblems, string.format("zone %d role %s", zoneIndex, role))
		end
	end
	if humanoid.Animator == nil or humanoid.Animator.Parent ~= humanoid then
		table.insert(zoneMapProblems, string.format("zone %d Animator is not under Humanoid", zoneIndex))
	end
end
check(
	"every guardian zone loads all seven clips through the shared GuardianAnimations module",
	#zoneMapProblems == 0,
	if #zoneMapProblems == 0 then string.format("%d zones x 7 clips", config.zoneCount) else table.concat(zoneMapProblems, ", ")
)

print(string.format("PASS: %d animation table checks", checks))
