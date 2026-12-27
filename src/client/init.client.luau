--[[
	Client — a small phone-first HUD.

	What: shows coins, income, rebirths, plot, session clock and save status.
	It also shows CLAIM PLOT / RELEASE PLOT, UPGRADE, DROP ITEM and REBIRTH
	buttons. It never decides a reward.
	Reads: config (HUD layout, itemName, rebirthCost, sessionLength); player
	attributes Coins, Income, Rebirths, UpgradeCost, UpgradeLevel, Carrying,
	Plot, SessionLeft, SaveStatus; ReplicatedStorage.Remotes events ClaimPlot,
	ReleasePlot, DropItem, Rebirth, BuyUpgrade and PlaySound.
	It also shows a small SOUND button that opens a navy glass panel with one
	0 to 100 control per group (Effects, Rewards, Music). Each change fires
	SetSoundVolume; the server saves it and mirrors it in the player attributes
	SoundEffects, SoundRewards and SoundMusic.
	Calls: fires those requests to the server; plays sound moments locally
	through Shared.Sound (SoundService groups from config); lowers each group
	with setGroupVolume from the saved settings. No server modules.
]]

local Players = game:GetService("Players")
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
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundController = require(Shared:WaitForChild("Sound"))

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "StarterHud"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = player:WaitForChild("PlayerGui")

local function makeLabel(name: string, position: UDim2, size: UDim2, text: string): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = Color3.fromRGB(24, 28, 40)
	label.BackgroundTransparency = config.hudPanelTransparency
	label.BorderSizePixel = 0
	label.Text = text
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = true
	label.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, config.hudPanelCorner)
	corner.Parent = label
	return label
end

local function makeButton(name: string, position: UDim2, size: UDim2, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.Text = text
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.TextScaled = true
	button.AutoButtonColor = true
	button.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, config.hudButtonCorner)
	corner.Parent = button
	return button
end

local edge = config.hudEdgeInset
local infoLabel = makeLabel(
	"Info",
	UDim2.fromOffset(edge, edge),
	UDim2.new(config.hudInfoWidthFraction, -edge * 2, 0, config.hudTopHeight),
	"Loading..."
)
local saveLabel = makeLabel(
	"SaveStatus",
	UDim2.new(config.hudInfoWidthFraction, edge, 0, edge),
	UDim2.new(config.hudSaveWidthFraction, -edge * 2, 0, config.hudTopHeight),
	"Save: ..."
)
local hintLabel = makeLabel(
	"Hint",
	UDim2.new(config.hudCenter, -config.hudHintWidth / 2, 1, -config.hudHintBottomOffset),
	UDim2.fromOffset(config.hudHintWidth, config.hudHintHeight),
	""
)
hintLabel.TextWrapped = true

local swapButton = makeButton(
	"SwapPlot",
	UDim2.new(config.hudCenter, -config.hudButtonWidth - config.hudButtonGap / 2, 1, -config.hudButtonBottomOffset),
	UDim2.fromOffset(config.hudButtonWidth, config.hudButtonHeight),
	"CLAIM PLOT",
	Color3.fromRGB(54, 120, 210)
)
local rebirthButton = makeButton(
	"Rebirth",
	UDim2.new(config.hudCenter, config.hudButtonGap / 2, 1, -config.hudButtonBottomOffset),
	UDim2.fromOffset(config.hudButtonWidth, config.hudButtonHeight),
	"REBIRTH",
	Color3.fromRGB(150, 80, 210)
)
local upgradeButton = makeButton(
	"Upgrade",
	UDim2.new(config.hudCenter, -config.hudButtonWidth / 2, 1, -config.hudUpgradeBottomOffset),
	UDim2.fromOffset(config.hudButtonWidth, config.hudButtonHeight),
	"UPGRADE",
	Color3.fromRGB(60, 170, 120)
)
local dropButton = makeButton(
	"Drop",
	UDim2.new(config.hudCenter, -config.hudDropWidth / 2, 1, -config.hudDropBottomOffset),
	UDim2.fromOffset(config.hudDropWidth, config.hudButtonHeight),
	"DROP ITEM",
	Color3.fromRGB(214, 52, 52)
)

-- Sound settings: a small SOUND button opens a navy glass panel with one
-- 0 to 100 control per group. Each step fires SetSoundVolume; the saved value
-- comes back as a player attribute and lowers that SoundGroup volume.
local sound = SoundController.new(config.sounds, config.soundGroups)
local soundGroupsOrder = { "effects", "rewards", "music" }
local soundLabels = { effects = "Effects", rewards = "Rewards", music = "Music" }
local soundAttributes = { effects = "SoundEffects", rewards = "SoundRewards", music = "SoundMusic" }
local soundToggle = makeButton(
	"SoundToggle",
	UDim2.new(1, -edge - config.hudSoundButtonWidth, 0, edge + config.hudTopHeight + config.hudSoundButtonGap),
	UDim2.fromOffset(config.hudSoundButtonWidth, config.hudSoundButtonHeight),
	"SOUND",
	Color3.fromRGB(38, 58, 96)
)
soundToggle.TextScaled = false
soundToggle.TextSize = config.hudSoundTextSize

local soundPanel = Instance.new("Frame")
soundPanel.Name = "SoundPanel"
soundPanel.BackgroundColor3 = Color3.fromRGB(24, 28, 40)
soundPanel.BackgroundTransparency = config.hudPanelTransparency
soundPanel.BorderSizePixel = 0
soundPanel.Position = UDim2.new(
	1,
	-edge - config.hudSoundPanelWidth,
	0,
	edge + config.hudTopHeight + config.hudSoundButtonHeight + config.hudSoundButtonGap * 2
)
soundPanel.Size = UDim2.fromOffset(
	config.hudSoundPanelWidth,
	config.hudSoundPanelPad * 2
		+ config.hudSoundRowHeight * #soundGroupsOrder
		+ config.hudSoundRowGap * (#soundGroupsOrder - 1)
)
soundPanel.Visible = false
soundPanel.Parent = screenGui
local soundPanelCorner = Instance.new("UICorner")
soundPanelCorner.CornerRadius = UDim.new(0, config.hudPanelCorner)
soundPanelCorner.Parent = soundPanel

local soundValueLabels = {}

local function soundValueFor(groupKey: string): number
	local value = tonumber(player:GetAttribute(soundAttributes[groupKey]))
	if value == nil then
		value = config.soundDefaults[groupKey]
	end
	return math.clamp(math.floor(value + 0.5), config.soundMin, config.soundMax)
end

local function applySoundSetting(groupKey: string)
	local value = soundValueFor(groupKey)
	local valueLabel = soundValueLabels[groupKey]
	if valueLabel ~= nil then
		valueLabel.Text = tostring(value)
	end
	local group = config.soundGroups[groupKey]
	if group ~= nil then
		sound:setGroupVolume(groupKey, group.volume * value / 100)
	end
end

for index, groupKey in soundGroupsOrder do
	local rowTop = config.hudSoundPanelPad + (index - 1) * (config.hudSoundRowHeight + config.hudSoundRowGap)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = groupKey .. "Label"
	nameLabel.BackgroundTransparency = 1
	nameLabel.BorderSizePixel = 0
	nameLabel.Position = UDim2.fromOffset(config.hudSoundPanelPad, rowTop)
	nameLabel.Size = UDim2.fromOffset(config.hudSoundLabelWidth, config.hudSoundRowHeight)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = soundLabels[groupKey]
	nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLabel.TextSize = config.hudSoundTextSize
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Parent = soundPanel

	local plusX = config.hudSoundPanelWidth - config.hudSoundPanelPad - config.hudSoundStepWidth
	local valueX = plusX - config.hudSoundSlotGap - config.hudSoundValueWidth
	local minusX = valueX - config.hudSoundSlotGap - config.hudSoundStepWidth
	local buttonTop = rowTop + (config.hudSoundRowHeight - config.hudSoundStepWidth) / 2

	local function makeStepButton(suffix: string, x: number, text: string, delta: number)
		local button = Instance.new("TextButton")
		button.Name = groupKey .. suffix
		button.Position = UDim2.fromOffset(x, buttonTop)
		button.Size = UDim2.fromOffset(config.hudSoundStepWidth, config.hudSoundStepWidth)
		button.BackgroundColor3 = Color3.fromRGB(54, 120, 210)
		button.BorderSizePixel = 0
		button.Text = text
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = Color3.fromRGB(255, 255, 255)
		button.TextSize = config.hudSoundTextSize
		button.AutoButtonColor = true
		button.Parent = soundPanel
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, config.hudPanelCorner)
		corner.Parent = button
		button.Activated:Connect(function()
			local nextValue = math.clamp(soundValueFor(groupKey) + delta, config.soundMin, config.soundMax)
			setSoundVolume:FireServer(groupKey, nextValue)
		end)
	end

	makeStepButton("Minus", minusX, "-", -config.soundStep)
	makeStepButton("Plus", plusX, "+", config.soundStep)

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = groupKey .. "Value"
	valueLabel.BackgroundTransparency = 1
	valueLabel.BorderSizePixel = 0
	valueLabel.Position = UDim2.fromOffset(valueX, rowTop)
	valueLabel.Size = UDim2.fromOffset(config.hudSoundValueWidth, config.hudSoundRowHeight)
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.Text = tostring(config.soundDefaults[groupKey])
	valueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	valueLabel.TextSize = config.hudSoundTextSize
	valueLabel.TextXAlignment = Enum.TextXAlignment.Center
	valueLabel.Parent = soundPanel
	soundValueLabels[groupKey] = valueLabel
end

soundToggle.Activated:Connect(function()
	soundPanel.Visible = not soundPanel.Visible
end)

for _, groupKey in soundGroupsOrder do
	player:GetAttributeChangedSignal(soundAttributes[groupKey]):Connect(function()
		applySoundSetting(groupKey)
	end)
	applySoundSetting(groupKey)
end

local function formatNumber(value: number): string
	if value % 1 == 0 then
		return string.format("%d", value)
	end
	return string.format("%." .. tostring(config.hudNumberDecimals) .. "f", value)
end

local function refresh()
	local coins = tonumber(player:GetAttribute("Coins")) or 0
	local income = tonumber(player:GetAttribute("Income")) or 0
	local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
	local upgradeCost = tonumber(player:GetAttribute("UpgradeCost")) or 0
	local plot = tonumber(player:GetAttribute("Plot")) or 0
	local carrying = player:GetAttribute("Carrying") == true
	local sessionLeft = math.floor(tonumber(player:GetAttribute("SessionLeft")) or config.sessionLength)
	local saveStatus = tostring(player:GetAttribute("SaveStatus") or "Loading")
	local minutes = math.floor(sessionLeft / config.timeSecondsPerMinute)
	local seconds = sessionLeft % config.timeSecondsPerMinute

	infoLabel.Text = string.format(
		"Coins: %d  +%s/s  |  Rebirths: %d  |  Plot: %s  |  Session: %02d:%02d",
		coins,
		formatNumber(income),
		rebirths,
		if plot > 0 then tostring(plot) else "none",
		minutes,
		seconds
	)
	saveLabel.Text = "Save: " .. saveStatus

	if plot > 0 and carrying then
		swapButton.Text = "DROP ITEM FIRST"
		swapButton.Active = false
		swapButton.AutoButtonColor = false
	else
		swapButton.Text = if plot > 0 then "RELEASE PLOT" else "CLAIM PLOT"
		swapButton.Active = true
		swapButton.AutoButtonColor = true
	end
	dropButton.Visible = carrying
	if upgradeCost > 0 then
		upgradeButton.Text = string.format("UPGRADE %s", formatNumber(upgradeCost))
		upgradeButton.Active = coins >= upgradeCost
		upgradeButton.AutoButtonColor = coins >= upgradeCost
	else
		upgradeButton.Text = "UPGRADE MAX"
		upgradeButton.Active = false
		upgradeButton.AutoButtonColor = false
	end
	rebirthButton.Text = string.format("REBIRTH %s", formatNumber(config.rebirthCost))

	if carrying then
		hintLabel.Text = "Run to your plot and stand on it to deposit. Drop loses the " .. config.itemName .. "."
	elseif plot == 0 then
		hintLabel.Text = "Claim a plot to start."
	elseif coins >= config.rebirthCost then
		hintLabel.Text = string.format("Rebirth costs %s coins. Or take a %s from a zone.", formatNumber(config.rebirthCost), config.itemName)
	else
		hintLabel.Text = string.format("Take a %s from a zone nest, then bring it to your plot.", config.itemName)
	end
end

swapButton.Activated:Connect(function()
	local plot = tonumber(player:GetAttribute("Plot")) or 0
	if plot > 0 then
		releasePlot:FireServer()
	else
		claimPlot:FireServer()
	end
end)

upgradeButton.Activated:Connect(function()
	buyUpgrade:FireServer()
end)

dropButton.Activated:Connect(function()
	dropItem:FireServer()
end)

rebirthButton.Activated:Connect(function()
	rebirth:FireServer()
end)

for _, attributeName in { "Coins", "Income", "Rebirths", "UpgradeCost", "UpgradeLevel", "Carrying", "Plot", "SessionLeft", "SaveStatus" } do
	player:GetAttributeChangedSignal(attributeName):Connect(refresh)
end

playSound.OnClientEvent:Connect(function(moment: string)
	sound:play(moment)
end)
sound:play("music")

refresh()
