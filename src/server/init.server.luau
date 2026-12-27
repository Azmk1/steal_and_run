--[[
	Server entry point.

	What: the server owns every rule: plot claim and release, item pickup and
	deposit, coins, income, rebirth, guardians and saving. The client reads
	attributes and fires five requests: ClaimPlot, ReleasePlot, DropItem,
	Rebirth and BuyUpgrade.
	Reads: config (sessionLength, saveInterval); player characters and the five
	RemoteEvents under ReplicatedStorage.Remotes.
	Calls: World.build, Plots.init/claim/release/reserveOnLeave/teleportToPlot,
	Items.init/lose/drop, Guardians.init/wake/release, Economy.init/deposit/
	rebirth/buyUpgrade, PlayerData.load/refresh/applySpeed/save/saveAll/remove. Hooks wire
	pickup to guardian wake, deposit to economy, and catch to item loss.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local config = require(ReplicatedStorage:WaitForChild("Config"))
local PlayerData = require(script.Parent.PlayerData)
local World = require(script.Parent.World)
local Plots = require(script.Parent.Plots)
local Items = require(script.Parent.Items)
local Guardians = require(script.Parent.Guardians)
local Economy = require(script.Parent.Economy)
local VFX = require(script.Parent.VFX)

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

local world = World.build()
Plots.init(world)
Items.init(world)
Guardians.init(world)
Economy.init()
VFX.init(world)

Items.hooks.onPickup = function(player: Player, zoneIndex: number)
	VFX.packTake(player, zoneIndex)
	Guardians.wake(zoneIndex, player)
	VFX.guardianWake(zoneIndex)
end

Items.hooks.onDeposit = function(player: Player, zoneIndex: number)
	Economy.deposit(player, zoneIndex)
	VFX.deposit(player, zoneIndex)
	Guardians.release(zoneIndex, player)
end

Items.hooks.onLost = function(player: Player, zoneIndex: number, _reason: string)
	Guardians.release(zoneIndex, player)
end

Guardians.hooks.onCatch = function(player: Player, zoneIndex: number)
	VFX.caught(player, zoneIndex)
	Items.lose(player, "caught")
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
		end
	end)
end

local function setupPlayer(player: Player)
	PlayerData.load(player)
	if not player.Parent then
		PlayerData.remove(player)
		return
	end
	Plots.claim(player)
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
	Items.lose(player, "left")
	PlayerData.save(player)
	Plots.reserveOnLeave(player)
	PlayerData.remove(player)
end)

claimPlot.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	if Plots.claim(player) then
		Plots.teleportToPlot(player)
	end
end)

releasePlot.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	Plots.release(player)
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
	end
end)

buyUpgrade.OnServerEvent:Connect(function(player: Player)
	if not PlayerData.get(player) then
		return
	end
	Economy.buyUpgrade(player)
end)

task.spawn(function()
	while true do
		task.wait(1)
		local now = os.clock()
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
		return
	end
	PlayerData.saveAll()
end)
