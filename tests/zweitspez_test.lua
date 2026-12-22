-- Würfeln ohne Wunsch: Hauptspezialisierung /roll 100 vor Zweitspezialisierung /roll 50 (Lootregeln der Gilde)

local LINK = "|cffa335ee|Hitem:30904::::::::60:::::|h[Savior's Grasp]|h|r"

local function Raid()
    local w = login({ guild = "Elternabend", raid = true, leader = true })
    w:advance(30)
    local ns = w.ns
    local me = ns.UnitFullName("player")
    ns.IsTrusted = function(name) return ns.SameName(name, me) end
    ns.Raid.members, ns.Raid.byKey = {}, {}
    for _, name in ipairs({ me, "Beta Lux", "Greta Glutherz", "Cora Kessel" }) do
        local m = { name = name, key = ns.NameKey(name), online = true }
        table.insert(ns.Raid.members, m)
        ns.Raid.byKey[m.key] = m
    end
    w:clear()
    return w
end

test("Würfeln: Ansage Hauptspez /roll 100, Zweitspez /roll 50 – 100er-Wurf schlägt jeden 50er", function()
    local w = Raid()
    local ns = w.ns
    equal(ns.db.settings.osMax, 50)
    ns.Loot:StartRoll({ itemId = 30904, link = LINK })
    w:advance(1)
    seen(w, "chat", "Hauptspez /roll 100, Zweitspez /roll 50")
    notSeen(w, "chat", "roll 99")
    w.env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)" -- wie im englischen Client
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 50 (1-50)")
    w:fire("CHAT_MSG_SYSTEM", "Greta Glutherz rolls 12 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Cora Kessel rolls 77 (1-99)")
    local sorted = ns.Loot:GetSortedRolls()
    equal(#sorted, 3)
    equal(sorted[1].name, "Greta Glutherz")
    equal(sorted[1].label, "MS")
    equal(sorted[2].name, "Beta Lux")
    equal(sorted[2].label, "OS/Twink")
    equal(sorted[3].valid, false) -- /roll 99 gilt nicht mehr
    noErrors(w)
end)

test("Würfeln: Wer noch die alte Einstellung 99 gespeichert hat, wird auf 50 umgestellt", function()
    local w = login({ guild = "Elternabend", db = { settings = { osMax = 99 }, optionsVersion = 3 } })
    equal(w.ns.db.settings.osMax, 50)
    noErrors(w)
end)
