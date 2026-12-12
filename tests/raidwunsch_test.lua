-- Raidwünsche (Reiter entfernt): ältere Addons schicken den Raidwunsch im Profil weiter – das Profil bleibt kompatibel

local function Gilde(officer)
    local w = login({
        guild = "Elternabend", officer = officer,
        roster = {
            { name = "Anna Sturmwind", online = true },
            { name = "Beta Lux", online = true, classFile = "PALADIN" },
            { name = "Greta Glutherz", online = false, classFile = "WARLOCK" },
            { name = "Beta Eisenfuss", online = false, classFile = "WARRIOR" },
        },
    })
    w:advance(30)
    w:clear()
    return w
end

-- Raidwunsch eines anderen, wie er über PRF ankommt
local function Wunsch(w, name, wish, raid, roles)
    local rec = table.concat({ name, w.env.time(), "", 0, "", wish, raid, roles }, "^")
    w:receive("PRF\t" .. rec, "GUILD", name)
end

test("Raidwünsche: ein älteres Addon reicht den Stand ohne Raidwunsch weiter – der mit Wunsch gewinnt", function()
    local w = Gilde(false)
    local P = w.ns.Profile
    local t = w.env.time()
    w:receive("PRF\t" .. table.concat({ "Beta Lux", t, "0404000", 0, "" }, "^"), "GUILD", "Beta Lux")
    local e = w.ns.Members:Find("Beta Lux")
    equal(P:For(e).wish, nil)
    w:receive("PRF\t" .. table.concat({ "Beta Lux", t, "0404000", 0, "", 1, "00000000000080", 2 }, "^"), "GUILD", "Beta Lux")
    equal(P:For(e).wish, 1)
    -- und umgekehrt nicht wieder zurück
    w:receive("PRF\t" .. table.concat({ "Beta Lux", t, "0404000", 0, "" }, "^"), "GUILD", "Beta Lux")
    equal(P:For(e).wish, 1)
    noErrors(w)
end)
