-- Meine Rollen: Hauptrolle und „kann auch“ je Charakter, Weitergabe im Profil, Gildenliste, Gruppensuche, Klassenliste

local function Gilde()
    local w = login({
        guild = "Elternabend",
        roster = {
            { name = "Anna Sturmwind", online = true, classFile = "PALADIN" },
            { name = "Beta Lux", online = true, classFile = "PALADIN" },
            { name = "Greta Glutherz", online = false, classFile = "WARLOCK" },
            { name = "Bilban Kolbenknall", online = true, classFile = "WARRIOR" },
        },
    })
    w:advance(30)
    w:clear()
    return w
end

-- Profil eines anderen mit Rollen, wie es über PRF ankommt
local function Profil(w, name, cr, t)
    local rec = table.concat({ name, t or w.env.time(), "", 0, "", 0, "", 0, cr or "" }, "^")
    w:receive("PRF\t" .. rec, "GUILD", name)
end

test("Rollen: Code lesen und schreiben", function()
    local w = Gilde()
    local P = w.ns.Profile
    local main, also = P.ParseRoles("h+d")
    equal(main, "heal")
    check(also.dd and not also.tank, "kann auch falsch")
    equal(P.PackRoles("tank", { dd = true, heal = true }), "t+h+d")
    equal(P.PackRoles("dd", { dd = true }), "d")
    equal(P.ParseRoles("x"), nil)
    equal(P.ParseRoles("h+h"), nil)
    equal(P.RoleText("heal", { dd = true }), "Heiler · kann auch DD")
    check(P.CanPlay("WARRIOR", "tank") and not P.CanPlay("WARRIOR", "heal"), "Krieger")
    check(P.CanPlay("MAGE", "dd") and not P.CanPlay("MAGE", "tank"), "Magier")
    noErrors(w)
end)

test("Rollen: Klicken im Fenster – aus, Hauptrolle, kann auch, aus", function()
    local w = Gilde()
    local ns = w.ns
    local P = ns.Profile
    local me = ns.PlayerKey()
    ns.UI:ShowRoles()
    check(ns.UI.rolesFrame:IsShown(), "Fenster nicht offen")
    ns.UI:CycleCharRole(me, "heal")
    equal(P.MyCharRoles()[me], "h")
    ns.UI:CycleCharRole(me, "dd")       -- neue Hauptrolle, Heiler wird „kann auch“
    equal(P.MyCharRoles()[me], "d+h")
    ns.UI:CycleCharRole(me, "dd")       -- Hauptrolle DD → kann auch, Heiler rückt nach
    equal(P.MyCharRoles()[me], "h+d")
    ns.UI:CycleCharRole(me, "dd")       -- kann auch → aus
    equal(P.MyCharRoles()[me], "h")
    ns.UI:CycleCharRole(me, "heal")     -- einzige Rolle → aus
    equal(P.MyCharRoles()[me], nil)
    ns.UI:CycleCharRole(me, "heal")
    ns.UI:CycleCharRole(me, "tank")
    ns.UI:RefreshRoles()
    local row = ns.UI.rolesFrame.rows[1]
    check(row.buttons.tank:GetText():find("RaidTargetingIcon_1", 1, true), "Hauptrolle ohne Stern: " .. tostring(row.buttons.tank:GetText()))
    check(not row.buttons.tank:GetText():find("★", 1, true), "Stern als Zeichen kann das Spiel nicht anzeigen")
    check(row.buttons.heal:GetText():find("+", 1, true), "kann auch ohne Plus")
    -- an die Gilde gegangen
    w:advance(5)
    check(w:find("comm", "PRF.*anna sturmwind=t%+h"), "Rollen nicht im Profil gesendet")
    noErrors(w)
end)

test("Rollen: von anderen empfangen – Gildenliste mit Tooltip und Filter „Tanks“", function()
    local w = Gilde()
    local ns = w.ns
    local P = ns.Profile
    Profil(w, "Beta Lux", "beta lux=t+d")
    local main, also = P:RoleOf("Beta Lux", "PALADIN")
    equal(main, "tank")
    check(also.dd, "kann auch DD fehlt")
    -- Hexenmeister ohne Eintrag: DD (ohne Eintrag)
    local m2, _, implicit = P:RoleOf("Greta Glutherz", "WARLOCK")
    equal(m2, "dd")
    check(implicit, "sollte ohne Eintrag sein")
    -- Gildenliste: Filter Tanks
    ns.UI:Show("mitglieder")
    local p = ns.UI.panels.mitglieder
    p.filter = "role:tank"
    p:Refresh()
    local shown = {}
    for _, row in ipairs(p.list.rows or {}) do if row:IsShown() and row.data then shown[row.data.key] = true end end
    check(shown["beta lux"], "Beta Lux fehlt unter Tanks")
    check(not shown["greta glutherz"], "Greta sollte nicht bei Tanks stehen")
    -- Tooltip und Filtermenü laufen ohne Fehler
    for _, row in ipairs(p.list.rows) do
        if row:IsShown() and row.data and row.data.key == "beta lux" then w:call(p.list.onEnter, row, row.data) end
    end
    p.filter = nil
    p:Refresh()
    noErrors(w)
end)

test("Rollen: ein älteres Addon reicht das Profil ohne Rollen weiter – die Rollen bleiben", function()
    local w = Gilde()
    local P = w.ns.Profile
    local t = w.env.time()
    Profil(w, "Beta Lux", "beta lux=h", t)
    w:receive("PRF\t" .. table.concat({ "Beta Lux", t, "", 0, "", 0, "", 0 }, "^"), "GUILD", "Beta Lux")
    equal(P:RoleOf("Beta Lux", "PALADIN"), "heal")
    -- gleich alt ohne Rollen, dann mit: die mit Rollen gewinnt
    Profil(w, "Bilban Kolbenknall", nil, t)
    equal(P:RoleOf("Bilban Kolbenknall", "WARRIOR"), nil)
    Profil(w, "Bilban Kolbenknall", "bilban kolbenknall=t", t)
    equal(P:RoleOf("Bilban Kolbenknall", "WARRIOR"), "tank")
    noErrors(w)
end)

test("Rollen: Klassenliste für die Webseite nimmt die Rolle mit", function()
    local w = Gilde()
    local ns = w.ns
    Profil(w, "Beta Lux", "beta lux=h+d")
    ns.Members.dirty = true
    if ns.Members.Update then w:call(function() ns.Members:Update() end) end
    local text = ns.Web:BuildRoster()
    check(text, "keine Klassenliste")
    check(text:find("\nm;Beta Lux;PALADIN;[^\n]*;h%+d\n"), "Rolle fehlt in der Klassenliste:\n" .. text)
    check(text:find("\nm;Greta Glutherz;WARLOCK;[^\n]*;\n"), "Greta sollte ohne Rolle sein:\n" .. text)
    noErrors(w)
end)

test("Rollen: Gruppensuche markiert die eigene Hauptrolle und nennt Tanks, die online sind", function()
    local w = Gilde()
    local ns = w.ns
    ns.UI:CycleCharRole(ns.PlayerKey(), "heal")
    Profil(w, "Bilban Kolbenknall", "bilban kolbenknall=t")
    ns.UI:Show("gruppen")
    local p = ns.UI.panels.gruppen
    p:Refresh()
    check(p.joinButtons.heal:GetText():find("RaidTargetingIcon_1", 1, true), "Heiler-Knopf ohne Stern: " .. tostring(p.joinButtons.heal:GetText()))
    check(not p.joinButtons.tank:GetText():find("RaidTargetingIcon_1", 1, true), "Tank-Knopf mit Stern")
    noErrors(w)
end)

test("Rollen: Filter „Tanks online“ zeigt nur, wer gerade mit einem Tank online ist", function()
    local w = Gilde()
    local ns = w.ns
    Profil(w, "Beta Lux", "beta lux=t")              -- online
    Profil(w, "Greta Glutherz", "greta glutherz=d")  -- offline, kein Tank
    Profil(w, "Bilban Kolbenknall", "bilban kolbenknall=t+d")  -- online
    ns.UI:Show("mitglieder")
    local p = ns.UI.panels.mitglieder
    local function Shown()
        local out = {}
        for _, row in ipairs(p.list.rows or {}) do if row:IsShown() and row.data then out[row.data.key] = true end end
        return out
    end
    p.filter = "role:tank:online"
    p:Refresh()
    local s = Shown()
    check(s["beta lux"] and s["bilban kolbenknall"], "online Tanks fehlen")
    check(not s["greta glutherz"] and not s["anna sturmwind"], "zu viele")
    -- Bilban geht offline: fällt raus
    for _, e in ipairs(ns.Members.list) do if e.key == "bilban kolbenknall" then e.online = false end end
    p:Refresh()
    s = Shown()
    check(s["beta lux"] and not s["bilban kolbenknall"], "offline Tank noch da")
    -- ohne „online“: wieder beide
    p.filter = "role:tank"
    p:Refresh()
    s = Shown()
    check(s["beta lux"] and s["bilban kolbenknall"], "Tanks ohne online fehlen")
    noErrors(w)
end)
