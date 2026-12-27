--[[
	wake.spec.luau — headless wake-chain check for every guardian zone.

	What: runs the real src/shared/GuardianAnimations.luau code against a fake
	Animator/track runtime for each zone in config.zoneCount. For every zone it
	proves the wake chain reads the wake track from the clip map, loads on an
	Animator under the Humanoid, starts playing (IsPlaying true), holds the
	waking state until Stopped or the length + 0.1 s timeout, does not start
	chase on the same tick, and fails loudly if Play throws or the track never
	starts. It also checks that a missing clip id is an error and that strike
	(Action 3) keeps chase running underneath and returns callbacks once. A bad
	wake chain in any zone fails this gate.
	Reads: src/shared/GuardianAnimations.luau, config.luau. Uses plain Luau
	tables; no Roblox APIs and no engine. Run: lune run tests/wake.spec.luau
]]--

local config = require("../config")
local GuardianAnimations = require("../src/shared/GuardianAnimations")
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

local function makeClipMap()
	local map = {}
	for _, role in GuardianAnimations.ROLE_ORDER do
		map[role] = "rbxassetid://" .. role
	end
	return map
end

local function makeFakeRuntime(options: { [string]: any }?)
	local opts = options or {}
	local runtime = {
		nowValue = 0,
		tracks = {},
		warnings = {},
		failRole = opts.failRole,
		playThrows = opts.playThrows == true,
		loadThrows = opts.loadThrows == true,
	}
	function runtime.now(): number
		return runtime.nowValue
	end
	function runtime.warn(message: string)
		table.insert(runtime.warnings, message)
	end
	function runtime.findAnimator(humanoid)
		return humanoid.Animator
	end
	function runtime.createAnimator(humanoid)
		if humanoid.Animator ~= nil then
			return humanoid.Animator
		end
		local animator = { ClassName = "Animator", Parent = humanoid, loaded = {} }
		humanoid.Animator = animator
		return animator
	end
	function runtime.newAnimation(clipId: string)
		return { ClassName = "Animation", AnimationId = clipId }
	end
	function runtime.load(animator, animation)
		if runtime.loadThrows then
			error("LoadAnimation failed in fake runtime")
		end
		local role = string.match(animation.AnimationId, "rbxassetid://(.+)$")
		local clip = GuardianAnimations.CLIPS[role]
		assert(clip ~= nil, "fake runtime did not recognise clip role " .. tostring(role))
		local track = {
			ClassName = "AnimationTrack",
			role = role,
			animationId = animation.AnimationId,
			IsPlaying = false,
			Length = clip.length,
			Looped = false,
			priorityNumber = nil,
			playCount = 0,
			stopCount = 0,
			lastPlayFade = nil,
			lastStopFade = nil,
			stoppedHandlers = {},
		}
		function track:Play(fadeTime: number)
			self.playCount += 1
			self.lastPlayFade = fadeTime
			if runtime.playThrows then
				error("Play threw in fake runtime")
			end
			if runtime.failRole == self.role then
				self.IsPlaying = false
				return
			end
			self.IsPlaying = true
		end
		function track:Stop(fadeTime: number)
			self.stopCount += 1
			self.lastStopFade = fadeTime
			self.IsPlaying = false
		end
		table.insert(animator.loaded, track)
		runtime.tracks[role] = track
		return track
	end
	function runtime.setPriority(track, priority: number)
		track.priorityNumber = priority
	end
	function runtime.setLooped(track, looped: boolean)
		track.Looped = looped
	end
	function runtime.play(track, fadeTime: number)
		track:Play(fadeTime)
	end
	function runtime.stop(track, fadeTime: number)
		track:Stop(fadeTime)
	end
	function runtime.isPlaying(track): boolean
		return track.IsPlaying == true
	end
	function runtime.length(track): number
		return track.Length
	end
	function runtime.onStopped(track, callback)
		local connection = { active = true }
		function connection:Disconnect()
			self.active = false
		end
		table.insert(track.stoppedHandlers, { callback = callback, connection = connection })
		return connection
	end
	function runtime.disconnect(connection)
		if connection ~= nil then
			connection:Disconnect()
		end
	end
	function runtime.advance(seconds: number)
		runtime.nowValue += seconds
	end
	function runtime.finish(role: string)
		local track = runtime.tracks[role]
		assert(track ~= nil, "no track for role " .. role)
		track.IsPlaying = false
		local handlers = track.stoppedHandlers
		track.stoppedHandlers = {}
		for _, entry in handlers do
			if entry.connection.active then
				entry.callback()
			end
		end
	end
	return runtime
end

local function newHumanoid()
	return { Name = "Humanoid", Animator = nil }
end

local clipMap = makeClipMap()

local function wakeSoundSettings()
	local settings = {}
	for moment, slot in config.sounds do
		settings[moment] = table.clone(slot)
	end
	settings.guardianWake.id = "rbxassetid://999001"
	return settings
end

local function runZoneChecks(zoneIndex: number)
	local prefix = string.format("zone %d: ", zoneIndex)
	local humanoid = newHumanoid()
	local runtime = makeFakeRuntime()
	local controller = GuardianAnimations.new(zoneIndex, humanoid, clipMap, runtime)

	check(prefix .. "controller keeps its zone index", controller.zoneIndex == zoneIndex, tostring(controller.zoneIndex))

	-- 1. Idle starts from the clip map on an Animator under the Humanoid.
	local idleOk = controller:startLoop("idle")
	check(prefix .. "idle loop starts from the clip map", idleOk and runtime.tracks.idle ~= nil and runtime.tracks.idle.IsPlaying)
	check(
		prefix .. "Animator is created under the Humanoid (never on the Model or root)",
		humanoid.Animator ~= nil and humanoid.Animator.Parent == humanoid,
		"Animator.Parent == Humanoid"
	)
	check(
		prefix .. "idle track came from the clip map with Idle priority and a 0.1 s fade",
		runtime.tracks.idle.animationId == clipMap.idle
			and runtime.tracks.idle.priorityNumber == 1
			and runtime.tracks.idle.Looped == true
			and runtime.tracks.idle.lastPlayFade == GuardianAnimations.FADE_TIME
	)

	-- 2. Wake chain: starts, holds, never starts chase on the same tick.
	local wakeFinished = false
	local wakeStartedFlag: boolean? = nil
	local wakeError: string? = nil
	local wakeOk: boolean? = nil
	local chainOk, chainError = pcall(function()
		wakeOk = controller:playOneShot("wake", function(started)
			wakeFinished = true
			wakeStartedFlag = started
			local chaseOk = controller:startLoop("chase")
			assert(chaseOk, "chase loop did not start after wake ended")
		end)
	end)
	if not chainOk then
		wakeError = tostring(chainError)
	end
	check(prefix .. "wake chain does not throw", chainOk and wakeError == nil, wakeError)
	check(
		prefix .. "wake track starts playing (IsPlaying true)",
		wakeOk == true and runtime.tracks.wake ~= nil and runtime.tracks.wake.IsPlaying == true
	)
	check(
		prefix .. "wake track is read from the clip map, is a Movement one-shot at priority 2",
		runtime.tracks.wake.animationId == clipMap.wake
			and runtime.tracks.wake.priorityNumber == 2
			and runtime.tracks.wake.Looped == false
	)
	check(
		prefix .. "wake stopped the idle loop with the same fade before playing",
		runtime.tracks.idle.stopCount == 1
			and runtime.tracks.idle.lastStopFade == GuardianAnimations.FADE_TIME
			and runtime.tracks.wake.lastPlayFade == GuardianAnimations.FADE_TIME
	)
	check(
		prefix .. "wake state is held: callback has not run and chase has not started on the wake tick",
		wakeFinished == false and runtime.tracks.chase == nil
	)
	local chaseDuringWake = controller:startLoop("chase")
	check(
		prefix .. "chase is refused while the wake one-shot is active",
		chaseDuringWake == false and runtime.tracks.chase == nil and controller.activeLoop == nil
	)

	-- 3. Wake also holds through a normal time passage before Stopped.
	runtime.advance(0.2)
	controller:update()
	check(prefix .. "wake still holds after 0.2 s of a 0.5 s clip", wakeFinished == false and controller:isOneShotActive("wake"))

	-- 4. Stopped ends wake and starts chase; the callback runs once.
	runtime.finish("wake")
	check(
		prefix .. "wake Stopped ends the one-shot and starts chase with a fade",
		wakeFinished == true
			and wakeStartedFlag == true
			and controller.oneShot == nil
			and controller.activeLoop == "chase"
			and runtime.tracks.chase ~= nil
			and runtime.tracks.chase.IsPlaying == true
			and runtime.tracks.chase.animationId == clipMap.chase
			and runtime.tracks.chase.priorityNumber == 2
			and runtime.tracks.chase.lastPlayFade == GuardianAnimations.FADE_TIME
	)
	runtime.finish("wake")
	check(
		prefix .. "a duplicate Stopped does not fire wake again",
		controller.activeLoop == "chase" and runtime.tracks.chase.playCount == 1
	)

	-- 5. Timeout path: without Stopped, the one-shot ends at length + 0.1 s.
	local timeoutDone = false
	local timeoutStarted: boolean? = nil
	local timeoutOk = controller:playOneShot("wake", function(started)
		timeoutDone = true
		timeoutStarted = started
	end)
	check(
		prefix .. "a second wake replaces chase and starts",
		timeoutOk == true and runtime.tracks.wake.playCount == 2 and runtime.tracks.wake.IsPlaying == true
	)
	check(
		prefix .. "chase stops with the same fade when wake starts again",
		runtime.tracks.chase.stopCount == 1 and runtime.tracks.chase.lastStopFade == GuardianAnimations.FADE_TIME
	)
	runtime.advance(0.59)
	controller:update()
	check(prefix .. "wake does not time out before length + 0.1 s", timeoutDone == false and controller:isOneShotActive("wake"))
	runtime.advance(0.02)
	controller:update()
	check(
		prefix .. "wake times out at length + 0.1 s when Stopped never fires",
		timeoutDone == true and timeoutStarted == true and controller.oneShot == nil
	)
	check(
		prefix .. "chase restarts after wake timeout",
		controller:startLoop("chase") == true and runtime.tracks.chase.IsPlaying == true
	)

	-- 6. Strike is Action priority 3 and lets chase keep running underneath.
	local strikeDone = false
	local strikeOk = controller:playOneShot("strike", function()
		strikeDone = true
	end)
	check(
		prefix .. "strike starts at Action priority 3 without stopping the chase loop",
		strikeOk == true
			and runtime.tracks.strike.priorityNumber == 3
			and runtime.tracks.strike.IsPlaying == true
			and controller.activeLoop == "chase"
			and runtime.tracks.chase.stopCount == 1
	)
	runtime.finish("strike")
	check(
		prefix .. "strike Stopped clears the one-shot and leaves chase active",
		strikeDone == true and controller.oneShot == nil and controller.activeLoop == "chase"
	)

	-- 7. Failure branches: the gate fails if a zone's wake does not start or Play throws.
	local failedHumanoid = newHumanoid()
	local failedRuntime = makeFakeRuntime({ failRole = "wake" })
	local failedController = GuardianAnimations.new(zoneIndex, failedHumanoid, clipMap, failedRuntime)
	check(prefix .. "failed runtime starts idle first", failedController:startLoop("idle") == true)
	local failedChainOk, failedError = pcall(function()
		local ok = failedController:playOneShot("wake", function() end)
		assert(ok == false, "playOneShot must report false when the track never starts")
	end)
	local sawNotStarted = false
	for _, message in failedController.logs do
		if string.find(message, "did not start playing", 1, true) then
			sawNotStarted = true
		end
	end
	check(
		prefix .. "a wake track that never starts is reported, not assumed (so this gate fails)",
		failedChainOk and failedError == nil and sawNotStarted and failedRuntime.warnings[#failedRuntime.warnings] ~= nil,
		"logged: " .. tostring(failedController.logs[1])
	)

	local throwHumanoid = newHumanoid()
	local throwRuntime = makeFakeRuntime({ playThrows = true })
	local throwController = GuardianAnimations.new(zoneIndex, throwHumanoid, clipMap, throwRuntime)
	throwController:startLoop("idle")
	local throwOk = throwController:playOneShot("wake", function() end)
	local sawThrow = false
	for _, message in throwController.logs do
		if string.find(message, "Play threw", 1, true) then
			sawThrow = true
		end
	end
	check(prefix .. "a throwing Play is logged as an error and does not propagate", throwOk == false and sawThrow)

	local missingMap = makeClipMap()
	missingMap.wake = nil
	local missingController = GuardianAnimations.new(zoneIndex, newHumanoid(), missingMap, makeFakeRuntime())
	local missingOk = missingController:playOneShot("wake", function() end)
	local sawMissing = false
	for _, message in missingController.logs do
		if string.find(message, "no id for role wake", 1, true) then
			sawMissing = true
		end
	end
	check(prefix .. "a missing wake clip id in the clip map is a logged error", missingOk == false and sawMissing)

	-- 8. Wake sound: one sound per wake, not one per frame; re-arms after sleep.
	local wakeFires = {}
	local wakeWarnings = {}
	local wakeSound = Sound.new(wakeSoundSettings(), config.soundGroups, {
		warn = function(message: string)
			table.insert(wakeWarnings, message)
		end,
		fire = function(moment: string)
			table.insert(wakeFires, moment)
		end,
	})
	local function wakeFireCount(): number
		local total = 0
		for _, moment in wakeFires do
			if moment == "guardianWake" then
				total += 1
			end
		end
		return total
	end
	local firstWake = wakeSound:guardianWake(zoneIndex)
	for _ = 1, 59 do
		wakeSound:guardianWake(zoneIndex)
	end
	local afterFrames = wakeFireCount()
	check(
		prefix .. "guardian wake fires its sound once across 60 frames, not once per frame",
		firstWake == true and afterFrames == 1 and #wakeWarnings == 0,
		string.format("%d wake sound fire(s) after 60 calls", afterFrames)
	)
	wakeSound:guardianSleep(zoneIndex)
	wakeSound:guardianWake(zoneIndex)
	check(
		prefix .. "guardian wake sound fires again after the guardian sleeps",
		wakeFireCount() == 2 and #wakeWarnings == 0,
		string.format("%d wake sound fire(s) after sleep and next wake", wakeFireCount())
	)
end

print("Steal-and-run guardian wake-chain checks")

for zoneIndex = 1, config.zoneCount do
	runZoneChecks(zoneIndex)
end

print(string.format("PASS: %d wake-chain checks across %d zones", checks, config.zoneCount))
