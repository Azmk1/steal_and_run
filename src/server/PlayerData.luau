--[[
	PlayerData — per-player state, saving, loading and attributes.

	What: holds each player's state and saves loads and attributes. Saved shape:
	version, coins, items (zone index -> count), rebirths, upgrades, plotIndex,
	soundSettings (effects, rewards, music each 0 to 100). A failed load makes the
	session in-memory only; it never writes defaults over a real save. Missing or
	wrong saved sound settings fall back to config.soundDefaults. This starter has
	no session lock and no retry queue.
	Reads: config (plotCount, walkSpeed, carrySpeedFactor, incomePerSecond,
	rebirthMultiplier, upgrade settings, saveWaitSeconds, saveWaitStep,
	saveAllDeadline, saveAllStep); DataStore key player_<UserId>; player
	character Humanoid and
	HumanoidRootPart.
	Calls: DataStoreService:GetDataStore/GetAsync/SetAsync; Rules.normalizeItems,
	Rules.itemsForSave, Rules.incomePerSecond, Rules.carrySpeed,
	Rules.normalizeSoundSettings, Rules.normalizeSoundSetting.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))

local PlayerData = {}

local STORE_NAME = "StealRunTemplate"
local SAVE_VERSION = 1
local store = DataStoreService:GetDataStore(STORE_NAME)

export type State = {
	coins: number,
	items: { [number]: number },
	rebirths: number,
	upgrades: number,
	plotIndex: number,
	soundSettings: { [string]: number },
	carryingZone: number?,
	income: number,
	canSave: boolean,
	saving: boolean,
}

local states: { [Player]: State } = {}

local function defaultState(): State
	return {
		coins = 0,
		items = {},
		rebirths = 0,
		upgrades = 0,
		plotIndex = 0,
		soundSettings = Rules.normalizeSoundSettings(config, nil),
		carryingZone = nil,
		income = 0,
		canSave = true,
		saving = false,
	}
end

local function saveKey(player: Player): string
	return "player_" .. tostring(player.UserId)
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
	return state
end

function PlayerData.load(player: Player): State
	local ok, result = pcall(function()
		return store:GetAsync(saveKey(player))
	end)
	local state: State
	if ok then
		state = if result == nil then defaultState() else cleanSave(result)
	else
		warn(string.format("[PlayerData] load failed for %s: %s", player.Name, tostring(result)))
		state = defaultState()
		state.canSave = false
	end
	states[player] = state
	player:SetAttribute("SaveStatus", if state.canSave then "Saving on" else "Load failed: not saved")
	PlayerData.refresh(player)
	return state
end

function PlayerData.save(player: Player): boolean
	local state = states[player]
	if not state or not state.canSave then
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
	}
	local ok, err = pcall(function()
		store:SetAsync(saveKey(player), snapshot)
	end)
	state.saving = false
	if not ok then
		warn(string.format("[PlayerData] save failed for %s: %s", player.Name, tostring(err)))
		if player.Parent then
			player:SetAttribute("SaveStatus", "Save failed: next save will try again")
		end
		return false
	end
	if player.Parent then
		player:SetAttribute("SaveStatus", "Saving on")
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

function PlayerData.get(player: Player): State?
	return states[player]
end

function PlayerData.remove(player: Player)
	states[player] = nil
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
	state.income = Rules.incomePerSecond(config, state.items, state.rebirths, state.upgrades)
	player:SetAttribute("Coins", math.floor(state.coins))
	player:SetAttribute("Income", state.income)
	player:SetAttribute("Rebirths", state.rebirths)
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
