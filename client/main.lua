-- client/main.lua
-- Spectator betting: a passive live-odds board (NUI, no focus) plus a /bet
-- ox_lib menu to place wagers. Only spectators (not racing, not queued) take
-- part; racers just see nothing.

local myBets = {}   -- [racerSrc] = amount  (mirror of server, for board highlight)

-- Base theme (server.cfg spz_theme_* convars via spz-core).
local function pushBettingTheme(theme)
    if theme and next(theme) then
        SendNUIMessage({ action = 'theme', theme = theme })
    end
end
CreateThread(function()
    local ok, theme = pcall(function() return exports['spz-core']:GetTheme() end)
    if ok then pushBettingTheme(theme) end
end)
AddEventHandler('SPZ:themeUpdated', function(theme) pushBettingTheme(theme) end)

local function isSpectator()
    local st = LocalPlayer.state
    return not (st.inRace or st.inQueue)
end

-- ── Live board ───────────────────────────────────────────────────────────────

RegisterNetEvent("spz-betting:board", function(board)
    if not board or not board.active or not isSpectator() or Config.ShowBoard == false then
        SendNUIMessage({ action = "hide" })
        return
    end
    -- merge our locally-known stakes for highlighting
    board.myBets = myBets
    SendNUIMessage({ action = "board", board = board })
end)

RegisterNetEvent("spz-betting:result", function(res)
    myBets = {}
    if not isSpectator() then return end
    if res and res.refunded then
        lib.notify({ title = "Betting", description = "Race void — all bets refunded", type = "warning" })
    elseif res and res.winner then
        lib.notify({
            title = "Betting settled",
            description = ("Winner: %s · pool %d credits"):format(res.winner, res.pool or 0),
            type = "success",
        })
    end
    SendNUIMessage({ action = "hide" })
end)

-- ── /bet menu ────────────────────────────────────────────────────────────────

local function placeOn(racer, board)
    local input = lib.inputDialog(("Bet on %s"):format(racer.name or "racer"), {
        {
            type = "number", label = "Stake (credits)",
            description = ("Balance: %s · min %d · max %d")
                :format(board.myCredits or "?", board.minBet or 0, board.maxBet or 0),
            min = board.minBet, max = board.maxBet,
            default = board.minBet, required = true,
        },
    })
    if not input or not input[1] then return end

    local res = lib.callback.await("spz-betting:place", false, racer.src, math.floor(input[1]))
    if res and res.ok then
        lib.notify({ title = "Bet placed", description = ("%d on %s"):format(math.floor(input[1]), racer.name), type = "success" })
        if res.board and res.board.myBets then myBets = res.board.myBets end
    else
        lib.notify({ title = "Bet failed", description = (res and res.error) or "Unknown error", type = "error" })
    end
end

local function openMenu(board)
    local opts = {}
    for _, r in ipairs(board.racers or {}) do
        local odds = r.odds and ("x%.2f"):format(r.odds) or "OPEN"
        local mine = board.myBets and board.myBets[r.src]
        opts[#opts + 1] = {
            title = ("P%s · %s"):format(r.position or "?", r.name or "Racer"),
            description = ("Odds %s · pool %d%s")
                :format(odds, r.pool or 0, mine and (" · your stake " .. mine) or ""),
            icon = "coins",
            onSelect = function() placeOn(r, board) end,
        }
    end

    if #opts == 0 then
        lib.notify({ title = "Betting", description = "No racers to bet on", type = "info" })
        return
    end

    lib.registerContext({
        id = "spz_betting_menu",
        title = ("Live Betting · pool %d"):format(board.total or 0),
        options = opts,
    })
    lib.showContext("spz_betting_menu")
end

RegisterCommand(Config.Command or "bet", function()
    if Config.Enabled == false then return end
    if not isSpectator() then
        lib.notify({ title = "Betting", description = "You can't bet while racing", type = "error" })
        return
    end

    local board = lib.callback.await("spz-betting:board", false)
    if not board or not board.active then
        lib.notify({ title = "Betting", description = "No race to bet on right now", type = "info" })
        return
    end
    if not board.open then
        lib.notify({ title = "Betting", description = "Betting is closed for this race", type = "warning" })
        return
    end
    openMenu(board)
end, false)

RegisterKeyMapping(Config.Command or "bet", "Open race betting", "keyboard", "")

AddEventHandler("onResourceStop", function(res)
    if res == GetCurrentResourceName() then SendNUIMessage({ action = "hide" }) end
end)
