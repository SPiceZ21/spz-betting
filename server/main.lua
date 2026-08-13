-- server/main.lua
-- Live spectator betting. Pari-mutuel pool: every stake on a racer goes into a
-- shared pool; when the race ends, backers of the WINNER split the whole pool
-- in proportion to their stake (minus optional rake). The server is the only
-- authority on the pool, escrow and payouts.
--
-- Escrow is by player_id, not live source: a bettor who disconnects still gets
-- paid to their profile on settle. Online winners are paid via spz-progression
-- (keeps the identity cache fresh); offline winners get a direct credits write.

local Pool = nil   -- see NewPool()

local function log(kind, title, msg)
    local ok = pcall(function()
        exports["spz-log"][kind](Config.LogCategory or "betting", title, msg)
    end)
    return ok
end

-- ── Credit helpers ────────────────────────────────────────────────────────────

-- Map online sources to their player_id so we can pay online bettors through the
-- normal export (cache-consistent) and offline ones straight to the DB.
local function OnlinePidMap()
    local m = {}
    for _, sid in ipairs(GetPlayers()) do
        local s = tonumber(sid)
        local ok, prof = pcall(function() return exports["spz-identity"]:GetProfile(s) end)
        if ok and prof and prof.id then m[prof.id] = s end
    end
    return m
end

local function credit(pid, amount, reason, pidMap)
    amount = math.floor(amount)
    if amount <= 0 then return end
    local src = pidMap and pidMap[pid]
    if src then
        exports["spz-progression"]:GrantBonus(src, { credits = amount, reason = reason })
    else
        MySQL.update.await("UPDATE players SET credits = credits + ? WHERE id = ?", { amount, pid })
    end
end

-- Escrow: pull the stake out of a live player's balance immediately.
local function debit(src, amount)
    local prof = exports["spz-identity"]:GetProfile(src)
    if not prof then return false, "no profile" end
    if (prof.credits or 0) < amount then return false, "not enough credits" end
    exports["spz-identity"]:UpdateProfile(src, { credits = (prof.credits or 0) - amount })
    return true
end

-- ── Pool lifecycle ─────────────────────────────────────────────────────────────

local function NewPool()
    return {
        open = true, settled = false, closedReason = nil,
        openedAt = GetGameTimer(),
        racers  = {},   -- [src] = { name }
        order   = {},   -- [i] = { src, name, position, lap, gap }
        leaderLap = 1,
        byRacer = {},   -- [src] = total staked on this racer
        total   = 0,    -- whole pool
        bets    = {},   -- [pid] = { name, total, byRacer = { [src] = amount } }
    }
end

local function ClearPool()
    Pool = nil
end

-- Board payload for a specific viewer (adds their own bets + balance).
local function BoardFor(src)
    if not Pool then return { enabled = Config.Enabled ~= false, active = false } end

    local rake = Config.HouseRake or 0.0
    local payoutPool = Pool.total * (1 - rake)

    local racers = {}
    for i, r in ipairs(Pool.order) do
        local rp = Pool.byRacer[r.src] or 0
        racers[i] = {
            src = r.src, name = r.name, position = r.position, lap = r.lap,
            gap = r.gap, pool = rp, nation = r.nation, number = r.number,
            odds = (rp > 0) and (math.floor((payoutPool / rp) * 100) / 100) or nil,
        }
    end

    local myBets, myCredits = {}, nil
    if src then
        local ok, prof = pcall(function() return exports["spz-identity"]:GetProfile(src) end)
        if ok and prof then
            myCredits = prof.credits
            local b = Pool.bets[prof.id]
            if b then myBets = b.byRacer end
        end
    end

    return {
        enabled = true, active = true,
        open = Pool.open, closedReason = Pool.closedReason,
        total = Pool.total, minBet = Config.MinBet, maxBet = Config.MaxBet,
        racers = racers, myBets = myBets, myCredits = myCredits,
    }
end

local function BroadcastBoard()
    -- Sent to everyone; clients only render it for spectators. Board is small.
    TriggerClientEvent("spz-betting:board", -1, BoardFor(nil))
end

local function ClosePool(reason)
    if not Pool or not Pool.open then return end
    Pool.open = false
    Pool.closedReason = reason
    log("Info", "Betting closed", ("Pool locked (%s). Total: %d"):format(reason, Pool.total))
    BroadcastBoard()
end

local function RefundAll(reason)
    if not Pool then return end
    local pidMap = OnlinePidMap()
    local n, sum = 0, 0
    for pid, bet in pairs(Pool.bets) do
        credit(pid, bet.total, "Bet refunded", pidMap)
        n = n + 1; sum = sum + bet.total
    end
    log("Warning", "Bets refunded", ("%s — refunded %d credits to %d bettor(s)"):format(reason, sum, n))
    TriggerClientEvent("spz-betting:result", -1, { refunded = true, reason = reason })
end

local function Settle(winnerSrc, winnerName)
    if not Pool or Pool.settled then return end
    Pool.settled = true

    if Pool.total <= 0 then ClearPool(); return end

    local winnerPool = Pool.byRacer[winnerSrc] or 0
    if winnerPool <= 0 then
        RefundAll("no bets on the winner")
        ClearPool()
        return
    end

    local rake = Config.HouseRake or 0.0
    local payoutPool = math.floor(Pool.total * (1 - rake))
    local pidMap = OnlinePidMap()

    local winners = 0
    for pid, bet in pairs(Pool.bets) do
        local stake = bet.byRacer[winnerSrc]
        if stake and stake > 0 then
            local payout = math.floor(payoutPool * (stake / winnerPool))
            credit(pid, payout, "Bet won", pidMap)
            winners = winners + 1
        end
    end

    log("Success", "Bets settled",
        ("Winner: %s. Pool %d paid to %d backer(s) (rake %d%%)")
        :format(winnerName or "?", payoutPool, winners, math.floor(rake * 100)))

    TriggerClientEvent("spz-betting:result", -1, {
        winner = winnerName, pool = payoutPool, winners = winners,
    })
    ClearPool()
end

-- ── Race hooks ───────────────────────────────────────────────────────────────

AddStateBagChangeHandler("raceState", "global", function(_, _, value)
    if not value or Config.Enabled == false then return end

    if value == "LIVE" then
        -- The raceState bag can be re-broadcast to "LIVE" repeatedly (resyncs).
        -- Only open a pool ONCE per race — otherwise every re-broadcast wiped the
        -- pool and reset all bets every few seconds.
        if Pool then return end
        Pool = NewPool()
        log("Info", "Betting open", "Pool opened at GO")
        BroadcastBoard()

        -- Time-based close rule runs on its own timer.
        if Config.CloseRule == "time" then
            local this = Pool
            SetTimeout(Config.CloseAfterMs or 60000, function()
                if Pool == this and Pool.open then ClosePool("time limit") end
            end)
        end

    elseif value == "IDLE" or value == "CLEANUP" then
        -- Race ended or cancelled. If raceEnd already settled, Pool is nil.
        if Pool and not Pool.settled then
            RefundAll("race cancelled")
            ClearPool()
        end
    end
end)

-- Live standings feed (server-side, emitted by spz-races/positions.lua).
AddEventHandler("SPZ:standings", function(payload)
    if not Pool or type(payload) ~= "table" then return end

    local order = {}
    for _, e in ipairs(payload) do
        -- Humans only — never allow betting on ghost-bots (string source).
        if e.bot ~= true and type(e.source) == "number" then
            local st = Player(e.source).state
            order[#order + 1] = {
                src = e.source, name = e.name or ("Racer " .. e.source),
                position = e.position, lap = e.lap or 1, gap = e.gap,
                nation = st and st['spz:nation'] or nil,
                number = st and st['spz:raceNumber'] or nil,
            }
            Pool.racers[e.source] = { name = e.name }
        end
    end
    Pool.order = order
    Pool.leaderLap = order[1] and order[1].lap or Pool.leaderLap

    -- Lap-based close rule: lock once the leader is past CloseAfterLap.
    if Pool.open and Config.CloseRule == "lap" and Pool.leaderLap > (Config.CloseAfterLap or 1) then
        ClosePool(("leader on lap %d"):format(Pool.leaderLap))
    else
        BroadcastBoard()
    end
end)

AddEventHandler("SPZ:raceEnd", function(results)
    if not Pool then return end
    local winner = results and results.finishers and results.finishers[1]
    if not winner then
        RefundAll("no finishers")
        ClearPool()
        return
    end
    Settle(winner.source, winner.name)
end)

-- ── Client API ───────────────────────────────────────────────────────────────

lib.callback.register("spz-betting:board", function(source)
    return BoardFor(source)
end)

lib.callback.register("spz-betting:place", function(source, racerSrc, amount)
    if Config.Enabled == false then return { ok = false, error = "Betting disabled" } end
    if not Pool or not Pool.open then return { ok = false, error = "Betting is closed" } end

    racerSrc = tonumber(racerSrc)
    amount   = math.floor(tonumber(amount) or 0)

    -- Only spectators may bet.
    local st = Player(source).state
    if st and (st.inRace or st.inQueue) then
        return { ok = false, error = "You're in the race" }
    end
    if not Pool.racers[racerSrc] then return { ok = false, error = "Not a racer" } end
    if amount < (Config.MinBet or 1) then return { ok = false, error = "Below minimum bet" } end
    if amount > (Config.MaxBet or math.huge) then return { ok = false, error = "Above maximum bet" } end

    local prof = exports["spz-identity"]:GetProfile(source)
    if not prof then return { ok = false, error = "No profile" } end

    local existing = (Pool.bets[prof.id] and Pool.bets[prof.id].byRacer[racerSrc]) or 0
    if existing + amount > (Config.MaxBet or math.huge) then
        return { ok = false, error = "Max stake on this racer reached" }
    end

    local ok, err = debit(source, amount)
    if not ok then return { ok = false, error = err } end

    -- Record the escrowed stake.
    local pid = prof.id
    Pool.bets[pid] = Pool.bets[pid] or { name = prof.username or GetPlayerName(source), total = 0, byRacer = {} }
    Pool.bets[pid].byRacer[racerSrc] = (Pool.bets[pid].byRacer[racerSrc] or 0) + amount
    Pool.bets[pid].total = Pool.bets[pid].total + amount
    Pool.byRacer[racerSrc] = (Pool.byRacer[racerSrc] or 0) + amount
    Pool.total = Pool.total + amount

    log("Info", "Bet placed",
        ("%s staked %d on %s"):format(Pool.bets[pid].name, amount, Pool.racers[racerSrc].name or racerSrc))

    BroadcastBoard()
    return { ok = true, board = BoardFor(source) }
end)
