-- Elternabend: Mitgliederübersicht – Twinks und Mains
--
-- Wer wessen Twink ist, regelt das Addon selbst (seit 4.6.0) – die Offiziersnotiz ist nicht
-- mehr nötig, weil Addons sie in WoW Forever ohnehin nicht schreiben dürfen.
--
-- Quellen, die erste passende gilt:
--   1. Zuordnung im Addon (ns.db.links), Schlüssel = Twink:
--        k = "o"  ein Offizier hat sie im Addon gesetzt (Rechtsklick » „Twink von …“)
--        k = "s"  der Spieler hat sie selbst gemeldet („Diesen Charakter als Main festlegen“)
--        main = "" heißt ausdrücklich: kein Twink
--      Offiziers-Zuordnungen schlagen selbst gemeldete; sonst gewinnt die neueste.
--   2. Offiziersnotiz mit dem Namen des Mains (alte Vereinbarung, wird weiter gelesen)
--   3. die von Offizieren verteilte Notiz-Zuordnung (für alle ohne Leserecht)
--   4. eigene Charaktere auf diesem Account (nur lokal)
--
-- Nachrichten:
--   CHARS  <Main>\t<A;B;C>   „Das sind meine Charaktere“ (selbst gemeldet)
--   LNK    <Eintrag>          eine Zuordnung wurde geändert
--   LNQ    <neuester Stand>   beim Einloggen: wer Neueres hat, schickt LNA
--   LNA    <Einträge>         alle Zuordnungen (SendLarge)
--   Eintrag: Twink^Main^Zeit^Von^Art, mehrere mit „~“ getrennt
local _, ns = ...

local Members = { list = {}, byKey = {}, byFirst = {}, mains = {} }
ns.Members = Members

local SHARE_INTERVAL = 15 * 60 -- unveränderte Zuordnung höchstens alle 15 Minuten neu verteilen
-- Von welchen Rängen wird eine verteilte Zuordnung angenommen? (Rang 1 bis 3 der Gilde)
local TRUSTED_RANKS = 3
-- Twinks mit diesen Rängen brauchen nicht den Rang „Twink“: Die Leitung behält ihre Rechte
-- (z. B. zum Einladen) auch auf Twinks. Vergleich ohne Groß-/Kleinschreibung.
local RANK_EXCEPTIONS = { ["gildenleitung"] = true, ["gildenmeister"] = true }

-- Rechte ------------------------------------------------------------------------
-- Stufenbereiche wie in der Klassenliste der Webseite: 1 = 1–10 … 6 = 51–60
-- Stufe 60 als eigener Bereich (wer ist schon fertig?)
Members.LEVEL_RANGES = { "1–10", "11–20", "21–30", "31–40", "41–50", "51–59", "60" }
Members.MAX_LEVEL = 60

function Members.LevelRange(level)
    level = tonumber(level) or 0
    if level < 1 then return nil end
    if level >= Members.MAX_LEVEL then return #Members.LEVEL_RANGES end
    return math.min(#Members.LEVEL_RANGES - 1, math.floor((level - 1) / 10) + 1)
end

-- Wie viele Charaktere der Gilde in jedem Stufenbereich sind
function Members:LevelCounts()
    local counts = {}
    for i = 1, #self.LEVEL_RANGES do counts[i] = 0 end
    for _, e in ipairs(self.list) do
        local r = Members.LevelRange(e.level)
        if r then counts[r] = counts[r] + 1 end
    end
    return counts
end

function Members:CanView()
    return IsInGuild() and C_GuildInfo.CanViewOfficerNote ~= nil and C_GuildInfo.CanViewOfficerNote()
end

-- Rang „Twink“ (Rangnummer wie in SetGuildMemberRank, 1 = Gildenleitung)
function Members:TwinkRank()
    if not IsInGuild() or not GuildControlGetNumRanks then return nil end
    for i = 1, GuildControlGetNumRanks() or 0 do
        local name = GuildControlGetRankName(i)
        if name and ns.Lower(strtrim(name)) == "twink" then return i, name end
    end
end

-- Gildenliste auswerten -------------------------------------------------------
function Members:Scan()
    wipe(self.list)
    wipe(self.byKey)
    wipe(self.byFirst)
    wipe(self.mains)
    self.dirty = false
    if not IsInGuild() then return end

    -- Offiziere lesen die Notizen selbst, alle anderen nutzen die verteilte Zuordnung
    local canView = self:CanView()
    self.scannedCount, self.scannedView = GetNumGuildMembers(), canView -- für RosterChanged
    local shared = ns.db.twinkMap and ns.db.twinkMap.pairs or {}
    for i = 1, GetNumGuildMembers() do
        local name, rankName, rankIndex, level, className, zone, _, officerNote, online, _, classFile,
            _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if name and not ns.IsSecret(name) then
            local e = {
                index = i, name = name, display = ns.ShortName(name), key = ns.NameKey(name),
                rank = rankName, rankOrder = (rankIndex or 0) + 1, level = level,
                class = className, classFile = classFile, zone = zone, online = online,
                rawNote = officerNote, guid = guid, -- guid: für die Rasse (Analysis.lua)
                note = canView and strtrim(officerNote or "") or (shared[ns.NameKey(name)] or ""),
                twinks = {}, issues = {},
            }
            -- Wie lange offline? (Sekunden; nil, wenn online oder unbekannt)
            if not online and GetGuildRosterLastOnline then
                local years, months, days, hours = GetGuildRosterLastOnline(i)
                if years and not ns.IsSecret(years) then
                    e.offline = (((years or 0) * 365 + (months or 0) * 30 + (days or 0)) * 24 + (hours or 0)) * 3600
                end
            end
            table.insert(self.list, e)
            self.byKey[e.key] = e
        end
    end

    local twinkRank = self:TwinkRank()
    -- Main zur Offiziersnotiz finden – über Nachschlagetabellen statt jeder-gegen-jeden
    -- (gleiche Regeln wie ns.SameName: gleicher Name, oder Vorname, wenn eine Seite nur den Vornamen hat)
    -- byFirst[Vorname] ist der erste in der Liste, weitere mit demselben Vornamen hängen an e.nextFirst
    local byFirst = self.byFirst
    for i = #self.list, 1, -1 do
        local e = self.list[i]
        e.first = ns.FirstKey(e.key) or e.key
        e.nextFirst = byFirst[e.first]
        byFirst[e.first] = e
    end
    for _, e in ipairs(self.list) do
        if e.note ~= "" then
            local matches, seen = {}, {}
            local function Add(other)
                if other and other ~= e and not seen[other] then
                    seen[other] = true
                    table.insert(matches, other)
                end
            end
            local nk = ns.NameKey(e.note)
            if nk then
                Add(self.byKey[nk])
                local nf = ns.FirstKey(nk) or nk
                if nf == nk then
                    local other = byFirst[nk] -- Notiz nur mit Vornamen
                    while other do
                        Add(other)
                        other = other.nextFirst
                    end
                else
                    local other = self.byKey[nf]
                    if other and other.key == other.first then Add(other) end -- Mitglied heißt nur mit Vornamen
                end
            end
            if #matches == 1 then
                e.main = matches[1]
            elseif #matches > 1 then
                table.insert(e.issues, { short = "Main unklar", long = "Main-Name „" .. e.note .. "“ passt zu mehreren" })
            else
                table.insert(e.issues, { short = "Main fehlt", long = "Main „" .. e.note .. "“ ist nicht in der Gilde" })
            end
        end
    end

    for _, e in ipairs(self.list) do
        if e.main then e.source, e.trusted = "note", true end
    end

    -- Zuordnungen aus dem Addon gehen vor
    for _, e in ipairs(self.list) do
        local r = ns.db.links[e.key]
        if r then
            local m = r.main ~= "" and self:Find(r.main) or nil
            if r.main == "" then
                e.main, e.source, e.link = nil, "addon", r
                wipe(e.issues)
            elseif m and m ~= e then
                e.main, e.source, e.link = m, "addon", r
                -- Selbst gemeldet von einem Twink: zählt nicht für Offiziersrechte (sonst könnte sich
                -- jeder einen Offizier als Main eintragen)
                e.trusted = r.k == "o" or ns.SameName(r.by, r.main)
                wipe(e.issues)
            end
        end
    end

    -- Eigene Charaktere auf diesem Account kennt das Addon selbst (nur hier)
    local myMain = ns.db.myMain and self.byKey[ns.db.myMain]
    if myMain then
        for key in pairs(ns.db.myChars) do
            local e = self.byKey[key]
            if e and e ~= myMain and not e.main and not e.link then
                e.main, e.fromAccount, e.source, e.trusted = myMain, true, "account", true
            end
        end
    end

    -- Kreise aufbrechen (A Twink von B, B Twink von A): sonst hängt keiner von beiden an einem Main und
    -- beide verschwinden aus der Liste. Main wird, wer sich selbst im Addon als Main gemeldet hat, sonst
    -- der alphabetisch erste.
    for _, e in ipairs(self.list) do
        local seen, order, cur = {}, {}, e
        while cur and cur.main and not seen[cur] do
            seen[cur] = true
            table.insert(order, cur)
            cur = cur.main
        end
        if cur and seen[cur] then
            local circle, inCircle = {}, false
            for _, x in ipairs(order) do
                if x == cur then inCircle = true end
                if inCircle then table.insert(circle, x) end
            end
            table.sort(circle, function(a, b)
                local sa = a.link and a.link.main == "" or false
                local sb = b.link and b.link.main == "" or false
                if sa ~= sb then return sa end
                return a.name < b.name
            end)
            local top = circle[1]
            top.main = nil
            table.insert(top.issues, { short = "Kreis", long = "Main und Twink sind gegenseitig eingetragen – bitte Notiz oder Zuordnung prüfen" })
        end
    end
    -- Ketten (A Twink von B, B Twink von C): der Twink landet beim obersten Main, sonst wäre er unsichtbar
    for _, e in ipairs(self.list) do
        if e.main then
            local root, steps = e.main, 0
            while root.main and steps < 20 do root, steps = root.main, steps + 1 end
            e.root = root
        end
    end

    for _, e in ipairs(self.list) do
        local isTwinkRank = twinkRank ~= nil and e.rankOrder == twinkRank
        if e.main then
            if e.main.main then table.insert(e.issues, { short = "Main ist Twink", long = "Der Main ist selbst als Twink eingetragen" }) end
            local exempt = RANK_EXCEPTIONS[ns.Lower(strtrim(e.rank or ""))]
            if twinkRank and not isTwinkRank and not exempt then
                table.insert(e.issues, { short = "Rang fehlt", long = "Rang ist noch nicht „Twink“" })
            end
            table.insert((e.root or e.main).twinks, e)
        else
            if isTwinkRank then table.insert(e.issues, { short = "Kein Main", long = "Rang „Twink“, aber kein Main zugeordnet (Rechtsklick » „Twink von …“)" }) end
            table.insert(self.mains, e)
        end
    end

    -- Online, wenn irgendein Charakter des Spielers online ist
    for _, m in ipairs(self.mains) do
        m.onlineAs = m.online and m or nil
        table.sort(m.twinks, function(a, b) return a.name < b.name end)
        for _, t in ipairs(m.twinks) do
            if t.online and not m.onlineAs then m.onlineAs = t end
        end
    end
    table.sort(self.mains, function(a, b) return a.name < b.name end)

    -- Offiziere merken sich die Zuordnung accountweit: Twinks ohne Leserecht auf
    -- demselben Account sehen sie dann sofort, auch wenn kein Offizier online ist
    if canView then
        local pairsByKey = {}
        for _, e in ipairs(self.list) do
            if e.main and e.source == "note" then pairsByKey[e.key] = ns.ShortName(e.main.name) end
        end
        ns.db.twinkMap = { time = time(), from = ns.ShortName(ns.UnitFullName("player")), pairs = pairsByKey }
    end
    if self.pending then
        local p = self.pending
        self.pending = nil
        self:Receive(p.sender, p.data)
    end
    if self.linkQueue then
        local q = self.linkQueue
        self.linkQueue = nil
        for _, item in ipairs(q) do item() end
    end
end

-- Hat sich seit der letzten Auswertung etwas geändert, das eine neue Auswertung braucht? Der Server meldet die
-- Gildenliste auch, wenn alles gleich geblieben ist – dann spart das den teuren Neuaufbau (Hunderte Tabellen).
-- Liefert true bei Änderungen. Ein Zonenwechsel allein wird gleich hier nachgetragen (zweiter Wert: true).
function Members:RosterChanged()
    local count = GetNumGuildMembers()
    if #self.list == 0 or count ~= self.scannedCount or self:CanView() ~= self.scannedView then return true end
    local moved = false
    for i = 1, count do
        local e = self.list[i]
        local name, rankName, rankIndex, level, _, zone, _, officerNote, online = GetGuildRosterInfo(i)
        if not e or e.index ~= i or ns.IsSecret(name) or ns.IsSecret(level) or ns.IsSecret(zone) or ns.IsSecret(online)
            or name ~= e.name or rankName ~= e.rank or (rankIndex or 0) + 1 ~= e.rankOrder or level ~= e.level
            or online ~= e.online or (self.scannedView and officerNote ~= e.rawNote) then
            return true
        end
        if zone ~= e.zone then e.zone, moved = zone, true end
    end
    return false, moved
end

-- Zuordnung verteilen (Offiziere) und empfangen (alle) --------------------------
function Members:BuildMap()
    local parts = {}
    for _, e in ipairs(self.list) do
        if e.main and e.source == "note" then table.insert(parts, ns.ShortName(e.name) .. "=" .. ns.ShortName(e.main.name)) end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

function Members:Share(force)
    if not self:CanView() or #self.list == 0 then return end
    local data = self:BuildMap()
    local now = GetTime()
    if not force and data == self.lastShared and now - (self.lastShareTime or -SHARE_INTERVAL) < SHARE_INTERVAL then return end
    self.lastShared, self.lastShareTime = data, now
    self.shareRequested = false
    ns.Comm:SendLarge("TWM", time() .. "#" .. data, "GUILD")
end

function Members:Receive(sender, data)
    if self:CanView() then return end -- Offiziere haben die echten Notizen
    if #self.list == 0 then
        self.pending = { sender = sender, data = data } -- erst prüfen, wenn die Gildenliste da ist
        return
    end
    local from = self:Find(sender)
    if not from or from.rankOrder > TRUSTED_RANKS then return end
    local stamp, list = data:match("^(%d+)#(.*)$")
    if not stamp then return end
    local pairsByKey = {}
    for twink, main in list:gmatch("([^=;]+)=([^;]+)") do
        pairsByKey[ns.NameKey(twink)] = main
    end
    ns.db.twinkMap = { time = tonumber(stamp), from = from.display, pairs = pairsByKey }
    self:Scan()
    ns:Fire("MEMBERS_UPDATE")
end

ns.Comm.handlers.TWM = function(sender, parts)
    Members.shareRequested = false -- ein anderer Offizier verteilt gerade
    local data = ns.Comm:Assemble(sender, parts)
    if data then Members:Receive(sender, data) end
end

-- Mitglied fragt nach der Zuordnung: ein Offizier antwortet, zufällig verzögert,
-- damit nicht alle gleichzeitig senden
ns.Comm.handlers.TWQ = function()
    if not Members:CanView() or Members.shareRequested then return end
    Members.shareRequested = true
    C_Timer.After(2 + math.random() * 5, function()
        if Members.shareRequested then Members:Share(true) end
    end)
end

function Members:RequestMap()
    if self.requested or self:CanView() or not IsInGuild() then return end
    self.requested = true
    ns.Comm:Send("TWQ", nil, "GUILD")
end

-- Wer ist nach einem Austritt noch vom selben Spieler in der Gilde?
-- name: der ausgetretene Charakter; mainName: sein Main zum Zeitpunkt des Austritts (falls bekannt).
-- Liefert die Charaktere (Main zuerst) und den Main, falls der noch da ist.
function Members:LeftBehind(name, mainName)
    local out, seen = {}, {}
    local function Add(e)
        if e and not seen[e] and not ns.SameName(e.name, name) then
            seen[e] = true
            table.insert(out, e)
        end
    end
    local main = mainName and mainName ~= "" and self:Find(mainName) or nil
    if not main then
        local r = ns.db.links[ns.NameKey(name) or ""]
        if r and r.main ~= "" then main = self:Find(r.main) end
    end
    if main then
        main = main.root or main.main or main
        Add(main)
        for _, t in ipairs(main.twinks) do Add(t) end
    end
    -- Twinks, deren Offiziersnotiz oder Zuordnung noch auf den Ausgetretenen zeigt
    for _, e in ipairs(self.list) do
        if not e.main then
            local r = ns.db.links[e.key]
            if (e.note ~= "" and ns.SameName(e.note, name)) or (r and r.main ~= "" and ns.SameName(r.main, name)) then Add(e) end
        end
    end
    return out, main
end

function Members:Find(name)
    local key = ns.NameKey(name)
    if not key then return nil end
    if self.byKey[key] then return self.byKey[key] end
    -- Gleiche Regeln wie ns.SameName, aber nachgeschlagen statt die ganze Gilde durchzugehen:
    -- gesucht nur mit Vornamen → der erste mit diesem Vornamen; sonst ein Mitglied, das nur den Vornamen trägt
    local first = ns.FirstKey(key)
    if first == key then return self.byFirst[key] end
    return self.byKey[first]
end

-- Zuordnung im Addon -------------------------------------------------------------
local function CleanName(s) return (tostring(s or ""):gsub("[%^~\t\r\n|]", "")) end

local function Encode(r)
    return table.concat({ CleanName(r.twink), CleanName(r.main), r.t, CleanName(r.by), r.k }, "^")
end

local function Decode(text)
    local twink, main, t, by, k = strsplit("^", text)
    t = tonumber(t)
    if not twink or twink == "" or not t or (k ~= "o" and k ~= "s") then return nil end
    return { twink = twink, main = main or "", t = t, by = by or "", k = k }
end

-- Ist die Gildenliste noch nicht da, später prüfen (Rechte hängen am Rang)
local function WhenListReady(fn)
    if #Members.list > 0 then return fn() end
    Members.linkQueue = Members.linkQueue or {}
    table.insert(Members.linkQueue, fn)
end

-- Eintrag übernehmen, wenn er gültig und neuer ist. Gibt true zurück, wenn sich etwas geändert hat.
function Members:AcceptLink(r)
    local key = ns.NameKey(r.twink)
    if not key then return false end
    if r.k == "o" then
        if not ns.Board:IsOfficer(r.by) then return false end
    elseif not (ns.SameName(r.by, r.twink) or (r.main ~= "" and ns.SameName(r.by, r.main))) then
        return false -- selbst melden darf man nur für die eigenen Charaktere
    end
    local old = ns.db.links[key]
    if old then
        if old.k == "o" and r.k == "s" then return false end -- Offizier schlägt Selbstmeldung
        local newer = r.t > old.t or (r.k == "o" and old.k == "s")
        if not newer then return false end
        if old.main == r.main and old.k == r.k then
            old.t = r.t
            return false
        end
    end
    ns.db.links[key] = r
    self.dirty = true
    return true
end

function Members:NewestLink()
    local t = 0
    for _, r in pairs(ns.db.links) do
        if r.t > t then t = r.t end
    end
    return t
end

local function Changed()
    Members:Scan()
    ns:Fire("MEMBERS_UPDATE")
end

-- Offizier: Twink zuordnen (mainName = nil oder "" → kein Twink)
function Members:SetLink(twinkName, mainName)
    if not ns.Board:AmOfficer() then
        ns.Print("Twinks zuordnen dürfen nur Offiziere.")
        return
    end
    local key = ns.NameKey(twinkName)
    local old = key and ns.db.links[key]
    local r = {
        twink = twinkName, main = mainName or "", by = ns.UnitFullName("player") or "", k = "o",
        t = math.max(time(), old and old.t + 1 or 0),
    }
    ns.db.links[key] = r
    ns.Comm:Send("LNK", Encode(r), "GUILD")
    Changed()
    ns.Print(ns.ShortName(twinkName) .. (r.main == "" and " ist jetzt als Main eingetragen."
        or (" ist jetzt ein Twink von " .. ns.ShortName(r.main) .. ".")))
end

-- Neuer Twink meldet sich nach dem Beitritt selbst seinem Main zu (Knopf „Der Gilde beitreten“ → „Ich bin ein Twink“).
-- Eine Zuordnung der Leitung bleibt bestehen.
function Members:LinkMeAsTwink(mainName)
    local me = ns.UnitFullName("player")
    local key = ns.NameKey(me)
    if not key or not mainName or mainName == "" or ns.SameName(mainName, me) then return false end
    local old = ns.db.links[key]
    if old and old.k == "o" then return false end
    local r = { twink = me, main = mainName, by = me, k = "s", t = math.max(time(), old and old.t + 1 or 0) }
    ns.db.links[key] = r
    ns.Comm:Send("LNK", Encode(r), "GUILD")
    Changed()
    return true
end

function Members:Links()
    local list = {}
    for _, r in pairs(ns.db.links) do table.insert(list, r) end
    table.sort(list, function(a, b) return a.t > b.t end)
    return list
end

ns.Comm.handlers.LNK = function(sender, parts)
    local r = Decode(parts[2] or "")
    if not r or not ns.SameName(r.by, sender) then return end
    WhenListReady(function()
        if Members:AcceptLink(r) then Changed() end
    end)
end

-- Einloggen: Stand vergleichen; wer Neueres hat, schickt alles (zufällig verzögert –
-- kommt in der Zeit schon eine Antwort von jemand anderem, entfällt die eigene)
ns.Comm.handlers.LNQ = function(_, parts)
    local theirs = tonumber(parts[2]) or 0
    if Members:NewestLink() <= theirs then return end
    Members.linkAnswer = true
    C_Timer.After(3 + math.random() * 6, function()
        if not Members.linkAnswer then return end
        Members.linkAnswer = nil
        local items = {}
        for _, r in pairs(ns.db.links) do table.insert(items, Encode(r)) end
        if #items > 0 then
            ns.WhenChatFree(function() ns.Comm:SendLarge("LNA", table.concat(items, "~"), "GUILD") end)
        end
    end)
end

ns.Comm.handlers.LNA = function(sender, parts)
    local data = ns.Comm:Assemble(sender, parts)
    if not data then return end
    Members.linkAnswer = nil
    WhenListReady(function()
        local changed = false
        for item in data:gmatch("[^~]+") do
            local r = Decode(item)
            if r and Members:AcceptLink(r) then changed = true end
        end
        if changed then Changed() end
    end)
end

function Members:RequestLinks()
    if self.linksRequested or not IsInGuild() then return end
    self.linksRequested = true
    ns.Comm:Send("LNQ", tostring(self:NewestLink()), "GUILD")
end

-- Eigene Charaktere (accountweit) -----------------------------------------------
function Members:RememberMe()
    local name = ns.UnitFullName("player")
    local key = ns.NameKey(name)
    if not key then return end
    local class, classFile = UnitClass("player")
    local guild = IsInGuild() and GetGuildInfo("player") or nil
    local old = ns.db.myChars[key]
    if not old or old.guild ~= guild then self.dirty = true end -- beim nächsten Mal ganz auswerten
    ns.db.myChars[key] = {
        name = name, class = class, classFile = classFile, level = UnitLevel("player"),
        guild = guild, seen = time(),
    }
end

function Members:MyMain()
    local main = ns.db.myMain and ns.db.myChars[ns.db.myMain]
    return main
end

function Members:SetMyMain()
    self:RememberMe()
    ns.db.myMain = ns.PlayerKey()
    self.dirty = true
    ns.Print("Dieser Charakter ist jetzt dein Main. Deine Twinks werden der Gilde gemeldet.")
    self:SelfLinks(ns.UnitFullName("player"), self:MyChars(), ns.UnitFullName("player"))
    self:AnnounceMine(true)
    ns:Fire("MEMBERS_UPDATE")
end

-- Eigene Charaktere in dieser Gilde
function Members:MyChars()
    local guild = IsInGuild() and GetGuildInfo("player")
    local names = {}
    for _, c in pairs(ns.db.myChars) do
        if guild and c.guild == guild then table.insert(names, c.name) end
    end
    return names
end

-- An die Gilde: „Main ist X, meine Charaktere in dieser Gilde sind A;B;C“
function Members:AnnounceMine(force)
    if not IsInGuild() then return end
    if self.announced and not force then return end
    local main = self:MyMain()
    local guild = GetGuildInfo("player")
    if not main or not guild or main.guild ~= guild then return end
    local names = self:MyChars()
    if #names < 2 then return end
    self.announced = true
    ns.Comm:Send("CHARS", main.name .. "\t" .. table.concat(names, ";"), "GUILD")
end

-- Selbst gemeldete Charaktere als Zuordnung übernehmen (bei allen, auch beim Absender)
function Members:SelfLinks(main, chars, sender)
    local changed = false
    for _, name in ipairs(chars) do
        local key = ns.NameKey(name)
        local old = key and ns.db.links[key]
        if ns.SameName(name, main) then
            -- Der Main selbst: eine alte Selbstmeldung als Twink aufheben
            if old and old.k == "s" and old.main ~= "" then
                changed = self:AcceptLink({ twink = name, main = "", t = math.max(time(), old.t + 1), by = sender, k = "s" }) or changed
            end
        elseif not (old and ns.SameName(old.main, main)) then
            changed = self:AcceptLink({ twink = name, main = main, t = math.max(time(), old and old.t + 1 or 0), by = sender, k = "s" }) or changed
        end
    end
    return changed
end

ns.Comm.handlers.CHARS = function(sender, parts)
    local main, list = parts[2], parts[3]
    if not main or not list then return end
    local chars = {}
    for name in list:gmatch("[^;]+") do table.insert(chars, name) end
    -- Nur übernehmen, wenn der Absender selbst einer dieser Charaktere ist
    local fromOwner = false
    for _, name in ipairs(chars) do
        if ns.SameName(name, sender) then fromOwner = true end
    end
    if not fromOwner then return end
    WhenListReady(function()
        if Members:SelfLinks(main, chars, sender) then Changed() end
    end)
end

-- Events -------------------------------------------------------------------------
-- Die Gildenliste meldet sich in großen Gilden alle paar Sekunden. Auswerten höchstens alle
-- 5 Sekunden (gesammelt), damit es beim Spielen nicht ruckelt.
local SCAN_GAP = 5
-- Hat sich nichts geändert, bleibt es beim Vergleich (RosterChanged). Einmal pro Minute wird trotzdem ganz
-- ausgewertet: für „zuletzt online“, die Chronik (Austritte gelten erst beim zweiten Abgleich) und Nachrichten,
-- die auf jemanden warten.
local FULL_GAP = 60
Members.perf = { scans = 0, skipped = 0, events = 0, lastMs = 0, maxMs = 0, since = 0 }
local lastScan, lastFull, scanQueued = -SCAN_GAP, -FULL_GAP, false
local function RunScan()
    scanQueued = false
    lastScan = GetTime()
    if not Members.dirty and lastScan - lastFull < FULL_GAP then
        local changed, moved = Members:RosterChanged()
        if not changed then
            Members.perf.skipped = Members.perf.skipped + 1
            if moved then ns.UI:QueueRefresh() end -- nur die Spalte „Zone“
            return
        end
    end
    lastFull = lastScan
    local start = debugprofilestop and debugprofilestop()
    Members:Scan()
    Members:RememberMe()
    Members:AnnounceMine()
    Members:Share()
    Members:RequestMap()
    Members:RequestLinks()
    ns:Fire("MEMBERS_UPDATE")
    if start then
        local ms = debugprofilestop() - start
        local p = Members.perf
        p.scans, p.lastMs, p.maxMs = p.scans + 1, ms, math.max(p.maxMs, ms)
    end
end
ns:On("GUILD_ROSTER_UPDATE", function()
    Members.perf.events = Members.perf.events + 1
    if scanQueued then return end
    local wait = lastScan + SCAN_GAP - GetTime()
    if wait <= 0 then
        RunScan()
    else
        scanQueued = true
        C_Timer.After(wait, RunScan)
    end
end)
ns:On("PLAYER_LOGIN", function()
    Members.perf.since = GetTime()
    Members:RememberMe()
    C_Timer.After(8, function()
        if IsInGuild() then C_GuildInfo.GuildRoster() end
    end)
end)

-- Einloggen im Chat ---------------------------------------------------------------------
-- „[Alpha Elternabend] ist jetzt online.“ bekommt bei Twinks den Main dazu: „(Twink von Beta Lux)“.
-- So erkennt man auch bei fremden Namen, wer da gerade kommt.
-- Woran erkennt man die Meldung? Am festen Text hinter dem Namen („ ist jetzt online.“), unabhängig davon, ob der
-- Name als Link, mit Zusätzen im Link oder ganz ohne Link kommt. Farben werden beim Vergleich ignoriert.
local function NoColor(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")) end
local onlineSuffix
do
    local text = ERR_FRIEND_ONLINE_SS -- deutsch: „|Hplayer:%s|h[%s]|h ist jetzt online.“
    if type(text) == "string" then
        local tail = NoColor(text):match("^.*%%s(.-)$") or ""
        tail = tail:gsub("^%]|h", "")
        if #tail >= 4 then onlineSuffix = tail end
    end
end

-- Für die Fehlersuche (/ea einlogtest): die letzte Systemmeldung, in der „online“ vorkam
Members.lastOnlineSeen = nil

-- Liefert die ergänzte Zeile – oder nil, wenn es keine Einlog-Meldung eines Twinks mit bekanntem Main ist
function Members:OnlineLine(msg)
    if type(msg) ~= "string" or ns.IsSecret(msg) then return nil end
    local clean = NoColor(msg)
    if clean:lower():find("online", 1, true) then self.lastOnlineSeen = msg end
    if not onlineSuffix then return nil end
    local at = clean:find(onlineSuffix, 1, true)
    if not at then return nil end
    -- Name: aus dem Spieler-Link, sonst der Text vor dem festen Teil (ohne eckige Klammern)
    local name = msg:match("|Hplayer:([^|:]+)")
    if not name then
        name = clean:sub(1, at - 1):gsub("|H.-|h", ""):gsub("|h", ""):gsub("[%[%]]", "")
        name = strtrim(name)
    end
    if not name or name == "" then return nil end
    local e = self:Find(name)
    local main = e and e.main
    if not main or main == e then return nil end
    local color = RAID_CLASS_COLORS and main.classFile and RAID_CLASS_COLORS[main.classFile]
    local shown = ns.ShortName(main.name) or main.name
    if color and color.colorStr then shown = "|c" .. color.colorStr .. shown .. "|r" end
    return msg .. " (Twink von " .. shown .. ")"
end

-- /ea einlogtest: zeigt, was das Spiel beim Einloggen meldet und ob das Addon es erkennt
function Members:OnlineTest()
    local function Show(s) return (tostring(s):gsub("|", "||")) end
    ns.Print("Einlog-Meldung laut Spiel: " .. Show(ERR_FRIEND_ONLINE_SS or "(fehlt)"))
    ns.Print("Fester Teil, an dem ich sie erkenne: „" .. Show(onlineSuffix or "(keiner)") .. "“")
    if self.lastOnlineSeen then
        ns.Print("Letzte Meldung mit „online“: " .. Show(self.lastOnlineSeen))
        local line = self:OnlineLine(self.lastOnlineSeen)
        if line then
            ns.Print("Erkannt – ergänzt wird: " .. line)
        else
            -- Warum nicht? Den Namen heraussuchen und sagen, was das Addon über ihn weiß
            local name = self.lastOnlineSeen:match("|Hplayer:([^|:]+)")
            local e = name and self:Find(name)
            if not name then
                ns.Print("Dazu wurde nichts ergänzt: In der Meldung steht kein Spielername, den ich erkenne.")
            elseif not e then
                ns.Print("Dazu wurde nichts ergänzt: " .. name .. " steht nicht in der Gildenliste.")
            elseif e.twinks and #e.twinks > 0 then
                ns.Print("Dazu wurde nichts ergänzt: " .. name .. " ist selbst ein Main (" .. #e.twinks
                    .. (#e.twinks == 1 and " Twink" or " Twinks") .. "). Der Zusatz kommt nur, wenn ein Twink einloggt.")
            else
                ns.Print("Dazu wurde nichts ergänzt: Für " .. name .. " ist kein Main hinterlegt – also ein Main ohne Twinks "
                    .. "oder ein Twink, der noch nicht zugeordnet ist.")
            end
        end
    else
        ns.Print("Seit dem Einloggen kam noch keine Meldung mit „online“ im Chat an.")
    end
end

-- Gilden- und Offizierschat: Schreibt ein Twink, steht der Vorname des Mains in Klammern vor der Nachricht –
-- „[Alpha Elternabend]: (Beta) Hat jemand Lust auf Barrow Deeps?“. Mains bleiben unmarkiert.
-- (Am Namen selbst ändert das Addon nichts: An ihm hängt der Klick zum Anflüstern.)
function Members:ChatPrefix(sender)
    if type(sender) ~= "string" or ns.IsSecret(sender) then return nil end
    local e = self:Find(sender)
    local main = e and e.main
    if not main or main == e then return nil end
    local first = (ns.ShortName(main.name) or main.name):match("^(%S+)")
    if not first then return nil end
    local color = RAID_CLASS_COLORS and main.classFile and RAID_CLASS_COLORS[main.classFile]
    if color and color.colorStr then first = "|c" .. color.colorStr .. first .. "|r" end
    return "(" .. first .. ") "
end

local addFilter = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
if addFilter then
    addFilter("CHAT_MSG_SYSTEM", function(_, _, msg, ...)
        if not ns.Opt("chatOnline") then return false end
        local ok, line = pcall(Members.OnlineLine, Members, msg)
        if ok and line then return false, line, ... end
        return false
    end)
    local function MainInChat(_, _, msg, sender, ...)
        if type(msg) ~= "string" or ns.IsSecret(msg) or not ns.Opt("chatMain") then return false end
        local ok, prefix = pcall(Members.ChatPrefix, Members, sender)
        if ok and prefix then return false, prefix .. msg, sender, ... end
        return false
    end
    addFilter("CHAT_MSG_GUILD", MainInChat)
    addFilter("CHAT_MSG_OFFICER", MainInChat)
end
