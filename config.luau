--[[
	config.luau — every number a new game changes.

	Change values here first. Use generic words only: item, pack, zone, guardian.
	All numbers are starting values, not measured facts. Test in Studio before
	you trust a feel or balance claim.
]

local config = {
	-- Game version. This build is 0.1.0 and stays unpublished.
	version = "0.1.0",

	-- Plots and lane
	plotCount = 7,
	plotSize = { x = 30, z = 26 },
	plotGap = 2,
	laneLength = 320,
	laneWidth = 24,
	zoneCount = 3,
	zoneNames = { "Zone 1", "Zone 2", "Zone 3" },

	-- Item and economy
	itemName = "pack",
	-- prices: coins added once when an item from that zone is deposited.
	prices = { 10, 30, 60 },
	-- incomePerSecond: coins per second for each deposited item from that zone.
	incomePerSecond = { 1, 2, 4 },
	itemRespawnTime = 5,
	rebirthCost = 100,
	rebirthMultiplier = 1.5,

	-- Guardians: one per zone by default
	guardianCount = 1,
	-- guardianSpeed must be at least 2 above the carry speed.
	guardianSpeed = 15,
	guardianHomeOffset = 40,
	guardianCatchDistance = 3,
	wakeTime = 0.4,
	guardianSize = 4,

	-- Player movement and carries
	walkSpeed = 16,
	-- carrySpeedFactor is a multiplier: walk 16 x 0.8 = 12.8 studs/s.
	carrySpeedFactor = 0.8,
	pickupDistance = 8,
	itemSize = 2.5,
	carryHeight = 3,

	-- Times
	-- baseLockTime: seconds a plot stays reserved for its owner after they leave.
	baseLockTime = 60,
	-- sessionLength: seconds on the session clock; at zero the server saves everyone.
	sessionLength = 900,
	saveInterval = 60,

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
table.freeze(config)

return config
