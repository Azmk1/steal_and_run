--[[
	Guardians — one or more guardians per zone, asleep at home.

	What: taking a zone's item wakes its guardians after wakeTime. A guardian
	chases the carrier at guardianSpeed, never crosses the safe line, and catches
	when the carrier is within guardianCatchDistance. On delivery or loss it
	walks home and sleeps.
	Reads: config (wakeTime, guardianSpeed, guardianCatchDistance, guardianSize,
	guardianReturnDistance, guardianSafeLineZ, laneWidth, guardianHomeOffset);
	PlayerData state and root part; player attribute CarryingZone.
	Calls: PlayerData.get, PlayerData.getRoot; calls Items.lose through hooks.onCatch.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local PlayerData = require(script.Parent.PlayerData)

local Guardians = {}

export type Hooks = {
	onCatch: ((Player, number) -> ())?,
}

type GuardianState = "asleep" | "waking" | "chasing" | "returning"

type Guardian = {
	zoneIndex: number,
	part: Part,
	home: Vector3,
	state: GuardianState,
	target: Player?,
	wakeAt: number,
}

local SLEEP_COLOR = Color3.fromRGB(92, 168, 110)
local AWAKE_COLOR = Color3.fromRGB(220, 70, 70)
local RETURN_COLOR = Color3.fromRGB(160, 170, 190)

local hooks: Hooks = { onCatch = nil }
Guardians.hooks = hooks

local zoneGuardians: { [number]: { Guardian } } = {}

local function goHome(guardian: Guardian)
	if guardian.state == "asleep" then
		return
	end
	guardian.state = "returning"
	guardian.target = nil
	guardian.part.Color = RETURN_COLOR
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
		guardian.part.Color = AWAKE_COLOR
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

		local position = guardian.part.Position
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
			guardian.part.CFrame = CFrame.new(newX, guardian.home.Y, newZ)
		end
		return
	end

	if guardian.state == "returning" then
		local position = guardian.part.Position
		local dx = guardian.home.X - position.X
		local dz = guardian.home.Z - position.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance <= config.guardianReturnDistance then
			guardian.part.CFrame = CFrame.new(guardian.home)
			guardian.state = "asleep"
			guardian.target = nil
			guardian.part.Color = SLEEP_COLOR
			return
		end
		local move = math.min(distance, config.guardianSpeed * dt)
		local newX = position.X + (dx / distance) * move
		local newZ = position.Z + (dz / distance) * move
		guardian.part.CFrame = CFrame.new(newX, guardian.home.Y, newZ)
	end
end

function Guardians.init(world)
	local folder = Instance.new("Folder")
	folder.Name = "Guardians"
	folder.Parent = world.folder

	for zoneIndex, zoneData in world.zones do
		local list = {}
		for guardianIndex, home in zoneData.guardianHomes do
			local part = Instance.new("Part")
			part.Name = string.format("Guardian_%d_%d", zoneIndex, guardianIndex)
			part.Shape = Enum.PartType.Ball
			part.Size = Vector3.new(config.guardianSize, config.guardianSize, config.guardianSize)
			part.Color = SLEEP_COLOR
			part.Material = Enum.Material.SmoothPlastic
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.CFrame = CFrame.new(home)
			part.Parent = folder

			table.insert(list, {
				zoneIndex = zoneIndex,
				part = part,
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
		for _, list in zoneGuardians do
			for _, guardian in list do
				step(guardian, dt, now)
			end
		end
	end)
end

return Guardians
