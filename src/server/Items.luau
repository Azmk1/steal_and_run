--[[
	Items — one free pack per zone nest: pickup, carry, drop and deposit.

	What: the server checks range, state, health and plot ownership. One pack
	per player. Drop, catch, death or leaving returns it to its zone. Deposit
	works only inside the carrier's own plot. Packs are box-part models built
	from WorldPlan; no meshes or asset textures. No PvP: zone packs are the only
	pickups; deposited packs are counts in data.
	Reads: config (itemName, itemSize, itemRespawnTime, pickupDistance,
	pickupSlack, carryHeight, itemGhostTransparency, allowPvp, zone values);
	World zones; WorldPlan pack template; PlayerData state and root part;
	player attributes.
	Calls: PlayerData.get, PlayerData.getRoot, PlayerData.refresh,
	PlayerData.applySpeed, PlayerData.markFound (marks the pack index entry at
	pickup), Plots.getIndex, Plots.plotIndexAtPosition; calls hooks.onPickup,
	hooks.onDeposit and hooks.onLost set by init.server.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local WorldPlan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldPlan"))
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
	model: Model,
	root: Part,
	parts: { BasePart },
	prompt: ProximityPrompt,
	available: boolean,
	carriedBy: Player?,
	respawnAt: number?,
}

local hooks: Hooks = { onPickup = nil, onDeposit = nil, onLost = nil }
Items.hooks = hooks

local items: { [number]: Item } = {}
local restPositions: { [number]: Vector3 } = {}

local function setTransparency(item: Item, transparency: number)
	for _, part in item.parts do
		part.Transparency = transparency
	end
end

local function returnItem(item: Item, now: number)
	item.carriedBy = nil
	item.available = false
	item.respawnAt = now + config.itemRespawnTime
	item.prompt.Enabled = false
	setTransparency(item, config.itemGhostTransparency)
	item.model:PivotTo(CFrame.new(restPositions[item.zoneIndex]))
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
	if (root.Position - item.root.Position).Magnitude > config.pickupDistance + config.pickupSlack then
		return false
	end

	state.carryingZone = zoneIndex
	-- Pack index: mark this take in the player's found list once. This sends only
	-- the found list to that player (through PlayerData's found listener).
	PlayerData.markFound(player, zoneIndex)
	item.available = false
	item.carriedBy = player
	item.respawnAt = nil
	item.prompt.Enabled = false
	setTransparency(item, 0)
	item.model:PivotTo(CFrame.new(root.Position + Vector3.new(0, config.carryHeight, 0)))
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
		local template = WorldPlan.packTemplate(config, zoneIndex)
		local restPosition = zoneData.nestPosition
		local model = Instance.new("Model")
		model.Name = "Pack" .. zoneIndex
		model.Parent = folder

		local parts: { BasePart } = {}
		local rootPart: Part? = nil
		for _, spec in template.parts do
			local part = Instance.new("Part")
			part.Name = spec.name
			part.Shape = Enum.PartType.Block
			part.Size = Vector3.new(spec.size.x, spec.size.y, spec.size.z)
			part.Color = Color3.fromRGB(spec.color.r, spec.color.g, spec.color.b)
			part.Material = if spec.material == "Neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.CFrame = CFrame.new(restPosition + Vector3.new(spec.offset.x, spec.offset.y, spec.offset.z))
			part.Parent = model
			table.insert(parts, part)
			if spec.name == "Body" then
				rootPart = part
			end
		end
		assert(rootPart ~= nil, "pack needs a Body part")
		local root = rootPart :: Part
		model.PrimaryPart = root

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TakeItem"
		prompt.ActionText = WorldPlan.promptAction(config)
		prompt.ObjectText = zoneData.name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = config.pickupDistance
		prompt.RequiresLineOfSight = false
		prompt.Parent = root

		restPositions[zoneIndex] = restPosition
		items[zoneIndex] = {
			zoneIndex = zoneIndex,
			model = model,
			root = root,
			parts = parts,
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
			local playerRoot = PlayerData.getRoot(player)
			if not playerRoot or (playerRoot.Position - item.root.Position).Magnitude > config.pickupDistance + config.pickupSlack then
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
					item.model:PivotTo(CFrame.new(root.Position + Vector3.new(0, config.carryHeight, 0)))
				end
			elseif not item.available then
				local respawnAt = item.respawnAt
				if respawnAt and now >= respawnAt then
					item.respawnAt = nil
					item.available = true
					item.prompt.Enabled = true
					setTransparency(item, 0)
					item.model:PivotTo(CFrame.new(restPositions[item.zoneIndex]))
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
