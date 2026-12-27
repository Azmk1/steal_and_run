--[[
	Sound — one controller for every game sound moment.

	What: creates the three SoundService groups (Effects, Rewards, Music) from
	config.soundGroups, prepares and plays one Sound per moment from
	config.sounds, and logs once if an id is empty or an asset fails to load.
	It never errors and never blocks gameplay. On the server, play() only tells
	clients which moment happened; on the client, play() makes the sound locally.
	Guardian wake uses a per-zone latch so repeated wake calls play once until
	the guardian sleeps.
	Reads: sound settings and group volumes passed to Sound.new.
	Calls: runtime.ensureGroup/newSound/prepare/play/setGroupVolume/destroy, or
	runtime.fire on the server. Runtime functions are safely wrapped in pcall.
]]--

local Sound = {}

Sound.MOMENTS = { "packTake", "guardianWake", "caught", "deposit", "rebirth", "upgrade", "music" }
Sound.GROUPS = { effects = "Effects", rewards = "Rewards", music = "Music" }

function Sound.robloxRuntime()
	local SoundService = game:GetService("SoundService")
	local ContentProvider = game:GetService("ContentProvider")

	return {
		warn = function(message: string)
			warn(message)
		end,
		ensureGroup = function(objectName: string, volume: number)
			local ok, result = pcall(function()
				local existing = SoundService:FindFirstChild(objectName)
				local group
				if existing ~= nil and existing:IsA("SoundGroup") then
					group = existing
				else
					group = Instance.new("SoundGroup")
					group.Name = objectName
					group.Parent = SoundService
				end
				group.Volume = volume
				return group
			end)
			if ok then
				return result
			end
			return nil, tostring(result)
		end,
		newSound = function(slot: any, group: any, label: string)
			local ok, result = pcall(function()
				local sound = Instance.new("Sound")
				sound.Name = label
				sound.SoundId = slot.id
				sound.Volume = slot.volume
				sound.PlaybackSpeed = slot.playbackSpeed
				sound.Looped = slot.looped == true
				sound.SoundGroup = group
				sound.Parent = SoundService
				return sound
			end)
			if ok then
				return result
			end
			return nil, tostring(result)
		end,
		prepare = function(sound: any)
			local ok, err = pcall(function()
				ContentProvider:PreloadAsync({ sound })
			end)
			if not ok then
				return false, tostring(err)
			end
			if sound.IsLoaded ~= true then
				return false, "sound asset did not load"
			end
			return true, nil
		end,
		play = function(sound: any)
			local ok, err = pcall(function()
				sound:Play()
			end)
			if not ok then
				return false, tostring(err)
			end
			return true, nil
		end,
		setGroupVolume = function(objectName: string, volume: number)
			local ok, err = pcall(function()
				local group = SoundService:FindFirstChild(objectName)
				if group ~= nil and group:IsA("SoundGroup") then
					group.Volume = volume
				end
			end)
			if not ok then
				return false, tostring(err)
			end
			return true, nil
		end,
		destroy = function(sound: any)
			pcall(function()
				sound:Destroy()
			end)
		end,
	}
end

function Sound.serverRuntime(remote: any)
	return {
		warn = function(message: string)
			warn(message)
		end,
		fire = function(moment: string)
			remote:FireAllClients(moment)
		end,
	}
end

function Sound.new(settings: any, groupSettings: any, runtime: any?)
	local self = setmetatable({
		settings = if type(settings) == "table" then settings else {},
		groupSettings = if type(groupSettings) == "table" then groupSettings else {},
		runtime = runtime or Sound.robloxRuntime(),
		groups = {},
		sounds = {},
		failed = {},
		logged = {},
		logs = {},
		wakeZones = {},
	}, { __index = Sound })

	self.playback = type(self.runtime.ensureGroup) == "function"
	if self.playback then
		self:initGroups()
	end
	return self
end

function Sound:logOnce(key: string, message: string)
	if self.logged[key] then
		return
	end
	self.logged[key] = true
	local text = "[Sound] " .. message
	table.insert(self.logs, text)
	pcall(self.runtime.warn, text)
end

function Sound:initGroups()
	for key, objectName in Sound.GROUPS do
		local groupConfig = self.groupSettings[key]
		local volume = if type(groupConfig) == "table" then groupConfig.volume else nil
		if type(volume) ~= "number" or volume ~= volume then
			volume = 0
			self:logOnce("group-config:" .. key, "sound group " .. key .. " has no volume in config; using 0")
		end
		local ok, groupOrErr, err = pcall(self.runtime.ensureGroup, objectName, volume)
		if not ok or groupOrErr == nil then
			local reason = if ok then tostring(err) else tostring(groupOrErr)
			self:logOnce("group:" .. key, "could not create SoundGroup " .. objectName .. ": " .. reason)
		else
			self.groups[key] = groupOrErr
		end
	end
end

function Sound:setGroupVolume(groupKey: string, volume: number): boolean
	local objectName = Sound.GROUPS[groupKey]
	if objectName == nil or type(volume) ~= "number" or volume ~= volume then
		return false
	end
	local lowered = math.clamp(volume, 0, 1)
	if not self.playback or type(self.runtime.setGroupVolume) ~= "function" then
		return false
	end
	local ok, result = pcall(self.runtime.setGroupVolume, objectName, lowered)
	if not ok or result == false then
		self:logOnce("group-volume:" .. groupKey, "could not set SoundGroup " .. objectName .. " volume")
		return false
	end
	return true
end

function Sound:play(moment: string): boolean
	local slot = self.settings[moment]
	if type(slot) ~= "table" then
		self:logOnce("slot:" .. tostring(moment), "no sound slot for " .. tostring(moment))
		return false
	end
	local id = slot.id
	if type(id) ~= "string" or id == "" then
		self:logOnce("empty:" .. moment, "no asset id for " .. moment .. "; playing nothing")
		return false
	end
	if self.failed[moment] then
		return false
	end

	-- Server bridge: only tell clients which moment happened.
	if not self.playback then
		if type(self.runtime.fire) ~= "function" then
			self.failed[moment] = true
			self:logOnce("fire:" .. moment, "sound runtime cannot play " .. moment)
			return false
		end
		local ok, err = pcall(self.runtime.fire, moment)
		if not ok then
			self.failed[moment] = true
			self:logOnce("fire:" .. moment, "could not send " .. moment .. ": " .. tostring(err))
			return false
		end
		return true
	end

	local group = self.groups[slot.group]
	if group == nil then
		self.failed[moment] = true
		self:logOnce("group:" .. moment, "no sound group for " .. moment .. "; playing nothing")
		return false
	end

	local sound = self.sounds[moment]
	if sound == nil then
		local okNew, newSoundOrErr = pcall(self.runtime.newSound, slot, group, moment)
		if not okNew or newSoundOrErr == nil then
			self.failed[moment] = true
			self:logOnce("load:" .. moment, "asset failed to load for " .. moment .. "; playing nothing (" .. tostring(newSoundOrErr) .. ")")
			return false
		end
		sound = newSoundOrErr
		local okPrep, loadedOrErr, prepErr = pcall(self.runtime.prepare, sound)
		if not okPrep or loadedOrErr ~= true then
			local reason = if okPrep then tostring(prepErr) else tostring(loadedOrErr)
			self.failed[moment] = true
			self:logOnce("load:" .. moment, "asset failed to load for " .. moment .. "; playing nothing (" .. reason .. ")")
			if type(self.runtime.destroy) == "function" then
				pcall(self.runtime.destroy, sound)
			end
			return false
		end
		self.sounds[moment] = sound
	end

	local okPlay, playedOrErr, playErr = pcall(self.runtime.play, sound)
	if not okPlay or playedOrErr ~= true then
		local reason = if okPlay then tostring(playErr) else tostring(playedOrErr)
		self.failed[moment] = true
		self:logOnce("play:" .. moment, "could not play " .. moment .. "; carrying on (" .. reason .. ")")
		return false
	end
	return true
end

function Sound:guardianWake(zoneIndex: number): boolean
	local key = tostring(zoneIndex)
	if self.wakeZones[key] then
		return false
	end
	self.wakeZones[key] = true
	self:play("guardianWake")
	return true
end

function Sound:guardianSleep(zoneIndex: number)
	self.wakeZones[tostring(zoneIndex)] = nil
end

return Sound
