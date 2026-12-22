-- Elternabend: Gildenchronik für die Gildenleitung
--
-- Hält fest, was sich in der Gilde tut – nur bei Offizieren und Gildenleitung:
--   * Eintritte und Austritte (Vergleich der Gildenliste mit dem letzten gemerkten Stand)
--   * Rückkehrer: Spieler, die nach langer Pause (einstellbar, Standard 3 Monate) wieder online sind
--   * Rangänderungen und Charaktere, die Stufe 60 erreichen
-- Blizzards eigenes Gildenprotokoll (die letzten 100 Einträge) liefert dazu, wer eingeladen,
-- befördert oder entfernt hat – und füllt die Chronik beim ersten Start.
--
-- Gespeichert je Gilde in ns.db.guildlog[Gildenname]:
--   snapshot  key -> { name, rank, level, class, seen, joined, before }   (seen = zuletzt online, Zeitstempel;
--             joined = Eintritt; before = Eintritt unbekannt, aber vor diesem Zeitpunkt)
--   events    { t, type, name, class, … }  neueste zuerst
-- Die Chronik liegt nur auf dem eigenen Rechner; jeder Offizier führt seine eigene.
local _, ns = ...

local Log = {}
ns.GuildLog = Log

local MAX_EVENTS = 600
local MAX_LEVEL = 60
Log.THRESHOLDS = { 30, 60, 90, 180, 365 } -- Tage
Log.THRESHOLD_LABEL = { [30] = "1 Monat", [60] = "2 Monate", [90] = "3 Monate", [180] = "6 Monate", [365] = "1 Jahr" }

Log.TYPES = {
    join = { label = "Eintritt", color = "green" },
    leave = { label = "Austritt", color = "red" },
    back = { label = "Wieder da", color = "goldBright" },
    rank = { label = "Rang", color = "cream" },
    level = { label = "Stufe " .. MAX_LEVEL, color = "cream" },
    jubilee = { label = "Jubiläum", color = "goldBright" },
}

-- Jubiläen: so lange nach dem Eintritt gibt es einen Hinweis (danach jedes Jahr)
Log.MILESTONES = {
    { days = 30, label = "einem Monat" },
    { days = 100, label = "100 Tagen" },
    { days = 182, label = "einem halben Jahr" },
}
local JUBILEE_WINDOW = 7 -- Tage: so lange nach dem Stichtag wird ein verpasstes Jubiläum noch gemeldet

local function Store()
    local guild = IsInGuild() and GetGuildInfo("player")
    if not guild or guild == "" then return nil end
    local all = ns.db.guildlog
    all[guild] = all[guild] or { snapshot = {}, events = {}, since = time() }
    return all[guild]
end
Log.Store = Store

function Log:Active()
    return ns.UI and ns.UI:IsLeader() or false
end

function Log:Threshold()
    return ns.db.settings.inactiveDays or 90
end

function Log:NextThreshold()
    local cur, list = self:Threshold(), self.THRESHOLDS
    local nextValue = list[1]
    for i, v in ipairs(list) do
        if v == cur then nextValue = list[i % #list + 1] end
    end
    ns.db.settings.inactiveDays = nextValue
    ns:Fire("GUILDLOG_UPDATE")
end

-- „3 Tage“, „5 Wochen“, „4 Monate“, „1 Jahr 2 Monate“
-- dative = true: für „vor …“ und „nach …“ („vor 3 Tagen“, „nach 4 Monaten“)
function Log.Duration(seconds, dative)
    local text = Log.DurationText(seconds)
    if dative then text = text:gsub("Tage$", "Tagen"):gsub("Monate", "Monaten"):gsub("Jahre", "Jahren") end
    return text
end

function Log.DurationText(seconds)
    local days = math.floor((seconds or 0) / 86400)
    if days < 1 then
        local hours = math.floor((seconds or 0) / 3600)
        return hours <= 1 and "1 Stunde" or (hours .. " Stunden")
    end
    if days < 14 then return days == 1 and "1 Tag" or (days .. " Tage") end
    if days < 60 then return math.floor(days / 7) .. " Wochen" end
    if days < 365 then return math.floor(days / 30) .. " Monate" end
    local years, months = math.floor(days / 365), math.floor((days % 365) / 30)
    return (years == 1 and "1 Jahr" or (years .. " Jahre")) .. (months > 0 and (" " .. months .. (months == 1 and " Monat" or " Monate")) or "")
end

local function Add(store, e)
    table.insert(store.events, 1, e)
    while #store.events > MAX_EVENTS do table.remove(store.events) end
end

-- Blizzards Gildenprotokoll ---------------------------------------------------------------
-- Liefert { type, who, by, rank, t } – neueste zuerst. Die Zeit ist nur „vor X Tagen/Stunden“.
function Log:BlizzardLog()
    local out = {}
    if not (GetNumGuildEvents and GetGuildEventInfo) then return out end
    local ok, n = pcall(GetNumGuildEvents)
    if not ok or type(n) ~= "number" then return out end
    for i = n, 1, -1 do
        local okInfo, kind, p1, p2, rank, year, month, day, hour = pcall(GetGuildEventInfo, i)
        if okInfo and kind and not ns.IsSecret(kind) and not ns.IsSecret(p1) then
            local ago = ((year or 0) * 365 + (month or 0) * 30 + (day or 0)) * 86400 + (hour or 0) * 3600
            local e = { type = kind, t = time() - ago, rank = rank }
            if kind == "join" or kind == "quit" then
                e.who = p1
            else
                e.by, e.who = p1, p2 -- invite, promote, demote, remove: p1 handelt, p2 ist betroffen
            end
            if e.who then table.insert(out, e) end
        end
    end
    return out
end

function Log:RequestBlizzardLog()
    if QueryGuildEventLog then pcall(QueryGuildEventLog) end
end

-- Zu einem Ereignis den passenden Eintrag aus Blizzards Protokoll suchen (wer hat es getan?)
local MATCH = {
    join = { invite = true },
    leave = { quit = true, remove = true },
    rank = { promote = true, demote = true },
}
local function Enrich(e, blizz)
    if e.by or e.how or not MATCH[e.type] then return false end
    for _, b in ipairs(blizz) do
        -- Das Ereignis lag zwischen dem letzten Abgleich und dem Entdecken (mit etwas Spielraum,
        -- Blizzards Zeiten sind auf Stunden gerundet)
        if MATCH[e.type][b.type] and ns.SameName(b.who, e.name)
            and b.t >= (e.since or e.t) - 2 * 86400 and b.t <= e.t + 86400 then
            if b.type == "quit" then
                e.how = "quit"
            else
                e.how = b.type
                e.by = b.by and ns.ShortName(b.by) or nil
            end
            -- Blizzards Zeit ist genauer als „beim Einloggen bemerkt“
            if e.since and e.t - e.since > 2 * 3600 and b.t < e.t then e.t = b.t end
            e.since = nil
            return true
        end
    end
    return false
end

-- Beim allerersten Start: die Chronik aus Blizzards Protokoll vorbelegen
local function Seed(store, blizz)
    if store.seeded then return false end
    store.seeded = true
    local invitedBy = {}
    for i = #blizz, 1, -1 do -- älteste zuerst
        local b = blizz[i]
        local name = b.who
        local m = ns.Members:Find(name)
        local class = m and m.classFile or nil
        if b.type == "invite" then
            invitedBy[ns.NameKey(name) or name] = b.by
        elseif b.type == "join" then
            local by = invitedBy[ns.NameKey(name) or name]
            Add(store, { t = b.t, type = "join", name = name, class = class, by = by and ns.ShortName(by) or nil, how = by and "invite" or nil, old = true })
        elseif b.type == "quit" then
            Add(store, { t = b.t, type = "leave", name = name, how = "quit", old = true })
        elseif b.type == "remove" then
            Add(store, { t = b.t, type = "leave", name = name, how = "remove", by = b.by and ns.ShortName(b.by) or nil, old = true })
        elseif b.type == "promote" or b.type == "demote" then
            Add(store, { t = b.t, type = "rank", name = name, class = class, to = b.rank, how = b.type, by = b.by and ns.ShortName(b.by) or nil, old = true })
        end
    end
    table.sort(store.events, function(a, b) return a.t > b.t end)
    return true
end

-- Eintrittsdatum --------------------------------------------------------------------------
-- Letzter Eintritt dieses Charakters vor einem Zeitpunkt, laut Chronik. War er dazwischen schon einmal weg und der
-- neue Eintritt fehlt, bleibt es offen (zweiter Rückgabewert true).
local function JoinBefore(store, name, t)
    for _, e in ipairs(store.events) do -- neueste zuerst
        if e.t <= t and (e.type == "join" or e.type == "leave") and ns.SameName(e.name, name) then
            if e.type == "join" then return e.t end
            if e.t < t then return nil, true end
        end
    end
end

-- Eintrittsdatum an die gemerkten Mitglieder und an frühere Austritte hängen. So bleibt es auch dann erhalten,
-- wenn der Eintritt selbst aus der Chronik fällt (sie behält die letzten MAX_EVENTS Einträge).
local function FillJoined(store)
    -- Wer keinen Eintritt in der Chronik hat, war schon vor ihrem Beginn da – oder vor dem ältesten Eintrag, wenn
    -- sie voll ist und vorn schon etwas herausgefallen ist
    local events = store.events
    local cutoff = #events >= MAX_EVENTS and events[#events].t or store.since
    local joined, left = {}, {}
    for _, e in ipairs(events) do
        local key = e.name and ns.NameKey(e.name)
        if key and e.type == "join" then joined[key] = joined[key] or e.t end
        if e.type == "leave" and not e.joined and not e.before then table.insert(left, e) end
    end
    for _, snap in pairs(store.snapshot) do
        if not snap.joined then
            snap.joined = joined[ns.NameKey(snap.name or "") or ""]
            if snap.joined then snap.before = nil else snap.before = snap.before or cutoff end
        end
    end
    for _, e in ipairs(left) do
        local at, open = JoinBefore(store, e.name, e.t)
        e.joined = at
        if not at and not open and cutoff and e.t > cutoff then e.before = cutoff end
    end
end

-- Vergleich mit dem gemerkten Stand ------------------------------------------------------
function Log:Check()
    if not self:Active() then return end
    local store = Store()
    local list = ns.Members.list
    if not store or #list == 0 then return end

    local known = 0
    for _ in pairs(store.snapshot) do known = known + 1 end
    -- Unvollständige Liste (Server lädt noch)? Dann lieber nichts folgern.
    if known > 10 and #list < known * 0.5 then return end

    local now = time()
    local first = known == 0
    if not first and self.filled ~= store then
        self.filled = store
        FillJoined(store)
    end
    local changed = false
    local since = store.checked or now -- Ereignisse sind irgendwann seit dem letzten Abgleich passiert
    local limit = self:Threshold() * 86400

    -- Wann war der Spieler (Main und Twinks zusammen) zuletzt da – nach dem alten Stand?
    local playerSeen = {}
    for _, e in ipairs(list) do
        local old = store.snapshot[e.key]
        local player = (e.main or e).key
        if old and old.seen then playerSeen[player] = math.max(playerSeen[player] or 0, old.seen) end
    end

    local present, greeted = {}, {}
    for _, e in ipairs(list) do
        present[e.key] = true
        local old = store.snapshot[e.key]
        local seen = e.online and now or (e.offline and (now - e.offline)) or (old and old.seen) or nil
        if not old then
            if not first then
                Add(store, { t = now, type = "join", name = e.name, class = e.classFile, level = e.level, since = since })
                changed = true
            end
        else
            if old.rank and e.rank and old.rank ~= e.rank then
                Add(store, { t = now, type = "rank", name = e.name, class = e.classFile, from = old.rank, to = e.rank, since = since })
                changed = true
            end
            if (old.level or 0) < MAX_LEVEL and (e.level or 0) >= MAX_LEVEL then
                Add(store, { t = now, type = "level", name = e.name, class = e.classFile })
                changed = true
            end
            -- Rückkehrer: gerade online, der ganze Spieler war aber lange weg
            local player = (e.main or e).key
            local last = playerSeen[player]
            if e.online and last and now - last > limit and not greeted[player] then
                greeted[player] = true
                Add(store, { t = now, type = "back", name = e.name, class = e.classFile, away = now - last })
                ns.Print(ns.Theme.Hex("goldBright", "Wieder da: ") .. ns.ShortName(e.name) .. " war " .. Log.Duration(now - last) .. " nicht online.")
                changed = true
            end
        end
        -- Den alten Eintrag weiterbenutzen statt bei jedem Abgleich einen neuen je Mitglied anzulegen
        local snap = old or { joined = not first and now or nil, before = first and now or nil }
        snap.name, snap.rank, snap.level, snap.class, snap.seen = e.name, e.rank, e.level, e.classFile, seen
        snap.main = e.main and e.main.name or nil
        snap.gone, snap.goneSince = nil, nil -- der Charakter ist (wieder) in der Liste
        store.snapshot[e.key] = snap
    end

    -- Austritte: erst glauben, wenn jemand bei zwei Abgleichen (mindestens 30 Sekunden auseinander)
    -- fehlt – der Server liefert die Gildenliste manchmal kurz unvollständig
    for key, old in pairs(store.snapshot) do
        if present[key] then
            old.gone = nil
        elseif not old.gone then
            old.gone = now
            old.goneSince = since
            ns.Members.dirty = true
        elseif now - old.gone >= 30 then
            Add(store, { t = old.gone, type = "leave", name = old.name, class = old.class, level = old.level, rank = old.rank,
                since = old.goneSince, main = old.main, joined = old.joined, before = not old.joined and old.before or nil })
            store.snapshot[key] = nil
            changed = true
        else
            ns.Members.dirty = true -- noch nicht bestätigt: die nächste Meldung wieder ganz auswerten
        end
    end

    store.checked = now
    if changed then
        self:RequestBlizzardLog() -- wer hat eingeladen / entfernt? kommt gleich nach
        ns:Fire("GUILDLOG_UPDATE")
    end
end

-- Jubiläen -------------------------------------------------------------------------------
-- Welcher Meilenstein ist nach so vielen Tagen fällig? Liefert Tage und Bezeichnung („einem Jahr“) oder nil.
function Log.Milestone(days)
    for _, m in ipairs(Log.MILESTONES) do
        if days >= m.days and days < m.days + JUBILEE_WINDOW then return m.days, m.label end
    end
    local years = math.floor(days / 365)
    if years >= 1 and days - years * 365 < JUBILEE_WINDOW then
        return years * 365, years == 1 and "einem Jahr" or (years .. " Jahren")
    end
end

-- Aus den Eintritten in der Chronik: Wer ist seit einem Monat, 100 Tagen, einem halben Jahr, einem Jahr …
-- dabei? Gemeldet wird jedes Jubiläum einmal (für den Spieler, nicht für jeden Twink).
function Log:CheckJubilees()
    if not self:Active() then return end
    local store = Store()
    if not store or #ns.Members.list == 0 then return end
    store.jubilees = store.jubilees or {}
    local now = time()
    local seen, found = {}, {}
    for _, e in ipairs(store.events) do -- neueste zuerst: der letzte Eintritt zählt
        local key = e.type == "join" and ns.NameKey(e.name)
        if key and not seen[key] then
            seen[key] = true
            local m = ns.Members:Find(e.name)
            if m and not m.main then
                local days = math.floor((now - e.t) / 86400)
                local mark, label = Log.Milestone(days)
                if mark and not store.jubilees[key .. ":" .. mark] then
                    store.jubilees[key .. ":" .. mark] = now
                    table.insert(found, { t = now, type = "jubilee", name = m.name, class = m.classFile, label = label, joined = e.t })
                end
            end
        end
    end
    for _, e in ipairs(found) do
        Add(store, e)
        ns.Print(ns.Theme.Hex("goldBright", "Jubiläum: ") .. ns.ShortName(e.name) .. " ist seit " .. e.label
            .. " in der Gilde. Im Reiter Leitung kannst du per Klick gratulieren.")
    end
    if #found > 0 then ns:Fire("GUILDLOG_UPDATE") end
end

-- Vorschlag für einen Glückwunsch im Gildenchat (nur zu Jubiläen und Stufe 60)
function Log.Congrats(e)
    local first = ns.ShortName(e.name) or e.name
    first = first:match("^(%S+)") or first
    if e.type == "jubilee" then
        return "Glückwunsch, " .. first .. "! Du bist seit " .. e.label .. " bei uns im Elternabend – schön, dass du da bist!"
    elseif e.type == "level" then
        return "Glückwunsch zu Stufe " .. MAX_LEVEL .. ", " .. first .. "!"
    end
end

-- Blizzards Protokoll ist da: Chronik vorbelegen und frische Ereignisse ergänzen
function Log:OnBlizzardLog()
    if not self:Active() then return end
    local store = Store()
    if not store or #ns.Members.list == 0 then return end
    local blizz = self:BlizzardLog()
    if #blizz == 0 then return end
    local changed = Seed(store, blizz)
    if changed then FillJoined(store) end
    local now = time()
    local enriched = false
    for _, e in ipairs(store.events) do
        if not e.old and e.since and now - e.t < 14 * 86400 and Enrich(e, blizz) then
            enriched = true
            local m = e.type == "join" and ns.Members:Find(e.name)
            local snap = m and store.snapshot[m.key]
            if snap then snap.joined = e.t end -- Blizzards Zeit ist genauer
        end
    end
    if enriched then table.sort(store.events, function(a, b) return a.t > b.t end) end
    if changed or enriched then ns:Fire("GUILDLOG_UPDATE") end
end

-- Auswertungen für den Reiter --------------------------------------------------------------
function Log:Events(filter)
    local store = Store()
    local out = {}
    for _, e in ipairs(store and store.events or {}) do
        if not filter or e.type == filter then table.insert(out, e) end
    end
    return out
end

-- Ein Satz zum Ereignis
function Log.Describe(e)
    local T = ns.Theme
    if e.type == "join" then
        return "ist eingetreten" .. (e.by and (" – eingeladen von " .. e.by) or "") .. (e.level and (" (Stufe " .. e.level .. ")") or "")
    elseif e.type == "leave" then
        local since = e.joined and (" – dabei seit " .. date("%d.%m.%Y", e.joined))
            or e.before and (" – dabei seit vor dem " .. date("%d.%m.%Y", e.before)) or ""
        if e.how == "remove" then return "wurde entfernt" .. (e.by and (" von " .. e.by) or "") .. since end
        return (e.how == "quit" and "ist ausgetreten" or "ist nicht mehr in der Gilde") .. since .. (e.rank and (" (" .. e.rank .. (e.level and (", Stufe " .. e.level) or "") .. ")") or "")
    elseif e.type == "back" then
        return "ist wieder da – nach " .. Log.Duration(e.away, true)
    elseif e.type == "rank" then
        local verb = e.how == "demote" and "zurückgestuft" or (e.how == "promote" and "befördert" or "Rang geändert")
        return verb .. (e.from and (": " .. e.from .. " » " .. (e.to or "?")) or (e.to and (" zu " .. e.to) or "")) .. (e.by and (" – von " .. e.by) or "")
    elseif e.type == "level" then
        return T.Hex("goldBright", "hat Stufe " .. MAX_LEVEL .. " erreicht")
    elseif e.type == "jubilee" then
        return T.Hex("goldBright", "ist seit " .. (e.label or "?") .. " in der Gilde")
            .. (e.joined and (" (Eintritt am " .. date("%d.%m.%Y", e.joined) .. ")") or "")
    end
    return ""
end

-- Spieler (Main mit Twinks), die länger als die Schwelle nicht online waren – längste zuerst
function Log:Inactive()
    local now, limit = time(), self:Threshold() * 86400
    local out = {}
    for _, m in ipairs(ns.Members.mains) do
        if not m.onlineAs then
            local away -- kürzeste Abwesenheit über alle Charaktere
            local function Look(e)
                if e.offline and (not away or e.offline < away) then away = e.offline end
            end
            Look(m)
            for _, t in ipairs(m.twinks) do Look(t) end
            if away and away > limit then table.insert(out, { member = m, away = away, last = now - away }) end
        end
    end
    table.sort(out, function(a, b) return a.away > b.away end)
    return out
end

function Log:Stats()
    local M = ns.Members
    local s = { chars = #M.list, players = #M.mains, online = 0, max = 0, joined = 0, left = 0, back = 0, classes = {}, since = nil }
    local levels = 0
    for _, m in ipairs(M.mains) do
        if m.onlineAs then s.online = s.online + 1 end
        levels = levels + (m.level or 0)
    end
    s.avgLevel = #M.mains > 0 and math.floor(levels / #M.mains + 0.5) or 0 -- Durchschnitt der Mains
    for _, e in ipairs(M.list) do
        if (e.level or 0) >= MAX_LEVEL then s.max = s.max + 1 end
        -- nach Klasse zählen, nicht nach Bezeichnung („Priester“ und „Priesterin“ gehören zusammen)
        if e.classFile then s.classes[e.classFile] = (s.classes[e.classFile] or 0) + 1 end
    end
    local store = Store()
    local month = time() - 30 * 86400
    for _, e in ipairs(store and store.events or {}) do
        if e.t < month then break end
        if e.type == "join" then s.joined = s.joined + 1
        elseif e.type == "leave" then s.left = s.left + 1
        elseif e.type == "back" then s.back = s.back + 1 end
    end
    s.since = store and store.since
    s.inactive = #self:Inactive()
    return s
end

ns:Listen("MEMBERS_UPDATE", function() Log:Check() end)
ns:On("GUILD_EVENT_LOG_UPDATE", function() Log:OnBlizzardLog() end)
ns:On("PLAYER_LOGIN", function()
    C_Timer.After(12, function()
        if IsInGuild() and Log:Active() then Log:RequestBlizzardLog() end
    end)
    -- Jubiläen einmal nach dem Einloggen prüfen, wenn Gildenliste und Chronik stehen
    C_Timer.After(40, function()
        if IsInGuild() then Log:CheckJubilees() end
    end)
end)
