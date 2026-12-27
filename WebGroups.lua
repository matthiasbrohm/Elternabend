-- Elternabend: Gruppensuchen aus Discord und Dungeonfinder als Hinweis im Reiter „Gruppen“
--
-- Ein Addon kann nicht ins Internet. Die Mac-App „Elternabend Abgleich“ holt die offenen Suchen von
-- gilde-elternabend.de und schreibt sie in Abgleich.lua (Feld „gruppen“). Das Addon dieses Rechners
-- liest sie beim Einloggen oder nach /reload und gibt sie über den Addon-Kanal an die Gilde weiter –
-- so sehen alle mit Addon, was im Discord gesucht wird, auch ohne App.
--   Format: #ELTERNABEND-GRUPPEN;1;<Stand>
--           gruppe;ID;Dungeon;Start;Dauer;Ersteller;freie Tanks;freie Heiler;freie DDs;Hinweis;Quelle;Art
--           (Art „gebiet“: gemeinsam questen – Dungeon ist dann der Name des Gebiets, die Plätze stehen bei den DDs)
--   LFGWEB  Stand ID Dungeon Start Dauer Ersteller Tank Heiler DD Hinweis Quelle Art   (Gilde; Antwort auf LFGQ per Flüstern)
--   LFGWEBSTAND  Stand   – kommt vor den Suchen, auch wenn es gerade keine gibt: So weiß jeder, wie aktuell die
--                Liste ist, und Suchen aus einem älteren Schnappschuss (im Discord inzwischen geschlossen) verschwinden.
-- Im selben Text steht auch die Heldenstunde (fester Dungeon-Treff ab Stufe 58, Mo/Mi/Fr/So 21:00):
--           held;ID;Start;Dauer in Minuten;ab Stufe;Stand (offen, gruppen = Gruppen stehen, abgesagt);Wünsche
--           heldg;ID;Nr;Dungeon;was noch fehlt
--           heldp;ID;Charakter;Klasse;Rolle;kann auch;Gruppe (0 = keine);Rolle in der Gruppe;z = dabei, v = vielleicht
--           heldk;Dauer in Minuten;ab Stufe;Starts der nächsten Wochen mit Komma;davon abgesagt (für den Kalender)
--           weekly;ID;Start;Ende;Name;Ziel 1;Ziel 2;Ziel 3;Tipp   (Weekly der Woche, Ziel = „Dungeon: Boss – Gegenstand“)
--   HELD    in Stücken: Stand, dann diese Zeilen, getrennt durch „~“
-- Es ist ein Schnappschuss: Stand ist der letzte Abgleich der App. Melden geht nur im Discord oder auf der
-- Webseite. Suchen verschwinden 30 Minuten nach dem Start (Questen: am geplanten Ende) oder wenn der Schnappschuss älter als 6 Stunden ist.
local _, ns = ...

local WG = { list = {} }
ns.WebGroups = WG

local LATE = 30 * 60      -- so lange nach dem Start stehen Suchen noch da
local OLD = 6 * 3600      -- ältere Schnappschüsse zählen nicht mehr

local function Clean(s, max)
    s = tostring(s or ""):gsub("[\t\r\n|;~]", " ")
    s = s:gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", "") -- Emojis aus Discord-Namen: kennt die Schrift des Spiels nicht
    s = strtrim(s)
    if max and #s > max then s = s:sub(1, max):gsub("[\192-\255][\128-\191]*$", "") end
    return s
end

-- Text der Webseite lesen: Stand und Liste
function WG.Parse(text)
    if type(text) ~= "string" then return nil end
    local snap = tonumber(text:match("^#ELTERNABEND%-GRUPPEN;%d+;(%d+)"))
    if not snap then return nil end
    local list = {}
    for line in text:gmatch("[^\n]+") do
        local f = {}
        for field in (line .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
        if f[1] == "gruppe" and f[2] ~= "" and tonumber(f[4]) then
            list[#list + 1] = { id = Clean(f[2], 20), what = Clean(f[3], 40), start = tonumber(f[4]), duration = tonumber(f[5]) or 0,
                by = Clean(f[6], 40), need = { tank = tonumber(f[7]) or 0, heal = tonumber(f[8]) or 0, dd = tonumber(f[9]) or 0 },
                note = Clean(f[10], 80), source = f[11] == "web" and "web" or "discord", quest = f[12] == "gebiet" or nil }
        end
    end
    return snap, list
end

-- Heldenstunde ------------------------------------------------------------------------------
-- Zeilen der Webseite: liefert die Termine und dieselben Zeilen gesäubert zum Weitergeben
local ROLE = { tank = true, heal = true, dd = true }
function WG.ParseHeroes(text)
    local list, byId, raw = {}, {}, {}
    local cal = { weekly = {}, held = {} } -- für den Kalender
    for line in tostring(text or ""):gmatch("[^\n~]+") do
        local f = {}
        for field in (line .. ";"):gmatch("([^;]*);") do f[#f + 1] = Clean(field, 260) end
        local ok
        if f[1] == "held" and f[2] ~= "" and tonumber(f[3]) then
            local e = { held = true, id = f[2], start = tonumber(f[3]), duration = tonumber(f[4]) or 180, level = tonumber(f[5]) or 58,
                state = f[6] or "offen", wishes = f[7] or "", people = {}, groups = {} }
            byId[e.id] = e
            list[#list + 1] = e
            ok = true
        elseif f[1] == "heldg" and byId[f[2]] and tonumber(f[3]) then
            byId[f[2]].groups[tonumber(f[3])] = { nr = tonumber(f[3]), what = f[4] or "", missing = f[5] or "", people = {} }
            ok = true
        elseif f[1] == "heldp" and byId[f[2]] and (f[3] or "") ~= "" and ROLE[f[5]] then
            local e = byId[f[2]]
            local m = { name = f[3], class = f[4] or "", role = f[5], also = f[6] or "", group = tonumber(f[7]) or 0,
                as = ROLE[f[8]] and f[8] or f[5], maybe = f[9] == "v" }
            e.people[#e.people + 1] = m
            if e.groups[m.group] then table.insert(e.groups[m.group].people, m) end
            ok = true
        elseif f[1] == "weekly" and f[2] ~= "" and tonumber(f[3]) and tonumber(f[4]) and (f[5] or "") ~= "" then
            cal.weekly[#cal.weekly + 1] = { id = f[2], start = tonumber(f[3]), finish = tonumber(f[4]), name = f[5],
                goals = { f[6], f[7], f[8] }, tip = f[9] or "" }
            ok = true
        elseif f[1] == "heldk" and f[4] then
            local off = {}
            for s in (f[5] or ""):gmatch("%d+") do off[s] = true end
            for s in f[4]:gmatch("%d+") do
                cal.held[#cal.held + 1] = { start = tonumber(s), dur = tonumber(f[2]) or 180, level = tonumber(f[3]) or 58, off = off[s] }
            end
            ok = true
        end
        if ok then raw[#raw + 1] = table.concat(f, ";") end
    end
    return list, table.concat(raw, "~"), cal
end

function WG:SetHeroes(snap, list, cal)
    if not snap or snap < (self.heroStand or 0) then return false end
    self.heroStand, self.heroes = snap, list
    if cal then ns.Calendar:SetWeb(snap, cal) end
    return true
end

-- Kommende und laufende Heldenstunden
function WG:Heroes()
    local now, out = time(), {}
    if self.heroStand and now - self.heroStand <= OLD then
        for _, e in ipairs(self.heroes or {}) do
            if now < e.start + e.duration * 60 then
                e.snap = self.heroStand
                out[#out + 1] = e
            end
        end
    end
    table.sort(out, function(a, b) return a.start < b.start end)
    return out
end

-- Wie viele sind dabei, und bin ich es (mit irgendeinem Charakter)?
function WG.HeroCount(e)
    local n, mine = 0, nil
    for _, m in ipairs(e.people) do
        if not m.maybe then n = n + 1 end
        if not mine and ns.Board:IsMePerson(m.name) then mine = m end
    end
    return n, mine
end

-- Neuester bekannter Schnappschuss (eigener oder von anderen); ältere Suchen fallen weg
function WG:SetStand(snap)
    if not snap or snap <= (self.stand or 0) then return false end
    self.stand = snap
    for id, e in pairs(self.list) do
        if (e.snap or 0) < snap then self.list[id] = nil end
    end
    return true
end

-- Von wann ist die Liste der Discord-Suchen? (Zeitstempel oder nil)
function WG:Stand()
    if self.stand and time() - self.stand <= OLD then return self.stand end
    return nil
end

function WG:Store(e, snap)
    if snap < (self.stand or 0) then return false end
    self:SetStand(snap)
    local old = self.list[e.id]
    if old and (old.snap or 0) > snap then return false end
    e.snap = snap
    self.list[e.id] = e
    return true
end

-- Bis wann steht eine Suche da? Beim Questen bis zum geplanten Ende: Nachzügler können dazustoßen
local function Until(e)
    return e.start + (e.quest and math.max(LATE, e.duration * 60) or LATE)
end

-- Noch aktuelle Suchen, nach Startzeit
function WG:Active()
    local now, out = time(), {}
    for id, e in pairs(self.list) do
        if now > Until(e) or now - (e.snap or 0) > OLD then
            self.list[id] = nil
        else
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) return a.start < b.start end)
    return out
end

-- „heute 20:00“, „morgen 19:30“, „läuft seit 10 Min.“
function WG.When(e)
    local now = time()
    if e.start <= now then
        local mins = math.floor((now - e.start) / 60)
        return mins < 1 and "jetzt" or ("läuft seit " .. mins .. " Min.")
    end
    local day = date("%Y%m%d", e.start)
    local label = day == date("%Y%m%d", now) and "heute" or (day == date("%Y%m%d", now + 86400) and "morgen" or date("%d.%m.", e.start))
    return label .. " " .. date("%H:%M", e.start)
end

-- Aus der Datei der Mac-App (nur auf dem Rechner mit der App)
function WG:Load()
    local d = ElternabendAbgleich
    if type(d) ~= "table" then return end
    local snap, list = WG.Parse(d.gruppen)
    if not snap or time() - snap > OLD then return end
    local heroes, raw, cal = WG.ParseHeroes(d.gruppen)
    self.own = { snap = snap, list = list, heroes = raw }
    self:SetHeroes(snap, heroes, cal)
    self:SetStand(snap)
    for _, e in ipairs(list) do self:Store(e, snap) end
    ns:Fire("GROUPS_UPDATE")
end

-- Den eigenen Schnappschuss an die Gilde (oder an einen, der gerade eingeloggt hat) weitergeben
function WG:Share(channel, target)
    if not self.own or not ns.Info:AtHome() then return end
    ns.Comm:Send("LFGWEBSTAND", tostring(self.own.snap), channel or "GUILD", target, true)
    for _, e in ipairs(self.own.list) do
        if time() <= Until(e) then
            ns.Comm:Send("LFGWEB", table.concat({ self.own.snap, e.id, e.what, e.start, e.duration, e.by,
                e.need.tank, e.need.heal, e.need.dd, e.note, e.source, e.quest and "gebiet" or nil }, "\t"), channel or "GUILD", target, true)
        end
    end
    -- Auch leer senden: So verschwindet eine Heldenstunde, die es auf der Webseite nicht mehr gibt
    ns.Comm:SendLarge("HELD", self.own.snap .. "~" .. self.own.heroes, channel or "GUILD", target)
end

ns.Comm.handlers.HELD = function(sender, parts)
    if not ns.Members:Find(sender) then return end
    local data = ns.Comm:Assemble(sender, parts)
    if not data then return end
    local snap, rest = data:match("^(%d+)~(.*)$")
    snap = tonumber(snap)
    if not snap or snap > time() + 3600 or time() - snap > OLD then return end
    local heroes, _, cal = WG.ParseHeroes(rest)
    if WG:SetHeroes(snap, heroes, cal) then ns:Fire("GROUPS_UPDATE") end
end

ns.Comm.handlers.LFGWEB = function(sender, parts)
    if not ns.Members:Find(sender) then return end
    local snap, start = tonumber(parts[2]), tonumber(parts[5])
    if not snap or not start or not parts[3] or parts[3] == "" or time() - snap > OLD then return end
    local e = { id = Clean(parts[3], 20), what = Clean(parts[4], 40), start = start, duration = tonumber(parts[6]) or 0,
        by = Clean(parts[7], 40), need = { tank = tonumber(parts[8]) or 0, heal = tonumber(parts[9]) or 0, dd = tonumber(parts[10]) or 0 },
        note = Clean(parts[11], 80), source = parts[12] == "web" and "web" or "discord", quest = parts[13] == "gebiet" or nil }
    if WG:Store(e, snap) then ns:Fire("GROUPS_UPDATE") end
end

ns.Comm.handlers.LFGWEBSTAND = function(sender, parts)
    if not ns.Members:Find(sender) then return end
    local snap = tonumber(parts[2])
    if not snap or time() - snap > OLD then return end
    if WG:SetStand(snap) then ns:Fire("GROUPS_UPDATE") end
end

-- Wer neu einloggt, fragt mit LFGQ nach offenen Suchen: dann auch den Schnappschuss schicken
local previous = ns.Comm.handlers.LFGQ
ns.Comm.handlers.LFGQ = function(sender, parts)
    if previous then previous(sender, parts) end
    if WG.own then C_Timer.After(2 + math.random() * 4, function() WG:Share("WHISPER", sender) end) end
end

ns:Listen("INIT", function()
    WG:Load()
    if WG.own then C_Timer.After(25 + math.random() * 10, function() WG:Share() end) end
end)
