--[[
	sound.spec.luau — sound table, config and controller checks.

	What: compares docs/sounds.json with config.sounds and config.soundGroups,
	then runs the real src/shared/Sound.luau controller against a fake runtime.
	It proves three SoundService groups are created from config, each moment
	uses its config volume, speed and group, an empty id plays nothing and logs
	once, a failed load or play logs once and never throws, group volume can be
	lowered, and the server bridge fires one wake sound per zone until sleep.
	It also proves config validation fails on a volume outside 0 to 1 or a
	missing group, and that the three saved sound settings load, clamp and
	fall back to the defaults when a value is missing or wrong.
	Reads: config.luau, docs/sounds.json, src/shared/Rules.luau,
	src/shared/Sound.luau.
	Run: lune run tests/sound.spec.luau
]]--

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local config = require("../config")
local Rules = require("../src/shared/Rules")
local Sound = require("../src/shared/Sound")

local checks = 0

local function check(name: string, condition: boolean, detail: string?): boolean
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
	return true
end

local function copyTable(source: { [string]: any }): { [string]: any }
	return table.clone(source)
end

local function testSettings(withIds: boolean): { [string]: any }
	local settings = {}
	local index = 0
	for _, moment in Sound.MOMENTS do
		index += 1
		local slot = copyTable(config.sounds[moment])
		slot.id = if withIds then "rbxassetid://" .. tostring(900000 + index) else ""
		settings[moment] = slot
	end
	return settings
end

local function makeRuntime(options: { [string]: any }?)
	local opts = options or {}
	local runtime = {
		groups = {},
		groupVolumes = {},
		created = {},
		playCounts = {},
		warnings = {},
		destroyed = {},
	}
	function runtime.warn(message: string)
		table.insert(runtime.warnings, message)
	end
	function runtime.ensureGroup(objectName: string, volume: number)
		if opts.ensureGroupThrows then
			error("ensureGroup failed in fake runtime")
		end
		runtime.groups[objectName] = { name = objectName, volume = volume }
		runtime.groupVolumes[objectName] = volume
		return runtime.groups[objectName]
	end
	function runtime.newSound(slot: any, group: any, label: string)
		if opts.newSoundThrows then
			error("newSound failed in fake runtime")
		end
		local sound = {
			label = label,
			id = slot.id,
			volume = slot.volume,
			playbackSpeed = slot.playbackSpeed,
			looped = slot.looped,
			group = group,
			playCount = 0,
		}
		table.insert(runtime.created, sound)
		runtime.sounds = runtime.sounds or {}
		runtime.sounds[label] = sound
		return sound
	end
	function runtime.prepare(_sound: any)
		if opts.prepareThrows then
			error("prepare failed in fake runtime")
		end
		if opts.failLoad then
			return false, "simulated asset load failure"
		end
		return true, nil
	end
	function runtime.play(sound: any)
		if opts.playThrows then
			error("Play threw in fake runtime")
		end
		if opts.failPlay then
			return false, "simulated Play failure"
		end
		sound.playCount += 1
		runtime.playCounts[sound.label] = (runtime.playCounts[sound.label] or 0) + 1
		return true, nil
	end
	function runtime.setGroupVolume(objectName: string, volume: number)
		if opts.setVolumeThrows then
			error("setGroupVolume failed in fake runtime")
		end
		runtime.groupVolumes[objectName] = volume
		if runtime.groups[objectName] then
			runtime.groups[objectName].volume = volume
		end
		return true, nil
	end
	function runtime.destroy(sound: any)
		runtime.destroyed[sound.label] = true
	end
	return runtime
end

print("Steal-and-run sound table and controller checks")

-- 1. Sound table matches config exactly.
local tableData = serde.decode("json", fs.readFile("docs/sounds.json"))
local docSlots = {}
for _, entry in tableData.sounds or {} do
	docSlots[entry.slot] = entry
end
local tableProblems = {}
for _, moment in Sound.MOMENTS do
	local entry = docSlots[moment]
	local slot = config.sounds[moment]
	if entry == nil or slot == nil then
		table.insert(tableProblems, moment .. " missing")
	else
		if entry.slot ~= moment then
			table.insert(tableProblems, moment .. " slot mismatch")
		end
		if entry.id ~= slot.id then
			table.insert(tableProblems, moment .. " id mismatch: docs " .. tostring(entry.id) .. " vs config " .. tostring(slot.id))
		end
		if entry.volume ~= slot.volume or entry.playbackSpeed ~= slot.playbackSpeed or entry.group ~= slot.group or entry.looped ~= slot.looped then
			table.insert(tableProblems, moment .. " sound settings mismatch")
		end
	end
end
check("docs/sounds.json and config.sounds agree for all seven moments", #tableProblems == 0, table.concat(tableProblems, "; "))

local groupTableProblems = {}
for _, key in { "effects", "rewards", "music" } do
	local docGroup = (tableData.groups or {})[key]
	local configGroup = config.soundGroups[key]
	if docGroup == nil or configGroup == nil then
		table.insert(groupTableProblems, key .. " missing")
	else
		if docGroup.volume ~= configGroup.volume then
			table.insert(groupTableProblems, key .. " volume mismatch")
		end
		if docGroup.object ~= Sound.GROUPS[key] then
			table.insert(groupTableProblems, key .. " object mismatch")
		end
	end
end
check("docs/sounds.json and config.soundGroups agree for effects, rewards and music", #groupTableProblems == 0, table.concat(groupTableProblems, "; "))

-- 2. Controller creates the three groups from config.
local runtime = makeRuntime()
Sound.new(testSettings(true), config.soundGroups, runtime)
check(
	"controller creates Effects, Rewards and Music SoundGroups with config volumes",
	runtime.groups.Effects ~= nil
		and runtime.groups.Rewards ~= nil
		and runtime.groups.Music ~= nil
		and runtime.groupVolumes.Effects == config.soundGroups.effects.volume
		and runtime.groupVolumes.Rewards == config.soundGroups.rewards.volume
		and runtime.groupVolumes.Music == config.soundGroups.music.volume
)

-- 3. Every moment plays with exactly the config values and group.
local momentProblems = {}
for _, moment in Sound.MOMENTS do
	local settings = testSettings(true)
	local slot = settings[moment]
	local localRuntime = makeRuntime()
	local controller = Sound.new(settings, config.soundGroups, localRuntime)
	local ok, okPlay = pcall(function()
		return controller:play(moment)
	end)
	local created = localRuntime.sounds and localRuntime.sounds[moment]
	if not ok or okPlay ~= true or created == nil then
		table.insert(momentProblems, moment .. " did not play")
	else
		if created.id ~= slot.id or created.volume ~= slot.volume or created.playbackSpeed ~= slot.playbackSpeed or created.looped ~= slot.looped then
			table.insert(momentProblems, moment .. " sound properties differ from config")
		end
		if created.group ~= localRuntime.groups[Sound.GROUPS[slot.group]] then
			table.insert(momentProblems, moment .. " wrong group")
		end
		if localRuntime.playCounts[moment] ~= 1 then
			table.insert(momentProblems, moment .. " play count")
		end
	end
end
check("every moment creates and plays a Sound with config id, volume, speed, loop flag and group", #momentProblems == 0, table.concat(momentProblems, "; "))

-- 4. Empty id: plays nothing, logs once, never errors.
local emptyRuntime = makeRuntime()
local emptySettings = testSettings(true)
emptySettings.caught.id = ""
local emptySound = Sound.new(emptySettings, config.soundGroups, emptyRuntime)
local emptyCallsOk = true
for _ = 1, 5 do
	local ok, played = pcall(function()
		return emptySound:play("caught")
	end)
	if not ok or played ~= false then
		emptyCallsOk = false
	end
end
check(
	"empty id plays nothing, logs once and carries on",
	emptyCallsOk and emptyRuntime.sounds == nil and #emptyRuntime.warnings == 1 and string.find(emptySound.logs[1], "no asset id for caught", 1, true) ~= nil,
	string.format("%d warning(s)", #emptyRuntime.warnings)
)

-- 5. Missing slot: plays nothing, logs once, never errors.
local missingSettings = testSettings(true)
missingSettings.deposit = nil
local missingRuntime = makeRuntime()
local missingSound = Sound.new(missingSettings, config.soundGroups, missingRuntime)
local missingOk, missingPlayed = pcall(function()
	return missingSound:play("deposit")
end)
local missingAgain = missingSound:play("deposit")
check(
	"missing sound slot plays nothing, logs once and carries on",
	missingOk and missingPlayed == false and missingAgain == false and #missingRuntime.warnings == 1 and string.find(missingSound.logs[1], "no sound slot for deposit", 1, true) ~= nil
)

-- 6. Failed asset load: plays nothing, logs once, destroys the failed sound.
local loadRuntime = makeRuntime({ failLoad = true })
local loadSound = Sound.new(testSettings(true), config.soundGroups, loadRuntime)
local loadCallsOk = true
for _ = 1, 5 do
	local ok, played = pcall(function()
		return loadSound:play("packTake")
	end)
	if not ok or played ~= false then
		loadCallsOk = false
	end
end
check(
	"failed asset load plays nothing, logs once and destroys the failed sound",
	loadCallsOk
		and (loadRuntime.playCounts.packTake or 0) == 0
		and #loadRuntime.warnings == 1
		and loadRuntime.destroyed.packTake == true
		and string.find(loadSound.logs[1], "asset failed to load for packTake", 1, true) ~= nil
)

-- 7. Throwing runtime functions never propagate.
local throwRuntime = makeRuntime({ playThrows = true })
local throwSound = Sound.new(testSettings(true), config.soundGroups, throwRuntime)
local throwOk, throwPlayed = pcall(function()
	return throwSound:play("guardianWake")
end)
local throwAgain = throwSound:play("guardianWake")
check(
	"a throwing Play is caught and logged once",
	throwOk and throwPlayed == false and throwAgain == false and #throwRuntime.warnings == 1 and string.find(throwSound.logs[1], "carrying on", 1, true) ~= nil
)

local newThrowRuntime = makeRuntime({ newSoundThrows = true })
local newThrowSound = Sound.new(testSettings(true), config.soundGroups, newThrowRuntime)
local newThrowOk, newThrowPlayed = pcall(function()
	return newThrowSound:play("rebirth")
end)
check(
	"a throwing Sound creation is caught and logged once",
	newThrowOk and newThrowPlayed == false and #newThrowRuntime.warnings == 1 and string.find(newThrowSound.logs[1], "asset failed to load for rebirth", 1, true) ~= nil
)

local groupThrowRuntime = makeRuntime({ ensureGroupThrows = true })
local groupThrowOk = pcall(function()
	local groupThrowSound = Sound.new(testSettings(true), config.soundGroups, groupThrowRuntime)
	groupThrowSound:play("upgrade")
end)
local sawEffectsGroupError = false
for _, message in groupThrowRuntime.warnings do
	if string.find(message, "could not create SoundGroup Effects", 1, true) ~= nil then
		sawEffectsGroupError = true
	end
end
check(
	"a throwing SoundGroup setup is caught and does not stop the game",
	groupThrowOk and #groupThrowRuntime.warnings == 4 and sawEffectsGroupError,
	string.format("%d warning(s), Effects group error logged: %s", #groupThrowRuntime.warnings, tostring(sawEffectsGroupError))
)

-- 8. Player setting can lower each group volume.
local volumeRuntime = makeRuntime()
local volumeSound = Sound.new(testSettings(true), config.soundGroups, volumeRuntime)
local lowerOk = volumeSound:setGroupVolume("effects", 0.25)
local muteOk = volumeSound:setGroupVolume("music", 0)
local badGroup = volumeSound:setGroupVolume("unknown", 0.5)
local badVolume = volumeSound:setGroupVolume("rewards", "loud")
check(
	"a player setting can turn each group down (0 mutes, values clamp to 0..1)",
	lowerOk and muteOk and not badGroup and not badVolume
		and volumeRuntime.groupVolumes.Effects == 0.25
		and volumeRuntime.groupVolumes.Music == 0
)

-- 9. Server bridge fires moments; guardian wake latch fires once until sleep.
local fired = {}
local bridgeWarnings = {}
local bridge = Sound.new(testSettings(true), config.soundGroups, {
	warn = function(message: string)
		table.insert(bridgeWarnings, message)
	end,
	fire = function(moment: string)
		table.insert(fired, moment)
	end,
})
local bridgeOk, bridgePlayed = pcall(function()
	return bridge:play("packTake")
end)
for _ = 1, 60 do
	bridge:guardianWake(1)
end
local function countFired(moment: string): number
	local total = 0
	for _, value in fired do
		if value == moment then
			total += 1
		end
	end
	return total
end
local firstWakeCount = countFired("guardianWake")
bridge:guardianSleep(1)
bridge:guardianWake(1)
local secondWakeCount = countFired("guardianWake")
check(
	"server bridge fires a non-empty moment and the wake latch fires once across 60 calls until sleep",
	bridgeOk and bridgePlayed == true and countFired("packTake") == 1 and firstWakeCount == 1 and secondWakeCount == 2 and #bridgeWarnings == 0,
	string.format("wake fires %d then %d", firstWakeCount, secondWakeCount)
)

local emptyFired = {}
local emptyBridge = Sound.new(testSettings(false), config.soundGroups, {
	warn = function() end,
	fire = function(moment: string)
		table.insert(emptyFired, moment)
	end,
})
emptyBridge:play("packTake")
check("server bridge does not fire an empty id (silent fallback)", #emptyFired == 0)

-- 10. Config validation fails on a volume outside 0 to 1 or a missing group.
local function configWith(mutator: (any) -> ()): any
	local copy = table.clone(config)
	copy.soundGroups = {}
	for key, group in config.soundGroups do
		copy.soundGroups[key] = table.clone(group)
	end
	copy.sounds = {}
	for moment, slot in config.sounds do
		copy.sounds[moment] = table.clone(slot)
	end
	copy.soundDefaults = table.clone(config.soundDefaults)
	mutator(copy)
	return copy
end

local loudGroup = configWith(function(copy)
	copy.soundGroups.effects.volume = 1.5
end)
local loudGroupProblem = Rules.validateConfig(loudGroup)
check(
	"config validation fails when a group volume is outside 0 to 1",
	loudGroupProblem ~= nil and string.find(loudGroupProblem, "sound group effects volume must be in 0 to 1", 1, true) ~= nil,
	tostring(loudGroupProblem)
)

local loudSlot = configWith(function(copy)
	copy.sounds.packTake.volume = 2
end)
local loudSlotProblem = Rules.validateConfig(loudSlot)
check(
	"config validation fails when a sound volume is outside 0 to 1",
	loudSlotProblem ~= nil and string.find(loudSlotProblem, "sound packTake volume must be in 0 to 1", 1, true) ~= nil,
	tostring(loudSlotProblem)
)

local missingGroup = configWith(function(copy)
	copy.soundGroups.music = nil
end)
local missingGroupProblem = Rules.validateConfig(missingGroup)
check(
	"config validation fails when a sound group is missing",
	missingGroupProblem ~= nil and string.find(missingGroupProblem, "sound group music is missing", 1, true) ~= nil,
	tostring(missingGroupProblem)
)

local badDefault = configWith(function(copy)
	copy.soundDefaults.rewards = 150
end)
local badDefaultProblem = Rules.validateConfig(badDefault)
check(
	"config validation fails when a default sound setting is out of range",
	badDefaultProblem ~= nil and string.find(badDefaultProblem, "soundDefaults rewards must be in 0 to 100", 1, true) ~= nil,
	tostring(badDefaultProblem)
)

-- 11. Saved sound settings load and clamp; wrong or missing values use defaults.
local emptyLoad = Rules.normalizeSoundSettings(config, nil)
check(
	"missing saved sound settings load as 100 each",
	emptyLoad.effects == 100 and emptyLoad.rewards == 100 and emptyLoad.music == 100,
	string.format("%s/%s/%s", tostring(emptyLoad.effects), tostring(emptyLoad.rewards), tostring(emptyLoad.music))
)

local wildLoad = Rules.normalizeSoundSettings(config, { effects = 250, rewards = -30, music = "loud" })
check(
	"saved sound settings clamp into 0 to 100 and wrong types use the default",
	wildLoad.effects == 100 and wildLoad.rewards == 0 and wildLoad.music == 100,
	string.format("%s/%s/%s", tostring(wildLoad.effects), tostring(wildLoad.rewards), tostring(wildLoad.music))
)

local keptLoad = Rules.normalizeSoundSettings(config, { effects = 40, rewards = 70.4, music = 0 })
check(
	"valid saved sound settings load unchanged (rounded to whole numbers)",
	keptLoad.effects == 40 and keptLoad.rewards == 70 and keptLoad.music == 0,
	string.format("%s/%s/%s", tostring(keptLoad.effects), tostring(keptLoad.rewards), tostring(keptLoad.music))
)

local badSaved = Rules.validateSoundSettings(config, { effects = 100, rewards = 101, music = 100 })
local missingSaved = Rules.validateSoundSettings(config, { effects = 50, music = 50 })
local goodSaved = Rules.validateSoundSettings(config, { effects = 50, rewards = 0, music = 100 })
check(
	"saved settings out of range or missing a key fail validation",
	badSaved ~= nil
		and string.find(badSaved, "sound setting rewards 101 is outside 0 to 100", 1, true) ~= nil
		and missingSaved ~= nil
		and string.find(missingSaved, "sound setting rewards is missing", 1, true) ~= nil
		and goodSaved == nil,
	tostring(badSaved)
)

print(string.format("PASS: %d sound checks", checks))
