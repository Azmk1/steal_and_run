--[[
	economy.spec.luau — headless check for the first five minutes.

	What: simulates a solo player on the base plot who takes the nearest free
	pack (Zone 1), carries it home, deposits it, buys the next income upgrade
	when affordable, and repeats for a 15-minute session. Run 1 has no guardian
	catch; Run 2 has a guardian catch every 4th try. It prints the real numbers
	and fails if the first five minutes miss the pass bands kept in this file:
	first deposit by 60 s, first upgrade between 90 and 120 s, second zone
	(second upgrade-zone step) by 5 minutes, average session income rising each
	minute for the first 5 minutes, and the fair upgrade cost curve.
	Reads: config.luau and src/shared/Rules.luau.
	Calls: Rules.plotCenter, Rules.zoneBounds, Rules.carrySpeed, Rules.upgradeCost,
	Rules.maxUpgrades, Rules.incomePerSecond. Uses plain Luau math only, so it
	runs in Lune with no Roblox engine.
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

local SESSION_SECONDS = 900
local REPORT_MARKS = { 60, 180, 300 }
local MINUTE_MARKS = 5

local function simulate(catchEvery: number)
	local middlePlot = math.ceil(config.plotCount / 2)
	local _, spawnZ = Rules.plotCenter(config, middlePlot)
	local zone = Rules.zoneBounds(config, 1)
	local nestZ = zone.nestZ
	local forwardTime = (nestZ - spawnZ) / config.walkSpeed
	local tripTime = (nestZ - spawnZ) / config.walkSpeed + nestZ / Rules.carrySpeed(config)

	local wallet = 0
	local earned = 0
	local items = { [1] = 0 }
	local upgrades = 0
	local attempts = 0
	local nextFreeAt = 0
	local time = 0
	local firstDepositAt: number? = nil
	local firstUpgradeAt: number? = nil
	local secondZoneAt: number? = nil
	local snapshots: { [number]: { coins: number, income: number } } = {}
	local minuteEarned: { [number]: number } = {}
	for minute = 1, SESSION_SECONDS / 60 do
		minuteEarned[minute] = 0
	end

	local function incomeNow(): number
		return Rules.incomePerSecond(config, items, 0, upgrades)
	end

	local function noteSnapshots(t1: number, t2: number, walletAtStart: number, rate: number)
		for _, mark in REPORT_MARKS do
			if snapshots[mark] == nil and mark > t1 + 1e-9 and mark < t2 - 1e-9 then
				snapshots[mark] = { coins = walletAtStart + rate * (mark - t1), income = rate }
			end
		end
	end

	local function credit(t1: number, t2: number)
		local rate = incomeNow()
		local cursor = t1
		while cursor < t2 - 1e-9 do
			local minute = math.floor(cursor / 60) + 1
			local boundary = math.min(t2, minute * 60)
			local amount = rate * (boundary - cursor)
			earned += amount
			wallet += amount
			if minute <= #minuteEarned then
				minuteEarned[minute] += amount
			end
			cursor = boundary
		end
	end

	while time < SESSION_SECONDS - 1e-9 do
		for _, mark in REPORT_MARKS do
			if snapshots[mark] == nil and mark <= time + 1e-9 then
				snapshots[mark] = { coins = wallet, income = incomeNow() }
			end
		end

		-- The Zone 1 pack is nearest. Wait at the nest if its respawn has not
		-- finished by the time the player would arrive.
		local departAt = math.max(time, nextFreeAt - forwardTime)
		if departAt > time + 1e-9 then
			local rate = incomeNow()
			noteSnapshots(time, departAt, wallet, rate)
			credit(time, departAt)
			time = departAt
		end

		local endAt = time + tripTime
		local rate = incomeNow()
		noteSnapshots(time, endAt, wallet, rate)
		if endAt > SESSION_SECONDS then
			credit(time, SESSION_SECONDS)
			time = SESSION_SECONDS
			break
		end
		credit(time, endAt)
		local pickupAt = time + forwardTime
		nextFreeAt = pickupAt + config.itemRespawnTime
		attempts += 1
		local caught = catchEvery > 0 and attempts % catchEvery == 0
		if not caught then
			wallet += config.prices[1]
			earned += config.prices[1]
			local minute = math.floor((endAt - 1e-9) / 60) + 1
			if minute <= #minuteEarned then
				minuteEarned[minute] += config.prices[1]
			end
			items[1] += 1
			if firstDepositAt == nil then
				firstDepositAt = endAt
			end
		end

		-- Buy the cheapest (here: the only) income upgrade while affordable.
		while true do
			local cost = Rules.upgradeCost(config, upgrades)
			if cost == nil or wallet < cost then
				break
			end
			wallet -= cost
			upgrades += 1
			if firstUpgradeAt == nil then
				firstUpgradeAt = endAt
			end
			if secondZoneAt == nil and upgrades == config.upgradeTiersPerZone + 1 then
				secondZoneAt = endAt
			end
		end
		time = endAt
	end

	for _, mark in REPORT_MARKS do
		if snapshots[mark] == nil then
			snapshots[mark] = { coins = wallet, income = incomeNow() }
		end
	end

	local minuteAverages: { number } = {}
	for minute = 1, MINUTE_MARKS do
		table.insert(minuteAverages, minuteEarned[minute] / 60)
	end
	local rising = true
	for minute = 2, MINUTE_MARKS do
		if minuteAverages[minute] <= minuteAverages[minute - 1] then
			rising = false
		end
	end

	return {
		firstDepositAt = firstDepositAt,
		firstUpgradeAt = firstUpgradeAt,
		secondZoneAt = secondZoneAt,
		wallet = wallet,
		earned = earned,
		upgrades = upgrades,
		snapshots = snapshots,
		minuteAverages = minuteAverages,
		rising = rising,
	}
end

local function report(label: string, result)
	print(string.format("Economy simulation: %s", label))
	print(string.format("  time to first deposit: %.2f s", result.firstDepositAt or -1))
	print(string.format("  coins at 1, 3, 5 min: %.2f / %.2f / %.2f", result.snapshots[60].coins, result.snapshots[180].coins, result.snapshots[300].coins))
	print(string.format("  time to first upgrade: %.2f s", result.firstUpgradeAt or -1))
	print(string.format("  time to second zone (first Zone 2 upgrade step): %.2f s", result.secondZoneAt or -1))
	print(string.format("  income/s at 1, 3, 5 min: %.2f / %.2f / %.2f", result.snapshots[60].income, result.snapshots[180].income, result.snapshots[300].income))
	print(string.format("  total coins after 15 min: %.2f", result.wallet))
	print(string.format("  total coins earned after 15 min: %.2f", result.earned))
	print(string.format("  upgrades owned at 15 min: %d", result.upgrades))
	print(string.format(
		"  average income/s by minute 1-5: %.2f / %.2f / %.2f / %.2f / %.2f",
		result.minuteAverages[1],
		result.minuteAverages[2],
		result.minuteAverages[3],
		result.minuteAverages[4],
		result.minuteAverages[5]
	))
end

local function checkBands(label: string, result)
	check(
		string.format("%s: first deposit is by 60 s (protects: a new player sees the loop fast)", label),
		result.firstDepositAt ~= nil and result.firstDepositAt <= 60,
		string.format("%.2f s", result.firstDepositAt or -1)
	)
	check(
		string.format("%s: first upgrade is between 90 and 120 s (protects: the first goal lands after the loop is learned)", label),
		result.firstUpgradeAt ~= nil and result.firstUpgradeAt >= 90 and result.firstUpgradeAt <= 120,
		string.format("%.2f s", result.firstUpgradeAt or -1)
	)
	check(
		string.format("%s: second zone is reached by 5 minutes (protects: the ladder opens a second zone inside the first five minutes)", label),
		result.secondZoneAt ~= nil and result.secondZoneAt <= 300,
		string.format("%.2f s", result.secondZoneAt or -1)
	)
	check(
		string.format("%s: average session income rises every minute in the first five (protects: each minute feels better than the last)", label),
		result.rising,
		string.format(
			"%.2f / %.2f / %.2f / %.2f / %.2f",
			result.minuteAverages[1],
			result.minuteAverages[2],
			result.minuteAverages[3],
			result.minuteAverages[4],
			result.minuteAverages[5]
		)
	)
end

print("Steal-and-run template economy checks")

-- Fair curve: tier steps grow 1.17x to 1.5x; zone steps jump 5x to 10x.
local tierRatioMin = math.huge
local tierRatioMax = 0
local zoneRatioMin = math.huge
local zoneRatioMax = 0
local previousCost = Rules.upgradeCost(config, 0)
for level = 1, Rules.maxUpgrades(config) - 1 do
	local cost = Rules.upgradeCost(config, level)
	if cost and previousCost then
		local ratio = cost / previousCost
		if level % config.upgradeTiersPerZone == 0 then
			zoneRatioMin = math.min(zoneRatioMin, ratio)
			zoneRatioMax = math.max(zoneRatioMax, ratio)
		else
			tierRatioMin = math.min(tierRatioMin, ratio)
			tierRatioMax = math.max(tierRatioMax, ratio)
		end
	end
	previousCost = cost
end
check(
	"each upgrade tier costs 1.17x to 1.5x the one before (protects: the fair tier curve)",
	tierRatioMin >= 1.17 - 1e-9 and tierRatioMax <= 1.5 + 1e-9,
	string.format("range %.3fx to %.3fx", tierRatioMin, tierRatioMax)
)
check(
	"each upgrade zone step costs 5x to 10x the tier before (protects: the fair zone curve)",
	zoneRatioMin >= 5 - 1e-9 and zoneRatioMax <= 10 + 1e-9,
	string.format("range %.3fx to %.3fx", zoneRatioMin, zoneRatioMax)
)

local noCatch = simulate(0)
report("no guardian catch", noCatch)
checkBands("no catch", noCatch)

local catchEveryFour = simulate(4)
report("guardian catches 1 in 4 tries", catchEveryFour)
checkBands("catch 1 in 4", catchEveryFour)

print(string.format("PASS: %d economy checks", checks))
