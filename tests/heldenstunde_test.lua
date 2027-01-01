-- Heldenstunde im Reiter „Gruppen“: kommt mit den Discord-Suchen über die Abgleich-App

local function Zeilen(now, stand)
    local g = stand == "gruppen"
    return "held;20261223;" .. now + 1800 .. ";180;58;" .. (stand or "offen") .. ";Strat untot 2, BRD 1\n"
        .. (g and "heldg;20261223;1;Stratholme – untote Seite;2 DD\nheldg;20261223;2;Dungeon frei wählbar;\n" or "")
        .. "heldp;20261223;Beta Lux;Paladin;tank;heal;" .. (g and 1 or 0) .. ";" .. (g and "tank" or "") .. ";z\n"
        .. "heldp;20261223;Cora Funkel;Priester;heal;;" .. (g and 2 or 0) .. ";" .. (g and "heal" or "") .. ";z\n"
        .. "heldp;20261223;Anna Sturmwind;Magier;dd;;" .. (g and 1 or 0) .. ";" .. (g and "dd" or "") .. ";z\n"
        .. "heldp;20261223;Dora Zweifel;Krieger;dd;;0;;v\n"
end

local function Welt(stand, app)
    local w = world({ guild = "Elternabend", roster = { { name = "Anna Sturmwind", online = true }, { name = "Beta Lux", online = true } } })
    if app ~= false then
        local now = w.env.time()
        w.env.ElternabendAbgleich = { v = 1, gruppen = "#ELTERNABEND-GRUPPEN;1;" .. now .. "\n"
            .. "gruppe;ab12;Die Todesminen;" .. (now + 3600) .. ";60;Condor;0;1;2;gemütlich;discord\n" .. Zeilen(now, stand) }
    end
    w:fire("ADDON_LOADED", "Elternabend")
    w:fire("PLAYER_LOGIN")
    w:fire("PLAYER_ENTERING_WORLD", true, false)
    w:fire("GUILD_ROSTER_UPDATE")
    w:advance(40)
    return w
end

local function Rechts(w)
    local p = w.ns.UI.panels.gruppen
    local out = { p.whoTitle:GetText() or "", p.whoSub:GetText() or "" }
    for _, r in ipairs(p.whoRows) do out[#out + 1] = r:GetText() or "" end
    return table.concat(out, "\n")
end

test("Heldenstunde: steht oben in der Liste, rechts die Anmeldungen", function()
    local w = Welt()
    local ns = w.ns
    equal(#ns.WebGroups:Active(), 1, "Discord-Suchen unverändert")
    local e = ns.WebGroups:Heroes()[1]
    equal(e.level, 58)
    local n, me = ns.WebGroups.HeroCount(e)
    equal(n, 3)
    ns.UI:Show("gruppen")
    local p = ns.UI.panels.gruppen
    equal(p.hero, "20261223", "ohne Gesuch der Gilde ist sie vorausgewählt")
    local text = Rechts(w)
    for _, s in ipairs({ "Heldenstunde", "3 dabei", "Beta Lux", "auch Heiler", "Vielleicht: Dora Zweifel", "Strat untot 2" }) do
        check(text:find(s, 1, true), s .. " fehlt: " .. text)
    end
    check(p.heroSite:IsShown(), "Link zur Heldenstunde fehlt")
    check(not p.joinButtons.tank:IsEnabled(), "Melden geht nur im Discord")
    w:call(p.list.onEnter, w.env.UIParent, e)
    -- eine Suche der Gilde anklicken und zurück
    w:call(p.list.onClick, nil, e, "LeftButton")
    equal(p.hero, "20261223")
    noErrors(w)
end)

test("Heldenstunde: stehen die Gruppen, kommt die eigene zuerst", function()
    local w = Welt("gruppen")
    local ns = w.ns
    ns.db.myChars[ns.NameKey("Anna Sturmwind")] = ns.db.myChars[ns.NameKey("Anna Sturmwind")] or { name = "Anna Sturmwind", level = 60 }
    ns:Fire("MEMBERS_UPDATE")
    ns.UI:Show("gruppen")
    local text = Rechts(w)
    local a, b = text:find("Deine Gruppe: Stratholme", 1, true), text:find("Gruppe 2: Dungeon frei", 1, true)
    check(a and b and a < b, text)
    check(text:find("Fehlt noch: 2 DD", 1, true), text)
    noErrors(w)
end)

test("Heldenstunde: abgesagt, vorbei und alter Stand", function()
    local w = Welt("abgesagt")
    w.ns.UI:Show("gruppen")
    check(Rechts(w):find("fällt aus", 1, true), Rechts(w))
    w.now = w.now + 1800 + 180 * 60 + 1
    equal(#w.ns.WebGroups:Heroes(), 0)
    w:call(w.ns.UI.panels.gruppen.Refresh, w.ns.UI.panels.gruppen)
    check(not w.ns.UI.panels.gruppen.heroSite:IsShown(), "Link bleibt stehen")
    noErrors(w)
end)

test("Heldenstunde: wird an die Gilde weitergegeben, auch in mehreren Stücken; ein neuer leerer Stand räumt auf", function()
    local w = Welt("gruppen")
    local stuecke = {}
    for _, e in ipairs(w.log) do
        -- Aufgezeichnet wird mit Leerzeichen statt Tabulatoren: Kennung, Anzahl, Nummer, Inhalt
        local id, total, nr, rest = e.text:match("^GUILD HELD (%d+) (%d+) (%d+) (.*)$")
        if e.kind == "comm" and id then stuecke[#stuecke + 1] = table.concat({ "HELD", id, total, nr, rest }, "\t") end
    end
    check(#stuecke >= 2, "erwartet mehrere Stücke: " .. #stuecke)
    local w2 = Welt(nil, false)
    equal(#w2.ns.WebGroups:Heroes(), 0)
    for _, m in ipairs(stuecke) do w2:receive(m, "GUILD", "Beta Lux") end
    local e = w2.ns.WebGroups:Heroes()[1]
    check(e, "nicht angekommen")
    equal(#e.people, 4)
    equal(e.groups[1].what, "Stratholme – untote Seite")
    equal(e.groups[1].people[1].name, "Beta Lux")
    -- Fremde zählen nicht, ein neuerer leerer Stand schon
    local now = w2.env.time() + 60
    w2:receive(table.concat({ "HELD", "1", "1", "1", now .. "~" }, "\t"), "GUILD", "Fremder Gast")
    equal(#w2.ns.WebGroups:Heroes(), 1)
    w2:receive(table.concat({ "HELD", "2", "1", "1", now .. "~" }, "\t"), "GUILD", "Beta Lux")
    equal(#w2.ns.WebGroups:Heroes(), 0)
    noErrors(w)
    noErrors(w2)
end)

-- Heldenstunde mit langen Listen: viele Wünsche, mehrere „Vielleicht“
local function Lang(people)
    local w = Welt()
    local e = w.ns.WebGroups:Heroes()[1]
    e.wishes = "Strat untot 3, Strat lebendig 3, UBRS 3, Scholo 2, BRD 1"
    e.people = {}
    for i = 1, people do e.people[i] = { name = "Anna Nummer" .. string.char(64 + i), class = "Magier", role = "dd", also = "", group = 0 } end
    for _, n in ipairs({ "Dora Zweifel", "Emil Vielleicht" }) do
        e.people[#e.people + 1] = { name = n, class = "Krieger", role = "dd", also = "", group = 0, maybe = true }
    end
    w.ns.UI:Show("gruppen")
    noErrors(w)
    return Rechts(w)
end

test("Heldenstunde: Wünsche und Vielleicht stehen untereinander", function()
    local text = Lang(6)
    for _, s in ipairs({ "Strat untot 3", "Strat lebendig 3", "UBRS 3", "Scholo 2", "BRD 1", "Dora Zweifel", "Emil Vielleicht" }) do
        local n = 0
        for line in text:gmatch("[^\n]+") do if line:find(s, 1, true) then n = n + 1; check(not line:find(",", 1, true), line) end end
        equal(n, 1, s)
    end
end)

test("Heldenstunde: bei wenig Platz werden die Wünsche umgebrochen, keiner fehlt", function()
    local text = Lang(12)
    for _, s in ipairs({ "Strat untot 3", "Strat lebendig 3", "UBRS 3", "Scholo 2", "BRD 1", "Dora Zweifel", "Emil Vielleicht", "NummerL" }) do
        check(text:find(s, 1, true), s .. " fehlt: " .. text)
    end
    for line in text:gmatch("[^\n]+") do
        local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        check(#plain <= 50, "zu lang: " .. plain)
    end
end)
