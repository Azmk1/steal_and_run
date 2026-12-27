--[[
	Client — a small HUD.

	It reads player attributes set by the server and fires four requests:
	ClaimPlot, ReleasePlot, DropItem and Rebirth. It never decides a reward.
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
	label.BackgroundTransparency = 0.15
	label.BorderSizePixel = 0
	label.Text = text
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = true
	label.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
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
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = button
	return button
end

local infoLabel = makeLabel("Info", UDim2.fromOffset(12, 12), UDim2.new(0.68, -24, 0, 48), "Loading...")
local saveLabel = makeLabel("SaveStatus", UDim2.new(0.68, 12, 0, 12), UDim2.new(0.32, -24, 0, 48), "Save: ...")
local hintLabel = makeLabel("Hint", UDim2.new(0.5, -180, 1, -196), UDim2.fromOffset(360, 36), "")
hintLabel.TextWrapped = true

local swapButton = makeButton("SwapPlot", UDim2.new(0.5, -180, 1, -72), UDim2.fromOffset(170, 52), "CLAIM PLOT", Color3.fromRGB(54, 120, 210))
local rebirthButton = makeButton("Rebirth", UDim2.new(0.5, 10, 1, -72), UDim2.fromOffset(170, 52), "REBIRTH", Color3.fromRGB(150, 80, 210))
local dropButton = makeButton("Drop", UDim2.new(0.5, -90, 1, -136), UDim2.fromOffset(180, 52), "DROP ITEM", Color3.fromRGB(214, 52, 52))

local function formatNumber(value: number): string
	if value % 1 == 0 then
		return string.format("%d", value)
	end
	return string.format("%.2f", value)
end

local function refresh()
	local coins = tonumber(player:GetAttribute("Coins")) or 0
	local income = tonumber(player:GetAttribute("Income")) or 0
	local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
	local plot = tonumber(player:GetAttribute("Plot")) or 0
	local carrying = player:GetAttribute("Carrying") == true
	local sessionLeft = math.floor(tonumber(player:GetAttribute("SessionLeft")) or config.sessionLength)
	local saveStatus = tostring(player:GetAttribute("SaveStatus") or "Loading")
	local minutes = math.floor(sessionLeft / 60)
	local seconds = sessionLeft % 60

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

dropButton.Activated:Connect(function()
	dropItem:FireServer()
end)

rebirthButton.Activated:Connect(function()
	rebirth:FireServer()
end)

for _, attributeName in { "Coins", "Income", "Rebirths", "Carrying", "Plot", "SessionLeft", "SaveStatus" } do
	player:GetAttributeChangedSignal(attributeName):Connect(refresh)
end

refresh()
