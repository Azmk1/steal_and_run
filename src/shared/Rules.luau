--[[
	Rules — pure math and layout rules.

	What: carry speed, income, rebirth, upgrade ladder, plot and zone layout,
	part estimate and config validation. No Roblox APIs, so Lune tests the same
	functions the server runs. Every function takes config as its first argument.
	Reads: config passed in by the caller. No globals.
	Calls: no modules. Pure Luau math only.
]]

local Rules = {}

function Rules.carrySpeed(config): number
	return config.walkSpeed * config.carrySpeedFactor
end

function Rules.incomeMultiplier(config, rebirths: number, upgrades: number?): number
	local upgradeCount = upgrades or 0
	return config.rebirthMultiplier ^ rebirths * (1 + config.upgradeIncomeBonus * upgradeCount)
end

function Rules.incomePerSecond(config, items, rebirths: number, upgrades: number?): number
	local total = 0
	for zoneIndex, count in items do
		local rate = config.incomePerSecond[zoneIndex]
		if rate and count > 0 then
			total += rate * count
		end
	end
	return total * Rules.incomeMultiplier(config, rebirths, upgrades)
end

-- Save item counts as a dense array of length zoneCount so JSON keeps every
-- index. Load accepts dense arrays, string keys (JSON objects) and sparse maps.
function Rules.itemsForSave(config, items): { number }
	local packed = table.create(config.zoneCount, 0)
	for zoneIndex = 1, config.zoneCount do
		local count = items[zoneIndex]
		if type(count) == "number" and count > 0 then
			packed[zoneIndex] = math.floor(count)
		end
	end
	return packed
end

function Rules.normalizeItems(config, raw): { [number]: number }
	local items = {}
	if type(raw) ~= "table" then
		return items
	end
	for zoneIndex = 1, config.zoneCount do
		local count = raw[zoneIndex]
		if count == nil then
			count = raw[tostring(zoneIndex)]
		end
		if type(count) == "number" and count > 0 then
			items[zoneIndex] = math.floor(count)
		end
	end
	return items
end

function Rules.canRebirth(config, state): boolean
	return state.coins >= config.rebirthCost
end

-- Rebirth pays the cost, clears deposited items and adds one rebirth.
-- The income multiplier applies to income earned after the rebirth.
function Rules.rebirth(config, state)
	if not Rules.canRebirth(config, state) then
		return nil
	end
	return {
		coins = state.coins - config.rebirthCost,
		items = {},
		rebirths = state.rebirths + 1,
	}
end

function Rules.maxUpgrades(config): number
	return config.zoneCount * config.upgradeTiersPerZone
end

-- Upgrade ladder: level is the number of upgrades already owned (0 is the next
-- purchase). Tiers inside a zone group grow by upgradeCostGrowth. The first
-- tier of the next zone group costs upgradeZoneStep times the last tier before.
function Rules.upgradeCost(config, level: number): number?
	local tiers = config.upgradeTiersPerZone
	if level < 0 or level >= Rules.maxUpgrades(config) then
		return nil
	end
	local group = math.floor(level / tiers)
	local position = level % tiers
	local groupBase = config.upgradeBaseCost * ((config.upgradeCostGrowth ^ (tiers - 1)) * config.upgradeZoneStep) ^ group
	return math.floor(groupBase * (config.upgradeCostGrowth ^ position) + 0.5)
end

function Rules.canUpgrade(config, state): boolean
	local cost = Rules.upgradeCost(config, state.upgrades or 0)
	return cost ~= nil and state.coins >= cost
end

function Rules.plotWidth(config): number
	return config.plotCount * (config.plotSize.x + config.plotGap) + config.plotGap
end

function Rules.plotCenter(config, plotIndex: number): (number, number)
	local spacing = config.plotSize.x + config.plotGap
	local x = (plotIndex - (config.plotCount + 1) / 2) * spacing
	local z = -config.plotSize.z / 2 - config.plotGap
	return x, z
end

function Rules.isInsidePlot(config, plotIndex: number, position): boolean
	local x, z = Rules.plotCenter(config, plotIndex)
	return math.abs(position.X - x) <= config.plotSize.x / 2
		and math.abs(position.Z - z) <= config.plotSize.z / 2
end

-- Zones split the lane evenly. The nest sits at one quarter of its zone.
function Rules.zoneBounds(config, zoneIndex: number)
	local length = config.laneLength / config.zoneCount
	local startZ = (zoneIndex - 1) * length
	local endZ = zoneIndex * length
	return {
		startZ = startZ,
		endZ = endZ,
		length = length,
		nestZ = startZ + length * config.nestQuarter,
		name = config.zoneNames[zoneIndex],
	}
end

-- Seconds to run from the middle plot to the first nest and carry the item back.
function Rules.firstStealSeconds(config): number
	local middle = math.ceil(config.plotCount / 2)
	local _, spawnZ = Rules.plotCenter(config, middle)
	local nestZ = Rules.zoneBounds(config, 1).nestZ
	return (nestZ - spawnZ) / config.walkSpeed + nestZ / Rules.carrySpeed(config)
end

-- Linear chase model: carrier and guardian move on the lane toward the base.
-- The guardian starts guardianHomeOffset behind the nest and wakes after wakeTime.
function Rules.guardianCatchSeconds(config): number
	local carrierSpeed = Rules.carrySpeed(config)
	if config.guardianSpeed <= carrierSpeed then
		return math.huge
	end
	local gapAtWake = config.guardianHomeOffset + carrierSpeed * config.wakeTime
	local catchGap = math.max(0, gapAtWake - config.guardianCatchDistance)
	return config.wakeTime + catchGap / (config.guardianSpeed - carrierSpeed)
end

-- Positive means the carrier reaches the safe line before the guardian catches.
function Rules.escapeMarginSeconds(config, zoneIndex: number): number
	local nestZ = Rules.zoneBounds(config, zoneIndex).nestZ
	return Rules.guardianCatchSeconds(config) - nestZ / Rules.carrySpeed(config)
end

-- Parts in the planned world: base floor, 2 walls, safe line, spawn, 5 per
-- plot, per zone floor, nest and 3 pack parts, 12 ring parts per guardian, and
-- 5 box guardian parts per guardian in zones 2 and up. Zone 1 uses the R15 rig
-- asset (25 parts: 15 body, 1 root, 9 accessories) in place of the 5 box parts.
function Rules.estimatedPartCount(config): number
	local ringParts = config.zoneCount * config.guardianCount * 12
	local boxZoneCount = math.max(0, config.zoneCount - 1)
	local boxGuardianParts = boxZoneCount * config.guardianCount * 5
	return 5 + config.plotCount * 5 + config.zoneCount * 5 + ringParts + boxGuardianParts
end

function Rules.validateConfig(config): string?
	if type(config) ~= "table" then
		return "config must be a table"
	end
	if type(config.plotCount) ~= "number" or config.plotCount < 1 or config.plotCount % 1 ~= 0 then
		return "plotCount must be a whole number of at least 1"
	end
	if type(config.plotSize) ~= "table"
		or type(config.plotSize.x) ~= "number"
		or type(config.plotSize.z) ~= "number"
		or config.plotSize.x <= 0
		or config.plotSize.z <= 0
	then
		return "plotSize.x and plotSize.z must be positive numbers"
	end
	if type(config.laneLength) ~= "number" or config.laneLength <= 0 then
		return "laneLength must be a positive number"
	end
	if type(config.laneWidth) ~= "number" or config.laneWidth <= 0 then
		return "laneWidth must be a positive number"
	end
	if type(config.zoneCount) ~= "number" or config.zoneCount < 1 or config.zoneCount % 1 ~= 0 then
		return "zoneCount must be a whole number of at least 1"
	end
	if type(config.zoneNames) ~= "table" or #config.zoneNames ~= config.zoneCount then
		return "zoneNames must have one name per zone"
	end
	if type(config.prices) ~= "table" or #config.prices ~= config.zoneCount then
		return "prices must have one value per zone"
	end
	if type(config.incomePerSecond) ~= "table" or #config.incomePerSecond ~= config.zoneCount then
		return "incomePerSecond must have one value per zone"
	end
	for zoneIndex = 1, config.zoneCount do
		if type(config.zoneNames[zoneIndex]) ~= "string" or config.zoneNames[zoneIndex] == "" then
			return "zoneNames must be non-empty strings"
		end
		if type(config.prices[zoneIndex]) ~= "number" or config.prices[zoneIndex] < 0 then
			return "prices must be non-negative numbers"
		end
		if type(config.incomePerSecond[zoneIndex]) ~= "number" or config.incomePerSecond[zoneIndex] < 0 then
			return "incomePerSecond must be non-negative numbers"
		end
	end
	if type(config.itemName) ~= "string" or config.itemName == "" then
		return "itemName must be a non-empty string"
	end
	if type(config.plotGap) ~= "number" or config.plotGap < 0 then
		return "plotGap must not be negative"
	end
	if type(config.walkSpeed) ~= "number" or config.walkSpeed <= 0 then
		return "walkSpeed must be positive"
	end
	if type(config.pickupDistance) ~= "number" or config.pickupDistance <= 0 then
		return "pickupDistance must be positive"
	end
	if type(config.itemSize) ~= "number" or config.itemSize <= 0 then
		return "itemSize must be positive"
	end
	if type(config.carryHeight) ~= "number" or config.carryHeight < 0 then
		return "carryHeight must not be negative"
	end
	if type(config.itemRespawnTime) ~= "number" or config.itemRespawnTime < 0 then
		return "itemRespawnTime must not be negative"
	end
	if type(config.carrySpeedFactor) ~= "number" or config.carrySpeedFactor <= 0 or config.carrySpeedFactor > 1 then
		return "carrySpeedFactor must be in (0, 1]"
	end
	if type(config.guardianCount) ~= "number" or config.guardianCount < 1 or config.guardianCount % 1 ~= 0 then
		return "guardianCount must be a whole number of at least 1"
	end
	if type(config.guardianSpeed) ~= "number" or config.guardianSpeed < Rules.carrySpeed(config) + config.guardianMinGap then
		return "guardianSpeed must be at least " .. tostring(config.guardianMinGap) .. " above the carry speed"
	end
	if type(config.guardianHomeOffset) ~= "number" or config.guardianHomeOffset < 0 then
		return "guardianHomeOffset must not be negative"
	end
	if type(config.guardianCatchDistance) ~= "number" or config.guardianCatchDistance <= 0 then
		return "guardianCatchDistance must be positive"
	end
	if type(config.guardianSize) ~= "number" or config.guardianSize <= 0 then
		return "guardianSize must be positive"
	end
	if type(config.wakeTime) ~= "number" or config.wakeTime < 0 then
		return "wakeTime must not be negative"
	end
	local lastZone = Rules.zoneBounds(config, config.zoneCount)
	if lastZone.nestZ + config.guardianHomeOffset > config.laneLength then
		return "guardianHomeOffset puts the last guardian past the lane end"
	end
	if type(config.rebirthCost) ~= "number" or config.rebirthCost < 0 then
		return "rebirthCost must not be negative"
	end
	if type(config.rebirthMultiplier) ~= "number" or config.rebirthMultiplier < 1 then
		return "rebirthMultiplier must be at least 1"
	end
	if type(config.upgradeBaseCost) ~= "number" or config.upgradeBaseCost <= 0 then
		return "upgradeBaseCost must be positive"
	end
	if type(config.upgradeCostGrowth) ~= "number" or config.upgradeCostGrowth <= 0 then
		return "upgradeCostGrowth must be positive"
	end
	if type(config.upgradeZoneStep) ~= "number" or config.upgradeZoneStep < 1 then
		return "upgradeZoneStep must be at least 1"
	end
	if type(config.upgradeTiersPerZone) ~= "number" or config.upgradeTiersPerZone < 1 or config.upgradeTiersPerZone % 1 ~= 0 then
		return "upgradeTiersPerZone must be a whole number of at least 1"
	end
	if type(config.upgradeIncomeBonus) ~= "number" or config.upgradeIncomeBonus < 0 then
		return "upgradeIncomeBonus must not be negative"
	end
	if type(config.baseLockTime) ~= "number" or config.baseLockTime < 0 then
		return "baseLockTime must not be negative"
	end
	if type(config.sessionLength) ~= "number" or config.sessionLength <= 0 then
		return "sessionLength must be positive"
	end
	if type(config.saveInterval) ~= "number" or config.saveInterval <= 0 then
		return "saveInterval must be positive"
	end
	if config.allowPvp ~= false then
		return "allowPvp must stay false: this template has no PvP code"
	end
	return nil
end

return Rules
