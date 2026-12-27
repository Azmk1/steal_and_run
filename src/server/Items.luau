--[[
	Items — one free item per zone nest: pickup, carry, drop and deposit.

	What: the server checks range, state, health and plot ownership. One item
	per player. Drop, catch, death or leaving returns it to its zone. Deposit
	works only inside the carrier's own plot. No PvP: zone items are the only
	pickups; deposited items are counts in data.
	Reads: config (itemName, itemSize, itemRespawnTime, pickupDistance,
	pickupSlack, carryHeight, itemGhostTransparency, allowPvp, zone values);
	World zones; PlayerData state and root part; player attributes.
	Calls: PlayerData.get, PlayerData.getRoot, PlayerData.refresh,
	PlayerData.applySpeed, Plots.getIndex, Plots.plotIndexAtPosition; calls
	hooks.onPickup, hooks.onDeposit and hooks.onLost set by init.server.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local PlayerData = require(script.Parent.PlayerData)
local Plots = require(script.Parent.Plots)

local Items = {}

export type Hooks = {
	onPickup: ((Player, number) -> ())?,
	onDeposit: ((Player, number) -> ())?,
	onLost: ((Player, number, string) -> ())?,
}

type Item = {
	zoneIndex: number,
	part: Part,
	prompt: ProximityPrompt,
	available: boolean,
	carriedBy: Player?,
	respawnAt: number?,
}

local ITEM_COLORS = {
	Color3.fromRGB(255, 208, 64),
	Color3.fromRGB(255, 168, 96),
	Color3.fromRGB(120, 220, 255),
}

local hooks: Hooks = { onPickup = nil, onDeposit = nil, onLost = nil }
Items.hooks = hooks

local items: { [number]: Item } = {}
local restPositions: { [number]: Vector3 } = {}

local function returnItem(item: Item, now: number)
	item.carriedBy = nil
	item.available = false
	item.respawnAt = now + config.itemRespawnTime
	item.prompt.Enabled = false
	item.part.Transparency = config.itemGhostTransparency
	item.part.CFrame = CFrame.new(restPositions[item.zoneIndex])
end

function Items.tryPickup(player: Player, zoneIndex: number): boolean
	local state = PlayerData.get(player)
	if not state or state.carryingZone ~= nil then
		return false
	end
	if config.allowPvp ~= false then
		return false
	end
	if not Plots.getIndex(player) then
		return false
	end
	local item = items[zoneIndex]
	if not item or not item.available or item.carriedBy ~= nil then
		return false
	end
	local humanoid = PlayerData.getHumanoid(player)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local root = PlayerData.getRoot(player)
	if not root then
		return false
	end
	if (root.Position - item.part.Position).Magnitude > config.pickupDistance + config.pickupSlack then
		return false
	end

	state.carryingZone = zoneIndex
	item.available = false
	item.carriedBy = player
	item.respawnAt = nil
	item.prompt.Enabled = false
	item.part.Transparency = 0
	item.part.CFrame = CFrame.new(root.Position + Vector3.new(0, config.carryHeight, 0))
	PlayerData.refresh(player)
	PlayerData.applySpeed(player)
	if hooks.onPickup then
		hooks.onPickup(player, zoneIndex)
	end
	return true
end

function Items.drop(player: Player): boolean
	local state = PlayerData.get(player)
	if not state or state.carryingZone == nil then
		return false
	end
	Items.lose(player, "drop")
	return true
end

function Items.lose(player: Player, reason: string)
	local state = PlayerData.get(player)
	if not state or state.carryingZone == nil then
		return
	end
	local zoneIndex = state.carryingZone
	state.carryingZone = nil
	local item = items[zoneIndex]
	if item and item.carriedBy == player then
		returnItem(item, os.clock())
	end
	PlayerData.refresh(player)
	PlayerData.applySpeed(player)
	if hooks.onLost then
		hooks.onLost(player, zoneIndex, reason)
	end
end

function Items.deposit(player: Player): boolean
	local state = PlayerData.get(player)
	if not state or state.carryingZone == nil then
		return false
	end
	local root = PlayerData.getRoot(player)
	if not root then
		return false
	end
	local plotIndex = Plots.getIndex(player)
	if not plotIndex or plotIndex ~= Plots.plotIndexAtPosition(root.Position) then
		return false
	end
	local zoneIndex = state.carryingZone
	state.carryingZone = nil
	local item = items[zoneIndex]
	if item and item.carriedBy == player then
		returnItem(item, os.clock())
	end
	PlayerData.refresh(player)
	PlayerData.applySpeed(player)
	if hooks.onDeposit then
		hooks.onDeposit(player, zoneIndex)
	end
	return true
end

function Items.init(world)
	local folder = Instance.new("Folder")
	folder.Name = "Items"
	folder.Parent = world.folder

	for zoneIndex, zoneData in world.zones do
		local part = Instance.new("Part")
		part.Name = "Item" .. zoneIndex
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(config.itemSize, config.itemSize, config.itemSize)
		part.Color = ITEM_COLORS[(zoneIndex - 1) % #ITEM_COLORS + 1]
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = CFrame.new(zoneData.nestPosition)
		part.Parent = folder

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TakeItem"
		prompt.ActionText = "Take " .. config.itemName
		prompt.ObjectText = zoneData.name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = config.pickupDistance
		prompt.RequiresLineOfSight = false
		prompt.Parent = part

		restPositions[zoneIndex] = zoneData.nestPosition
		items[zoneIndex] = {
			zoneIndex = zoneIndex,
			part = part,
			prompt = prompt,
			available = true,
			carriedBy = nil,
			respawnAt = nil,
		}

		prompt.Triggered:Connect(function(player: Player)
			local item = items[zoneIndex]
			if not item or not item.available or item.carriedBy ~= nil then
				return
			end
			local root = PlayerData.getRoot(player)
			if not root or (root.Position - item.part.Position).Magnitude > config.pickupDistance + config.pickupSlack then
				return
			end
			Items.tryPickup(player, zoneIndex)
		end)
	end

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, item in items do
			if item.carriedBy ~= nil then
				local root = PlayerData.getRoot(item.carriedBy)
				if root then
					item.part.CFrame = CFrame.new(root.Position + Vector3.new(0, config.carryHeight, 0))
				end
			elseif not item.available then
				local respawnAt = item.respawnAt
				if respawnAt and now >= respawnAt then
					item.respawnAt = nil
					item.available = true
					item.prompt.Enabled = true
					item.part.Transparency = 0
					item.part.CFrame = CFrame.new(restPositions[item.zoneIndex])
				end
			end
		end

		-- Deposit check runs before the guardian loop in the same frame.
		for _, player in Players:GetPlayers() do
			local state = PlayerData.get(player)
			if state and state.carryingZone ~= nil then
				local root = PlayerData.getRoot(player)
				if root then
					local plotIndex = Plots.getIndex(player)
					if plotIndex and plotIndex == Plots.plotIndexAtPosition(root.Position) then
						Items.deposit(player)
					end
				end
			end
		end
	end)
end

return Items
