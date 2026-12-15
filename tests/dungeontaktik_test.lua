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

test("Dungeon-Taktik: Umschalter im Taktik-Reiter zeigt Text ohne Bild", function()
    local w = login({ guild = "Elternabend" })
    w.ns.UI:Show("taktik")
    local p = w.ns.UI.panels.taktik
    equal(p.mode, "raid", "außerhalb eines Dungeons starten die Raids")
    check(not w.ns.Tactics:IsDungeon(p.current), "Raid-Liste zeigt Dungeon")
    w:call(p.modeButton:GetScript("OnClick"), p.modeButton)
    equal(p.mode, "dungeon")
    check(w.ns.Tactics:IsDungeon(p.current), "Dungeon-Liste zeigt keinen Dungeon")
    p.selected = "alcaz-overseer-wrex"
    w:call(p.Refresh, p)
    equal(p.current.boss, "Overseer Wrex")
    equal(p.webLink:GetText(), "https://www.gilde-elternabend.de/dungeoninfo.php?d=alcaz#overseer-wrex")
    -- Raid-Auswahl im Dungeon-Modus fällt auf den ersten Dungeon zurück
    p.selected = "barrow-chillhowl"
    w:call(p.Refresh, p)
    check(w.ns.Tactics:IsDungeon(p.current), "Raid-Taktik im Dungeon-Modus")
    w:call(p.modeButton:GetScript("OnClick"), p.modeButton)
    equal(p.mode, "raid")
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
