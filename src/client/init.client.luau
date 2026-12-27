--[[
	Client — phone-first HUD drawn from one widget list.

	What: builds every HUD widget from Shared.HudLayout (top info and save
	status, hint, left SHOP, INDEX and UNITS buttons, top-right SOUND button and
	panel, bottom-left Speed, Cash, Units and Income readouts, bottom-centre
	5-slot hotbar, right-side plot, buy and rebirth buttons, SHOP upgrade list,
	INDEX panel, UNITS panel and centre notice). It never decides a reward or a
	price: it reads player attributes and fires request remotes.
	Reads: config (hud layout, hudText, hudColors, itemName, rebirthCost,
	sessionLength, sound settings, upgrade ladder, hatchMaxRigsPerPlot); player
	attributes Coins, Income, Rebirths, RebirthCost, UpgradeCost, UpgradeLevel, Carrying,
	CarryingZone, Plot, SessionLeft, SaveStatus, Units, SoundEffects,
	SoundRewards, SoundMusic;
	ReplicatedStorage.Remotes events ClaimPlot, ReleasePlot, DropItem, Rebirth,
	BuyUpgrade, PlaySound, SetSoundVolume, ShowNotice, FoundPacks (the pack
	index list for this player), UnitsList (units per variant for this player)
	and RequestUnits (asks the server for a fresh units list when the UNITS
	panel opens).
	Calls: Shared.HudLayout.build, Shared.Format.number (the one number
	formatter), Shared.Rules.upgradeCost, Shared.Rules.indexRows,
	Shared.Rules.indexPageCount, Shared.Rules.clampIndexPage,
	Shared.UnitPanel rows/pageCount/clampPage/footer/totalIncome/isEmpty,
	Shared.Sound play and setGroupVolume; fires ClaimPlot, ReleasePlot, DropItem,
	Rebirth, BuyUpgrade, SetSoundVolume, RequestUnits.
	No server modules.
]]--

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local config = require(ReplicatedStorage:WaitForChild("Config"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local claimPlot = remotes:WaitForChild("ClaimPlot") :: RemoteEvent
local releasePlot = remotes:WaitForChild("ReleasePlot") :: RemoteEvent
local dropItem = remotes:WaitForChild("DropItem") :: RemoteEvent
local rebirth = remotes:WaitForChild("Rebirth") :: RemoteEvent
local buyUpgrade = remotes:WaitForChild("BuyUpgrade") :: RemoteEvent
local playSound = remotes:WaitForChild("PlaySound") :: RemoteEvent
local setSoundVolume = remotes:WaitForChild("SetSoundVolume") :: RemoteEvent
local showNotice = remotes:WaitForChild("ShowNotice") :: RemoteEvent
local foundPacks = remotes:WaitForChild("FoundPacks") :: RemoteEvent
local unitsList = remotes:WaitForChild("UnitsList") :: RemoteEvent
local requestUnits = remotes:WaitForChild("RequestUnits") :: RemoteEvent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundController = require(Shared:WaitForChild("Sound"))
local Format = require(Shared:WaitForChild("Format"))
local HudLayout = require(Shared:WaitForChild("HudLayout"))
local Rules = require(Shared:WaitForChild("Rules"))
local UnitPanel = require(Shared:WaitForChild("UnitPanel"))

local function color3(rgb): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "StarterHud"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = player:WaitForChild("PlayerGui")

local widgets: { [string]: GuiObject } = {}
local buttons: { [string]: TextButton } = {}
local labels: { [string]: TextLabel } = {}
local sound = SoundController.new(config.sounds, config.soundGroups)
local soundGroupsOrder = { "effects", "rewards", "music" }
local soundAttributes = { effects = "SoundEffects", rewards = "SoundRewards", music = "SoundMusic" }
local soundNames = { effects = "Effects", rewards = "Rewards", music = "Music" }
local handlers = {}
local indexFound: { string } = {}
local indexPage = 1
local unitsOwned: { [string]: number } = {}
local unitsPage = 1

local function soundValueFor(groupKey: string): number
	local value = tonumber(player:GetAttribute(soundAttributes[groupKey]))
	if value == nil then
		value = config.soundDefaults[groupKey]
	end
	return math.clamp(math.floor(value + 0.5), config.soundMin, config.soundMax)
end

local function applySoundSetting(groupKey: string)
	local value = soundValueFor(groupKey)
	local valueLabel = labels["Sound" .. soundNames[groupKey] .. "Value"]
	if valueLabel ~= nil then
		valueLabel.Text = Format.number(config, value)
	end
	local group = config.soundGroups[groupKey]
	if group ~= nil then
		sound:setGroupVolume(groupKey, group.volume * value / 100)
	end
end

local function createWidgetInstance(widget): GuiObject
	local class = "TextLabel"
	if widget.kind == "button" or widget.kind == "slot" then
		class = "TextButton"
	elseif widget.kind == "panel" or widget.kind == "chip" then
		class = "Frame"
	end
	local instance = Instance.new(class) :: any
	instance.Name = widget.name
	instance.Position = UDim2.new(widget.pos.xs, widget.pos.xo, widget.pos.ys, widget.pos.yo)
	instance.Size = UDim2.new(widget.size.ws, widget.size.wo, widget.size.hs, widget.size.ho)
	instance.BackgroundColor3 = color3(widget.background)
	instance.BackgroundTransparency = widget.backgroundTransparency
	instance.BorderSizePixel = 0
	instance.Visible = widget.visible
	if widget.corner > 0 then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, widget.corner)
		corner.Parent = instance
	end
	if widget.kind ~= "panel" and widget.kind ~= "chip" then
		instance.Font = Enum.Font.GothamBold
		instance.Text = widget.text
		instance.TextColor3 = color3(widget.textColor)
		instance.TextSize = widget.textSize
		instance.TextScaled = false
		instance.TextWrapped = widget.wrap == true
		instance.TextXAlignment = if widget.textX == "left" then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
		instance.TextYAlignment = if widget.textY == "top" then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center
	end
	if widget.kind == "button" or widget.kind == "slot" then
		instance.AutoButtonColor = widget.autoButtonColor == true
	end
	local parent: Instance = screenGui
	if widget.parent ~= nil then
		parent = widgets[widget.parent]
	end
	instance.Parent = parent
	widgets[widget.name] = instance
	if widget.kind == "button" or widget.kind == "slot" then
		buttons[widget.name] = instance
		if widget.handler ~= nil then
			instance.Activated:Connect(function()
				local handler = handlers[widget.handler]
				if handler ~= nil then
					handler(widget)
				end
			end)
		end
	elseif widget.kind == "label" or widget.kind == "notice" then
		labels[widget.name] = instance
	end
	return instance
end

local layout = HudLayout.build(config)
for _, widget in layout.widgets do
	createWidgetInstance(widget)
end

local noticeToken = 0
local noticeTween: Tween? = nil
local noticeLabel = labels.Notice

local function showNoticeText(message: string)
	noticeToken += 1
	local token = noticeToken
	if noticeTween ~= nil then
		noticeTween:Cancel()
		noticeTween = nil
	end
	noticeLabel.Text = message
	noticeLabel.Visible = true
	noticeLabel.TextTransparency = 1
	noticeLabel.BackgroundTransparency = 1
	local fade = config.hudNoticeFadeSeconds
	local info = TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	noticeTween = TweenService:Create(noticeLabel, info, {
		TextTransparency = 0,
		BackgroundTransparency = config.hudPanelTransparency,
	})
	noticeTween:Play()
	task.delay(fade + config.hudNoticeHoldSeconds, function()
		if token ~= noticeToken then
			return
		end
		local outInfo = TweenInfo.new(fade, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		noticeTween = TweenService:Create(noticeLabel, outInfo, {
			TextTransparency = 1,
			BackgroundTransparency = 1,
		})
		noticeTween:Play()
		task.delay(fade, function()
			if token == noticeToken then
				noticeLabel.Visible = false
			end
		end)
	end)
end

showNotice.OnClientEvent:Connect(function(kind: string)
	if kind == "steal" then
		showNoticeText(config.hudText.noticeSteal)
	elseif kind == "caught" then
		showNoticeText(config.hudText.noticeCaught)
	end
end)

local function refreshInfo()
	local coins = tonumber(player:GetAttribute("Coins")) or 0
	local income = tonumber(player:GetAttribute("Income")) or 0
	local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
	local plot = tonumber(player:GetAttribute("Plot")) or 0
	local sessionLeft = math.floor(tonumber(player:GetAttribute("SessionLeft")) or config.sessionLength)
	local minutes = math.ceil(sessionLeft / config.timeSecondsPerMinute)
	local saveStatus = player:GetAttribute("SaveStatus")
	if type(saveStatus) ~= "string" then
		saveStatus = config.hudText.loading
	end

	labels.Info.Text = string.format(
		config.hudText.info,
		Format.number(config, coins),
		Format.number(config, income),
		Format.number(config, rebirths),
		if plot > 0 then Format.number(config, plot) else config.hudText.none,
		Format.number(config, minutes) .. config.hudText.minutesSuffix
	)
	labels.SaveStatus.Text = config.hudText.savePrefix .. saveStatus
	labels.CashLabel.Text = string.format(config.hudText.cash, Format.number(config, coins))
	local unitsShown = math.floor(tonumber(player:GetAttribute("Units")) or 0)
	labels.UnitsLabel.Text = string.format(
		config.hudText.units,
		Format.number(config, unitsShown),
		Format.number(config, config.hatchMaxRigsPerPlot)
	)
	labels.IncomeLabel.Text = string.format(
		config.hudText.income,
		Format.number(config, UnitPanel.totalIncome(config, unitsOwned))
	)
end

local function refreshHintAndPlot()
	local coins = tonumber(player:GetAttribute("Coins")) or 0
	local plot = tonumber(player:GetAttribute("Plot")) or 0
	local rebirthCost = tonumber(player:GetAttribute("RebirthCost")) or Rules.rebirthCost(config, 0)
	local carrying = player:GetAttribute("Carrying") == true
	local plotButton = buttons.PlotButton
	if plot > 0 and carrying then
		plotButton.Text = config.hudText.plotLocked
		plotButton.Active = false
		plotButton.AutoButtonColor = false
	else
		plotButton.Text = if plot > 0 then config.hudText.plotRelease else config.hudText.plotClaim
		plotButton.Active = true
		plotButton.AutoButtonColor = true
	end

	if carrying then
		labels.Hint.Text = config.hudText.hintCarrying
	elseif plot == 0 then
		labels.Hint.Text = config.hudText.hintNoPlot
	elseif coins >= rebirthCost then
		labels.Hint.Text = string.format(
			config.hudText.hintRebirth,
			Format.number(config, rebirthCost),
			config.itemName
		)
	else
		labels.Hint.Text = string.format(config.hudText.hintDefault, config.itemName)
	end
end

local function refreshHotbar()
	local carrying = player:GetAttribute("Carrying") == true
	local zoneIndex = tonumber(player:GetAttribute("CarryingZone")) or 0
	local lockedSlot = if carrying and zoneIndex >= 1 and zoneIndex <= config.hudHotbarSlots then zoneIndex else 0
	for slotIndex = 1, config.hudHotbarSlots do
		local slot = buttons["HotbarSlot" .. slotIndex]
		local nameLabel = labels["HotbarSlot" .. slotIndex .. "Name"]
		local locked = slotIndex == lockedSlot
		slot.Text = Format.number(config, slotIndex)
		slot.BackgroundColor3 = color3(if locked then config.hudColors.slotLocked else config.hudColors.slotEmpty)
		slot.Active = locked
		slot.AutoButtonColor = locked
		nameLabel.Text = if locked then config.itemName else ""
	end
end

local function refreshShop()
	local coins = tonumber(player:GetAttribute("Coins")) or 0
	local level = math.floor(tonumber(player:GetAttribute("UpgradeLevel")) or 0)
	for rowIndex = 1, config.hudShopRowCount do
		local rowLevel = level + rowIndex - 1
		local cost = Rules.upgradeCost(config, rowLevel)
		local row = labels["ShopRow" .. rowIndex]
		if cost == nil then
			row.Text = config.hudText.shopMax
		else
			row.Text = string.format(
				config.hudText.shopRow,
				Format.number(config, rowLevel + 1),
				Format.number(config, cost)
			)
		end
	end
	local nextCost = Rules.upgradeCost(config, level)
	local buy = buttons.ShopBuy
	local upgradeButton = buttons.UpgradeButton
	if nextCost == nil then
		buy.Text = config.hudText.shopBuyMax
		buy.Active = false
		buy.AutoButtonColor = false
		upgradeButton.Active = false
		upgradeButton.AutoButtonColor = false
	else
		buy.Text = string.format(config.hudText.shopBuy, Format.number(config, nextCost))
		buy.Active = coins >= nextCost
		buy.AutoButtonColor = coins >= nextCost
		upgradeButton.Active = coins >= nextCost
		upgradeButton.AutoButtonColor = coins >= nextCost
	end
end

local function refreshIndex()
	local pageSize = config.hudIndexPageSize
	local pages = Rules.indexPageCount(config, pageSize)
	indexPage = Rules.clampIndexPage(config, indexPage, pageSize)
	local rows, current = Rules.indexRows(config, indexFound, indexPage, pageSize)
	labels.IndexTitle.Text = string.format(
		config.hudText.indexTitle,
		Format.number(config, current),
		Format.number(config, pages)
	)
	for rowIndex = 1, pageSize do
		local label = labels["IndexRow" .. rowIndex]
		local row = rows[rowIndex]
		if row == nil then
			label.Text = ""
		else
			label.Text = row.text
			label.TextColor3 = color3(row.color)
		end
	end
	local prev = buttons.IndexPagePrev
	local next = buttons.IndexPageNext
	prev.Active = current > 1
	prev.AutoButtonColor = current > 1
	next.Active = current < pages
	next.AutoButtonColor = current < pages
end

local function changeIndexPage(delta: number)
	indexPage = Rules.clampIndexPage(config, indexPage + delta, config.hudIndexPageSize)
	refreshIndex()
end

local function refreshUnits()
	local pageSize = config.hudUnitsPageSize
	local pages = UnitPanel.pageCount(config, unitsOwned, pageSize)
	unitsPage = UnitPanel.clampPage(config, unitsOwned, unitsPage, pageSize)
	local rows = UnitPanel.rows(config, unitsOwned, unitsPage, pageSize)
	labels.UnitsTitle.Text = config.hudText.unitsTitle
	labels.UnitsEmpty.Visible = UnitPanel.isEmpty(config, unitsOwned)
	labels.UnitsEmpty.Text = config.hudText.unitsEmpty
	labels.UnitsFooter.Text = UnitPanel.footer(config, unitsOwned)
	for rowIndex = 1, pageSize do
		local label = labels["UnitsRow" .. rowIndex]
		local chip = widgets["UnitsChip" .. rowIndex]
		local row = rows[rowIndex]
		if row == nil then
			label.Text = ""
			label.Visible = false
			chip.Visible = false
		else
			label.Text = row.text
			label.Visible = true
			chip.BackgroundColor3 = color3(row.color)
			chip.Visible = true
		end
	end
	local prev = buttons.UnitsPagePrev
	local next = buttons.UnitsPageNext
	prev.Active = unitsPage > 1
	prev.AutoButtonColor = unitsPage > 1
	next.Active = unitsPage < pages
	next.AutoButtonColor = unitsPage < pages
end

local function changeUnitsPage(delta: number)
	unitsPage = UnitPanel.clampPage(config, unitsOwned, unitsPage + delta, config.hudUnitsPageSize)
	refreshUnits()
end

local function refreshSpeed()
	local character = player.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	local walkSpeed = if humanoid ~= nil then humanoid.WalkSpeed else config.walkSpeed
	labels.SpeedLabel.Text = string.format(config.hudText.speed, Format.number(config, walkSpeed))
end

local function refresh()
	refreshInfo()
	refreshHintAndPlot()
	refreshHotbar()
	refreshShop()
	refreshIndex()
	refreshUnits()
	refreshSpeed()
end

handlers.toggleShop = function(_widget)
	local panel = widgets.ShopPanel
	panel.Visible = not panel.Visible
end

handlers.toggleSound = function(_widget)
	local panel = widgets.SoundPanel
	panel.Visible = not panel.Visible
end

handlers.indexToggle = function(_widget)
	local panel = widgets.IndexPanel
	panel.Visible = not panel.Visible
end

handlers.indexPrev = function(widget)
	changeIndexPage(widget.delta)
end

handlers.indexNext = function(widget)
	changeIndexPage(widget.delta)
end

handlers.unitsToggle = function(_widget)
	local panel = widgets.UnitsPanel
	panel.Visible = not panel.Visible
	if panel.Visible then
		requestUnits:FireServer()
	end
end

handlers.unitsPrev = function(widget)
	changeUnitsPage(widget.delta)
end

handlers.unitsNext = function(widget)
	changeUnitsPage(widget.delta)
end

handlers.soundMinus = function(widget)
	local key = widget.settingKey
	local nextValue = math.clamp(soundValueFor(key) + widget.delta, config.soundMin, config.soundMax)
	setSoundVolume:FireServer(key, nextValue)
end

handlers.soundPlus = function(widget)
	local key = widget.settingKey
	local nextValue = math.clamp(soundValueFor(key) + widget.delta, config.soundMin, config.soundMax)
	setSoundVolume:FireServer(key, nextValue)
end

handlers.shopBuy = function(_widget)
	buyUpgrade:FireServer()
end

handlers.upgrade = function(_widget)
	buyUpgrade:FireServer()
end

handlers.rebirth = function(_widget)
	rebirth:FireServer()
end

handlers.drop = function(widget)
	local zoneIndex = tonumber(player:GetAttribute("CarryingZone")) or 0
	if player:GetAttribute("Carrying") == true and widget.slotIndex == zoneIndex then
		dropItem:FireServer()
	end
end

handlers.plot = function(_widget)
	local plot = tonumber(player:GetAttribute("Plot")) or 0
	if plot > 0 then
		releasePlot:FireServer()
	else
		claimPlot:FireServer()
	end
end

for _, key in soundGroupsOrder do
	player:GetAttributeChangedSignal(soundAttributes[key]):Connect(function()
		applySoundSetting(key)
	end)
	applySoundSetting(key)
end

	for _, attributeName in { "Coins", "Income", "Rebirths", "RebirthCost", "UpgradeCost", "UpgradeLevel", "Carrying", "CarryingZone", "Plot", "SessionLeft", "SaveStatus", "Units" } do
	player:GetAttributeChangedSignal(attributeName):Connect(refresh)
end

player.CharacterAdded:Connect(function()
	task.defer(refreshSpeed)
end)

task.spawn(function()
	while true do
		task.wait(config.hudSpeedRefreshSeconds)
		refreshSpeed()
	end
end)

foundPacks.OnClientEvent:Connect(function(list)
	indexFound = if type(list) == "table" then list else {}
	refreshIndex()
end)

unitsList.OnClientEvent:Connect(function(list)
	unitsOwned = if type(list) == "table" then list else {}
	refreshUnits()
	refreshInfo()
end)

playSound.OnClientEvent:Connect(function(moment: string)
	sound:play(moment)
end)
sound:play("music")

refresh()
