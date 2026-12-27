# Steal and Run

A small, phone-first Roblox steal-and-run game. Claim a 30 x 26 plot, take a
free pack from a zone nest, carry it home to your plot, and deposit it for
coins and coins per second. Rebirth costs coins, clears your deposited packs
and raises your income. Progress saves to Roblox DataStore.

Hard rules: free packs only, no PvP, no zone gates, flat blocky look.

## Numbers

Every balance and size number is in one file: [`config.luau`](config.luau).
That covers plots, lane and zones, prices, income, guardian speed, wake time,
walk and carry speed, save timings and the part budget.

## Run the gate

From this folder:

```sh
python scripts/verify.py
```

The gate runs Selene lint, Lune rules checks, a Rojo build to
`build/game.rbxl` and Lune place structure checks. It does not run the Roblox
engine. To play, open `build/game.rbxl` in Roblox Studio and press Play.

Tools are pinned in `rokit.toml`: Lune 0.11.2, Rojo 7.8.1, Selene 0.33.0.
