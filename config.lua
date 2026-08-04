-- config.lua
Config = {}

Config.Enabled = true

-- ── Stakes ──────────────────────────────────────────────────────────────────
Config.MinBet = 50       -- minimum credits per bet
Config.MaxBet = 5000     -- maximum credits per bet (per bettor per racer, per race)

-- ── House rake ──────────────────────────────────────────────────────────────
-- Fraction skimmed off the total pool before payout (0.0 = pure pari-mutuel,
-- winners split the whole pool). Rake is logged, not banked anywhere.
Config.HouseRake = 0.0

-- ── Window close rule ───────────────────────────────────────────────────────
-- Betting opens at GO (race LIVE) and closes when:
--   "lap"  → the leader completes CloseAfterLap laps (default: after lap 1)
--   "time" → CloseAfterMs after GO
-- Closing stops new bets so nobody can wager once the result is obvious.
Config.CloseRule     = "lap"
Config.CloseAfterLap = 1
Config.CloseAfterMs  = 60000

-- ── UI ──────────────────────────────────────────────────────────────────────
Config.Command   = "bet"     -- /bet opens the placement menu
Config.ShowBoard = true      -- passive live odds board overlay for spectators

-- ── Discord ─────────────────────────────────────────────────────────────────
Config.LogCategory = "betting"
