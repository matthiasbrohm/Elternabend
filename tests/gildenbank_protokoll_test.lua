-- Gildenbank-Protokoll für alle: Gegenstände aller Fächer und Gold, gemerkt, zusammengeführt und in der Gilde verteilt

local LEATHER = "|cffffffff|Hitem:8170::::::::60:::::|h[Unverwüstliches Leder]|h|r"
local FLASK = "|cffffffff|Hitem:13510::::::::60:::::|h[Fläschchen der Titanen]|h|r"
local RANKS = { "Gildenleitung", "Offizier", "Raidleitung", "Mitglied", "Neuling" }

local function Welt(name)
    local first, last = (name or "Anna Sturmwind"):match("^(%S+) (%S+)$")
    local w = login({ guild = "Elternabend", name = first, surname = last, roster = {
        { name = "Anna Sturmwind", online = true, rank = "Offizier", rankIndex = 1 },
        { name = "Beta Lux", online = true, rank = "Mitglied", rankIndex = 3 },
    } })
    w.env.GuildControlGetNumRanks = function() return #RANKS end
    w.env.GuildControlGetRankName = function(i) return RANKS[i] end
    w:advance(40)
    return w
end

-- Protokolle wie im Spiel: Index 1 = neueste Bewegung; Zeit als „vor y/m/d/h“
local function Bank(w, logs, money)
    w.env.GetNumGuildBankTabs = function() return 2 end
    w.env.GetGuildBankTabInfo = function(tab) return ({ "Mats", "Raid" })[tab], 0, true end
    w.env.QueryGuildBankTab = function() end
    w.env.GetGuildBankItemLink = function() return nil end
    w.env.GetGuildBankItemInfo = function() return 0, 0 end
    w.env.QueryGuildBankLog = function() end
    w.env.GetGuildBankMoney = function() return 1234567 end
    w.env.GetNumGuildBankTransactions = function(tab) return #(logs[tab] or {}) end
    w.env.GetGuildBankTransaction = function(tab, i) return unpack(logs[tab][i]) end
    w.env.GetNumGuildBankMoneyTransactions = function() return #money end
    w.env.GetGuildBankMoneyTransaction = function(i) return unpack(money[i]) end
end

local function Open(w)
    w:fire("GUILDBANKFRAME_OPENED")
    w:advance(6)
    w:fire("GUILDBANKFRAME_CLOSED")
end

test("Gildenbank-Protokoll: liest Fächer und Gold, führt beim nächsten Öffnen ohne Doppelte zusammen", function()
    local w = Welt()
    local logs = {
        { { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 0, 3 }, { "deposit", "Anna Sturmwind", LEATHER, 40, 1, nil, 0, 0, 1, 0 } },
        { { "deposit", "Beta Lux", FLASK, 2, 2, nil, 0, 0, 0, 5 } },
    }
    local money = { { "repair", "Beta Lux", 12345, 0, 0, 0, 1 }, { "deposit", "Anna Sturmwind", 500000, 0, 0, 2, 0 } }
    Bank(w, logs, money)
    Open(w)
    local L = w.ns.GuildBankLog
    local items = L:Items()
    equal(#items, 3)
    equal(items[1].kind, "withdraw") -- neueste zuerst
    equal(items[1].name, "Unverwüstliches Leder")
    equal(#L:Money(), 2)
    equal(L.DB().balance.money, 1234567)
    equal(L:TabName(2), "Raid")

    -- zwei Stunden später: eine neue Bewegung, die alten stehen noch im Spielprotokoll (jetzt 2 Std älter)
    w:advance(2 * 3600)
    logs[1] = { { "withdraw", "Beta Lux", LEATHER, 5, 1, nil, 0, 0, 0, 0 },
        { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 0, 5 }, { "deposit", "Anna Sturmwind", LEATHER, 40, 1, nil, 0, 0, 1, 2 } }
    Open(w)
    equal(#L:Items(), 4)
    equal(#L:Money(), 2)

    -- Summen pro Person
    local totals = L:Totals("items", w.env.time() - 7 * 86400)
    equal(w.ns.ShortName(totals[1].name), "Beta Lux")
    equal(totals[1].out, 25)
    equal(totals[1].inn, 2)
    noErrors(w)
end)

test("Gildenbank-Protokoll: Leser gibt Neues an die Gilde, Mitglied ohne Leserecht sieht es", function()
    local w = Welt()
    Bank(w, { { { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 0, 3 }, { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 0, 3 } } },
        { { "deposit", "Anna Sturmwind", 500000, 0, 0, 0, 2 } })
    w:clear()
    Open(w)
    seen(w, "comm", "BLOG")
    local data = w.ns.GuildBankLog:Encode(w.ns.GuildBankLog:Items())
    local m = Welt("Beta Lux")
    equal(m.ns.GuildBankLog:Receive(w.ns.GuildBankLog:Encode(w.ns.GuildBankLog:Items())), 2) -- zwei gleiche Entnahmen bleiben zwei
    equal(m.ns.GuildBankLog:Receive(w.ns.GuildBankLog:Encode(w.ns.GuildBankLog:Money())), 1)
    equal(m.ns.GuildBankLog:Receive(data), 0) -- doppelt: nichts Neues
    equal(m.ns.GuildBankLog:TabName(1), "Mats")
    equal(m.ns.GuildBankLog.DB().balance.money, 1234567)
    m.ns.UI:Show("gildenbank")
    local p = m.ns.UI.panels.gildenbank
    p:Refresh()
    check(p.viewButtons.protokoll:IsShown(), "Protokoll für Mitglied nicht sichtbar")
    p.view = "protokoll"
    p:Refresh()
    local shown = 0
    for _, row in ipairs(p.logList.rows) do if row:IsShown() and row.data then shown = shown + 1 end end
    equal(shown, 2)
    noErrors(w)
    noErrors(m)
end)

test("Gildenbank-Protokoll: Abgleich nach dem Einloggen – einer antwortet mit dem Fehlenden", function()
    local w = Welt()
    Bank(w, { { { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 2, 0 } } }, {})
    Open(w)
    w:clear()
    local since = w.env.time() - 14 * 86400
    w.ns.Comm.handlers.BLOGQ("Beta Lux", { "BLOGQ", "abc^" .. since })
    w:advance(10)
    seen(w, "comm", "BLOGA abc")
    seen(w, "comm", "BLOG")
    -- schon beantwortet: niemand sonst antwortet
    local w2 = Welt()
    Bank(w2, { { { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 2, 0 } } }, {})
    Open(w2)
    w2:clear()
    w2.ns.Comm.handlers.BLOGA("Anna Sturmwind", { "BLOGA", "abc" })
    w2.ns.Comm.handlers.BLOGQ("Beta Lux", { "BLOGQ", "abc^" .. since })
    w2:advance(10)
    notSeen(w2, "comm", "BLOGA abc")
    noErrors(w)
end)

test("Gildenbank-Protokoll: Ansicht mit Einzelheiten, Filter pro Person und Gold-Summen", function()
    local w = Welt()
    Bank(w, { { { "withdraw", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 0, 3 } }, { { "move", "Anna Sturmwind", FLASK, 1, 1, 2, 0, 0, 0, 1 } } },
        { { "withdraw", "Beta Lux", 30000, 0, 0, 0, 2 } })
    Open(w)
    w.ns.UI:Show("gildenbank")
    local p = w.ns.UI.panels.gildenbank
    p.view = "protokoll"
    p:Refresh()
    check(p.viewButtons.protokoll:IsShown(), "Protokoll fehlt")
    local shown = 0
    for _, row in ipairs(p.logList.rows) do if row:IsShown() and row.data then shown = shown + 1 end end
    equal(shown, 2)
    check(p.det.name:GetText():find("Gegenstände der Gildenbank", 1, true), p.det.name:GetText())
    -- Klick auf eine Zeile: Einzelheiten rechts; „Nur … zeigen“ filtert, nochmal: alle
    local beta = w.ns.GuildBankLog:Items()[2]
    w:call(p.logList.onClick, {}, beta)
    check(p.det.info:GetText():find("Beta Lux", 1, true), p.det.info:GetText())
    check(p.det.only:IsShown(), "Knopf fehlt")
    w:call(p.det.only:GetScript("OnClick"), p.det.only)
    shown = 0
    for _, row in ipairs(p.logList.rows) do if row:IsShown() and row.data then shown = shown + 1 end end
    equal(shown, 1)
    check(p.stand:GetText():find("Nur", 1, true), p.stand:GetText())
    w:call(p.det.only:GetScript("OnClick"), p.det.only)
    shown = 0
    for _, row in ipairs(p.logList.rows) do if row:IsShown() and row.data then shown = shown + 1 end end
    equal(shown, 2)
    -- Gold
    p.view = "gold"
    p.person = nil
    p:Refresh()
    check(p.side:IsShown(), "rechte Seite bei Gold fehlt")
    check(p.det.name:GetText():find("Kontostand", 1, true), p.det.name:GetText())
    w:call(p.goldList.onClick, {}, w.ns.GuildBankLog:Money()[1])
    check(p.det.name:GetText():find("Beta Lux", 1, true), p.det.name:GetText())
    check(p.det.info:GetText():find("−20", 1, true), p.det.info:GetText())
    noErrors(w)
end)

test("Gildenbank-Protokoll: Münzen und Zeitangaben", function()
    local w = Welt()
    local L = w.ns.GuildBankLog
    check(L.Coins(1234567):find("^123"), L.Coins(1234567))
    check(L.Coins(5):find("^5"), L.Coins(5))
    local now = w.env.time()
    local h = tonumber(w.env.date("%H", now - 3 * 3600))
    if h >= 1 then
        equal(L.When(now - 3 * 3600, now), "heute " .. (h - 1) .. "–" .. h .. " Uhr")
    end
    check(L.When(now - 30 * 3600, now):find("Uhr", 1, true), L.When(now - 30 * 3600, now))
    check(L.When(now - 10 * 86400, now):match("^%d%d%.%d%d%. "), L.When(now - 10 * 86400, now))
    -- nur auf den Tag bekannt: keine Uhrzeit vortäuschen
    equal(L.When(now - 10 * 86400, now, "d"), w.env.date("%d.%m.", now - 10 * 86400))
    noErrors(w)
end)

test("Gildenbank-Protokoll: Entnahme für eine Anfrage zeigt, für wen und wofür", function()
    local w = Welt()
    local now = w.env.time()
    w.ns.db.guildbank.records["r1"] = { kind = "R", id = "r1", who = "Beta Lux", created = now - 5 * 3600, updated = now - 1800,
        item = "item:8170::::::::60:::::", name = "Unverwüstliches Leder", quality = 1, qty = 20, note = "für den Raid Mittwoch",
        st = "versandt", by = "Anna Sturmwind" }
    Bank(w, { { { "withdraw", "Anna Sturmwind", LEATHER, 20, 1, nil, 0, 0, 0, 2 }, { "withdraw", "Anna Sturmwind", LEATHER, 5, 1, nil, 0, 0, 0, 3 } } }, {})
    Open(w)
    local items = w.ns.GuildBankLog:Items()
    equal(#items, 2)
    check(items[1].req and items[1].req.note == "für den Raid Mittwoch", "Anfrage nicht verknüpft")
    check(not items[2].req, "zu viel verknüpft") -- mehr als angefragt
    w.ns.UI:Show("gildenbank")
    local p = w.ns.UI.panels.gildenbank
    p.view = "protokoll"
    p:Refresh()
    local found
    for _, row in ipairs(p.logList.rows) do
        if row:IsShown() and row.cols.name:GetText():find("für Beta Lux: „für den Raid Mittwoch“", 1, true) then found = true end
    end
    check(found, "Kommentar fehlt in der Liste")
    w:call(p.logList.onClick, {}, items[1])
    check(p.det.info:GetText():find("Für die Anfrage von Beta Lux", 1, true), p.det.info:GetText())
    noErrors(w)
end)

test("Gildenbank-Protokoll: gleiche Bewegung, von Charakteren mit anderer Stufe gelesen, zählt nur einmal", function()
    local w = Welt()
    local L = w.ns.GuildBankLog
    local BAG60 = "|cffffffff|Hitem:5763::::::::60:::::|h[Rote Wolltasche]|h|r"
    local BAG23 = "|cffffffff|Hitem:5763::::::::23:::::|h[Rote Wolltasche]|h|r"
    local logs = { { { "deposit", "Yuuki Lutschkiesel", BAG60, 1, 1, nil, 0, 0, 0, 3 }, { "deposit", "Yuuki Lutschkiesel", BAG60, 1, 1, nil, 0, 0, 0, 3 } } }
    Bank(w, logs, {})
    Open(w)
    equal(#L:Items(), 2)
    -- derselbe Spieler auf einem Twink mit Stufe 23 liest dasselbe Protokoll
    logs[1] = { { "deposit", "Yuuki Lutschkiesel", BAG23, 1, 1, nil, 0, 0, 0, 3 }, { "deposit", "Yuuki Lutschkiesel", BAG23, 1, 1, nil, 0, 0, 0, 3 } }
    Open(w)
    equal(#L:Items(), 2)
    -- und von einem anderen Spieler geschickt
    equal(L:Receive(L:Encode(L:Items())), 0)
    noErrors(w)
end)

test("Gildenbank-Protokoll: Doppelte aus älteren Versionen werden einmalig entfernt", function()
    local w = Welt()
    local L = w.ns.GuildBankLog
    local now = w.env.time()
    local function E(item, t) return { kind = "deposit", who = "Yuuki Lutschkiesel", item = item, name = "Rote Wolltasche", count = 1, tab = 1, t = t,
        sig = "alt|" .. item } end
    local db = L.DB()
    db.v = nil
    db.tabs[1] = {
        E("item:5763::::::::60:::::", now - 3 * 3600), E("item:5763::::::::60:::::", now - 3 * 3600), E("item:5763::::::::60:::::", now - 3 * 3600),
        E("item:5763::::::::23:::::", now - 3 * 3600), E("item:5763::::::::23:::::", now - 3 * 3600),
        E("item:5763::::::::41:::::", now - 2 * 3600),
    }
    L:Migrate()
    equal(#L:Items(), 3) -- drei echte Einlagerungen, der Rest doppelt
    equal(db.v, 3)
    noErrors(w)
end)

test("Gildenbank-Protokoll: Name mit oder ohne Realm zählt als dieselbe Bewegung", function()
    local w = Welt()
    local L = w.ns.GuildBankLog
    Bank(w, { { { "withdraw", "Alpha Elternabend", LEATHER, 1, 1, nil, 0, 0, 0, 1 } } }, { { "deposit", "Alpha Elternabend", 500, 0, 0, 0, 1 } })
    Open(w)
    equal(#L:Items(), 1)
    local items = L:Items()
    local copy = { { tab = 1, t = items[1].t, kind = "withdraw", who = "Alpha Elternabend-WoWForever", item = items[1].item, name = items[1].name, count = 1, from = 1 } }
    copy[1].sig = L.ItemEntrySig(copy[1])
    equal(L:Receive(L:Encode(copy)), 0)
    -- alte Daten mit Realm-Doppel werden beim Umstellen bereinigt
    local db = L.DB()
    table.insert(db.tabs[1], { tab = 1, t = items[1].t, kind = "withdraw", who = "Alpha Elternabend-WoWForever", item = items[1].item, name = items[1].name, count = 1, from = 1, sig = "alt" })
    table.insert(db.money, { t = L:Money()[1].t, kind = "deposit", who = "Alpha Elternabend-WoWForever", amount = 500, sig = "alt" })
    db.v = 2
    L:Migrate()
    equal(#L:Items(), 1)
    equal(#L:Money(), 1)
    noErrors(w)
end)

test("Gildenbank-Protokoll: Entnahme zeigt, wer es eingelagert hatte – Einlagerung, wer es geholt hat", function()
    local w = Welt()
    -- neueste zuerst: Anna holt 25 (vor 2 Std), Anna legt 10 ein (vor 4 Std), Beta legt 20 ein (vor 5 Std)
    Bank(w, { { { "withdraw", "Anna Sturmwind", LEATHER, 25, 1, nil, 0, 0, 0, 2 },
                { "deposit", "Anna Sturmwind", LEATHER, 10, 1, nil, 0, 0, 0, 4 },
                { "deposit", "Beta Lux", LEATHER, 20, 1, nil, 0, 0, 0, 5 } },
              { { "withdraw", "Beta Lux", FLASK, 2, 2, nil, 0, 0, 0, 1 } } }, {})
    Open(w)
    local L = w.ns.GuildBankLog
    local function find(kind, who, item)
        for _, e in ipairs(L:Items()) do if e.kind == kind and e.who:find(who, 1, true) and e.name == item then return e end end
    end
    local take = find("withdraw", "Anna", "Unverwüstliches Leder")
    local parts, unknown = L:Trace(take)
    equal(#parts, 2)
    equal(parts[1].n, 20, "zuerst Betas Leder")
    equal(parts[2].n, 5)
    equal(unknown, 0)
    local _, before = L:Trace(find("withdraw", "Beta", "Fläschchen der Titanen"))
    equal(before, 2, "Fläschchen lag schon vorher in der Bank")

    w.ns.UI:Show("gildenbank")
    local p = w.ns.UI.panels.gildenbank
    p.view = "protokoll"
    p:Refresh()
    check(p.det.info:GetText():find("Entnahme", 1, true), p.det.info:GetText())
    w:call(p.logList.onClick, {}, take)
    local info = p.det.info:GetText()
    check(info:find("Eingelagert hatte es", 1, true) and info:find("20x  |cfff3dc9aBeta Lux", 1, true), info)
    w:call(p.logList.onClick, {}, find("deposit", "Anna", "Unverwüstliches Leder"))
    info = p.det.info:GetText()
    check(info:find("Geholt hat es", 1, true) and info:find("5x  |cfff3dc9aAnna Sturmwind", 1, true) and info:find("5x  |cffc8beadnoch in der Bank", 1, true), info)
    w:call(p.logList.onClick, {}, find("withdraw", "Beta", "Fläschchen der Titanen"))
    check(p.det.info:GetText():find("vor Beginn des Protokolls", 1, true), p.det.info:GetText())

    -- Filter: nur rein, nur raus, wieder alle
    local function rows()
        local n = 0
        for _, row in ipairs(p.logList.rows) do if row:IsShown() and row.data then n = n + 1 end end
        return n
    end
    equal(rows(), 4)
    check(p.dirButton:IsShown(), "Filterknopf fehlt")
    w:call(p.dirButton:GetScript("OnClick"), p.dirButton)
    equal(rows(), 2, "nur rein")
    w:call(p.dirButton:GetScript("OnClick"), p.dirButton)
    equal(rows(), 2, "nur raus")
    w:call(p.dirButton:GetScript("OnClick"), p.dirButton)
    equal(rows(), 4, "alle")
    p.view = "bestand"
    p:Refresh()
    check(not p.dirButton:IsShown(), "Filterknopf im Bestand")
    noErrors(w)
end)
