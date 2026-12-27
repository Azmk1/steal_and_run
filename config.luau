--[[
	config.luau — one settings file for every number a player can feel.

	What: holds the game version and every gameplay, world, HUD and timing setting.
	Reads: nothing.
	Calls: nothing. Returns a frozen table. The server, client and tests require it.

	Change values here first. Use generic words only: item, pack, zone, guardian.
	All numbers are starting values, not measured facts. Test in Studio before
you trust a feel or balance claim.
]]

local config = {
	-- Game version. This build is 0.11.1 and stays unpublished until 1.0.0.
	version = "0.11.1",

	-- Plots and lane
	plotCount = 7,
	plotSize = { x = 30, z = 26 },
	plotGap = 2,
	laneLength = 320,
	laneWidth = 24,
	zoneCount = 3,
	zoneNames = { "Zone 1", "Zone 2", "Zone 3" },
	-- nestQuarter: where the nest sits inside each zone, as a fraction of zone length.
	nestQuarter = 0.25,
	plotThickness = 0.6,
	plotLift = 0.3,
	plotSpawnHeight = 3,
	plotLabelHeight = 3,
	plotLabelWidth = 6,

	-- World look and fixed geometry
	baseFloorThickness = 1,
	safeLineThickness = 0.5,
	safeLineDepth = 1,
	safeLineLift = 0.25,
	safeLineLabelHeight = 3,
	safeLineLabelWidth = 8,
	spawnPlatformSize = 8,
	spawnPlatformThickness = 1,
	spawnPlatformLift = 0.6,
	nestSize = 8,
	nestThickness = 0.5,
	nestLift = 0.25,
	nestTopY = 0.5,
	nestLabelHeight = 4,
	nestLabelWidth = 12,
	labelMaxDistance = 400,
	labelTextStrokeTransparency = 0.25,

	-- Item and economy
	itemName = "pack",
	-- Pack index: every pack in the game. Real manhwa titles stay plain text
	-- only (no cover art, no character art, no logos). Each entry:
	--   id    = stable saved key used in PlayerData foundPacks (never rename it)
	--   zone  = zone index 1..zoneCount whose nest can give this pack
	--   name  = title shown in the INDEX panel after the pack is found
	--   color = row text colour in the INDEX panel; must be at least 4.5:1 on hudColors.panel
	-- When a player takes a pack from a zone nest, the server marks the first
	-- pack of that zone that is not found yet. The index is a collection: it
	-- survives rebirth and is never cleared. See docs/INDEX.md.
	packs = {
		{ id = "z1_solo", zone = 1, name = "Solo Leveling", color = { r = 255, g = 220, b = 120 } },
		{ id = "z1_noblesse", zone = 1, name = "Noblesse", color = { r = 140, g = 230, b = 150 } },
		{ id = "z2_tower", zone = 2, name = "Tower of God", color = { r = 130, g = 220, b = 255 } },
		{ id = "z2_lookism", zone = 2, name = "Lookism", color = { r = 255, g = 170, b = 90 } },
		{ id = "z3_highschool", zone = 3, name = "God of High School", color = { r = 255, g = 140, b = 190 } },
		{ id = "z3_reader", zone = 3, name = "Omniscient Reader", color = { r = 200, g = 170, b = 255 } },
	},
	-- prices: coins added once when an item from that zone is deposited.
	prices = { 10, 30, 60 },
	-- incomePerSecond: coins per second for each deposited item from that zone.
	incomePerSecond = { 1, 2, 4 },

	-- Hatch and units: a pack deposited in your own plot starts a hatch on the
	-- plot pad instead of only paying coins. When the timer ends, one standard
	-- R15 unit appears, stands up and walks inside the owner's plot. Every
	-- hatch and unit number lives here. See docs/HATCH.md.
	-- hatchTime: seconds a deposited pack takes to hatch.
	hatchTime = 8,
	-- hatchRipSeconds: seconds before the timer ends when the pack rips (sound and a small VFX).
	hatchRipSeconds = 0.6,
	-- hatchLabel: timer text above the pack; %s is seconds left from Format.number.
	hatchLabel = "HATCH %s",
	hatchLabelTextSize = 14,
	hatchLabelWidth = 5,
	hatchLabelHeight = 3.5,
	-- Filling ring around the pack pad: hatchRingSegments code parts light up one by one.
	hatchRingSegments = 12,
	hatchRingRadius = 3.2,
	hatchRingBlock = 0.7,
	hatchRingHeight = 0.3,
	hatchRingThickness = 0.25,
	-- Existing sound moments reused for the two hatch cues. "" skips that cue.
	hatchRipSound = "packTake",
	hatchBurstSound = "deposit",
	-- hatchRipOpen: studs each pack part moves out when the pack rips.
	hatchRipOpen = 0.8,
	-- units: every unit variant. Real manhwa titles stay plain text only (no cover
	-- art, no character likeness). Each entry:
	--   id              = stable saved key in PlayerData units (never rename it)
	--   name            = plain-text manhwa title shown in docs and reports
	--   color           = body colour of the standard R15 unit rig (rgb)
	--   incomePerSecond = coins per second one unit of this variant pays
	--   accessories     = look built only from box-part accessories. Every entry:
	--     name    = part name, unique inside the variant (never a standard R15 body part)
	--     weldTo  = standard R15 body part the accessory welds to (WeldConstraint)
	--     size    = { x, y, z } in studs, 0.5 or more on every axis
	--     offset  = { x, y, z } studs from the weldTo part centre (rig faces -Z, +Y is up)
	--     color   = rgb colour of the accessory
	-- A variant keeps 1 to 10 accessories. The body stays Roblox's standard R15
	-- body: no body part is added, resized or replaced. See docs/HATCH.md.
	-- A deposited pack from zone N hatches variant ((N - 1) % #units) + 1.
	units = {
		{
			id = "shadow",
			name = "Solo Leveling",
			color = { r = 90, g = 40, b = 160 },
			incomePerSecond = 2,
			-- Hooded hunter: dark swept hair, long violet cape with bright lapels, gold-buckled belt.
			accessories = {
				{ name = "HairTop", weldTo = "Head", size = { x = 2.2, y = 0.6, z = 1.2 }, offset = { x = 0, y = 0.65, z = 0.05 }, color = { r = 34, g = 18, b = 60 } },
				{ name = "HairFringe", weldTo = "Head", size = { x = 1.9, y = 0.5, z = 0.5 }, offset = { x = 0, y = 0.25, z = -0.62 }, color = { r = 34, g = 18, b = 60 } },
				{ name = "Cape", weldTo = "UpperTorso", size = { x = 2.2, y = 2.6, z = 0.5 }, offset = { x = 0, y = -0.7, z = 0.68 }, color = { r = 52, g = 24, b = 96 } },
				{ name = "CoatLeft", weldTo = "UpperTorso", size = { x = 0.6, y = 1.5, z = 0.5 }, offset = { x = -0.6, y = 0, z = -0.6 }, color = { r = 122, g = 66, b = 200 } },
				{ name = "CoatRight", weldTo = "UpperTorso", size = { x = 0.6, y = 1.5, z = 0.5 }, offset = { x = 0.6, y = 0, z = -0.6 }, color = { r = 122, g = 66, b = 200 } },
				{ name = "Belt", weldTo = "LowerTorso", size = { x = 2.1, y = 0.5, z = 1.1 }, offset = { x = 0, y = 0.05, z = 0 }, color = { r = 28, g = 14, b = 48 } },
				{ name = "Buckle", weldTo = "LowerTorso", size = { x = 0.6, y = 0.5, z = 0.5 }, offset = { x = 0, y = 0.05, z = -0.65 }, color = { r = 255, g = 214, b = 64 } },
			},
		},
		{
			id = "noble",
			name = "Noblesse",
			color = { r = 128, g = 18, b = 30 },
			incomePerSecond = 4,
			-- Noble lord: gold crown, dark crimson shoulder mantle with long coat tail, gold brooch.
			accessories = {
				{ name = "CrownBand", weldTo = "Head", size = { x = 1.6, y = 0.5, z = 1.4 }, offset = { x = 0, y = 0.72, z = 0 }, color = { r = 240, g = 196, b = 84 } },
				{ name = "CrownSpikeLeft", weldTo = "Head", size = { x = 0.5, y = 0.6, z = 0.5 }, offset = { x = -0.5, y = 1.15, z = 0 }, color = { r = 240, g = 196, b = 84 } },
				{ name = "CrownSpikeRight", weldTo = "Head", size = { x = 0.5, y = 0.6, z = 0.5 }, offset = { x = 0.5, y = 1.15, z = 0 }, color = { r = 240, g = 196, b = 84 } },
				{ name = "Mantle", weldTo = "UpperTorso", size = { x = 2.6, y = 0.7, z = 1.4 }, offset = { x = 0, y = 0.65, z = 0 }, color = { r = 84, g = 10, b = 20 } },
				{ name = "CoatTail", weldTo = "LowerTorso", size = { x = 2.2, y = 1.6, z = 0.5 }, offset = { x = 0, y = -0.65, z = 0.45 }, color = { r = 84, g = 10, b = 20 } },
				{ name = "Brooch", weldTo = "UpperTorso", size = { x = 0.7, y = 0.7, z = 0.5 }, offset = { x = 0, y = 0.15, z = -0.62 }, color = { r = 255, g = 222, b = 110 } },
			},
		},
		{
			id = "tower",
			name = "Tower of God",
			color = { r = 0, g = 70, b = 60 },
			incomePerSecond = 7,
			-- Tower climber: pale teal headband, bright teal chest plate, silver sword on the back.
			accessories = {
				{ name = "Headband", weldTo = "Head", size = { x = 2.1, y = 0.5, z = 1.1 }, offset = { x = 0, y = 0.35, z = 0 }, color = { r = 120, g = 225, b = 200 } },
				{ name = "ChestPlate", weldTo = "UpperTorso", size = { x = 2.1, y = 1.2, z = 0.5 }, offset = { x = 0, y = 0.05, z = -0.68 }, color = { r = 24, g = 140, b = 118 } },
				{ name = "Blade", weldTo = "UpperTorso", size = { x = 0.6, y = 2.0, z = 0.5 }, offset = { x = 0.55, y = -0.1, z = 0.78 }, color = { r = 205, g = 215, b = 225 } },
				{ name = "Hilt", weldTo = "UpperTorso", size = { x = 0.6, y = 0.5, z = 0.5 }, offset = { x = 0.55, y = 1.0, z = 0.78 }, color = { r = 24, g = 30, b = 40 } },
			},
		},
	},
	-- hatchMaxRigsPerPlot: walking rigs allowed on one plot. Extra units still pay
	-- their incomePerSecond but get no rig.
	hatchMaxRigsPerPlot = 6,
	-- Unit walking: the AI takes one step every hatchUnitWalkStep seconds (never a per-frame loop).
	hatchUnitWalkSpeed = 6,
	hatchUnitWalkStep = 0.3,
	-- hatchUnitPauseMin/Max: seconds a unit stands still on its plot before it picks a new spot.
	hatchUnitPauseMin = 1.0,
	hatchUnitPauseMax = 2.5,
	-- hatchUnitMargin: studs kept inside the plot edge while walking.
	hatchUnitMargin = 2,
	-- hatchUnitSpread: studs between units lined up at the pad.
	hatchUnitSpread = 2,
	-- hatchUnitStandSeconds: seconds a new unit takes to stand up before it walks.
	hatchUnitStandSeconds = 0.8,
	-- hatchUnitStandRise: studs the unit rises from the pad while it stands up.
	hatchUnitStandRise = 0.6,
	itemRespawnTime = 5,
	-- Rebirth: the next cost grows with the rebirth count (rebirthCost * rebirthCostGrowth ^ rebirths,
	-- rounded). Rebirths 0 to 5 cost 100, 160, 256, 410, 655 and 1,049 coins.
	-- Owner chose 1.6 growth against the 1.5x income gain: each rebirth costs 6.7%
	-- more in real income terms, so the loop cannot repeat at a fixed price.
	rebirthCost = 100,
	rebirthCostGrowth = 1.6,
	-- rebirthMultiplier compounds once per rebirth but stops at rebirthMultiplierCap
	-- (10x at 6 rebirths), so income cannot compound forever.
	rebirthMultiplier = 1.5,
	rebirthMultiplierCap = 10,
	-- Income upgrade ladder: each level adds upgradeIncomeBonus to passive income.
	-- Tiers within a zone grow by upgradeCostGrowth; each zone step jumps by
	-- upgradeZoneStep and starts a new group of upgradeTiersPerZone tiers.
	upgradeBaseCost = 1000,
	upgradeCostGrowth = 1.35,
	upgradeZoneStep = 6,
	upgradeTiersPerZone = 2,
	upgradeIncomeBonus = 0.5,
	-- pickupSlack: extra studs allowed on top of pickupDistance in server checks.
	pickupSlack = 2,
	itemGhostTransparency = 0.65,
	maxIncomeStep = 5,

	-- Guardians: one per zone by default
	guardianCount = 1,
	-- guardianSpeed must be at least guardianMinGap above the carry speed.
	guardianSpeed = 15,
	guardianHomeOffset = 40,
	guardianCatchDistance = 3,
	wakeTime = 0.4,
	guardianSize = 4,
	guardianSpacing = 1,
	guardianMinGap = 2,
	guardianReturnDistance = 0.5,
	guardianSafeLineZ = 1,
	-- guardianClips: one shared clip map (one clip id per role) for all R15
	-- guardians. The clip table is docs/guardian_clips.json and the ids come
	-- from docs/guardian_asset_ids.json.
	guardianClips = {
		idle = "rbxassetid://75548162677739",
		wake = "rbxassetid://139503707780641",
		chase = "rbxassetid://98608705641126",
		strike = "rbxassetid://97699503611642",
		carry = "rbxassetid://108531676191817",
		run = "rbxassetid://99669465243878",
		celebrate = "rbxassetid://73169601368028",
	},

	-- Sound: three SoundService groups. Every sound volume is a multiplier
	-- over its group volume. The sound table is docs/sounds.json and
	-- tools/sound_check.py checks every moment has a slot, volume and group.
	soundGroups = {
		effects = { volume = 0.8 },
		rewards = { volume = 0.8 },
		music = { volume = 0.4 },
	},
	-- sounds: one entry per moment. id = "" is the silent fallback: the game
	-- plays nothing, logs once and carries on. playbackSpeed is 0.5 to 1.5.
	sounds = {
		packTake = { id = "rbxassetid://136768410009990", volume = 0.7, playbackSpeed = 1.0, group = "effects", looped = false },
		guardianWake = { id = "rbxassetid://77158894179904", volume = 0.8, playbackSpeed = 1.0, group = "effects", looped = false },
		caught = { id = "rbxassetid://79513100602056", volume = 0.85, playbackSpeed = 1.0, group = "effects", looped = false },
		deposit = { id = "rbxassetid://114535092735338", volume = 0.7, playbackSpeed = 1.0, group = "rewards", looped = false },
		rebirth = { id = "rbxassetid://122054384996740", volume = 0.8, playbackSpeed = 1.0, group = "rewards", looped = false },
		upgrade = { id = "rbxassetid://135840414346505", volume = 0.7, playbackSpeed = 1.0, group = "rewards", looped = false },
		music = { id = "rbxassetid://94687487041181", volume = 0.35, playbackSpeed = 1.0, group = "music", looped = true },
	},
	-- Player sound settings: one 0 to 100 control per group. 100 plays the
	-- group at its soundGroups volume; 0 mutes it. Saved with player data;
	-- a missing or wrong saved value falls back to the default. The panel
	-- opens from the SOUND button on the HUD.
	soundDefaults = { effects = 100, rewards = 100, music = 100 },
	soundMin = 0,
	soundMax = 100,
	soundStep = 10,

	-- Player movement and carries
	walkSpeed = 16,
	-- carrySpeedFactor is a multiplier: walk 16 x 0.8 = 12.8 studs/s.
	carrySpeedFactor = 0.8,
	pickupDistance = 8,
	itemSize = 4.2,
	carryHeight = 3,

	-- Times
	-- baseLockTime: seconds a plot stays reserved for its owner after they leave.
	baseLockTime = 60,
	-- sessionLength: seconds on the session clock; at zero the server saves everyone.
	sessionLength = 900,
	saveInterval = 60,
	timeSecondsPerMinute = 60,
	saveWaitSeconds = 5,
	saveWaitStep = 0.05,
	saveAllDeadline = 20,
	saveAllStep = 0.1,
	-- Session lock and retry queue: every save record holds a lock token. A lock
	-- from another server is live for saveLockSeconds; load waits saveLockWaitSeconds
	-- between saveLockAttempts tries and never overwrites a live lock. A failed write
	-- is retried at saveRetrySeconds * saveRetryGrowth ^ (attempt - 1), up to
	-- saveRetryMaxSeconds. saveLockSeconds must be at least saveInterval.
	saveLockSeconds = 180,
	saveLockWaitSeconds = 2,
	saveLockAttempts = 5,
	saveRetrySeconds = 5,
	saveRetryGrowth = 2,
	saveRetryMaxSeconds = 60,

	-- HUD layout and display (phone-first offsets in pixels and screen fractions)
	hudPanelTransparency = 0.15,
	hudPanelCorner = 12,
	hudButtonCorner = 14,
	hudEdgeInset = 12,
	hudTopHeight = 48,
	hudInfoWidthFraction = 0.68,
	hudSaveWidthFraction = 0.32,
	hudHintWidth = 360,
	hudHintHeight = 36,
	-- Hint sits centred under the top bar, clear of the left SHOP button and the top-right SOUND button.
	hudHintTopOffset = 68,
	hudCenter = 0.5,
	-- One number formatter only: values under numberStep show up to hudNumberDecimals
	-- decimals, larger values divide by numberStep and add a suffix (1.2K, 3.4M).
	hudNumberDecimals = 1,
	numberStep = 1000,
	hudNumberSuffixes = { "K", "M", "B", "T" },
	-- General HUD text size. Every HUD label and button is at least this size.
	hudTextSize = 14,
	-- Left side buttons: SHOP sits at the edge inset (12, 68); INDEX sits below it at (40, 120).
	hudSideButtonWidth = 96,
	hudSideButtonHeight = 44,
	hudIndexButtonX = 40,
	hudIndexButtonY = 120,
	-- Bottom-left readouts (Speed, Cash, Units), one line each, to the right of
	-- the INDEX button and left of the hotbar, above the thumbstick keep-out zone.
	-- Speed sits at y=120, Cash below it, and Units to the right of Speed.
	hudReadoutLeftOffset = 144,
	hudReadoutWidth = 132,
	hudReadoutHeight = 28,
	hudReadoutGap = 4,
	hudReadoutTopOffset = 120,
	-- Units readout: UNITS n/6 in the same navy glass style, right of Speed.
	hudUnitsLeftOffset = 284,
	hudUnitsTopOffset = 120,
	hudUnitsWidth = 132,
	hudUnitsHeight = 28,
	-- Income readout: unit income per second in the same navy glass style, right of the UNITS count.
	hudIncomeLeftOffset = 420,
	hudIncomeTopOffset = 120,
	hudIncomeWidth = 120,
	hudIncomeHeight = 28,
	-- UNITS button (left side, below the readouts, right of the thumbstick keep-out box) and panel:
	-- every unit you own listed with its income per second and colour chip, paged by hudUnitsPageSize rows.
	hudUnitsButtonX = 166,
	hudUnitsButtonY = 184,
	hudUnitsPanelWidth = 260,
	hudUnitsPanelHeight = 220,
	hudUnitsPanelTopOffset = 120,
	hudUnitsPanelPad = 12,
	hudUnitsTitleHeight = 24,
	hudUnitsTitleGap = 4,
	hudUnitsPageSize = 4,
	hudUnitsRowHeight = 22,
	hudUnitsRowGap = 2,
	hudUnitsChipWidth = 12,
	hudUnitsChipHeight = 14,
	hudUnitsChipGap = 6,
	hudUnitsFooterGap = 2,
	hudUnitsFooterHeight = 22,
	hudUnitsButtonGap = 12,
	-- Bottom-centre numbered hotbar: 5 slots of 44 x 44; a carried pack locks into the slot
	-- that matches its zone index and shows the item name.
	hudHotbarSlots = 5,
	hudHotbarSlotSize = 44,
	hudHotbarSlotGap = 6,
	hudHotbarBottomOffset = 12,
	hudHotbarNameOffset = 18,
	-- Right side: three 56 x 56 square-round buttons in one row below the SOUND button.
	hudRightButtonSize = 56,
	hudRightButtonGap = 8,
	hudRightButtonTopOffset = 120,
	-- Centre notice: one short line, different for steal and caught, then fades.
	hudNoticeWidth = 300,
	hudNoticeHeight = 36,
	hudNoticeHoldSeconds = 1.4,
	hudNoticeFadeSeconds = 0.35,
	-- SHOP panel: real upgrade ladder list and one BUY button.
	hudShopPanelWidth = 230,
	hudShopPanelHeight = 170,
	hudShopPanelPad = 12,
	hudShopTitleHeight = 24,
	hudShopTitleGap = 4,
	hudShopRowCount = 3,
	hudShopRowHeight = 22,
	hudShopRowGap = 2,
	hudShopPanelTopOffset = 120,
	-- INDEX panel: every pack listed by zone. Found packs show their title in their colour;
	-- unfound packs show hudText.indexHidden in a dim colour. The list pages by hudIndexPageSize
	-- rows, with PREV and NEXT buttons. The index is a collection and survives rebirth.
	hudIndexPanelWidth = 260,
	hudIndexPanelHeight = 196,
	hudIndexPanelTopOffset = 172,
	hudIndexPanelPad = 12,
	hudIndexTitleHeight = 24,
	hudIndexTitleGap = 4,
	hudIndexPageSize = 4,
	hudIndexRowHeight = 22,
	hudIndexRowGap = 2,
	hudIndexPageGap = 6,
	hudIndexButtonGap = 12,
	-- Speed readout refresh period in seconds.
	hudSpeedRefreshSeconds = 0.25,
	-- Keep-out zones for Roblox mobile controls (offsets from screen corners, 812 x 375 design).
	-- Visible HUD widgets stay outside these boxes.
	hudKeepoutThumbstick = { x = 12, y = 12, width = 150, height = 168 },
	hudKeepoutJump = { x = 12, y = 12, width = 130, height = 95 },
	-- Every HUD colour as rgb; text contrast on each pair is checked by tests/hud.spec.luau.
	hudColors = {
		panel = { r = 24, g = 28, b = 40 },
		text = { r = 255, g = 255, b = 255 },
		accent = { r = 120, g = 220, b = 255 },
		blue = { r = 44, g = 104, b = 190 },
		blueDark = { r = 38, g = 58, b = 96 },
		green = { r = 36, g = 120, b = 80 },
		purple = { r = 120, g = 64, b = 170 },
		red = { r = 184, g = 44, b = 44 },
		slotEmpty = { r = 24, g = 28, b = 40 },
		slotLocked = { r = 44, g = 104, b = 190 },
		dim = { r = 150, g = 160, b = 180 },
	},
	-- Every HUD string. Templates use %s placeholders only and are filled with the
	-- output of Format.number or text from config. No other file hard-codes HUD text.
	hudText = {
		loading = "Loading...",
		savePrefix = "Save: ",
		savePending = "Save: ...",
		info = "Coins: %s  +%s/s  |  Rebirths: %s  |  Plot: %s  |  Session: %s",
		none = "none",
		minutesSuffix = "m",
		hintCarrying = "Run to your plot to deposit. Tap the pack slot to drop it.",
		hintNoPlot = "Claim a plot to start.",
		hintRebirth = "Rebirth costs %s coins. Or take a %s from a zone.",
		hintDefault = "Take a %s from a zone nest, then bring it to your plot.",
		speed = "Speed: %s",
		cash = "Cash: %s",
		units = "UNITS %s/%s",
		income = "INCOME %s/s",
		unitsButton = "UNITS",
		unitsTitle = "UNITS",
		unitsRow = "%s  +%s/s",
		unitsFooter = "Total %s/s | Rigs %s/%s",
		unitsEmpty = "Take a pack from a zone and drop it on your plot.",
		unitsPrev = "PREV",
		unitsNext = "NEXT",
		shop = "SHOP",
		shopTitle = "UPGRADES",
		shopRow = "Lv %s: %s",
		shopMax = "MAX",
		shopBuy = "BUY %s",
		shopBuyMax = "MAX",
		index = "INDEX",
		indexTitle = "INDEX %s/%s",
		indexRow = "%s  %s",
		indexHidden = "???",
		indexPrev = "PREV",
		indexNext = "NEXT",
		plotClaim = "CLAIM PLOT",
		plotRelease = "RELEASE PLOT",
		plotLocked = "DROP FIRST",
		upgrade = "BUY",
		rebirth = "REBIRTH",
		noticeSteal = "Pack taken! Run home.",
		noticeCaught = "Caught! The pack is gone.",
		sound = "SOUND",
		soundEffects = "Effects",
		soundRewards = "Rewards",
		soundMusic = "Music",
		soundMinus = "-",
		soundPlus = "+",
	},
	-- Sound settings panel: navy glass, 14 px text, 44 px touch targets.
	hudSoundButtonWidth = 96,
	hudSoundButtonHeight = 44,
	hudSoundButtonGap = 8,
	hudSoundPanelWidth = 250,
	hudSoundPanelPad = 12,
	hudSoundRowHeight = 48,
	hudSoundRowGap = 4,
	hudSoundLabelWidth = 80,
	hudSoundValueWidth = 44,
	hudSoundStepWidth = 44,
	hudSoundSlotGap = 4,
	hudSoundTextSize = 14,

	-- Rule: this starter has no PvP code. Keep false.
	allowPvp = false,

	-- Targets checked by tests/rules.spec.luau
	partBudget = 3000,
	firstStealTarget = 60,
}

table.freeze(config.plotSize)
table.freeze(config.zoneNames)
table.freeze(config.prices)
table.freeze(config.incomePerSecond)
table.freeze(config.guardianClips)
table.freeze(config.soundDefaults)
for _, color in config.hudColors do
	table.freeze(color)
end
table.freeze(config.hudColors)
for _, pack in config.packs do
	table.freeze(pack.color)
	table.freeze(pack)
end
table.freeze(config.packs)
for _, unit in config.units do
	for _, accessory in unit.accessories do
		table.freeze(accessory.size)
		table.freeze(accessory.offset)
		table.freeze(accessory.color)
		table.freeze(accessory)
	end
	table.freeze(unit.accessories)
	table.freeze(unit.color)
	table.freeze(unit)
end
table.freeze(config.units)
table.freeze(config.hudText)
table.freeze(config.hudNumberSuffixes)
table.freeze(config.hudKeepoutThumbstick)
table.freeze(config.hudKeepoutJump)
for _, group in config.soundGroups do
	table.freeze(group)
end
for _, sound in config.sounds do
	table.freeze(sound)
end
table.freeze(config.soundGroups)
table.freeze(config.sounds)
table.freeze(config)

return config
