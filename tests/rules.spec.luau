--[[
	rules.spec.luau — pure checks for the template config and rules.

	Run from the template folder:  lune run tests/rules.spec.luau
	These checks prove the default numbers and pure rules only. They do not
	prove Roblox engine behavior.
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
check("config passes validation", problem == nil, problem)
check("7 plots of 30 x 26 studs", config.plotCount == 7 and config.plotSize.x == 30 and config.plotSize.z == 26)
check("zone count matches names, prices and income", config.zoneCount == 3
	and #config.zoneNames == config.zoneCount
	and #config.prices == config.zoneCount
	and #config.incomePerSecond == config.zoneCount)
check("item name is the generic word pack", config.itemName == "pack")
check("no PvP rule is on", config.allowPvp == false)

check("walk speed is 16 studs/s", config.walkSpeed == 16)
check("carry slowdown factor is 0.8, so carry speed is 12.8", math.abs(Rules.carrySpeed(config) - 12.8) < 1e-9,
	string.format("%.2f studs/s", Rules.carrySpeed(config)))
check("guardian speed is at least 2 above the carry speed", config.guardianSpeed >= Rules.carrySpeed(config) + 2,
	string.format("%.2f vs %.2f studs/s", config.guardianSpeed, Rules.carrySpeed(config) + 2))
check("guardian wake time is 0.4 s", config.wakeTime == 0.4)
check("one guardian per zone by default", config.guardianCount == 1)
check("base lock time and session length are set", config.baseLockTime == 60 and config.sessionLength == 900)

local _, spawnZ = Rules.plotCenter(config, math.ceil(config.plotCount / 2))
local firstNestZ = Rules.zoneBounds(config, 1).nestZ
check("first nest is 32 to 48 studs from spawn", firstNestZ - spawnZ >= 32 and firstNestZ - spawnZ <= 48,
	string.format("%.1f studs", firstNestZ - spawnZ))

local stealSeconds = Rules.firstStealSeconds(config)
check("first steal finishes under 60 seconds", stealSeconds < 60 and stealSeconds < config.firstStealTarget,
	string.format("%.2f s", stealSeconds))

for zoneIndex = 1, config.zoneCount do
	local margin = Rules.escapeMarginSeconds(config, zoneIndex)
	check(string.format("zone %d has escape margin in the linear model", zoneIndex), margin > 0,
		string.format("margin %.2f s", margin))
end

check("part budget is 3,000 and the estimate fits", config.partBudget == 3000
	and Rules.estimatedPartCount(config) <= config.partBudget,
	string.format("%d parts", Rules.estimatedPartCount(config)))

local sparse = { [2] = 3, [3] = 1 }
local packed = Rules.itemsForSave(config, sparse)
check("save packs items into a dense array of zoneCount", #packed == config.zoneCount
	and packed[1] == 0 and packed[2] == 3 and packed[3] == 1)
local fromPacked = Rules.normalizeItems(config, packed)
local fromStrings = Rules.normalizeItems(config, { ["1"] = 0, ["2"] = 3, ["3"] = 1 })
local fromSparse = Rules.normalizeItems(config, sparse)
local fromJunk = Rules.normalizeItems(config, { [1] = "x", [2] = -4, [3] = 2.9 })
check("load accepts dense arrays, string keys and numeric keys", fromPacked[1] == nil
	and fromPacked[2] == 3 and fromPacked[3] == 1
	and fromStrings[1] == nil and fromStrings[2] == 3 and fromStrings[3] == 1
	and fromSparse[1] == nil and fromSparse[2] == 3 and fromSparse[3] == 1)
check("load ignores junk item counts", fromJunk[1] == nil and fromJunk[2] == nil and fromJunk[3] == 2)

local items = { [1] = 2, [2] = 1 }
local baseIncome = Rules.incomePerSecond(config, items, 0)
check("income adds each zone rate", math.abs(baseIncome - 4) < 1e-9, string.format("%.2f coins/s", baseIncome))
local multiplier = Rules.incomeMultiplier(config, 2)
local rebirthIncome = Rules.incomePerSecond(config, items, 2)
check("income multiplier compounds", math.abs(multiplier - 2.25) < 1e-9 and math.abs(rebirthIncome - 9) < 1e-9,
	string.format("x%.2f -> %.2f coins/s", multiplier, rebirthIncome))

check("cannot rebirth below the cost", not Rules.canRebirth(config, { coins = 99, items = items, rebirths = 0 }))
local nextState = Rules.rebirth(config, { coins = 125, items = items, rebirths = 1 })
check("rebirth pays the cost, clears items and adds one rebirth", nextState ~= nil
	and nextState.coins == 25
	and nextState.rebirths == 2
	and next(nextState.items) == nil)

local plotX, plotZ = Rules.plotCenter(config, 4)
check("plot 4 is centred on x = 0", plotX == 0)
check("plot bounds contain their centre and not the lane", Rules.isInsidePlot(config, 4, { X = plotX, Z = plotZ })
	and not Rules.isInsidePlot(config, 4, { X = plotX, Z = 1 }))

print(string.format("PASS: %d checks", checks))
