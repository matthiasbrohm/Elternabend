-- Elternabend: Auswertung der Gilde (Gilde » Auswertung) – Daten
--
-- Filtert die Gildenliste nach Klasse, Rasse, Rolle, Stufe, Spielzeit und Raidlust und zählt aus. Spielzeiten, Raidlust und Rollen
-- sind nur die Angaben, die jeder selbst eingetragen hat (Profile.lua); gemessen wird nichts.
-- Die Rasse steht nicht in der Gildenliste: Das Spiel nennt sie zur Spielerkennung (GUID), oft erst beim
-- zweiten Fragen. Was einmal bekannt ist, bleibt in ns.db.races[Schlüssel] gespeichert.
-- Dazu: ein Text an mehrere Spieler (nur Gildenleitung, Offiziere und Raidleitung), langsam nacheinander geflüstert.
local _, ns = ...

local A = {}
ns.Analysis = A

A.LEVELS = {
    { key = "60", label = "Stufe 60", min = 60, max = 999 },
    { key = "50", label = "50–59", min = 50, max = 59 },
    { key = "40", label = "40–49", min = 40, max = 49 },
    { key = "20", label = "20–39", min = 20, max = 39 },
    { key = "1", label = "1–19", min = 1, max = 19 },
}
local LEVEL = {}
for _, l in ipairs(A.LEVELS) do LEVEL[l.key] = l end

-- Rassen ----------------------------------------------------------------------
local function Races()
    ns.db.races = ns.db.races or {}
    return ns.db.races
end

-- Das Spiel nennt die Rasse je nach Geschlecht anders („Zwerg“, „Zwergin“). Hier zählt nur die Rasse; auch der
-- Zusatz bei „Himmelsgeborene des Hohen Ordens“ fällt weg (die Allianz hat nur diese).
local RACE_NAME = {
    ["Menschin"] = "Mensch", ["Zwergin"] = "Zwerg", ["Gnomin"] = "Gnom", ["Nachtelfe"] = "Nachtelf", ["Nachtelfin"] = "Nachtelf",
    ["Orcin"] = "Orc", ["Trollin"] = "Troll", ["Taurin"] = "Tauren", ["Untote"] = "Untoter",
}
function A.RaceName(name)
    if not name then return nil end
    if name:find("^Himmelsgeboren") then return "Himmelsgeborene" end
    return RACE_NAME[name] or name
end

function A:Race(e)
    return A.RaceName(Races()[e.key])
end

-- Fehlende Rassen beim Spiel erfragen. Liefert, wie viele neu dazugekommen sind und wie viele noch fehlen.
function A:LoadRaces()
    local races, found, missing = Races(), 0, 0
    local me = ns.PlayerKey()
    if me and not races[me] and UnitRace then
        local r = UnitRace("player")
        if type(r) == "string" and not ns.IsSecret(r) then races[me], found = r, 1 end
    end
    for _, e in ipairs(ns.Members.list) do
        if not races[e.key] then
            local race
            if e.guid and not ns.IsSecret(e.guid) and GetPlayerInfoByGUID then
                local ok, _, _, r = pcall(GetPlayerInfoByGUID, e.guid)
                if ok and not ns.IsSecret(r) and type(r) == "string" and r ~= "" then race = r end
            end
            if race then races[e.key], found = race, found + 1 else missing = missing + 1 end
        end
    end
    return found, missing
end

-- Filtern -----------------------------------------------------------------------
-- filter: text, class, race, role, level, day (1–7), slot (1–4), noTimes, wish (1–3, "yes" = ja oder
--   ab und zu, "none" = keine Antwort), mains, online
-- skip: diese Filter nicht anwenden (die Balken zeigen so auch die anderen Klassen, Rassen …)
local function TimesMatch(days, f)
    if not days then return false end
    for d = 1, 7 do
        if not f.day or f.day == d then
            for s, slot in ipairs(ns.Profile.SLOTS) do
                if (not f.slot or f.slot == s) and math.floor(days[d] / slot.bit) % 2 == 1 then return true end
            end
        end
    end
    return false
end

function A:HasRole(e, role)
    if role == "none" then return ns.Profile:RoleOf(e.key, e.classFile) == nil end
    return ns.Profile:Plays(e.key, e.classFile, role)
end

local function WishMatch(wish, want)
    if want == "none" then return wish == nil end
    if want == "yes" then return wish == 1 or wish == 2 end
    return wish == want
end

function A:Rows(f, skip)
    skip = skip or {}
    local out, info = {}, {}
    local text = ns.Lower(strtrim(f.text or ""))
    for _, e in ipairs(ns.Members.list) do
        local m = e.root or e.main or e
        local i = info[m]
        if not i then
            local r = ns.Profile:For(m)
            i = { times = r and r.times, days = r and ns.Profile.Parse(r.times), note = r and r.note,
                wish = r and ns.Profile.WISHES[r.wish or 0] and r.wish or nil }
            info[m] = i
        end
        local race = self:Race(e)
        local lvl = LEVEL[f.level or ""]
        local ok = not (f.mains and m ~= e)
            and not (f.online and not m.onlineAs)
            and (skip.class or not f.class or f.class == e.classFile)
            and (skip.race or not f.race or f.race == (race or "?"))
            and (skip.role or not f.role or self:HasRole(e, f.role))
            and (skip.wish or not f.wish or WishMatch(i.wish, f.wish))
            and (not lvl or ((e.level or 0) >= lvl.min and (e.level or 0) <= lvl.max))
            and (text == "" or ns.Lower(e.display or ""):find(text, 1, true) ~= nil)
        if ok and not skip.times then
            if f.noTimes then ok = i.days == nil
            elseif f.day or f.slot then ok = TimesMatch(i.days, f) end
        end
        if ok then
            table.insert(out, { e = e, player = m, race = race, times = i.times, days = i.days, note = i.note, wish = i.wish })
        end
    end
    table.sort(out, function(a, b)
        local oa, ob = a.player.onlineAs ~= nil, b.player.onlineAs ~= nil
        if oa ~= ob then return oa end
        return a.e.name < b.e.name
    end)
    return out
end

-- Auszählen ---------------------------------------------------------------------
local function Bars(count, label, color)
    local out = {}
    for value, n in pairs(count) do
        table.insert(out, { value = value, n = n, label = label(value), color = color and color(value) })
    end
    table.sort(out, function(a, b)
        local ua, ub = a.value == "?" or a.value == "none", b.value == "?" or b.value == "none"
        if ua ~= ub then return ub end -- „unbekannt“ und „keine Angabe“ immer ganz unten
        if a.n ~= b.n then return a.n > b.n end
        return a.label < b.label
    end)
    return out
end

-- Klassenname ohne Unterschied nach Geschlecht (die Gildenliste nennt „Druide“ oder „Druidin“)
function A.ClassName(classFile, fallback)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile or ""] or fallback or classFile
end

function A:Classes(f)
    local count, names = {}, {}
    for _, r in ipairs(self:Rows(f, { class = true })) do
        local c = r.e.classFile
        if c then
            count[c] = (count[c] or 0) + 1
            names[c] = r.e.class
        end
    end
    return Bars(count, function(c) return A.ClassName(c, names[c]) end, function(c) return RAID_CLASS_COLORS[c] end)
end

function A:Races(f)
    local count = {}
    for _, r in ipairs(self:Rows(f, { race = true })) do
        local race = r.race or "?"
        count[race] = (count[race] or 0) + 1
    end
    return Bars(count, function(r) return r == "?" and "noch unbekannt" or r end)
end

function A:Roles(f)
    local count = {}
    for _, r in ipairs(self:Rows(f, { role = true })) do
        for _, role in ipairs({ "tank", "heal", "dd", "none" }) do
            if self:HasRole(r.e, role) then count[role] = (count[role] or 0) + 1 end
        end
    end
    return Bars(count, function(r) return ns.Profile.ROLE_LABEL[r] or "keine Angabe" end)
end

-- „Willst du raiden?“ – Spieler (nicht Charaktere) je Antwort, immer in derselben Reihenfolge; dazu wie viele
-- geantwortet haben und wie viele es insgesamt sind
function A:Wishes(f)
    local count, seen, with, total = {}, {}, 0, 0
    for _, r in ipairs(self:Rows(f, { wish = true })) do
        if not seen[r.player] then
            seen[r.player] = true
            total = total + 1
            if r.wish then with = with + 1 end
            count[r.wish or "none"] = (count[r.wish or "none"] or 0) + 1
        end
    end
    local out = {}
    for i, w in ipairs(ns.Profile.WISHES) do table.insert(out, { value = i, label = w.label, n = count[i] or 0, tone = w.color }) end
    table.insert(out, { value = "none", label = "keine Antwort", n = count.none or 0, tone = "muted" })
    return out, with, total
end

-- Spieler (nicht Charaktere) je Wochentag und Tageszeit; dazu wie viele Angaben es gibt
function A:Times(f)
    local out = { max = 0, with = 0, total = 0 }
    for d = 1, 7 do out[d] = { 0, 0, 0, 0 } end
    local seen = {}
    for _, r in ipairs(self:Rows(f, { times = true })) do
        if not seen[r.player] then
            seen[r.player] = true
            out.total = out.total + 1
            if r.days then
                out.with = out.with + 1
                for d = 1, 7 do
                    for s, slot in ipairs(ns.Profile.SLOTS) do
                        if math.floor(r.days[d] / slot.bit) % 2 == 1 then
                            out[d][s] = out[d][s] + 1
                            out.max = math.max(out.max, out[d][s])
                        end
                    end
                end
            end
        end
    end
    return out
end

-- Text an mehrere ----------------------------------------------------------------
A.SEND_MAX = 40        -- höchstens so viele auf einmal
local SEND_GAP = 1.5   -- Sekunden zwischen zwei Nachrichten (zu schnell wertet das Spiel als Spam)
local SEND_PAUSE = 60  -- Sekunden bis zum nächsten Text an mehrere

-- Neben Offizieren und Gildenleitung auch der Gildenrang „Raidleitung“ (am Namen erkannt, egal an welcher Stelle er
-- steht) – und die Twinks der Raidleiter, außer jemand hat sich nur selbst als deren Twink gemeldet.
local function IsRaidLead(rank) return ns.Lower(strtrim(rank or "")) == "raidleitung" end

function A:MaySend()
    if ns.Board:AmOfficer() then return true end
    local _, rank = GetGuildInfo("player")
    if IsRaidLead(rank) then return true end
    local e = ns.Members.byKey[ns.PlayerKey() or ""]
    return e ~= nil and e.main ~= nil and e.trusted ~= false and IsRaidLead(e.main.rank)
end

-- players: Liste von Spielern (Mains aus der Gildenliste). „{name}“ im Text wird der Vorname.
-- Liefert true oder den Grund, warum nicht.
function A:Send(players, text)
    text = strtrim(((text or ""):gsub("[\r\n|]", " ")))
    if not self:MaySend() then return false, "Texte an mehrere verschicken nur Gildenleitung, Offiziere und Raidleitung." end
    if self.sending then return false, "Es wird gerade noch ein Text verschickt." end
    if text == "" then return false, "Bitte zuerst einen Text eingeben." end
    if #text > 230 then return false, "Der Text ist zu lang für eine Nachricht – bitte etwas kürzen." end
    if self.sentAt and GetTime() - self.sentAt < SEND_PAUSE then
        return false, "Bitte kurz warten – zwischen zwei Texten an mehrere liegt eine Minute."
    end
    local queue = {}
    for _, m in ipairs(players) do if m.onlineAs and not self:IsMe(m) then table.insert(queue, m.key) end end
    if #queue == 0 then return false, "Von den Angehakten ist gerade niemand online." end
    if #queue > self.SEND_MAX then return false, "Höchstens " .. self.SEND_MAX .. " Spieler auf einmal – bitte weiter eingrenzen." end
    local total, sent = #queue, 0
    self.sending = { total = total, sent = 0 }
    local function Finish(stopped)
        if self.ticker then self.ticker:Cancel() end
        self.ticker, self.sending, self.sentAt = nil, nil, GetTime()
        ns.Print((stopped and "Angehalten: " or "") .. "Text an " .. sent .. " von " .. total .. " Spielern verschickt.")
        ns:Fire("ANALYSIS_SEND")
    end
    self.finish = Finish
    local function Step()
        if ns.ChatLocked() then return end -- im Kampf warten, sonst gingen danach alle auf einmal raus
        local m = ns.Members.byKey[table.remove(queue, 1) or ""]
        if m and m.onlineAs then
            local first = (ns.ShortName(m.onlineAs.name) or m.onlineAs.name):match("^%S+")
            ns.SendChat((text:gsub("{name}", (first:gsub("%%", "%%%%")))), "WHISPER", m.onlineAs.name)
            sent = sent + 1
            self.sending.sent = sent
        end
        if #queue == 0 then Finish() else ns:Fire("ANALYSIS_SEND") end
    end
    self.ticker = C_Timer.NewTicker(SEND_GAP, Step)
    ns:Fire("ANALYSIS_SEND")
    return true
end

function A:Stop() if self.sending then self.finish(true) end end

function A:IsMe(m)
    local key = ns.PlayerKey()
    if m.key == key then return true end
    for _, t in ipairs(m.twinks or {}) do if t.key == key then return true end end
    return false
end
