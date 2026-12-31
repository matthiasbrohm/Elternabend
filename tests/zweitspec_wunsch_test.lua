-- Zweitspec auf der Wunschliste: Hauptspec zuerst, höchstens ein Zweitspec-Item pro Abend, Gleichstand nach Beute

local LINK = "|cffa335ee|Hitem:30999::::::::60:::::|h[Testklinge]|h|r"
local RAID = table.concat({
    "#ELTERNABEND-RAID 1",
    "raid;abcd1234;Hyjalgipfel;hyjal;2026-12-20 21:00",
    "loot;wunschliste",
    "wunsch;Beta Lux;1001;3",
    "wunsch;Greta Glutherz;1001;1",
    "prio;1001;Beta Lux,Greta Glutherz",
    "zweit;1001;Greta Glutherz",
    "wunsch;Greta Glutherz;1002;1",
    "prio;1002;Greta Glutherz",
    "zweit;1002;Greta Glutherz",
    "wunsch;Greta Glutherz;1003;1",
    "wunsch;Cora Kessel;1003;2",
    "prio;1003;Greta Glutherz,Cora Kessel",
    "zweit;1003;Greta Glutherz,Cora Kessel",
    "wunsch;Beta Lux;1004;1",
    "wunsch;Cora Kessel;1004;1",
    "prio;1004;Beta Lux,Cora Kessel",
    "gleich;1004;Beta Lux,Cora Kessel",
    "wunsch;Beta Lux;1005;1",
    "prio;1005;Beta Lux",
    "#ENDE",
}, "\n")

local function Raid()
    local w = login({ guild = "Elternabend", raid = true, leader = true })
    w:advance(30)
    local ns = w.ns
    local me = ns.UnitFullName("player")
    ns.IsTrusted = function(name) return ns.SameName(name, me) end
    check(ns.Web:Import(RAID), "Import fehlgeschlagen")
    ns.Raid.members, ns.Raid.byKey = {}, {}
    for _, name in ipairs({ me, "Beta Lux", "Greta Glutherz", "Cora Kessel" }) do
        local m = { name = name, key = ns.NameKey(name), online = true }
        table.insert(ns.Raid.members, m)
        ns.Raid.byKey[m.key] = m
    end
    w.env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
    w:clear()
    return w, ns
end

test("Zweitspec: Hauptspec-Wunsch geht vor, auch wenn der Hauptspec heute schon etwas hat", function()
    local w, ns = Raid()
    equal(ns.WL:Next(1001).name, "Beta Lux")
    ns.WL:MarkWon(1005, "Beta Lux")
    equal(ns.WL:Next(1001).name, "Beta Lux")
    ns.WL:Pass(1001, "Beta Lux")
    equal(ns.WL:Next(1001).name, "Greta Glutherz")
    noErrors(w)
end)

test("Zweitspec: nach einem Zweitspec-Item ist der Nächste dran, allein wird ausgewürfelt, am nächsten Tag wieder normal", function()
    local w, ns = Raid()
    equal(ns.WL:Next(1002).name, "Greta Glutherz")
    ns.WL:MarkWon(1003, "Greta Glutherz")
    equal(ns.WL:Next(1002), nil)
    equal(ns.WL:CappedPresent(1002)[1], "Greta Glutherz")
    check(ns.RollPrompt.NeedsRoll({ itemId = 1002, link = LINK, quality = 4 }), "keine Nachfrage zum Auswürfeln")
    check(ns.RollPrompt.Reason({ itemId = 1002 }):find("heute aber schon ein Zweitspec"), "falscher Grund")
    local now = w.env.time()
    w.env.time = function() return now + 13 * 3600 end
    equal(ns.WL:Next(1002).name, "Greta Glutherz")
    noErrors(w)
end)

test("Zweitspec: ausgewürfeltes Zweitspec-Item zählt mit – beim Würfeln danach ganz hinten", function()
    local w, ns = Raid()
    ns.Loot:StartRoll({ itemId = 30999, link = LINK })
    w:advance(1)
    notSeen(w, "chat", "kommt danach")
    w:fire("CHAT_MSG_SYSTEM", "Greta Glutherz rolls 40 (1-50)")
    ns.Loot:Award("Greta Glutherz")
    equal(ns.WL:Next(1003).name, "Cora Kessel") -- Gretas Zweitspec-Wunsch steht jetzt hinten
    w:clear()
    ns.Loot:StartRoll({ itemId = 1002, link = LINK })
    w:advance(1)
    seen(w, "chat", "kommt danach")
    w:fire("CHAT_MSG_SYSTEM", "Greta Glutherz rolls 99 (1-100)") -- laut Liste nur Zweitspec
    w:fire("CHAT_MSG_SYSTEM", "Cora Kessel rolls 2 (1-50)")
    local sorted = ns.Loot:GetSortedRolls()
    equal(sorted[1].name, "Cora Kessel")
    check(sorted[2].capped and sorted[2].valid, "Greta muss gültig, aber hinten sein")
    ns.Loot:CancelRoll()
    -- Hauptspec-Wurf bei einem anderen Item bleibt unberührt
    ns.Loot:StartRoll({ itemId = 30999, link = LINK })
    w:fire("CHAT_MSG_SYSTEM", "Greta Glutherz rolls 5 (1-100)")
    equal(ns.Loot:GetSortedRolls()[1].label, "MS")
    noErrors(w)
end)

test("Zweitspec: Weitergabe in der Gruppe und Vergabe durch andere", function()
    local w, ns = Raid()
    local text = ns.WL:Serialize()
    ns.WL:Clear()
    ns.WL:ImportSerialized(text, "Beta Lux")
    check(ns.WL:IsOff(1001, ns.NameKey("Greta Glutherz")))
    check(not ns.WL:IsOff(1001, ns.NameKey("Beta Lux")))
    ns.IsTrusted = function() return true end
    ns.Comm.handlers.AWARD("Beta Lux", { "AWARD", LINK, "Greta Glutherz", "", "OS/Twink", "40" })
    check(ns.WL:HadOffspec(ns.NameKey("Greta Glutherz")))
    noErrors(w)
end)

test("Gleichstand: wer heute weniger bekommen hat, ist dran; sonst auswürfeln", function()
    local w, ns = Raid()
    equal(#ns.WL:Next(1004).tie, 2)
    ns.Loot:StartRoll({ itemId = 30999, link = LINK })
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 40 (1-100)")
    ns.Loot:Award("Beta Lux")
    local nextUp = ns.WL:Next(1004)
    equal(nextUp.name, "Cora Kessel")
    equal(nextUp.tie, nil)
    noErrors(w)
end)

test("Würfeln ohne Wunsch: wer heute noch nichts hat, kommt zuerst – Hauptspec bleibt vor Zweitspec", function()
    local w, ns = Raid()
    ns.Loot:StartRoll({ itemId = 30999, link = LINK })
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 40 (1-100)")
    ns.Loot:Award("Beta Lux")
    ns.Loot:StartRoll({ itemId = 30998, link = LINK })
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 98 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Greta Glutherz rolls 3 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Cora Kessel rolls 50 (1-50)")
    local names = {}
    for _, r in ipairs(ns.Loot:GetSortedRolls()) do table.insert(names, r.name) end
    equal(table.concat(names, ","), "Greta Glutherz,Beta Lux,Cora Kessel")
    check(ns.Loot:GetSortedRolls()[2].had, "nicht als „heute schon Beute“ markiert")
    noErrors(w)
end)
