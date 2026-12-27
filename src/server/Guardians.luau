--[[
	Guardians — one or more guardians per zone, asleep at home.

	What: taking a zone's pack wakes its guardians after wakeTime. A guardian
	chases the carrier at guardianSpeed, never crosses the safe line, and catches
	when the carrier is within guardianCatchDistance. On delivery or loss it
	walks home and sleeps. Each guardian is a box-part model built from
	WorldPlan with a readable face and a base ring on the floor.
	Reads: config (wakeTime, guardianSpeed, guardianCatchDistance, guardianSize,
	guardianReturnDistance, guardianSafeLineZ, laneWidth, guardianHomeOffset);
	World guardian homes; WorldPlan guardian template and state colours;
	PlayerData state and root part; player attribute CarryingZone.
	Calls: PlayerData.get, PlayerData.getRoot; calls Items.lose through hooks.onCatch.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local WorldPlan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldPlan"))
local PlayerData = require(script.Parent.PlayerData)

local Guardians = {}

export type Hooks = {
	onCatch: ((Player, number) -> ())?,
}

type GuardianState = "asleep" | "waking" | "chasing" | "returning"

type Guardian = {
	zoneIndex: number,
	model: Model,
	root: Part,
	stateParts: { BasePart },
	home: Vector3,
	state: GuardianState,
	target: Player?,
	wakeAt: number,
}

local hooks: Hooks = { onCatch = nil }
Guardians.hooks = hooks

local zoneGuardians: { [number]: { Guardian } } = {}

local function setStateColor(guardian: Guardian, stateKey: string)
	local color = WorldPlan.GUARDIAN_STATES[stateKey].color
	local color3 = Color3.fromRGB(color.r, color.g, color.b)
	for _, part in guardian.stateParts do
		part.Color = color3
	end
end

local function goHome(guardian: Guardian)
	if guardian.state == "asleep" then
		return
	end
	guardian.state = "returning"
	guardian.target = nil
	setStateColor(guardian, "returning")
end

function Guardians.wake(zoneIndex: number, player: Player)
	local list = zoneGuardians[zoneIndex]
	if not list then
		return
	end
	local now = os.clock()
	for _, guardian in list do
		guardian.target = player
		guardian.state = "waking"
		guardian.wakeAt = now + config.wakeTime
		setStateColor(guardian, "awake")
	end
end

function Guardians.release(zoneIndex: number, player: Player)
	local list = zoneGuardians[zoneIndex]
	if not list then
		return
	end
	for _, guardian in list do
		if guardian.target == player and (guardian.state == "waking" or guardian.state == "chasing") then
			goHome(guardian)
		end
	end
end

local function step(guardian: Guardian, dt: number, now: number)
	if guardian.state == "asleep" then
		return
	end

	if guardian.state == "waking" then
		if now < guardian.wakeAt then
			return
		end
		guardian.state = "chasing"
	end

	if guardian.state == "chasing" then
		local target = guardian.target
		if target == nil then
			goHome(guardian)
			return
		end
		local state = PlayerData.get(target)
		if state == nil or state.carryingZone ~= guardian.zoneIndex then
			goHome(guardian)
			return
		end
		local root = PlayerData.getRoot(target)
		if root == nil then
			goHome(guardian)
			return
		end
		if root.Position.Z <= 0 then
			goHome(guardian)
			return
		end

		local position = guardian.root.Position
		local dx = root.Position.X - position.X
		local dz = root.Position.Z - position.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance <= config.guardianCatchDistance then
			local caught = target
			goHome(guardian)
			if hooks.onCatch then
				hooks.onCatch(caught, guardian.zoneIndex)
			end
			return
		end
		if distance > 0 then
			local move = math.min(distance, config.guardianSpeed * dt)
			local maxX = config.laneWidth / 2 - config.guardianSize / 2
			local newX = math.clamp(position.X + (dx / distance) * move, -maxX, maxX)
			local newZ = math.max(position.Z + (dz / distance) * move, config.guardianSafeLineZ)
			guardian.model:PivotTo(CFrame.new(newX, guardian.home.Y, newZ))
		end
		return
	end

	if guardian.state == "returning" then
		local position = guardian.root.Position
		local dx = guardian.home.X - position.X
		local dz = guardian.home.Z - position.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance <= config.guardianReturnDistance then
			guardian.model:PivotTo(CFrame.new(guardian.home))
			guardian.state = "asleep"
			guardian.target = nil
			setStateColor(guardian, "asleep")
			return
		end
		local move = math.min(distance, config.guardianSpeed * dt)
		local newX = position.X + (dx / distance) * move
		local newZ = position.Z + (dz / distance) * move
		guardian.model:PivotTo(CFrame.new(newX, guardian.home.Y, newZ))
	end
end

function Guardians.init(world)
	local folder = Instance.new("Folder")
	folder.Name = "Guardians"
	folder.Parent = world.folder

	local template = WorldPlan.guardianTemplate(config)
	local sleepColor = template.stateColors.asleep.color

	for zoneIndex, zoneData in world.zones do
		local list = {}
		for guardianIndex, home in zoneData.guardianHomes do
			local model = Instance.new("Model")
			model.Name = string.format("Guardian_%d_%d", zoneIndex, guardianIndex)
			model.Parent = folder

			local stateParts: { BasePart } = {}
			local rootPart: Part? = nil
			for _, spec in template.parts do
				local part = Instance.new("Part")
				part.Name = spec.name
				part.Shape = Enum.PartType.Block
				part.Size = Vector3.new(spec.size.x, spec.size.y, spec.size.z)
				local color = if spec.role == "state" then sleepColor else spec.color
				part.Color = Color3.fromRGB(color.r, color.g, color.b)
				part.Material = Enum.Material.SmoothPlastic
				part.Anchored = true
				part.CanCollide = false
				part.CanTouch = false
				part.CanQuery = false
				part.TopSurface = Enum.SurfaceType.Smooth
				part.BottomSurface = Enum.SurfaceType.Smooth
				part.CFrame = CFrame.new(home + Vector3.new(spec.offset.x, spec.offset.y, spec.offset.z))
				part.Parent = model
				if spec.role == "state" then
					table.insert(stateParts, part)
				end
				if spec.name == "Body" then
					rootPart = part
				end
			end
			assert(rootPart ~= nil, "guardian needs a Body part")
			local root = rootPart :: Part
			model.PrimaryPart = root

			table.insert(list, {
				zoneIndex = zoneIndex,
				model = model,
				root = root,
				stateParts = stateParts,
				home = home,
				state = "asleep",
				target = nil,
				wakeAt = 0,
			})
		end
		zoneGuardians[zoneIndex] = list
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		for _, zoneGuardianList in zoneGuardians do
			for _, guardian in zoneGuardianList do
				step(guardian, dt, now)
			end
		end
	end)
end

return Guardians
