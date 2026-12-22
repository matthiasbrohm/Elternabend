-- Leistung: Die Gildenliste wird nur neu ausgewertet, wenn sich etwas geändert hat, und die Reiter des Fensters
-- entstehen erst beim ersten Öffnen. Beides darf nichts verschlucken.

local function Welt()
    local roster = {
        { name = "Anna Sturmwind", online = true, level = 20, zone = "Sturmwind" },
        { name = "Beta Lux", online = true, level = 30, zone = "Westfall" },
        { name = "Anna Blatt", online = false, level = 40 },
        { name = "Solo", online = false, level = 10 },
    }
    local w = login({ guild = "Elternabend", officer = true, roster = roster })
    w:advance(70)
    w:fire("GUILD_ROSTER_UPDATE")
    w:advance(10)
    return w, roster, w.ns.Members
end

local function Melden(w)
    w:fire("GUILD_ROSTER_UPDATE")
    w:advance(6)
end

test("Leistung: unveränderte Gildenliste wird übersprungen, jede Änderung zählt", function()
    local w, roster, M = Welt()
    local scans, skipped = M.perf.scans, M.perf.skipped
    Melden(w)
    Melden(w)
    equal(M.perf.scans, scans, "Auswertungen")
    equal(M.perf.skipped, skipped + 2, "übersprungen")
    roster[2].level = 31
    Melden(w)
    equal(M.perf.scans, scans + 1, "Auswertungen nach Stufenaufstieg")
    equal(M:Find("Beta Lux").level, 31)
    roster[3].online = true
    Melden(w)
    check(M:Find("Anna Blatt").online, "online")
    table.insert(roster, { name = "Neu Hier", online = true, level = 1 })
    Melden(w)
    check(M:Find("Neu Hier"), "neues Mitglied")
    noErrors(w)
end)

test("Leistung: Zonenwechsel kommt ohne neue Auswertung an", function()
    local w, roster, M = Welt()
    local scans = M.perf.scans
    roster[2].zone = "Dämmerwald"
    Melden(w)
    equal(M.perf.scans, scans)
    equal(M:Find("Beta Lux").zone, "Dämmerwald")
    noErrors(w)
end)

test("Leistung: spätestens nach einer Minute wird ganz ausgewertet", function()
    local w, _, M = Welt()
    local scans = M.perf.scans
    w:advance(60)
    Melden(w)
    equal(M.perf.scans, scans + 1)
    noErrors(w)
end)

test("Leistung: neue Twink-Zuordnung wirkt auch bei unveränderter Gildenliste", function()
    local w, _, M = Welt()
    w:receive("LNK\tBeta Lux^Anna Sturmwind^" .. (w.env.time() + 5) .. "^Beta Lux^s", "GUILD", "Beta Lux")
    w:advance(1)
    equal(M:Find("Beta Lux").main, M:Find("Anna Sturmwind"))
    Melden(w)
    equal(M:Find("Beta Lux").main, M:Find("Anna Sturmwind"))
    noErrors(w)
end)

test("Leistung: Suche nach Namen – gleiche Regeln wie ns.SameName", function()
    local w, _, M = Welt()
    for _, name in ipairs({ "Anna Sturmwind", "anna sturmwind", "Anna", "Anna Blatt", "Anna Fremd", "Beta", "Beta Fremd",
        "Solo", "Solo Müller", "Niemand", "Niemand Da", "Beta Lux-Realm" }) do
        local expected = M.byKey[w.ns.NameKey(name)]
        if not expected then
            for _, e in ipairs(M.list) do
                if w.ns.SameName(e.name, name) then expected = e break end
            end
        end
        equal(M:Find(name), expected, name)
    end
    noErrors(w)
end)

test("Leistung: Austritt steht nach zwei Abgleichen in der Chronik", function()
    local w, roster = Welt()
    table.remove(roster, 2)
    Melden(w)
    w:advance(30)
    Melden(w)
    local found
    for _, e in ipairs(w.ns.GuildLog:Events("leave")) do found = found or e.name == "Beta Lux" end
    check(found, "Austritt fehlt")
    noErrors(w)
end)

test("Leistung: Reiter entstehen erst beim Öffnen – und jeder lässt sich öffnen", function()
    local w = Welt()
    local UI = w.ns.UI
    UI:Show("start")
    check(rawget(UI.panels, "start"), "Start ist gebaut")
    check(rawget(UI.panels, "mitglieder"), "Gilde ist gebaut (sichere Knöpfe)")
    check(not rawget(UI.panels, "markt"), "Markt ist noch nicht gebaut")
    check(not rawget(UI.panels, "gruppen"), "Gruppen ist noch nicht gebaut")
    UI.CanSee = function() return true end
    for _, key in ipairs({ "gruppe", "gruppen", "raid", "sr", "loot", "taktik", "dtaktik", "gilde", "mitglieder", "pinnwand",
        "berufe", "notizen", "history", "web", "kalender", "raidgruppen", "abstimmung", "leitung", "spielzeiten", "auswertung", "markt",
        "gildenbank", "start" }) do
        w:call(UI.Show, UI, key)
        w:advance(1)
        check(rawget(UI.panels, key), key .. " fehlt")
        for k, p in pairs(UI.panels) do equal(p:IsShown(), k == key, "bei " .. key .. ": Reiter " .. k) end
    end
    equal(UI.panels.gibtsnicht, nil)
    noErrors(w)
end)
