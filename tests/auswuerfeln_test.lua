-- Auswürfeln ohne Einstellung: Nachfrage beim Plündermeister, Fenster mit Knöpfen für alle

local function Link(id, name) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::::|h[" .. name .. "]|h|r" end
local HELM, RING = Link(5003, "Epischer Helm"), Link(5005, "Epischer Ring")

local function Raid(lead)
    local w = login({ guild = "Elternabend", raid = true, leader = lead })
    w:advance(30)
    local ns = w.ns
    local me = ns.UnitFullName("player")
    ns.IsTrusted = function(name) return ns.SameName(name, lead and me or "Beta Lux") end
    ns.IsMasterLooter = function() return lead end
    ns.Raid.members, ns.Raid.byKey = {}, {}
    for _, name in ipairs({ me, "Beta Lux" }) do
        local m = { name = name, key = ns.NameKey(name), online = true }
        table.insert(ns.Raid.members, m)
        ns.Raid.byKey[m.key] = m
    end
    w.rolls = {}
    w.env.RandomRoll = function(min, max) table.insert(w.rolls, min .. "-" .. max) end
    w.env.StaticPopup_Show = function(which, a, b, data)
        w:record("popup", which .. " " .. tostring(a) .. " " .. tostring(b))
        w.data = data
    end
    w.env.StaticPopup_Hide = function(which) w:record("popuphide", which) end
    w:clear()
    return w
end

local function Leiche(w, slots, guid)
    w.env.GetNumLootItems = function() return #slots end
    w.env.GetLootSlotLink = function(i) return slots[i] and slots[i][1] end
    w.env.GetLootSlotInfo = function(i) return 134400, "Item", 1, nil, slots[i][2], false end
    w.env.GetLootSourceInfo = function() return guid or "Creature-1" end
    w:fire("LOOT_OPENED")
end

local function Klick(w, button, reason)
    local d = w.env.StaticPopupDialogs.ELTERNABEND_ASK_ROLL
    w:call(d[button], {}, w.data, reason)
end

local function Offen(w)
    local f = w.ns.RollPrompt.frame
    return f and f:IsShown() or false
end

test("Auswürfeln: episches Item ohne Wunsch – Nachfrage auch bei „Alles aus“, Klick startet die Runde", function()
    local w = Raid(true)
    w.ns.SetPreset("aus")
    Leiche(w, { { Link(5001, "Blauer Ring"), 3 }, { HELM, 4 } })
    seen(w, "popup", "ELTERNABEND_ASK_ROLL .*Epischer Helm")
    Klick(w, "OnAccept")
    w:advance(1)
    seen(w, "chat", "Epischer Helm.*Hauptspez /roll 100, Zweitspez /roll 50")
    seen(w, "comm", "ROLL .*Epischer Helm")
    check(Offen(w), "eigenes Fenster fehlt")
    noErrors(w)
end)

test("Auswürfeln: keine Nachfrage bei Wunsch, blauen Items oder ohne Plündermeister", function()
    local w = Raid(true)
    w.ns.WL:Set({ [5003] = { "Beta Lux" } }, {})
    Leiche(w, { { HELM, 4 }, { Link(5001, "Blauer Ring"), 3 } })
    notSeen(w, "popup", "ASK_ROLL")
    -- Wunsch nur von jemandem, der nicht da ist: auswürfeln
    w.ns.WL:Set({ [5003] = { "Greta Glutherz" } }, {})
    Leiche(w, { { HELM, 4 } })
    seen(w, "popup", "ASK_ROLL")
    local w2 = Raid(false)
    Leiche(w2, { { HELM, 4 } })
    notSeen(w2, "popup", "ASK_ROLL")
    noErrors(w)
    noErrors(w2)
end)

test("Auswürfeln: „Später“ fragt nach dem nächsten Item, dieselbe Leiche nicht noch einmal, eine neue schon", function()
    local w = Raid(true)
    Leiche(w, { { HELM, 4 }, { RING, 4 } })
    seen(w, "popup", "Epischer Helm")
    notSeen(w, "popup", "Epischer Ring")
    Klick(w, "OnCancel", "clicked")
    w:advance(1)
    seen(w, "popup", "Epischer Ring")
    Klick(w, "OnCancel", "clicked")
    w:fire("LOOT_CLOSED")
    w:clear()
    Leiche(w, { { HELM, 4 }, { RING, 4 } })
    notSeen(w, "popup", "ASK_ROLL")
    w:fire("LOOT_CLOSED")
    Leiche(w, { { HELM, 4 } }, "Creature-2")
    seen(w, "popup", "Epischer Helm")
    -- Leiche zu, ohne zu antworten: Frage weg, beim nächsten Öffnen wieder da
    w:fire("LOOT_CLOSED")
    seen(w, "popuphide", "ASK_ROLL")
    w:clear()
    Leiche(w, { { HELM, 4 } }, "Creature-2")
    seen(w, "popup", "Epischer Helm")
    noErrors(w)
end)

test("Auswürfeln: nach der Vergabe kommt die Frage zum nächsten Item", function()
    local w = Raid(true)
    Leiche(w, { { HELM, 4 }, { RING, 4 } })
    w.ns.CanGiveMasterLoot = function() return false end
    w.env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
    Klick(w, "OnAccept")
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 50 (1-100)")
    w.ns.Loot:EndRoll()
    notSeen(w, "popup", "Epischer Ring")
    w.ns.Loot:Award("Beta Lux")
    seen(w, "popup", "Epischer Ring")
    noErrors(w)
end)

test("Auswürfeln: Mitspieler bekommt das Fenster, Knopf würfelt, Ende schließt es", function()
    local w = Raid(false)
    local P = w.ns.RollPrompt
    w.ns.SetPreset("aus")
    w:receive("ROLL\t" .. HELM .. "\t20\t\t\t100\t50", "RAID", "Beta Lux")
    check(Offen(w), "kein Fenster")
    check(P.frame.off:IsShown(), "Zweitspez fehlt")
    w:call(P.frame.off:GetScript("OnClick"), P.frame.off)
    equal(w.rolls[1], "1-50")
    check(not Offen(w), "nach dem Wurf noch offen")
    -- Reittier: nur ein Knopf; Ende der Runde schließt
    w:receive("ROLL\t" .. RING .. "\t20\t\tmount\t100\t50", "RAID", "Beta Lux")
    check(Offen(w) and not P.frame.off:IsShown(), "Reittier mit Zweitspez")
    w:receive("ROLLEND", "RAID", "Beta Lux")
    check(not Offen(w), "nach dem Ende noch offen")
    -- ältere Version beim Plündermeister: ohne Zusatzangaben
    w:receive("ROLL\t" .. HELM .. "\t20", "RAID", "Beta Lux")
    w:call(P.frame.main:GetScript("OnClick"), P.frame.main)
    equal(w.rolls[2], "1-100")
    noErrors(w)
end)

test("Auswürfeln: kein Fenster bei fremder Soft-Reserve, fremdem Gleichstand oder von Unbefugten", function()
    local w = Raid(false)
    w:receive("ROLL\t" .. HELM .. "\t20\t\tsr\t100\t50", "RAID", "Beta Lux")
    check(not Offen(w), "bei fremder Soft-Reserve")
    w:receive("ROLL\t" .. HELM .. "\t20\tGreta Glutherz,Cora Kessel\ttie\t100\t50", "RAID", "Beta Lux")
    check(not Offen(w), "bei fremdem Gleichstand")
    w:receive("ROLL\t" .. HELM .. "\t20\t\t\t100\t50", "RAID", "Cora Kessel")
    check(not Offen(w), "von jemandem ohne Rechte")
    w:receive("ROLL\t" .. HELM .. "\t20\t" .. w.ns.UnitFullName("player") .. ",Beta Lux\ttie\t100\t50", "RAID", "Beta Lux")
    check(Offen(w) and not w.ns.RollPrompt.frame.off:IsShown(), "eigener Gleichstand")
    noErrors(w)
end)

test("Auswürfeln: niemand würfelt – die Frage zum nächsten Item kommt trotzdem", function()
    local w = Raid(true)
    Leiche(w, { { HELM, 4 }, { RING, 4 } })
    Klick(w, "OnAccept")
    w:advance(25)
    seen(w, "chat", "Keine gültigen Würfe")
    seen(w, "popup", "Epischer Ring")
    check(not Offen(w), "Fenster nach Ablauf noch offen")
    noErrors(w)
end)

test("Auswürfeln: Nachfrage warnt bei fehlender oder alter Wunschliste", function()
    local w = Raid(true)
    Leiche(w, { { HELM, 4 } }, "Creature-1")
    seen(w, "popup", "keine Wunschliste geladen")
    w:fire("LOOT_CLOSED")
    w:clear()
    w.ns.WL:Set({ [1] = { "Beta Lux" } }, {})
    Leiche(w, { { HELM, 4 } }, "Creature-2")
    seen(w, "popup", "Niemand im Raid hat es auf der Wunschliste %(geladen")
    w:fire("LOOT_CLOSED")
    w:clear()
    w.ns.db.wishlist.importedAt = w.env.time() - 13 * 3600
    Leiche(w, { { HELM, 4 } }, "Creature-3")
    seen(w, "popup", "Wunschliste ist alt")
    noErrors(w)
end)

test("Auswürfeln: kein „Würfeln“, solange laut Wunschliste jemand dran ist – nach „Passt“ schon, /ea roll geht immer", function()
    local w = Raid(true)
    local ns = w.ns
    ns.WL:Set({ [5003] = { "Beta Lux" } }, {})
    Leiche(w, { { HELM, 4 }, { Link(5001, "Blauer Ring"), 3 } })
    ns.UI:Show("loot")
    local p = ns.UI.panels.loot
    w:call(p.Refresh, p)
    local rows = p.lootList.rows
    check(not rows[1].rollBtn:IsShown(), "Würfeln trotz Wunsch")
    check(rows[1].srBtn:IsShown() and rows[1].passBtn:IsShown(), "An Prio oder Passt fehlt")
    check(rows[2].rollBtn:IsShown(), "Würfeln fehlt ohne Wunsch")
    -- Ausnahme von Hand
    w:slash("/ea roll " .. HELM)
    check(ns.Loot.current and ns.Loot.current.active, "/ea roll startet nicht")
    equal(ns.Loot.current.itemId, 5003)
    ns.Loot:CancelRoll()
    -- alle gepasst: Würfeln ist wieder da
    w:call(rows[1].passBtn:GetScript("OnClick"), rows[1].passBtn)
    w:call(p.Refresh, p)
    check(rows[1].rollBtn:IsShown() and not rows[1].srBtn:IsShown(), "nach Passt kein Würfeln")
    noErrors(w)
end)

test("Auswürfeln: Gleichstand – nur „Auswürfeln“, kein „Würfeln“ daneben", function()
    local w = Raid(true)
    local ns = w.ns
    local me = ns.UnitFullName("player")
    ns.WL:Set({ [5003] = { "Beta Lux", me } }, {}, nil, nil, { [5003] = { { "Beta Lux", me } } })
    Leiche(w, { { HELM, 4 } })
    ns.UI:Show("loot")
    local p = ns.UI.panels.loot
    w:call(p.Refresh, p)
    local row = p.lootList.rows[1]
    equal(row.srBtn:GetText(), "Auswürfeln")
    check(row.srBtn:IsShown() and not row.rollBtn:IsShown(), "falsche Knöpfe bei Gleichstand")
    noErrors(w)
end)
