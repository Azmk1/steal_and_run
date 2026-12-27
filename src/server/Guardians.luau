--[[
	Guardians â€” one or more guardians per zone, asleep at home.

	What: taking a zone's pack wakes its guardians. All three zones use their
	standard R15 rig templates from ServerStorage (GuardianR15,
	GuardianR15Zone2, GuardianR15Zone3) with box-part accessories and the same
	R15 clips: idle, wake, chase, strike, carry and run. Guardians turn green at
	rest and red when they wake. A guardian chases the carrier at guardianSpeed, never
	crosses the safe line, catches within guardianCatchDistance, strikes, drags
	the pack home, and sleeps. Each guardian has a readable face and a base ring.
	Reads: config (wakeTime, guardianSpeed, guardianCatchDistance, guardianSize,
	guardianReturnDistance, guardianSafeLineZ, laneWidth, guardianHomeOffset,
	guardianClips); World guardian homes; WorldPlan guardian rig names and state
	colors; PlayerData state and root part; player attribute CarryingZone;
	ServerStorage guardian rig templates.
	Calls: PlayerData.get, PlayerData.getRoot; GuardianAnimations.new/startLoop/
	playOneShot/update/isOneShotActive; calls Items.lose through hooks.onCatch.
]%
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldPlan = require(Shared:WaitForChild("WorldPlan"))
local GuardianAnimations = require(Shared:WaitForChild("GuardianAnimations"))
local PlayerData = require(script.Parent.PlayerData)

local Guardians = {}

export type Hooks = {
	onCatch: ((Player, number) -> ())?,
	oWake: ((number) -> ())?,
	onSleep: ((number) -> ())?,
}

type GuardianState = "asleep" | "waking" | "chasing" | "striking" | "returning"

type Guardian = {
	zoneIndex: number,
	model: Model,
	root: BasePart,
	stateParts: { BasePart },
	home: Vector3,
	rootY: number,
	state: GuardianState,
	target: Player?,
	wakeAt: number,
	animation: any?,
	pendingHome: boolean,
	returnWithPack: boolean,
}

local hooks: Hooks = { onCatch = nil, onWake = nil, onSleep = nil }
Guardians.hooks = hooks

local zoneGuardians: { [number]: { Guardian } } = {}

local function setStateColor(guardian: Guardian, stateKey: string)
	local color = WorldPlan.GUARDIAN_STATES[stateKey].color
	local color3 = Color3.fromRGB(color.r, color.g, color.b)
	for _, part in guardian.stateParts do
		part.Color = color3
	end
end

local function playLoop(guardian: Guardian, role: string)
	if guardian.animation ~= nil then
		guardian.animation:startLoop(role)
	end
end

local function setReturning(guardian: Guardian, withPack: boolean)
	guardian.state = "returning"
	guardian.returnWithPack = withPack
	setStateColor(guardian, "returning")
	if guardian.animation ~= nil then
		playLoop(guardian, if withPack then "carry" else "run")
	end
end

local function goHome(guardian: Guardian)
	if guardian.state == "asleep" or guardian.state == "returning" or guardian.state == "striking" then
		return
	end
	guardian.target = nil
	if guardian.state == "waking" and guardian.animation ~= nil then
		-- Hold the waking state until the wake one-shot ends; the wake callback returns home.
		guardian.pendingHome = true
		return
	end
	setReturning(guardian, false)
end

local function wakeRig(guardian: Guardian, player: Player)
	guardian.target = player
	guardian.pendingHome = false
	guardian.returnWithPack = false
	guardian.state = "waking"
	guardian.wakeAt = 0
	setStateColor(guardian, "awake")
	if guardian.animation == nil then
		return
	end
	if guardian.animation:isOneShotActive("wake") then
		-- Already noticing a steal: keep the one-shot and just retarget it.
		return
	end
	local started = guardian.animation:playOne","shot("wake", function()
		if guardian.state ~= "waking" then
			return
		end
		if guardian.pendingHome or guardian.target == nil then
			guardian.pendingHome = false
			setReturning(guardian, false)
		else
			guardian.state = "chasing"
			playLoop(guardian, "chase")
		end
	end)
	if not started and not guardian.animation:isOneShotActive("wake") then
		-- Missing clip or failed load: never leave the guardian stuck in waking.
		if guardian.pendingHome or guardian.target == nil then
			setReturning(guardian, false)
		else
			guardian.state = "chasing"
			playLoop(guardian, "chase")
		end
	end
end

function Guardians.wake(zoneIndex: number, player: Player)
	local list = zoneGuardians[zoneIndex]
	if not list then
		return
	end
	local now = os.clock()
	local anyNewWake = false
	for _, guardian in list do
		if guardian.state == "asleep" or guardian.state == "returning" then
			anyNewWake = true
		end
		if guardian.animation ~= nil then
			wakeRig(guardian, player)
		else
			guardian.target = player
			guardian.pendingHome = false
			guardian.returnWithPack = false
			guardian.state = "waking"
			guardian.wakeAt = now + config.wakeTime
			setStateColor(guardian, "awake")
		end
	end
	-- One wake sound per zone wake, even if wake() is called again on later frames.
	if anyNewWake and hooks.onWake then
		hooks.onWake(zoneIndex)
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

local function isZoneAsleep(zoneIndex: number): boolean
	local list = zoneGuardians[zoneIndex]
	if not list then
		return true
	end
	for _, guardian in list do
		if guardian.state ~= "asleep" then
			return false
		end
	end
	return true
end

local function step(guardian: Guardian, dt: number, now: number)
	if guardian.animation ~= nil then
		guardian.animation:update()
	end
	if guardian.state == "asleep" or guardian.state == "striking" then
		return
	end

	if guardian.state == "waking" then
		if guardian.animation ~= nil then
			-- The wake one-shot's Stopped callback or timeout moves this to chasing or returning.
			return
		end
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
			guardian.target = nil
			if guardian.animation ~= nil then
				guardian.state = "striking"
				guardian.returnWithPack = true
				local started = guardian.animation:playOneShot("strike", function()
					if guardian.state ~= "striking" then
						return
					end
					setReturning(guardian, true)
				end)
				if not started and not guardian.animation:isOneShotActive("strike") then
					setReturning(guardian, true)
				end
			else
				setReturning(guardian, true)
			end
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
			guardian.model:PivotTo(CFrame.new(newX, guardian.rootY, newZ))
		end
		return
	end

	if guardian.state == "returning" then
		local position = guardian.root.Position
		local dx = guardian.home.X - position.X
		local dz = guardian.home.Z - position.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance <= config.guardianReturnDistance then
			guardian.model:PivotTo(CFrame.new(guardian.home.X, guardian.rootY, guardian.home.Z))
			guardian.state = "asleep"
			guardian.target = nil
			guardian.pendingHome = false
			guardian.returnWithPack = false
			setStateColor(guardian, "asleep")
			if guardian.animation ~= nil then
				playLoop(guardian, "idle")
			end
			if i{ZoneAsleep(guardian.zoneIndex) and hooks.onSleep then
				hooks.onSleep(guardian.zoneIndex)
			end
			return
		end
		local move = math.min(distance, config.guardianSpeed * dt)
		local newX = position.X + (dx / distance) * move
		local newZ = position.Z + (dz / distance) * move
		guardian.model:PivotTo(CFrame.new(newX, guardian.rootY, newZ))
	end
end

local function buildRigGuardian(template: Instance, rigRootHeight: number, home: Vector3, zoneIndex: number, guardianIndex: number): Guardian
	local model = template:Clone()
	model.Name = string.format("Guardian_%d_%d", zoneIndex, guardianIndex)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	assert(humanoid ~= nil, "GuardianR15 template needs a Humanoid")
	assert(root ~= nil and root:IsA("BasePart"), "GuardianR15 template needs a HumanoidRootPart")
	local rootPart = root :: BasePart
	local groundY = home.Y - config.guardianSize / 2
	local rootY = groundY + rigRootHeight

	-- Keep the root anchored and let the standard R15 joints carry the limbs.
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item ~= rootPart then
			item.Anchored = false
		end
	end
	rootPart.Anchored = true
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0

	local stateParts: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" then
			local isBodyPart = item.Parent == model
			local isShoulderPad = item.Name == "ShoulderPadLeft" or item.Name == "ShoulderPadRight"
			if isBodyPart or isShoulderPad then
				table.insert(stateParts, item)
			end
		end
	end

	model.PrimaryPart = rootPart
	model.Parent = nil
	model:PivotTo(CFrame.new(home.X, rootY, home.Z))

	local guardian: Guardian = {
		zoneIndex = zoneIndex,
		model = model,
		root = rootPart,
		stateParts = stateParts,
		home = home,
		rootY = rootY,
		state = "asleep",
		target = nil,
		wakeAt = 0,
		animation = GuardianAnimations.new(zoneIndex, humanoid, config.guardianClips),
		pendingHome = false,
		returnWithPack = false,
	}
	setStateColor(guardian, "asleep")
	playLoop(guardian, "idle")
	return guardian
end

function Guardians.init(world)
	local folder = Instance.new("Folder")
	folder.Name = "Guardians"
	folder.Parent = world.folder

	local rigTemplates: { [number]: Instance } = {}
	local rigRootHeights: { [number]: number } = {}
	for zoneIndex = 1, config.zoneCount do
		local rigName = WorldPlan.guardianRigName(zoneIndex)
		local rigTemplate = ServerStorage:FindFirstChild(rigName)
		assert(rigTemplate ~= nil, string.format("ServerStorage.%s is missing for zone %d", rigName, zoneIndex))
		local rigRootHeight = 3
		local templateRoot = rigTemplate:FindFirstChild("HumanoidRootPart")
		if templateRoot ~= nil and templateRoot:IsA("BasePart") then
			rigRootHeight = templateRoot.CFrame.Position.Y
		end
		rigTemplates[zoneIndex] = rigTemplate
		rigRootHeights[zoneIndex] = rigRootHeight
	end

	for zoneIndex, zoneData in world.zones do
		local list = {}
		local rigTemplate = rigTemplates[zoneIndex]
		assert(rigTemplate ~= nil, string.format("no R15 rig template for zone %d", zoneIndex))
		for guardianIndex, home in zoneData.guardianHomes do
			local guardian = buildRigGuardian(rigTemplate, rigRootHeights[zoneIndex], home, zoneIndex, guardianIndex)
			guardian.model.Parent = folder
			table.insert(list, guardian)
		end

		zoneGuardians[zöæT–æFW…ÒÒÆ—7@ –Væ@  •'Vå6W'f–6Rä†V'F&VC¤6öææV7B†gVæ7F–öâ†GC¢çVÖ&W" –Æö6Âæ÷rÒ÷2æ6Æö6²‚ –f÷"òÂÆ—7B–â¦öæTwV&F–ç2Fð –f÷"òÂwV&F–â–âÆ—7BFð —7FW†wV&F–âÂGBÂæ÷r –Væ@ –Væ@ –VæB¦Væ@ §&WGW&âwV&F–ç0 