--[[
	HudLayout — the one list of HUD widgets, sizes, positions, colours and jobs.

	What: HudLayout.build(config) returns plain data for every HUD widget: name,
	kind (panel, label, button, slot or notice), parent, position and size as
	screen fractions plus pixel offsets (the same shape as UDim2), text, colour,
	text size, handler name for buttons and the mobile keep-out boxes. The
	client turns this list into Roblox GUI objects; tests/hud.spec.luau checks
	it headless for handlers, touch targets, text size, contrast, safe area and
	keep-out clearance. All numbers, colours and strings come from config.luau.
	Reads: config (hud*, hudColors, hudText, number settings, sound settings).
	Calls: no modules. Pure Luau only.
]]--

local HudLayout = {}

local SOUND_GROUPS = { "effects", "rewards", "music" }

local function rect(xs: number, xo: number, ys: number, yo: number, ws: number, wo: number, hs: number, ho: number)
	return {
		pos = { xs = xs, xo = xo, ys = ys, yo = yo },
		size = { ws = ws, wo = wo, hs = hs, ho = ho },
	}
end

local function base(config, name: string, kind: string, box, colors: { [string]: any })
	return {
		name = name,
		kind = kind,
		pos = box.pos,
		size = box.size,
		textColor = colors.text,
		background = colors.panel,
		backgroundTransparency = config.hudPanelTransparency,
		textSize = config.hudTextSize,
		corner = config.hudPanelCorner,
		visible = true,
	}
end

function HudLayout.build(config)
	local colors = config.hudColors
	local text = config.hudText
	local edge = config.hudEdgeInset
	local pad = config.hudShopPanelPad
	local soundPad = config.hudSoundPanelPad
	local widgets = {}

	local function add(widget)
		table.insert(widgets, widget)
		return widget
	end

	local function button(widget)
		widget.corner = config.hudButtonCorner
		widget.backgroundTransparency = 0
		widget.textColor = colors.text
		widget.autoButtonColor = true
		return widget
	end

	-- Top bar: info and save status (existing).
	local info = base(config, "Info", "label", rect(0, edge, 0, edge, config.hudInfoWidthFraction, -edge * 2, 0, config.hudTopHeight), colors)
	info.text = text.loading
	info.textX = "left"
	add(info)

	local save = base(config, "SaveStatus", "label", rect(config.hudInfoWidthFraction, edge, 0, edge, config.hudSaveWidthFraction, -edge * 2, 0, config.hudTopHeight), colors)
	save.text = text.savePending
	save.textX = "left"
	add(save)

	-- Hint line: centred under the top bar.
	local hint = base(config, "Hint", "label", rect(0.5, -config.hudHintWidth / 2, 0, config.hudHintTopOffset, 0, config.hudHintWidth, 0, config.hudHintHeight), colors)
	hint.text = ""
	hint.wrap = true
	add(hint)

	-- Left side: SHOP at the edge inset, then INDEX below it at (hudIndexButtonX, hudIndexButtonY).
	local shopToggle = button(base(config, "ShopToggle", "button", rect(0, edge, 0, edge + config.hudTopHeight + config.hudSoundButtonGap, 0, config.hudSideButtonWidth, 0, config.hudSideButtonHeight), colors))
	shopToggle.group = "left"
	shopToggle.text = text.shop
	shopToggle.background = colors.blueDark
	shopToggle.handler = "toggleShop"
	add(shopToggle)

	local indexToggle = button(base(config, "IndexToggle", "button", rect(0, config.hudIndexButtonX, 0, config.hudIndexButtonY, 0, config.hudSideButtonWidth, 0, config.hudSideButtonHeight), colors))
	indexToggle.group = "left"
	indexToggle.text = text.index
	indexToggle.background = colors.blueDark
	indexToggle.handler = "indexToggle"
	add(indexToggle)

	-- UNITS button: left side below the readouts, clear of the thumbstick keep-out box,
	-- the Speed/Cash readouts and the UNITS n/6 readout. Opens the UNITS panel.
	local unitsToggle = button(base(config, "UnitsToggle", "button", rect(0, config.hudUnitsButtonX, 0, config.hudUnitsButtonY, 0, config.hudSideButtonWidth, 0, config.hudSideButtonHeight), colors))
	unitsToggle.group = "left"
	unitsToggle.text = text.unitsButton
	unitsToggle.background = colors.blueDark
	unitsToggle.handler = "unitsToggle"
	add(unitsToggle)

	-- Top-right SOUND button (existing position and look) and its panel.
	local soundToggle = button(base(config, "SoundToggle", "button", rect(1, -(edge + config.hudSoundButtonWidth), 0, edge + config.hudTopHeight + config.hudSoundButtonGap, 0, config.hudSoundButtonWidth, 0, config.hudSoundButtonHeight), colors))
	soundToggle.group = "top"
	soundToggle.text = text.sound
	soundToggle.background = colors.blueDark
	soundToggle.handler = "toggleSound"
	add(soundToggle)

	local soundPanelHeight = soundPad * 2 + config.hudSoundRowHeight * #SOUND_GROUPS + config.hudSoundRowGap * (#SOUND_GROUPS - 1)
	local soundPanel = base(
		config,
		"SoundPanel",
		"panel",
		rect(
			1,
			-(edge + config.hudSoundPanelWidth),
			0,
			edge + config.hudTopHeight + config.hudSoundButtonHeight + config.hudSoundButtonGap * 2,
			0,
			config.hudSoundPanelWidth,
			0,
			soundPanelHeight
		),
		colors
	)
	soundPanel.background = colors.panel
	soundPanel.visible = false
	soundPanel.group = "sound"
	add(soundPanel)

	local soundLabels = {
		effects = text.soundEffects,
		rewards = text.soundRewards,
		music = text.soundMusic,
	}
	local soundNames = { effects = "Effects", rewards = "Rewards", music = "Music" }
	for index, key in SOUND_GROUPS do
		local suffix = soundNames[key]
		local rowTop = soundPad + (index - 1) * (config.hudSoundRowHeight + config.hudSoundRowGap)
		local plusX = config.hudSoundPanelWidth - soundPad - config.hudSoundStepWidth
		local valueX = plusX - config.hudSoundSlotGap - config.hudSoundValueWidth
		local minusX = valueX - config.hudSoundSlotGap - config.hudSoundStepWidth
		local buttonTop = rowTop + (config.hudSoundRowHeight - config.hudSoundStepWidth) / 2

		local nameLabel = base(config, "Sound" .. suffix .. "Label", "label", rect(0, soundPad, 0, rowTop, 0, config.hudSoundLabelWidth, 0, config.hudSoundRowHeight), colors)
		nameLabel.parent = "SoundPanel"
		nameLabel.text = soundLabels[key]
		nameLabel.textX = "left"
		nameLabel.backgroundTransparency = 1
		add(nameLabel)

		local valueLabel = base(config, "Sound" .. suffix .. "Value", "label", rect(0, valueX, 0, rowTop, 0, config.hudSoundValueWidth, 0, config.hudSoundRowHeight), colors)
		valueLabel.parent = "SoundPanel"
		valueLabel.text = "0"
		valueLabel.backgroundTransparency = 1
		valueLabel.numeric = true
		add(valueLabel)

		local minus = button(base(config, "Sound" .. suffix .. "Minus", "button", rect(0, minusX, 0, buttonTop, 0, config.hudSoundStepWidth, 0, config.hudSoundStepWidth), colors))
		minus.parent = "SoundPanel"
		minus.text = text.soundMinus
		minus.background = colors.blue
		minus.handler = "soundMinus"
		minus.settingKey = key
		minus.delta = -config.soundStep
		add(minus)

		local plus = button(base(config, "Sound" .. suffix .. "Plus", "button", rect(0, plusX, 0, buttonTop, 0, config.hudSoundStepWidth, 0, config.hudSoundStepWidth), colors))
		plus.parent = "SoundPanel"
		plus.text = text.soundPlus
		plus.background = colors.blue
		plus.handler = "soundPlus"
		plus.settingKey = key
		plus.delta = config.soundStep
		add(plus)
	end

	-- Bottom-left readouts: Speed, Cash and Units, one line each, above the thumbstick box.
	local speed = base(config, "SpeedLabel", "label", rect(0, config.hudReadoutLeftOffset, 0, config.hudReadoutTopOffset, 0, config.hudReadoutWidth, 0, config.hudReadoutHeight), colors)
	speed.group = "readout"
	speed.text = text.speed
	speed.textX = "left"
	add(speed)

	local cash = base(
		config,
		"CashLabel",
		"label",
					rect(0, config.hudReadoutLeftOffset, 0, config.hudReadoutTopOffset + config.hudReadoutHeight + config.hudReadoutGap, 0, config.hudReadoutWidth, 0, config.hudReadoutHeight),
		colors
	)
	cash.group = "readout"
	cash.text = text.cash
	cash.textX = "left"
	add(cash)

	-- Units readout: UNITS n/6 in the same navy glass style, right of Speed.
	local units = base(
		config,
		"UnitsLabel",
		"label",
		rect(0, config.hudUnitsLeftOffset, 0, config.hudUnitsTopOffset, 0, config.hudUnitsWidth, 0, config.hudUnitsHeight),
		colors
	)
	units.group = "readout"
	units.text = text.units
	units.numeric = true
	units.textX = "left"
	add(units)

	-- Income readout: unit income per second in the same navy glass style, right of the UNITS count.
	local unitsIncome = base(
		config,
		"IncomeLabel",
		"label",
		rect(0, config.hudIncomeLeftOffset, 0, config.hudIncomeTopOffset, 0, config.hudIncomeWidth, 0, config.hudIncomeHeight),
		colors
	)
	unitsIncome.group = "readout"
	unitsIncome.text = text.income
	unitsIncome.numeric = true
	unitsIncome.textX = "left"
	add(unitsIncome)

	-- Bottom-centre hotbar: 5 numbered 44 x 44 slots. A carried pack locks into the slot
	-- that matches its zone index and shows the item name; tapping it drops the pack.
	local hotbarWidth = config.hudHotbarSlots * config.hudHotbarSlotSize + (config.hudHotbarSlots - 1) * config.hudHotbarSlotGap
	for slotIndex = 1, config.hudHotbarSlots do
		local x = -(hotbarWidth / 2) + (slotIndex - 1) * (config.hudHotbarSlotSize + config.hudHotbarSlotGap)
		local slot = button(
			base(
				config,
				"HotbarSlot" .. slotIndex,
				"slot",
				rect(0.5, x, 1, -(config.hudHotbarBottomOffset + config.hudHotbarSlotSize), 0, config.hudHotbarSlotSize, 0, config.hudHotbarSlotSize),
				colors
			)
		)
		slot.group = "hotbar"
		slot.slotIndex = slotIndex
		slot.text = "0"
		slot.numeric = true
		slot.background = colors.slotEmpty
		slot.handler = "drop"
		slot.textX = "left"
		slot.textY = "top"
		add(slot)

		local nameLabel = base(
			config,
			"HotbarSlot" .. slotIndex .. "Name",
			"label",
			rect(0, 0, 0, config.hudHotbarNameOffset, 0, config.hudHotbarSlotSize, 0, config.hudHotbarSlotSize - config.hudHotbarNameOffset),
			colors
		)
		nameLabel.parent = "HotbarSlot" .. slotIndex
		nameLabel.text = ""
		nameLabel.background = colors.slotLocked
		nameLabel.backgroundTransparency = 1
		nameLabel.textSize = config.hudTextSize
		nameLabel.corner = 0
		table.insert(widgets, nameLabel)
	end

	-- Right side: three 56 x 56 square-round buttons in one row below the SOUND button.
	local rightButtons = {
		{ name = "PlotButton", handler = "plot", text = text.plotClaim, color = colors.blue },
		{ name = "UpgradeButton", handler = "upgrade", text = text.upgrade, color = colors.green },
		{ name = "RebirthButton", handler = "rebirth", text = text.rebirth, color = colors.purple },
	}
	for index, spec in rightButtons do
		local fromRight = #rightButtons - index
		local x = -(edge + (fromRight + 1) * config.hudRightButtonSize + fromRight * config.hudRightButtonGap)
		local widget = button(
			base(
				config,
				spec.name,
				"button",
				rect(1, x, 0, config.hudRightButtonTopOffset, 0, config.hudRightButtonSize, 0, config.hudRightButtonSize),
				colors
			)
		)
		widget.group = "right"
		widget.text = spec.text
		widget.background = spec.color
		widget.handler = spec.handler
		widget.wrap = true
		add(widget)
	end

	-- Centre notice: one short line, different for steal and caught, then fades.
	local notice = base(config, "Notice", "notice", rect(0.5, -config.hudNoticeWidth / 2, 0.5, -config.hudNoticeHeight / 2, 0, config.hudNoticeWidth, 0, config.hudNoticeHeight), colors)
	notice.group = "notice"
	notice.text = ""
	notice.textColor = colors.accent
	notice.background = colors.panel
	notice.backgroundTransparency = 1
	notice.visible = false
	add(notice)

	-- SHOP panel: real upgrade ladder list and one BUY button.
	local shopWidth = config.hudShopPanelWidth
	local shopHeight = config.hudShopPanelHeight
	local shopPanel = base(
		config,
		"ShopPanel",
		"panel",
		rect(0, edge, 0, config.hudShopPanelTopOffset, 0, shopWidth, 0, shopHeight),
		colors
	)
	shopPanel.visible = false
	shopPanel.group = "shop"
	add(shopPanel)

	local shopTitle = base(config, "ShopTitle", "label", rect(0, pad, 0, pad, 0, shopWidth - pad * 2, 0, config.hudShopTitleHeight), colors)
	shopTitle.parent = "ShopPanel"
	shopTitle.text = text.shopTitle
	shopTitle.textX = "left"
	shopTitle.backgroundTransparency = 1
	add(shopTitle)

	local firstRowTop = pad + config.hudShopTitleHeight + config.hudShopTitleGap
	for rowIndex = 1, config.hudShopRowCount do
		local rowTop = firstRowTop + (rowIndex - 1) * (config.hudShopRowHeight + config.hudShopRowGap)
		local row = base(config, "ShopRow" .. rowIndex, "label", rect(0, pad, 0, rowTop, 0, shopWidth - pad * 2, 0, config.hudShopRowHeight), colors)
		row.parent = "ShopPanel"
		row.text = ""
		row.textX = "left"
		row.backgroundTransparency = 1
		add(row)
	end

	local shopBuy = button(
		base(
			config,
			"ShopBuy",
			"button",
			rect(0, pad, 0, shopHeight - pad - config.hudSideButtonHeight, 0, shopWidth - pad * 2, 0, config.hudSideButtonHeight),
			colors
		)
	)
	shopBuy.parent = "ShopPanel"
	shopBuy.text = text.shopBuyMax
	shopBuy.background = colors.green
	shopBuy.handler = "shopBuy"
	add(shopBuy)

	-- INDEX panel: every pack listed by zone, paged by hudIndexPageSize rows. Found packs
	-- show their title in their colour; unfound packs show hudText.indexHidden dimmed.
	local indexWidth = config.hudIndexPanelWidth
	local indexHeight = config.hudIndexPanelHeight
	local indexPanel = base(
		config,
		"IndexPanel",
		"panel",
		rect(0, edge, 0, config.hudIndexPanelTopOffset, 0, indexWidth, 0, indexHeight),
		colors
	)
	indexPanel.visible = false
	indexPanel.group = "index"
	add(indexPanel)

	local indexTitle = base(config, "IndexTitle", "label", rect(0, pad, 0, pad, 0, indexWidth - pad * 2, 0, config.hudIndexTitleHeight), colors)
	indexTitle.parent = "IndexPanel"
	indexTitle.text = text.indexTitle
	indexTitle.numeric = true
	indexTitle.textX = "left"
	indexTitle.backgroundTransparency = 1
	add(indexTitle)

	local indexFirstRow = pad + config.hudIndexTitleHeight + config.hudIndexTitleGap
	for rowIndex = 1, config.hudIndexPageSize do
		local rowTop = indexFirstRow + (rowIndex - 1) * (config.hudIndexRowHeight + config.hudIndexRowGap)
		local row = base(config, "IndexRow" .. rowIndex, "label", rect(0, pad, 0, rowTop, 0, indexWidth - pad * 2, 0, config.hudIndexRowHeight), colors)
		row.parent = "IndexPanel"
		row.text = ""
		row.textX = "left"
		row.backgroundTransparency = 1
		row.textColor = colors.dim
		add(row)
	end

	local indexButtonWidth = (indexWidth - pad * 2 - config.hudIndexButtonGap) / 2
	local indexButtonTop = indexHeight - pad - config.hudSideButtonHeight
	local indexPrev = button(base(config, "IndexPagePrev", "button", rect(0, pad, 0, indexButtonTop, 0, indexButtonWidth, 0, config.hudSideButtonHeight), colors))
	indexPrev.parent = "IndexPanel"
	indexPrev.text = text.indexPrev
	indexPrev.background = colors.blue
	indexPrev.handler = "indexPrev"
	indexPrev.delta = -1
	add(indexPrev)

	local indexNext = button(base(config, "IndexPageNext", "button", rect(0, pad + indexButtonWidth + config.hudIndexButtonGap, 0, indexButtonTop, 0, indexButtonWidth, 0, config.hudSideButtonHeight), colors))
	indexNext.parent = "IndexPanel"
	indexNext.text = text.indexNext
	indexNext.background = colors.blue
	indexNext.handler = "indexNext"
	indexNext.delta = 1
	add(indexNext)

	-- UNITS panel: every unit you own, paged by hudUnitsPageSize rows. Each row has a small
	-- colour chip, the variant name and its income per second; the footer shows total unit
	-- income per second and rigs walking n/6. With no units it shows the empty-state line.
	local unitsWidth = config.hudUnitsPanelWidth
	local unitsHeight = config.hudUnitsPanelHeight
	local unitsPad = config.hudUnitsPanelPad
	local unitsPanel = base(
		config,
		"UnitsPanel",
		"panel",
		rect(1, -(edge + unitsWidth), 0, config.hudUnitsPanelTopOffset, 0, unitsWidth, 0, unitsHeight),
		colors
	)
	unitsPanel.visible = false
	unitsPanel.group = "units"
	add(unitsPanel)

	local unitsTitle = base(config, "UnitsTitle", "label", rect(0, unitsPad, 0, unitsPad, 0, unitsWidth - unitsPad * 2, 0, config.hudUnitsTitleHeight), colors)
	unitsTitle.parent = "UnitsPanel"
	unitsTitle.text = text.unitsTitle
	unitsTitle.textX = "left"
	unitsTitle.backgroundTransparency = 1
	add(unitsTitle)

	local unitsFirstRow = unitsPad + config.hudUnitsTitleHeight + config.hudUnitsTitleGap
	local unitsRowWidth = unitsWidth - unitsPad * 2
	for rowIndex = 1, config.hudUnitsPageSize do
		local rowTop = unitsFirstRow + (rowIndex - 1) * (config.hudUnitsRowHeight + config.hudUnitsRowGap)
		local chip = base(
			config,
			"UnitsChip" .. rowIndex,
			"chip",
			rect(
				0,
				unitsPad,
				0,
				rowTop + (config.hudUnitsRowHeight - config.hudUnitsChipHeight) / 2,
				0,
				config.hudUnitsChipWidth,
				0,
				config.hudUnitsChipHeight
			),
			colors
		)
		chip.parent = "UnitsPanel"
		chip.background = colors.dim
		chip.backgroundTransparency = 0
		chip.corner = 0
		chip.visible = false
		add(chip)

		local labelX = unitsPad + config.hudUnitsChipWidth + config.hudUnitsChipGap
		local row = base(
			config,
			"UnitsRow" .. rowIndex,
			"label",
			rect(0, labelX, 0, rowTop, 0, unitsWidth - labelX - unitsPad, 0, config.hudUnitsRowHeight),
			colors
		)
		row.parent = "UnitsPanel"
		row.text = ""
		row.textX = "left"
		row.backgroundTransparency = 1
		add(row)
	end

	local unitsRowsHeight = config.hudUnitsPageSize * config.hudUnitsRowHeight + (config.hudUnitsPageSize - 1) * config.hudUnitsRowGap
	local unitsEmpty = base(
		config,
		"UnitsEmpty",
		"label",
		rect(0, unitsPad, 0, unitsFirstRow, 0, unitsRowWidth, 0, unitsRowsHeight),
		colors
	)
	unitsEmpty.parent = "UnitsPanel"
	unitsEmpty.text = text.unitsEmpty
	unitsEmpty.textX = "left"
	unitsEmpty.textY = "top"
	unitsEmpty.wrap = true
	unitsEmpty.backgroundTransparency = 1
	add(unitsEmpty)

	local unitsFooter = base(
		config,
		"UnitsFooter",
		"label",
		rect(0, unitsPad, 0, unitsFirstRow + unitsRowsHeight + config.hudUnitsFooterGap, 0, unitsRowWidth, 0, config.hudUnitsFooterHeight),
		colors
	)
	unitsFooter.parent = "UnitsPanel"
	unitsFooter.text = ""
	unitsFooter.numeric = true
	unitsFooter.textX = "left"
	unitsFooter.backgroundTransparency = 1
	add(unitsFooter)

	local unitsButtonWidth = (unitsWidth - unitsPad * 2 - config.hudUnitsButtonGap) / 2
	local unitsButtonTop = unitsHeight - unitsPad - config.hudSideButtonHeight
	local unitsPrev = button(base(config, "UnitsPagePrev", "button", rect(0, unitsPad, 0, unitsButtonTop, 0, unitsButtonWidth, 0, config.hudSideButtonHeight), colors))
	unitsPrev.parent = "UnitsPanel"
	unitsPrev.text = text.unitsPrev
	unitsPrev.background = colors.blue
	unitsPrev.handler = "unitsPrev"
	unitsPrev.delta = -1
	add(unitsPrev)

	local unitsNext = button(
		base(config, "UnitsPageNext", "button", rect(0, unitsPad + unitsButtonWidth + config.hudUnitsButtonGap, 0, unitsButtonTop, 0, unitsButtonWidth, 0, config.hudSideButtonHeight), colors)
	)
	unitsNext.parent = "UnitsPanel"
	unitsNext.text = text.unitsNext
	unitsNext.background = colors.blue
	unitsNext.handler = "unitsNext"
	unitsNext.delta = 1
	add(unitsNext)

	-- Mobile keep-out boxes, offsets from the bottom-left and bottom-right corners.
	local thumb = config.hudKeepoutThumbstick
	local jump = config.hudKeepoutJump
	local keepouts = {
		{
			name = "Thumbstick",
			pos = { xs = 0, xo = thumb.x, ys = 1, yo = -(thumb.y + thumb.height) },
			size = { ws = 0, wo = thumb.width, hs = 0, ho = thumb.height },
		},
		{
			name = "Jump",
			pos = { xs = 1, xo = -(jump.x + jump.width), ys = 1, yo = -(jump.y + jump.height) },
			size = { ws = 0, wo = jump.width, hs = 0, ho = jump.height },
		},
	}

	return { widgets = widgets, keepouts = keepouts }
end

return HudLayout
