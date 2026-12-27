--[[
	Server entry point.

	What: the server owns every rule: plot claim and release, item pickup and
	deposit, hatch start, coins, income, rebirth, guardians and saving. The client
	reads attributes and fires six requests: ClaimPlot, ReleasePlot, DropItem,
	Rebirth, BuyUpgrade and SetSoundVolume. The server fires PlaySound to clients,
	ShowNotice to one client ("steal" on a successful pack pickup, "caught" on a
	guardian catch), FoundPacks to one client (the pack index list on load and
	when a pack is taken) and UnitsList to one client (units per variant on
	load, when a unit is added and when the client fires RequestUnits on opening
	the UNITS panel; both lists never go to other players). RequestUnits is
	rate-limited and only re-sends that player's own units.
	Reads: config (sessionLength, saveInterval, sounds); player characters and
	the eleven RemoteEvents under ReplicatedStorage.Remotes.
	Calls: World.build, Plots.init/claim/release/reserveOnLeave/teleportToPlot/
	getIndex/getOwner, Items.init/lose/drop, Guardians.init/wake/release,
	Economy.init/deposit/rebirth/buyUpgrade, Hatch.init/start/sync/clearPlot,
	PlayerData.load/refresh/applySpeed/save/saveAll/remove/setSoundSetting/
	releaseLock/releaseAll/processRetryQueue,
	Sound.init/play/guardianWake/guardianSleep. Hooks wire pickup to guardian
	wake and sound, deposit to economy, hatch start and sound, catch to item loss
	and sound. A plot's hatches and walking units are cleared when the player
	leaves or releases the plot, and re-synced from saved units on claim and
	respawn.
]]--

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local config = require(ReplicatedStorage:WaitForChild("Config"))
local PlayerData = require(script.PlayerData)
local World = require(script.World)
local Plots = require(script.Plots)
local Items = require(script.Items)
local Guardians = require(script.Guardians)
local Economy = require(script.Economy)
local Hatch = require(script.Hatch)
local VFX = require(script.VFX)
local Sound = require(script.Sound)

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage

local function newRemote(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = remotes
	return event
end

local claimPlot = newRemote("ClaimPlot")
local releasePlot = newRemote("ReleasePlot")
local dropItem = newRemote("DropItem")
local rebirth = newRemote("Rebirth")
local buyUpgrade = newRemote("BuyUpgrade")
local playSound = newRemote("PlaySound")
local setSoundVolume = newRemote("SetSoundVolume")
local showNotice = newRemote("ShowNotice")
local foundPacks = newRemote("FoundPacks")
local unitsList = newRemote("UnitsList")
local requestUnits = newRemote("RequestUnits")

-- Pack index: send the normalized found list to that player only.
PlayerData.setFoundListener(function(player: Player, list: { string })
	foundPacks:FireClient(player, list)
end)

-- Units panel: send units per variant to that player only (on load, when a unit
-- is added and when the panel opens).
PlayerData.setUnitsListener(function(player: Player, units: { [string]: number })
	unitsList:FireClient(player, units)
end)

-- The UNITS panel asks for a fresh list when it opens. Rate-limit per player so
-- a spammed request cannot flood the remote; no client data is trusted.
local lastUnitsRequest: { [Player]: number } = {}
requestUnits.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	local now = os.clock()
	if now - (lastUnitsRequest[player] or 0) < 0.2 then
		return
	end
	lastUnitsRequest[player] = now
	PlayerData.sendUnits(player)
end)

local world = World.build()
Plots.init(world)
Items.init(world)
Guardians.init(world)
Economy.init(world)
Hatch.init(world)
VFX.init(world)
Sound.init(playSound)

Items.hooks.onPickup = function(player: Player, zoneIndex: number)
	VFX.packTake(player, zoneIndex)
	Sound.play("packTake")
	showNotice:FireClient(player, "steal")
	Guardians.wake(zoneIndex, player)
	VFX.guardianWake(zoneIndex)
end

Items.hooks.onDeposit = function(player: Player, zoneIndex: number)
	Economy.deposit(player, zoneIndex)
	-- Deposit already checked that the player stands in their own plot; Hatch
	-- checks plot ownership again before it starts the timer.
	Hatch.start(player, zoneIndex, Plots.getIndex(player))
	VFX.deposit(player, zoneIndex)
	Sound.play("deposit")
	Guardians.release(zoneIndex, player)
end

Items.hooks.onLost = function(player: Player, zoneIndex: number, _reason: string)
	Guardians.release(zoneIndex, player)
end

Guardians.hooks.onCatch = function(player: Player, zoneIndex: number)
	VFX.caught(player, zoneIndex)
	Sound.play("caught")
	showNotice:FireClient(player, "caught")
	Items.lose(player, "caught")
end

Guardians.hooks.onWake = function(zoneIndex: number)
	Sound.guardianWake(zoneIndex)
end

Guardians.hooks.onSleep = function(zoneIndex: number)
	Sound.guardianSleep(zoneIndex)
end

local sessionEndsAt = os.clock() + config.sessionLength
local lastSaveAt = os.clock()

local function attachCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Connect(function()
		Items.lose(player, "died")
	end)
	task.defer(function()
		if player.Parent and character.Parent then
			Plots.teleportToPlot(player)
			PlayerData.applySpeed(player)
			-- A respawn never duplicates a rig: sync only adds a rig that is missing.
			Hatch.sync(player)
		end
	end)
end

local function setupPlayer(player: Player)
	PlayerData.load(player)
	if not player.Parent then
		PlayerData.releaseLock(player)
		PlayerData.remove(player)
		return
	end
	Plots.claim(player)
	Hatch.sync(player)
	player:SetAttribute("SessionLeft", math.ceil(sessionEndsAt - os.clock()))
	player.CharacterRemoving:Connect(function()
		Items.lose(player, "character removed")
	end)
	player.CharacterAdded:Connect(function(character: Model)
		attachCharacter(player, character)
	end)
	if player.Character then
		attachCharacter(player, player.Character)
	end
	PlayerData.refresh(player)
	PlayerData.applySpeed(player)
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(setupPlayer, player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	local plotIndex = Plots.getIndex(player)
	if plotIndex then
		Hatch.clearPlot(plotIndex)
	end
	Items.lose(player, "left")
	PlayerData.save(player)
	PlayerData.releaseLock(player)
	Plots.reserveOnLeave(player)
	lastUnitsRequest[player] = nil
	PlayerData.remove(player)
end)

claimPlot.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	if Plots.claim(player) then
		Hatch.sync(player)
		Plots.teleportToPlot(player)
	end
end)

releasePlot.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	local plotIndex = Plots.getIndex(player)
	if Plots.release(player) and plotIndex then
		Hatch.clearPlot(plotIndex)
	end
end)

dropItem.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	Items.drop(player)
end)

rebirth.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	if Economy.rebirth(player) then
		VFX.rebirth(player)
		Sound.play("rebirth")
	end
end)

buyUpgrade.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	if Economy.buyUpgrade(player) then
		Sound.play("upgrade")
	end
end)

-- Player sound setting: validate the key and value in PlayerData, which clamps
-- to config.soundMin..soundMax and updates the SoundEffects/Rewards/Music attribute.
setSoundVolume.OnServerEvent:Connect(function(player: Player, key: string, value: number)
	if not PlayerData.get(player) then
		return
	end
	PlayerData.setSoundSetting(player, key, value)
end)

task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
		PlayerData.processRetryQueue()
		local left = math.max(0, math.ceil(sessionEndsAt - now))
		for _, player in Players:GetPlayers() do
			if PlayerData.get(player) then
				player:SetAttribute("SessionLeft", left)
			end
		end
		if now >= sessionEndsAt then
			sessionEndsAt = now + config.sessionLength
			PlayerData.saveAll()
			lastSaveAt = os.clock()
		elseif now - lastSaveAt >= config.saveInterval then
			lastSaveAt = now
			for _, player in Players:GetPlayers() do
				if PlayerData.get(player) then
					task.spawn(PlayerData.save, player)
				end
			end
		end
	end
end)

game:BindToClose(function()
	if RunService:IsStudio() then
		for _, player in Players:GetPlayers() do
			task.spawn(PlayerData.save, player)
		end
		task.wait(1)
		PlayerData.releaseAll()
		return
	end
	PlayerData.saveAll()
	PlayerData.releaseAll()
end)
