--[[
	Sound — server bridge for the shared sound controller.

	What: owns one shared Sound controller using the server runtime. play()
	validates the moment against config.sounds and sends the moment to all
	clients; clients play locally through SoundService groups. guardianWake()
	latches per zone so a wake plays its sound once until guardianSleep().
	Reads: config (sounds, soundGroups), ReplicatedStorage.Shared.Sound.
	Calls: remote.FireAllClients only. No sound instances are created on the server.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundController = require(Shared:WaitForChild("Sound"))

local Sound = {}

local controller: any = nil

function Sound.init(remote: any)
	controller = SoundController.new(config.sounds, config.soundGroups, SoundController.serverRuntime(remote))
end

function Sound.play(moment: string): boolean
	if controller == nil then
		return false
	end
	return controller:play(moment)
end

function Sound.guardianWake(zoneIndex: number): boolean
	if controller == nil then
		return false
	end
	return controller:guardianWake(zoneIndex)
end

function Sound.guardianSleep(zoneIndex: number)
	if controller == nil then
		return
	end
	controller:guardianSleep(zoneIndex)
end

return Sound
