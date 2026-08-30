# spz-betting

> Live pari-mutuel spectator betting · `v1.0.0`

## Overview

`spz-betting` lets non-racers wager credits on who wins the race in progress. Odds move
live with the pool and the current standings, the window closes before the result is
obvious, and the pool settles when the race ends. Server-authoritative — stakes are held
in escrow by `player_id`.

## Structure

| Side | File | Purpose |
|---|---|---|
| Shared | `config.lua` | Stakes, rake, window rule, UI options |
| Client | `client/main.lua` | Bet menu, live odds board, NUI bridge |
| Server | `server/main.lua` | Escrow, odds calculation, settlement |
| UI | `ui/` | Bet placement and odds board (plain HTML/CSS/JS) |

## Configuration

| Key | Default | Meaning |
|---|---|---|
| `Config.Enabled` | `true` | Master switch |
| `Config.MinBet` | `50` | Minimum credits per bet |
| `Config.MaxBet` | `5000` | Maximum per bettor per racer per race |
| `Config.HouseRake` | `0.0` | Fraction skimmed before payout (`0.0` = pure pari-mutuel) |
| `Config.CloseRule` | `'lap'` | `'lap'` or `'time'` |
| `Config.CloseAfterLap` | `1` | Close once the leader completes this many laps |
| `Config.CloseAfterMs` | `60000` | Close this long after GO (`'time'` rule) |
| `Config.Command` | `'bet'` | Command that opens the placement menu |
| `Config.ShowBoard` | `true` | Passive live odds overlay for spectators |
| `Config.LogCategory` | `'betting'` | Discord log category |

Betting opens at GO (race LIVE) and closes by the configured rule, so nobody can wager on
a decided result. The rake is logged, not banked.

The pool settles on `SPZ:raceEnd`, which fires once per race with the final classification
— never on `SPZ:racerFinished` (per finisher), which would settle against a one-row field
the moment the leader crosses. The `'lap'` close rule is driven by `SPZ:standings`, so the
close can lag the leader's lap by up to `spz-races`' `Config.StandingsBroadcastInterval`
(2.5 s).

## Commands

| Command | Effect |
|---|---|
| `/bet` | Open the bet placement menu (name from `Config.Command`) |

## Dependencies

`ox_lib` · `oxmysql`

---

Part of [SPiceZ-Core](../README.md) · GPL-3.0
