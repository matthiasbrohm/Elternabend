-- Loot-Wunschlisten: Prio aus dem Raidplaner, Tooltip/Beute-Hinweis, Abhaken und Weitergabe in der Gruppe

local RAID = table.concat({
    "#ELTERNABEND-RAID 1",
    "raid;abcd1234;Onyxias Hort;onyxia;2026-11-28 21:00",
    "spieler;Anna Sturmwind;Paladin;heal;dabei",
    "spieler;Beta Lux;Paladin;tank;dabei",
    "wunsch;Beta Lux;18813;1",
    "wunsch;Greta Glutherz;18813;2",
    "wunsch;Anna Sturmwind;18813;3",
    "prio;18813;Greta Glutherz,Beta Lux,Anna Sturmwind",
    "wunsch;Anna Sturmwind;17078;1",
    "prio;17078;Anna Sturmwind",
    "#ENDE",
}, "\n")

local function Raid(w)
    local ns = w.ns
    ns.Raid.members = {}
    ns.Raid.byKey = {}
    for _, name in ipairs({ "Anna Sturmwind", "Beta Lux" }) do
        local m = { name = name, key = ns.NameKey(name), online = true }
        table.insert(ns.Raid.members, m)
        ns.Raid.byKey[m.key] = m
    end
end

test("Wunschliste: Prio aus dem Raid-Text, wer gerade dran ist, Abhaken", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    check(ns.Web:Import(RAID), "Import fehlgeschlagen")
    seen(w, "print", "Wunschliste mit Prio für 2 Items")
    seen(w, "print", "Du bist als Nächstes dran bei")
    equal(ns.WL:Count(), 2)
    Raid(w)
    -- Greta Glutherz ist nicht im Raid: Beta Lux ist dran, danach Anna Sturmwind
    equal(ns.WL:Next(18813).name, "Beta Lux")
    equal(ns.WL:Label(18813), "Beta Lux · danach Anna Sturmwind")
    equal(ns.WL:Rank(18813, ns.NameKey("Greta Glutherz")), 2)
    -- Beta Lux bekommt den Ring: Anna rückt nach
    ns.WL:MarkWon(18813, "Beta Lux")
    equal(ns.WL:Next(18813).name, "Anna Sturmwind")
    equal(#ns.WL:Prio(18813), 2)
    noErrors(w)
end)

test("Wunschliste: Weitergabe in der Gruppe (ohne die, die es schon haben) und neuere Liste bleibt", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    ns.Web:Import(RAID)
    ns.WL:MarkWon(18813, "Greta Glutherz")
    local text = ns.WL:Serialize()
    local at = ns.WL:Data().importedAt
    ns.WL:Clear()
    equal(ns.WL:Count(), 0)
    ns.WL:ImportSerialized(text, "Beta Lux")
    equal(ns.WL:Count(), 2)
    equal(#ns.WL:Prio(18813), 2)
    equal(ns.WL:Prio(18813)[1].name, "Beta Lux")
    equal(ns.WL:Rank(18813, ns.NameKey("Anna Sturmwind")), 3)
    -- Eine ältere Liste überschreibt die eigene nicht
    ns.WL:ImportSerialized((text:gsub("^%d+", tostring(at - 100))) .. ";99999:Niemand:", "Mira")
    equal(ns.WL:Data().prio[99999], nil)
    noErrors(w)
end)

test("Wunschliste: Raid ohne Wunschlisten-Zeilen entfernt eine alte Liste", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    ns.Web:Import(RAID)
    equal(ns.WL:Count(), 2)
    ns.Web:Import("#ELTERNABEND-RAID 1\nraid;abcd5678;Barrow Deeps;barrow;2026-11-29 21:00\nspieler;Beta Lux;Paladin;tank;dabei\n#ENDE")
    equal(ns.WL:Data(), nil)
    noErrors(w)
end)

local RAID2 = table.concat({
    "#ELTERNABEND-RAID 1",
    "raid;abcd5678;Onyxias Hort;onyxia;2026-11-28 21:00",
    "spieler;Anna Sturmwind;Paladin;heal;dabei",
    "spieler;Beta Lux;Paladin;tank;dabei",
    "wunsch;Beta Lux;18813;1",
    "wunsch;Anna Sturmwind;18813;2",
    "prio;18813;Beta Lux,Anna Sturmwind",
    "wunsch;Beta Lux;17078;1",
    "wunsch;Anna Sturmwind;17078;1",
    "prio;17078;Beta Lux,Anna Sturmwind",
    "wunsch;Beta Lux;18205;1",
    "prio;18205;Beta Lux",
    "#ENDE",
}, "\n")

test("Wunschliste: höchstens ein Item pro Abend – wer heute schon eins hat, rückt nach hinten", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    check(ns.Web:Import(RAID2), "Import fehlgeschlagen")
    Raid(w)
    equal(ns.WL:Next(17078).name, "Beta Lux")
    -- Beta Lux bekommt den Ring (stand auf der Wunschliste)
    ns.WL:MarkWon(18813, "Beta Lux")
    -- beim nächsten Item ist Anna dran, Beta Lux steht hinten
    equal(ns.WL:Next(17078).name, "Anna Sturmwind")
    local prio = ns.WL:Prio(17078)
    equal(prio[2].name, "Beta Lux")
    check(prio[2].tonight, "nicht als „heute schon“ markiert")
    -- braucht es sonst niemand, bekommt er es trotzdem
    equal(ns.WL:Next(18205).name, "Beta Lux")
    -- am nächsten Abend wieder vorne
    local now = w.env.time()
    w.env.time = function() return now + 13 * 3600 end
    equal(ns.WL:Next(17078).name, "Beta Lux")
    noErrors(w)
end)

test("Wunschliste: Item ohne Wunsch zählt nicht als Wunschlisten-Item des Abends", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    check(ns.Web:Import(RAID2), "Import fehlgeschlagen")
    Raid(w)
    ns.WL:MarkWon(99999, "Beta Lux") -- gewürfeltes Item, das auf keiner Liste steht
    equal(ns.WL:Next(17078).name, "Beta Lux")
    noErrors(w)
end)

test("Wunschliste: dieselbe Liste erneut von der Raidleitung = keine neue Chatzeile", function()
    local w = login({ guild = "Elternabend" })
    w:advance(5)
    local ns = w.ns
    ns.Web:Import(RAID)
    seen(w, "print", "Wunschliste: Du bist als Nächstes dran")
    local text = ns.WL:Serialize()
    w:clear()
    -- Nachzügler, /reload, mehrere Assistenten: dieselbe Liste kommt immer wieder
    for _ = 1, 3 do ns.WL:ImportSerialized(text, "Beta Lux") end
    notSeen(w, "print", "Wunschliste:")
    -- Ändert sich für einen selbst etwas, kommt die Zeile wieder
    ns.WL:MarkWon(17078, "Anna Sturmwind")
    ns.WL:ImportSerialized(ns.WL:Serialize(), "Beta Lux")
    seen(w, "print", "Wunschliste: Du stehst auf 1 Prio%-Liste")
    -- Von Hand geladen: immer anzeigen
    w:clear()
    ns.Web:Import(RAID)
    seen(w, "print", "Wunschliste:")
    noErrors(w)
end)

test("Wunschliste: Nachfrage eines Nachzüglers beantwortet nur einer", function()
    local w = login({ guild = "Elternabend", raid = true, leader = true })
    w:advance(5)
    local ns = w.ns
    ns.Web:Import(RAID)
    w:clear()
    -- Antwort ist vorgemerkt; ein Assistent schickt schon → selbst nicht noch einmal senden
    for _, h in ipairs({ "WLS", "PLN", "DKS" }) do
        ns.Comm.srqPending = true
        ns.Comm.handlers[h]("Beta Lux", {})
        check(not ns.Comm.srqPending, h .. ": Antwort trotz fremder Sendung noch vorgemerkt")
    end
    noErrors(w)
end)
