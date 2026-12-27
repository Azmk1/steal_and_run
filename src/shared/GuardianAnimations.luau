--[[
	GuardianAnimations — clip-map animation controller for every R15 guardian zone.

	What: one module drives all zone guardians. Zone index is a parameter on
	new. It reads each track from the clip map (one clip id per role), loads it on
	the Humanoid's Animator, checks IsPlaying after Play, holds a one-shot (wake,
	strike) until track.Stopped or its length plus 0.1 s timeout, and stops an old
	loop with the same 0.1 s fade before starting the next loop. No Roblox APIs at
	top level, so tests/wake.spec.luau runs the same wake chain in Lune with a fake
	runtime. The Roblox adapter is created only when `new` gets no runtime.
	Reads: humanoid, clip map (role -> AnimationId) and optional runtime adapter.
	Calls: runtime.findAnimator/createAnimator/newAnimation/load/setPriority/
	setLooped/play/stop/isPlaying/length/onStopped/disconnect/now/warn.
]]

local GuardianAnimations = {}

GuardianAnimations.FADE_TIME = 0.1
GuardianAnimations.TIMEOUT_PAD = 0.1

-- Mirror of docs/guardian_clips.json metadata. Priority 1 = Idle, 2 = Movement, 3 = Action.
GuardianAnimations.CLIPS = {
	idle = { priority = 1, loop = true, length = 2.0 },
	wake = { priority = 2, loop = false, length = 0.5 },
	chase = { priority = 2, loop = true, length = 0.6 },
	strike = { priority = 3, loop = false, length = 0.75 },
	carry = { priority = 2, loop = true, length = 0.8 },
	run = { priority = 2, loop = true, length = 0.6 },
	celebrate = { priority = 3, loop = false, length = 1.4 },
}

GuardianAnimations.ROLE_ORDER = { "idle", "wake", "chase", "strike", "carry", "run", "celebrate" }

local PRIORITY_BY_NUMBER = nil

local function priorityFor(priority: number)
	if PRIORITY_BY_NUMBER == nil then
		PRIORITY_BY_NUMBER = {
			[1] = Enum.AnimationPriority.Idle,
			[2] = Enum.AnimationPriority.Movement,
			[3] = Enum.AnimationPriority.Action,
		}
	end
	return PRIORITY_BY_NUMBER[priority] or Enum.AnimationPriority.Idle
end

-- Roblox adapter: the only part that touches Instance, Enum, os.clock and warn.
function GuardianAnimations.robloxRuntime()
	return {
		findAnimator = function(humanoid)
			return humanoid:FindFirstChildOfClass("Animator")
		end,
		createAnimator = function(humanoid)
			local animator = Instance.new("Animator")
			animator.Parent = humanoid
			return animator
		end,
		newAnimation = function(clipId: string)
			local animation = Instance.new("Animation")
			animation.AnimationId = clipId
			return animation
		end,
		load = function(animator, animation)
			return animator:LoadAnimation(animation)
		end,
		setPriority = function(track, priority: number)
			track.Priority = priorityFor(priority)
		end,
		setLooped = function(track, looped: boolean)
			track.Looped = looped
		end,
		play = function(track, fadeTime: number)
			track:Play(fadeTime)
		end,
		stop = function(track, fadeTime: number)
			track:Stop(fadeTime)
		end,
		isPlaying = function(track): boolean
			return track.IsPlaying == true
		end,
		length = function(track): number
			return track.Length
		end,
		onStopped = function(track, callback)
			return track.Stopped:Connect(callback)
		end,
		disconnect = function(connection)
			if connection ~= nil then
				connection:Disconnect()
			end
		end,
		now = function(): number
			return os.clock()
		end,
		warn = function(message: string)
			warn(message)
		end,
	}
end

function GuardianAnimations.new(zoneIndex: number, humanoid, clipMap, runtime)
	assert(type(zoneIndex) == "number" and zoneIndex >= 1, "zoneIndex must be a positive number")
	local self = setmetatable({
		zoneIndex = zoneIndex,
		humanoid = humanoid,
		clipMap = clipMap,
		runtime = runtime or GuardianAnimations.robloxRuntime(),
		animator = nil,
		tracks = {},
		activeLoop = nil,
		oneShot = nil,
		logs = {},
	}, { __index = GuardianAnimations })
	return self
end

function GuardianAnimations:log(message: string)
	table.insert(self.logs, message)
	self.runtime.warn(string.format("[GuardianAnimations zone %d] %s", self.zoneIndex, message))
end

-- Read the track from the clip map by role. The Animator always sits under the Humanoid.
function GuardianAnimations:getTrack(role: string)
	local clip = GuardianAnimations.CLIPS[role]
	if clip == nil then
		self:log("unknown clip role " .. tostring(role))
		return nil
	end
	local clipId = self.clipMap[role]
	if type(clipId) ~= "string" or clipId == "" then
		self:log("clip map has no id for role " .. role)
		return nil
	end
	if self.tracks[role] ~= nil then
		return self.tracks[role]
	end
	local animator = self.runtime.findAnimator(self.humanoid)
	if animator == nil then
		animator = self.runtime.createAnimator(self.humanoid)
	end
	if animator == nil then
		self:log("could not create Animator under Humanoid for role " .. role)
		return nil
	end
	local animation = self.runtime.newAnimation(clipId)
	local ok, track = pcall(self.runtime.load, animator, animation)
	if not ok or track == nil then
		self:log("LoadAnimation failed for role " .. role .. ": " .. tostring(track))
		return nil
	end
	self.runtime.setPriority(track, clip.priority)
	self.runtime.setLooped(track, clip.loop)
	self.animator = animator
	self.tracks[role] = track
	return track
end

-- Start a looping clip. Stop the old loop with the same fade before playing the new one.
function GuardianAnimations:startLoop(role: string): boolean
	local clip = GuardianAnimations.CLIPS[role]
	if clip == nil or not clip.loop then
		self:log("startLoop called with non-loop role " .. tostring(role))
		return false
	end
	if self.oneShot ~= nil then
		self:log("cannot start loop " .. role .. " while one-shot " .. self.oneShot.role .. " is active")
		return false
	end
	local track = self:getTrack(role)
	if track == nil then
		return false
	end
	if self.activeLoop == role and self.runtime.isPlaying(track) then
		return true
	end
	if self.activeLoop ~= nil then
		local oldTrack = self.tracks[self.activeLoop]
		if oldTrack ~= nil then
			self.runtime.stop(oldTrack, GuardianAnimations.FADE_TIME)
		end
	end
	local ok, playError = pcall(self.runtime.play, track, GuardianAnimations.FADE_TIME)
	if not ok or not self.runtime.isPlaying(track) then
		self:log("loop " .. role .. " did not start playing: " .. tostring(playError))
		self.activeLoop = nil
		return false
	end
	self.activeLoop = role
	return true
end

-- Finish the active one-shot exactly once and clear it before the callback runs.
function GuardianAnimations:finishOneShot(role: string)
	local entry = self.oneShot
	if entry == nil or entry.role ~= role or entry.finished then
		return
	end
	entry.finished = true
	if entry.connection ~= nil then
		self.runtime.disconnect(entry.connection)
		entry.connection = nil
	end
	self.oneShot = nil
	if entry.onDone ~= nil then
		entry.onDone(entry.started)
	end
end

-- Start a one-shot clip and hold its state until Stopped or the length + 0.1 s timeout.
function GuardianAnimations:playOneShot(role: string, onDone): boolean
	local clip = GuardianAnimations.CLIPS[role]
	if clip == nil or clip.loop then
		self:log("playOneShot called with non-one-shot role " .. tostring(role))
		return false
	end
	if self.oneShot ~= nil then
		self:log("one-shot " .. self.oneShot.role .. " is still active; cannot start " .. role)
		return false
	end
	local track = self:getTrack(role)
	if track == nil then
		return false
	end
	-- Movement one-shots (wake) take over from the old loop. Action one-shots
	-- (strike) keep the chase loop running underneath them.
	if clip.priority <= 2 and self.activeLoop ~= nil then
		local oldTrack = self.tracks[self.activeLoop]
		if oldTrack ~= nil then
			self.runtime.stop(oldTrack, GuardianAnimations.FADE_TIME)
		end
		self.activeLoop = nil
	end
	local played, playError = pcall(self.runtime.play, track, GuardianAnimations.FADE_TIME)
	local started = played and self.runtime.isPlaying(track) == true
	if not played then
		self:log("one-shot " .. role .. " Play threw: " .. tostring(playError))
	elseif not started then
		self:log("one-shot " .. role .. " did not start playing")
	end
	local length = clip.length
	local okLength, trackLength = pcall(self.runtime.length, track)
	if okLength and type(trackLength) == "number" and trackLength > 0 then
		length = trackLength
	end
	local entry = {
		role = role,
		track = track,
		started = started,
		startedAt = self.runtime.now(),
		length = length,
		timeoutAt = self.runtime.now() + length + GuardianAnimations.TIMEOUT_PAD,
		onDone = onDone,
		connection = nil,
		finished = false,
	}
	if started then
		local okConnect, connection = pcall(self.runtime.onStopped, track, function()
			self:finishOneShot(role)
		end)
		if okConnect then
			entry.connection = connection
		else
			self:log("could not connect Stopped for " .. role .. ": " .. tostring(connection))
		end
	end
	self.oneShot = entry
	return started
end

-- Call once per Heartbeat. Ends a stuck one-shot after its timeout so the state cannot hang.
function GuardianAnimations:update()
	local entry = self.oneShot
	if entry == nil or entry.finished then
		return
	end
	if self.runtime.now() >= entry.timeoutAt then
		self:log("one-shot " .. entry.role .. " timed out without Stopped; ending it")
		self:finishOneShot(entry.role)
	end
end

function GuardianAnimations:isOneShotActive(role: string?): boolean
	if self.oneShot == nil then
		return false
	end
	return role == nil or self.oneShot.role == role
end

return GuardianAnimations
