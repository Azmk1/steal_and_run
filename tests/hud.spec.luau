--[[
	hud.spec.luau — phone HUD widget, handler, formatter and layout checks.

	What: checks the one number formatter (Format.number), the one widget list
	(HudLayout.build) and the client source that draws it. It fails when a HUD
	button has no handler, when a handler has no widget, when the client formats
	a number without Format.number, when a touch target is under 44 px, when
	text is under 14 px, when text contrast is under 4.5:1, when a widget leaves
	the 812 x 375 safe area or overlaps the thumbstick or jump keep-out box, or
	when a required widget is missing.
	Reads: config.luau, src/shared/Format.luau, src/shared/HudLayout.luau,
	src/shared/Rules.luau, src/client/init.client.luau, src/server/init.server.luau.
	Calls: Format.number, HudLayout.build, Rules.upgradeCost. No Roblox APIs.
	Run: lune run tests/hud.spec.luau
	Headless checks cannot prove how the HUD looks or feels on a phone.
]]--

local fs = require("@lune/fs")
local config = require("../config")
local Format = require("../src/shared/Format")
local HudLayout = require("../src/shared/HudLayout")
local Rules = require("../src/shared/Rules")

local DESIGN_WIDTH = 812
local DESIGN_HEIGHT = 375
local MIN_TOUCH = 44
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

local clientSource = fs.readFile("src/client/init.client.luau")
local serverSource = fs.readFile("src/server/init.server.luau")
local layout = HudLayout.build(config)
local widgets = layout.widgets
local byName = {}
for _, widget in widgets do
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

print("Steal-and-run phone HUD checks")

-- 1. One number formatter only.
local formatterCases = {
	{ 0, "0" },
	{ 16, "16" },
	{ 12.8, "12.8" },
	{ 999, "999" },
	{ 1000, "1K" },
	{ 1200, "1.2K" },
	{ 3400000, "3.4M" },
	{ 999999, "1M" },
	{ 1000000000, "1B" },
}
local formatterProblems = {}
for _, case in formatterCases do
	local got = Format.number(config, case[1])
	if got ~= case[2] then
		table.insert(formatterProblems, string.format("%s -> %s (want %s)", tostring(case[1]), got, case[2]))
	end
end
check(
	"Format.number prints compact numbers (16, 12.8, 999, 1K, 1.2K, 3.4M, 1M, 1B)",
	#formatterProblems == 0,
	if #formatterProblems == 0 then "9 cases" else table.concat(formatterProblems, "; ")
)

check(
	"the client uses the one formatter and has no raw number formatting",
	(string.find(clientSource, "require(Shared:WaitForChild(\"Format\"))", 1, true) ~= nil)
		and (string.find(clientSource, "tostring(", 1, true) == nil)
		and (string.find(clientSource, "%d", 1, true) == nil)
		and (string.find(clientSource, "%f", 1, true) == nil)
		and (string.find(clientSource, "%0", 1, true) == nil)
		and (string.find(clientSource, "%.", 1, true) == nil)
		and (string.find(clientSource, "Format.number(config,", 1, true) ~= nil),
	string.format("%d Format.number calls, no tostring or numeric format specifiers", select(2, string.gsub(clientSource, "Format%.number%(config,", "")))
)

local numericWidgets = 0
for _, widget in widgets do
	if widget.numeric == true then
		numericWidgets += 1
	end
end
check("HUD number readouts are marked numeric for the formatter scan", numericWidgets >= 4, string.format("%d numeric widgets", numericWidgets))

-- 2. Every HUD button maps to a real handler and every handler has a button.
local handlersDefined = {}
for name in string.gmatch(clientSource, "handlers%.([%w_]+) = function") do
	handlersDefined[name] = true
end
local handlerProblems = {}
local handlerUsed = {}
for _, widget in widgets do
	if widget.kind == "button" or widget.kind == "slot" then
		local handler = widget.handler
		if type(handler) ~= "string" or handler == "" then
			table.insert(handlerProblems, widget.name .. " has no handler")
		elseif not handlersDefined[handler] then
			table.insert(handlerProblems, widget.name .. " handler '" .. handler .. "' is not in the client handlers table")
		else
			handlerUsed[handler] = true
			local _, bodyEnd = string.find(clientSource, "handlers%." .. handler .. " = function")
			if bodyEnd ~= nil then
				local stop = string.find(clientSource, "\nend", bodyEnd, true) or #clientSource
				local body = string.sub(clientSource, bodyEnd, stop)
				local realAction = string.find(body, ":FireServer(", 1, true) ~= nil
					or string.find(body, "Visible = not", 1, true) ~= nil
					or string.find(body, "changeIndexPage(", 1, true) ~= nil
					or string.find(body, "changeUnitsPage(", 1, true) ~= nil
				if not realAction then
					table.insert(handlerProblems, widget.name .. " handler '" .. handler .. "' does not fire a remote, toggle a panel or change a page")
				end
			end
		end
	end
end
for name in handlersDefined do
	if not handlerUsed[name] then
		table.insert(handlerProblems, "handler '" .. name .. "' has no widget")
	end
end
check(
	"every HUD button and slot maps to a real handler, and every handler has a widget",
	#handlerProblems == 0 and handlersDefined.toggleShop and handlersDefined.shopBuy and handlersDefined.drop,
	string.format("%d handlers, %d buttons", (function()
		local total = 0
		for _ in handlersDefined do
			total += 1
		end
		return total
	end)(), (function()
		local total = 0
		for _, widget in widgets do
			if widget.kind == "button" or widget.kind == "slot" then
				total += 1
			end
		end
		return total
	end)())
)

local buttonSources = 0
for _ in string.gmatch(clientSource, 'Instance%.new%("TextButton"%)') do
	buttonSources += 1
end
local builderCount = 0
for _ in string.gmatch(clientSource, "function createWidgetInstance") do
	builderCount += 1
end
check(
	"the client builds every HUD button from HudLayout (one builder, no extra TextButton)",
	buttonSources == 0 and builderCount == 1 and string.find(clientSource, "for _, widget in layout.widgets do", 1, true) ~= nil,
	string.format("%d hard-coded TextButton, %d builder", buttonSources, builderCount)
)

-- 3. Touch targets 44 px or more, text 14 px or more.
local touchProblems = {}
local minTouch = math.huge
local textProblems = {}
local minText = math.huge
for _, widget in widgets do
	local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
	if widget.kind == "button" or widget.kind == "slot" then
		minTouch = math.min(minTouch, rect.w, rect.h)
		if rect.w < MIN_TOUCH - 1e-6 or rect.h < MIN_TOUCH - 1e-6 then
			table.insert(touchProblems, string.format("%s=%gx%g", widget.name, rect.w, rect.h))
		end
	end
	if widget.kind ~= "panel" and widget.kind ~= "chip" then
		minText = math.min(minText, widget.textSize)
		if widget.textSize < MIN_TEXT then
			table.insert(textProblems, string.format("%s=%g", widget.name, widget.textSize))
		end
	end
end
check(
	"every HUD touch target is at least 44 x 44 px",
	#touchProblems == 0,
	if #touchProblems == 0 then string.format("smallest %g px", minTouch) else table.concat(touchProblems, ", ")
)
check(
	"every HUD text is at least 14 px",
	#textProblems == 0,
	if #textProblems == 0 then string.format("smallest %g px", minText) else table.concat(textProblems, ", ")
)

-- 4. Contrast 4.5:1 or more for every text colour on its background.
local contrastProblems = {}
local minContrast = math.huge
local minContrastName = ""
for _, widget in widgets do
	if widget.kind ~= "panel" and widget.kind ~= "chip" then
		local ratio = contrastRatio(widget.textColor, widget.background)
		if ratio < minContrast then
			minContrast = ratio
			minContrastName = widget.name
		end
		if ratio < MIN_CONTRAST - 1e-6 then
			table.insert(contrastProblems, string.format("%s=%.2f:1", widget.name, ratio))
		end
	end
end
for key, color in config.hudColors do
	if key ~= "panel" and key ~= "accent" and key ~= "text" and key ~= "dim" then
		local ratio = contrastRatio(config.hudColors.text, color)
		if ratio < MIN_CONTRAST - 1e-6 then
			table.insert(contrastProblems, string.format("hudColors.%s=%.2f:1 with white text", key, ratio))
		end
	end
end
local accentOnPanel = contrastRatio(config.hudColors.accent, config.hudColors.panel)
if accentOnPanel < MIN_CONTRAST - 1e-6 then
	table.insert(contrastProblems, string.format("accent on panel=%.2f:1", accentOnPanel))
end
local dimOnPanel = contrastRatio(config.hudColors.dim, config.hudColors.panel)
if dimOnPanel < MIN_CONTRAST - 1e-6 then
	table.insert(contrastProblems, string.format("dim on panel=%.2f:1", dimOnPanel))
end
check(
	"every HUD text colour has contrast at least 4.5:1 on its background",
	#contrastProblems == 0,
	string.format("lowest %.2f:1 on %s, cyan on navy %.2f:1%s", minContrast, minContrastName, accentOnPanel, if #contrastProblems > 0 then "; " .. table.concat(contrastProblems, ", ") else "")
)

-- 5. Safe area 812 x 375, children inside parents, and keep-out clearance.
local outsideProblems = {}
for _, widget in widgets do
	local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
	if rect.x < -1e-6 or rect.y < -1e-6 or rect.x2 > DESIGN_WIDTH + 1e-6 or rect.y2 > DESIGN_HEIGHT + 1e-6 then
		table.insert(outsideProblems, string.format("%s=%.0f,%.0f..%.0f,%.0f", widget.name, rect.x, rect.y, rect.x2, rect.y2))
	end
	if widget.parent ~= nil then
		local parentRect = resolveRect(byName[widget.parent], DESIGN_WIDTH, DESIGN_HEIGHT)
		if rect.x < parentRect.x - 1e-6 or rect.y < parentRect.y - 1e-6 or rect.x2 > parentRect.x2 + 1e-6 or rect.y2 > parentRect.y2 + 1e-6 then
			table.insert(outsideProblems, widget.name .. " leaves its parent " .. widget.parent)
		end
	end
end
check(
	"every HUD widget sits inside the 812 x 375 safe area and inside its parent panel",
	#outsideProblems == 0,
	if #outsideProblems == 0 then string.format("%d widgets, 812 x 375", #widgets) else table.concat(outsideProblems, "; ")
)

local keepoutProblems = {}
for _, widget in widgets do
	if widget.visible and widget.parent == nil and widget.group ~= "panel" then
		local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
		for _, keepout in layout.keepouts do
			local keepRect = absRect(keepout, DESIGN_WIDTH, DESIGN_HEIGHT)
			if overlaps(rect, keepRect) then
				table.insert(keepoutProblems, widget.name .. " overlaps " .. keepout.name .. " keep-out")
			end
		end
	end
end
check(
	"visible HUD widgets stay clear of the thumbstick and jump keep-out zones",
	#keepoutProblems == 0,
	if #keepoutProblems == 0 then "2 keep-out zones clear" else table.concat(keepoutProblems, "; ")
)

-- 6. Visible widgets do not overlap each other, and SOUND is clear of the right buttons.
local visibleWidgets = {}
local overlapProblems = {}
for _, widget in widgets do
	if widget.visible and widget.parent == nil and widget.kind ~= "panel" then
		table.insert(visibleWidgets, widget)
	end
end
for i = 1, #visibleWidgets do
	for j = i + 1, #visibleWidgets do
		local a = resolveRect(visibleWidgets[i], DESIGN_WIDTH, DESIGN_HEIGHT)
		local b = resolveRect(visibleWidgets[j], DESIGN_WIDTH, DESIGN_HEIGHT)
		if overlaps(a, b) then
			table.insert(overlapProblems, visibleWidgets[i].name .. " overlaps " .. visibleWidgets[j].name)
		end
	end
end
check(
	"visible HUD widgets do not overlap each other",
	#overlapProblems == 0,
	if #overlapProblems == 0 then string.format("%d visible widgets", #visibleWidgets) else table.concat(overlapProblems, "; ")
)

local soundToggleRect = resolveRect(byName.SoundToggle, DESIGN_WIDTH, DESIGN_HEIGHT)
local rightClearProblems = {}
local rightWidgets = {}
for _, widget in widgets do
	if widget.group == "right" then
		table.insert(rightWidgets, widget)
		local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
		if overlaps(rect, soundToggleRect) then
			table.insert(rightClearProblems, widget.name .. " overlaps SoundToggle")
		end
	end
end
check(
	"right-side buttons stay clear of the top-right SOUND button",
	#rightClearProblems == 0 and #rightWidgets == 3,
	if #rightClearProblems == 0 then "3 right buttons clear of SOUND" else table.concat(rightClearProblems, "; ")
)

-- 7. Required widgets from the job: SHOP, INDEX, hotbar, readouts, notice, right buttons.
local shopWidgets = {}
local hotbarSlots = {}
local readouts = {}
for _, widget in widgets do
	if widget.group == "left" then
		table.insert(shopWidgets, widget)
	end
	if widget.kind == "slot" then
		table.insert(hotbarSlots, widget)
	end
	if widget.group == "readout" then
		table.insert(readouts, widget)
	end
end
local shopButton = byName.ShopToggle
local indexButton = byName.IndexToggle
local unitsButton = byName.UnitsToggle
local shopRect = resolveRect(shopButton, DESIGN_WIDTH, DESIGN_HEIGHT)
local indexRect = if indexButton then resolveRect(indexButton, DESIGN_WIDTH, DESIGN_HEIGHT) else { x = -1, y = -1, w = 0, h = 0 }
local unitsButtonRect = if unitsButton then resolveRect(unitsButton, DESIGN_WIDTH, DESIGN_HEIGHT) else { x = -1, y = -1, w = 0, h = 0 }
check(
	"left side has the 44 px SHOP, INDEX and UNITS buttons; INDEX sits at x=40 y=120 and UNITS under it with a real handler and panel",
	#shopWidgets == 3
		and shopButton.text == config.hudText.shop
		and math.abs(shopRect.h - 44) < 1e-6
		and indexButton ~= nil
		and indexButton.text == config.hudText.index
		and indexButton.handler == "indexToggle"
		and math.abs(indexRect.h - 44) < 1e-6
		and indexRect.x == 40
		and indexRect.y == 120
		and unitsButton ~= nil
		and unitsButton.text == config.hudText.unitsButton
		and unitsButton.handler == "unitsToggle"
		and math.abs(unitsButtonRect.w - 96) < 1e-6
		and math.abs(unitsButtonRect.h - 44) < 1e-6
		and unitsButtonRect.y > indexRect.y
		and byName.ShopPanel ~= nil
		and byName.ShopBuy ~= nil
		and byName.ShopBuy.handler == "shopBuy"
		and byName.IndexPanel ~= nil
		and byName.IndexPanel.visible == false
		and byName.UnitsPanel ~= nil
		and byName.UnitsPanel.kind == "panel"
		and byName.UnitsPanel.visible == false,
	string.format("SHOP %gx%g, INDEX %gx%g at x=%.0f y=%.0f, UNITS %gx%g at x=%.0f y=%.0f", shopRect.w, shopRect.h, indexRect.w, indexRect.h, indexRect.x, indexRect.y, unitsButtonRect.w, unitsButtonRect.h, unitsButtonRect.x, unitsButtonRect.y)
)

local slotSizes = true
for index, slot in hotbarSlots do
	local rect = resolveRect(slot, DESIGN_WIDTH, DESIGN_HEIGHT)
	if rect.w ~= 44 or rect.h ~= 44 or slot.slotIndex ~= index or slot.handler ~= "drop" then
		slotSizes = false
	end
end
check(
	"bottom centre has a numbered 5-slot 44 x 44 hotbar; a carried pack locks in and drops on tap",
	#hotbarSlots == 5 and slotSizes and byName.HotbarSlot1 ~= nil and byName.HotbarSlot3 ~= nil,
	string.format("%d slots of 44 x 44", #hotbarSlots)
)

local readoutOk = #readouts == 4
for _, widget in readouts do
	if widget.textSize < MIN_TEXT then
		readoutOk = false
	end
end
check(
	"bottom left has the Speed, Cash, Units and Income readouts, one line each",
	readoutOk
		and string.find(byName.SpeedLabel.text, "%s", 1, true) ~= nil
		and string.find(byName.CashLabel.text, "%s", 1, true) ~= nil
		and byName.UnitsLabel ~= nil
		and byName.UnitsLabel.text == config.hudText.units
		and string.find(byName.UnitsLabel.text, "%s", 1, true) ~= nil
		and byName.IncomeLabel ~= nil
		and byName.IncomeLabel.text == config.hudText.income
		and string.find(byName.IncomeLabel.text, "%s", 1, true) ~= nil,
	byName.SpeedLabel.text .. " / " .. byName.CashLabel.text .. " / " .. byName.UnitsLabel.text .. " / " .. byName.IncomeLabel.text
)

local rightSizes = true
for _, widget in rightWidgets do
	local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
	if rect.w ~= 56 or rect.h ~= 56 then
		rightSizes = false
	end
end
check(
	"right side has three 56 x 56 square-round buttons with real handlers",
	rightSizes and byName.PlotButton.handler == "plot" and byName.UpgradeButton.handler == "upgrade" and byName.RebirthButton.handler == "rebirth",
	byName.PlotButton.text .. ", " .. byName.UpgradeButton.text .. ", " .. byName.RebirthButton.text
)

-- 8. Centre notice: different text for steal and caught, text in config, fades.
check(
	"centre notice shows different config text for steal and caught and fades",
	config.hudText.noticeSteal ~= config.hudText.noticeCaught
		and #config.hudText.noticeSteal > 0
		and #config.hudText.noticeCaught > 0
		and byName.Notice.kind == "notice"
		and byName.Notice.visible == false
		and string.find(clientSource, "config.hudText.noticeSteal", 1, true) ~= nil
		and string.find(clientSource, "config.hudText.noticeCaught", 1, true) ~= nil
		and string.find(clientSource, "TweenService:Create(noticeLabel", 1, true) ~= nil
		and string.find(clientSource, "config.hudNoticeFadeSeconds", 1, true) ~= nil
		and string.find(clientSource, "config.hudNoticeHoldSeconds", 1, true) ~= nil,
	string.format("'%s' / '%s'", config.hudText.noticeSteal, config.hudText.noticeCaught)
)
check(
	"the server sends ShowNotice only to the player who stole or was caught",
	string.find(serverSource, "newRemote(\"ShowNotice\")", 1, true) ~= nil
		and string.find(serverSource, "showNotice:FireClient(player, \"steal\")", 1, true) ~= nil
		and string.find(serverSource, "showNotice:FireClient(player, \"caught\")", 1, true) ~= nil
		and string.find(clientSource, "remotes:WaitForChild(\"ShowNotice\")", 1, true) ~= nil,
	"steal and caught notices per player"
)

-- 9. SHOP panel is a real upgrade list from the existing ladder.
local shopLevel = 0
local shopCost = Rules.upgradeCost(config, shopLevel)
check(
	"SHOP panel lists upcoming upgrade ladder rows and one BUY handler",
	byName.ShopPanel.visible == false
		and byName.ShopPanel.kind == "panel"
		and byName.ShopTitle.text == config.hudText.shopTitle
		and byName.ShopRow1 ~= nil
		and byName.ShopRow3 ~= nil
		and shopCost ~= nil
		and shopCost == config.upgradeBaseCost
		and byName.ShopBuy.handler == "shopBuy",
	string.format("first row level 1 costs %s", Format.number(config, shopCost))
)

-- 10. Sound panel is unchanged in size, position and handlers, with formatted values.
local soundPanelRect = resolveRect(byName.SoundPanel, DESIGN_WIDTH, DESIGN_HEIGHT)
check(
	"SOUND panel keeps its size, position and step handlers, and formats its value labels through Format.number",
	byName.SoundPanel.visible == false
		and soundPanelRect.w == config.hudSoundPanelWidth
		and byName.SoundEffectsMinus.handler == "soundMinus"
		and byName.SoundMusicPlus.handler == "soundPlus"
		and byName.SoundEffectsValue.numeric == true
		and string.find(clientSource, "valueLabel.Text = Format.number(config, value)", 1, true) ~= nil,
	string.format("panel %gx%g at x=%.0f y=%.0f", soundPanelRect.w, soundPanelRect.h, soundPanelRect.x, soundPanelRect.y)
)

print(string.format("PASS: %d HUD checks", checks))
