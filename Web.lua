-- Elternabend Raid: Austausch mit gilde-elternabend.de
--
-- Ein Addon kann im Spiel nicht ins Internet. Der Austausch läuft deshalb über
-- Texte zum Kopieren und Einfügen:
--   Webseite → Addon: Der Raidplaner gibt einen Raid mit Anmeldungen und
--                     Wunschliste (bzw. Soft-Reserves) als Text aus ("#ELTERNABEND-RAID").
--   Addon → Webseite: Nach dem Raid erzeugt das Addon einen Bericht mit
--                     Anwesenheit, Bossen und Beute ("#ELTERNABEND-BERICHT").
-- Das genaue Format steht in der README.md.
local _, ns = ...

local Web = {}
ns.Web = Web

local FORMAT_VERSION = 1
local SESSION_TIMEOUT = 6 * 3600 -- nach 6 Stunden Pause beginnt ein neuer Raid

local function Split(line)
    local fields = {}
    for field in (line .. ";"):gmatch("([^;]*);") do
        table.insert(fields, strtrim(field))
    end
    return fields
end

local function Clean(s)
    if s == nil then return "" end
    return (tostring(s):gsub("[;\r\n|]", " "))
end

-- Import ---------------------------------------------------------------------
-- Erkennt das Format des Raidplaners und fällt sonst auf softres.it-CSV zurück.
function Web:Import(text)
    text = text or ""
    if text:find("#ELTERNABEND%-RAID") then
        return self:ImportPlan(text)
    end
    return ns.SR:Import(text)
end

-- opts.from: Raid kam von der Raidleitung über das Addon (still übernehmen, nicht weiterverteilen)
function Web:ImportPlan(text, opts)
    opts = opts or {}
    local plan = { signups = {}, importedAt = time(), raw = text, from = opts.from }
    local entries = {}
    local dates = {} -- kommende Raidtermine für den Kalender („termin;…“)
    local prio, wishes, prioCount = {}, {}, 0 -- Loot-Wunschlisten („wunsch;…“, „prio;…“, „gleich;…“, „zweit;…“)
    local ties, off = {}, {}
    local dkp, dkpMin, dkpCount = {}, 0, 0 -- DKP („dkpregel;…“, „dkp;…“)

    for line in text:gmatch("[^\r\n]+") do
        local f = Split(line)
        local kind = (f[1] or ""):lower()
        if kind == "raid" then
            plan.id, plan.title, plan.template, plan.date = f[2], f[3], f[4], f[5]
        elseif kind == "loot" and f[2] and f[2] ~= "" then
            -- loot;wunschliste|sr|dkp – nach welcher Regel die Beute in diesem Raid verteilt wird
            plan.loot = f[2]:lower()
        elseif kind == "spieler" and f[2] and f[2] ~= "" then
            local key = ns.NameKey(f[2])
            if key then
                plan.signups[key] = { name = f[2], class = f[3], role = (f[4] or ""):lower(),
                    status = (f[5] ~= nil and f[5] ~= "") and f[5]:lower() or "dabei" }
            end
        elseif kind == "gruppe" and tonumber(f[2]) then
            -- Raidgruppe aus dem Raidplaner: gruppe;Nummer;Name;Name;…
            local g = tonumber(f[2])
            if g >= 1 and g <= 8 then
                plan.groups = plan.groups or {}
                plan.groups[g] = {}
                for i = 3, math.min(#f, 7) do
                    if f[i] ~= "" then table.insert(plan.groups[g], f[i]) end
                end
            end
        elseif kind == "termin" and f[2] and tonumber(f[4]) then
            -- termin;ID;Name;Start;Dauer;Zusagen;Plätze;Status → Zeile im Format des Kalenders
            table.insert(dates, table.concat({ "R", f[2], (f[3] or ""):gsub("[%^~]", " "), f[4], tonumber(f[5]) or 120,
                tonumber(f[6]) or 0, tonumber(f[7]) or 0, f[8] or "offen" }, "^"))
        elseif kind == "wunsch" and f[2] and f[2] ~= "" and tonumber(f[3]) then
            -- wunsch;Charakter;ItemID;Platz – wer das Item auf seiner Wunschliste hat
            local id = tonumber(f[3])
            wishes[id] = wishes[id] or {}
            table.insert(wishes[id], { name = f[2], rank = tonumber(f[4]) or 0 })
        elseif kind == "prio" and tonumber(f[2]) and f[3] and f[3] ~= "" then
            -- prio;ItemID;Name,Name,… – Reihenfolge, in der es vergeben wird
            local names = {}
            for n in f[3]:gmatch("[^,]+") do
                n = strtrim(n)
                if n ~= "" then table.insert(names, n) end
            end
            if #names > 0 then
                prio[tonumber(f[2])] = names
                prioCount = prioCount + 1
            end
        elseif kind == "gleich" and tonumber(f[2]) and f[3] and f[3] ~= "" then
            -- gleich;ItemID;Name,Name,… – Gleichstand, wird im Raid ausgewürfelt
            local group = {}
            for n in f[3]:gmatch("[^,]+") do
                n = strtrim(n)
                if n ~= "" then table.insert(group, n) end
            end
            if #group > 1 then
                local id = tonumber(f[2])
                ties[id] = ties[id] or {}
                table.insert(ties[id], group)
            end
        elseif kind == "zweit" and tonumber(f[2]) and f[3] and f[3] ~= "" then
            -- zweit;ItemID;Name,Name,… – Wünsche nur für den Zweitspec, erst nach allen Hauptspec-Wünschen
            local id = tonumber(f[2])
            for n in f[3]:gmatch("[^,]+") do
                local key = ns.NameKey(strtrim(n))
                if key then
                    off[id] = off[id] or {}
                    off[id][key] = strtrim(n)
                end
            end
        elseif kind == "dkpregel" then
            dkpMin = tonumber(f[2]) or 0
        elseif kind == "dkp" and f[2] and f[2] ~= "" and tonumber(f[3]) then
            local key = ns.NameKey(f[2])
            if key then
                dkp[key] = { name = f[2], n = tonumber(f[3]) }
                dkpCount = dkpCount + 1
            end
        elseif kind == "sr" and f[2] and tonumber(f[3]) then
            table.insert(entries, { name = f[2], itemId = tonumber(f[3]), itemName = f[4], boss = f[5] ~= "" and f[5] or nil, plus = 0 })
        end
    end

    if not plan.id and next(plan.signups) == nil and #entries == 0 and prioCount == 0 and dkpCount == 0 then
        if not opts.from then ns.Print("|cffff5555Import fehlgeschlagen:|r Keine Raid-Daten gefunden.") end
        return false
    end

    ns.db.plan = plan
    ns.SR:SetEntries(entries, "Raidplaner" .. (plan.title and (": " .. plan.title) or ""))
    -- Ohne Wunschlisten-Zeilen wird die alte Liste entfernt (der Raid wird dann nicht nach Wunschliste verteilt)
    ns.WL:Set(prio, wishes, plan.title, nil, ties, off)
    ns.DKP:Set(dkp, dkpMin)
    local count = 0
    for _ in pairs(plan.signups) do count = count + 1 end
    local lootText = Web:LootMode() == "wunschliste" and string.format("%d Wünsche", ns.WL:WishCount())
        or string.format("%d Soft-Reserves", #entries)
    if opts.from then
        -- Von der Raidleitung bekommen: eine Zeile reicht
        ns.Print(string.format("Raid „%s“ von %s übernommen: %d Anmeldungen, %s%s.", plan.title or "?", opts.from,
            count, lootText, plan.groups and ", Raidgruppen" or ""))
        if prioCount > 0 then ns.WL:PrintOwn() end
        if dkpCount > 0 then ns.DKP:PrintOwn() end
        ns:Fire("ROSTER_UPDATE")
        ns:Fire("PLAN_IMPORTED")
        return true
    end
    ns.Print(string.format("Raid „%s“ geladen: %d Anmeldungen, %s%s%s.", plan.title or "?", count, lootText,
        prioCount > 0 and (", Wunschliste mit Prio für " .. prioCount .. (prioCount == 1 and " Item" or " Items")) or "",
        plan.groups and " – mit Raidgruppen (Raid » Übersicht » Raidgruppen)" or ""))
    if prioCount > 0 then ns.WL:PrintOwn(true) end
    if dkpCount > 0 then
        ns.Print("DKP-Raid: Beute wird per Bieterrunde verteilt (" .. dkpCount .. " Punktestände).")
        ns.DKP:PrintOwn(true)
    end
    -- Ein Text für alles: die Raidtermine gleich in den Kalender (nur Offiziere dürfen sie verteilen)
    if #dates > 0 and ns.Board:AmOfficer() then
        local ok, n, changed = ns.Calendar:Import("EART1^" .. time() .. "\n" .. table.concat(dates, "\n"), true)
        if ok and changed then
            ns.Print(n .. (n == 1 and " Raidtermin" or " Raidtermine") .. " im Kalender aktualisiert und an die Gilde geschickt.")
        end
    end
    -- Im Schlachtzug als Leitung: gleich an alle verteilen (Anmeldungen, Raidgruppen, Soft-Reserves, Loot-Listen)
    if IsInRaid() and ns.IsTrusted(ns.UnitFullName("player")) then
        C_Timer.After(1, function() ns.SR:Broadcast(true) end)
        ns.Print("Der Raid geht automatisch an alle in der Gruppe – wer später dazukommt, bekommt ihn auch.")
    end
    ns:Fire("ROSTER_UPDATE")
    ns:Fire("PLAN_IMPORTED")
    return true
end

-- Lootregel des geladenen Raids: „wunschliste“, „sr“ (Soft-Reserve) oder „dkp“.
-- Steht im Raid-Text („loot;…“); bei älteren Texten aus dem, was mitkam – die Gilde verteilt nach Wunschliste.
local LOOT_MODES = { wunschliste = true, sr = true, dkp = true }
function Web:LootMode()
    local plan = ns.db and ns.db.plan
    if plan and LOOT_MODES[plan.loot or ""] then return plan.loot end
    if ns.DKP:Active() then return "dkp" end
    if ns.SR:Count() > 0 and not ns.WL:Data() then return "sr" end
    return "wunschliste"
end

-- Raid an die Gruppe: Die Raidleitung schickt den ganzen Raid-Text (wie aus dem Raidplaner), alle in der Gruppe
-- aus der Gilde übernehmen ihn – so sieht jeder Anmeldungen, Raidgruppen und Soft-Reserves, auch ohne die App.
--   PLN  Raid-Text (in Teilen)   Leiter/Assistent → Gruppe (mit „An Gruppe senden“, nach dem Laden, für Nachzügler)
ns.Comm.handlers.PLN = function(sender, parts)
    ns.Comm.srqPending = false
    local data = ns.Comm:Assemble(sender, parts)
    if not data or not IsInRaid() or not ns.IsTrusted(sender) or ns.SameName(sender, ns.UnitFullName("player")) then return end
    -- Raiddaten gehören der Gilde: Gäste bekommen nur die Soft-Reserves (SRS), nicht die Anmeldungen
    if not ns.Info:AtHome() then return end
    local own = ns.db.plan
    if own and own.raw == data then return end
    Web:ImportPlan(data, { from = ns.ShortName(sender) })
end

-- Raid-Protokoll (Anwesenheit und Bosse) -----------------------------------
function Web:StartSession(silent)
    local name, instanceType = GetInstanceInfo()
    local plan = ns.db.plan
    ns.db.session = {
        id = time(),
        start = time(),
        last = time(),
        raidId = plan and plan.id,
        title = plan and plan.title,
        instance = instanceType == "raid" and name or nil,
        players = {},
        bosses = {},
    }
    self:Track()
    if not silent then ns.Print("Raid-Bericht gestartet. Anwesenheit, Bosse und Beute werden mitgeschrieben – beenden unter Raid » Webseite.") end
    ns:Fire("SESSION_UPDATE")
end

function Web:EndSession()
    local s = ns.db.session
    if not s or s.ended then return end
    s.ended = time()
    if ns.Sync:HasApp() and ns.UI:IsLeader() and s.raidId and s.raidId ~= "" then
        ns.Print("Raid-Bericht beendet. Die App überträgt ihn nach dem Ausloggen von selbst an die Webseite.")
    else
        ns.Print("Raid-Bericht beendet. Unter Raid » Webseite „Bericht erzeugen“ klicken und im Raidplaner einfügen.")
    end
    ns:Fire("SESSION_UPDATE")
end

function Web:IsRunning()
    local s = ns.db.session
    return s ~= nil and not s.ended
end

-- Jede Minute: alle anwesenden Spieler erhalten eine Minute Anwesenheit
function Web:Track()
    local s = ns.db.session
    if not s or s.ended or not IsInGroup() then return end
    s.last = time()
    local name, instanceType = GetInstanceInfo()
    if instanceType == "raid" and not s.instance then s.instance = name end
    if instanceType == "raid" then s.inRaid = true end
    -- Wer im Raid Leiter oder Assistent war, bekommt beim Verlassen den Hinweis zum Beenden
    if ns.IsTrusted(ns.UnitFullName("player")) then s.lead = true end
    for _, m in ipairs(ns.Raid.members) do
        if m.online then
            local p = s.players[m.key]
            if not p then
                p = { name = ns.ShortName(m.name), class = m.class, classFile = m.classFile, first = time(), minutes = 0 }
                s.players[m.key] = p
            end
            p.minutes = p.minutes + 1
        end
    end
end

local function CheckAutoStart()
    if not ns.db or not ns.db.settings.autoSession or not IsInRaid() then return end
    local _, instanceType = GetInstanceInfo()
    if instanceType ~= "raid" then return end
    local s = ns.db.session
    if s and not s.ended and time() - (s.last or 0) < SESSION_TIMEOUT then return end
    Web:StartSession(true)
    if ns.Opt("notices") then ns.Print("Raid-Instanz betreten – der Raid-Bericht schreibt mit.") end
end

ns:Listen("INIT", function()
    C_Timer.NewTicker(60, function() Web:Track() end)
end)
-- Hinweis statt automatischem Ende: Wer den Raid verlässt (Gruppe verlassen oder 5 Minuten außerhalb der Instanz),
-- wird gefragt, ob der Raid-Bericht beendet werden soll. Nie von selbst – rein und raus, ein Absturz oder ein
-- Neustart beenden nichts. Nur für Gildenleitung und Raidleitung; höchstens alle 20 Minuten.
local ASK_AFTER_LEAVE = 5 * 60
local ASK_PAUSE = 20 * 60
function Web:AskEnd(reason)
    local s = ns.db and ns.db.session
    if not s or s.ended then return end
    if not (s.lead or ns.UI:IsLeader()) then return end
    if s.asked and time() - s.asked < ASK_PAUSE then return end
    s.asked = time()
    StaticPopup_Show("ELTERNABEND_END_REPORT", reason)
end

local function CheckLeftInstance()
    local s = ns.db and ns.db.session
    if not s or s.ended or not s.inRaid then return end
    local _, instanceType = GetInstanceInfo()
    if instanceType == "raid" then return end
    local stamp = time()
    s.leftAt = stamp
    C_Timer.After(ASK_AFTER_LEAVE, function()
        local cur = ns.db.session
        local _, now = GetInstanceInfo()
        if cur == s and not s.ended and s.leftAt == stamp and now ~= "raid" then
            Web:AskEnd("Du bist seit ein paar Minuten nicht mehr in der Raid-Instanz.")
        end
    end)
end

ns:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, CheckAutoStart) C_Timer.After(4, CheckLeftInstance) end)
ns:On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(3, CheckAutoStart) C_Timer.After(4, CheckLeftInstance) end)
ns:On("GROUP_LEFT", function()
    C_Timer.After(2, function() Web:AskEnd("Du hast die Raidgruppe verlassen.") end)
end)

StaticPopupDialogs["ELTERNABEND_END_REPORT"] = {
    text = "%s\n\nIst der Raid vorbei? Dann den Raid-Bericht beenden, damit Anwesenheit und Beute auf die Webseite kommen.",
    button1 = "Raid-Bericht beenden",
    button2 = "Läuft weiter",
    OnAccept = function()
        Web:EndSession()
        if not (ns.Sync:HasApp() and ns.UI:IsLeader()) then ns.UI:ShowReport() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

ns:On("ENCOUNTER_END", function(encounterID, encounterName, difficultyID, groupSize, success)
    local s = ns.db and ns.db.session
    if not s or s.ended then return end
    if ns.IsSecret(encounterID) or ns.IsSecret(encounterName) or ns.IsSecret(success) then return end
    table.insert(s.bosses, { time = time(), id = encounterID, name = encounterName, kill = success == 1 })
    ns:Fire("SESSION_UPDATE")
end)

-- Klassenliste für die Webseite ------------------------------------------
-- Nur was auf der Webseite stehen soll: Name, Klasse, Stufe, Rang, wessen Twink jemand ist und die selbst
-- eingetragene Rolle („Meine Rollen“, z. B. „h+d“ = Heiler, kann auch DD). Kein „zuletzt online“, keine Notizen.
local function RoleCode(e)
    local P = ns.Profile
    if not P then return "" end
    local main, also, implicit = P:RoleOf(e.key, e.classFile)
    if not main or implicit then return "" end
    return P.PackRoles(main, also) or ""
end

function Web:BuildRoster()
    local M = ns.Members
    if not M or not M.list or #M.list == 0 then return nil end
    local lines = { "#ELTERNABEND-MITGLIEDER 1" }
    local guild = IsInGuild() and GetGuildInfo("player") or ""
    table.insert(lines, table.concat({ "gilde", Clean(guild), time(), Clean(ns.ShortName(ns.UnitFullName("player"))) }, ";"))

    local list = {}
    for _, e in ipairs(M.list) do table.insert(list, e) end
    table.sort(list, function(a, b)
        if (a.rankOrder or 99) ~= (b.rankOrder or 99) then return (a.rankOrder or 99) < (b.rankOrder or 99) end
        return a.name < b.name
    end)
    local count = 0
    for _, e in ipairs(list) do
        -- Twink eines Twinks: bis zum eigentlichen Main hochgehen
        local main, steps = e.main, 0
        while main and main.main and main.main ~= e and steps < 5 do
            main, steps = main.main, steps + 1
        end
        local file = e.classFile or ""
        local className = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or e.class or ""
        table.insert(lines, table.concat({ "m", Clean(ns.ShortName(e.name)), file, Clean(className), e.level or 0,
            Clean(e.rank or ""), e.rankOrder or 0, main and main ~= e and Clean(ns.ShortName(main.name)) or "",
            RoleCode(e) }, ";"))
        count = count + 1
    end
    table.insert(lines, "#ENDE")
    return table.concat(lines, "\n"), count
end

-- Bericht für die Webseite -------------------------------------------------
function Web:BuildReport()
    local s = ns.db.session
    if not s then return nil end
    local lines = { "#ELTERNABEND-BERICHT " .. FORMAT_VERSION }
    local signups = ns.db.plan and ns.db.plan.signups or {}

    table.insert(lines, table.concat({ "raid", Clean(s.raidId), Clean(s.instance or s.title), s.start, s.ended or s.last,
        Clean(ns.ShortName(ns.UnitFullName("player"))) }, ";"))

    local players = {}
    for key, p in pairs(s.players) do table.insert(players, { key = key, p = p }) end
    table.sort(players, function(a, b) return a.p.name < b.p.name end)
    for _, e in ipairs(players) do
        -- Angemeldet nur mit Vornamen? Dann zählt der Vorname (wie in der Raid-Übersicht)
        local signup = signups[e.key] or signups[ns.FirstKey(e.key) or ""]
        table.insert(lines, table.concat({ "anwesend", Clean(e.p.name), Clean(e.p.class), e.p.minutes,
            signup and signup.status or "nicht angemeldet" }, ";"))
    end

    for _, b in ipairs(s.bosses) do
        table.insert(lines, table.concat({ "boss", b.time, b.id or 0, Clean(b.name), b.kill and 1 or 0 }, ";"))
    end

    for i = #ns.db.history, 1, -1 do
        local h = ns.db.history[i]
        if h.session == s.id then
            local itemName = h.link and h.link:match("%[(.-)%]") or ""
            table.insert(lines, table.concat({ "beute", h.time, h.itemId or 0, Clean(itemName), Clean(h.winner),
                h.sr and "SR" or Clean(h.label), h.roll or "" }, ";"))
        end
    end

    table.insert(lines, "#ENDE")
    return table.concat(lines, "\n")
end
