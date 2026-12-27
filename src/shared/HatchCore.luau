--[[
	HatchCore — pure hatch and unit-rig ledger, no Roblox APIs.

	What: the testable bookkeeping behind src/server/Hatch.luau. Each plot holds
	its pending hatch jobs (zone, variant, start, rip and end times) and the
	list of walking unit rigs that actually exist on it. startHatch adds a job
	that ends at now + config.hatchTime and rips at hatchRipSeconds before that.
	tick advances the clock and returns rip and burst events once each. addUnit
	adds one rig while the plot is under config.hatchMaxRigsPerPlot and returns
	false over the cap (the unit still pays income through PlayerData). syncUnits
	rebuilds the rig list from saved unit counts, capped, and never duplicates on
	a second call. clearPlot removes a plot's rigs and pending hatches.
	Reads: config passed to HatchCore.new and stored on the ledger; Rules.
	Calls: Rules.unitVariantForZone, Rules.unitRigVariants. Pure Luau only.
]]--

local Rules = require("./Rules")

local HatchCore = {}

function HatchCore.new(config)
	return { config = config, plots = {} }
end

local function plotState(ledger, plotIndex: number)
	local plot = ledger.plots[plotIndex]
	if plot == nil then
		plot = { rigs = {}, hatches = {} }
		ledger.plots[plotIndex] = plot
	end
	return plot
end

-- Start one hatch on a plot for a pack from zoneIndex. Returns the job table.
-- The job ends config.hatchTime after now and rips hatchRipSeconds before the end.
function HatchCore.startHatch(ledger, plotIndex: number, zoneIndex: number, now: number)
	local config = ledger.config
	local variant = Rules.unitVariantForZone(config, zoneIndex)
	assert(variant ~= nil, "no unit variant for zone " .. tostring(zoneIndex))
	local job = {
		zoneIndex = zoneIndex,
		variantId = variant.id,
		startedAt = now,
		ripAt = now + config.hatchTime - config.hatchRipSeconds,
		endsAt = now + config.hatchTime,
		ripped = false,
	}
	table.insert(plotState(ledger, plotIndex).hatches, job)
	return job
end

-- Seconds left on a hatch job (never below 0).
function HatchCore.remaining(job, now: number): number
	return math.max(0, job.endsAt - now)
end

-- Hatch fill from 0 to 1.
function HatchCore.progress(job, now: number): number
	local total = job.endsAt - job.startedAt
	if total <= 0 then
		return 1
	end
	return math.clamp((now - job.startedAt) / total, 0, 1)
end

-- Ring parts lit for a fill from 0 to 1: ceil(progress * segments), clamped.
function HatchCore.ringLit(progress: number, segments: number): number
	return math.clamp(math.ceil(math.clamp(progress, 0, 1) * segments), 0, segments)
end

-- Advance every plot to now. Returns events in order: a rip once when now
-- reaches ripAt, then a burst once when now reaches endsAt (the job is removed).
function HatchCore.tick(ledger, now: number)
	local events = {}
	for plotIndex, plot in ledger.plots do
		local kept = {}
		for _, job in plot.hatches do
			if not job.ripped and now >= job.ripAt then
				job.ripped = true
				table.insert(events, { kind = "rip", plotIndex = plotIndex, job = job })
			end
			if now >= job.endsAt then
				table.insert(events, { kind = "burst", plotIndex = plotIndex, job = job })
			else
				table.insert(kept, job)
			end
		end
		plot.hatches = kept
	end
	return events
end

-- Add one walking rig to a plot. Returns false over hatchMaxRigsPerPlot.
function HatchCore.addUnit(ledger, plotIndex: number, variantId: string): boolean
	local plot = plotState(ledger, plotIndex)
	if #plot.rigs >= ledger.config.hatchMaxRigsPerPlot then
		return false
	end
	table.insert(plot.rigs, variantId)
	return true
end

-- Make a plot's rig list match saved unit counts, capped at
-- hatchMaxRigsPerPlot. Returns the variant ids that still need a rig. Safe to
-- call again on respawn or rejoin: it never adds rigs past the target.
function HatchCore.syncUnits(ledger, plotIndex: number, units): { string }
	local target = Rules.unitRigVariants(ledger.config, units)
	local plot = plotState(ledger, plotIndex)
	local added = {}
	for index = #plot.rigs + 1, #target do
		table.insert(plot.rigs, target[index])
		table.insert(added, target[index])
	end
	return added
end

-- Variant ids of the walking rigs on a plot.
function HatchCore.rigs(ledger, plotIndex: number): { string }
	local plot = ledger.plots[plotIndex]
	return if plot ~= nil then table.clone(plot.rigs) else {}
end

function HatchCore.rigCount(ledger, plotIndex: number): number
	local plot = ledger.plots[plotIndex]
	return if plot ~= nil then #plot.rigs else 0
end

function HatchCore.pendingHatches(ledger, plotIndex: number): number
	local plot = ledger.plots[plotIndex]
	return if plot ~= nil then #plot.hatches else 0
end

-- Remove a plot's rigs and pending hatches (leave, release plot). Returns how
-- many rigs and hatches were removed.
function HatchCore.clearPlot(ledger, plotIndex: number): (number, number)
	local plot = ledger.plots[plotIndex]
	if plot == nil then
		return 0, 0
	end
	local rigs = #plot.rigs
	local hatches = #plot.hatches
	ledger.plots[plotIndex] = nil
	return rigs, hatches
end

return HatchCore
