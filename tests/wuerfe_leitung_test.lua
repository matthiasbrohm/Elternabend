-- Würfelfenster für die Raidleitung (Bedarf/Gier) und Hinweis, wenn im Wunschlisten-Raid nicht per Plündermeister
-- geplündert wird

local SCHWERT = "|cff1eff00|Hitem:2000::::::::60:::::::|h[Grünes Schwert]|h|r"

local function Welt(opts)
    local w = login({ guild = "Elternabend", raid = true, leader = opts.leader, roster = { { name = "Anna Sturmwind", online = true } } })
    w.env.LOOT_ROLL_NEED = "%s has selected Need for: %s"
    w.env.C_PartyInfo = false
    w.env.GetLootMethod = function() return opts.method or "group", 0 end
    w:advance(30)
    w:clear()
    return w
end

test("Würfelfenster: öffnet sich bei der Raidleitung von selbst", function()
    local w = Welt({ leader = true })
    equal(w.ns.Opt("rollWindow"), false)
    check(w.ns.Rolls:Enabled(), "für die Leitung nicht an")
    w:fire("CHAT_MSG_LOOT", "Beta has selected Need for: " .. SCHWERT)
    equal(#w.ns.Rolls:List(), 1)
    check(w.ns.Rolls.frame and w.ns.Rolls.frame:IsShown(), "Fenster nicht offen")
    noErrors(w)
end)

test("Würfelfenster: nicht für einfache Raidmitglieder, abschaltbar für die Leitung", function()
    local w = Welt({ leader = false })
    check(not w.ns.Rolls:Enabled(), "für Mitglieder an")
    w:fire("CHAT_MSG_LOOT", "Beta has selected Need for: " .. SCHWERT)
    equal(#w.ns.Rolls:List(), 0)
    local w2 = Welt({ leader = true })
    w2.ns.SetOpt("rollWindowLead", false)
    check(not w2.ns.Rolls:Enabled(), "trotz Abschalten an")
    noErrors(w)
    noErrors(w2)
end)

test("Hinweis: Wunschliste, aber Bedarf/Gier – einmal, nicht beim Plündermeister", function()
    local w = Welt({ leader = true })
    w.ns.WL.Data = function() return {} end
    w:fire("START_LOOT_ROLL", 1, 60000)
    seen(w, "print", "geplündert wird aber mit Bedarf/Gier")
    seen(w, "print", "Plündermeister einrichten")
    w:clear()
    w:fire("START_LOOT_ROLL", 2, 60000)
    notSeen(w, "print", "Bedarf/Gier")
    local w2 = Welt({ leader = true, method = "master" })
    w2.ns.WL.Data = function() return {} end
    w2:fire("START_LOOT_ROLL", 1, 60000)
    notSeen(w2, "print", "Bedarf/Gier")
    noErrors(w)
    noErrors(w2)
end)
