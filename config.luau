--[[
	config.luau — one settings file for every number a player can feel.

	What: holds the game version and every gameplay, world, HUD and timing setting.
	Reads: nothing.
	Calls: nothing. Returns a frozen table. The server, client and tests require it.

	Change values here first. Use generic words only: item, pack, zone, guardian.
	All numbers are starting values, not measured facts. Test in Studio before
	you trust a feel or balance claim.
]]

local config = {
	-- Game version. This build is 0.6.3 and stays unpublished until 1.0.0.
	version = "0.6.3",

	-- Plots and lane
	plotCount = 7,
	plotSize = { x = 30, z = 26 },
	plotGap = 2,
	laneLength = 320,
	laneWidth = 24,
	zoneCount = 3,
	zoneNames = { "Zone 1", "Zone 2", "Zone 3" },
	-- nestQuarter: where the nest sits inside each zone, as a fraction of zone length.
	nestQuarter = 0.25,
	plotThickness = 0.6,
	plotLift = 0.3,
	plotSpawnHeight = 3,
	plotLabelHeight = 3,
	plotLabelWidth = 6,

	-- World look and fixed geometry
	baseFloorThickness = 1,
	safeLineThickness = 0.5,
	safeLineDepth = 1,
	safeLineLift = 0.25,
	safeLineLabelHeight = 3,
	safeLineLabelWidth = 8,
	spawnPlatformSize = 8,
	spawnPlatformThickness = 1,
	spawnPlatformLift = 0.6,
	nestSize = 8,
	nestThickness = 0.5,
	nestLift = 0.25,
	nestTopY = 0.5,
	nestLabelHeight = 4,
	nestLabelWidth = 12,
	labelMaxDistance = 400,
	labelTextStrokeTransparency = 0.25,

	-- Item and economy
	itemName = "pack",
	-- prices: coins added once when an item from that zone is deposited.
	prices = { 10, 30, 60 },
	-- incomePerSecond: coins per second for each deposited item from that zone.
	incomePerSecond = { 1, 2, 4 },
	itemRespawnTime = 5,
	rebirthCost = 100,
	rebirthMultiplier = 1.5,
	-- Income upgrade ladder: each level adds upgradeIncomeBonus to passive income.
	-- Tiers within a zone grow by upgradeCostGrowth; each zone step jumps by
	-- upgradeZoneStep and starts a new group of upgradeTiersPerZone tiers.
	upgradeBaseCost = 1000,
	upgradeCostGrowth = 1.35,
	upgradeZoneStep = 6,
	upgradeTiersPerZone = 2,
	upgradeIncomeBonus = 0.5,
	-- pickupSlack: extra studs allowed on top of pickupDistance in server checks.
	pickupSlack = 2,
	itemGhostTransparency = 0.65,
	maxIncomeStep = 5,

	-- Guardians: one per zone by default
	guardianCount = 1,
	-- guardianSpeed must be at least guardianMinGap above the carry speed.
	guardianSpeed = 15,
	guardianHomeOffset = 40,
	guardianCatchDistance = 3,
	wakeTime = 0.4,
	guardianSize = 4,
	guardianSpacing = 1,
	guardianMinGap = 2,
	guardianReturnDistance = 0.5,
	guardianSafeLineZ = 1,
	-- guardianClips: one shared clip map (one clip id per role) for all R15
	-- guardians. The clip table is docs/guardian_clips.json and the ids come
	-- from docs/guardian_asset_ids.json.
	guardianClips = {
		idle = "rbxassetid://75548162677739",
		wake = "rbxassetid://139503707780641",
		chase = "rbxassetid://98608705641126",
		strike = "rbxassetid://97699503611642",
		carry = "rbxassetid://108531676191817",
		run = "rbxassetid://99669465243878",
		celebrate = "rbxassetid://73169601368028",
	},

	-- Sound: three SoundService groups. Every sound volume is a multiplier
	-- over its group volume. The sound table is docs/sounds.json and
	-- tools/sound_check.py checks every moment has a slot, volume and group.
	soundGroups = {
		effects = { volume = 0.8 },
		rewards = { volume = 0.8 },
		music = { volume = 0.4 },
	},
	-- sounds: one entry per moment. id = "" is the silent fallback: the game
	-- plays nothing, logs once and carries on. playbackSpeed is 0.5 to 1.5.
	sounds = {
		packTake = { id = "rbxassetid://136768410009990", volume = 0.7, playbackSpeed = 1.0, group = "effects", looped = false },
		guardianWake = { id = "rbxassetid://77158894179904", volume = 0.8, playbackSpeed = 1.0, group = "effects", looped = false },
		caught = { id = "rbxassetid://79513100602056", volume = 0.85, playbackSpeed = 1.0, group = "effects", looped = false },
		deposit = { id = "rbxassetid://114535092735338", volume = 0.7, playbackSpeed = 1.0, group = "rewards", looped = false },
		rebirth = { id = "rbxassetid://122054384996740", volume = 0.8, playbackSpeed = 1.0, group = "rewards", looped = false },
		upgrade = { id = "rbxassetid://135840414346505", volume = 0.7, playbackSpeed = 1.0, group = "rewards", looped = false },
		music = { id = "rbxassetid://94687487041181", volume = 0.35, playbackSpeed = 1.0, group = "music", looped = true },
	},
	-- Player sound settings: one 0 to 100 control per group. 100 plays the
	-- group at its soundGroups volume; 0 mutes it. Saved with player data;
	-- a missing or wrong saved value falls back to the default. The panel
	-- opens from the SOUND button on the HUD.
	soundDefaults = { effects = 100, rewards = 100, music = 100 },
	soundMin = 0,
	soundMax = 100,
	soundStep = 10,

	-- Player movement and carries
	walkSpeed = 16,
	-- carrySpeedFactor is a multiplier: walk 16 x 0.8 = 12.8 studs/s.
	carrySpeedFactor = 0.8,
	pickupDistance = 8,
	itemSize = 4.2,
	carryHeight = 3,

	-- Times
	-- baseLockTime: seconds a plot stays reserved for its owner after they leave.
	baseLockTime = 60,
	-- sessionLength: seconds on the session clock; at zero the server saves everyone.
	sessionLength = 900,
	saveInterval = 60,
	timeSecondsPerMinute = 60,
	saveWaitSeconds = 5,
	saveWaitStep = 0.05,
	saveAllDeadline = 20,
	saveAllStep = 0.1,

	-- HUD layout and display (phone-first offsets in pixels and screen fractions)
	hudPanelTransparency = 0.15,
	hudPanelCorner = 12,
	hudButtonCorner = 14,
	hudEdgeInset = 12,
	hudTopHeight = 48,
	hudInfoWidthFraction = 0.68,
	hudSaveWidthFraction = 0.32,
	hudHintWidth = 360,
	hudHintHeight = 36,
	hudHintBottomOffset = 256,
	hudButtonBottomOffset = 72,
	hudButtonWidth = 170,
	hudButtonHeight = 52,
	hudButtonGap = 20,
	hudUpgradeBottomOffset = 136,
	hudDropBottomOffset = 196,
	hudDropWidth = 180,
	hudCenter = 0.5,
	hudNumberDecimals = 2,
	-- Sound settings panel: navy glass, 14 px text, 44 px touch targets.
	hudSoundButtonWidth = 96,
	hudSoundButtonHeight = 44,
	hudSoundButtonGap = 8,
	hudSoundPanelWidth = 250,
	hudSoundPanelPad = 12,
	hudSoundRowHeight = 48,
	hudSoundRowGap = 4,
	hudSoundLabelWidth = 80,
	hudSoundValueWidth = 44,
	hudSoundStepWidth = 44,
	hudSoundSlotGap = 4,
	hudSoundTextSize = 14,

	-- Rule: this starter has no PvP code. Keep false.
	allowPvp = false,

	-- Targets checked by tests/rules.spec.luau
	partBudget = 3000,
	firstStealTarget = 60,
}

table.freeze(config.plotSize)
table.freeze(config.zoneNames)
table.freeze(config.prices)
table.freeze(config.incomePerSecond)
table.freeze(config.guardianClips)
table.freeze(config.soundDefaults)
for _, group in config.soundGroups do
	table.freeze(group)
end
for _, sound in config.sounds do
	table.freeze(sound)
end
table.freeze(config.soundGroups)
table.freeze(config.sounds)
table.freeze(config)

return config
