# Steal and Run - launch plan

No-ad-budget launch plan for Steal and Run. It follows the vault launch kit
(`docs/LAUNCH.md` and `docs/LAUNCH_CHECKLIST.md` in `Blue412/vfx-r-scheme`)
exactly, with the kit's numbers. Clip scripts are in
[CLIP_SHOTS.md](CLIP_SHOTS.md). Filled numbers to date are in
[../launch/launch.json](../launch/launch.json).

## Where the game is now

- Place: https://www.roblox.com/games/131307474222057 - PRIVATE, version 0.2.0.
- Loop: claim a plot, take a free pack from a zone nest, carry it home across
  the red SAFE LINE, deposit for coins and coins per second, rebirth, save.
- Map: 4 zones on one straight lane, one guardian per zone, free packs only,
  carry 12.8 studs/s, guardian chase 15 studs/s.
- Look: flat box parts only. No art yet beyond box parts, no icon, no
  thumbnails, no title decision.
- Gate: a new Roblox experience shows only to players 16 and up until it gets
  100 highly engaged players in 60 days. First players come from clips on
  TikTok, Shorts, Roblox Moments and Discord. No paid ads at launch.
- Game rule from `AGENTS.md`: the place stays private until 1.0.0. Make the
  place public only after Azm agrees that version 1.0.0 is ready.

Note on repo vs place: `config.luau` on `main` shows version 0.1.0 and 3 zones;
the live place is 0.2.0 with 4 zones. This plan uses the live place facts. Do
not change `config.luau` for launch work.

## Title options

Pick one before the page goes live. After the page is live, change nothing for
7 days. All options are 3 to 5 words, action verb plus object, and none starts
with "Steal a".

| Option | Words | Why it works |
| --- | --- | --- |
| Grab Packs, Run Home | 4 | Says the whole loop in four words. Two verbs, one picture. |
| Run Packs Home | 3 | Shortest. Easy to read at small size. |
| Snatch Packs, Dodge Guardians | 4 | Names the risk, so the clip makes sense before play. |
| Take Packs, Bank Coins | 4 | Names the reward: coins. |
| Carry Packs Past Guardians | 4 | Says the game is about the carry, the part with tension. |

Recommended test order: start with `Grab Packs, Run Home`. Change the title
only at day 8, only if home click rate is under 1.5%, and only one thing at a
time.

## Page: what each thumbnail must show

All thumbnails are real frames from the live game (or Studio Play of the same
place) at 1920x1080, with the real HUD visible. No fake art, no fake numbers,
no faces that are not in the game. Text on a thumbnail is 2 to 5 words, big
enough to read at 128x128.

Main (custom) thumbnail:
- Carrier with the gold pack over the head, one step from the red SAFE LINE.
- One red guardian ball close behind on the green Zone 1 floor.
- HUD top row visible; coins and +/s readable.
- Text: `GRAB. RUN. BANK.`

Thumbnail A - the wake:
- At the Zone 1 nest, prompt `Take pack` on screen, sleeping green guardian
  ball in the same frame, lane behind it.
- Text: `ONE PACK WAKES IT`

Thumbnail B - the catch:
- Guardian red ball within catch range, carrier stopped just before the line,
  pack leaving the hands back to the nest.
- Text: `CAUGHT. TRY AGAIN.`

Thumbnail C - four zones:
- High angle from behind the player at the start of the lane, all 4 zone
  floors in a row, Zone 4 nest label readable.
- Text: `4 ZONES. ALL OPEN.`

Thumbnail D - rebirth:
- Player on the plot, purple `REBIRTH` button and HUD Rebirths in frame,
  income before and after the press (two frames side by side only if both are
  real frames from the same run).
- Text: `REBIRTH. EARN FASTER.`

Thumbnail E - phone:
- Real phone screen record frame, touch controls visible, HUD readable.
- Text: `PLAYS ON A LOW-END PHONE` now; use `60 FPS ON A 2 GB ANDROID` only
  after the phone test passes at 60 fps on that phone.

Icon: 512x512. One bold frame: gold pack ball over the red SAFE LINE, one red
guardian ball behind it, green Zone floor under it. No small text. Check it at
128x128 before upload.

Page also needs one real gameplay video (the full take, run, deposit loop,
one take, 10 to 20 s), the chosen title, and then no page change for 7 days.

## First 120 seconds

Targets from the kit:
- Load 5 s or less.
- First action 15 s or less (here: take the first pack).
- First reward 30 to 45 s (here: first deposit pays coins and starts +/s).
- First upgrade 90 to 120 s (here: first deposit that raises income above the
  first pack, or first rebirth; define one and hold it; use "first deposit
  that raises +/s after the first pack").
- Zero popups at spawn.

All five are null in `launch.json` now because none are measured. Measure each
with a stopwatch over 3 fresh joins and take the middle number. Flag: at
default numbers the first steal is short (a few seconds), so first reward may
land under 30 s. Measure first; do not assume.

## Phone stability

- 60 fps on a 2 to 4 GB Android phone.
- Crash rate under 3%.

Measure fps on the real phone with Roblox performance stats over a 60 s Zone 4
run. Crash rate comes from Roblox analytics after public launch. Both are null
now. Do not post the `60 FPS ON A 2 GB ANDROID` thumbnail until the test
passes.

## Week-one numbers and fixes

Read these after 7 days live. Change one thing, then wait 7 days.

| Number | Target | If it fails |
| --- | --- | --- |
| Home click rate | 1.5% or more | Change the thumbnail first, then the title or icon. |
| Under-60-second bounce | 15 to 20% or less | Cut load time, remove spawn popups and make the first action clear. |
| Onboarding action | 80% or more | Move the first action closer and label it in one word. |
| Onboarding reward | 60% or more | Shorten the first reward to 30 to 45 s. |
| Onboarding upgrade | 45% or more | Put the first affordable upgrade at 90 to 120 s into the loop. |
| Average session | 10 minutes or more | Add a second clear goal or a reason to stay past the first reward. |
| Day 1 return | 10% is good | Save offline progress and show what the player gets next. |
| Like ratio | 80% or more | Fix the top visible bug or unfair moment in the comments. |

Funnel definitions to use in Roblox analytics:
- Action: first pack taken.
- Reward: first pack deposited (coins and +/s go up).
- Upgrade: first deposit that raises +/s after the first pack, or first
  rebirth; pick one before launch and do not change it mid-week.

All week-one fields are null now: the place is private, so there is no live
data.

## Retention

- Offline progress saved: true. `PlayerData` saves coins, items, rebirths and
  plot on leave and autosave; confirm one rejoin restores them.
- 5-minute reset: null. Time one full repeat loop on the live phone; fill
  true when a player can finish and repeat it inside 5 minutes.
- 30-minute event: false. No event exists in the repo today. Add one before
  public launch, then set true after it runs once for 30 minutes.
- Weekly Saturday update: false. No update has shipped yet. Ship one small
  update every Saturday, starting on the first Saturday after public launch.

## Fair money

- 96% of players never pay: null. Measure after week one: players with zero
  Robux spend divided by all players.
- No random paid items: false (known: the game has no paid products; it is
  free packs only).
- No purchase prompt in the first 5 minutes: false (known: the game has no
  purchase prompt code; confirm on the live place before launch).

## Never do

- No fake or misleading thumbnails or titles.
- No purchase prompt in the first 5 minutes.
- No random paid items or loot boxes.
- No pay-to-win that makes free players quit.
- No page changes inside the 7-day window.
- No paid ads, bought players or bought likes at launch.
- No launch with crashes over 3% or below 60 fps on a low-end Android.
- No ignoring a failing number: fix one thing, wait 7 days, measure again.
- No paid packs, no PvP, no zone gates, no fake numbers in a caption.

## Order to post the 10 clips

Post order: C1, C2, C3, C4, C5, C6, C7, C8, C9, C10 (full scripts in
[CLIP_SHOTS.md](CLIP_SHOTS.md)).

1. C1 - first steal: shows the whole loop in one take.
2. C2 - guardian wakes: adds the risk that makes the loop a game.
3. C3 - caught then comeback: shows losing is small and coming back is fast.
4. C4 - before and after: shows each deposit adds coins per second.
5. C5 - rebirth: shows the long goal.
6. C6 - far zone: shows all 4 zones open and a clean far run.
7. C7 - funny fail: shows the drop button; light tone.
8. C8 - phone view: proves it plays on a cheap phone.
9. C9 - challenge: one awake guardian and no drops in Zone 3.
10. C10 - rule answer: no PvP, free packs only.

## 14-day posting plan

Post every clip on TikTok and Shorts, then the same clip on Roblox Moments and
Discord. Keep every clip 10 to 20 s. Every caption has one call to action.
Reply to comments every day.

| Day | What to post | Note |
| --- | --- | --- |
| 1 | C1 and C2 (2 clips) | Page is live and frozen. Record post numbers. |
| 2 | C3 and C4 (2 clips) | Same clips on Moments and Discord. |
| 3 | C5 and C6 (2 clips) | Pin C2 on Discord. |
| 4 | C7 (1 clip) | Reply to every comment. |
| 5 | C8 (1 clip) | Only post if the phone test passed. |
| 6 | C9 (1 clip) | Reply to every comment. |
| 7 | C10 (1 clip) | End of 7 days: read week-one numbers. |
| 8 | Reply clip to the top comment (new recording, same loop) | Make one change only if one week-one number failed. |
| 9 | Recut of the best clip from days 1 to 7, new first 2 seconds | Same real footage, new hook. |
| 10 | Saturday update clip: show one small change shipped that week | Start the weekly Saturday update habit. |
| 11 | C6 re-recorded in the same place, same camera, new on-screen title | Same loop, real footage. |
| 12 | Clean Zone 4 run in one take, HUD session clock visible | No cuts; real time. |
| 13 | Reply clip to the next comment (new recording, same loop) | Keep the answer to 10 to 20 s. |
| 14 | Before/after clip of the one change made on day 8 | Real frames from both states; tease next Saturday update. |

Discord each week: one pinned clip, one feedback channel, one weekly update
post. Do not change the page inside days 1 to 7.

## Caption shape for one clip

Shape, 3 lines:
1. One line that says what happens in the clip.
2. Game name and one call to action: `Steal and Run - play now on Roblox.`
3. 2 or 3 hashtags: `#Roblox #RobloxGame #StealAndRun`

Exact caption for C1:
```text
One pack wakes the guardian. Can you reach the red line?
Steal and Run - play now on Roblox.
#Roblox #RobloxGame #StealAndRun
```

No fake numbers, no ragebait, no "free Robux".

## What to measure per post

- Views and 3-second view rate.
- Average watch time and percent watched.
- Likes, comments, shares and follows.
- Profile taps and link clicks to the game.
- Which clip was live when joins or likes rose.

Keep one row per post (day, platform, clip, numbers) and update
`off_platform.posting_days` in `launch.json` each day posted.

## Null fields in `launch/launch.json`

| Field | Null now | What fills it |
| --- | --- | --- |
| `page.title_words` | No title chosen | Pick one title option, then set its word count (3 to 5). |
| `page.page_unchanged_days` | Page not set up | Days since the page was last changed; 7 after 7 frozen days. |
| `first_120_seconds.load_seconds` | Not measured | Stopwatch: join tap to first frame with HUD, 3 runs, middle value. |
| `first_120_seconds.first_action_seconds` | Not measured | Stopwatch: spawn to first pack taken, 3 runs, middle value. |
| `first_120_seconds.first_reward_seconds` | Not measured | Stopwatch: spawn to first deposit, 3 runs, middle value. |
| `first_120_seconds.first_upgrade_seconds` | Not measured | Stopwatch: spawn to first +/s increase after the first pack (or first rebirth), 3 runs. |
| `first_120_seconds.popups_at_spawn` | Not counted | Count every popup or overlay before the first move, 3 joins. |
| `phone.fps_low_end_android` | Not measured | Roblox performance stats on the 2 to 4 GB Android, 60 s Zone 4 run. |
| `phone.crash_rate_percent` | No live data | Roblox analytics after public launch: crashes divided by sessions. |
| `week_one.home_click_rate_percent` | Private, no data | Roblox home impressions to play clicks, after 7 days live. |
| `week_one.under_60s_bounce_percent` | Private, no data | Sessions under 60 s divided by all sessions, after 7 days live. |
| `week_one.onboarding_action_percent` | Private, no data | Players who take a first pack divided by joins, after 7 days live. |
| `week_one.onboarding_reward_percent` | Private, no data | Players who make a first deposit divided by joins, after 7 days live. |
| `week_one.onboarding_upgrade_percent` | Private, no data | Players who raise +/s after the first pack or rebirth divided by joins. |
| `week_one.average_session_minutes` | Private, no data | Total session minutes divided by sessions, after 7 days live. |
| `week_one.day_one_return_percent` | Private, no data | Day 1 returning players divided by day 0 players. |
| `week_one.like_ratio_percent` | Private, no data | Likes divided by likes plus dislikes, after 7 days live. |
| `retention.five_minute_reset` | Not timed | Time one repeat loop on the phone; set true when it fits inside 5 minutes. |
| `fair_money.free_player_percent` | No live data | Players with zero Robux spend divided by all players, after week one. |

Known non-null fields set from facts or the repo today: `custom_thumbnail`
false, `thumbnail_count_1920x1080_distinct` 0, `gameplay_video` false,
`icon_512_checked_at_128` false, `offline_progress_saved` true,
`thirty_minute_event` false, `weekly_saturday_update` false,
`random_paid_items` false, `purchase_prompt_first_5_min` false, and
`posting_days` 0. Update each as work lands.

## Run the launch check

From the vault root:
```text
python tools/launch_check.py --path <path to steal_and_run>/launch/launch.json
```
It prints PASS or FAIL per rule with one fix on each FAIL. FAILs are expected
now: the plan is written before the work.
