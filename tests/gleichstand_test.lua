-- Gleichstand auf der Wunschliste: gleicher Listenplatz, gleich lange eingetragen → im Raid auswürfeln

local RAID = table.concat({
    "#ELTERNABEND-RAID 1",
    "raid;abcd1234;Hyjalgipfel;hyjal;2026-12-20 21:00",
    "loot;wunschliste",
    "spieler;Anna Sturmwind;Paladin;heal;dabei",
    "spieler;Beta Lux;Paladin;tank;dabei",
    "spieler;Cora Funkel;Priester;heal;dabei",
    "wunsch;Greta Glutherz;18813;1",
    "wunsch;Beta Lux;18813;1",
    "wunsch;Cora Funkel;18813;1",
    "wunsch;Anna Sturmwind;18813;2",
    "prio;18813;Greta Glutherz,Beta Lux,Cora Funkel,Anna Sturmwind",
    "gleich;18813;Greta Glutherz,Beta Lux,Cora Funkel",
    "wunsch;Anna Sturmwind;17078;1",
    "prio;17078;Anna Sturmwind",
    "#ENDE",
}, "\n")

local function Raid(w, names)
    local ns = w.ns
    ns.Raid.members = {}
    ns.Raid.byKey = {}
    for _, name in ipairs(names or { "Anna Sturmwind", "Beta Lux", "Cora Funkel" }) do
        local m = { name = name, key = ns.NameKey(name), online = true }
        table.insert(ns.Raid.members, m)
        ns.Raid.byKey[m.key] = m
    end
end

test("Gleichstand: Raid-Text liest die Gruppe, Next liefert nur die Anwesenden", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    check(ns.Web:Import(RAID), "Import fehlgeschlagen")
    Raid(w)
    local nextUp = ns.WL:Next(18813)
    equal(nextUp.name, "Beta Lux")
    check(nextUp.tie, "kein Gleichstand erkannt")
    equal(#nextUp.tie, 2, "Greta ist nicht im Raid und würfelt nicht mit")
    equal(ns.WL:Label(18813), "Gleichstand Beta Lux / Cora Funkel – auswürfeln")
    -- Nur noch einer der Gruppe da: kein Würfeln, er ist einfach dran
    Raid(w, { "Anna Sturmwind", "Beta Lux" })
    equal(ns.WL:Next(18813).tie, nil)
    equal(ns.WL:Label(18813), "Beta Lux · danach Anna Sturmwind")
    -- Item ohne Gleichstand bleibt wie bisher
    equal(ns.WL:Next(17078).tie, nil)
    noErrors(w)
end)

test("Gleichstand: nur die Betroffenen würfeln, der höchste Wurf gewinnt und wird abgehakt", function()
    local w = login({ guild = "Elternabend", group = true, party = { "Beta Lux", "Cora Funkel" } })
    w:advance(5)
    local ns = w.ns
    ns.Web:Import(RAID)
    Raid(w)
    local nextUp = ns.WL:Next(18813)
    local item = { itemId = 18813, link = "[Ring der Bindung]", slot = 1 }
    w:clear()
    ns.Loot:StartRoll(item, { tie = nextUp.tie })
    seen(w, "chat", "Gleichstand auf der Wunschliste: Beta Lux, Cora Funkel")
    w:advance(1)
    seen(w, "comm", "Beta Lux,Cora Funkel")
    w.env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)" -- wie im englischen Client (wird beim ersten Wurf gelesen)
    w:fire("CHAT_MSG_SYSTEM", "Anna Sturmwind rolls 99 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 40 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Cora Funkel rolls 77 (1-100)")
    local sorted = ns.Loot:GetSortedRolls()
    equal(#sorted, 3)
    equal(sorted[1].name, "Cora Funkel", "Anna würfelt nicht mit")
    equal(sorted[1].label, "Wunschliste")
    equal(sorted[3].label, "nicht dabei")
    ns.Loot:EndRoll()
    seen(w, "chat", "Höchster Wurf für %[Ring der Bindung%]: Cora Funkel")
    ns.Loot:Award("Cora Funkel")
    equal(ns.db.history[1].label, "Wunschliste")
    equal(ns.db.history[1].roll, 77)
    -- Cora hat ihn: als Nächstes ist Beta allein dran
    equal(ns.WL:Next(18813).name, "Beta Lux")
    equal(ns.WL:Next(18813).tie, nil)
    noErrors(w)
end)

test("Gleichstand: Betroffene bekommen einen Hinweis, andere nicht", function()
    local w = login({ guild = "Elternabend", group = true, party = { "Beta Lux" }, groupLeader = "Beta Lux" })
    w:advance(5)
    w.ns.IsTrusted = function() return true end
    w:clear()
    w:receive("ROLL\t|cffa335ee|Hitem:18813::::::::70:::::|h[Ring der Bindung]|h|r\t30\tBeta Lux,Anna Sturmwind", "RAID", "Beta Lux")
    seen(w, "print", "du würfelst mit")
    w:clear()
    w:receive("ROLL\t|cffa335ee|Hitem:18813::::::::70:::::|h[Ring der Bindung]|h|r\t30\tBeta Lux,Cora Funkel", "RAID", "Beta Lux")
    check(not w:find("print", "du würfelst mit"), "Hinweis an Unbeteiligte")
    noErrors(w)
end)

test("Gleichstand: Weitergabe in der Gruppe nimmt die Gruppen mit", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    ns.Web:Import(RAID)
    local text = ns.WL:Serialize()
    ns.WL:Clear()
    ns.WL:ImportSerialized(text, "Beta Lux")
    Raid(w)
    check(ns.WL:Next(18813).tie, "Gleichstand nach dem Sync verloren")
    equal(#ns.WL:Data().ties[18813][1], 3)
    noErrors(w)
end)
