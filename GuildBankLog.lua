-- Elternabend: Gildenbank-Protokoll – Gegenstände und Gold übersichtlich, für die ganze Gilde
--
-- Das Spiel zeigt pro Fach nur die letzten 25 Bewegungen, ohne genaue Uhrzeit („vor 3 Stunden“) und Fach für Fach –
-- und nur, wer das Recht dazu hat. Wer mit Addon die Gildenbank öffnet und das Protokoll sehen darf, dessen Addon
-- liest alle Protokolle (Fächer und Gold), merkt sie sich und gibt Neues an die Gilde weiter. So wächst eine lange
-- Liste über alle Fächer, und alle mit Addon sehen sie (wir sind transparent).
-- Zusammenführen: gleicher Eintrag (Art, Wer, Was, Menge, Fach) mit passender Zeit zählt einmal; mehrere gleiche
-- Bewegungen werden einzeln gepaart. Die Zeit ist so genau wie im Spiel (Stunde, bei älteren Einträgen Tag oder Monat).
--   BLOG   <Daten>         neue Einträge (GUILD) oder Antwort auf BLOGQ (WHISPER), per SendLarge
--   BLOGQ  id^seit         „Schickt mir alles seit …“ (GUILD)
--   BLOGA  id              „Ich antworte schon“
-- Daten: Zeilen mit „~“ getrennt, Felder mit „^“:
--   H^Kontostand^Zeit^Fachnamen (mit „|“)
--   I^Fach^Zeit^Art^Wer^Gegenstand^Name^Menge^von^nach^Anfrage-Wer^Anfrage-Text
--   G^Zeit^Art^Wer^Betrag
local _, ns = ...

local Log = {}
ns.GuildBankLog = Log
local Clean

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
    if not next(db.tabs) and not db.money[1] then db.v = db.v or 3 end -- neu: gleich aktuelles Format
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

-- Kennung eines Gegenstands fürs Zusammenführen: Gegenstands-ID und Zufallswert („… des Bären“).
-- Nicht der ganze Itemstring – der enthält Stufe und Spezialisierung dessen, der das Protokoll liest,
-- und wäre bei jedem Charakter anders (dann doppelte Einträge).
function Log.ItemSig(item)
    item = tostring(item or "")
    local id, suffix = item:match("item:(%-?%d+):[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([%-%d]*)")
    if not id then id = item:match("item:(%-?%d+)") end
    return (id or item) .. ":" .. (suffix or "")
end

-- Wer: ohne Realm und Groß-/Kleinschreibung – je nach Client steht „Name“ oder „Name-Realm“ im Protokoll
local function WhoSig(who)
    return ns.Lower(ns.ShortName(tostring(who or "?")) or "?")
end

local function ItemEntrySig(e)
    return table.concat({ e.kind, WhoSig(e.who), Log.ItemSig(e.item), e.count, tostring(e.from), tostring(e.to) }, "|")
end

local function MoneyEntrySig(e)
    return table.concat({ e.kind, WhoSig(e.who), e.amount }, "|")
end
Log.ItemEntrySig = ItemEntrySig

function Log.ItemName(link)
    return tostring(link or ""):match("|h%[(.-)%]|h") or "?"
end

-- Wie weit dürfen die Zeiten desselben Eintrags auseinanderliegen? (so grob, wie das Spiel sie angibt)
local function Tolerance(t, now)
    local age = now - t
    if age < 20 * 3600 then return 3 * 3600 end
    if age < 25 * 86400 then return 27 * 3600 end
    return 33 * 86400
end

-- Einträge übernehmen: Jeder neue Eintrag sucht seinen Zwilling (gleiche Kennung, passende Zeit, noch nicht gepaart);
-- ohne Zwilling kommt er dazu. Liefert die hinzugekommenen Einträge.
function Log.Absorb(list, incoming, max)
    local now, paired, added, bySig = time(), {}, {}, {}
    for _, e in ipairs(list) do
        bySig[e.sig] = bySig[e.sig] or {}
        table.insert(bySig[e.sig], e)
    end
    for _, x in ipairs(incoming) do
        local tol, best, bestD = Tolerance(x.t, now), nil, nil
        for _, e in ipairs(bySig[x.sig] or {}) do
            if not paired[e] then
                local dd = math.abs(e.t - x.t)
                if dd <= tol and (not best or dd < bestD) then best, bestD = e, dd end
            end
        end
        x.slack = nil
        if best then
            paired[best] = true
            if x.req and not best.req then best.req = x.req end
            -- genauere Zeit übernehmen (auf die Stunde statt nur auf den Tag)
            if best.prec == "d" and not x.prec then best.t, best.prec = x.t, nil end
        else
            table.insert(list, x)
            paired[x] = true
            added[#added + 1] = x
        end
    end
    if #added > 0 then
        table.sort(list, function(a, b) return a.t < b.t end)
        while #list > (max or MAX_ITEMS) do table.remove(list, 1) end
    end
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
    if not GetNumGuildBankTransactions or not GetGuildBankTransaction then return {} end
    local n = GetNumGuildBankTransactions(tab) or 0
    local now, fresh = time(), {}
    for i = 1, n do
        local kind, who, link, count, tab1, tab2, y, mo, d, h = GetGuildBankTransaction(tab, i)
        if kind then
            local age, slack = Log.Age(y, mo, d, h)
            local e = { t = now - age, slack = slack, prec = slack > 3 * 3600 and "d" or nil, kind = kind, who = who or "?", item = ItemKey(link),
                name = Log.ItemName(link), count = tonumber(count) or 1, tab = tab, from = tonumber(tab1), to = tonumber(tab2) }
            e.sig = ItemEntrySig(e)
            fresh[#fresh + 1] = e
        end
    end
    local db = DB()
    db.tabs[tab] = db.tabs[tab] or {}
    return Log.Absorb(db.tabs[tab], Ordered(fresh), MAX_ITEMS)
end

function Log:ReadMoney()
    if not GetNumGuildBankMoneyTransactions or not GetGuildBankMoneyTransaction then return {} end
    local n = GetNumGuildBankMoneyTransactions() or 0
    local now, fresh = time(), {}
    for i = 1, n do
        local kind, who, amount, y, mo, d, h = GetGuildBankMoneyTransaction(i)
        if kind then
            local age, slack = Log.Age(y, mo, d, h)
            local e = { t = now - age, slack = slack, prec = slack > 3 * 3600 and "d" or nil, kind = kind, who = who or "?", amount = tonumber(amount) or 0 }
            e.sig = MoneyEntrySig(e)
            fresh[#fresh + 1] = e
        end
    end
    return Log.Absorb(DB().money, Ordered(fresh), MAX_MONEY)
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
            for _, q in ipairs(reqs) do
                -- von anderen ohne Anfrage-ID geschickt: über Empfänger, Gegenstand und Text zuordnen
                local same = e.req.id and q.r.id == e.req.id
                    or not e.req.id and q.id == ns.Market.ItemID(e.item) and ns.SameName(q.r.who, e.req.who) and (q.r.note or "") == (e.req.note or "")
                if same then
                    q.left = q.left - e.count
                    break
                end
            end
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
    if not ns.GuildBank.bankOpen then return end
    local db = DB()
    local new = {}
    for tab = 1, (GetNumGuildBankTabs and GetNumGuildBankTabs() or 0) do
        local name = GetGuildBankTabInfo and GetGuildBankTabInfo(tab)
        if name and name ~= "" then db.tabNames[tab] = Clean(name, 40) end
        for _, e in ipairs(self:ReadTab(tab)) do new[#new + 1] = e end
    end
    for _, e in ipairs(self:ReadMoney()) do new[#new + 1] = e end
    if GetGuildBankMoney then
        local money = tonumber(GetGuildBankMoney())
        if money and money > 0 then db.balance = { money = money, t = time() } end
    end
    db.read = time()
    self:Annotate()
    self:Prune()
    if #new > 0 then self:Share(new) end
    ns:Fire("GUILDBANK_UPDATE")
end

-- Weitergeben ------------------------------------------------------------------------------------------------
function Clean(s, max)
    s = tostring(s or ""):gsub("[%^~|\r\n\t]", " ")
    if max and #s > max then s = s:sub(1, max):gsub("[\192-\255][\128-\191]*$", "") end
    return s
end

function Log:Encode(list)
    local db, out = DB(), {}
    local names = {}
    for tab = 1, 8 do names[tab] = Clean(db.tabNames[tab] or "", 40) end
    out[1] = table.concat({ "H", db.balance and db.balance.money or 0, db.balance and db.balance.t or 0, table.concat(names, "|") }, "^")
    for _, e in ipairs(list) do
        if e.amount then
            out[#out + 1] = table.concat({ "G", e.t, e.kind, Clean(e.who, 50), e.amount, e.prec or "" }, "^")
        else
            out[#out + 1] = table.concat({ "I", e.tab, e.t, e.kind, Clean(e.who, 50), Clean(e.item, 80), Clean(e.name, 80), e.count,
                e.from or "", e.to or "", e.req and Clean(e.req.who, 50) or "", e.req and Clean(e.req.note, 80) or "",
                e.req and Clean(e.req.id or "", 20) or "", e.prec or "" }, "^")
        end
    end
    return table.concat(out, "~")
end

local function Split(line)
    local f = {}
    for field in (line .. "^"):gmatch("([^%^]*)%^") do f[#f + 1] = field end
    return f
end

function Log:Decode(data)
    local items, money, head = {}, {}, nil
    for line in tostring(data or ""):gmatch("[^~]+") do
        local f = Split(line)
        if f[1] == "H" then
            head = { money = tonumber(f[2]), t = tonumber(f[3]), names = {} }
            local i = 0
            for name in ((f[4] or "") .. "|"):gmatch("([^|]*)|") do
                i = i + 1
                if name ~= "" then head.names[i] = name end
            end
        elseif f[1] == "I" and tonumber(f[2]) and tonumber(f[3]) and f[4] ~= "" then
            local e = { tab = tonumber(f[2]), t = tonumber(f[3]), kind = f[4], who = f[5], item = f[6], name = f[7],
                count = tonumber(f[8]) or 1, from = tonumber(f[9]), to = tonumber(f[10]) }
            if f[11] and f[11] ~= "" then e.req = { who = f[11], note = f[12] or "", id = (f[13] ~= "" and f[13]) or nil } end
            if f[14] == "d" then e.prec = "d" end
            e.sig = ItemEntrySig(e)
            items[#items + 1] = e
        elseif f[1] == "G" and tonumber(f[2]) and f[3] ~= "" then
            local e = { t = tonumber(f[2]), kind = f[3], who = f[4], amount = tonumber(f[5]) or 0, prec = f[6] == "d" and "d" or nil }
            e.sig = MoneyEntrySig(e)
            money[#money + 1] = e
        end
    end
    return items, money, head
end

-- Übernehmen, was andere geschickt haben
function Log:Receive(data)
    local items, money, head = self:Decode(data)
    local db = DB()
    if head then
        for tab, name in pairs(head.names) do db.tabNames[tab] = name end
        if head.money and head.money > 0 and head.t and head.t > ((db.balance and db.balance.t) or 0) and head.t <= time() + 300 then
            db.balance = { money = head.money, t = head.t }
        end
    end
    local byTab, added = {}, 0
    for _, e in ipairs(items) do
        byTab[e.tab] = byTab[e.tab] or {}
        table.insert(byTab[e.tab], e)
    end
    for tab, list in pairs(byTab) do
        table.sort(list, function(a, b) return a.t < b.t end)
        db.tabs[tab] = db.tabs[tab] or {}
        added = added + #Log.Absorb(db.tabs[tab], list, MAX_ITEMS)
    end
    table.sort(money, function(a, b) return a.t < b.t end)
    added = added + #Log.Absorb(db.money, money, MAX_MONEY)
    if added > 0 then
        self:Annotate()
        ns:Fire("GUILDBANK_UPDATE")
    end
    return added
end

function Log:Share(list, channel, target)
    if not IsInGuild() or not ns.Info:AtHome() then return end
    local data = self:Encode(list)
    ns.WhenChatFree(function() ns.Comm:SendLarge("BLOG", data, channel or "GUILD", target) end)
end

-- Neuester bekannter Eintrag
function Log:Newest()
    local newest = 0
    for _, list in pairs(DB().tabs) do if list[#list] and list[#list].t > newest then newest = list[#list].t end end
    local m = DB().money
    if m[#m] and m[#m].t > newest then newest = m[#m].t end
    return newest
end

local SYNC_DAYS = 14
local SYNC_MAX = 400
Log.answered = {}

-- Nach dem Einloggen: „Schickt mir, was ich noch nicht habe“ (ab dem neuesten bekannten Eintrag, mit Überlappung)
function Log:RequestSync()
    if not IsInGuild() or not ns.Info:AtHome() then return end
    local now = time()
    local since = math.max(now - SYNC_DAYS * 86400, self:Newest() - 2 * 86400)
    local id = string.format("%x", math.random(0, 16777215))
    ns.WhenChatFree(function() ns.Comm:Send("BLOGQ", id .. "^" .. since, "GUILD") end)
end

function Log:Answer(sender, id, since)
    if not ns.Info:AtHome() then return end
    since = math.max(tonumber(since) or 0, time() - SYNC_DAYS * 86400)
    local list = {}
    for _, e in ipairs(self:Items(function(e) return e.t >= since end)) do list[#list + 1] = e end
    for _, e in ipairs(self:Money(function(e) return e.t >= since end)) do list[#list + 1] = e end
    if #list == 0 then return end
    table.sort(list, function(a, b) return a.t > b.t end)
    while #list > SYNC_MAX do table.remove(list) end
    C_Timer.After(1.5 + math.random() * 6, function()
        if Log.answered[id] then return end
        Log.answered[id] = true
        ns.Comm:Send("BLOGA", id, "GUILD")
        Log:Share(list, "WHISPER", sender)
    end)
end

ns.Comm.handlers.BLOG = function(sender, parts)
    local data = ns.Comm:Assemble(sender, parts)
    if data and ns.Members:Find(sender) then Log:Receive(data) end
end
ns.Comm.handlers.BLOGQ = function(sender, parts)
    local id, since = tostring(parts[2] or ""):match("^(%w+)%^(%d+)$")
    if id and ns.Members:Find(sender) and not ns.SameName(sender, ns.UnitFullName("player")) then Log:Answer(sender, id, since) end
end
ns.Comm.handlers.BLOGA = function(_, parts)
    if parts[2] then Log.answered[parts[2]] = true end
end

function Log:Query()
    if not QueryGuildBankLog then return end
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

-- Woher kam eine Entnahme, wohin ging eine Einlagerung? Das Spiel merkt sich das nicht – das Addon schätzt es:
-- Was zuerst eingelagert wurde, geht zuerst wieder raus (gleicher Gegenstand, alle Fächer, Verschieben zählt nicht).
-- Rückgabe: { {who, n, t}, … } und die Stückzahl, die vor Beginn des Protokolls schon in der Bank lag (nur bei Entnahmen).
function Log:Trace(sel)
    if not sel or (sel.kind ~= "deposit" and sel.kind ~= "withdraw") then return {}, 0 end
    local list = self:Items(function(x) return x.item == sel.item and (x.kind == "deposit" or x.kind == "withdraw") end)
    -- aufsteigend; zur selben Zeit (Stundengenauigkeit) erst einlagern, dann entnehmen
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        if a.kind ~= b.kind then return a.kind == "deposit" end
        return false
    end)
    local queue, head = {}, 1
    local parts, unknown = {}, 0
    for _, x in ipairs(list) do
        if x.kind == "deposit" then
            queue[#queue + 1] = { e = x, left = x.count }
        else
            local need = x.count
            while need > 0 and queue[head] do
                local q = queue[head]
                local n = math.min(need, q.left)
                q.left, need = q.left - n, need - n
                if x == sel then parts[#parts + 1] = { who = q.e.who, n = n, t = q.e.t } end
                if q.e == sel then parts[#parts + 1] = { who = x.who, n = n, t = x.t } end
                if q.left == 0 then head = head + 1 end
            end
            if x == sel then unknown = need end
        end
    end
    -- gleiche Person zusammenfassen
    local merged, by = {}, {}
    for _, s in ipairs(parts) do
        local key = ns.ShortName(s.who)
        if by[key] then by[key].n = by[key].n + s.n else by[key] = { who = s.who, n = s.n, t = s.t }; merged[#merged + 1] = by[key] end
    end
    return merged, unknown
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
-- Uhrzeit wie in der Chronik – so genau, wie das Spiel sie hergibt: Es nennt das Alter auf die Stunde
-- („vor 3 Std“), die Bewegung war also in der Stunde davor. „heute 13–14 Uhr“, „gestern 20–21 Uhr“, „05.12. 13–14 Uhr“
function Log.When(t, now, prec)
    now = now or time()
    -- zuerst gelesen, als das Spiel nur noch „vor x Tagen“ sagte: nur der Tag
    if prec == "d" then
        if date("%Y%m%d", t) == date("%Y%m%d", now) then return "heute" end
        if date("%Y%m%d", t) == date("%Y%m%d", now - 86400) then return "gestern" end
        return date("%d.%m.", t)
    end
    local from = t - 3600
    local hours = string.format("%d–%d Uhr", tonumber(date("%H", from)), tonumber(date("%H", t)))
    if date("%H", t) == "00" then hours = string.format("%d–24 Uhr", tonumber(date("%H", from))) end
    local day = date("%Y%m%d", from)
    if day == date("%Y%m%d", now) then return "heute " .. hours end
    if day == date("%Y%m%d", now - 86400) then return "gestern " .. hours end
    if now - t > 300 * 86400 then return date("%d.%m.%y", from) end
    return date("%d.%m.", from) .. " " .. hours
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

-- Einmalig (Version 3): Doppelte aus früheren Versionen entfernen – Itemstring mit Stufe des Lesers, Name mit/ohne Realm – dort hing die Stufe des Lesers am Gegenstand,
-- dieselbe Bewegung kam also von jedem Charakter einmal. Gleiche Lesart (gleicher Itemstring) bleibt einzeln
-- (echte Mehrfach-Bewegungen), verschiedene Lesarten werden gepaart. Anfrage-Verknüpfungen werden neu gesetzt.
function Log:Migrate()
    local db = DB()
    if (db.v or 1) >= 3 then return end
    for tab, list in pairs(db.tabs) do
        local groups, order = {}, {}
        for _, e in ipairs(list) do
            local key = (e.item or "") .. "|" .. tostring(e.who)
            if not groups[key] then groups[key] = {}; table.insert(order, key) end
            e.sig = ItemEntrySig(e)
            e.req = nil
            table.insert(groups[key], e)
        end
        table.sort(order, function(a, b) return #groups[a] > #groups[b] end)
        local fresh = {}
        for _, key in ipairs(order) do
            table.sort(groups[key], function(a, b) return a.t < b.t end)
            Log.Absorb(fresh, groups[key], MAX_ITEMS)
        end
        db.tabs[tab] = fresh
    end
    -- Gold genauso: verschiedene Schreibweisen des Namens paaren
    local mgroups, morder = {}, {}
    for _, e in ipairs(db.money) do
        local key = tostring(e.who)
        if not mgroups[key] then mgroups[key] = {}; table.insert(morder, key) end
        e.sig = MoneyEntrySig(e)
        table.insert(mgroups[key], e)
    end
    table.sort(morder, function(a, b) return #mgroups[a] > #mgroups[b] end)
    local money = {}
    for _, key in ipairs(morder) do
        table.sort(mgroups[key], function(a, b) return a.t < b.t end)
        Log.Absorb(money, mgroups[key], MAX_MONEY)
    end
    db.money = money
    db.v = 3
    self:Annotate()
end

ns:Listen("INIT", function()
    Log:Migrate()
    Log:Prune()
end)

ns:On("PLAYER_LOGIN", function()
    C_Timer.After(60 + math.random() * 30, function() Log:RequestSync() end)
end)
