--[[
	PlayerData — per-player state, saving, loading and attributes.

	What: holds each player's state and saves loads and attributes. Saved shape:
	version, coins, items (zone index -> count), rebirths, upgrades, plotIndex,
	soundSettings (effects, rewards, music each 0 to 100), foundPacks (array of
	pack ids from config.packs), units (variant id -> count from config.units)
	and lock (the session lock token and its time). A failed load makes the
	session in-memory only; it never writes defaults over a real save. Missing
	or wrong saved sound settings fall back to config.soundDefaults. Save
	version is 3: a version 1 save has no foundPacks or units and loads with an
	empty found list and no units; a version 2 save has foundPacks but no units
	and loads with no units. Both are written back as version 3 on the next
	save. foundPacks is a collection: it is only added to
	(PlayerData.markFound) and never cleared, including on rebirth. units are
	only added to (PlayerData.addUnit) and also stay through rebirth.
	Session lock: load writes a fresh lock token into the save with
	UpdateAsync and keeps it only when the record was free, had a stale lock,
	or already carried our token. A live lock from another server is waited out
	and never overwritten. Every write uses UpdateAsync and writes only when the
	stored token is ours. Failed writes go to a retry queue with backoff.
	PlayerData.releaseLock clears the lock only when it is ours; the server
	calls it on leave and on close. PlayerData.processRetryQueue runs from the
	server loop.
	Reads: config (plotCount, walkSpeed, carrySpeedFactor, incomePerSecond,
	rebirth settings, upgrade settings, units, hatchMaxRigsPerPlot,
	saveWaitSeconds, saveWaitStep, saveAllDeadline, saveAllStep,
	saveLockSeconds, saveLockWaitSeconds, saveLockAttempts, saveRetrySeconds,
	saveRetryGrowth, saveRetryMaxSeconds); DataStore key player_<UserId>;
	player character Humanoid and HumanoidRootPart.
	Calls: DataStoreService:GetDataStore/UpdateAsync; SaveLock.newLock,
	SaveLock.isHeldByOther, SaveLock.isOurs, SaveLock.withLock,
	SaveLock.withoutLock, SaveLock.retryDelay; Rules.normalizeItems,
	Rules.itemsForSave, Rules.incomePerSecond, Rules.carrySpeed,
	Rules.rebirthCost, Rules.normalizeSoundSettings, Rules.normalizeSoundSetting,
	Rules.normalizeFoundPacks, Rules.markPackFound, Rules.normalizeUnits,
	Rules.unitsForSave, Rules.rigCountForUnits, Rules.unitVariant; calls the
	found listener (foundPacks:FireClient to that player only) on load and when
	a pack is marked, and the units listener (unitsList:FireClient to that
	player only) on load, when a unit is added and when the client asks through
	PlayerData.sendUnits for a fresh UNITS panel list.
]]--

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("Rules"))
local SaveLock = require(Shared:WaitForChild("SaveLock"))

local PlayerData = {}

local STORE_NAME = "StealRunTemplate"
-- Save version 3 adds units. Version 1 saves load with foundPacks = {} and
-- no units; version 2 saves load with no units. The next save writes version 3.
local SAVE_VERSION = 3
local store = DataStoreService:GetDataStore(STORE_NAME)
local foundListener: ((Player, { string }) -> ())? = nil
local unitsListener: ((Player, { [string]: number }) -> ())? = nil

export type State = {
	coins: number,
	items: { [number]: number },
	rebirths: number,
	upgrades: number,
	plotIndex: number,
	soundSettings: { [string]: number },
	foundPacks: { string },
	units: { [string]: number },
	carryingZone: number?,
	income: number,
	canSave: boolean,
	saving: boolean,
}

type RetryEntry = {
	attempts: number,
	nextAt: number,
}

local states: { [Player]: State } = {}
local sessionTokens: { [Player]: string } = {}
local retryQueue: { [Player]: RetryEntry } = {}
local tokenCounter = 0

local function defaultState(): State
	return {
		coins = 0,
		items = {},
		rebirths = 0,
		upgrades = 0,
		plotIndex = 0,
		soundSettings = Rules.normalizeSoundSettings(config, nil),
		foundPacks = {},
		units = {},
		carryingZone = nil,
		income = 0,
		canSave = true,
		saving = false,
	}
end

local function saveKey(player: Player): string
	return "player_" .. tostring(player.UserId)
end

-- One unique token per session. The job id separates servers and the counter
-- separates sessions in the same server.
local function newToken(): string
	tokenCounter += 1
	return string.format("%s:%d:%d:%d", game.JobId, os.time(), math.floor(os.clock() * 1000), tokenCounter)
end

local function cleanSave(raw: any): State
	local state = defaultState()
	if type(raw) ~= "table" then
		return state
	end
	if type(raw.coins) == "number" and raw.coins >= 0 then
		state.coins = raw.coins
	end
	if type(raw.rebirths) == "number" and raw.rebirths >= 0 then
		state.rebirths = math.floor(raw.rebirths)
	end
	if type(raw.upgrades) == "number" and raw.upgrades >= 0 then
		state.upgrades = math.min(math.floor(raw.upgrades), Rules.maxUpgrades(config))
	end
	if type(raw.plotIndex) == "number" and raw.plotIndex >= 0 and raw.plotIndex <= config.plotCount then
		state.plotIndex = math.floor(raw.plotIndex)
	end
	state.items = Rules.normalizeItems(config, raw.items)
	state.soundSettings = Rules.normalizeSoundSettings(config, raw.soundSettings)
	state.foundPacks = Rules.normalizeFoundPacks(config, raw.foundPacks)
	state.units = Rules.normalizeUnits(config, raw.units)
	return state
end

function PlayerData.load(player: Player): State
	local token = newToken()
	local raw: any = nil
	local acquired = false
	local lastOutcome = "error"
	for attempt = 1, config.saveLockAttempts do
		local outcome = "error"
		local record: any = nil
		local ok, err = pcall(function()
			store:UpdateAsync(saveKey(player), function(current)
				if SaveLock.isHeldByOther(current, token, os.time(), config.saveLockSeconds) then
					outcome = "locked by another server"
					return nil
				end
				outcome = "acquired"
				record = current
				return SaveLock.withLock(current, token, os.time())
			end)
		end)
		if ok and outcome == "acquired" then
			acquired = true
			raw = record
			break
		end
		lastOutcome = if ok then outcome else tostring(err)
		if attempt < config.saveLockAttempts then
			task.wait(config.saveLockWaitSeconds)
		end
	end
	local state: State
	if acquired then
		sessionTokens[player] = token
		state = if raw == nil then defaultState() else cleanSave(raw)
	else
		warn(string.format("[PlayerData] load failed for %s: %s", player.Name, lastOutcome))
		state = defaultState()
		state.canSave = false
	end
	states[player] = state
	retryQueue[player] = nil
	player:SetAttribute("SaveStatus", if state.canSave then "Saving on" else "Load failed: not saved")
	PlayerData.refresh(player)
	if foundListener then
		foundListener(player, table.clone(state.foundPacks))
	end
	if unitsListener then
		unitsListener(player, Rules.unitsForSave(config, state.units))
	end
	return state
end

-- Add a failed write to the retry queue. The delay grows with each failure up
-- to saveRetryMaxSeconds and the server loop drains the queue.
local function addToRetryQueue(player: Player)
	local entry = retryQueue[player]
	local attempts = if entry ~= nil then entry.attempts + 1 else 1
	retryQueue[player] = {
		attempts = attempts,
		nextAt = os.clock() + SaveLock.retryDelay(config, attempts),
	}
end

function PlayerData.save(player: Player): boolean
	local state = states[player]
	if not state or not state.canSave then
		return false
	end
	local token = sessionTokens[player]
	if token == nil then
		return false
	end
	local waited = 0
	while state.saving and waited < config.saveWaitSeconds do
		task.wait(config.saveWaitStep)
		waited += config.saveWaitStep
	end
	if state.saving then
		warn(string.format("[PlayerData] save skipped for %s: another save is still running", player.Name))
		return false
	end
	if states[player] ~= state then
		return false
	end
	state.saving = true
	local wrote = false
	local ok, err = pcall(function()
		store:UpdateAsync(saveKey(player), function(current)
			wrote = false
			-- Only write when the lock token stored in the save is ours.
			if not SaveLock.isOurs(current, token) then
				return nil
			end
			local snapshot = {
				version = SAVE_VERSION,
				coins = state.coins,
				items = Rules.itemsForSave(config, state.items),
				rebirths = state.rebirths,
				upgrades = state.upgrades,
				plotIndex = state.plotIndex,
				soundSettings = {
					effects = state.soundSettings.effects,
					rewards = state.soundSettings.rewards,
					music = state.soundSettings.music,
				},
				foundPacks = table.clone(state.foundPacks),
				units = Rules.unitsForSave(config, state.units),
			}
			wrote = true
			return SaveLock.withLock(snapshot, token, os.time())
		end)
	end)
	state.saving = false
	if ok and not wrote then
		-- Another session took over our stale lock. Stop writing this session.
		state.canSave = false
		retryQueue[player] = nil
		warn(string.format("[PlayerData] save stopped for %s: session lock is not ours", player.Name))
		if player.Parent then
			player:SetAttribute("SaveStatus", "Save stopped: session lock lost")
		end
		return false
	end
	if not ok then
		warn(string.format("[PlayerData] save failed for %s: %s", player.Name, tostring(err)))
		if player.Parent then
			player:SetAttribute("SaveStatus", "Save failed: next save will try again")
		end
		addToRetryQueue(player)
		return false
	end
	retryQueue[player] = nil
	if player.Parent then
		player:SetAttribute("SaveStatus", "Saving on")
	end
	return true
end

-- Called from the server loop. Each queued player is retried once the backoff
-- time has passed; a success leaves the queue, a failure backs off again.
function PlayerData.processRetryQueue()
	local now = os.clock()
	for player, entry in retryQueue do
		local state = states[player]
		if state == nil or not state.canSave then
			retryQueue[player] = nil
		elseif now >= entry.nextAt then
			entry.nextAt = now + config.saveRetryMaxSeconds
			task.spawn(function()
				if PlayerData.save(player) and retryQueue[player] == entry then
					retryQueue[player] = nil
				end
			end)
		end
	end
end

-- Clear the session lock when the stored lock token is ours. Other saved
-- fields stay as they are. Called on leave and on close.
function PlayerData.releaseLock(player: Player): boolean
	local token = sessionTokens[player]
	if token == nil then
		return false
	end
	sessionTokens[player] = nil
	local ok, err = pcall(function()
		store:UpdateAsync(saveKey(player), function(current)
			if not SaveLock.isOurs(current, token) then
				return nil
			end
			return SaveLock.withoutLock(current)
		end)
	end)
	if not ok then
		warn(string.format("[PlayerData] lock release failed for %s: %s", player.Name, tostring(err)))
		return false
	end
	return true
end

function PlayerData.saveAll()
	local pending = 0
	for _, player in Players:GetPlayers() do
		local state = states[player]
		if state and state.canSave then
			pending += 1
			task.spawn(function()
				PlayerData.save(player)
				pending -= 1
			end)
		end
	end
	local deadline = os.clock() + config.saveAllDeadline
	while pending > 0 and os.clock() < deadline do
		task.wait(config.saveAllStep)
	end
end

-- Release every held session lock (server close). Bounded by saveAllDeadline.
function PlayerData.releaseAll()
	local pending = 0
	for _, player in Players:GetPlayers() do
		if sessionTokens[player] ~= nil then
			pending += 1
			task.spawn(function()
				PlayerData.releaseLock(player)
				pending -= 1
			end)
		end
	end
	local deadline = os.clock() + config.saveAllDeadline
	while pending > 0 and os.clock() < deadline do
		task.wait(config.saveAllStep)
	end
end

function PlayerData.get(player: Player): State?
	return states[player]
end

function PlayerData.remove(player: Player)
	states[player] = nil
	retryQueue[player] = nil
	sessionTokens[player] = nil
end

-- init.server sets this to foundPacks:FireClient so the found list reaches only
-- the player it belongs to.
function PlayerData.setFoundListener(listener: (Player, { string }) -> ())
	foundListener = listener
end

-- init.server sets this to unitsList:FireClient so the units per variant reach
-- only the player they belong to.
function PlayerData.setUnitsListener(listener: (Player, { [string]: number }) -> ())
	unitsListener = listener
end

-- Send the player's units per variant (known ids only) to that player through
-- the units listener. Called when the UNITS panel opens. Sends nothing for a
-- player with no state.
function PlayerData.sendUnits(player: Player)
	local state = states[player]
	if state == nil then
		return
	end
	if unitsListener then
		unitsListener(player, Rules.unitsForSave(config, state.units))
	end
end

-- Mark the next unfound pack of a zone as found at the moment a pack is taken.
-- Returns the pack id that was marked, or nil when the zone has no unfound pack
-- left or the player has no state. A pack is never counted twice, and this
-- fires nothing except the found-list update to that player.
function PlayerData.markFound(player: Player, zoneIndex: number): string?
	local state = states[player]
	if state == nil then
		return nil
	end
	local list, packId = Rules.markPackFound(config, state.foundPacks, zoneIndex)
	if packId == nil then
		return nil
	end
	state.foundPacks = list
	if foundListener then
		foundListener(player, table.clone(list))
	end
	return packId
end

-- Add one hatched unit of a known variant to the player. Unknown variant ids
-- are rejected. Unit income is refreshed at once; the units stay through
-- rebirth and are saved with the next save.
function PlayerData.addUnit(player: Player, variantId: string): number?
	local state = states[player]
	if state == nil or Rules.unitVariant(config, variantId) == nil then
		return nil
	end
	local count = (state.units[variantId] or 0) + 1
	state.units[variantId] = count
	if unitsListener then
		unitsListener(player, Rules.unitsForSave(config, state.units))
	end
	PlayerData.refresh(player)
	return count
end

function PlayerData.getHumanoid(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

function PlayerData.getRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function PlayerData.refresh(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.income = Rules.incomePerSecond(config, state.items, state.rebirths, state.upgrades, state.units)
	player:SetAttribute("Coins", math.floor(state.coins))
	player:SetAttribute("Income", state.income)
	player:SetAttribute("Units", Rules.rigCountForUnits(config, state.units))
	player:SetAttribute("Rebirths", state.rebirths)
	player:SetAttribute("RebirthCost", Rules.rebirthCost(config, state.rebirths))
	player:SetAttribute("UpgradeLevel", state.upgrades)
	player:SetAttribute("UpgradeCost", Rules.upgradeCost(config, state.upgrades) or 0)
	player:SetAttribute("Carrying", state.carryingZone ~= nil)
	player:SetAttribute("CarryingZone", state.carryingZone or 0)
	player:SetAttribute("SoundEffects", state.soundSettings.effects)
	player:SetAttribute("SoundRewards", state.soundSettings.rewards)
	player:SetAttribute("SoundMusic", state.soundSettings.music)
end

-- Set one player sound control (effects, rewards or music) to a value 0 to 100.
-- Wrong types and unknown keys are rejected; other values clamp to the range.
function PlayerData.setSoundSetting(player: Player, key: string, value): number?
	local state = states[player]
	if state == nil or type(key) ~= "string" or Rules.SOUND_GROUPS[key] == nil then
		return nil
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local clamped = Rules.normalizeSoundSetting(config, key, value)
	state.soundSettings[key] = clamped
	player:SetAttribute(Rules.SOUND_ATTRIBUTES[key], clamped)
	return clamped
end

function PlayerData.applySpeed(player: Player)
	local state = states[player]
	local humanoid = PlayerData.getHumanoid(player)
	if not state or not humanoid or humanoid.Health <= 0 then
		return
	end
	humanoid.WalkSpeed = if state.carryingZone ~= nil then Rules.carrySpeed(config) else config.walkSpeed
end

return PlayerData
