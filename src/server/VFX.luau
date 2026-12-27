--[[
	VFX — the short, phone-cheap moment effects.

	What: builds one tweened effect per moment from a few anchored parts, one
	ParticleEmitter per layer of sparks and at most one PointLight. Effects are
	local to the moment, never full screen, and destroy themselves when the
tween ends so the part count returns to baseline. Hatch adds two more cues:
	hatchRip (the pack tears just before the timer ends) and hatchBurst (the
	unit appears). No gameplay numbers or guardian state are changed here;
	hooks only read positions and config.
	Reads: config (carryHeight, guardianSize, prices, itemSize, hatch*); world
	zones (guardian homes); PlayerData root part.
	Calls: PlayerData.getRoot; TweenService and task.delay cleanup only. No
	per-frame script work.
]]--

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local PlayerData = require(script.Parent.PlayerData)

local VFX = {}

local GOLD = Color3.fromRGB(255, 208, 64)
local RED = Color3.fromRGB(220, 70, 70)
local GREEN = Color3.fromRGB(92, 168, 110)
local CYAN = Color3.fromRGB(120, 220, 255)

local worldRef: any = nil
local vfxFolder: Folder? = nil

local function rootFolder(): Folder
	if vfxFolder == nil or vfxFolder.Parent == nil then
		local existing = workspace:FindFirstChild("VFX")
		if existing and existing:IsA("Folder") then
			vfxFolder = existing
		else
			local created = Instance.new("Folder")
			created.Name = "VFX"
			created.Parent = workspace
			vfxFolder = created
		end
	end
	return vfxFolder :: Folder
end

local function effectFolder(name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = rootFolder()
	return folder
end

local function newPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function flatDisc(
	parent: Instance,
	name: string,
	center: Vector3,
	thickness: number,
	diameter: number,
	color: Color3,
	transparency: number
): Part
	return newPart(
		parent,
		name,
		Vector3.new(thickness, diameter, diameter),
		CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		transparency,
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
end

local function tween(
	instance: Instance,
	duration: number,
	goals: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	local info = TweenInfo.new(
		duration,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	)
	local t = TweenService:Create(instance, info, goals)
	t:Play()
	return t
end

local function cleanupLater(folder: Folder, seconds: number)
	task.delay(seconds, function()
		if folder.Parent ~= nil then
			folder:Destroy()
		end
	end)
end

local function emitSparks(
	parent: Instance,
	count: number,
	color: Color3,
	lifetime: number,
	speed: number,
	sparkSize: number
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Sparks"
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Rate = 0
	emitter.Enabled = true
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -8, 0)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sparkSize),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.5
	emitter.Parent = parent
	emitter:Emit(count)
	return emitter
end

local function ringCFrame(center: Vector3, theta: number, radius: number): CFrame
	local position = center + Vector3.new(math.cos(theta) * radius, 0, math.sin(theta) * radius)
	return CFrame.new(position) * CFrame.Angles(0, -(theta + math.pi / 2), 0)
end

local function makeRing(
	parent: Instance,
	center: Vector3,
	radius: number,
	count: number,
	blockLength: number,
	height: number,
	thickness: number,
	color: Color3,
	name: string
): { Part }
	local parts = {}
	for index = 0, count - 1 do
		local theta = (index / count) * math.pi * 2
		local part = newPart(
			parent,
			string.format("%s_%d", name, index),
			Vector3.new(blockLength, height, thickness),
			ringCFrame(center, theta, radius),
			color,
			0.05,
			Enum.Material.Neon
		)
		table.insert(parts, part)
	end
	return parts
end

local function expandRing(
	parts: { Part },
	center: Vector3,
	startRadius: number,
	endRadius: number,
	startLength: number,
	endLength: number,
	height: number,
	thickness: number,
	duration: number
)
	local count = #parts
	for index = 0, count - 1 do
		local theta = (index / count) * math.pi * 2
		local part = parts[index + 1]
		local startCFrame = ringCFrame(center, theta, startRadius)
		local endCFrame = ringCFrame(center, theta, endRadius)
		part.Size = Vector3.new(startLength, height, thickness)
		part.CFrame = startCFrame
		tween(part, duration, {
			Size = Vector3.new(endLength, height, thickness),
			CFrame = endCFrame,
			Transparency = 1,
		})
	end
end

local function groundBelow(root: BasePart): Vector3
	return Vector3.new(root.Position.X, root.Position.Y - 2.5, root.Position.Z)
end

local function burstShards(
	parent: Instance,
	center: Vector3,
	count: number,
	color: Color3,
	radius: number,
	duration: number,
	baseSize: number
)
	for index = 0, count - 1 do
		local angle = (index / count) * math.pi * 2
		local dx = math.cos(angle)
		local dz = math.sin(angle)
		local start = center + Vector3.new(dx * 0.5, baseSize * 0.5, dz * 0.5)
		local part = newPart(
			parent,
			string.format("Shard_%d", index),
			Vector3.new(baseSize, baseSize, baseSize * 2),
			CFrame.new(start),
			color,
			0.05,
			Enum.Material.Neon
		)
		local target = start + Vector3.new(dx * radius, 1.2, dz * radius)
		local goal = CFrame.new(target) * CFrame.Angles(angle, angle, 0)
		tween(part, duration, {
			CFrame = goal,
			Size = Vector3.new(baseSize * 0.4, baseSize * 0.4, baseSize * 0.8),
			Transparency = 1,
		})
	end
end

function VFX.init(world)
	worldRef = world
	rootFolder()
end

-- Moment 1: the pack is on the carrier. Gold pulse at the pack, cyan pulse at
-- the carrier and four short gold shards. 6 parts, 1 emitter, 8 particles, 0 lights.
function VFX.packTake(player: Player, _zoneIndex: number)
	local root = PlayerData.getRoot(player)
	if not root then
		return
	end
	local duration = 0.35
	local folder = effectFolder("VFX_PackTake")
	local packPosition = root.Position + Vector3.new(0, config.carryHeight, 0)
	local feet = groundBelow(root)

	local core = newPart(
		folder,
		"Core",
		Vector3.new(1.4, 1.4, 1.4),
		CFrame.new(packPosition),
		GOLD,
		0.1,
		Enum.Material.Neon
	)
	tween(core, 0.3, {
		Size = Vector3.new(3.0, 3.0, 3.0),
		Transparency = 1,
	})

	local pulse = flatDisc(folder, "CarrierPulse", feet + Vector3.new(0, 0.15, 0), 0.15, 2.2, CYAN, 0.35)
	tween(pulse, duration, {
		Size = Vector3.new(0.15, 3.6, 3.6),
		Transparency = 1,
	})

	burstShards(folder, packPosition, 4, GOLD, 1.6, duration, 0.32)
	emitSparks(core, 8, GOLD, duration, 7, 0.35)
	cleanupLater(folder, duration + 0.1)
end

-- Moment 2: the guardian wakes. Green-to-red flash on the body, a red ground
-- ring that expands to the 5 stud wake radius, 16 sparks and one red light.
-- 9 parts, 1 emitter, 16 particles, 1 light.
function VFX.guardianWake(zoneIndex: number)
	local center = Vector3.new(0, 0.35, 0)
	local bodyCenter = Vector3.new(0, config.guardianSize / 2, 0)
	if worldRef ~= nil then
		local zone = worldRef.zones[zoneIndex]
		if zone ~= nil and zone.guardianHomes ~= nil then
			local home = zone.guardianHomes[1]
			if home ~= nil then
				center = Vector3.new(home.X, 0.35, home.Z)
				bodyCenter = Vector3.new(home.X, config.guardianSize / 2, home.Z)
			end
		end
	end

	local duration = 0.6
	local wakeRadius = 5.0
	local folder = effectFolder("VFX_GuardianWake")

	local core = newPart(
		folder,
		"Core",
		Vector3.new(1.8, 1.8, 1.8),
		CFrame.new(bodyCenter),
		GREEN,
		0.1,
		Enum.Material.Neon
	)
	tween(core, duration, {
		Size = Vector3.new(3.8, 3.8, 3.8),
		Color = RED,
		Transparency = 1,
	})

	local ring = makeRing(folder, center, 1.2, 8, 1.6, 0.25, 0.8, RED, "WakeRing")
	expandRing(ring, center, 1.2, wakeRadius, 1.6, 3.9, 0.25, 0.8, duration)

	emitSparks(core, 16, RED, duration, 9, 0.4)

	local light = Instance.new("PointLight")
	light.Name = "WakeLight"
	light.Color = RED
	light.Brightness = 2.5
	light.Range = 12
	light.Shadows = false
	light.Parent = core
	tween(light, duration, { Brightness = 0 })
	cleanupLater(folder, duration + 0.1)
end

-- Moment 3: caught. Hard short red flash at the carrier, a red ground pulse,
-- four red shards, 18 sparks and one red light. No screen-wide white.
-- 6 parts, 1 emitter, 18 particles, 1 light.
function VFX.caught(player: Player, _zoneIndex: number)
	local root = PlayerData.getRoot(player)
	if not root then
		return
	end
	local duration = 0.5
	local folder = effectFolder("VFX_Caught")
	local chest = root.Position
	local feet = groundBelow(root)

	local core = newPart(
		folder,
		"Core",
		Vector3.new(1.8, 1.8, 1.8),
		CFrame.new(chest),
		RED,
		0.05,
		Enum.Material.Neon
	)
	tween(core, 0.3, {
		Size = Vector3.new(3.2, 3.2, 3.2),
		Transparency = 1,
	}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local pulse = flatDisc(folder, "CatchPulse", feet + Vector3.new(0, 0.15, 0), 0.18, 2.4, RED, 0.25)
	tween(pulse, duration, {
		Size = Vector3.new(0.18, 4.0, 4.0),
		Transparency = 1,
	})

	burstShards(folder, chest, 4, RED, 1.8, duration, 0.36)
	emitSparks(core, 18, RED, duration, 10, 0.4)

	local light = Instance.new("PointLight")
	light.Name = "CatchLight"
	light.Color = RED
	light.Brightness = 3
	light.Range = 12
	light.Shadows = false
	light.Parent = core
	tween(light, duration, { Brightness = 0 })
	cleanupLater(folder, duration + 0.1)
end

-- Moment 4: deposit. Gold burst and rising coins at the plot pad; size, ring
-- radius, coin count and sparks scale with the deposit price. 0 lights.
-- 7 to 8 parts, 1 emitter, 10 to 14 particles.
function VFX.deposit(player: Player, zoneIndex: number)
	local root = PlayerData.getRoot(player)
	if not root then
		return
	end
	local price = config.prices[zoneIndex] or 0
	local maxPrice = 0
	for _, value in config.prices do
		maxPrice = math.max(maxPrice, value)
	end
	local ratio = if maxPrice > 0 then math.clamp(price / maxPrice, 0, 1) else 0
	local scale = 0.85 + 0.45 * ratio

	local duration = 0.45
	local folder = effectFolder("VFX_Deposit")
	local feet = groundBelow(root)
	local pad = feet + root.CFrame.LookVector * 2.2 + Vector3.new(0, 0.15, 0)

	local core = newPart(
		folder,
		"Core",
		Vector3.new(1.2, 1.2, 1.2) * scale,
		CFrame.new(pad + Vector3.new(0, 0.7, 0)),
		GOLD,
		0.1,
		Enum.Material.Neon
	)
	tween(core, 0.3, {
		Size = Vector3.new(2.2, 2.2, 2.2) * scale,
		Transparency = 1,
	})

	local ring = makeRing(folder, pad, 1.4 * scale, 4, 1.4 * scale, 0.2, 0.7, GOLD, "DepositRing")
	expandRing(ring, pad, 1.0 * scale, 2.4 * scale, 1.0 * scale, 2.0 * scale, 0.2, 0.7, duration)

	local coinCount = if ratio > 0.6 then 3 else 2
	for index = 1, coinCount do
		local angle = (index / coinCount) * math.pi * 2
		local coin = newPart(
			folder,
			"Coin_" .. tostring(index),
			Vector3.new(0.55, 0.55, 0.22) * scale,
			CFrame.new(pad + Vector3.new(math.cos(angle) * 0.8 * scale, 0.6, math.sin(angle) * 0.8 * scale)),
			GOLD,
			0.05,
			Enum.Material.Neon
		)
		tween(coin, duration, {
			CFrame = CFrame.new(pad + Vector3.new(math.cos(angle) * 1.1 * scale, 2.6 * scale + 0.8, math.sin(angle) * 1.1 * scale)),
			Transparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end

	local sparkCount = math.floor(10 + 4 * ratio)
	emitSparks(core, sparkCount, GOLD, duration, 8, 0.35)
	cleanupLater(folder, duration + 0.1)
end

-- Moment 5: rebirth. The biggest effect, once per successful rebirth: gold
-- pillar, cyan accent ring, rising gold coins, 28 sparks and one gold light.
-- 14 parts, 2 emitters, 28 particles, 1 light, 2 flashes.
function VFX.rebirth(player: Player)
	local root = PlayerData.getRoot(player)
	if not root then
		return
	end
	local duration = 1.2
	local folder = effectFolder("VFX_Rebirth")
	local feet = groundBelow(root)
	local body = root.Position

	local core = newPart(
		folder,
		"Core",
		Vector3.new(2.4, 2.4, 2.4),
		CFrame.new(body),
		GOLD,
		0.05,
		Enum.Material.Neon
	)
	tween(core, 0.35, {
		Size = Vector3.new(5.2, 5.2, 5.2),
		Transparency = 1,
	}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(0.18, function()
		if folder.Parent == nil then
			return
		end
		core.Size = Vector3.new(2.0, 2.0, 2.0)
		core.Transparency = 0.05
		tween(core, 0.55, {
			Size = Vector3.new(4.2, 4.2, 4.2),
			Transparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end)

	local pillar = newPart(
		folder,
		"GoldPillar",
		Vector3.new(1.4, 4.0, 1.4),
		CFrame.new(feet + Vector3.new(0, 2.0, 0)),
		GOLD,
		0.25,
		Enum.Material.Neon
	)
	tween(pillar, duration, {
		Size = Vector3.new(2.0, 4.2, 2.0),
		Transparency = 1,
	}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local ring = makeRing(folder, feet + Vector3.new(0, 0.2, 0), 1.6, 8, 1.5, 0.25, 0.7, CYAN, "AccentRing")
	expandRing(ring, feet + Vector3.new(0, 0.2, 0), 1.6, 4.2, 1.5, 3.3, 0.25, 0.7, duration)

	for index = 0, 3 do
		local angle = (index / 4) * math.pi * 2
		local dx = math.cos(angle) * 2.0
		local dz = math.sin(angle) * 2.0
		local coin = newPart(
			folder,
			"Coin_" .. tostring(index + 1),
			Vector3.new(0.6, 0.6, 0.25),
			CFrame.new(feet + Vector3.new(dx, 1.2, dz)),
			GOLD,
			0.05,
			Enum.Material.Neon
		)
		tween(coin, 1.05, {
			CFrame = CFrame.new(feet + Vector3.new(dx * 1.1, 4.6, dz * 1.1)),
			Transparency = 1,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end

	emitSparks(pillar, 20, GOLD, duration, 11, 0.45)
	emitSparks(core, 8, CYAN, duration, 8, 0.35)

	local light = Instance.new("PointLight")
	light.Name = "RebirthLight"
	light.Color = GOLD
	light.Brightness = 3
	light.Range = 16
	light.Shadows = false
	light.Parent = pillar
	tween(light, duration, { Brightness = 0 })
	cleanupLater(folder, duration + 0.15)
end

-- Hatch cue 1: the pack rips just before the timer ends. One small gold
-- core pulse and four short gold shards at the pad. 5 parts, 1 emitter,
-- 8 particles, 0 lights, no full-screen flash.
function VFX.hatchRip(center: Vector3)
	if center == nil then
		return
	end
	local duration = 0.4
	local folder = effectFolder("VFX_HatchRip")

	local core = newPart(
		folder,
		"Core",
		Vector3.new(0.8, 0.8, 0.8),
		CFrame.new(center + Vector3.new(0, 0.8, 0)),
		GOLD,
		0.1,
		Enum.Material.Neon
	)
	tween(core, duration, {
		Size = Vector3.new(2.2, 2.2, 2.2),
		Transparency = 1,
	})

	burstShards(folder, center + Vector3.new(0, 0.8, 0), 4, GOLD, 1.4, duration, 0.3)
	emitSparks(core, 8, GOLD, duration, 6, 0.3)
	cleanupLater(folder, duration + 0.1)
end

-- Hatch cue 2: the unit appears. Gold ring at the pad, one core pulse, three
-- short gold shards and 14 sparks. 8 parts, 1 emitter, 14 particles, 0 lights.
function VFX.hatchBurst(center: Vector3)
	if center == nil then
		return
	end
	local duration = 0.45
	local folder = effectFolder("VFX_HatchBurst")
	local pad = center + Vector3.new(0, 0.15, 0)

	local core = newPart(
		folder,
		"Core",
		Vector3.new(1.2, 1.2, 1.2),
		CFrame.new(pad + Vector3.new(0, 1.0, 0)),
		GOLD,
		0.1,
		Enum.Material.Neon
	)
	tween(core, 0.3, {
		Size = Vector3.new(3.0, 3.0, 3.0),
		Transparency = 1,
	})

	local ring = makeRing(folder, pad, 1.2, 4, 1.3, 0.2, 0.65, GOLD, "HatchRing")
	expandRing(ring, pad, 1.2, 3.0, 1.3, 2.2, 0.2, 0.65, duration)

	burstShards(folder, pad + Vector3.new(0, 1.0, 0), 3, GOLD, 1.6, duration, 0.3)
	emitSparks(core, 14, GOLD, duration, 8, 0.35)
	cleanupLater(folder, duration + 0.1)
end

return VFX
