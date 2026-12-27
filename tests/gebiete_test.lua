-- Gemeinsam questen: Gebiet aus der Liste wählen, Mitspieler ohne Rolle suchen, bei anderen anzeigen.

local ROSTER = { { name = "Anna Sturmwind", online = true, level = 12 }, { name = "Beta Lux", online = true, level = 14, class = "PALADIN" } }

local function Welt(extra)
    local opts = { guild = "Elternabend", roster = ROSTER }
    for k, v in pairs(extra or {}) do opts[k] = v end
    local w = login(opts)
    w:advance(40)
    w:clear()
    return w
end

local function Panel(w, tab)
    w:slash("/ea gruppen")
    w.ns.UI:Show(tab or "gruppe")
    return w.ns.UI.panels.gruppen
end

local function Waehle(p, name)
    p.pickZone:Click()
    for _, row in ipairs(p.zoneMenu.rows) do if row.item.name == name then row:Click() end end
end

test("Gebiete: vollständig, nach Stufe sortiert, keine doppelten, Name im Spiel zählt auch", function()
    local w = Welt()
    local G = w.ns.Groups
    equal(#G.GEBIETE, 37)
    local names = {}
    for i, z in ipairs(G.GEBIETE) do
        check(z.ort ~= "" and z.min >= 1 and z.max <= 60 and z.min < z.max, "unsinnig: " .. z.name)
        check(not names[z.name], "doppelt: " .. z.name)
        names[z.name] = true
        if i > 1 then check(G.GEBIETE[i - 1].min <= z.min, "nicht sortiert: " .. z.name) end
        equal(G.Zone(z.name), z)
    end
    equal(G.Zone("Shen’Dralas").name, "Shen'dralas")
    equal(G.Zone("Un'Goro-Krater").name, "Krater von Un'Goro")
    equal(G.Zone("Hyjalgipfel"), nil)
    equal(G.Zone(nil), nil)
end)

test("Gebiet wählen: Mitspieler statt Rollen, Gildenchat und Kennzeichen", function()
    local w = Welt()
    local G = w.ns.Groups
    local p = Panel(w)
    Waehle(p, "Westfall")
    check(not p.zoneMenu:IsShown(), "Liste bleibt offen")
    equal(p.what:GetText(), "Westfall")
    check(p.needQuest:IsShown() and not p.needButtons.tank:IsShown(), "Rollenknöpfe noch da")
    p.needQuest:Click()
    equal(p.need.dd, 3)
    p.post:Click()
    w:advance(3)
    equal(G:Mine().quest, true)
    equal(G:Mine().target, 4)
    equal(G:Mine().role, nil)
    seen(w, "chat", "Suche noch 3 Mitspieler zum Questen in Westfall %(9–18%)")
    seen(w, "comm", "LFG %d+ Westfall 0 0 3 .*gebiet$")
    noErrors(w)
end)

test("Gebiet, dann etwas anderes eintippen oder Dungeon wählen: wieder mit Rollen", function()
    local w = Welt()
    local p = Panel(w)
    Waehle(p, "Westfall")
    p.what:SetText("Hogger")
    w:call(p.what:GetScript("OnTextChanged"), p.what, true)
    equal(p.zone, nil)
    equal(p.need.dd, 3)
    Waehle(p, "Westfall")
    p.pick:Click()
    p.pickMenu.rows[3]:Click()
    equal(p.zone, nil)
    p.post:Click()
    equal(w.ns.Groups:Mine().quest, nil)
    equal(w.ns.Groups:Mine().what, "Die Todesminen")
    noErrors(w)
end)

test("Liste: das Gebiet, in dem man steht, zuerst, dann die passenden", function()
    local w = Welt()
    w.env.GetRealZoneText = function() return "Tanaris" end
    w.env.UnitLevel = function() return 20 end
    local p = Panel(w)
    p.pickZone:Click()
    equal(p.zoneMenu.sorted[1].item.name, "Tanaris")
    equal(p.zoneMenu.sorted[2].item.name, "Rotkammgebirge")
    equal(#p.zoneMenu.sorted, 37)
    p.pick:Click()
    check(p.pickMenu:IsShown() and not p.zoneMenu:IsShown(), "beide Listen offen")
    noErrors(w)
end)

test("Fremdes Gesuch zum Questen: Mitkommen ohne Rolle, 3 Stunden sichtbar", function()
    local w = Welt()
    local G = w.ns.Groups
    w:call(w.ns.Comm.handlers.LFG, "Beta Lux", { "LFG", "4711", "Westfall", "0", "0", "2", "Elite", "0", "", "w", "gebiet" })
    seen(w, "print", "Questen in Westfall %(2 Mitspieler%)")
    local p = Panel(w, "gruppen")
    p.selected = "4711"
    w:call(p.Refresh, p)
    check(p.joinQuest:IsShown() and p.joinQuest:IsEnabled(), "Mitkommen fehlt")
    check(not p.joinButtons.dd:IsShown(), "Rollenknöpfe noch da")
    p.joinQuest:Click()
    w:advance(1)
    seen(w, "comm", "LFGJOIN 4711 dd")
    seen(w, "chat", "Ich möchte mit zum Questen in Westfall")
    w:advance(2 * 3600)
    equal(#G:List(), 1)
    w:advance(3700)
    equal(#G:List(), 0)
    noErrors(w)
end)

test("Meldung und Einladung beim Questen: ohne Rolle, ein Platz weniger", function()
    local w = Welt()
    local G = w.ns.Groups
    G:Post("Westfall", { tank = 0, heal = 0, dd = 2 }, "", "tank", true)
    w:call(w.ns.Comm.handlers.LFGJOIN, "Beta Lux", { "LFGJOIN", G.mine.id, "dd", "PALADIN" })
    seen(w, "print", "Beta Lux möchte mit –")
    Panel(w)
    G:Invite(G:Applicants()[1])
    equal(G.mine.need.dd, 1)
    for _, e in ipairs(G:Who(G.mine)) do equal(e.role, "") end
    noErrors(w)
end)

test("Suche zum Questen aus Discord: bis zum geplanten Ende sichtbar, Dungeon nur 30 Minuten", function()
    local w = Welt()
    local WG = w.ns.WebGroups
    local now = w.env.time()
    local snap, list = WG.Parse("#ELTERNABEND-GRUPPEN;1;" .. now .. "\n"
        .. "gruppe;q1;Westfall;" .. (now - 3600) .. ";120;Condor;0;0;2;;discord;gebiet\n"
        .. "gruppe;d1;Die Todesminen;" .. (now - 3600) .. ";120;Condor;0;0;2;;discord\n")
    for _, e in ipairs(list) do WG:Store(e, snap) end
    local active = WG:Active()
    equal(#active, 1)
    equal(active[1].id, "q1")
    equal(active[1].quest, true)
    Panel(w, "gruppen")
    noErrors(w)
end)
