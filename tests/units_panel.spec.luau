--[[
	units_panel.spec.luau — UNITS panel and income readout checks.

	What: checks the UNITS button (96 x 44), the UNITS panel in HudLayout
	(260 wide, 4 rows per page, PREV/NEXT 112 x 44, title UNITS, footer with
	total unit income and rigs n/6), the empty-state line, the Income readout
	next to the UNITS n/6 count, and the UnitPanel data: page count for 0, 1,
	4, 5 and 6 units, row text at 14 px, footer total equal to the sum of unit
	incomes, chip colours, the safe area, no overlap with any other widget or
	keep-out, and the data flow (RequestUnits once on open, UnitsList on load,
	on change and on request; no per-frame remote).
	Reads: config.luau, src/shared/HudLayout.luau, src/shared/UnitPanel.luau,
	src/shared/Format.luau, src/shared/Rules.luau, src/client/init.client.luau,
	src/server/init.server.luau, src/server/PlayerData.luau.
	Calls: HudLayout.build, UnitPanel.*, Rules.*, Format.number. No Roblox APIs.
	Run: lune run tests/units_panel.spec.luau
	Headless checks cannot prove how the panel looks on a phone.
]]--

local fs = require("@lune/fs")
local config = require("../config")
local Format = require("../src/shared/Format")
local HudLayout = require("../src/shared/HudLayout")
local Rules = require("../src/shared/Rules")
local UnitPanel = require("../src/shared/UnitPanel")

local DESIGN_WIDTH = 812
local DESIGN_HEIGHT = 375
local MIN_TEXT = 14
local MIN_CONTRAST = 4.5

local checks = 0

local function check(name: string, condition: boolean, detail: string?): boolean
	checks += 1
	if not condition then
		error(string.format("FAIL: %s%s", name, if detail then " (" .. detail .. ")" else ""), 2)
	end
	print(string.format("  ok  %s%s", name, if detail then " — " .. detail else ""))
	return true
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

local clientSource = fs.readFile("src/client/init.client.luau")
local serverSource = fs.readFile("src/server/init.server.luau")
local playerDataSource = fs.readFile("src/server/PlayerData.luau")
local layout = HudLayout.build(config)
local byName = {}
for _, widget in layout.widgets do
	byName[widget.name] = widget
end

local function channel(value: number): number
	local c = value / 255
	if c <= 0.03928 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function luminance(color): number
	return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
end

local function contrastRatio(a, b): number
	local la = luminance(a)
	local lb = luminance(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

local function absRect(widget, screenW: number, screenH: number)
	local x = widget.pos.xs * screenW + widget.pos.xo
	local y = widget.pos.ys * screenH + widget.pos.yo
	local w = widget.size.ws * screenW + widget.size.wo
	local h = widget.size.hs * screenH + widget.size.ho
	return { x = x, y = y, w = w, h = h, x2 = x + w, y2 = y + h }
end

local function resolveRect(widget, screenW: number, screenH: number)
	local own = absRect(widget, screenW, screenH)
	if widget.parent == nil then
		return own
	end
	local parent = byName[widget.parent]
	local parentRect = resolveRect(parent, screenW, screenH)
	return {
		x = parentRect.x + widget.pos.xo,
		y = parentRect.y + widget.pos.yo,
		w = widget.size.wo,
		h = widget.size.ho,
		x2 = parentRect.x + widget.pos.xo + widget.size.wo,
		y2 = parentRect.y + widget.pos.yo + widget.size.ho,
	}
end

local function overlaps(a, b): boolean
	local gap = 1e-6
	return a.x < b.x2 - gap and b.x < a.x2 - gap and a.y < b.y2 - gap and b.y < a.y2 - gap
end

local function sameColor(a, b): boolean
	return a.r == b.r and a.g == b.g and a.b == b.b
end

print("Steal-and-run UNITS panel checks")

-- 1. UNITS panel and button exist in HudLayout with config data.
local unitsPanel = byName.UnitsPanel
local unitsToggle = byName.UnitsToggle
local panelRect = resolveRect(unitsPanel, DESIGN_WIDTH, DESIGN_HEIGHT)
local toggleRect = resolveRect(unitsToggle, DESIGN_WIDTH, DESIGN_HEIGHT)
local prevRect = resolveRect(byName.UnitsPagePrev, DESIGN_WIDTH, DESIGN_HEIGHT)
local nextRect = resolveRect(byName.UnitsPageNext, DESIGN_WIDTH, DESIGN_HEIGHT)
local panelProblems = {}
if unitsPanel == nil or unitsPanel.kind ~= "panel" or unitsPanel.visible ~= false or unitsPanel.parent ~= nil then
	table.insert(panelProblems, "UnitsPanel is not a hidden top-level panel")
end
if panelRect.w ~= config.hudUnitsPanelWidth or config.hudUnitsPanelWidth ~= 260 then
	table.insert(panelProblems, string.format("UnitsPanel width %g", panelRect.w))
end
if unitsToggle == nil or unitsToggle.kind ~= "button" or unitsToggle.handler ~= "unitsToggle" or unitsToggle.text ~= config.hudText.unitsButton then
	table.insert(panelProblems, "UnitsToggle is not a button with handler unitsToggle and text UNITS")
end
if config.hudText.unitsButton ~= "UNITS" or byName.UnitsToggle.text ~= "UNITS" then
	table.insert(panelProblems, "button label is not UNITS")
end
if toggleRect.w ~= 96 or toggleRect.h ~= 44 then
	table.insert(panelProblems, string.format("UnitsToggle is %gx%g, want 96x44", toggleRect.w, toggleRect.h))
end
if byName.UnitsTitle == nil or byName.UnitsTitle.parent ~= "UnitsPanel" or byName.UnitsTitle.text ~= config.hudText.unitsTitle or config.hudText.unitsTitle ~= "UNITS" then
	table.insert(panelProblems, "UnitsTitle is not UNITS inside UnitsPanel")
end
if config.hudUnitsPageSize ~= 4 then
	table.insert(panelProblems, "hudUnitsPageSize is not 4")
end
for rowIndex = 1, config.hudUnitsPageSize do
	local row = byName["UnitsRow" .. rowIndex]
	local chip = byName["UnitsChip" .. rowIndex]
	if row == nil or row.parent ~= "UnitsPanel" then
		table.insert(panelProblems, "UnitsRow" .. rowIndex .. " is missing from UnitsPanel")
	end
	if chip == nil or chip.parent ~= "UnitsPanel" or chip.kind ~= "chip" then
		table.insert(panelProblems, "UnitsChip" .. rowIndex .. " is missing from UnitsPanel")
	end
end
if byName.UnitsRow5 ~= nil or byName.UnitsChip5 ~= nil then
	table.insert(panelProblems, "the panel has more than hudUnitsPageSize rows")
end
if byName.UnitsFooter == nil or byName.UnitsFooter.parent ~= "UnitsPanel" or byName.UnitsFooter.numeric ~= true then
	table.insert(panelProblems, "UnitsFooter is not a numeric label inside UnitsPanel")
end
if byName.UnitsEmpty == nil or byName.UnitsEmpty.parent ~= "UnitsPanel" or byName.UnitsEmpty.wrap ~= true then
	table.insert(panelProblems, "UnitsEmpty is not a wrapped label inside UnitsPanel")
end
if byName.UnitsPagePrev == nil or byName.UnitsPagePrev.handler ~= "unitsPrev" or byName.UnitsPagePrev.delta ~= -1 then
	table.insert(panelProblems, "UnitsPagePrev is missing or has no unitsPrev handler")
end
if byName.UnitsPageNext == nil or byName.UnitsPageNext.handler ~= "unitsNext" or byName.UnitsPageNext.delta ~= 1 then
	table.insert(panelProblems, "UnitsPageNext is missing or has no unitsNext handler")
end
if prevRect.w ~= 112 or nextRect.w ~= 112 or prevRect.h ~= 44 or nextRect.h ~= 44 then
	table.insert(panelProblems, string.format("page buttons are %gx%g and %gx%g, want 112x44", prevRect.w, prevRect.h, nextRect.w, nextRect.h))
end
if byName.UnitsIncome ~= nil then
	table.insert(panelProblems, "unexpected UnitsIncome widget")
end
check(
	"UNITS button is 96 x 44 with label UNITS and handler unitsToggle; UNITS panel is a hidden 260 wide panel with title UNITS, 4 rows with chips, a numeric footer, a wrapped empty label and 112 x 44 PREV/NEXT buttons",
	#panelProblems == 0,
	if #panelProblems == 0
		then string.format("panel %gx%g, %d rows, PREV/NEXT %gx%g, button %gx%g", panelRect.w, panelRect.h, config.hudUnitsPageSize, prevRect.w, prevRect.h, toggleRect.w, toggleRect.h)
		else table.concat(panelProblems, "; ")
)

-- 2. Safe area, parent containment, keep-outs and no overlap with any other widget.
local layoutProblems = {}
for _, widget in layout.widgets do
	local isUnits = widget.name == "UnitsToggle" or widget.name == "UnitsPanel" or widget.name == "IncomeLabel" or widget.parent == "UnitsPanel"
	if isUnits then
		local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
		if rect.x < -1e-6 or rect.y < -1e-6 or rect.x2 > DESIGN_WIDTH + 1e-6 or rect.y2 > DESIGN_HEIGHT + 1e-6 then
			table.insert(layoutProblems, widget.name .. " leaves the 812 x 375 safe area")
		end
		if widget.parent == "UnitsPanel" then
			if rect.x < panelRect.x - 1e-6 or rect.y < panelRect.y - 1e-6 or rect.x2 > panelRect.x2 + 1e-6 or rect.y2 > panelRect.y2 + 1e-6 then
				table.insert(layoutProblems, widget.name .. " leaves UnitsPanel")
			end
		end
	end
end
for _, keepout in layout.keepouts do
	local keepRect = absRect(keepout, DESIGN_WIDTH, DESIGN_HEIGHT)
	if overlaps(toggleRect, keepRect) then
		table.insert(layoutProblems, "UnitsToggle overlaps the " .. keepout.name .. " keep-out")
	end
end
for _, widget in layout.widgets do
	if widget.visible and widget.parent == nil and widget.name ~= "UnitsToggle" then
		local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
		if overlaps(toggleRect, rect) then
			table.insert(layoutProblems, "UnitsToggle overlaps " .. widget.name)
		end
	end
end
for _, name in { "SoundPanel", "SpeedLabel", "CashLabel", "UnitsLabel", "IncomeLabel" } do
	if byName[name] ~= nil and overlaps(toggleRect, resolveRect(byName[name], DESIGN_WIDTH, DESIGN_HEIGHT)) then
		table.insert(layoutProblems, "UnitsToggle overlaps " .. name)
	end
end
if overlaps(panelRect, toggleRect) then
	table.insert(layoutProblems, "UnitsPanel covers its own UnitsToggle button")
end
local soundPanelRect = resolveRect(byName.SoundPanel, DESIGN_WIDTH, DESIGN_HEIGHT)
if overlaps(toggleRect, soundPanelRect) then
	table.insert(layoutProblems, "UnitsToggle overlaps the SOUND panel")
end
check(
	"UNITS button and panel sit inside the 812 x 375 safe area, every panel child sits inside UnitsPanel, and the button clears the thumbstick and jump keep-outs, the SOUND panel, the Speed, Cash, Units and Income readouts and every other visible widget",
	#layoutProblems == 0,
	if #layoutProblems == 0
		then string.format("button at x=%.0f y=%.0f %gx%g; panel at x=%.0f y=%.0f %gx%g", toggleRect.x, toggleRect.y, toggleRect.w, toggleRect.h, panelRect.x, panelRect.y, panelRect.w, panelRect.h)
		else table.concat(layoutProblems, "; ")
)

-- 3. Income readout next to the UNITS count.
local unitsLabelRect = resolveRect(byName.UnitsLabel, DESIGN_WIDTH, DESIGN_HEIGHT)
local incomeRect = resolveRect(byName.IncomeLabel, DESIGN_WIDTH, DESIGN_HEIGHT)
local incomeRatio = contrastRatio(byName.IncomeLabel.textColor, byName.IncomeLabel.background)
check(
	"Income readout sits next to the UNITS n/6 count in the same navy glass style: 14 px, white on navy 4.5:1+, numeric, no overlap with any visible widget",
	byName.IncomeLabel ~= nil
		and byName.IncomeLabel.kind == "label"
		and byName.IncomeLabel.group == "readout"
		and byName.IncomeLabel.numeric == true
		and byName.IncomeLabel.textSize >= MIN_TEXT
		and byName.IncomeLabel.text == config.hudText.income
		and string.find(byName.IncomeLabel.text, "%s", 1, true) ~= nil
		and incomeRatio >= MIN_CONTRAST - 1e-6
		and incomeRect.x >= unitsLabelRect.x2 - 1e-6
		and math.abs(incomeRect.y - unitsLabelRect.y) < 1e-6
		and string.find(clientSource, "labels.IncomeLabel.Text = string.format(", 1, true) ~= nil
		and string.find(clientSource, "Format.number(config, UnitPanel.totalIncome(config, unitsOwned))", 1, true) ~= nil
		and string.find(clientSource, "config.hudText.income", 1, true) ~= nil,
	string.format("IncomeLabel %gx%g at x=%.0f y=%.0f, contrast %.2f:1, template '%s'", incomeRect.w, incomeRect.h, incomeRect.x, incomeRect.y, incomeRatio, config.hudText.income)
)

-- 4. Page count for 0, 1, 4, 5 and 6 units; rows per page and order.
local shadowId = config.units[1].id
local nobleId = config.units[2].id
local towerId = config.units[3].id
local pageSize = config.hudUnitsPageSize
local pageCases = {
	{ units = {}, want = 1 },
	{ units = { [shadowId] = 1 }, want = 1 },
	{ units = { [shadowId] = 2, [nobleId] = 1, [towerId] = 1 }, want = 1 },
	{ units = { [shadowId] = 2, [nobleId] = 2, [towerId] = 1 }, want = 2 },
	{ units = { [shadowId] = 2, [nobleId] = 2, [towerId] = 2 }, want = 2 },
}
local pageProblems = {}
local pageDetails = {}
for _, case in pageCases do
	local count = UnitPanel.count(config, case.units)
	local got = UnitPanel.pageCount(config, case.units)
	if got ~= case.want then
		table.insert(pageProblems, string.format("%d units -> %d pages, want %d", count, got, case.want))
	end
	if UnitPanel.clampPage(config, case.units, 0) ~= 1 or UnitPanel.clampPage(config, case.units, 99) ~= case.want then
		table.insert(pageProblems, string.format("%d units clamp failed", count))
	end
	local totalRows = 0
	for page = 1, got do
		local rows = UnitPanel.rows(config, case.units, page)
		if #rows > pageSize then
			table.insert(pageProblems, string.format("%d units page %d has %d rows", count, page, #rows))
		end
		totalRows += #rows
	end
	if totalRows ~= count then
		table.insert(pageProblems, string.format("%d units show %d rows", count, totalRows))
	end
	table.insert(pageDetails, string.format("%d->%d", count, got))
end
local ordered = UnitPanel.rows(config, { [towerId] = 1, [shadowId] = 2, [nobleId] = 1 }, 1)
local orderOk = #ordered == 4 and ordered[1].id == shadowId and ordered[2].id == shadowId and ordered[3].id == nobleId and ordered[4].id == towerId
local fifthKey = { [shadowId] = 2, [nobleId] = 2, [towerId] = 1 }
local pageTwo = UnitPanel.rows(config, fifthKey, 2)
local pageTwoOk = #pageTwo == 1 and pageTwo[1].id == towerId
check(
	"page count is right for 0, 1, 4, 5 and 6 units (1, 1, 1, 2, 2 pages of 4), pages clamp, rows never exceed 4 per page, every unit appears once, and rows follow config order",
	#pageProblems == 0 and orderOk and pageTwoOk,
	if #pageProblems == 0 then table.concat(pageDetails, ", ") .. "; order config.units; page 2 of 5 shows " .. tostring(pageTwo[1] and pageTwo[1].id) else table.concat(pageProblems, "; ")
)

-- 5. Row text at 14 px, chip colour from the variant, footer total equals the sum of unit incomes.
local textProblems = {}
local navy = config.hudColors.panel
local white = config.hudColors.text
local whiteOnNavy = contrastRatio(white, navy)
if whiteOnNavy < MIN_CONTRAST - 1e-6 then
	table.insert(textProblems, string.format("white on navy %.2f:1", whiteOnNavy))
end
for rowIndex = 1, pageSize do
	local row = byName["UnitsRow" .. rowIndex]
	if row.textSize < MIN_TEXT then
		table.insert(textProblems, "UnitsRow" .. rowIndex .. " text under 14 px")
	end
	if contrastRatio(row.textColor, row.background) < MIN_CONTRAST - 1e-6 then
		table.insert(textProblems, "UnitsRow" .. rowIndex .. " contrast under 4.5:1")
	end
end
if byName.UnitsFooter.textSize < MIN_TEXT or contrastRatio(byName.UnitsFooter.textColor, byName.UnitsFooter.background) < MIN_CONTRAST - 1e-6 then
	table.insert(textProblems, "UnitsFooter text size or contrast")
end
if byName.UnitsEmpty.textSize < MIN_TEXT or contrastRatio(byName.UnitsEmpty.textColor, byName.UnitsEmpty.background) < MIN_CONTRAST - 1e-6 then
	table.insert(textProblems, "UnitsEmpty text size or contrast")
end
if byName.UnitsTitle.textSize < MIN_TEXT then
	table.insert(textProblems, "UnitsTitle text under 14 px")
end
local oneEach = { [shadowId] = 1, [nobleId] = 1, [towerId] = 1 }
local oneEachRows = UnitPanel.rows(config, oneEach, 1)
local expectedRow1 = string.format(config.hudText.unitsRow, config.units[1].name, Format.number(config, config.units[1].incomePerSecond))
if oneEachRows[1] == nil or oneEachRows[1].text ~= expectedRow1 then
	table.insert(textProblems, "row 1 text is not the variant name and income per second")
end
if oneEachRows[1] == nil or not sameColor(oneEachRows[1].color, config.units[1].color) then
	table.insert(textProblems, "row 1 chip colour is not the variant body colour")
end
for _, row in oneEachRows do
	if string.find(row.text, row.name, 1, true) == nil then
		table.insert(textProblems, "row text misses the variant name " .. row.name)
	end
	local incomeText = "+" .. Format.number(config, row.incomePerSecond) .. "/s"
	if string.find(row.text, incomeText, 1, true) == nil then
		table.insert(textProblems, "row text misses " .. incomeText)
	end
end
local oneEachIncome = 1 * config.units[1].incomePerSecond + 1 * config.units[2].incomePerSecond + 1 * config.units[3].incomePerSecond
local oneEachFooter = UnitPanel.footer(config, oneEach)
local wantOneEach = "Total " .. Format.number(config, oneEachIncome) .. "/s | Rigs 3/6"
if oneEachFooter ~= wantOneEach then
	table.insert(textProblems, string.format("footer '%s', want '%s'", oneEachFooter, wantOneEach))
end
local sixUnits = { [shadowId] = 2, [nobleId] = 2, [towerId] = 2 }
local sixIncome = 2 * config.units[1].incomePerSecond + 2 * config.units[2].incomePerSecond + 2 * config.units[3].incomePerSecond
local wantSix = "Total " .. Format.number(config, sixIncome) .. "/s | Rigs 6/6"
if UnitPanel.footer(config, sixUnits) ~= wantSix then
	table.insert(textProblems, string.format("6 units footer '%s', want '%s'", UnitPanel.footer(config, sixUnits), wantSix))
end
local eightShadow = { [shadowId] = 8 }
local eightIncome = 8 * config.units[1].incomePerSecond
local wantEight = "Total " .. Format.number(config, eightIncome) .. "/s | Rigs 6/6"
if UnitPanel.footer(config, eightShadow) ~= wantEight then
	table.insert(textProblems, string.format("8 units footer '%s', want '%s'", UnitPanel.footer(config, eightShadow), wantEight))
end
if UnitPanel.totalIncome(config, sixUnits) ~= sixIncome or Rules.unitIncomePerSecond(config, sixUnits) ~= sixIncome then
	table.insert(textProblems, "totalIncome does not equal the sum of unit incomes")
end
if string.find(clientSource, "labels.UnitsFooter.Text = UnitPanel.footer(config, unitsOwned)", 1, true) == nil then
	table.insert(textProblems, "client does not draw the footer through UnitPanel.footer")
end
if string.find(clientSource, "chip.BackgroundColor3 = color3(row.color)", 1, true) == nil then
	table.insert(textProblems, "client does not colour the chip from the row")
end
check(
	"row text is 14 px with 4.5:1 contrast and shows the variant name and its income per second; chip colour is the variant colour; the footer total equals the sum of unit incomes and rigs n/6 (13/s 3/6, 26/s 6/6, 8 units 16/s 6/6)",
	#textProblems == 0 and whiteOnNavy >= MIN_CONTRAST - 1e-6,
	if #textProblems == 0 then string.format("'%s'; '%s'; '%s'; white on navy %.2f:1", oneEachRows[1].text, oneEachFooter, wantEight, whiteOnNavy) else table.concat(textProblems, "; ")
)

-- 6. Empty state shows when 0 units and hides when there is at least one unit.
local emptyProblems = {}
if not UnitPanel.isEmpty(config, {}) or not UnitPanel.isEmpty(config, nil) or not UnitPanel.isEmpty(config, "bad") then
	table.insert(emptyProblems, "isEmpty is false with no units")
end
if UnitPanel.isEmpty(config, oneEach) or UnitPanel.isEmpty(config, eightShadow) then
	table.insert(emptyProblems, "isEmpty is true with units")
end
if #UnitPanel.rows(config, {}, 1) ~= 0 then
	table.insert(emptyProblems, "empty state still shows rows")
end
local emptyText = config.hudText.unitsEmpty
if type(emptyText) ~= "string" or emptyText == "" then
	table.insert(emptyProblems, "unitsEmpty text is empty")
end
local lowerEmpty = string.lower(emptyText)
if string.find(lowerEmpty, "pack", 1, true) == nil or string.find(lowerEmpty, "plot", 1, true) == nil then
	table.insert(emptyProblems, "unitsEmpty does not tell the player to take a pack to their plot")
end
if byName.UnitsEmpty.text ~= emptyText then
	table.insert(emptyProblems, "UnitsEmpty layout text does not match config.hudText.unitsEmpty")
end
if UnitPanel.footer(config, {}) ~= "Total 0/s | Rigs 0/6" then
	table.insert(emptyProblems, "empty footer is '" .. UnitPanel.footer(config, {}) .. "'")
end
if countIn(clientSource, "labels.UnitsEmpty.Visible = UnitPanel.isEmpty(config, unitsOwned)") ~= 1 then
	table.insert(emptyProblems, "client does not toggle UnitsEmpty with UnitPanel.isEmpty")
end
if countIn(clientSource, "label.Visible = false") < 1 or countIn(clientSource, "label.Visible = true") < 1 then
	table.insert(emptyProblems, "client does not hide empty rows")
end
check(
	"a player with no units sees the plain-text empty line (take a pack and drop it on your plot), no blank panel and no rows; one unit or more hides it",
	#emptyProblems == 0,
	if #emptyProblems == 0 then string.format("'%s'; footer '%s'", emptyText, UnitPanel.footer(config, {})) else table.concat(emptyProblems, "; ")
)

-- 7. Data flow: one RequestUnits on open, UnitsList on load, on change and on request; no per-frame remote.
local flowProblems = {}
if countIn(clientSource, "requestUnits:FireServer()") ~= 1 then
	table.insert(flowProblems, "client must fire RequestUnits exactly once (on panel open), found " .. tostring(countIn(clientSource, "requestUnits:FireServer()")))
end
local toggleBody = string.match(clientSource, "handlers%.unitsToggle = function.-\nend")
if toggleBody == nil or string.find(toggleBody, "panel.Visible = not panel.Visible", 1, true) == nil or string.find(toggleBody, "if panel.Visible then", 1, true) == nil or string.find(toggleBody, "requestUnits:FireServer()", 1, true) == nil then
	table.insert(flowProblems, "unitsToggle must toggle the panel and request a fresh list only when it opens")
end
if string.find(clientSource, 'remotes:WaitForChild("UnitsList")', 1, true) == nil then
	table.insert(flowProblems, 'client does not listen on UnitsList')
end
if countIn(clientSource, "unitsList.OnClientEvent:Connect") ~= 1 then
	table.insert(flowProblems, "client must handle UnitsList exactly once")
end
if countIn(clientSource, "changeUnitsPage(widget.delta)") ~= 2 then
	table.insert(flowProblems, "unitsPrev and unitsNext must call changeUnitsPage once each")
end
if countIn(clientSource, "LocalPlayer") == 0 or countIn(clientSource, "Heartbeat") ~= 0 then
	table.insert(flowProblems, "no Heartbeat loop may poll units")
end
for _, needle in {
	'newRemote("UnitsList")',
	'newRemote("RequestUnits")',
	"PlayerData.setUnitsListener(function(player: Player, units: { [string]: number })",
	"unitsList:FireClient(player, units)",
	"PlayerData.sendUnits(player)",
	"local lastUnitsRequest: { [Player]: number } = {}",
} do
	if countIn(serverSource, needle) ~= 1 then
		table.insert(flowProblems, "server missing or repeats: " .. needle)
	end
end
if countIn(serverSource, "unitsList:FireClient(") ~= 1 then
	table.insert(flowProblems, "server must send UnitsList from one place only")
end
if countIn(serverSource, "PlayerData.sendUnits(") ~= 1 then
	table.insert(flowProblems, "server must call sendUnits from the RequestUnits handler only")
end
if countIn(playerDataSource, "function PlayerData.setUnitsListener(") ~= 1 or countIn(playerDataSource, "function PlayerData.sendUnits(player: Player)") ~= 1 then
	table.insert(flowProblems, "PlayerData is missing setUnitsListener or sendUnits")
end
if countIn(playerDataSource, "if unitsListener then") ~= 3 then
	table.insert(flowProblems, "PlayerData must call the units listener on load, on addUnit and in sendUnits (3 sites)")
end
if countIn(playerDataSource, "unitsListener(player, Rules.unitsForSave(config, state.units))") ~= 3 then
	table.insert(flowProblems, "PlayerData sends units through Rules.unitsForSave only")
end
check(
	"data flow: client asks for a fresh units list once when the panel opens, server answers with UnitsList from one place (load, unit added, panel open) through PlayerData's units listener, rate-limited, with no per-frame remote and no client data trusted",
	#flowProblems == 0,
	if #flowProblems == 0 then "1 RequestUnits site inside unitsToggle; 3 PlayerData send sites; 1 UnitsList:FireClient site" else table.concat(flowProblems, "; ")
)

-- 8. Client formatter rule still holds for the new code.
local formatProblems = {}
if string.find(clientSource, "tostring(", 1, true) ~= nil or string.find(clientSource, "%d", 1, true) ~= nil then
	table.insert(formatProblems, "client has raw number formatting")
end
if string.find(clientSource, "require(Shared:WaitForChild(\"UnitPanel\"))", 1, true) == nil then
	table.insert(formatProblems, "client does not require UnitPanel")
end
if countIn(clientSource, "UnitPanel.rows(config, unitsOwned, unitsPage, pageSize)") ~= 1 then
	table.insert(formatProblems, "client does not build rows through UnitPanel.rows")
end
if countIn(clientSource, "UnitPanel.pageCount(config, unitsOwned, pageSize)") ~= 1 then
	table.insert(formatProblems, "client does not use UnitPanel.pageCount")
end
if countIn(clientSource, "UnitPanel.clampPage(config, unitsOwned, unitsPage + delta, config.hudUnitsPageSize)") ~= 1 then
	table.insert(formatProblems, "client does not clamp page changes through UnitPanel.clampPage")
end
if Format.number(config, sixIncome) ~= "26" or Format.number(config, 1.5) ~= "1.5" then
	table.insert(formatProblems, "Format.number output changed")
end
check(
	"the UNITS panel draws all rows, page counts and totals through UnitPanel and Format.number; the client keeps no raw number formatting",
	#formatProblems == 0,
	if #formatProblems == 0 then "UnitPanel.rows, pageCount, clampPage, footer and totalIncome used; 0 raw formats" else table.concat(formatProblems, "; ")
)

print(string.format("PASS: %d UNITS panel checks", checks))
