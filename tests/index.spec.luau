--[[
	index.spec.luau — pack index checks: pack list, found list, saving, panel.

	What: checks the pack list in config.luau, the Rules.normalizeFoundPacks
	rule (unknown ids dropped, duplicates removed, stable order), the one-pack-
	per-take rule, that every pack appears in the INDEX panel and unfound packs
	are never named, that the INDEX button and page buttons have real handlers,
	that saved found packs survive rebirth, and that sizes and contrast stay
	inside the 812 x 375 safe area. All text, colours and sizes come from config.
	Reads: config.luau, src/shared/Rules.luau, src/shared/HudLayout.luau,
	src/shared/Format.luau, src/client/init.client.luau,
	src/server/PlayerData.luau, src/server/Items.luau, src/server/Economy.luau,
	src/server/init.server.luau.
	Calls: Rules.normalizeFoundPacks, Rules.markPackFound, Rules.nextPackForZone,
	Rules.indexRows, Rules.indexPageCount, Rules.clampIndexPage, Rules.rebirth,
	Rules.incomePerSecond, HudLayout.build, Format.number. No Roblox APIs.
	Run: lune run tests/index.spec.luau
	Headless checks cannot prove how the panel looks or feels on a phone.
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
local playerDataSource = fs.readFile("src/server/PlayerData.luau")
local itemsSource = fs.readFile("src/server/Items.luau")
local economySource = fs.readFile("src/server/Economy.luau")
local serverSource = fs.readFile("src/server/init.server.luau")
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

local function resolveRect(widget, screenW: number, screenH: number)
	local x = widget.pos.xs * screenW + widget.pos.xo
	local y = widget.pos.ys * screenH + widget.pos.yo
	local w = widget.size.ws * screenW + widget.size.wo
	local h = widget.size.hs * screenH + widget.size.ho
	if widget.parent ~= nil then
		local parentRect = resolveRect(byName[widget.parent], screenW, screenH)
		x = parentRect.x + widget.pos.xo
		y = parentRect.y + widget.pos.yo
		w = widget.size.wo
		h = widget.size.ho
	end
	return { x = x, y = y, w = w, h = h, x2 = x + w, y2 = y + h }
end

print("Steal-and-run pack index checks")

-- 1. Pack list in config: every pack has id, zone, name and colour; every zone has one.
local packIds = {}
local zonesWithPack = {}
local packProblems = {}
local minPackContrast = math.huge
local minPackName = ""
for _, pack in config.packs do
	if type(pack.id) ~= "string" or pack.id == "" or packIds[pack.id] then
		table.insert(packProblems, "bad or duplicate id " .. tostring(pack.id))
	end
	packIds[pack.id] = true
	if type(pack.zone) ~= "number" or pack.zone < 1 or pack.zone > config.zoneCount then
		table.insert(packProblems, pack.id .. " has a bad zone")
	else
		zonesWithPack[pack.zone] = true
	end
	if type(pack.name) ~= "string" or pack.name == "" then
		table.insert(packProblems, pack.id .. " has no name")
	end
	for key in pack do
		if key == "image" or key == "cover" or key == "asset" then
			table.insert(packProblems, pack.id .. " has non-text cover data (" .. tostring(key) .. ")")
		end
	end
	local ratio = contrastRatio(pack.color, config.hudColors.panel)
	if ratio < minPackContrast then
		minPackContrast = ratio
		minPackName = pack.name
	end
	if ratio < MIN_CONTRAST - 1e-6 then
		table.insert(packProblems, string.format("%s contrast %.2f:1", pack.id, ratio))
	end
end
for zoneIndex = 1, config.zoneCount do
	if not zonesWithPack[zoneIndex] then
		table.insert(packProblems, "zone " .. tostring(zoneIndex) .. " has no pack")
	end
end
check(
	"config.packs lists packs with unique ids, a zone, a plain-text name and a colour at least 4.5:1 on navy",
	#packProblems == 0 and #config.packs >= config.zoneCount,
	if #packProblems == 0 then string.format("%d packs, every zone covered, lowest pack contrast %.2f:1 (%s)", #config.packs, minPackContrast, minPackName) else table.concat(packProblems, "; ")
)

-- 2. Normalize rule: unknown ids dropped, duplicates removed, order stable, old save safe.
local firstId = config.packs[1].id
local lastId = config.packs[#config.packs].id
local reversed = {}
for index = #config.packs, 1, -1 do
	table.insert(reversed, config.packs[index].id)
end
table.insert(reversed, lastId)
table.insert(reversed, "not_a_real_pack")
table.insert(reversed, 42)
local normalized = Rules.normalizeFoundPacks(config, reversed)
local stable = true
for index, id in normalized do
	if id ~= config.packs[index].id then
		stable = false
	end
end
local normalizedAgain = Rules.normalizeFoundPacks(config, normalized)
local noDuplicates = #normalized == #config.packs
for index, id in normalized do
	for other = index + 1, #normalized do
		if normalized[other] == id then
			noDuplicates = false
		end
	end
end
local setNormalized = Rules.normalizeFoundPacks(config, { [lastId] = true, [firstId] = true })
check(
	"normalizeFoundPacks drops unknown ids and duplicates and returns a stable config order",
	#normalized == #config.packs
		and noDuplicates
		and stable
		and normalized[1] == firstId
		and normalized[#normalized] == lastId
		and #normalizedAgain == #normalized
		and normalizedAgain[1] == firstId
		and #setNormalized == 2
		and setNormalized[1] == firstId
		and setNormalized[2] == lastId
		and #Rules.normalizeFoundPacks(config, nil) == 0
		and #Rules.normalizeFoundPacks(config, "bad") == 0
		and #Rules.normalizeFoundPacks(config, { 1, true, {} }) == 0,
	string.format("%d ids in, %d kept, unknown dropped, duplicates removed, order stable", #reversed, #normalized)
)

-- 3. One pack marked per take, once per pack per player; zone order is config order.
local found = {}
local markedIds = {}
local duplicate = false
local total = #config.packs
for _ = 1, total + 2 do
	local zoneIndex = config.packs[#markedIds + 1 <= total and #markedIds + 1 or total].zone
	local before = #found
	local nextList, packId = Rules.markPackFound(config, found, zoneIndex)
	found = nextList
	if packId ~= nil then
		for _, id in markedIds do
			if id == packId then
				duplicate = true
			end
		end
		table.insert(markedIds, packId)
		if #found ~= before + 1 then
			duplicate = true
		end
	end
end
local zone1FoundA = Rules.markPackFound(config, {}, 1)
local zone1FoundB = Rules.markPackFound(config, zone1FoundA, 1)
local zone1FoundC = Rules.markPackFound(config, zone1FoundB, 1)
local zone2AfterZone1 = Rules.markPackFound(config, zone1FoundC, 2)
check(
	"each take marks one unfound pack of that zone; no pack is counted twice",
	#zone1FoundA == 1
		and zone1FoundA[1] == "z1_solo"
		and #zone1FoundB == 2
		and zone1FoundB[2] == "z1_noblesse"
		and #zone1FoundC == 2
		and #zone2AfterZone1 == 3
		and zone2AfterZone1[3] == "z2_tower"
		and not duplicate
		and #markedIds == total,
	string.format("zone 1 takes give %s then %s then nothing; %d packs marked once across all zones", zone1FoundA[1], zone1FoundB[2], #markedIds)
)

-- 4. Every pack appears in the panel across its pages; unfound packs are never named.
local pageSize = config.hudIndexPageSize
local panelPages = Rules.indexPageCount(config, pageSize)
local seenInPanel = {}
local unfoundLeaked = {}
local rowsInsideLimit = true
for page = 1, panelPages do
	local rows = Rules.indexRows(config, {}, page, pageSize)
	if #rows > pageSize then
		rowsInsideLimit = false
	end
	for _, row in rows do
		seenInPanel[row.id] = true
		local name = nil
		for _, pack in config.packs do
			if pack.id == row.id then
				name = pack.name
			end
		end
		if name ~= nil and string.find(row.text, name, 1, true) ~= nil then
			table.insert(unfoundLeaked, row.id)
		end
		if string.find(row.text, config.hudText.indexHidden, 1, true) == nil then
			table.insert(unfoundLeaked, row.id .. " has no hidden text")
		end
		if row.found ~= false or row.color ~= config.hudColors.dim then
			table.insert(unfoundLeaked, row.id .. " is not dimmed")
		end
	end
end
for _, pack in config.packs do
	if not seenInPanel[pack.id] then
		table.insert(unfoundLeaked, pack.id .. " never appears in the panel")
	end
end
local allFound = {}
for _, pack in config.packs do
	table.insert(allFound, pack.id)
end
local shownNames = 0
for page = 1, panelPages do
	local rows = Rules.indexRows(config, allFound, page, pageSize)
	for _, row in rows do
		if row.found == true and string.find(row.text, "???" , 1, true) == nil then
			shownNames += 1
		end
	end
end
local clampOk = Rules.clampIndexPage(config, 0, pageSize) == 1
	and Rules.clampIndexPage(config, 99, pageSize) == panelPages
	and Rules.clampIndexPage(config, -3, pageSize) == 1
check(
	"every pack appears in the INDEX panel by zone across its pages; unfound packs show ??? dimmed and are never named",
	#unfoundLeaked == 0
		and rowsInsideLimit
		and shownNames == #config.packs
		and Rules.indexPageCount(config, pageSize) == math.ceil(#config.packs / pageSize)
		and clampOk,
	string.format("%d packs, %d pages of %d rows, found names shown %d, unfound leaked %d", #config.packs, panelPages, pageSize, shownNames, #unfoundLeaked)
)

-- 5. No dead INDEX widget: toggle, panel, page buttons and handlers.
local handlersDefined = {}
for name in string.gmatch(clientSource, "handlers%.([%w_]+) = function") do
	handlersDefined[name] = true
end
local toggleRect = resolveRect(byName.IndexToggle, DESIGN_WIDTH, DESIGN_HEIGHT)
local prevRect = resolveRect(byName.IndexPagePrev, DESIGN_WIDTH, DESIGN_HEIGHT)
local nextRect = resolveRect(byName.IndexPageNext, DESIGN_WIDTH, DESIGN_HEIGHT)
local indexPanelRect = resolveRect(byName.IndexPanel, DESIGN_WIDTH, DESIGN_HEIGHT)
check(
	"INDEX button (96 x 44 at x=40 y=120), panel and PREV/NEXT page buttons all have real handlers",
	byName.IndexToggle ~= nil
		and toggleRect.w == 96
		and toggleRect.h == 44
		and toggleRect.x == 40
		and toggleRect.y == 120
		and byName.IndexToggle.handler == "indexToggle"
		and handlersDefined.indexToggle == true
		and byName.IndexPanel.kind == "panel"
		and byName.IndexPanel.visible == false
		and byName.IndexPanel.parent == nil
		and string.find(clientSource, "panel.Visible = not panel.Visible", 1, true) ~= nil
		and byName.IndexPagePrev.handler == "indexPrev"
		and byName.IndexPageNext.handler == "indexNext"
		and handlersDefined.indexPrev == true
		and handlersDefined.indexNext == true
		and byName.IndexPagePrev.delta == -1
		and byName.IndexPageNext.delta == 1
		and string.find(clientSource, "changeIndexPage(widget.delta)", 1, true) ~= nil
		and string.find(clientSource, "Rules.clampIndexPage(config, indexPage + delta", 1, true) ~= nil
		and string.find(clientSource, "remotes:WaitForChild(\"FoundPacks\")", 1, true) ~= nil
		and string.find(clientSource, "foundPacks.OnClientEvent:Connect", 1, true) ~= nil
		and string.find(clientSource, "Rules.indexRows(config, indexFound, indexPage, pageSize)", 1, true) ~= nil,
	string.format("INDEX %gx%g at x=%.0f y=%.0f; %d page buttons with delta -1/+1; handlers in client", toggleRect.w, toggleRect.h, toggleRect.x, toggleRect.y, 2)
)

-- 6. Sizes, contrast and the 812 x 375 safe area for the INDEX widgets.
local indexProblems = {}
local minIndexText = math.huge
for _, widget in layout.widgets do
	if widget.name == "IndexPanel" or widget.parent == "IndexPanel" then
		local rect = resolveRect(widget, DESIGN_WIDTH, DESIGN_HEIGHT)
		if rect.x < -1e-6 or rect.y < -1e-6 or rect.x2 > DESIGN_WIDTH + 1e-6 or rect.y2 > DESIGN_HEIGHT + 1e-6 then
			table.insert(indexProblems, widget.name .. " leaves the safe area")
		end
		if widget.parent == "IndexPanel" then
			if rect.x < indexPanelRect.x - 1e-6 or rect.y < indexPanelRect.y - 1e-6 or rect.x2 > indexPanelRect.x2 + 1e-6 or rect.y2 > indexPanelRect.y2 + 1e-6 then
				table.insert(indexProblems, widget.name .. " leaves IndexPanel")
			end
		end
		if widget.kind == "button" then
			if rect.w < MIN_TOUCH - 1e-6 or rect.h < MIN_TOUCH - 1e-6 then
				table.insert(indexProblems, string.format("%s=%gx%g", widget.name, rect.w, rect.h))
			end
		end
		if widget.kind ~= "panel" then
			minIndexText = math.min(minIndexText, widget.textSize)
			if widget.textSize < MIN_TEXT then
				table.insert(indexProblems, string.format("%s text %g", widget.name, widget.textSize))
			end
		end
	end
end
local dimContrast = contrastRatio(config.hudColors.dim, config.hudColors.panel)
if dimContrast < MIN_CONTRAST - 1e-6 then
	table.insert(indexProblems, string.format("dim on panel %.2f:1", dimContrast))
end
local buttonContrast = contrastRatio(config.hudColors.text, config.hudColors.blueDark)
if buttonContrast < MIN_CONTRAST - 1e-6 then
	table.insert(indexProblems, string.format("text on blueDark %.2f:1", buttonContrast))
end
if byName.IndexToggle.visible then
	for _, keepoutName in { "hudKeepoutThumbstick", "hudKeepoutJump" } do
		local keep = config[keepoutName]
		local keepX = if keepoutName == "hudKeepoutThumbstick" then keep.x else DESIGN_WIDTH - keep.x - keep.width
		local keepY = DESIGN_HEIGHT - keep.y - keep.height
		if toggleRect.x < keepX + keep.width and keepX < toggleRect.x2 and toggleRect.y < keepY + keep.height and keepY < toggleRect.y2 then
			table.insert(indexProblems, "IndexToggle overlaps " .. keepoutName)
		end
	end
end
check(
	"INDEX widgets stay inside the 812 x 375 safe area and their panel; touch 44 px+, text 14 px+, contrast 4.5:1+",
	#indexProblems == 0
		and indexPanelRect.x >= 0
		and indexPanelRect.y2 <= DESIGN_HEIGHT
		and prevRect.w >= MIN_TOUCH
		and nextRect.w >= MIN_TOUCH
		and prevRect.h >= MIN_TOUCH
		and nextRect.h >= MIN_TOUCH,
	(if #indexProblems == 0
		then string.format("panel %gx%g at x=%.0f y=%.0f; page buttons %gx%g; smallest text %g px; dim on navy %.2f:1; text on navy blue %.2f:1", indexPanelRect.w, indexPanelRect.h, indexPanelRect.x, indexPanelRect.y, prevRect.w, prevRect.h, minIndexText, dimContrast, buttonContrast)
		else table.concat(indexProblems, "; "))
)

-- 7. Server marks a found pack once at pickup and sends the list to that player only; saved shape and version note.
local foundFireSites = 0
for _ in string.gmatch(serverSource, "foundPacks:FireClient%(") do
	foundFireSites += 1
end
check(
	"the server marks one pack at pickup, saves foundPacks in save version 2, and sends the list only to that player",
	string.find(playerDataSource, "local SAVE_VERSION = 2", 1, true) ~= nil
		and string.find(playerDataSource, "foundPacks = table.clone(state.foundPacks)", 1, true) ~= nil
		and string.find(playerDataSource, "state.foundPacks = Rules.normalizeFoundPacks(config, raw.foundPacks)", 1, true) ~= nil
		and string.find(playerDataSource, "Rules.markPackFound(config, state.foundPacks, zoneIndex)", 1, true) ~= nil
		and string.find(playerDataSource, "foundListener(player, table.clone(list))", 1, true) ~= nil
		and string.find(playerDataSource, "foundListener(player, table.clone(state.foundPacks))", 1, true) ~= nil
		and string.find(itemsSource, "PlayerData.markFound(player, zoneIndex)", 1, true) ~= nil
		and select(2, string.gsub(itemsSource, "PlayerData%.markFound%(", "")) == 1
		and string.find(serverSource, "newRemote(\"FoundPacks\")", 1, true) ~= nil
		and string.find(serverSource, "PlayerData.setFoundListener(function(player: Player, list: { string })", 1, true) ~= nil
		and foundFireSites == 1,
	string.format("save version 2; foundPacks saved with each save; markFound called once in Items.tryPickup; %d FoundPacks:FireClient site in server", foundFireSites)
)

-- 8. The index is a collection and survives rebirth; old saves with no found list load empty.
local state = { coins = config.rebirthCost + 5, items = { [1] = 2 }, rebirths = 0, foundPacks = Rules.markPackFound(config, {}, 1) }
local beforeRebirth = #state.foundPacks
local nextState = Rules.rebirth(config, state)
local rebirthKeeps = nextState ~= nil
if nextState ~= nil then
	-- Same field copy Economy.rebirth does: coins, items, rebirths only.
	state.coins = nextState.coins
	state.items = nextState.items
	state.rebirths = nextState.rebirths
end
local afterRebirth = #state.foundPacks
local oldSave = { coins = 50, items = { 1 }, rebirths = 1, upgrades = 2, plotIndex = 0 }
local oldNormalized = Rules.normalizeFoundPacks(config, oldSave.foundPacks)
local nextTakeAfterRebirth = Rules.markPackFound(config, state.foundPacks, 1)
check(
	"found packs survive rebirth and an old save with no found list loads with an empty index",
	rebirthKeeps
		and state.rebirths == 1
		and afterRebirth == beforeRebirth
		and state.foundPacks[1] == "z1_solo"
		and #oldNormalized == 0
		and #nextTakeAfterRebirth == beforeRebirth + 1
		and nextTakeAfterRebirth[#nextTakeAfterRebirth] == "z1_noblesse"
		and string.find(economySource, "foundPacks", 1, true) == nil,
	string.format("found %d before rebirth, %d after; old save with no foundPacks gives %d ids", beforeRebirth, afterRebirth, #oldNormalized)
)

-- 9. Panel numbers go through the one formatter; known titles come from config text only.
check(
	"the INDEX panel title numbers go through Format.number and the client has no raw number formatting",
	string.find(clientSource, "Format.number(config, current)", 1, true) ~= nil
		and string.find(clientSource, "Format.number(config, pages)", 1, true) ~= nil
		and string.find(clientSource, "config.hudText.indexTitle", 1, true) ~= nil
		and string.find(clientSource, "config.hudText.indexRow", 1, true) == nil
		and string.find(clientSource, "tostring(", 1, true) == nil
		and Format.number(config, 2) == "2",
	"title 'INDEX 1/2'; rows built by Rules.indexRows from config.hudText"
)

print(string.format("PASS: %d pack index checks", checks))
