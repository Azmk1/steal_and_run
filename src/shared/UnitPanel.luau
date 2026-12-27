--[[
	UnitPanel — pure data and text for the UNITS panel and the income readout.

	What: turns the units map the server sends (variant id -> count) into the
	rows of the UNITS panel: one row per unit owned, in config.units order, each
	with the variant name, its income per second through Format.number and its
	body colour as a chip. Also returns the panel title, footer (total unit
	income per second and rigs walking n/6), empty-state flag and page maths.
	No Roblox APIs, so Lune tests the same functions the client runs.
	Reads: config (units, hudUnitsPageSize, hatchMaxRigsPerPlot, hudText,
	number settings).
	Calls: Rules.normalizeUnits, Rules.unitIncomePerSecond, Rules.rigCountForUnits,
	Format.number. Pure Luau only.
]]--

local Rules = require("./Rules")
local Format = require("./Format")

local UnitPanel = {}

local function safeUnits(config, units): { [string]: number }
	return Rules.normalizeUnits(config, units)
end

local function orderedEntries(config, units)
	local normalized = safeUnits(config, units)
	local list = {}
	for _, variant in config.units do
		local count = normalized[variant.id] or 0
		for _ = 1, count do
			table.insert(list, {
				id = variant.id,
				name = variant.name,
				incomePerSecond = variant.incomePerSecond,
				color = variant.color,
			})
		end
	end
	return list, normalized
end

-- Total units owned (every unit pays, including units over the rig cap).
function UnitPanel.count(config, units): number
	local list = orderedEntries(config, units)
	return #list
end

-- Unit income per second before the rebirth and upgrade multiplier.
function UnitPanel.totalIncome(config, units): number
	local _, normalized = orderedEntries(config, units)
	return Rules.unitIncomePerSecond(config, normalized)
end

-- True when the player owns no unit: the panel shows the empty-state line.
function UnitPanel.isEmpty(config, units): boolean
	return UnitPanel.count(config, units) == 0
end

-- Pages needed for pageSize rows per page. Zero units still has one page.
function UnitPanel.pageCount(config, units, pageSize: number?): number
	local size = pageSize or config.hudUnitsPageSize
	local total = UnitPanel.count(config, units)
	return math.max(1, math.ceil(total / size))
end

function UnitPanel.clampPage(config, units, page: number, pageSize: number?): number
	local pages = UnitPanel.pageCount(config, units, pageSize)
	return math.clamp(math.floor(page), 1, pages)
end

-- One page of rows. Each row: { id, name, incomePerSecond, color, text }.
-- text is the row label (variant name and income per second in Format.number).
function UnitPanel.rows(config, units, page: number, pageSize: number?)
	local size = pageSize or config.hudUnitsPageSize
	local entries = orderedEntries(config, units)
	local current = UnitPanel.clampPage(config, units, page, size)
	local first = (current - 1) * size + 1
	local rows = {}
	for index = first, first + size - 1 do
		local entry = entries[index]
		if entry ~= nil then
			table.insert(rows, {
				id = entry.id,
				name = entry.name,
				incomePerSecond = entry.incomePerSecond,
				color = entry.color,
				text = string.format(config.hudText.unitsRow, entry.name, Format.number(config, entry.incomePerSecond)),
			})
		end
	end
	return rows, current
end

-- Footer line: total unit income per second and rigs walking n/6.
function UnitPanel.footer(config, units): string
	local _, normalized = orderedEntries(config, units)
	return string.format(
		config.hudText.unitsFooter,
		Format.number(config, Rules.unitIncomePerSecond(config, normalized)),
		Format.number(config, Rules.rigCountForUnits(config, normalized)),
		Format.number(config, config.hatchMaxRigsPerPlot)
	)
end

return UnitPanel
