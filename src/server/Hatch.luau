--[[
	Hatch — a deposited pack hatches into a walking R15 unit on the owner's plot.

	What: starts a hatch when a pack is deposited in the owner's own plot. The
	pack sits on the plot pad under a timer label and a filling ring made from
	code parts. At hatchRipSeconds before the end the pack rips (sound and a
	small VFX); at the end it bursts and a standard R15 unit appears at the pad,
	stands up, then walks inside the owner's plot only. Each variant has its own
	body colour and income per second. Up to hatchMaxRigsPerPlot units on a plot
	get a walking rig; extra units still pay income but get no rig. Leaving or
	releasing a plot clears its rigs and hatches, and saved units are re-synced
	to rigs on claim; a second sync on respawn never duplicates a rig. Movement
	AI takes one step every hatchUnitWalkStep seconds, never a per-frame loop.
	A missing sound id or a missing rig template skips that part, never errors.
	Reads: config (hatch*, units, plotSize, plotLift, plotThickness, itemSize,
	label*, hud*, sounds); WorldPlan.unitRigName and WorldPlan.packTemplate;
	ServerStorage unit rig template; PlayerData state and units;
	Plots.getIndex and Plots.getOwner.
	Calls: HatchCore, Rules.unitVariantForZone, Rules.unitVariant,
	Rules.plotCenter, Format.number, PlayerData.addUnit, PlayerData.get,
	Sound.play, VFX.hatchRip, VFX.hatchBurst.
]]--

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("Rules"))
local HatchCore = require(Shared:WaitForChild("HatchCore"))
local Format = require(Shared:WaitForChild("Format"))
local WorldPlan = require(Shared:WaitForChild("WorldPlan"))
local PlayerData = require(script.Parent.PlayerData)
local Plots = require(script.Parent.Plots)
local VFX = require(script.Parent.VFX)
local Sound = require(script.Parent.Sound)

local Hatch = {}

type HatchVisual = {
	model: Model,
	parts: { BasePart },
	ring: { BasePart },
	label: TextLabel?,
	lit: number,
	plotIndex: number,
}

type PlotRig = {
	model: Model,
	root: BasePart,
	variantId: string,
	plotIndex: number,
	homeX: number,
	homeZ: number,
	rootY: number,
	startY: number,
	standUntil: number,
	nextMoveAt: number,
	targetX: number?,
	targetZ: number?,
	position: Vector3,
}

local RING_ON = Color3.fromRGB(WorldPlan.COLORS.RING_GOLD.r, WorldPlan.COLORS.RING_GOLD.g, WorldPlan.COLORS.RING_GOLD.b)
local RING_OFF = Color3.fromRGB(config.hudColors.blueDark.r, config.hudColors.blueDark.g, config.hudColors.blueDark.b)
local HUD_PANEL = Color3.fromRGB(config.hudColors.panel.r, config.hudColors.panel.g, config.hudColors.panel.b)
local HUD_TEXT = Color3.fromRGB(config.hudColors.text.r, config.hudColors.text.g, config.hudColors.text.b)

local ledger: any = nil
local hatchesFolder: Folder? = nil
local unitsFolder: Folder? = nil
local rigTemplate: Instance? = nil
local rigRootHeight = 0
local moveAccum = 0
local hatchVisuals: { [any]: HatchVisual } = {}
local plotRigs: { [number]: { PlotRig } } = {}
local warned: { [string]: boolean } = {}

local function warnOnce(message: string)
	if warned[message] then
		return
	end
	warned[message] = true
	warn("[Hatch] " .. message)
end

-- Top of the plot floor: where a hatch pack and a unit stand.
local function padY(): number
	return config.plotLift + config.plotThickness / 2
end

-- Play an existing sound moment for a hatch cue. A missing moment or empty id
-- skips the cue and never errors.
local function playCue(moment: string)
	local slot = config.sounds[moment]
	if type(slot) ~= "table" or type(slot.id) ~= "string" or slot.id == "" then
		return
	end
	Sound.play(moment)
end

local function buildHatchVisual(job, plotIndex: number)
	local x, z = Rules.plotCenter(config, plotIndex)
	local floorY = padY()
	local template = WorldPlan.packTemplate(config, job.zoneIndex)
	local model = Instance.new("Model")
	model.Name = string.format("Hatch_%d_%d", plotIndex, job.zoneIndex)

	local parts: { BasePart } = {}
	local body: BasePart? = nil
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
		part.CFrame = CFrame.new(x + spec.offset.x, floorY - template.bottom + spec.offset.y, z + spec.offset.z)
		part.Parent = model
		table.insert(parts, part)
		if spec.name == "Body" then
			body = part
		end
	end

	local ring: { BasePart } = {}
	for index = 0, config.hatchRingSegments - 1 do
		local theta = (index / config.hatchRingSegments) * math.pi * 2
		local part = Instance.new("Part")
		part.Name = string.format("Ring_%d", index + 1)
		part.Shape = Enum.PartType.Block
		part.Size = Vector3.new(config.hatchRingBlock, config.hatchRingHeight, config.hatchRingThickness)
		part.CFrame = CFrame.new(
			x + math.cos(theta) * config.hatchRingRadius,
			floorY + config.hatchRingHeight / 2,
			z + math.sin(theta) * config.hatchRingRadius
		) * CFrame.Angles(0, -(theta + math.pi / 2), 0)
		part.Color = RING_OFF
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
		table.insert(ring, part)
	end

	local label: TextLabel? = nil
	if body ~= nil then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "HatchTimer"
		billboard.Size = UDim2.fromScale(config.hatchLabelWidth, 1)
		billboard.StudsOffsetWorldSpace = Vector3.new(0, config.hatchLabelHeight, 0)
		billboard.MaxDistance = config.labelMaxDistance
		billboard.Parent = body

		local timer = Instance.new("TextLabel")
		timer.Name = "Text"
		timer.Size = UDim2.fromScale(1, 1)
		timer.BackgroundColor3 = HUD_PANEL
		timer.BackgroundTransparency = config.hudPanelTransparency
		timer.BorderSizePixel = 0
		timer.Text = string.format(config.hatchLabel, Format.number(config, math.ceil(config.hatchTime)))
		timer.TextScaled = false
		timer.TextSize = config.hatchLabelTextSize
		timer.Font = Enum.Font.GothamBold
		timer.TextColor3 = HUD_TEXT
		timer.TextStrokeTransparency = config.labelTextStrokeTransparency
		timer.Parent = billboard
		label = timer
	end

	model.PrimaryPart = body
	model.Parent = hatchesFolder
	hatchVisuals[job] = { model = model, parts = parts, ring = ring, label = label, lit = 0, plotIndex = plotIndex }
end

-- Clone the standard R15 unit rig, tint it with the variant colour and park it
-- on the plot pad. It stands up for hatchUnitStandSeconds, then walks.
local function spawnRig(plotIndex: number, variantId: string)
	local variant = Rules.unitVariant(config, variantId)
	if variant == nil then
		return
	end
	if rigTemplate == nil then
		warnOnce("unit rig template " .. WorldPlan.unitRigName() .. " is missing; units still pay but have no rig")
		return
	end
	local model = rigTemplate:Clone()
	model.Name = string.format("Unit_%d_%s", plotIndex, variantId)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		warnOnce("unit rig template needs a Humanoid and a HumanoidRootPart")
		model:Destroy()
		return
	end
	local rootPart = root :: BasePart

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

	local colour = Color3.fromRGB(variant.color.r, variant.color.g, variant.color.b)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" then
			local isBodyPart = item.Parent == model
			local isShoulderPad = item.Name == "ShoulderPadLeft" or item.Name == "ShoulderPadRight"
			if isBodyPart or isShoulderPad then
				item.Color = colour
			end
		end
	end

	local list = plotRigs[plotIndex]
	if list == nil then
		list = {}
		plotRigs[plotIndex] = list
	end
	local slot = #list
	local maxX = config.plotSize.x / 2 - config.hatchUnitMargin
	local offset = if slot == 0 then 0 else math.ceil(slot / 2) * config.hatchUnitSpread * (if slot % 2 == 1 then 1 else -1)
	offset = math.clamp(offset, -maxX, maxX)
	local homeX, homeZ = Rules.plotCenter(config, plotIndex)
	local rootY = padY() + rigRootHeight
	local startY = rootY - config.hatchUnitStandRise
	local startX = homeX + offset
	local now = os.clock()

	model.PrimaryPart = rootPart
	model:PivotTo(CFrame.new(startX, startY, homeZ))
	model.Parent = unitsFolder
	table.insert(list, {
		model = model,
		root = rootPart,
		variantId = variantId,
		plotIndex = plotIndex,
		homeX = homeX,
		homeZ = homeZ,
		rootY = rootY,
		startY = startY,
		standUntil = now + config.hatchUnitStandSeconds,
		nextMoveAt = now + config.hatchUnitStandSeconds,
		targetX = nil,
		targetZ = nil,
		position = Vector3.new(startX, startY, homeZ),
	})
end

local function ripPack(job, plotIndex: number)
	local visual = hatchVisuals[job]
	if visual == nil then
		return
	end
	local count = #visual.parts
	for index, part in visual.parts do
		local angle = (index / count) * math.pi * 2
		local open = config.hatchRipOpen
		local offset = Vector3.new(math.cos(angle) * open, open, math.sin(angle) * open)
		local info = TweenInfo.new(config.hatchRipSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(part, info, { CFrame = part.CFrame + offset }):Play()
	end
	local x, z = Rules.plotCenter(config, plotIndex)
	VFX.hatchRip(Vector3.new(x, padY(), z))
	playCue(config.hatchRipSound)
end

local function burstPack(job, plotIndex: number)
	local visual = hatchVisuals[job]
	hatchVisuals[job] = nil
	if visual ~= nil and visual.model ~= nil then
		visual.model:Destroy()
	end
	local x, z = Rules.plotCenter(config, plotIndex)
	VFX.hatchBurst(Vector3.new(x, padY(), z))
	playCue(config.hatchBurstSound)
	local player = Plots.getOwner(plotIndex)
	if player ~= nil and PlayerData.get(player) ~= nil then
		PlayerData.addUnit(player, job.variantId)
		local spawned = HatchCore.addUnit(ledger, plotIndex, job.variantId)
		if spawned then
			spawnRig(plotIndex, job.variantId)
		end
	end
end

local function updateHatches(now: number)
	local events = HatchCore.tick(ledger, now)
	for _, event in events do
		if event.kind == "rip" then
			ripPack(event.job, event.plotIndex)
		elseif event.kind == "burst" then
			burstPack(event.job, event.plotIndex)
		end
	end
	for _, plot in ledger.plots do
		for _, job in plot.hatches do
			local visual = hatchVisuals[job]
			if visual ~= nil and visual.label ~= nil then
				visual.label.Text = string.format(
					config.hatchLabel,
					Format.number(config, math.ceil(HatchCore.remaining(job, now)))
				)
				local lit = HatchCore.ringLit(HatchCore.progress(job, now), config.hatchRingSegments)
				if lit ~= visual.lit then
					for index, part in visual.ring do
						local on = index <= lit
						part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
						part.Color = if on then RING_ON else RING_OFF
					end
					visual.lit = lit
				end
			end
		end
	end
end

-- One throttled AI step for every walking unit. A unit stands up first, then
-- picks a random spot inside its owner's plot, walks there and pauses.
local function updateUnits(now: number, elapsed: number)
	local stepMove = config.hatchUnitWalkSpeed * elapsed
	local maxX = config.plotSize.x / 2 - config.hatchUnitMargin
	local maxZ = config.plotSize.z / 2 - config.hatchUnitMargin
	for _, list in plotRigs do
		for _, unit in list do
			if now < unit.standUntil then
				local span = config.hatchUnitStandSeconds
				local left = math.max(0, unit.standUntil - now)
				local t = if span > 0 then 1 - left / span else 1
				local y = unit.startY + (unit.rootY - unit.startY) * t
				unit.position = Vector3.new(unit.position.X, y, unit.position.Z)
				unit.model:PivotTo(CFrame.new(unit.position))
			elseif now >= unit.nextMoveAt then
				if unit.targetX == nil or unit.targetZ == nil then
					unit.targetX = unit.homeX + (math.random() * 2 - 1) * maxX
					unit.targetZ = unit.homeZ + (math.random() * 2 - 1) * maxZ
					unit.position = Vector3.new(unit.position.X, unit.rootY, unit.position.Z)
				end
				local targetX = unit.targetX :: number
				local targetZ = unit.targetZ :: number
				local dx = targetX - unit.position.X
				local dz = targetZ - unit.position.Z
				local distance = math.sqrt(dx * dx + dz * dz)
				if distance <= stepMove or distance <= 0 then
					unit.position = Vector3.new(targetX, unit.rootY, targetZ)
					unit.targetX = nil
					unit.targetZ = nil
					unit.nextMoveAt = now
						+ config.hatchUnitPauseMin
						+ math.random() * (config.hatchUnitPauseMax - config.hatchUnitPauseMin)
					unit.model:PivotTo(CFrame.new(unit.position))
				else
					local move = stepMove / distance
					local nextX = unit.position.X + dx * move
					local nextZ = unit.position.Z + dz * move
					unit.position = Vector3.new(nextX, unit.rootY, nextZ)
					unit.model:PivotTo(CFrame.lookAt(unit.position, Vector3.new(targetX, unit.rootY, targetZ)))
				end
			end
		end
	end
end

function Hatch.init(world)
	ledger = HatchCore.new(config)
	hatchesFolder = Instance.new("Folder")
	hatchesFolder.Name = "Hatches"
	hatchesFolder.Parent = world.folder
	unitsFolder = Instance.new("Folder")
	unitsFolder.Name = "Units"
	unitsFolder.Parent = world.folder

	rigTemplate = ServerStorage:FindFirstChild(WorldPlan.unitRigName())
	if rigTemplate ~= nil then
		local root = rigTemplate:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			rigRootHeight = root.CFrame.Position.Y
		end
	else
		warnOnce("unit rig template " .. WorldPlan.unitRigName() .. " is missing; units still pay but have no rig")
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		updateHatches(now)
		-- Movement AI is throttled: one step per hatchUnitWalkStep seconds.
		moveAccum += dt
		if moveAccum >= config.hatchUnitWalkStep then
			local elapsed = moveAccum
			moveAccum = 0
			updateUnits(now, elapsed)
		end
	end)
end

-- Start one hatch for a pack deposited in the owner's own plot. Returns the
-- hatch job, or nil when the player does not own that plot.
function Hatch.start(player: Player, zoneIndex: number, plotIndex: number?)
	if ledger == nil or plotIndex == nil then
		return nil
	end
	if Plots.getOwner(plotIndex) ~= player then
		return nil
	end
	if Rules.unitVariantForZone(config, zoneIndex) == nil then
		return nil
	end
	local job = HatchCore.startHatch(ledger, plotIndex, zoneIndex, os.clock())
	buildHatchVisual(job, plotIndex)
	return job
end

-- Remove every hatch and walking rig on a plot. Called when a player leaves,
-- releases the plot or loses it, so no rig is ever left behind.
function Hatch.clearPlot(plotIndex: number)
	if ledger == nil then
		return
	end
	local stale = {}
	for job, visual in hatchVisuals do
		if visual.plotIndex == plotIndex then
			table.insert(stale, job)
		end
	end
	for _, job in stale do
		local visual = hatchVisuals[job]
		if visual ~= nil and visual.model ~= nil then
			visual.model:Destroy()
		end
		hatchVisuals[job] = nil
	end
	local list = plotRigs[plotIndex]
	if list ~= nil then
		for _, unit in list do
			if unit.model ~= nil then
				unit.model:Destroy()
			end
		end
		plotRigs[plotIndex] = nil
	end
	HatchCore.clearPlot(ledger, plotIndex)
end

-- Make the plot's walking rigs match the player's saved units. Safe to call
-- again on respawn or rejoin: it never adds a rig that already exists.
function Hatch.sync(player: Player)
	if ledger == nil then
		return
	end
	local plotIndex = Plots.getIndex(player)
	local state = PlayerData.get(player)
	if plotIndex == nil or state == nil then
		return
	end
	local added = HatchCore.syncUnits(ledger, plotIndex, state.units)
	for _, variantId in added do
		spawnRig(plotIndex, variantId)
	end
end

return Hatch
