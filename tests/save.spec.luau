--[[
	save.spec.luau — session lock, retry queue and save safety checks.

	What: checks the pure SaveLock rules (lock token, live vs stale lock, lock
	ours, with/without lock copies, retry backoff) and checks the PlayerData
	and server source: every write uses UpdateAsync with the session lock, no
	GetAsync or SetAsync remains, save version stays 3, old saves load
	unchanged, the lock is released on leave and on BindToClose, and failed
	writes go to a retry queue.
	Reads: config.luau, src/shared/SaveLock.luau, src/server/PlayerData.luau,
	src/server/init.server.luau, src/client/init.client.luau.
	Calls: SaveLock.*, Rules.validateConfig. No Roblox APIs.
	Run: lune run tests/save.spec.luau
	Headless checks cannot prove real DataStore behavior or two live servers.
]]--

local fs = require("@lune/fs")
local config = require("../config")
local Rules = require("../src/shared/Rules")
local SaveLock = require("../src/shared/SaveLock")

local checks = 0

local function check(name: string, condition: boolean, detail: string?)
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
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

print("Steal-and-run template save safety checks")

local playerDataSource = fs.readFile("src/server/PlayerData.luau")
local serverSource = fs.readFile("src/server/init.server.luau")
local clientSource = fs.readFile("src/client/init.client.luau")

-- 1. Lock record shape and parsing.
local fresh = SaveLock.newLock("token-a", 1000)
local record = SaveLock.withLock(nil, "token-a", 1000)
check(
	"a lock is a token and a time; malformed locks read as no lock (protects: bad save data cannot block a load)",
	fresh.token == "token-a" and fresh.at == 1000
		and SaveLock.readLock(record) ~= nil
		and SaveLock.readLock(record).token == "token-a"
		and SaveLock.readLock(nil) == nil
		and SaveLock.readLock("bad") == nil
		and SaveLock.readLock({}) == nil
		and SaveLock.readLock({ lock = "bad" }) == nil
		and SaveLock.readLock({ lock = { token = "", at = 1 } }) == nil
		and SaveLock.readLock({ lock = { token = "x", at = "soon" } }) == nil,
	tostring(SaveLock.readLock(record).token)
)

-- 2. A live lock from another server is held; an old one is stale; our own is never held.
local held = SaveLock.withLock({ coins = 5 }, "other", 1000)
local lockSeconds = config.saveLockSeconds
check(
	"a fresh lock from another server is held, an expired lock is stale, and our own token is never held (protects: no overwrite of a live session)",
	SaveLock.isHeldByOther(held, "mine", 1000, lockSeconds)
		and SaveLock.isHeldByOther(held, "mine", 1000 + lockSeconds - 1, lockSeconds)
		and not SaveLock.isHeldByOther(held, "mine", 1000 + lockSeconds, lockSeconds)
		and not SaveLock.isHeldByOther(held, "mine", 1000 + lockSeconds + 500, lockSeconds)
		and not SaveLock.isHeldByOther(held, "other", 1000, lockSeconds)
		and not SaveLock.isHeldByOther({ coins = 5 }, "mine", 1000, lockSeconds),
	string.format("lock live for %d s", lockSeconds)
)

-- 3. isOurs gates every write.
check(
	"a save writes only when the stored token is ours (protects: no write under another session's lock)",
	SaveLock.isOurs(held, "other")
		and not SaveLock.isOurs(held, "mine")
		and not SaveLock.isOurs({ coins = 5 }, "other")
		and not SaveLock.isOurs(nil, "other")
)

-- 4. withLock and withoutLock keep every other field and never change the original.
local v1OldSave = { version = 1, coins = 50, items = { 1 }, rebirths = 1, upgrades = 2, plotIndex = 0 }
local v2OldSave = { version = 2, coins = 75, items = { 0, 2 }, rebirths = 1, foundPacks = { "z1_solo" } }
local newSave = { version = 3, coins = 90, items = { 1, 2, 0 }, rebirths = 2, upgrades = 3, plotIndex = 4, soundSettings = { effects = 80, rewards = 70, music = 60 }, foundPacks = { "z1_solo", "z2_tower" }, units = { shadow = 2 } }
local lockedV1 = SaveLock.withLock(v1OldSave, "mine", 500)
local lockedV2 = SaveLock.withLock(v2OldSave, "mine", 500)
local lockedNew = SaveLock.withLock(newSave, "mine", 500)
local releasedNew = SaveLock.withoutLock(lockedNew)
check(
	"locking adds only the lock field and releasing removes only it; version 1, 2 and 3 saves keep every saved field (protects: old saves load and save unchanged)",
	v1OldSave.lock == nil and v2OldSave.lock == nil and newSave.lock == nil
		and lockedV1.version == 1 and lockedV1.coins == 50 and lockedV1.rebirths == 1 and lockedV1.lock.token == "mine"
		and lockedV2.version == 2 and lockedV2.foundPacks[1] == "z1_solo" and lockedV2.lock.token == "mine"
		and lockedNew.version == 3 and lockedNew.units.shadow == 2 and lockedNew.foundPacks[2] == "z2_tower"
		and releasedNew.lock == nil
		and releasedNew.version == 3 and releasedNew.coins == 90 and releasedNew.units.shadow == 2
		and releasedNew.soundSettings.music == 60 and releasedNew.foundPacks[1] == "z1_solo"
		and lockedNew.lock.token == "mine",
	"v1, v2 and v3 records round trip through lock and release"
)

-- 5. Retry backoff grows and caps.
local firstDelay = SaveLock.retryDelay(config, 1)
local secondDelay = SaveLock.retryDelay(config, 2)
local thirdDelay = SaveLock.retryDelay(config, 3)
check(
	"retry delay starts at saveRetrySeconds, grows by saveRetryGrowth and stops at saveRetryMaxSeconds (protects: failed writes retry without hammering DataStore)",
	math.abs(firstDelay - config.saveRetrySeconds) < 1e-9
		and math.abs(secondDelay - config.saveRetrySeconds * config.saveRetryGrowth) < 1e-9
		and thirdDelay > secondDelay
		and math.abs(SaveLock.retryDelay(config, 30) - config.saveRetryMaxSeconds) < 1e-9
		and config.saveRetryMaxSeconds >= config.saveRetrySeconds,
	string.format("%g s, %g s, %g s, cap %g s", firstDelay, secondDelay, thirdDelay, SaveLock.retryDelay(config, 30))
)

-- 6. PlayerData source: UpdateAsync only, session lock, save version 3, retry queue.
local getAsyncSites = countIn(playerDataSource, "GetAsync(")
local setAsyncSites = countIn(playerDataSource, "SetAsync(")
local updateAsyncSites = countIn(playerDataSource, "store:UpdateAsync(")
local playerDataOk = getAsyncSites == 0
	and setAsyncSites == 0
	and updateAsyncSites == 3
	and string.find(playerDataSource, "local SAVE_VERSION = 3", 1, true) ~= nil
	and string.find(playerDataSource, "SaveLock.isHeldByOther(current, token, os.time(), config.saveLockSeconds)", 1, true) ~= nil
	and string.find(playerDataSource, "SaveLock.withLock(current, token, os.time())", 1, true) ~= nil
	and string.find(playerDataSource, "SaveLock.isOurs(current, token)", 1, true) ~= nil
	and string.find(playerDataSource, "SaveLock.withoutLock(current)", 1, true) ~= nil
	and string.find(playerDataSource, "function PlayerData.releaseLock(player: Player): boolean", 1, true) ~= nil
	and string.find(playerDataSource, "function PlayerData.releaseAll()", 1, true) ~= nil
	and string.find(playerDataSource, "function PlayerData.processRetryQueue()", 1, true) ~= nil
	and string.find(playerDataSource, "retryQueue[player] = {", 1, true) ~= nil
	and string.find(playerDataSource, 'player:SetAttribute("RebirthCost", Rules.rebirthCost(config, state.rebirths))', 1, true) ~= nil
check(
	"PlayerData loads and saves with UpdateAsync only, writes only under its own lock token, keeps save version 3, queues failed writes and can release the lock (protects: save safety)",
	playerDataOk,
	string.format("UpdateAsync sites %d, GetAsync %d, SetAsync %d", updateAsyncSites, getAsyncSites, setAsyncSites)
)

-- 7. Server releases the lock on leave and on close and drains the retry queue.
local leaving = string.find(
	serverSource,
	"\tItems.lose(player, \"left\")\n\tPlayerData.save(player)\n\tPlayerData.releaseLock(player)\n\tPlots.reserveOnLeave(player)",
	1,
	true
) ~= nil
local closing = string.find(
	serverSource,
	"\tPlayerData.saveAll()\n\tPlayerData.releaseAll()\nend)",
	1,
	true
) ~= nil
local studioClosing = string.find(serverSource, "\t\ttask.wait(1)\n\t\tPlayerData.releaseAll()\n\t\treturn", 1, true) ~= nil
check(
	"the server releases the session lock on leave and on BindToClose and drains the retry queue each second (protects: no stuck lock and no lost retry)",
	leaving
		and closing
		and studioClosing
		and countIn(serverSource, "PlayerData.releaseLock(player)") == 2
		and countIn(serverSource, "PlayerData.releaseAll()") == 2
		and countIn(serverSource, "PlayerData.processRetryQueue()") == 1
		and countIn(serverSource, "PlayerData.saveAll()") == 2,
	"leave release once, close release in both branches, retry queue in server loop"
)

-- 8. Config validation rejects bad lock and retry numbers.
local function configWith(mutator: (any) -> ())
	local copy = table.clone(config)
	mutator(copy)
	return copy
end
local badLockSeconds = Rules.validateConfig(configWith(function(copy)
	copy.saveLockSeconds = copy.saveInterval - 1
end))
local badLockAttempts = Rules.validateConfig(configWith(function(copy)
	copy.saveLockAttempts = 0
end))
local badRetryGrowth = Rules.validateConfig(configWith(function(copy)
	copy.saveRetryGrowth = 0.5
end))
local badRetryMax = Rules.validateConfig(configWith(function(copy)
	copy.saveRetryMaxSeconds = copy.saveRetrySeconds - 1
end))
check(
	"config validation rejects a lock shorter than saveInterval, zero lock attempts, retry growth below 1 and a retry cap below the first delay (protects: sane lock and retry settings)",
	badLockSeconds ~= nil and string.find(badLockSeconds, "saveLockSeconds", 1, true) ~= nil
		and badLockAttempts ~= nil and string.find(badLockAttempts, "saveLockAttempts", 1, true) ~= nil
		and badRetryGrowth ~= nil and string.find(badRetryGrowth, "saveRetryGrowth", 1, true) ~= nil
		and badRetryMax ~= nil and string.find(badRetryMax, "saveRetryMaxSeconds", 1, true) ~= nil,
	tostring(badLockSeconds or badLockAttempts or badRetryGrowth or badRetryMax)
)

-- 9. The client shows the grown rebirth cost from the server attribute.
check(
	"the HUD hint reads the grown rebirth cost from the RebirthCost attribute instead of the base cost (protects: the hint shows the real price)",
	countIn(clientSource, 'player:GetAttribute("RebirthCost")') == 1
		and countIn(clientSource, '"RebirthCost"') == 2
		and string.find(clientSource, "Format.number(config, rebirthCost)", 1, true) ~= nil
		and string.find(clientSource, "coins >= rebirthCost", 1, true) ~= nil,
	"RebirthCost attribute read once and subscribed once"
)

print(string.format("PASS: %d save safety checks", checks))
