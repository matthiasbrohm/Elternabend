-- Dungeon-Taktiken: Kurzfassung pro Boss ohne Bild, Umschalter im Taktik-Reiter, Link auf dungeoninfo.php

test("Dungeon-Taktik: Einträge vollständig, IDs eindeutig, Links passen", function()
    local w = login({ guild = "Elternabend" })
    local d = w.ns.Tactics:Dungeons()
    check(#d >= 30, "zu wenige Dungeon-Taktiken")
    local ids = {}
    for _, t in ipairs(w.ns.Tactics:All()) do ids[t.id] = true end
    for _, t in ipairs(d) do
        check(not ids[t.id], "doppelte ID " .. t.id)
        ids[t.id] = true
        check(t.file == nil, t.id .. ": Dungeons haben kein Bild")
        check(t.raid and t.raid ~= "" and t.boss and t.boss ~= "", t.id .. ": Name fehlt")
        check(t.text and #t.text > 20, t.id .. ": Text fehlt")
        check(t.web and t.web:match("^dungeoninfo%.php%?d=%a+#[a-z0-9%-]+$"), t.id .. ": web fehlt oder falsch")
        check(w.ns.Tactics:IsDungeon(t), t.id .. ": nicht als Dungeon erkannt")
        equal(w.ns.Tactics:Get(t.id), t, t.id .. ": Get findet es nicht")
    end
    check(not w.ns.Tactics:IsDungeon(w.ns.Tactics:Get("barrow-chillhowl")), "Raid-Taktik als Dungeon erkannt")
    noErrors(w)
end)

test("Dungeon-Taktik: Reiter Gruppen » Dungeon-Taktik, Dungeon auswählen, Bosse nur dieses Dungeons", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    w.ns.UI:Show("dtaktik")
    local p = w.ns.UI.panels.dtaktik
    check(p and p:IsShown(), "Reiter Dungeon-Taktik nicht offen")
    equal(p.dungeon, "thanes", "startet beim ersten Dungeon (Stufe)")
    equal(p.current.id, "karte-thanes", "startet mit der Karte")
    -- Dungeon wählen: nur dessen Bosse
    local alcaz
    for _, d in ipairs(w.ns.Tactics:DungeonList()) do if d.key == "alcaz" then alcaz = d end end
    w:call(p.dungeonList.onClick, nil, alcaz)
    equal(p.dungeon, "alcaz")
    equal(p.current.id, "karte-alcaz")
    for _, t in ipairs(w.ns.Tactics:ForDungeon("alcaz")) do equal(t.dungeon, "alcaz") end
    equal(#w.ns.Tactics:ForDungeon("alcaz"), 6, "Karte + 5 Bosse")
    p.selected = "alcaz-overseer-wrex"
    w:call(p.Refresh, p)
    equal(p.current.boss, "Overseer Wrex")
    equal(p.webLink:GetText(), "https://www.gilde-elternabend.de/dungeoninfo.php?d=alcaz#overseer-wrex")
    -- Boss aus einem anderen Dungeon: fällt auf den ersten des gewählten zurück
    p.selected = "thanes-plunder"
    w:call(p.Refresh, p)
    equal(p.current.dungeon, "alcaz")
    -- Raid » Taktik zeigt nur noch Raids
    w.ns.UI:Show("taktik")
    check(not w.ns.Tactics:IsDungeon(w.ns.UI.panels.taktik.current), "Raid-Taktik zeigt Dungeon")
    -- /ea dungeon öffnet den Reiter
    w.ns.UI:Show("start")
    w:slash("/ea dungeon")
    check(p:IsShown(), "/ea dungeon öffnet nicht")
    noErrors(w)
end)

test("Dungeon-Taktik: Liste der Dungeons vollständig und jeder hat Bosse", function()
    local w = login({ guild = "Elternabend" })
    local dl = w.ns.Tactics:DungeonList()
    equal(#dl, 31)
    for i, d in ipairs(dl) do
        check(#w.ns.Tactics:ForDungeon(d.key) > 0, d.key .. ": keine Bosse")
        if i > 1 then check(d.min >= dl[i - 1].min, "nicht nach Stufe sortiert") end
    end
    noErrors(w)
end)

test("Dungeon-Taktik: der Gruppe zeigen und Großansicht ohne Bild", function()
    local w = login({ guild = "Elternabend", group = true })
    w.ns.IsTrusted = function() return true end
    w:clear()
    w.ns.Tactics:ShowToRaid(w.ns.Tactics:Get("blackmaw-varrox-bleakhoof"))
    seen(w, "print", "Varrox Bleakhoof")
    w:advance(5)
    seen(w, "comm", "TAKTIK")
    w.ns.UI:ShowTactic(w.ns.Tactics:Get("shaper-nanaya"), "Beta Lux")
    check(w.ns.UI.tacticViewer:IsShown(), "Großansicht nicht offen")
    -- danach wieder eine Raid-Taktik mit Bild
    w.ns.UI:ShowTactic(w.ns.Tactics:Get("barrow-well"))
    noErrors(w)
end)

test("Dungeon-Taktik: klassische Dungeons und Erkennung über den Instanznamen", function()
    local w = login({ guild = "Elternabend" })
    local T = w.ns.Tactics
    check(#T:ForDungeon("brd") >= 15, "Schwarzfelstiefen unvollständig")
    check(#T:ForDungeon("scholo") >= 13, "Scholomance unvollständig")
    w.env.IsInInstance = function() return true, "party" end
    w.env.GetInstanceInfo = function() return "Die Todesminen" end
    equal(T:CurrentDungeon(), "todesminen")
    -- Flügel und Teile: Name der Instanz steckt im Namen des Dungeons
    w.env.GetInstanceInfo = function() return "Scharlachrotes Kloster" end
    equal(T:CurrentDungeon(), "friedhof")
    w.env.GetInstanceInfo = function() return "Schwarzfelsspitze" end
    equal(T:CurrentDungeon(), "lbrs")
    noErrors(w)
end)

test("Dungeon-Karte: jeder Dungeon hat eine Karte mit Bild, Weg und Bossnummern", function()
    local w = login({ guild = "Elternabend" })
    local T = w.ns.Tactics
    for _, d in ipairs(T:DungeonList()) do
        local m = T:DungeonMap(d.key)
        check(m, d.key .. ": keine Karte")
        equal(T:ForDungeon(d.key)[1], m, d.key .. ": Karte steht nicht vorn")
        equal(m.id, "karte-" .. d.key)
        equal(m.raid, d.name)
        check(m.file == "Karten\\" .. d.key, d.key .. ": Bilddatei")
        check(m.width == 1024 and m.texWidth == 1024 and m.texHeight == 1024 and m.height <= 1024, d.key .. ": Bildgröße")
        check(m.text and #m.text > 40, d.key .. ": Wegbeschreibung fehlt")
        check(T:IsDungeon(m), d.key .. ": Karte nicht als Dungeon erkannt")
        equal(T:Get(m.id), m, d.key .. ": Get findet die Karte nicht")
        equal(m.web, "dungeoninfo.php?d=" .. d.key .. "#karte")
        -- Nummern 1..n lückenlos, jede gehört zu einem Boss dieses Dungeons
        local seen, n = {}, 0
        for id, nr in pairs(m.nr) do
            local t = T:Get(id)
            check(t and t.dungeon == d.key, d.key .. ": Nummer für fremden Boss " .. id)
            check(not seen[nr], d.key .. ": Nummer doppelt " .. nr)
            seen[nr] = true
            n = n + 1
            equal(T:BossNumber(t), nr)
        end
        check(n > 0, d.key .. ": keine Bossnummern")
        for i = 1, n do check(seen[i], d.key .. ": Nummer " .. i .. " fehlt") end
    end
    equal(T:BossNumber(T:Get("barrow-chillhowl")), 1) -- Raid-Bosse: Nummer von der Raidkarte
    check(T:BossNumber(T:Get("onyxia-boden")) == nil, "Onyxias Phasen haben keine Nummer")
    noErrors(w)
end)

test("Dungeon-Karte: im Reiter mit Bild, Bossliste mit Nummern, Großansicht und der Gruppe zeigen", function()
    local w = login({ guild = "Elternabend", group = true })
    w:advance(5)
    w.ns.UI:Show("dtaktik")
    local p = w.ns.UI.panels.dtaktik
    local todes
    for _, d in ipairs(w.ns.Tactics:DungeonList()) do if d.key == "todesminen" then todes = d end end
    w:call(p.dungeonList.onClick, nil, todes)
    equal(p.current.id, "karte-todesminen")
    equal(p.webLink:GetText(), "https://www.gilde-elternabend.de/dungeoninfo.php?d=todesminen#karte")
    -- Boss mit Nummer von der Karte
    p.selected = "todesminen-gilnid"
    w:call(p.Refresh, p)
    equal(w.ns.Tactics:BossNumber(p.current), 3)
    -- Großansicht der Karte und Karte der Gruppe zeigen (nur die ID wird gesendet)
    w.ns.UI:ShowTactic(w.ns.Tactics:Get("karte-todesminen"))
    check(w.ns.UI.tacticViewer:IsShown(), "Großansicht nicht offen")
    w.ns.IsTrusted = function() return true end
    w:clear()
    w.ns.Tactics:ShowToRaid(w.ns.Tactics:Get("karte-brd"))
    w:advance(5)
    seen(w, "comm", "TAKTIK")
    noErrors(w)
end)

test("Dungeon-Taktik: Versunkener Tempel nennt die Reihenfolge der Schlangen in Taktik und Karte", function()
    local w = login({ guild = "Elternabend" })
    for _, id in ipairs({ "tempel-atal-alarion", "karte-tempel" }) do
        local text, pos = w.ns.Tactics:Get(id).text, 1
        for _, richtung in ipairs({ "Süd", "Nord", "Südwest", "Südost", "Nordwest", "Nordost" }) do
            local _, ende = text:find(richtung, text:find("Reihenfolge", 1, true) and math.max(pos, text:find("Reihenfolge", 1, true)) or pos, true)
            check(ende, id .. ": " .. richtung .. " fehlt oder steht an falscher Stelle")
            pos = ende + 1
        end
    end
    noErrors(w)
end)
