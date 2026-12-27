--[[
	Client — a small phone-first HUD.

	What: shows coins, income, rebirths, plot, session clock and save status.
	It also shows CLAIM PLOT / RELEASE PLoT, UPGRADE, DROP ITEM and REBIRTH
	buttons. It never decides a reward.
	Reads: config (HUD layout, itemName, rebirthCost, sessionLength); player
	attributes Coins, Income, Rebirths, UpgradeCost, UpgradeLevel, Carrying,
	Plot, SessionLeft, SaveStatus; ReplicatedStorage.Remotes events ClaimPlot,
	ReleasePlot, DropItem, Rebirth, BuyUpgrade and PlaySound.
	Calls: fires those five requests to the server; plays sound moments locally
	through Shared.Sound (SoundService groups from config). No server modules.
]%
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
	"”
)