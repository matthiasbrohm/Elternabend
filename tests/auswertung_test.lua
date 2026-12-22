-- Gilde » Auswertung: filtern, auszählen, Rassen nachfragen, ein Text an mehrere

local function Gilde(opts)
    opts = opts or {}
    local rassen = { g2 = "Mensch", g3 = "Gnom", g4 = "Zwerg", g5 = "Mensch" }
    local w = login({
        guild = "Elternabend", officer = opts.officer ~= false,
        roster = {
            { name = "Anna Sturmwind", online = true, classFile = "PALADIN", class = "Paladin", rankIndex = 4 },
            { name = "Beta Lux", online = true, classFile = "PALADIN", class = "Paladin" },
            { name = "Greta Glutherz", online = false, classFile = "WARLOCK", class = "Hexenmeister" },
            { name = "Beta Eisenfuss", online = false, classFile = "WARRIOR", class = "Krieger", level = 42, officerNote = "Beta Lux" },
            { name = "Cora Funkel", online = true, classFile = "PRIEST", class = "Priester" },
        },
    })
    local alt = w.env.GetGuildRosterInfo
    w.env.GetGuildRosterInfo = function(i)
        local r = { alt(i) }
        if not r[1] then return nil end
        return r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], 0, 0, false, false, 0, "g" .. i
    end
    -- wie im Spiel: beim ersten Fragen noch nichts
    local gefragt = {}
    w.env.GetPlayerInfoByGUID = function(g)
        if not gefragt[g] then gefragt[g] = true return nil end
        return "", "", rassen[g], ""
    end
    w.env.UnitRace = function() return "Nachtelf", "NightElf" end
    w:advance(30)
    local ns = w.ns
    ns.Members:Scan()
    for name, t in pairs({ ["Beta Lux"] = "0404000", ["Cora Funkel"] = "0c00000" }) do
        local e = ns.Members:Find(name)
        ns.db.profiles[e.key] = { name = e.name, t = w.env.time(), times = t, steps = 0, note = "" }
    end
    w:clear()
    return w
end

local function Namen(rows)
    local out = {}
    for _, r in ipairs(rows) do table.insert(out, r.e.display) end
    table.sort(out)
    return table.concat(out, ", ")
end

test("Auswertung: Filter nach Klasse, Rasse, Stufe und Spielzeit", function()
    local w = Gilde()
    local A = w.ns.Analysis
    local _, missing = A:LoadRaces()
    equal(missing, 4)
    _, missing = A:LoadRaces()
    equal(missing, 0)
    equal(#A:Rows({}), 5)
    equal(Namen(A:Rows({ class = "PALADIN" })), "Anna Sturmwind, Beta Lux")
    equal(Namen(A:Rows({ race = "Mensch" })), "Beta Lux, Cora Funkel")
    equal(Namen(A:Rows({ level = "40" })), "Beta Eisenfuss")
    equal(Namen(A:Rows({ day = 2, slot = 3 })), "Beta Eisenfuss, Beta Lux, Cora Funkel", "Twink zählt mit den Zeiten des Spielers")
    equal(Namen(A:Rows({ day = 2, slot = 3, mains = true })), "Beta Lux, Cora Funkel")
    equal(Namen(A:Rows({ slot = 4 })), "Cora Funkel")
    equal(Namen(A:Rows({ noTimes = true })), "Anna Sturmwind, Greta Glutherz")
    equal(Namen(A:Rows({ online = true, mains = true })), "Anna Sturmwind, Beta Lux, Cora Funkel")
    equal(Namen(A:Rows({ text = "eisen" })), "Beta Eisenfuss")
    noErrors(w)
end)

test("Auswertung: Zahlen – Klassen, Rassen, Spielzeiten je Spieler", function()
    local w = Gilde()
    local A = w.ns.Analysis
    A:LoadRaces() A:LoadRaces()
    local c = A:Classes({ class = "PRIEST" }) -- der eigene Filter blendet die anderen Balken nicht aus
    equal(c[1].value, "PALADIN")
    equal(c[1].n, 2)
    equal(#c, 4)
    equal(A:Races({})[1].label, "Mensch")
    local t = A:Times({})
    equal(t[2][3], 2, "Twink darf nicht doppelt zählen")
    equal(t.with, 2)
    equal(t.total, 4)
    noErrors(w)
end)

test("Auswertung: Reiter, Klick auf Balken und Feld, Rassen kommen nach", function()
    local w = Gilde()
    local ns = w.ns
    ns.UI:Show("auswertung")
    local p = ns.UI.panels.auswertung
    check(p:IsShown(), "Reiter nicht offen")
    check(p.missing > 0, "Rassen sollten erst fehlen")
    w:advance(4)
    equal(p.missing, 0)
    p.bars[1]:Click()
    equal(p.filter.class, "PALADIN")
    equal(#p.rows, 2)
    p.bars[1]:Click()
    equal(p.filter.class, nil)
    for _, v in ipairs({ "races", "roles", "times" }) do p.views[v]:Click() end
    equal(p.cells[3][2].num:GetText(), 2)
    p.cells[3][2]:Click()
    equal(#p.rows, 3)
    p.noTimes:Click()
    equal(#p.rows, 2)
    for _, k in ipairs({ "class", "race", "role", "level", "day", "slot" }) do
        p.buttons[k]:Click()
        check(p.menu:IsShown(), k .. ": Menü zu")
        p.menu.buttons[2]:Click()
        check(not p.menu:IsShown(), k .. ": Menü noch offen")
    end
    p.buttons.reset:Click()
    equal(#p.rows, 5)
    for _, row in ipairs(p.list.rows) do if row:IsShown() then w:call(p.list.onEnter, row, row.data) end end
    noErrors(w)
end)

test("Auswertung: Text an mehrere – einzeln, langsam, nur an Online, mit Vorname", function()
    local w = Gilde()
    local ns = w.ns
    ns.UI:Show("auswertung")
    local p = ns.UI.panels.auswertung
    p.all:Click()
    equal(#p:Picked(), 2, "ich selbst und Offline-Spieler gehören nicht dazu")
    p.write:Click()
    local d = ns.UI.groupWhisper
    check(d:IsShown(), "Fenster fehlt")
    d.go:Click()
    check(d.hint:GetText():find("Text eingeben"), "leerer Text wurde angenommen")
    d.text:SetText("Hallo {name}, Lust auf Scholo?")
    d.go:Click()
    w:advance(1.6)
    seen(w, "chat", "WHISPER.*Lust auf Scholo")
    equal(ns.Analysis.sending.sent, 1)
    w:advance(1.6)
    equal(ns.Analysis.sending, nil)
    seen(w, "chat", "Hallo Beta, Lust auf Scholo")
    seen(w, "chat", "Hallo Cora, Lust auf Scholo")
    seen(w, "print", "2 von 2 Spielern verschickt")
    local ok = ns.Analysis:Send(p:Picked(), "Noch einmal")
    equal(ok, false, "keine Pause zwischen zwei Texten")
    noErrors(w)
end)

test("Auswertung: Mitglieder sehen alles, dürfen aber nicht an mehrere schreiben", function()
    local w = Gilde({ officer = false })
    local ns = w.ns
    ns.UI:Show("auswertung")
    local p = ns.UI.panels.auswertung
    check(p:IsShown() and #p.rows == 5, "Auswertung fehlt")
    check(not p.write:IsShown() and not p.all:IsShown() and not p.list.rows[1].check:IsShown(), "Knöpfe für die Leitung sichtbar")
    local ok = ns.Analysis:Send(ns.Members.mains, "Hallo")
    equal(ok, false)
    noErrors(w)
end)

test("Auswertung: Rang „Raidleitung“ darf an mehrere schreiben – auch mit einem Twink", function()
    local w = Gilde({ officer = false })
    local ns = w.ns
    equal(ns.Analysis:MaySend(), false)
    w.env.GetGuildInfo = function() return "Elternabend", "Raidleitung", 4 end
    equal(ns.Analysis:MaySend(), true)
    equal(ns.Board:AmOfficer(), false, "sonst keine Offiziersrechte")
    ns.UI:Show("auswertung")
    check(ns.UI.panels.auswertung.write:IsShown(), "Knopf fehlt")
    -- Twink eines Raidleiters
    w.env.GetGuildInfo = function() return "Elternabend", "Twink", 6 end
    local e, m = ns.Members.byKey[ns.PlayerKey()], ns.Members:Find("Beta Lux")
    m.rank, e.main, e.trusted = "Raidleitung", m, true
    equal(ns.Analysis:MaySend(), true)
    e.trusted = false -- nur selbst behauptet
    equal(ns.Analysis:MaySend(), false)
    noErrors(w)
end)

test("Willst du raiden: fragt einmal nach dem Einloggen, nicht in der Instanz", function()
    local w = Gilde()
    local ns = w.ns
    local P = ns.Profile
    local innen = true
    w.env.IsInInstance = function() return innen, "party" end
    w:advance(30)
    equal(ns.UI.wishFrame, nil, "fragt in der Instanz")
    innen = false
    w:advance(61)
    local f = ns.UI.wishFrame
    check(f and f:IsShown(), "Frage fehlt")
    f.buttons[2]:Click()
    check(not f:IsShown(), "Fenster noch offen")
    equal(P.Me().wish, 2)
    w:advance(5)
    seen(w, "comm", "PRF.*%^2%^")
    equal(P:ShouldAskWish(), false)
    -- zurücknehmen und ändern unter Spielzeiten; danach wird nicht wieder gefragt
    ns.UI:Show("spielzeiten")
    local p = ns.UI.panels.spielzeiten
    p.wish[2]:Click()
    equal(P.Me().wish, nil)
    equal(P:ShouldAskWish(), false)
    p.wish[1]:Click()
    equal(P.Me().wish, 1)
    noErrors(w)
end)

test("Willst du raiden: erst mit Stufe 60, auch beim Aufstieg, und nur einmal", function()
    local w = Gilde()
    local stufe = 59
    w.env.UnitLevel = function() return stufe end
    w:advance(300)
    equal(w.ns.UI.wishFrame, nil, "fragt schon mit 59")
    w:fire("PLAYER_LEVEL_UP", 60)
    stufe = 60
    w:advance(31)
    local f = w.ns.UI.wishFrame
    check(f and f:IsShown(), "Frage fehlt nach dem Aufstieg")
    f.close:Click()
    w:clear()
    w:fire("PLAYER_LEVEL_UP", 60) -- z. B. ein zweiter Charakter
    w:advance(300)
    notSeen(w, "window", "Raidfrage")
    noErrors(w)
end)

test("Willst du raiden: Filter und Zahlen in der Auswertung", function()
    local w = Gilde()
    local ns = w.ns
    local A = ns.Analysis
    ns.db.profiles[ns.Members:Find("Beta Lux").key].wish = 1
    ns.db.profiles[ns.Members:Find("Cora Funkel").key].wish = 3
    equal(Namen(A:Rows({ wish = 1 })), "Beta Eisenfuss, Beta Lux", "gilt auch für den Twink")
    equal(Namen(A:Rows({ wish = "yes", mains = true })), "Beta Lux")
    equal(Namen(A:Rows({ wish = 3 })), "Cora Funkel")
    equal(Namen(A:Rows({ wish = "none" })), "Anna Sturmwind, Greta Glutherz")
    local list, with, total = A:Wishes({ wish = 3 })
    equal(list[1].n, 1, "Twink darf nicht doppelt zählen")
    equal(list[4].n, 2)
    equal(with, 2)
    equal(total, 4)
    ns.UI:Show("auswertung")
    local p = ns.UI.panels.auswertung
    p.views.raid:Click()
    p.bars[1]:Click()
    equal(p.filter.wish, 1)
    equal(#p.rows, 2)
    p.buttons.wish:Click()
    p.menu.buttons[2]:Click()
    equal(p.filter.wish, "yes")
    p.buttons.reset:Click()
    equal(#p.rows, 5)
    noErrors(w)
end)

test("Auswertung: Rassen ohne Unterschied nach Geschlecht", function()
    local w = Gilde()
    local ns = w.ns
    local A = ns.Analysis
    for name, r in pairs({ ["Beta Lux"] = "Zwerg", ["Greta Glutherz"] = "Zwergin", ["Beta Eisenfuss"] = "Himmelsgeborener des Hohen Ordens",
        ["Cora Funkel"] = "Himmelsgeborene des Hohen Ordens", ["Anna Sturmwind"] = "Nachtelfe" }) do
        ns.db.races = ns.db.races or {}
        ns.db.races[ns.Members:Find(name).key] = r
    end
    local list = A:Races({})
    equal(#list, 3)
    equal(list[1].label .. list[1].n .. list[2].label .. list[2].n .. list[3].label, "Himmelsgeborene2Zwerg2Nachtelf")
    equal(Namen(A:Rows({ race = "Zwerg" })), "Beta Lux, Greta Glutherz")
    noErrors(w)
end)

test("Auswertung: Klassennamen ohne Unterschied nach Geschlecht", function()
    local w = Gilde()
    w.env.LOCALIZED_CLASS_NAMES_MALE = { PALADIN = "Paladin", PRIEST = "Priester", WARLOCK = "Hexenmeister", WARRIOR = "Krieger" }
    local ns = w.ns
    ns.Members:Find("Cora Funkel").class = "Priesterin"
    for _, x in ipairs(ns.Analysis:Classes({})) do check(x.label ~= "Priesterin", "Balken nennt Priesterin") end
    ns.UI:Show("auswertung")
    for _, row in ipairs(ns.UI.panels.auswertung.list.rows) do
        if row:IsShown() then check(not row.cols.class:GetText():find("Priesterin"), "Liste nennt Priesterin") end
    end
    noErrors(w)
end)
