--[[
	Rules — pure math and layout rules.

	What: carry speed, income, rebirth, upgrade ladder, plot and zone layout,
	part estimate and config validation. No Roblox APIs, so Lune tests the same
	functions the server runs. Every function takes config as its first argument.
	Reads: config passed in by the caller. No globals.
	Calls: no modules. Pure Luau math only.
]]

local Rules = {}

-- Sound setting keys: one 0 to 100 player control per SoundService group.
Rules.SOUND_GROUPS = { "effects", "rewards", "music" }
-- Player attribute that mirrors each saved sound setting.
Rules.SOUND_ATTRIBUTES = { effects = "SoundEffects", rewards = "SoundRewards", music = "SoundMusic" }

-- Clamp one saved or sent sound setting to soundMin..soundMax. A missing or
-- wrong value returns that group's default from soundDefaults.
function Rules.normalizeSoundSetting(config, key: string, value): number
	local default = config.soundDefaults[key]
	if type(value) ~= "number" or value ~= value then
		return default
	end
	local rounded = math.floor(value + 0.5)
	return math.clamp(rounded, config.soundMin, config.soundMax)
end

-- Load the three saved sound settings. Missing or wrong entries keep defaults.
function Rules.normalizeSoundSettings(config, raw): { [string]: number }
	local settings = {}
	for _, key in Rules.SOUND_GROUPS do
		settings[key] = Rules.normalizeSoundSetting(config, key, if type(raw) == "table" then raw[key] else nil)
	end
	return settings
end

-- Return a problem string when any of the three settings is missing or out of
-- range; nil when all three are valid whole numbers in soundMin..soundMax.
function Rules.validateSoundSettings(config, settings): string?
	if type(settings) ~= "table" then
		return "sound settings must be a table"
	end
	for _, key in Rules.SOUND_GROUPS do
		local value = settings[key]
		if type(value) ~= "number" or value ~= value then
			return "sound setting " .. key .. " is missing"
		end
		if value < config.soundMin or value > config.soundMax then
			return string.format("sound setting %s %g is outside %g to %g", key, value, config.soundMin, config.soundMax)
		end
	end
	return nil
end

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
-- plot, per zone floor, nest and 3 pack parts, and 12 ring parts per guardian.
-- All zone guardians use R15 rig templates cloned at run time; their parts are
-- not part of the planned static world count.
function Rules.estimatedPartCount(config): number
	local ringParts = config.zoneCount * config.guardianCount * 12
	return 5 + config.plotCount * 5 + config.zoneCount * 5 + ringParts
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
	if type(config.soundGroups) ~= "table" then
		return "soundGroups must be a table"
	end
	for _, key in Rules.SOUND_GROUPS do
		local group = config.soundGroups[key]
		if type(group) ~= "table" then
			return "sound group " .. key .. " is missing"
		end
		if type(group.volume) ~= "number" or group.volume ~= group.volume or group.volume < 0 or group.volume > 1 then
			return "sound group " .. key .. " volume must be in 0 to 1"
		end
	end
	if type(config.sounds) ~= "table" then
		return "sounds must be a table"
	end
	for moment, slot in config.sounds do
		if type(slot) ~= "table" then
			return "sound slot " .. tostring(moment) .. " must be a table"
		end
		if type(slot.volume) ~= "number" or slot.volume ~= slot.volume or slot.volume < 0 or slot.volume > 1 then
			return "sound " .. tostring(moment) .. " volume must be in 0 to 1"
		end
		if type(slot.group) ~= "string" or config.soundGroups[slot.group] == nil then
			return "sound " .. tostring(moment) .. " is missing a sound group"
		end
	end
	if type(config.soundDefaults) ~= "table" then
		return "soundDefaults must be a table"
	end
	if type(config.soundMin) ~= "number" or type(config.soundMax) ~= "number" or config.soundMin < 0 or config.soundMax > 100 or config.soundMin >= config.soundMax then
		return "soundMin and soundMax must be whole ranges inside 0 to 100"
	end
	if type(config.soundStep) ~= "number" or config.soundStep <= 0 then
		return "soundStep must be positive"
	end
	for _, key in Rules.SOUND_GROUPS do
		local default = config.soundDefaults[key]
		if type(default) ~= "number" or default < config.soundMin or default > config.soundMax then
			return "soundDefaults " .. key .. " must be in " .. tostring(config.soundMin) .. " to " .. tostring(config.soundMax)
		end
	end
	if config.allowPvp ~= false then
		return "allowPvp must stay false: this template has no PvP code"
	end
	return nil
end

return Rules
