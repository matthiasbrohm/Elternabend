-- Lootregel des Raids: Die Gilde verteilt nach Wunschliste – das Addon zeigt dann Wünsche statt Soft-Reserves

local RAID_WL = table.concat({
    "#ELTERNABEND-RAID 1",
    "raid;abcd5678;Barrow Deeps;barrow;2026-12-15 21:00",
    "loot;wunschliste",
    "spieler;Beta Lux;Paladin;heal;dabei",
    "spieler;Greta Glutherz;Priester;heal;dabei",
    "wunsch;Beta Lux;278914;1",
    "wunsch;Beta Lux;278942;2",
    "prio;278914;Beta Lux",
    "prio;278942;Beta Lux",
    "#ENDE",
}, "\n")

local function Welt()
    local w = login({ guild = "Elternabend", officer = true, rankIndex = 0, raid = true, leader = true,
        roster = { { name = "Anna Sturmwind", online = true } } })
    w:advance(30)
    w.ns.IsTrusted = function() return false end -- nicht automatisch an die Gruppe senden
    return w
end

test("Lootregel: Raid-Text mit loot;wunschliste – Übersicht zeigt Wünsche statt Soft-Reserves", function()
    local w = Welt()
    local ns = w.ns
    w:clear()
    check(ns.Web:Import(RAID_WL), "Import fehlgeschlagen")
    seen(w, "print", "2 Wünsche")
    equal(ns.db.plan.loot, "wunschliste")
    equal(ns.Web:LootMode(), "wunschliste")
    local items = ns.WL:PlayerItems(ns.NameKey("Beta Lux"))
    equal(#items, 2)
    equal(items[1].itemId, 278914)
    equal(select(1, ns.WL:WishCount()), 2)
    local UI = ns.UI
    UI:Show("raid")
    local p = UI.panels.raid
    equal(p.msr:GetText(), "Fehlende Wunschlisten")
    UI:Show("sr")
    equal(UI.viewTabs.sr:GetText(), "Wunschliste")
    noErrors(w)
end)

test("Lootregel: Fehlende Wunschlisten ansagen nennt, wer nichts eingetragen hat", function()
    local w = Welt()
    local ns = w.ns
    ns.Web:Import(RAID_WL)
    ns.Raid.members = {
        { key = ns.NameKey("Beta Lux"), name = "Beta Lux" },
        { key = ns.NameKey("Greta Glutherz"), name = "Greta Glutherz" },
    }
    w:clear()
    ns.Raid:AnnounceMissingSR()
    w:advance(1)
    seen(w, "chat", "Noch nichts auf der Wunschliste .*Greta Glutherz")
    noErrors(w)
end)

test("Lootregel: Soft-Reserve-Raid (Schlafsack) bleibt bei Soft-Reserves", function()
    local w = Welt()
    local ns = w.ns
    ns.Web:Import(table.concat({ "#ELTERNABEND-RAID 1", "raid;abcd1234;Gemütlicher Schlafsack;schlafsack;2026-11-24 21:00",
        "loot;sr", "spieler;Beta Lux;Paladin;tank;dabei", "sr;Beta Lux;19019;Donnerzorn;Ragnaros", "#ENDE" }, "\n"))
    equal(ns.Web:LootMode(), "sr")
    ns.UI:Show("raid")
    equal(ns.UI.panels.raid.msr:GetText(), "Fehlende SR ansagen")
    ns.UI:Show("sr")
    equal(ns.UI.viewTabs.sr:GetText(), "Soft-Reserve")
    noErrors(w)
end)

test("Lootregel: älterer Raid-Text ohne loot-Zeile – Standard ist die Wunschliste", function()
    local w = Welt()
    local ns = w.ns
    ns.Web:Import("#ELTERNABEND-RAID 1\nraid;abcd5678;Barrow Deeps;barrow;2026-12-15 21:00\nspieler;Beta Lux;Paladin;tank;dabei\n#ENDE")
    equal(ns.Web:LootMode(), "wunschliste")
    noErrors(w)
end)

test("Lootregel: Plündermeister zeigt bei Wunschliste die Prio-Regel, Vergabe an Prio heißt „Wunschliste“", function()
    local w = Welt()
    local ns = w.ns
    ns.Web:Import(RAID_WL)
    local UI = ns.UI
    UI:Show("loot")
    equal(UI.viewTabs.history:GetText(), "Beute-Bericht")
    -- Direkt vergeben an jemanden aus der Prio → Art „Wunschliste“
    ns.Loot.current = { itemId = 278914, link = "[Crystalheart Skullcap]", rolls = {} }
    ns.Loot:Award("Beta Lux")
    equal(ns.db.history[1].label, "Wunschliste")
    noErrors(w)
end)
