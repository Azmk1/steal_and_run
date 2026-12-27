# HOW_TO_CHANGE.md — ten common changes

Every recipe names the exact file and line range. Line numbers match the repo
at this commit. After any change, run the test command from the repo root:

```sh
python scripts/verify.py
```

If you change a documented default, also update the matching default check in
`tests/rules.spec.luau` (lines 33-34, 38, 41-48, 52, 65, 85, 88, and the
matching expected numbers in those checks).

## 1. Change the item name

- Edit `config.luau` line 53: `itemName = "pack"`.
- Use one generic word, for example `"crate"` or `"bag"`. Free packs only rule: no brand words.
- `src/server/Items.luau` lines 178-183 read `config.itemName` for the prompt.
- `src/client/init.client.luau` lines 172-179 read `config.itemName` for the HUD hint.
- Update the default check at `tests/rules.spec.luau` line 38 (`config.itemName == "pack"`) if you want the test to expect the new word.
- Run `python scripts/verify.py`.

## 2. Add a zone

- Edit `config.luau` lines 23-24: raise `zoneCount` by 1 and add the new name to `zoneNames`, for example `{ "Zone 1", "Zone 2", "Zone 3", "Zone 4" }`.
- Edit `config.luau` line 55: add one price to `prices`.
- Edit `config.luau` line 57: add one rate to `incomePerSecond`.
- Edit `config.luau` line 21: set `laneLength = 272` for a 4-zone map so the first nest stays 32 to 48 studs from spawn and every zone keeps escape margin with default speeds. (320 with 4 zones makes the last zone fail the escape margin check.)
- `src/server/World.luau` lines 125-160 build the new zone floor, nest and label automatically.
- `src/server/Items.luau` lines 157-210 build the new pick-up automatically from `world.zones`.
- Edit `tests/rules.spec.luau` line 34: change `config.zoneCount == 3` to the new zone count (the default check pins the zone count to 3).
- Run `python scripts/verify.py`. With a 4-zone map, `laneLength = 272` and default speeds, all rules checks pass (I tested this in a copy of the repo).

## 3. Change guardian speed

- Edit `config.luau` line 77: `guardianSpeed = 15`.
- Keep `guardianSpeed` at least `carry speed + guardianMinGap` (default 12.8 + 2 = 14.8). `Rules.validateConfig` fails below that.
- Keep every zone's escape margin above zero: `tests/rules.spec.luau` lines 59-63 check it. Raising speed above about 18 at default lengths can fail.
- `src/server/Guardians.luau` reads `config.guardianSpeed` in `step`; no code edit is needed.
- Run `python scripts/verify.py`.

## 4. Change income per deposited item

- Edit `config.luau` line 57: `incomePerSecond = { 1, 2, 4 }`.
- One number per zone, 0 or more. Keep the list length equal to `zoneCount`.
- `src/shared/Rules.luau` `incomePerSecond` adds the rates and applies the rebirth multiplier; `src/server/PlayerData.luau` refreshes the `Income` attribute.
- Update the expected values at `tests/rules.spec.luau` lines 85 and 88 if you change the first rates.
- Run `python scripts/verify.py`.

## 5. Change prices

- Edit `config.luau` line 55: `prices = { 10, 30, 60 }`.
- One number per zone, 0 or more. This is the one-time coin payout on deposit.
- Nest labels (`src/server/World.luau` lines 142-147) read `config.prices` automatically.
- No test edit is needed; `tests/rules.spec.luau` checks array length only.
- Run `python scripts/verify.py`.

## 6. Change map length

- Edit `config.luau` line 21: `laneLength = 320`.
- Safe range at defaults is 204 to 396. A shorter or longer lane moves every nest and guardian home.
- `src/shared/Rules.luau` lines 121-132 split the lane evenly into zones; `src/server/World.luau` lines 125-160 rebuild floors and nests from that.
- If the rules test "first nest is 32 to 48 studs from spawn" (lines 52-53) or an escape margin check (lines 59-63) fails, adjust `laneLength`, `zoneCount` or `guardianHomeOffset` together.
- Run `python scripts/verify.py`.

## 7. Change plot count

- Edit `config.luau` line 18: `plotCount = 7`.
- Odd counts keep one plot centred on x = 0 so the spawn stands on the middle plot. Safe range 3 to 15.
- `src/server/World.luau` lines 111-123 build the plot row; `src/server/Plots.luau` and `src/shared/Rules.luau` use `config.plotCount`.
- Update the default check at `tests/rules.spec.luau` line 33 (`config.plotCount == 7`) to the new count.
- Run `python scripts/verify.py`.

## 8. Change carry speed

- Edit `config.luau` line 90: `carrySpeedFactor = 0.8` (carry speed = `walkSpeed` line 88 times this factor).
- The factor must be greater than 0 and at most 1. Raise `guardianSpeed` line 77 if the new carry speed makes it less than carry speed + `guardianMinGap` (line 83).
- Keep escape margins above zero; `tests/rules.spec.luau` lines 59-63 check them.
- Update the default check at `tests/rules.spec.luau` lines 42-43 (`carry speed 12.8`) if you change the default factor.
- Run `python scripts/verify.py`.

## 9. Change HUD text

- Info line: edit `src/client/init.client.luau` lines 140-148 (the `string.format` text; keep the argument list matching the format specifiers).
- Save label: `src/client/init.client.luau` line 149.
- Button labels: lines 96, 103, 110, 117, 152, 156, 162, 170.
- Hint messages: lines 172-179.
- Prompt text (what a player sees at the nest): `src/server/Items.luau` lines 180-181 (`ActionText` and `ObjectText`).
- For safety, keep hints short so they fit the 360 x 36 hint label set in `config.luau` lines 115-116.
- Run `python scripts/verify.py`.

## 10. Add a new pick-up

Today there is one pick-up per zone. This recipe adds a second free pick-up in Zone 1 that pays Zone 1 prices and wakes Zone 1 guardians.

- Edit `config.luau` after line 72 and add three settings:
  ```lua
  extraPickupZone = 1,
  extraPickupX = 6,
  extraPickupZ = 80,
  ```
- Edit `src/server/Items.luau` lines 31-38: add `pickupId: number,` to the `Item` type.
- Edit `src/server/Items.luau` line 50: add `local carryingPickup: { [Player]: number } = {}` under `restPositions`.
- Edit `src/server/Items.luau` line 58: change `restPositions[item.zoneIndex]` to `restPositions[item.pickupId]`.
- Edit `src/server/Items.luau` lines 61-101 (`tryPickup`): rename the parameter to `pickupId`, read `local item = items[pickupId]`, set `state.carryingZone = item.zoneIndex`, save `carryingPickup[player] = pickupId`, and call `hooks.onPickup(player, item.zoneIndex)`.
- Edit `src/server/Items.luau` lines 117-121 (`lose`): `local pickupId = carryingPickup[player]`, clear `carryingPickup[player] = nil`, and read `local item = items[pickupId]`.
- Edit `src/server/Items.luau` lines 143-147 (`deposit`): the same three edits as `lose`.
- Edit `src/server/Items.luau` lines 189-209 (the zone loop in `init`): give each created pickup `pickupId = zoneIndex` in its table, and call `Items.tryPickup(player, zoneIndex)` from the prompt as today.
- Edit `src/server/Items.luau` after line 210 (before `RunService.Heartbeat:Connect`) and add the extra pick-up with the same pattern as lines 163-209:
  ```lua
  local extraId = config.zoneCount + 1
  local extraPos = Vector3.new(config.extraPickupX, config.nestTopY + config.itemSize / 2, config.extraPickupZ)
  local extraPart = Instance.new("Part")
  extraPart.Name = "ItemExtra"
  extraPart.Shape = Enum.PartType.Ball
  extraPart.Size = Vector3.new(config.itemSize, config.itemSize, config.itemSize)
  extraPart.Color = ITEM_COLORS[(extraId - 1) % #ITEM_COLORS + 1]
  extraPart.Material = Enum.Material.SmoothPlastic
  extraPart.Anchored = true
  extraPart.CanCollide = false
  extraPart.CanTouch = false
  extraPart.CanQuery = false
  extraPart.TopSurface = Enum.SurfaceType.Smooth
  extraPart.BottomSurface = Enum.SurfaceType.Smooth
  extraPart.CFrame = CFrame.new(extraPos)
  extraPart.Parent = folder

  local extraPrompt = Instance.new("ProximityPrompt")
  extraPrompt.Name = "TakeItem"
  extraPrompt.ActionText = "Take " .. config.itemName
  extraPrompt.ObjectText = config.zoneNames[config.extraPickupZone]
  extraPrompt.KeyboardKeyCode = Enum.KeyCode.E
  extraPrompt.GamepadKeyCode = Enum.KeyCode.ButtonX
  extraPrompt.HoldDuration = 0
  extraPrompt.MaxActivationDistance = config.pickupDistance
  extraPrompt.RequiresLineOfSight = false
  extraPrompt.Parent = extraPart

  restPositions[extraId] = extraPos
  items[extraId] = {
  	pickupId = extraId,
  	zoneIndex = config.extraPickupZone,
  	part = extraPart,
  	prompt = extraPrompt,
  	available = true,
  	carriedBy = nil,
  	respawnAt = nil,
  }

  extraPrompt.Triggered:Connect(function(player: Player)
  	local item = items[extraId]
  	if not item or not item.available or item.carriedBy ~= nil then
  		return
  	end
  	local root = PlayerData.getRoot(player)
  	if not root or (root.Position - item.part.Position).Magnitude > config.pickupDistance + config.pickupSlack then
  		return
  	end
  	Items.tryPickup(player, extraId)
  end)
  ```
- Edit `src/server/Items.luau` line 227: change `restPositions[item.zoneIndex]` to `restPositions[item.pickupId]`.
- `src/server/init.server.luau` hooks already pass the zone index, so payout and guardian wake use Zone 1 with no edit.
- Run `python scripts/verify.py`. Then test in Studio: take from the new pick-up at x = 6, z = 80, carry it to your plot and confirm it deposits for Zone 1 coins and wakes Zone 1's guardian.
