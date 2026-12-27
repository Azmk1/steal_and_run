--[[
	Plots — claim, release and reserve a plot.

	What: one plot per player. Claim picks the saved plot if it is open, else a
	free one. Release frees the plot at once; drop a carried item first. Leaving
	reserves the plot for baseLockTime seconds so a quick rejoin gets it back.
	Reads: config (plotCount, baseLockTime, plotSpawnHeight); World plots;
	PlayerData state; player character.
	Calls: Rules.plotCenter, Rules.isInsidePlot, PlayerData.get; sets player
	attributes Plot.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local config = require(ReplicatedStorage:WaitForChild("Config"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local PlayerData = require(script.Parent.PlayerData)

local Plots = {}

type Plot = {
	index: number,
	label: TextLabel,
	owner: Player?,
	reservedFor: number?,
	lockedUntil: number,
}

local plots: { [number]: Plot } = {}
local plotOf: { [Player]: number } = {}

local function updatePlot(plot: Plot)
	local text = "Free"
	if plot.owner ~= nil then
		text = plot.owner.DisplayName
	elseif plot.reservedFor ~= nil and os.clock() < plot.lockedUntil then
		text = "Reserved"
	end
	plot.label.Text = string.format("PLOT %d - %s", plot.index, string.upper(text))
end

local function openFor(plot: Plot, player: Player, now: number): boolean
	if plot.owner ~= nil then
		return false
	end
	if plot.reservedFor == nil or plot.reservedFor == player.UserId then
		return true
	end
	return now >= plot.lockedUntil
end

local function assign(player: Player, plot: Plot, state: PlayerData.State)
	plot.owner = player
	plot.reservedFor = nil
	plot.lockedUntil = 0
	plotOf[player] = plot.index
	state.plotIndex = plot.index
	updatePlot(plot)
	player:SetAttribute("Plot", plot.index)
end

function Plots.init(world)
	for index, data in world.plots do
		local plot: Plot = {
			index = index,
			label = data.label,
			owner = nil,
			reservedFor = nil,
			lockedUntil = 0,
		}
		plots[index] = plot
		updatePlot(plot)
	end

	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for _, plot in plots do
				if plot.owner == nil and plot.reservedFor ~= nil and now >= plot.lockedUntil then
					plot.reservedFor = nil
					plot.lockedUntil = 0
					updatePlot(plot)
				end
			end
		end
	end)
end

function Plots.claim(player: Player): boolean
	local state = PlayerData.get(player)
	if not state then
		return false
	end
	if plotOf[player] ~= nil then
		return true
	end
	local now = os.clock()
	local preferred = plots[state.plotIndex]
	if preferred and openFor(preferred, player, now) then
		assign(player, preferred, state)
		return true
	end
	for index = 1, config.plotCount do
		local plot = plots[index]
		if plot and openFor(plot, player, now) then
			assign(player, plot, state)
			return true
		end
	end
	player:SetAttribute("Plot", 0)
	return false
end

function Plots.release(player: Player): boolean
	local state = PlayerData.get(player)
	local index = plotOf[player]
	if not state or not index then
		return false
	end
	if state.carryingZone ~= nil then
		return false
	end
	local plot = plots[index]
	if plot then
		plot.owner = nil
		plot.reservedFor = nil
		plot.lockedUntil = 0
		updatePlot(plot)
	end
	plotOf[player] = nil
	state.plotIndex = 0
	player:SetAttribute("Plot", 0)
	return true
end

function Plots.reserveOnLeave(player: Player)
	local index = plotOf[player]
	if not index then
		return
	end
	plotOf[player] = nil
	local plot = plots[index]
	if plot then
		plot.owner = nil
		plot.reservedFor = player.UserId
		plot.lockedUntil = os.clock() + config.baseLockTime
		updatePlot(plot)
	end
end

function Plots.teleportToPlot(player: Player): boolean
	local index = plotOf[player]
	local character = player.Character
	if not index or not character then
		return false
	end
	local x, z = Rules.plotCenter(config, index)
	character:PivotTo(CFrame.new(x, config.plotSpawnHeight, z))
	return true
end

function Plots.getIndex(player: Player): number?
	return plotOf[player]
end

-- Current owner of a plot, or nil when the plot is free or reserved.
function Plots.getOwner(index: number): Player?
	local plot = plots[index]
	if plot ~= nil then
		return plot.owner
	end
	return nil
end

function Plots.plotIndexAtPosition(position: Vector3): number?
	for index = 1, config.plotCount do
		if Rules.isInsidePlot(config, index, position) then
			return index
		end
	end
	return nil
end

return Plots
