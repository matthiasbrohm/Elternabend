-- Elternabend: Gildenbank-Protokoll für die Leitung – Gegenstände und Gold übersichtlich
--
-- Das Spiel zeigt pro Fach nur die letzten 25 Bewegungen, ohne genaue Uhrzeit („vor 3 Stunden“) und Fach für Fach.
-- Wer aus der Leitung die Gildenbank öffnet, dessen Addon liest alle Protokolle (Fächer und Gold) und merkt sie
-- sich – so wächst eine lange Liste, über alle Fächer, mit Summen pro Person.
-- Zusammenführen: Das neue Protokoll überlappt mit dem Ende des gemerkten; doppelte Einträge fallen weg.
-- Die Zeit ist so genau wie im Spiel (Stunde, bei älteren Einträgen Tag oder Monat).
local _, ns = ...

local Log = {}
ns.GuildBankLog = Log

local MAX_ITEMS = 1500   -- Einträge Gegenstände (alle Fächer zusammen)
local MAX_MONEY = 800    -- Einträge Gold
local KEEP_DAYS = 180

local function DB()
    local db = ns.db.banklog
    if type(db) ~= "table" then
        db = {}
        ns.db.banklog = db
    end
    db.tabs = db.tabs or {}     -- [Fach] = { Einträge, älteste zuerst }
    db.money = db.money or {}
    db.tabNames = db.tabNames or {}
    return db
end
Log.DB = DB

-- „vor x Jahren/Monaten/Tagen/Stunden“ in Sekunden – und wie ungenau das ist
function Log.Age(year, month, day, hour)
    year, month, day, hour = tonumber(year) or 0, tonumber(month) or 0, tonumber(day) or 0, tonumber(hour) or 0
    local age = year * 365 * 86400 + month * 30 * 86400 + day * 86400 + hour * 3600
    local slack = (year > 0 or month > 0) and 32 * 86400 or day > 0 and 26 * 3600 or 2 * 3600
    return age, slack
end

local function ItemKey(link)
    return tostring(link or ""):match("|H(item:[%-%d:]+)") or tostring(link or "")
end

function Log.ItemName(link)
    return tostring(link or ""):match("|h%[(.-)%]|h") or "?"
end

-- Neue Einträge an die gemerkten anhängen: längste Überlappung zwischen Ende der Liste und Anfang der neuen
function Log.Merge(list, fresh, max)
    local n, m = #list, #fresh
    local best = 0
    for k = math.min(n, m), 1, -1 do
        local ok = true
        for i = 1, k do
            local a, b = list[n - k + i], fresh[i]
            if a.sig ~= b.sig or math.abs(a.t - b.t) > (b.slack or 7200) + 3600 then ok = false; break end
        end
        if ok then best = k; break end
    end
    local added = 0
    for i = best + 1, m do
        local e = fresh[i]
        e.slack = nil
        table.insert(list, e)
        added = added + 1
    end
    while #list > (max or MAX_ITEMS) do table.remove(list, 1) end
    return added
end

-- Ins Spiel: Index 1 ist die neueste Bewegung. Nach Zeit sortieren, falls das anders ist; älteste zuerst.
local function Ordered(fresh)
    if #fresh > 1 and fresh[1].t >= fresh[#fresh].t then
        local out = {}
        for i = #fresh, 1, -1 do out[#out + 1] = fresh[i] end
        return out
    end
    return fresh
end

function Log:ReadTab(tab)
    if not GetNumGuildBankTransactions or not GetGuildBankTransaction then return 0 end
    local n = GetNumGuildBankTransactions(tab) or 0
    local now, fresh = time(), {}
    for i = 1, n do
        local kind, who, link, count, tab1, tab2, y, mo, d, h = GetGuildBankTransaction(tab, i)
        if kind then
            local age, slack = Log.Age(y, mo, d, h)
            local e = { t = now - age, slack = slack, kind = kind, who = who or "?", item = ItemKey(link),
                name = Log.ItemName(link), count = tonumber(count) or 1, tab = tab, from = tonumber(tab1), to = tonumber(tab2) }
            e.sig = table.concat({ kind, e.who, e.item, e.count, tostring(tab1), tostring(tab2) }, "|")
            fresh[#fresh + 1] = e
        end
    end
    local db = DB()
    db.tabs[tab] = db.tabs[tab] or {}
    return Log.Merge(db.tabs[tab], Ordered(fresh), MAX_ITEMS)
end

function Log:ReadMoney()
    if not GetNumGuildBankMoneyTransactions or not GetGuildBankMoneyTransaction then return 0 end
    local n = GetNumGuildBankMoneyTransactions() or 0
    local now, fresh = time(), {}
    for i = 1, n do
        local kind, who, amount, y, mo, d, h = GetGuildBankMoneyTransaction(i)
        if kind then
            local age, slack = Log.Age(y, mo, d, h)
            local e = { t = now - age, slack = slack, kind = kind, who = who or "?", amount = tonumber(amount) or 0 }
            e.sig = table.concat({ kind, e.who, e.amount }, "|")
            fresh[#fresh + 1] = e
        end
    end
    return Log.Merge(DB().money, Ordered(fresh), MAX_MONEY)
end

-- Entnahmen mit Anfragen verknüpfen: Holt die Leitung einen angefragten Gegenstand heraus, steht im Protokoll,
-- für wen und wofür. Passend = gleicher Gegenstand, Anfrage freigegeben oder verschickt, Entnahme zwischen Anfrage
-- und letzter Änderung (mit der Ungenauigkeit der Spielzeiten), insgesamt nicht mehr als die angefragte Menge.
function Log:Annotate()
    local reqs = {}
    for _, r in pairs(ns.db.guildbank and ns.db.guildbank.records or {}) do
        if r.kind == "R" and (r.st == "frei" or r.st == "versandt") then
            reqs[#reqs + 1] = { r = r, id = ns.Market.ItemID(r.item), left = tonumber(r.qty) or 1 }
        end
    end
    if #reqs == 0 then return end
    local items = self:Items(function(e) return e.kind == "withdraw" end)
    -- schon verknüpfte Mengen abziehen
    for _, e in ipairs(items) do
        if e.req then
            for _, q in ipairs(reqs) do if q.r.id == e.req.id then q.left = q.left - e.count end end
        end
    end
    -- erst genau passende Mengen, dann Teilmengen (geteilte Stapel); älteste zuerst
    for pass = 1, 2 do
        for i = #items, 1, -1 do
            local e = items[i]
            if not e.req then
                local id, best = ns.Market.ItemID(e.item), nil
                for _, q in ipairs(reqs) do
                    if q.id == id and (pass == 1 and q.left == e.count or pass == 2 and q.left >= e.count) and e.t >= q.r.created - 3 * 3600
                        and e.t <= (q.r.updated or q.r.created) + 3 * 3600 + 26 * 3600 then
                        if not best or q.r.created < best.r.created then best = q end
                    end
                end
                if best then
                    best.left = best.left - e.count
                    e.req = { id = best.r.id, who = best.r.who, note = best.r.note or "" }
                end
            end
        end
    end
end

function Log:ReadAll()
    if not ns.GuildBank.bankOpen or not ns.GuildBank:AmOfficer() then return end
    local db = DB()
    for tab = 1, (GetNumGuildBankTabs and GetNumGuildBankTabs() or 0) do
        local name = GetGuildBankTabInfo and GetGuildBankTabInfo(tab)
        if name and name ~= "" then db.tabNames[tab] = name end
        self:ReadTab(tab)
    end
    self:ReadMoney()
    if GetGuildBankMoney then
        local money = tonumber(GetGuildBankMoney())
        if money and money > 0 then db.balance = { money = money, t = time() } end
    end
    db.read = time()
    self:Annotate()
    self:Prune()
    ns:Fire("GUILDBANK_UPDATE")
end

function Log:Query()
    if not QueryGuildBankLog or not ns.GuildBank:AmOfficer() then return end
    local tabs = GetNumGuildBankTabs and GetNumGuildBankTabs() or 0
    for tab = 1, tabs do
        C_Timer.After(0.4 * tab, function() if ns.GuildBank.bankOpen then pcall(QueryGuildBankLog, tab) end end)
    end
    local moneyTab = (tonumber(MAX_GUILDBANK_TABS) or 6) + 1
    C_Timer.After(0.4 * (tabs + 1), function() if ns.GuildBank.bankOpen then pcall(QueryGuildBankLog, moneyTab) end end)
    -- Falls das Spiel kein Ereignis schickt: trotzdem lesen
    C_Timer.After(0.4 * (tabs + 1) + 2.5, function() Log:ReadAll() end)
end

function Log:Prune()
    local db, limit = DB(), time() - KEEP_DAYS * 86400
    local function Cut(list)
        while list[1] and list[1].t < limit do table.remove(list, 1) end
    end
    for _, list in pairs(db.tabs) do Cut(list) end
    Cut(db.money)
end

-- Für die Anzeige -----------------------------------------------------------------------------------------------

-- Alle Gegenstandsbewegungen, neueste zuerst; filter(e) optional
function Log:Items(filter)
    local out = {}
    for _, list in pairs(DB().tabs) do
        for _, e in ipairs(list) do
            if not filter or filter(e) then out[#out + 1] = e end
        end
    end
    table.sort(out, function(a, b) return a.t > b.t end)
    return out
end

function Log:Money(filter)
    local out = {}
    for _, e in ipairs(DB().money) do
        if not filter or filter(e) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.t > b.t end)
    return out
end

function Log:TabName(tab)
    return tab and (DB().tabNames[tab] or ("Fach " .. tab)) or ""
end

-- Gold rein (+) oder raus (−)?
Log.MONEY_IN = { deposit = true, depositSummary = true }
Log.MONEY_LABEL = { deposit = "Eingezahlt", withdraw = "Abgehoben", repair = "Reparatur", withdrawForTab = "Fach gekauft",
    buyTab = "Fach gekauft", depositSummary = "Einnahmen" }
Log.ITEM_LABEL = { deposit = "eingelagert", withdraw = "entnommen", move = "verschoben" }

function Log.Signed(e)
    return Log.MONEY_IN[e.kind] and e.amount or -e.amount
end

-- Summen pro Person seit „since“: { name, inn, out } – Gold in Kupfer, Gegenstände als Stückzahl
function Log:Totals(kind, since)
    local by = {}
    local list = kind == "money" and self:Money() or self:Items()
    for _, e in ipairs(list) do
        if e.t >= since and e.kind ~= "move" then
            local key = ns.ShortName(e.who)
            local s = by[key] or { name = e.who, inn = 0, out = 0, n = 0 }
            by[key] = s
            local v = kind == "money" and e.amount or e.count
            if (kind == "money" and Log.MONEY_IN[e.kind]) or e.kind == "deposit" then s.inn = s.inn + v else s.out = s.out + v end
            s.n = s.n + 1
        end
    end
    local out = {}
    for _, s in pairs(by) do out[#out + 1] = s end
    table.sort(out, function(a, b)
        if a.out ~= b.out then return a.out > b.out end
        return a.inn > b.inn
    end)
    return out
end

-- Was hat eine Person entnommen/eingelagert? { name, item, inn, out } je Gegenstand
function Log:PersonItems(who, since)
    local by = {}
    for _, e in ipairs(self:Items(function(e) return e.kind ~= "move" and e.t >= since and ns.SameName(e.who, who) end)) do
        local s = by[e.item] or { name = e.name, item = e.item, inn = 0, out = 0 }
        by[e.item] = s
        if e.kind == "deposit" then s.inn = s.inn + e.count else s.out = s.out + e.count end
    end
    local out = {}
    for _, s in pairs(by) do out[#out + 1] = s end
    table.sort(out, function(a, b) return (a.out + a.inn) > (b.out + b.inn) end)
    return out
end

-- 12g 34s 5c mit Münzsymbolen
function Log.Coins(copper)
    copper = math.floor(math.abs(tonumber(copper) or 0))
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
    if s > 0 then parts[#parts + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
    return table.concat(parts, " ")
end

-- „vor 3 Std“, „gestern 20 Uhr“, „12.11.“ – so genau, wie das Spiel es hergibt
function Log.When(t, now)
    now = now or time()
    local age = now - t
    if age < 3600 then return "vor < 1 Std" end
    if age < 24 * 3600 then return "vor " .. math.floor(age / 3600) .. " Std" end
    if age < 7 * 86400 then return "vor " .. math.floor(age / 86400) .. (age < 2 * 86400 and " Tag" or " Tagen") end
    return date("%d.%m.", t)
end

-- Events ------------------------------------------------------------------------------------------------------
pcall(ns.On, ns, "GUILDBANKLOG_UPDATE", function()
    if Log.readTimer then return end
    Log.readTimer = true
    C_Timer.After(0.5, function()
        Log.readTimer = nil
        Log:ReadAll()
    end)
end)

ns:Listen("INIT", function() Log:Prune() end)
