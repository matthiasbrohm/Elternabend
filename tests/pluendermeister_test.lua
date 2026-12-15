-- Plündermeister per Knopf im Reiter Beute » Plündermeister einrichten (nur Gruppenleitung)

local function Stubs(w, method)
    local calls = {}
    w.env.C_PartyInfo = false -- alte API (SetLootMethod), wie in Classic
    w.env.GetLootMethod = function() return method.value, 0 end
    w.env.SetLootMethod = function(m, name) table.insert(calls, { "method", m, name }); method.value = m end
    w.env.SetLootThreshold = function(t) table.insert(calls, { "threshold", t }) end
    w.env.UnitIsPlayer = function() return true end
    w.env.UnitInParty = function(u) return u == "target" and method.targetInGroup or false end
    w.env.UnitInRaid = function() return nil end
    return calls
end

test("Plündermeister: Knopf nur für die Gruppenleitung", function()
    local w = login({ guild = "Elternabend", group = true })
    Stubs(w, { value = "group" })
    w.ns.UI:Show("loot")
    local p = w.ns.UI.panels.loot
    check(not p.mlButton:IsShown(), "Knopf für Nicht-Leiter sichtbar")
    noErrors(w)
end)

test("Plündermeister: Leiter setzt sich selbst, Schwelle Selten, und wieder zurück", function()
    local w = login({ guild = "Elternabend", group = true, leader = true })
    local method = { value = "group" }
    local calls = Stubs(w, method)
    w.ns.UI:Show("loot")
    local p = w.ns.UI.panels.loot
    check(p.mlButton:IsShown(), "Knopf fehlt")
    equal(p.mlButton:GetText(), "Plündermeister einrichten")
    w:clear()
    w:call(p.mlButton:GetScript("OnClick"), p.mlButton)
    equal(calls[1][1], "method")
    equal(calls[1][2], "master")
    equal(calls[1][3], w.ns.UnitFullName("player"))
    w:advance(2)
    equal(calls[2][1], "threshold")
    equal(calls[2][2], 2)
    seen(w, "print", "Schwelle Selten")
    w:call(p.Refresh, p)
    equal(p.mlButton:GetText(), "Als Gruppe plündern")
    w:call(p.mlButton:GetScript("OnClick"), p.mlButton)
    equal(method.value, "group")
    noErrors(w)
end)

test("Plündermeister: Ziel in der Gruppe wird Plündermeister", function()
    local w = login({ guild = "Elternabend", group = true, leader = true })
    local method = { value = "group", targetInGroup = true }
    local calls = Stubs(w, method)
    w.env.UnitExists = function(u) return u == "player" or u == "target" or u == "party1" end
    local unitName = w.env.UnitName
    w.env.UnitName = function(u) if u == "target" then return "Cora", "Funkel" end return unitName(u) end
    w.ns.UI:Show("loot")
    local p = w.ns.UI.panels.loot
    w:call(p.mlButton:GetScript("OnClick"), p.mlButton)
    equal(calls[1][3], w.ns.UnitFullName("target"))
    noErrors(w)
end)

test("Plündermeister: Client ohne Funktion gibt einen Hinweis", function()
    local w = login({ guild = "Elternabend", group = true, leader = true })
    Stubs(w, { value = "group" })
    w.env.SetLootMethod = false
    w.ns.UI:Show("loot")
    local p = w.ns.UI.panels.loot
    w:clear()
    w:call(p.mlButton:GetScript("OnClick"), p.mlButton)
    seen(w, "print", "Porträt")
    noErrors(w)
end)

test("Plündermeister: neue API (C_PartyInfo) wird genutzt, wenn vorhanden", function()
    local w = login({ guild = "Elternabend", group = true, leader = true })
    Stubs(w, { value = "group" })
    local calls, current = {}, 1
    w.env.Enum = { LootMethod = { Group = 1, Masterlooter = 2 } }
    w.env.C_PartyInfo = {
        GetLootMethod = function() return current, 0 end,
        SetLootMethod = function(m, name) table.insert(calls, { m, name }); current = m end,
        SetLootThreshold = function(t) table.insert(calls, { "threshold", t }) end,
    }
    w.ns.UI:Show("loot")
    local p = w.ns.UI.panels.loot
    w:call(p.mlButton:GetScript("OnClick"), p.mlButton)
    equal(calls[1][1], 2)
    w:advance(2)
    equal(calls[2][2], 2)
    w:call(p.Refresh, p)
    equal(p.mlButton:GetText(), "Als Gruppe plündern")
    w:call(p.mlButton:GetScript("OnClick"), p.mlButton)
    equal(current, 1)
    noErrors(w)
end)
