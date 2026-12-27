--[[
	Economy — deposit payout, income per second and rebirth.

	What: deposit adds the zone's price in coins once and one item to the plot;
	income is the sum of deposited item rates times the rebirth multiplier;
	rebirth pays rebirthCost, clears deposited items and adds one rebirth.
	Reads: config (prices, incomePerSecond, rebirthCost, rebirthMultiplier,
	maxIncomeStep); PlayerData state; player attribute Coins.
	Calls: Rules.rebirth, PlayerData.get, PlayerData.refresh; sets player
	attribute Coins.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local PlayerData = require(script.Parent.PlayerData)

local Economy = {}

function Economy.deposit(player: Player, zoneIndex: number): boolean
	local state = PlayerData.get(player)
	if not state then
		return false
	end
	local price = config.prices[zoneIndex]
	if type(price) ~= "number" then
		return false
	end
	state.items[zoneIndex] = (state.items[zoneIndex] or 0) + 1
	state.coins += price
	PlayerData.refresh(player)
	return true
end

function Economy.rebirth(player: Player): boolean
	local state = PlayerData.get(player)
	if not state then
		return false
	end
	local nextState = Rules.rebirth(config, state)
	if not nextState then
		return false
	end
	state.coins = nextState.coins
	state.items = nextState.items
	state.rebirths = nextState.rebirths
	PlayerData.refresh(player)
	return true
end

function Economy.init()
	RunService.Heartbeat:Connect(function(dt: number)
		local step = math.min(dt, config.maxIncomeStep)
		for _, player in Players:GetPlayers() do
			local state = PlayerData.get(player)
			if state and state.income > 0 then
				state.coins += state.income * step
				local shown = math.floor(state.coins)
				if shown ~= (player:GetAttribute("Coins") or -1) then
					player:SetAttribute("Coins", shown)
				end
			end
		end
	end)
end

return Economy
