--[[
	Rules — pure math and layout rules.

	What: carry speed, income, rebirth, upgrade ladder, plot and zone layout,
	part estimate, pack index rules, hatch and unit rules and config validation.
	No Roblox APIs, so Lune tests the same functions the server runs. Every
	function takes config as its first argument.
	Reads: config passed in by the caller. No globals.
	Calls: no modules. Pure Luau math only.
]]

local Rules = {}

-- The 15 standard R15 body parts, the same set the rig gate checks. Set on the
-- table after the function block below so tests and UnitLook read one list.
Rules.R15_BODY_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
-- Unit accessory limits, the same numbers the rig gate uses for accessories.
Rules.MIN_UNIT_ACCESSORY_SIZE = 0.5
Rules.MAX_UNIT_ACCESSORIES = 10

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
	local rebirthFactor = math.min(config.rebirthMultiplier ^ rebirths, config.rebirthMultiplierCap)
	return rebirthFactor * (1 + config.upgradeIncomeBonus * upgradeCount)
end

function Rules.incomePerSecond(config, items, rebirths: number, upgrades: number?, units): number
	local total = Rules.unitIncomePerSecond(config, units)
	for zoneIndex, count in items do
		local rate = config.incomePerSecond[zoneIndex]
		if rate and count > 0 then
			total += rate * count
		end
	end
	return total * Rules.incomeMultiplier(config, rebirths, upgrades)
end

-- Units: a deposited pack from zone N hatches variant ((N - 1) % #units) + 1.
-- A unit is saved as a count per stable variant id in a map (id -> count).
function Rules.unitVariantForZone(config, zoneIndex: number)
	if type(config.units) ~= "table" or #config.units < 1 or type(zoneIndex) ~= "number" then
		return nil
	end
	return config.units[((math.floor(zoneIndex) - 1) % #config.units) + 1]
end

function Rules.unitVariant(config, variantId: string)
	for _, variant in config.units or {} do
		if variant.id == variantId then
			return variant
		end
	end
	return nil
end

-- Load saved units. Unknown or removed variant ids are dropped and counts
-- become whole numbers of 1 or more. A nil or wrong saved value (an old save
-- with no units field) returns an empty map.
function Rules.normalizeUnits(config, raw): { [string]: number }
	local units = {}
	if type(raw) ~= "table" then
		return units
	end
	for _, variant in config.units or {} do
		local count = raw[variant.id]
		if type(count) == "number" and count > 0 then
			units[variant.id] = math.floor(count)
		end
	end
	return units
end

-- Save units as a map of known variant ids to whole counts.
function Rules.unitsForSave(config, units): { [string]: number }
	local saved = {}
	if type(units) ~= "table" then
		return saved
	end
	for _, variant in config.units or {} do
		local count = units[variant.id]
		if type(count) == "number" and count > 0 then
			saved[variant.id] = math.floor(count)
		end
	end
	return saved
end

-- Total units a player owns across every variant.
function Rules.unitCount(units): number
	local total = 0
	if type(units) ~= "table" then
		return total
	end
	for _, count in units do
		if type(count) == "number" and count > 0 then
			total += math.floor(count)
		end
	end
	return total
end

-- Unit income per second before the rebirth and upgrade multiplier. Every
-- owned unit pays, including units over the rig cap.
function Rules.unitIncomePerSecond(config, units): number
	local total = 0
	if type(units) ~= "table" then
		return total
	end
	for _, variant in config.units or {} do
		local count = units[variant.id]
		if type(count) == "number" and count > 0 then
			total += variant.incomePerSecond * count
		end
	end
	return total
end

-- Walking rigs a plot gets: the first hatchMaxRigsPerPlot units get a rig;
-- extra units still pay their income but get none.
function Rules.rigCountForUnits(config, units): number
	return math.min(Rules.unitCount(units), config.hatchMaxRigsPerPlot)
end

-- Variant ids for a plot's walking rigs, in config.units order, capped at
-- hatchMaxRigsPerPlot.
function Rules.unitRigVariants(config, units): { string }
	local list = {}
	if type(units) ~= "table" then
		return list
	end
	for _, variant in config.units or {} do
		local count = units[variant.id]
		if type(count) == "number" and count > 0 then
			for _ = 1, math.floor(count) do
				if #list >= config.hatchMaxRigsPerPlot then
					return list
				end
				table.insert(list, variant.id)
			end
		end
	end
	return list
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

-- Pack index: the collection of packs a player has found. Found ids are saved
-- as an array of pack ids. normalizeFoundPacks drops unknown ids, removes
-- duplicates and returns the list in config.packs order, so the saved and
-- shown order is stable. A nil or wrong saved value (an old save with no
-- found list) returns an empty list.
function Rules.normalizeFoundPacks(config, raw): { string }
	local list = {}
	if type(raw) ~= "table" or type(config.packs) ~= "table" then
		return list
	end
	local present = {}
	for key, value in pairs(raw) do
		if type(value) == "string" then
			present[value] = true
		elseif value == true and type(key) == "string" then
			present[key] = true
		end
	end
	for _, pack in config.packs do
		if present[pack.id] == true then
			table.insert(list, pack.id)
		end
	end
	return list
end

-- True when the pack id is in the normalized found list.
function Rules.isPackFound(found, packId: string): boolean
	if type(found) ~= "table" then
		return false
	end
	for _, id in found do
		if id == packId then
			return true
		end
	end
	return false
end

-- The next pack a zone nest can give: the first pack of that zone that is not
-- found yet, in config order. Returns nil when every pack of the zone is found.
function Rules.nextPackForZone(config, found, zoneIndex: number): string?
	for _, pack in config.packs do
		if pack.zone == zoneIndex and not Rules.isPackFound(found, pack.id) then
			return pack.id
		end
	end
	return nil
end

-- Mark one pack found from a zone nest. Returns the new normalized list and the
-- marked pack id, or the normalized list and nil when the zone has no unfound
-- pack. A pack is never added twice.
function Rules.markPackFound(config, found, zoneIndex: number): ({ string }, string?)
	local list = Rules.normalizeFoundPacks(config, found)
	local packId = Rules.nextPackForZone(config, list, zoneIndex)
	if packId == nil then
		return list, nil
	end
	table.insert(list, packId)
	return Rules.normalizeFoundPacks(config, list), packId
end

-- Number of INDEX panel pages for hudIndexPageSize rows per page (at least 1).
function Rules.indexPageCount(config, pageSize: number): number
	local count = #config.packs
	return math.max(1, math.ceil(count / pageSize))
end

function Rules.clampIndexPage(config, page: number, pageSize: number): number
	local pages = Rules.indexPageCount(config, pageSize)
	return math.clamp(math.floor(page), 1, pages)
end

-- One page of INDEX panel rows, in config.packs order (grouped by zone).
-- A found pack shows its title in its own colour; an unfound pack shows the
-- hidden text in hudColors.dim and its name never reaches the row.
function Rules.indexRows(config, found, page: number, pageSize: number)
	local list = Rules.normalizeFoundPacks(config, found)
	local current = Rules.clampIndexPage(config, page, pageSize)
	local first = (current - 1) * pageSize + 1
	local rows = {}
	for index = first, first + pageSize - 1 do
		local pack = config.packs[index]
		if pack ~= nil then
			local isFound = Rules.isPackFound(list, pack.id)
			table.insert(rows, {
				id = pack.id,
				zone = pack.zone,
				found = isFound,
				text = string.format(
					config.hudText.indexRow,
					config.zoneNames[pack.zone],
					if isFound then pack.name else config.hudText.indexHidden
				),
				color = if isFound then pack.color else config.hudColors.dim,
			})
		end
	end
	return rows, current
end

-- Coins the next rebirth costs at this rebirth count: rebirthCost grows by
-- rebirthCostGrowth per rebirth, rounded to a whole coin.
function Rules.rebirthCost(config, rebirths: number): number
	local count = math.max(0, math.floor(rebirths))
	return math.floor(config.rebirthCost * (config.rebirthCostGrowth ^ count) + 0.5)
end

function Rules.canRebirth(config, state): boolean
	return state.coins >= Rules.rebirthCost(config, state.rebirths)
end

-- Rebirth pays the grown cost, clears deposited items and adds one rebirth.
-- The income multiplier applies to income earned after the rebirth.
-- foundPacks is not part of this result: the index survives rebirth.
-- units is not part of this result either: units stay through rebirth.
function Rules.rebirth(config, state)
	if not Rules.canRebirth(config, state) then
		return nil
	end
	return {
		coins = state.coins - Rules.rebirthCost(config, state.rebirths),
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

-- Parts in the planned world: 5 fixed parts (base floor, 2 walls, safe line,
-- spawn), 5 per plot, 6 per zone (floor, border strip, nest and 3 pack parts),
-- 12 ring parts per guardian, 6 map-edge parts (2 lane end caps and 4 base
-- corner blocks) and sparse clutter (6 parts in zone 1, 4 in zone 2, 3 in each
-- later zone). All zone guardians use R15 rig templates cloned at run time;
-- their parts are not part of the planned static world count.
function Rules.estimatedPartCount(config): number
	local ringParts = config.zoneCount * config.guardianCount * 12
	local clutterParts = 0
	for zoneIndex = 1, config.zoneCount do
		if zoneIndex == 1 then
			clutterParts += 6
		elseif zoneIndex == 2 then
			clutterParts += 4
		else
			clutterParts += 3
		end
	end
	return 5 + config.plotCount * 5 + config.zoneCount * 6 + ringParts + 6 + clutterParts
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
	if type(config.rebirthCostGrowth) ~= "number" or config.rebirthCostGrowth < 1 then
		return "rebirthCostGrowth must be at least 1"
	end
	if type(config.rebirthMultiplierCap) ~= "number" or config.rebirthMultiplierCap < config.rebirthMultiplier then
		return "rebirthMultiplierCap must be at least rebirthMultiplier"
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
	if type(config.saveLockSeconds) ~= "number" or config.saveLockSeconds < config.saveInterval then
		return "saveLockSeconds must be at least saveInterval"
	end
	if type(config.saveLockWaitSeconds) ~= "number" or config.saveLockWaitSeconds <= 0 then
		return "saveLockWaitSeconds must be positive"
	end
	if type(config.saveLockAttempts) ~= "number" or config.saveLockAttempts < 1 or config.saveLockAttempts % 1 ~= 0 then
		return "saveLockAttempts must be a whole number of at least 1"
	end
	if type(config.saveRetrySeconds) ~= "number" or config.saveRetrySeconds <= 0 then
		return "saveRetrySeconds must be positive"
	end
	if type(config.saveRetryGrowth) ~= "number" or config.saveRetryGrowth < 1 then
		return "saveRetryGrowth must be at least 1"
	end
	if type(config.saveRetryMaxSeconds) ~= "number" or config.saveRetryMaxSeconds < config.saveRetrySeconds then
		return "saveRetryMaxSeconds must be at least saveRetrySeconds"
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
	if type(config.packs) ~= "table" or #config.packs < 1 then
		return "packs must list at least one pack"
	end
	local seenPackIds = {}
	for index, pack in config.packs do
		if type(pack) ~= "table" then
			return "packs entry " .. tostring(index) .. " must be a table"
		end
		if type(pack.id) ~= "string" or pack.id == "" or seenPackIds[pack.id] then
			return "every pack needs a unique non-empty id"
		end
		seenPackIds[pack.id] = true
		if type(pack.zone) ~= "number" or pack.zone < 1 or pack.zone > config.zoneCount or pack.zone % 1 ~= 0 then
			return "pack " .. pack.id .. " needs a whole zone inside 1 to zoneCount"
		end
		if type(pack.name) ~= "string" or pack.name == "" then
			return "pack " .. pack.id .. " needs a non-empty name"
		end
		if type(pack.color) ~= "table"
			or type(pack.color.r) ~= "number"
			or type(pack.color.g) ~= "number"
			or type(pack.color.b) ~= "number"
		then
			return "pack " .. pack.id .. " needs an rgb color"
		end
	end
	if config.allowPvp ~= false then
		return "allowPvp must stay false: this template has no PvP code"
	end
	if type(config.hatchTime) ~= "number" or config.hatchTime <= 0 then
		return "hatchTime must be positive"
	end
	if type(config.hatchRipSeconds) ~= "number" or config.hatchRipSeconds < 0 or config.hatchRipSeconds >= config.hatchTime then
		return "hatchRipSeconds must be from 0 up to hatchTime"
	end
	if type(config.hatchLabel) ~= "string" or string.find(config.hatchLabel, "%s", 1, true) == nil then
		return "hatchLabel must be a template with one %s for seconds left"
	end
	if type(config.hatchRingSegments) ~= "number" or config.hatchRingSegments < 4 or config.hatchRingSegments % 1 ~= 0 then
		return "hatchRingSegments must be a whole number of at least 4"
	end
	if type(config.hatchMaxRigsPerPlot) ~= "number" or config.hatchMaxRigsPerPlot < 0 or config.hatchMaxRigsPerPlot % 1 ~= 0 then
		return "hatchMaxRigsPerPlot must be a whole number of 0 or more"
	end
	if type(config.hatchUnitWalkSpeed) ~= "number" or config.hatchUnitWalkSpeed <= 0 then
		return "hatchUnitWalkSpeed must be positive"
	end
	if type(config.hatchUnitWalkStep) ~= "number" or config.hatchUnitWalkStep <= 0 then
		return "hatchUnitWalkStep must be positive"
	end
	if type(config.hatchUnitPauseMin) ~= "number" or type(config.hatchUnitPauseMax) ~= "number" or config.hatchUnitPauseMin < 0 or config.hatchUnitPauseMax < config.hatchUnitPauseMin then
		return "hatchUnitPauseMin and hatchUnitPauseMax must be 0 or more, with min at most max"
	end
	for _, soundKey in { "hatchRipSound", "hatchBurstSound" } do
		local moment = config[soundKey]
		if type(moment) ~= "string" then
			return soundKey .. " must be a sound moment name or an empty string"
		end
		if moment ~= "" and (type(config.sounds) ~= "table" or config.sounds[moment] == nil) then
			return soundKey .. " must name a sound slot in config.sounds or be empty"
		end
	end
	if type(config.units) ~= "table" or #config.units < 1 then
		return "units must list at least one unit variant"
	end
	local seenUnitIds = {}
	for index, unit in config.units do
		if type(unit) ~= "table" then
			return "units entry " .. tostring(index) .. " must be a table"
		end
		if type(unit.id) ~= "string" or unit.id == "" or seenUnitIds[unit.id] then
			return "every unit needs a unique non-empty id"
		end
		seenUnitIds[unit.id] = true
		if type(unit.name) ~= "string" or unit.name == "" then
			return "unit " .. unit.id .. " needs a non-empty name"
		end
		if type(unit.color) ~= "table"
			or type(unit.color.r) ~= "number"
			or type(unit.color.g) ~= "number"
			or type(unit.color.b) ~= "number"
		then
			return "unit " .. unit.id .. " needs an rgb color"
		end
		if type(unit.incomePerSecond) ~= "number" or unit.incomePerSecond < 0 then
			return "unit " .. unit.id .. " incomePerSecond must not be negative"
		end
		if type(unit.accessories) ~= "table" or #unit.accessories < 1 then
			return "unit " .. unit.id .. " needs at least one accessory"
		end
		if #unit.accessories > Rules.MAX_UNIT_ACCESSORIES then
			return "unit " .. unit.id .. " has more than " .. tostring(Rules.MAX_UNIT_ACCESSORIES) .. " accessories"
		end
		local seenAccessory = {}
		local bodySet = {}
		for _, bodyName in Rules.R15_BODY_PARTS do
			bodySet[bodyName] = true
		end
		for _, accessory in unit.accessories do
			if type(accessory) ~= "table" then
				return "unit " .. unit.id .. " accessory must be a table"
			end
			if type(accessory.name) ~= "string" or accessory.name == "" or seenAccessory[accessory.name] then
				return "unit " .. unit.id .. " needs a unique non-empty accessory name"
			end
			seenAccessory[accessory.name] = true
			if bodySet[accessory.name] then
				return "unit " .. unit.id .. " accessory " .. accessory.name .. " must not be a standard R15 body part name"
			end
			if type(accessory.weldTo) ~= "string" or not bodySet[accessory.weldTo] then
				return "unit " .. unit.id .. " accessory " .. accessory.name .. " must weld to a standard R15 body part"
			end
			if type(accessory.size) ~= "table" then
				return "unit " .. unit.id .. " accessory " .. accessory.name .. " needs a size"
			end
			for _, axis in { "x", "y", "z" } do
				local value = accessory.size[axis]
				if type(value) ~= "number" or value < Rules.MIN_UNIT_ACCESSORY_SIZE then
					return "unit " .. unit.id .. " accessory " .. accessory.name .. " must be at least " .. tostring(Rules.MIN_UNIT_ACCESSORY_SIZE) .. " studs on every axis"
				end
			end
			if type(accessory.offset) ~= "table"
				or type(accessory.offset.x) ~= "number"
				or type(accessory.offset.y) ~= "number"
				or type(accessory.offset.z) ~= "number"
			then
				return "unit " .. unit.id .. " accessory " .. accessory.name .. " needs an x, y, z offset"
			end
			if type(accessory.color) ~= "table"
				or type(accessory.color.r) ~= "number"
				or type(accessory.color.g) ~= "number"
				or type(accessory.color.b) ~= "number"
			then
				return "unit " .. unit.id .. " accessory " .. accessory.name .. " needs an rgb color"
			end
		end
	end
	return nil
end

return Rules
