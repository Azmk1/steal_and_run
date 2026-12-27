# SOUND.md — sound system, cues, music and player sound settings

All game sound goes through one shared controller, `src/shared/Sound.luau`.
The server bridge `src/server/Sound.luau` sends a moment name to clients over
the `PlaySound` remote; each client plays the sound locally. Every number a
player can feel lives in `config.luau`, and the sound table is
[`sounds.json`](sounds.json).

## Groups

Three `SoundService` groups are created from `config.soundGroups`:

| Key | SoundGroup | Default volume | Safe range |
| --- | --- | --- | --- |
| `effects` | `Effects` | `0.8` | 0 to 0.9 (inside 0 to 1) |
| `rewards` | `Rewards` | `0.8` | 0 to 0.9 (inside 0 to 1) |
| `music` | `Music` | `0.4` | 0 to 0.5 (inside 0 to 1) |

Each moment volume in `config.sounds` is a multiplier over its group volume.
A missing group or a volume outside 0 to 1 fails `Rules.validateConfig`,
`tests/sound.spec.luau` and `tools/sound_check.py` in the gate.

## Moments

| Moment | Slot | Group | Volume | Speed | Looped | Asset id | Cue | Length |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `pack_take` | `packTake` | `effects` | 0.7 | 1.0 | no | `rbxassetid://136768410009990` | `assets/sounds/pack_take.wav` | 0.22 s |
| `guardian_wake` | `guardianWake` | `effects` | 0.8 | 1.0 | no | `rbxassetid://77158894179904` | `assets/sounds/guardian_wake.wav` | 0.52 s |
| `caught` | `caught` | `effects` | 0.85 | 1.0 | no | `rbxassetid://79513100602056` | `assets/sounds/caught.wav` | 0.42 s |
| `deposit` | `deposit` | `rewards` | 0.7 | 1.0 | no | `rbxassetid://114535092735338` | `assets/sounds/deposit.wav` | 0.38 s |
| `rebirth` | `rebirth` | `rewards` | 0.8 | 1.0 | no | `rbxassetid://122054384996740` | `assets/sounds/rebirth.wav` | 0.82 s |
| `upgrade` | `upgrade` | `rewards` | 0.7 | 1.0 | no | `rbxassetid://135840414346505` | `assets/sounds/upgrade.wav` | 0.45 s |
| `music` | `music` | `music` | 0.35 | 1.0 | yes | `rbxassetid://94687487041181` | `assets/sounds/music.wav` | 40.0 s |

All seven cues were made with `tools/build_sound_cues.sh` from own ffmpeg
synthesis (tones, noise and slow sine chords) and uploaded with the Open Cloud
Assets API as Audio under creator user `99454012`. No samples or third-party
audio are used. All seven slots are Approved and filled; nothing is
intentionally silent.

The music bed is a quiet 40 s loop of five slow sine chords (A minor, F, C, G,
A minor) with soft fades, played once at startup on the client with
`Looped = true`.

## Silent fallback

If an asset id is empty or the asset fails to load, the game plays nothing,
logs one warning and carries on. It never throws and never blocks gameplay.
A guardian wake fires its sound once until the guardian sleeps, not once per
frame (`tests/wake.spec.luau`).

## Player sound settings

The HUD has a small `SOUND` button that opens a navy glass panel with one
control per group: Effects, Rewards and Music. Each control is 0 to 100 with
100 as the default, has 44 px touch targets and 14 px text, and steps by
`soundStep` (10) with `-` and `+` buttons.

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `soundDefaults` | `{ effects = 100, rewards = 100, music = 100 }` | Value each control loads with when the save has no valid value. | Each 0 to 100. | Outside `soundMin` to `soundMax` fails `Rules.validateConfig`. |
| `soundMin` | `0` | Lowest value a control can reach (0 mutes the group). | 0. | Any other value fails `Rules.validateConfig`; 0 must mean mute. |
| `soundMax` | `100` | Highest value a control can reach (100 = full group volume from `soundGroups`). | 100. | Any other value fails `Rules.validateConfig`; above 100 would boost the group. |
| `soundStep` | `10` | Change per `-` or `+` tap. | Greater than 0 (10 is about ten taps for the full range). | 0 or negative fails `Rules.validateConfig`. |

The client maps the 0 to 100 value to the group volume with
`setGroupVolume(groupKey, soundGroups[groupKey].volume * value / 100)`.
Each change fires the `SetSoundVolume` remote with the group key and value.
The server checks the key and value in `PlayerData.setSoundSetting`, clamps it
into `soundMin` to `soundMax` and mirrors it in the player attributes
`SoundEffects`, `SoundRewards` and `SoundMusic`. The three values are saved
with the player data as `soundSettings`, so they stay after rejoin. A missing
or wrong saved value falls back to `soundDefaults` (see
`Rules.normalizeSoundSettings`).

## Check commands

```sh
python3 tools/sound_check.py --path docs/sounds.json
python3 tools/sound_check.py --self-check
lune run tests/sound.spec.luau
lune run tests/wake.spec.luau
```

`tools/build_sound_cues.sh` rebuilds the cues and music bed under
`assets/sounds/` (gitignored; the gate rebuilds them when missing).
`tools/upload_sound_cues.py` uploads any cue entry with no id and records the
Approved id in `docs/sounds.json`.

## What only a phone can confirm

Headless checks prove the table, volumes, groups, saved-setting clamping and
wake latch. They do not prove how it sounds. On a phone, check: the music is
quiet and loops without a click; each cue plays in the right moment; the four
sound groups mix well; moving each control down in the SOUND panel lowers only
its group and stays after rejoin; fast repeated moments (pack take, caught)
sound clear; and the Approved assets stream without a delay.
