--[[
	rules.spec.luau — pure checks for the template config and rules.

	What: each check protects one default rule or number a player can feel.
	Run from the template folder:  lune run tests/rules.spec.luau
	These checks prove the default numbers and pure rules only. They do not
	prove Roblox engine behavior.
	Reads: config.luau and src/shared/Rules.luau.
	Calls: Rules.validateConfig, Rules.carrySpeed, Rules.plotCenter,
	Rules.zoneBounds, Rules.firstStealSeconds, Rules.escapeMarginSeconds,
	Rules.estimatedPartCount, Rules.itemsForSave, Rules.normalizeItems,
	Rules.incomePerSecond, Rules.incomeMultiplier, Rules.rebirthCost,
	Rules.canRebirth, Rules.rebirth, Rules.isInsidePlot. No Roblox APIs.
]]

local config = require("../config")
local Rules = require("../src/shared/Rules")

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
end

print("Steal-and-run template rules checks")

local problem = Rules.validateConfig(config)
check("config passes validation (protects: every later check gets sane settings)", problem == nil, problem)
check("7 plots of 30 x 26 studs (protects: plot row layout and centred spawn)", config.plotCount == 7 and config.plotSize.x == 30 and config.plotSize.z == 26)
check("zone count matches names, prices and income (protects: one label, price and rate per zone)", config.zoneCount == 3
	and #config.zoneNames == config.zoneCount
	and #config.prices == config.zoneCount
	and #config.incomePerSecond == config.zoneCount)
check("item name is the generic word pack (protects: free packs only, no brand words)", config.itemName == "pack")
check("no PvP rule is on (protects: no PvP)", config.allowPvp == false)

check("walk speed is 16 studs/s (protects: first-steal timing)", config.walkSpeed == 16)
check("carry slowdown factor is 0.8, so carry speed is 12.8 (protects: guardians can catch a carrier)", math.abs(Rules.carrySpeed(config) - 12.8) < 1e-9,
	string.format("%.2f studs/s", Rules.carrySpeed(config)))
check("guardian speed is at least guardianMinGap above the carry speed (protects: a chase can happen)", config.guardianSpeed >= Rules.carrySpeed(config) + config.guardianMinGap,
	string.format("%.2f vs %.2f studs/s", config.guardianSpeed, Rules.carrySpeed(config) + config.guardianMinGap))
check("guardian wake time is 0.4 s (protects: carrier gets a short head start)", config.wakeTime == 0.4)
check("one guardian per zone by default (protects: default chase count)", config.guardianCount == 1)
check("base lock time and session length are set (protects: quick rejoin keeps plot and session saves)", config.baseLockTime == 60 and config.sessionLength == 900)

local _, spawnZ = Rules.plotCenter(config, math.ceil(config.plotCount / 2))
local firstNestZ = Rules.zoneBounds(config, 1).nestZ
check("first nest is 32 to 48 studs from spawn (protects: first run is short)", firstNestZ - spawnZ >= 32 and firstNestZ - spawnZ <= 48,
	string.format("%.1f studs", firstNestZ - spawnZ))

local stealSeconds = Rules.firstStealSeconds(config)
check("first steal finishes under 60 seconds (protects: fast first loop)", stealSeconds < 60 and stealSeconds < config.firstStealTarget,
	string.format("%.2f s", stealSeconds))

for zoneIndex = 1, config.zoneCount do
	local margin = Rules.escapeMarginSeconds(config, zoneIndex)
	check(string.format("zone %d has escape margin in the linear model (protects: a skilled run can reach the safe line)", zoneIndex), margin > 0,
		string.format("margin %.2f s", margin))
end

check("part budget is 3,000 and the estimate fits (protects: map stays inside the part budget)", config.partBudget == 3000
	and Rules.estimatedPartCount(config) <= config.partBudget,
	string.format("%d parts", Rules.estimatedPartCount(config)))

local sparse = { [2] = 3, [3] = 1 }
local packed = Rules.itemsForSave(config, sparse)
check("save packs items into a dense array of zoneCount (protects: saved items keep their zone)", #packed == config.zoneCount
	and packed[1] == 0 and packed[2] == 3 and packed[3] == 1)
local fromPacked = Rules.normalizeItems(config, packed)
local fromStrings = Rules.normalizeItems(config, { ["1"] = 0, ["2"] = 3, ["3"] = 1 })
local fromSparse = Rules.normalizeItems(config, sparse)
local fromJunk = Rules.normalizeItems(config, { [1] = "x", [2] = -4, [3] = 2.9 })
check("load accepts dense arrays, string keys and numeric keys (protects: old saves load after a zone change)", fromPacked[1] == nil
	and fromPacked[2] == 3 and fromPacked[3] == 1
	and fromStrings[1] == nil and fromStrings[2] == 3 and fromStrings[3] == 1
	and fromSparse[1] == nil and fromSparse[2] == 3 and fromSparse[3] == 1)
check("load ignores junk item counts (protects: bad save data cannot crash or inflate income)", fromJunk[1] == nil and fromJunk[2] == nil and fromJunk[3] == 2)

local items = { [1] = 2, [2] = 1 }
local baseIncome = Rules.incomePerSecond(config, items, 0)
check("income adds each zone rate (protects: deposited items pay their own rate)", math.abs(baseIncome - 4) < 1e-9, string.format("%.2f coins/s", baseIncome))
local multiplier = Rules.incomeMultiplier(config, 2)
local rebirthIncome = Rules.incomePerSecond(config, items, 2)
check("income multiplier compounds (protects: rebirth raises income as documented)", math.abs(multiplier - 2.25) < 1e-9 and math.abs(rebirthIncome - 9) < 1e-9,
	string.format("x%.2f -> %.2f coins/s", multiplier, rebirthIncome))

check("cannot rebirth below the cost (protects: rebirth is not free)", not Rules.canRebirth(config, { coins = 99, items = items, rebirths = 0 }))
local firstCost = Rules.rebirthCost(config, 0)
local secondCost = Rules.rebirthCost(config, 1)
local thirdCost = Rules.rebirthCost(config, 2)
check("rebirth cost starts at rebirthCost and grows by rebirthCostGrowth each rebirth (protects: no fixed-price rebirth loop)", firstCost == config.rebirthCost
	and secondCost == math.floor(config.rebirthCost * config.rebirthCostGrowth + 0.5)
	and thirdCost > secondCost
	and secondCost > firstCost
	and Rules.rebirthCost(config, 10) > Rules.rebirthCost(config, 5) * 4,
	string.format("%d, %d, %d coins; 10 rebirths = %d", firstCost, secondCost, thirdCost, Rules.rebirthCost(config, 10)))
check("cannot rebirth below the grown cost at 1 rebirth (protects: the cost rises with the rebirth count)", not Rules.canRebirth(config, { coins = secondCost - 1, items = items, rebirths = 1 }))
local nextState = Rules.rebirth(config, { coins = secondCost + 25, items = items, rebirths = 1 })
check("rebirth pays the grown cost, clears items and adds one rebirth (protects: rebirth trade-off)", nextState ~= nil
	and nextState.coins == 25
	and nextState.rebirths == 2
	and next(nextState.items) == nil)
local cappedMultiplier = Rules.incomeMultiplier(config, 20)
check("rebirth income multiplier stops at rebirthMultiplierCap (protects: income cannot compound forever)", math.abs(cappedMultiplier - config.rebirthMultiplierCap) < 1e-9
	and math.abs(Rules.incomeMultiplier(config, 6) - config.rebirthMultiplierCap) < 1e-9
	and Rules.incomeMultiplier(config, 5) < cappedMultiplier,
	string.format("x%.2f at 5, x%.2f at 6 and 20 (cap %g)", Rules.incomeMultiplier(config, 5), cappedMultiplier, config.rebirthMultiplierCap))

local function configWith(mutator: (any) -> ())
	local copy = table.clone(config)
	mutator(copy)
	return copy
end
local badGrowth = Rules.validateConfig(configWith(function(copy)
	copy.rebirthCostGrowth = 0.9
end))
local badCap = Rules.validateConfig(configWith(function(copy)
	copy.rebirthMultiplierCap = 1
end))
check("config validation rejects rebirthCostGrowth below 1 and a cap below rebirthMultiplier (protects: sane rebirth curve)", badGrowth ~= nil
	and string.find(badGrowth, "rebirthCostGrowth", 1, true) ~= nil
	and badCap ~= nil
	and string.find(badCap, "rebirthMultiplierCap", 1, true) ~= nil,
	tostring(badGrowth or badCap))

local middlePlot = math.ceil(config.plotCount / 2)
local plotX, plotZ = Rules.plotCenter(config, middlePlot)
check("the middle plot is centred on x = 0 (protects: spawn stands on the middle plot)", plotX == 0)
check("plot bounds contain their centre and not the lane (protects: deposit works only on your own plot)", Rules.isInsidePlot(config, middlePlot, { X = plotX, Z = plotZ })
	and not Rules.isInsidePlot(config, middlePlot, { X = plotX, Z = 1 }))

print(string.format("PASS: %d checks", checks))
