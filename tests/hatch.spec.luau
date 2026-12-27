--[[
	hatch.spec.luau — hatch and unit checks: config, timing, income, cap, save.

	What: checks the 3 unit variants in config.luau (plain-text names, one
	colour each, different income per second), that a hatch starts only on a
	deposit in the owner's own plot, the 8 s hatch timing with one rip and one
	burst, the timer label and filling ring maths, unit income per variant,
	the 6-rig cap (extra units still pay), the saved units normalize rule and
	the save version 3 bump with old saves loading, that units survive rebirth,
	that the rig count stays right on leave, rejoin and respawn, that movement
	AI is throttled (no per-frame walk loop), the R15 facing test for every
	unit variant, the sound and VFX cue rules, the HUD UNITS n/6 readout inside
	812 x 375 clear of the keep-out boxes, and config validation of hatch
	numbers. All text, colours and sizes come from config.
	Reads: config.luau, assets/GuardianR15.rbxm, src/shared/Rules.luau,
	src/shared/HatchCore.luau, src/shared/WorldPlan.luau, src/shared/HudLayout.luau,
	src/shared/Format.luau, src/shared/Sound.luau, src/client/init.client.luau,
	src/server/Hatch.luau, src/server/Init (init.server.luau), Items, Economy,
	PlayerData, Plots, VFX.
	Calls: Rules.validateConfig, normalizeUnits, unitsForSave, unitCount,
	unitIncomePerSecond, incomePerSecond, rigCountForUnits, unitRigVariants,
	unitVariantForZone, isInsidePlot, plotCenter, rebirth, HatchCore.*,
	HudLayout.build, Format.number, Sound.new. No Roblox engine needed.
	Run: lune run tests/hatch.spec.luau
	Headless checks cannot prove how the hatch or units look or feel on a phone.
]]--

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local config = require("../config")
local Format = require("../src/shared/Format")
local HatchCore = require("../src/shared/HatchCore")
local HudLayout = require("../src/shared/HudLayout")
local Rules = require("../src/shared/Rules")
local SoundController = require("../src/shared/Sound")
local WorldPlan = require("../src/shared/WorldPlan")

local DESIGN_WIDTH = 812
local DESIGN_HEIGHT = 375
local MIN_TEXT = 14
local MIN_CONTRAST = 4.5
local MIN_FLOOR_CONTRAST = 3

local checks = 0

local function check(name: string, condition: boolean, detail: string?): boolean
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
	return true
end

local clientSource = fs.readFile("src/client/init.client.luau")
local hatchSource = fs.readFile("src/server/Hatch.luau")
local serverSource = fs.readFile("src/server/init.server.luau")
local itemsSource = fs.readFile("src/server/Items.luau")
local economySource = fs.readFile("src/server/Economy.luau")
local playerDataSource = fs.readFile("src/server/PlayerData.luau")
local vfxSource = fs.readFile("src/server/VFX.luau")
local layout = HudLayout.build(config)
local byName = {}
for _, widget in layout.widgets do
	byName[widget.name] = widget
end

local function channel(value: number): number
	local c = value / 255
	if c <= 0.03928 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function luminance(color): number
	return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
end

local function contrastRatio(a, b): number
	local la = luminance(a)
	local lb = luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

local function countIn(source: string, needle: string): number
	local total = 0
	local start = 1
	while true do
		local first, last = string.find(source, needle, start, true)
		if first == nil then
			return total
		end
		total += 1
		start = last + 1
	end
end

local function resolveRect(widget, screenW: number, screenH: number)
	local x = widget.pos.xs * screenW + widget.pos.xo
	local y = widget.pos.ys * screenH + widget.pos.yo
	local w = widget.size.ws * screenW + widget.size.wo
	local h = widget.size.hs * screenH + widget.size.ho
	if widget.parent ~= nil then
		local parentRect = resolveRect(byName[widget.parent], screenW, screenH)
		x = parentRect.x + widget.pos.xo
		y = parentRect.y + widget.pos.yo
		w = widget.size.wo
		h = widget.size.ho
	end
	return { x = x, y = y, w = w, h = h, x2 = x + w, y2 = y + h }
end

local function overlaps(a, b): boolean
	local gap = 1e-6
	return a.x < b.x2 - gap and b.x < a.x2 - gap and a.y < b.y2 - gap and b.y < a.y2 - gap
end

print("Steal-and-run hatch and unit checks")

-- 1. Unit variants in config and the hatch numbers.
local unitIds = {}
local unitProblems = {}
local minFloorContrast = math.huge
local minFloorUnit = ""
for _, unit in config.units do
	if type(unit.id) ~= "string" or unit.id == "" or unitIds[unit.id] then
		table.insert(unitProblems, "bad or duplicate id " .. tostring(unit.id))
	end
	unitIds[unit.id] = true
	if type(unit.name) ~= "string" or unit.name == "" then
		table.insert(unitProblems, tostring(unit.id) .. " has no name")
	end
	for key in unit do
		if key == "image" or key == "cover" or key == "asset" or key == "mesh" then
			table.insert(unitProblems, tostring(unit.id) .. " has non-text cover data (" .. tostring(key) .. ")")
		end
	end
	if type(unit.incomePerSecond) ~= "number" or unit.incomePerSecond <= 0 then
		table.insert(unitProblems, tostring(unit.id) .. " income must be positive")
	end
	for _, floor in WorldPlan.PLOT_FLOORS do
		local ratio = contrastRatio(unit.color, floor)
		if ratio < minFloorContrast then
			minFloorContrast = ratio
			minFloorUnit = tostring(unit.name)
		end
		if ratio < MIN_FLOOR_CONTRAST - 1e-6 then
			table.insert(unitProblems, string.format("%s contrast %.2f:1 on a plot floor", tostring(unit.id), ratio))
		end
	end
end
local ratesDifferent = true
for first = 1, #config.units do
	for second = first + 1, #config.units do
		local a = config.units[first]
		local b = config.units[second]
		if a.incomePerSecond == b.incomePerSecond then
			ratesDifferent = false
		end
		local distance = math.sqrt((a.color.r - b.color.r) ^ 2 + (a.color.g - b.color.g) ^ 2 + (a.color.b - b.color.b) ^ 2)
		if distance < 90 then
			table.insert(unitProblems, string.format("%s and %s colours are too close (%.0f)", tostring(a.id), tostring(b.id), distance))
		end
	end
end
local rateList = {}
local nameList = {}
for _, unit in config.units do
	table.insert(rateList, tostring(unit.incomePerSecond))
	table.insert(nameList, unit.name)
end
check(
	"config.units has 3 plain-text variants: unique ids, one distinct colour each visible on every plot floor, different income per second",
	#unitProblems == 0
		and #config.units == 3
		and ratesDifferent
		and config.hatchTime == 8
		and config.hatchMaxRigsPerPlot == 6
		and config.hatchRipSeconds > 0
		and config.hatchRipSeconds < config.hatchTime,
	if #unitProblems == 0
		then string.format("%d variants (%s), rates %s/s, lowest floor contrast %.2f:1 (%s), hatch %g s, cap %d rigs", #config.units, table.concat(nameList, ", "), table.concat(rateList, "/"), minFloorContrast, minFloorUnit, config.hatchTime, config.hatchMaxRigsPerPlot)
		else table.concat(unitProblems, "; "))

local zoneVariantOk = true
for zoneIndex = 1, config.zoneCount do
	local variant = Rules.unitVariantForZone(config, zoneIndex)
	if variant == nil or variant.id ~= config.units[(zoneIndex - 1) % #config.units + 1].id then
		zoneVariantOk = false
	end
end
check("pack zone picks the unit variant: zone 1 hatches shadow, zone 2 noble, zone 3 tower", zoneVariantOk,
	string.format("%s -> %s -> %s", config.units[1].id, config.units[2].id, config.units[3].id))

-- 2. Hatch starts only on a deposit in the owner's own plot.
local ownPlot = math.ceil(config.plotCount / 2)
local ownX, ownZ = Rules.plotCenter(config, ownPlot)
local otherX, otherZ = Rules.plotCenter(config, ownPlot - 1)
local ledger = HatchCore.new(config)
local job = HatchCore.startHatch(ledger, ownPlot, 1, 100)
local depositGuardOk = string.find(itemsSource, "plotIndex ~= Plots.plotIndexAtPosition(root.Position)", 1, true) ~= nil
	and string.find(itemsSource, "if hooks.onDeposit then", 1, true) ~= nil
	and countIn(itemsSource, "hooks.onDeposit(") == 1
local startCalls = countIn(serverSource, "Hatch.start(")
local startInHook = string.find(serverSource, "Items.hooks.onDeposit = function(player: Player, zoneIndex: number)\n\tEconomy.deposit(player, zoneIndex)", 1, true) ~= nil
	and string.find(serverSource, "Hatch.start(player, zoneIndex, Plots.getIndex(player))", 1, true) ~= nil
local otherStartSites = countIn(hatchSource, "HatchCore.startHatch(")
check(
	"a hatch starts on deposit only in the owner's own plot: deposit checks own plot, one Hatch.start call in onDeposit, owner guard inside Hatch.start",
	depositGuardOk
		and startCalls == 1
		and startInHook
		and otherStartSites == 1
		and string.find(hatchSource, "if Plots.getOwner(plotIndex) ~= player then", 1, true) ~= nil
		and Rules.isInsidePlot(config, ownPlot, { X = ownX, Z = ownZ })
		and not Rules.isInsidePlot(config, ownPlot, { X = otherX, Z = otherZ })
		and job.variantId == config.units[1].id
		and HatchCore.pendingHatches(ledger, ownPlot) == 1
		and HatchCore.pendingHatches(ledger, ownPlot - 1) == 0,
	string.format("own plot %d centre (%.0f, %.0f) starts a hatch; plot %d does not; %d Hatch.start site", ownPlot, ownX, ownZ, ownPlot - 1, startCalls)
)

-- 3. 8 s timing: one rip at 7.4 s, one burst at 8.0 s, nothing extra.
local t0 = 100
local timingLedger = HatchCore.new(config)
local timedJob = HatchCore.startHatch(timingLedger, 1, 1, t0)
local beforeRip = HatchCore.tick(timingLedger, t0 + config.hatchTime - config.hatchRipSeconds - 0.01)
local atRip = HatchCore.tick(timingLedger, t0 + config.hatchTime - config.hatchRipSeconds)
local againRip = HatchCore.tick(timingLedger, t0 + config.hatchTime - config.hatchRipSeconds + 0.05)
local beforeEnd = HatchCore.tick(timingLedger, timedJob.endsAt - 0.01)
local atEnd = HatchCore.tick(timingLedger, timedJob.endsAt)
local afterEnd = HatchCore.tick(timingLedger, timedJob.endsAt + 1)
local remainingAtStart = HatchCore.remaining(timedJob, t0)
local remainingMid = HatchCore.remaining(timedJob, t0 + 5)
check(
	"hatch timing is 8 s: rip once at 7.4 s, burst once at 8.0 s, no extra events",
	#beforeRip == 0
		and #atRip == 1 and atRip[1].kind == "rip"
		and #againRip == 0
		and #beforeEnd == 0
		and #atEnd == 1 and atEnd[1].kind == "burst"
		and #afterEnd == 0
		and remainingAtStart == 8
		and remainingMid == 3
		and timedJob.endsAt - timedJob.startedAt == config.hatchTime
		and HatchCore.pendingHatches(timingLedger, 1) == 0,
	string.format("ends at %.1f s, rip at %.1f s, remaining 8 -> 0", timedJob.endsAt - t0, timedJob.ripAt - t0)
)

-- 4. Timer label and filling ring maths from config.
local labelStart = string.format(config.hatchLabel, Format.number(config, math.ceil(HatchCore.remaining(timedJob, t0))))
local labelMid = string.format(config.hatchLabel, Format.number(config, math.ceil(HatchCore.remaining(timedJob, t0 + 4.2))))
local segments = config.hatchRingSegments
local ringOk = HatchCore.ringLit(0, segments) == 0
	and HatchCore.ringLit(0.5, segments) == segments / 2
	and HatchCore.ringLit(1, segments) == segments
	and HatchCore.ringLit(-1, segments) == 0
	and HatchCore.ringLit(2, segments) == segments
	and HatchCore.ringLit(HatchCore.progress(timedJob, t0 + 4), segments) == segments / 2
check(
	"timer label reads HATCH 8 down through Format.number and the ring lights from 0 to 12 parts",
	labelStart == "HATCH 8" and labelMid == "HATCH 4" and ringOk
		and string.find(hatchSource, "config.hatchLabel", 1, true) ~= nil
		and string.find(hatchSource, "Format.number(config, math.ceil(HatchCore.remaining(job, now)))", 1, true) ~= nil
		and string.find(hatchSource, "HatchCore.ringLit(HatchCore.progress(job, now), config.hatchRingSegments)", 1, true) ~= nil,
	string.format("'%s', '%s', %d ring parts", labelStart, labelMid, segments)
)

-- 5. Income math per variant; unit income is added to item income and multiplier.
local shadow = config.units[1]
local noble = config.units[2]
local tower = config.units[3]
local oneEach = { [shadow.id] = 1, [noble.id] = 1, [tower.id] = 1 }
local oneEachRaw = shadow.incomePerSecond + noble.incomePerSecond + tower.incomePerSecond
local unitRaw = Rules.unitIncomePerSecond(config, oneEach)
local mixedUnits = { [shadow.id] = 3, [tower.id] = 2 }
local mixedRaw = 3 * shadow.incomePerSecond + 2 * tower.incomePerSecond
local mixedIncome = Rules.incomePerSecond(config, { [1] = 2 }, 1, 2, mixedUnits)
local expectedMixed = (2 * config.incomePerSecond[1] + mixedRaw) * config.rebirthMultiplier * (1 + config.upgradeIncomeBonus * 2)
local depositKept = string.find(economySource, "state.coins += price", 1, true) ~= nil
	and string.find(economySource, "state.items[zoneIndex] = (state.items[zoneIndex] or 0) + 1", 1, true) ~= nil
	and countIn(serverSource, "Economy.deposit(player, zoneIndex)") == 1
check(
	"unit income pays per variant, adds to item income and takes the rebirth and upgrade multiplier; the deposit coin payout stays",
	math.abs(unitRaw - oneEachRaw) < 1e-9
		and math.abs(mixedRaw - Rules.unitIncomePerSecond(config, mixedUnits)) < 1e-9
		and math.abs(mixedIncome - expectedMixed) < 1e-9
		and shadow.incomePerSecond ~= noble.incomePerSecond
		and noble.incomePerSecond ~= tower.incomePerSecond
		and depositKept
		and string.find(playerDataSource, "Rules.incomePerSecond(config, state.items, state.rebirths, state.upgrades, state.units)", 1, true) ~= nil,
	string.format("1 each = %g/s; 3 %s + 2 %s = %g/s; with items, 1 rebirth, 2 upgrades = %.2f/s", unitRaw, shadow.id, tower.id, mixedRaw, mixedIncome)
)

-- 6. Save normalize rule, version 3 bump, old saves load.
local wild = Rules.normalizeUnits(config, { [shadow.id] = 2.9, [noble.id] = 0, [tower.id] = -3, removed_variant = 4, bad = "x" })
local saved = Rules.unitsForSave(config, { [shadow.id] = 2, [tower.id] = 1, removed_variant = 9 })
local v1OldSave = { coins = 50, items = { 1 }, rebirths = 1, upgrades = 2, plotIndex = 0 }
local v2OldSave = { coins = 50, items = { 1 }, rebirths = 1, foundPacks = { "z1_solo" } }
local v1Units = Rules.normalizeUnits(config, v1OldSave.units)
local v2Units = Rules.normalizeUnits(config, v2OldSave.units)
local saveCodeOk = string.find(playerDataSource, "local SALE_VERSION", 1, true) == nil
	and string.find(playerDataSource, "local SAVE_VERSION = 3", 1, true) ~= nil
	and string.find(playerDataSource, "state.units = Rules.normalizeUnits(config, raw.units)", 1, true) ~= nil
	and string.find(playerDataSource, "units = Rules.unitsForSave(config, state.units)", 1, true) ~= nil
	and string.find(playerDataSource, "function PlayerData.addUnit(player: Player, variantId: string)", 1, true) ~= nil
	and string.find(playerDataSource, 'player:SetAttribute("Units", Rules.rigCountForUnits(config, state.units))', 1, true) ~= nil
check(
	"units normalize drops unknown or removed variants and bad counts; save version 3 loads old version 1 and 2 saves with no units",
	wild[shadow.id] == 2 and wild[noble.id] == nil and wild[tower.id] == nil and wild.removed_variant == nil and wild.bad == nil
		and saved[shadow.id] == 2 and saved[tower.id] == 1 and saved.removed_variant == nil
		and #Rules.normalizeUnits(config, nil) == 0
		and #Rules.normalizeUnits(config, "bad") == 0
		and next(v1Units) == nil
		and next(v2Units) == nil
		and saveCodeOk,
	string.format("2.9 -> %d, removed dropped; old saves give %d and %d units", wild[shadow.id], Rules.unitCount(v1Units), Rules.unitCount(v2Units))
)

-- 7. Cap: first 6 units get a rig, extra units still pay, saved rigs are capped.
local capLedger = HatchCore.new(config)
local spawnedCount = 0
local deniedCount = 0
for _ = 1, config.hatchMaxRigsPerPlot + 2 do
	if HatchCore.addUnit(capLedger, 1, tower.id) then
		spawnedCount += 1
	else
		deniedCount += 1
	end
end
local cappedUnits = { [shadow.id] = 4, [noble.id] = 4 }
local cappedVariants = Rules.unitRigVariants(config, cappedUnits)
local cappedExpected = {}
for _ = 1, 4 do
	table.insert(cappedExpected, shadow.id)
end
for _ = 1, 2 do
	table.insert(cappedExpected, noble.id)
end
local cappedVariantsOk = #cappedVariants == config.hatchMaxRigsPerPlot
for index, id in cappedExpected do
	if cappedVariants[index] ~= id then
		cappedVariantsOk = false
	end
end
local eightTower = { [tower.id] = 8 }
local capIncomeExpected = 8 * tower.incomePerSecond
check(
	"over the 6-rig cap extra units still pay income but get no rig; saved rigs are capped in config order",
	spawnedCount == config.hatchMaxRigsPerPlot
		and deniedCount == 2
		and HatchCore.rigCount(capLedger, 1) == config.hatchMaxRigsPerPlot
		and Rules.unitCount(eightTower) == 8
		and math.abs(Rules.unitIncomePerSecond(config, eightTower) - capIncomeExpected) < 1e-9
		and Rules.rigCountForUnits(config, eightTower) == config.hatchMaxRigsPerPlot
		and cappedVariantsOk,
	string.format("%d rigs spawned, %d refused; 8 units pay %g/s and show %d/%d", spawnedCount, deniedCount, capIncomeExpected, Rules.rigCountForUnits(config, eightTower), config.hatchMaxRigsPerPlot)
)

-- 8. Rig count on leave, rejoin and respawn, and no rig leak in server code.
local leaveLedger = HatchCore.new(config)
local savedUnits = { [shadow.id] = 5, [noble.id] = 3 }
local initialRigs = HatchCore.syncUnits(leaveLedger, 4, savedUnits)
HatchCore.startHatch(leaveLedger, 4, 1, 200)
local respawnAdded = HatchCore.syncUnits(leaveLedger, 4, savedUnits)
local rigsAfterRespawn = HatchCore.rigCount(leaveLedger, 4)
local clearedRigs, clearedHatches = HatchCore.clearPlot(leaveLedger, 4)
local rigsAfterLeave = HatchCore.rigCount(leaveLedger, 4)
local hatchesAfterLeave = HatchCore.pendingHatches(leaveLedger, 4)
local rejoinAdded = HatchCore.syncUnits(leaveLedger, 4, savedUnits)
local playerRemovingClear = string.find(serverSource, "Players.PlayerRemoving:Connect(function(player: Player)", 1, true) ~= nil
	and string.find(serverSource, "\tlocal plotIndex = Plots.getIndex(player)\n\tif plotIndex then\n\t\tHatch.clearPlot(plotIndex)\n\tend\n\tItems.lose(player, \"left\")", 1, true) ~= nil
local releaseClear = string.find(serverSource, "if Plots.release(player) and plotIndex then\n\t\tHatch.clearPlot(plotIndex)", 1, true) ~= nil
local syncCalls = countIn(serverSource, "Hatch.sync(player)")
local clearDestroys = string.find(hatchSource, "unit.model:Destroy()", 1, true) ~= nil
	and string.find(hatchSource, "visual.model:Destroy()", 1, true) ~= nil
	and countIn(hatchSource, "HatchCore.clearPlot(ledger, plotIndex)") == 1
check(
	"rig count stays right on leave, rejoin and respawn: 6 rigs, respawn adds none, leave clears all, rejoin rebuilds 6",
	#initialRigs == config.hatchMaxRigsPerPlot
		and #respawnAdded == 0
		and rigsAfterRespawn == config.hatchMaxRigsPerPlot
		and clearedRigs == config.hatchMaxRigsPerPlot
		and clearedHatches == 1
		and rigsAfterLeave == 0
		and hatchesAfterLeave == 0
		and #rejoinAdded == config.hatchMaxRigsPerPlot
		and HatchCore.rigCount(leaveLedger, 4) == config.hatchMaxRigsPerPlot
		and playerRemovingClear
		and releaseClear
		and syncCalls == 3
		and clearDestroys,
	string.format("8 saved units -> %d rigs; respawn +%d; leave clears %d rigs, %d hatches; rejoin +%d rigs; %d sync sites", #initialRigs, #respawnAdded, clearedRigs, clearedHatches, #rejoinAdded, syncCalls)
)

-- 9. Movement AI is throttled and targets stay inside the owner's plot.
local throttleOk = string.find(hatchSource, "config.hatchUnitWalkStep", 1, true) ~= nil
	and string.find(hatchSource, "moveAccum >= config.hatchUnitWalkStep", 1, true) ~= nil
	and string.find(hatchSource, "config.hatchUnitWalkSpeed * elapsed", 1, true) ~= nil
	and string.find(hatchSource, "RenderStepped", 1, true) == nil
	and countIn(hatchSource, "updateUnits(now, elapsed)") == 1
local targetOk = true
local maxX = config.plotSize.x / 2 - config.hatchUnitMargin
local maxZ = config.plotSize.z / 2 - config.hatchUnitMargin
for plotIndex = 1, config.plotCount do
	local cx, cz = Rules.plotCenter(config, plotIndex)
	for _, sx in { -1, 0, 1 } do
		for _, sz in { -1, 0, 1 } do
			if not Rules.isInsidePlot(config, plotIndex, { X = cx + sx * maxX, Z = cz + sz * maxZ }) then
				targetOk = false
			end
		end
	end
end
check(
	"walking AI is throttled to one step every hatchUnitWalkStep seconds (no RenderStepped loop) and every walk target stays inside the owner's plot",
	throttleOk and targetOk and config.hatchUnitWalkStep > 0 and config.hatchUnitWalkSpeed > 0,
	string.format("step %g s, speed %g studs/s, margin %g studs, %d plots", config.hatchUnitWalkStep, config.hatchUnitWalkSpeed, config.hatchUnitMargin, config.plotCount)
)

-- 10. R15 facing test for every unit variant (same standard R15 body, box accessories, variant tint only).
local BODY_NAMES = {
	"Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperLeg", "LeftLowerLeg",
	"LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local BODY_SET = {}
for _, name in BODY_NAMES do
	BODY_SET[name] = true
end
local JOINT_LINKS = {
	Root = { "HumanoidRootPart", "LowerTorso" },
	Waist = { "LowerTorso", "UpperTorso" },
	Neck = { "UpperTorso", "Head" },
	LeftShoulder = { "UpperTorso", "LeftUpperArm" },
	LeftElbow = { "LeftUpperArm", "LeftLowerArm" },
	LeftWrist = { "LeftLowerArm", "LeftHand" },
	RightShoulder = { "UpperTorso", "RightUpperArm" },
	RightElbow = { "RightUpperArm", "RightLowerArm" },
	RightWrist = { "RightLowerArm", "RightHand" },
	LeftHip = { "LowerTorso", "LeftUpperLeg" },
	LeftKnee = { "LeftUpperLeg", "LeftLowerLeg" },
	LeftAnkle = { "LeftLowerLeg", "LeftFoot" },
	RightHip = { "LowerTorso", "RightUpperLeg" },
	RightKnee = { "RightUpperLeg", "RightLowerLeg" },
	RightAnkle = { "RightLowerLeg", "RightFoot" },
}
local unitModels = roblox.deserializeModel(fs.readFile("assets/" .. WorldPlan.unitRigName() .. ".rbxm"))
local unitModel = unitModels[1]
local rigProblems = {}
local facingDetails = {}
local tintedCount = 0
for _, unit in config.units do
	local rig = unitModel:Clone()
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	local root = rig:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil then
		table.insert(rigProblems, tostring(unit.id) .. " has no Humanoid or HumanoidRootPart")
		continue
	end
	local tint = roblox.Color3.fromRGB(unit.color.r, unit.color.g, unit.color.b)
	local bodyCount = 0
	local meshCount = 0
	local accessoryCount = 0
	local joints = {}
	local names = {}
	for _, item in rig:GetDescendants() do
		if item.ClassName == "Motor6D" then
			table.insert(joints, item)
		elseif item:IsA("BasePart") then
			if item.Parent == rig and item ~= root then
				if BODY_SET[item.Name] then
					bodyCount += 1
					names[item.Name] = true
					if item.ClassName == "MeshPart" or (item.ClassName == "Part" and item:FindFirstChildOfClass("SpecialMesh") ~= nil) then
						meshCount += 1
					end
					-- Same tint rule Hatch.luau uses for body parts.
					item.Color = tint
				else
					table.insert(rigProblems, tostring(unit.id) .. " has an extra part " .. item.Name .. " on the body")
				end
			elseif item ~= root then
				accessoryCount += 1
				local node = item.Parent
				local inFolder = false
				while node ~= nil and node ~= rig do
					if node.Name == "Accessories" and node.Parent == rig then
						inFolder = true
					end
					node = node.Parent
				end
				if not inFolder or item.ClassName ~= "Part" then
					table.insert(rigProblems, tostring(unit.id) .. " accessory " .. item.Name .. " is not a box Part in Accessories")
				end
				if item.Name == "ShoulderPadLeft" or item.Name == "ShoulderPadRight" then
					item.Color = tint
				end
			end
		end
	end
	local tintedThis = 0
	for _, item in rig:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" then
			local isBodyPart = item.Parent == rig
			local isShoulderPad = item.Name == "ShoulderPadLeft" or item.Name == "ShoulderPadRight"
			if (isBodyPart or isShoulderPad) and item.Color == tint then
				tintedThis += 1
			end
		end
	end
	if unit.id == config.units[1].id then
		tintedCount = tintedThis
	end
	if bodyCount ~= 15 or meshCount ~= 15 then
		table.insert(rigProblems, string.format("%s body: %d parts, %d mesh", tostring(unit.id), bodyCount, meshCount))
	end
	local missing = {}
	for _, name in BODY_NAMES do
		if not names[name] then
			table.insert(missing, name)
		end
	end
	if #missing > 0 then
		table.insert(rigProblems, tostring(unit.id) .. " missing " .. table.concat(missing, ", "))
	end
	if #joints ~= 15 then
		table.insert(rigProblems, string.format("%s has %d Motor6D joints", tostring(unit.id), #joints))
	end
	local jointSeen = {}
	for _, joint in joints do
		local link = JOINT_LINKS[joint.Name]
		jointSeen[joint.Name] = true
		if link == nil or joint.Part0 == nil or joint.Part1 == nil or joint.Part0.Name ~= link[1] or joint.Part1.Name ~= link[2] then
			table.insert(rigProblems, tostring(unit.id) .. " joint " .. tostring(joint.Name) .. " is not a canonical R15 link")
		end
	end
	for name in JOINT_LINKS do
		if not jointSeen[name] then
			table.insert(rigProblems, tostring(unit.id) .. " missing joint " .. name)
		end
	end
	if accessoryCount > 10 or accessoryCount < 1 then
		table.insert(rigProblems, string.format("%s has %d accessory parts; keep 1 to 10", tostring(unit.id), accessoryCount))
	end
	local head = rig:FindFirstChild("Head")
	local torso = rig:FindFirstChild("UpperTorso")
	local dot = -2
	if head ~= nil and torso ~= nil then
		dot = head.CFrame.LookVector:Dot(torso.CFrame.LookVector)
	end
	if dot < 0.99 then
		table.insert(rigProblems, string.format("%s facing dot %.3f", tostring(unit.id), dot))
	end
	if tintedThis ~= 17 then
		table.insert(rigProblems, string.format("%s tinted %d parts, expected 15 body + 2 shoulder pads", tostring(unit.id), tintedThis))
	end
	table.insert(facingDetails, string.format("%s %.3f", tostring(unit.id), dot))
end
check(
	"R15 facing test passes for every unit variant: standard R15 body, 15 mesh parts, 15 Motor6D joints, box accessories, Head facing the torso",
	#rigProblems == 0 and #facingDetails == #config.units and tintedCount == 17,
	if #rigProblems == 0
		then string.format("template %s, %d variants, facing dot %s, %d tinted parts each", WorldPlan.unitRigName(), #config.units, table.concat(facingDetails, " / "), tintedCount)
		else table.concat(rigProblems, "; ")
)

-- 11. Sound and VFX cues reuse existing tables; a missing id skips the cue, never errors.
local cueProblems = {}
for _, key in { "hatchRipSound", "hatchBurstSound" } do
	local moment = config[key]
	if type(moment) ~= "string" or moment == "" or config.sounds[moment] == nil then
		table.insert(cueProblems, key .. " does not name an existing sound moment")
	end
end
if string.find(vfxSource, "function VFX.hatchRip(center: Vector3)", 1, true) == nil then
	table.insert(cueProblems, "VFX.hatchRip is missing")
end
if string.find(vfxSource, "function VFX.hatchBurst(center: Vector3)", 1, true) == nil then
	table.insert(cueProblems, "VFX.hatchBurst is missing")
end
if countIn(vfxSource, "cleanupLater(folder, duration + 0.1)") < 2 then
	table.insert(cueProblems, "hatch VFX do not clean up")
end
local skipOk = string.find(hatchSource, 'if type(slot) ~= "table" or type(slot.id) ~= "string" or slot.id == "" then', 1, true) ~= nil
	and countIn(hatchSource, "playCue(config.hatchRipSound)") == 1
	and countIn(hatchSource, "playCue(config.hatchBurstSound)") == 1
	and countIn(hatchSource, "VFX.hatchRip(") == 1
	and countIn(hatchSource, "VFX.hatchBurst(") == 1
-- An empty id in the sound controller plays nothing, logs once and never throws.
local silentSettings = {}
for moment, slot in config.sounds do
	silentSettings[moment] = table.clone(slot)
end
silentSettings[config.hatchRipSound].id = ""
local warnings = {}
local played = {}
local controller = SoundController.new(silentSettings, config.soundGroups, {
	warn = function(message: string)
		table.insert(warnings, message)
	end,
	ensureGroup = function(objectName: string, volume: number)
		return { name = objectName, volume = volume }
	end,
	newSound = function()
		return {}
	end,
	prepare = function()
		return true, nil
	end,
	play = function(sound: any)
		table.insert(played, sound)
		return true, nil
	end,
})
local cueOk, cuePlayed = pcall(function()
	return controller:play(config.hatchRipSound)
end)
check(
	"hatch rip and burst cues reuse the existing sound and VFX tables; a missing id or slot skips that cue and never errors",
	#cueProblems == 0 and skipOk and cueOk and cuePlayed == false and #played == 0 and #warnings == 1,
	string.format("rip '%s', burst '%s'; empty id played %d, warnings %d%s", config.hatchRipSound, config.hatchBurstSound, #played, #warnings, if #cueProblems > 0 then "; " .. table.concat(cueProblems, "; ") else "")
)

-- 12. HUD UNITS n/6 readout: navy glass, 14 px, inside safe area, clear of keep-outs and other widgets.
local unitsWidget = byName.UnitsLabel
local hudProblems = {}
local unitsRect = if unitsWidget ~= nil then resolveRect(unitsWidget, DESIGN_WIDTH, DESIGN_HEIGHT) else { x = -1, y = -1, w = 0, h = 0, x2 = 0, y2 = 0 }
if unitsWidget == nil then
	table.insert(hudProblems, "UnitsLabel is missing")
else
	if unitsWidget.group ~= "readout" or unitsWidget.text ~= config.hudText.units or unitsWidget.numeric ~= true then
		table.insert(hudProblems, "UnitsLabel kind, group, text or numeric flag is wrong")
	end
	if unitsWidget.textSize < MIN_TEXT then
		table.insert(hudProblems, "UnitsLabel text under 14 px")
	end
	local ratio = contrastRatio(unitsWidget.textColor, unitsWidget.background)
	if ratio < MIN_CONTRAST - 1e-6 then
		table.insert(hudProblems, string.format("UnitsLabel contrast %.2f:1", ratio))
	end
	if unitsRect.x < 0 or unitsRect.y < 0 or unitsRect.x2 > DESIGN_WIDTH or unitsRect.y2 > DESIGN_HEIGHT then
		table.insert(hudProblems, "UnitsLabel leaves the 812 x 375 safe area")
	end
	for _, keepout in layout.keepouts do
		local keepX = keepout.pos.xs * DESIGN_WIDTH + keepout.pos.xo
		local keepY = keepout.pos.ys * DESIGN_HEIGHT + keepout.pos.yo
		local keepRect = {
			x = keepX,
			y = keepY,
			x2 = keepX + keepout.size.wo,
			y2 = keepY + keepout.size.ho,
		}
		if overlaps(unitsRect, keepRect) then
			table.insert(hudProblems, "UnitsLabel overlaps the " .. keepout.name .. " keep-out")
		end
	end
	for _, widget in layout.widgets do
		if widget.name ~= "UnitsLabel" and widget.visible and widget.parent == nil and widget.kind ~= "panel" then
			if overlaps(unitsRect, resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)) then
				table.insert(hudProblems, "UnitsLabel overlaps " .. widget.name)
			end
		end
	end
end
local hudCodeOk = string.find(clientSource, 'player:GetAttribute("Units")', 1, true) ~= nil
	and string.find(clientSource, "Format.number(config, unitsShown)", 1, true) ~= nil
	and string.find(clientSource, "Format.number(config, config.hatchMaxRigsPerPlot)", 1, true) ~= nil
	and string.find(clientSource, 'player:GetAttributeChangedSignal(attributeName):Connect(refresh)', 1, true) ~= nil
	and string.find(clientSource, '"Units" }', 1, true) ~= nil
check(
	"HUD has one UNITS n/6 readout from config: navy glass, 14 px, contrast 4.5:1+, inside 812 x 375, clear of the thumbstick, jump and other widgets",
	#hudProblems == 0 and hudCodeOk,
	if #hudProblems == 0
		then string.format("UnitsLabel %gx%g at x=%.0f y=%.0f, %d px, contrast %.2f:1, text '%s'", unitsRect.w, unitsRect.h, unitsRect.x, unitsRect.y, unitsWidget.textSize, contrastRatio(unitsWidget.textColor, unitsWidget.background), string.format(config.hudText.units, Format.number(config, Rules.rigCountForUnits(config, eightTower)), Format.number(config, config.hatchMaxRigsPerPlot)))
		else table.concat(hudProblems, "; ")
)

-- 13. Units survive rebirth and rebirth does not touch them.
local rebirthState = { coins = config.rebirthCost + 5, items = { [1] = 2 }, rebirths = 0, units = { [shadow.id] = 2, [tower.id] = 1 } }
local unitsBefore = Rules.unitCount(rebirthState.units)
local nextState = Rules.rebirth(config, rebirthState)
local rebirthKeeps = nextState ~= nil
if nextState ~= nil then
	-- Same field copy Economy.rebirth does: coins, items, rebirths only.
	rebirthState.coins = nextState.coins
	rebirthState.items = nextState.items
	rebirthState.rebirths = nextState.rebirths
end
local unitsAfter = Rules.unitCount(rebirthState.units)
local incomeAfterRebirth = Rules.incomePerSecond(config, rebirthState.items, rebirthState.rebirths, 0, rebirthState.units)
local expectedRebirthIncome = Rules.unitIncomePerSecond(config, rebirthState.units) * config.rebirthMultiplier
check(
	"units survive rebirth: rebirth copies coins, items and rebirths only, and unit income then carries the rebirth multiplier",
	rebirthKeeps
		and rebirthState.rebirths == 1
		and unitsAfter == unitsBefore
		and rebirthState.units[shadow.id] == 2
		and rebirthState.units[tower.id] == 1
		and math.abs(incomeAfterRebirth - expectedRebirthIncome) < 1e-9
		and string.find(economySource, "units", 1, true) == nil,
	string.format("%d units before, %d after; unit income after rebirth %.2f/s", unitsBefore, unitsAfter, incomeAfterRebirth)
)

-- 14. Config validation rejects bad hatch and unit numbers.
local function configWith(mutator: (any) -> ())
	local copy = table.clone(config)
	copy.units = {}
	for index, unit in config.units do
		local unitCopy = table.clone(unit)
		unitCopy.color = table.clone(unit.color)
		copy.units[index] = unitCopy
	end
	mutator(copy)
	return copy
end
local zeroHatch = Rules.validateConfig(configWith(function(copy)
	copy.hatchTime = 0
end))
local badRip = Rules.validateConfig(configWith(function(copy)
	copy.hatchRipSeconds = copy.hatchTime
end))
local emptyUnits = Rules.validateConfig(configWith(function(copy)
	copy.units = {}
end))
local badUnitIncome = Rules.validateConfig(configWith(function(copy)
	copy.units[1].incomePerSecond = -1
end))
local badCue = Rules.validateConfig(configWith(function(copy)
	copy.hatchRipSound = "noSuchMoment"
end))
local badCap = Rules.validateConfig(configWith(function(copy)
	copy.hatchMaxRigsPerPlot = 1.5
end))
check(
	"config validation rejects a zero hatch time, rip at or past the end, no units, negative unit income, an unknown cue and a fractional cap",
	zeroHatch ~= nil
		and string.find(zeroHatch, "hatchTime must be positive", 1, true) ~= nil
		and badRip ~= nil and string.find(badRip, "hatchRipSeconds", 1, true) ~= nil
		and emptyUnits ~= nil and string.find(emptyUnits, "units must list at least one", 1, true) ~= nil
		and badUnitIncome ~= nil and string.find(badUnitIncome, "incomePerSecond must not be negative", 1, true) ~= nil
		and badCue ~= nil and string.find(badCue, "hatchRipSound", 1, true) ~= nil
		and badCap ~= nil and string.find(badCap, "hatchMaxRigsPerPlot", 1, true) ~= nil,
	tostring(zeroHatch)
)

print(string.format("PASS: %d hatch checks", checks))
