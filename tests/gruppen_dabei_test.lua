-- Reiter „Gruppen“: Unterreiter „Offene Gruppen“ / „Eigene Gruppe“ und „Wer ist dabei?“

local function Welt()
    local w = login({ guild = "Elternabend", roster = {
        { name = "Greta Glutherz", online = true, class = "PRIEST" },
        { name = "Beta Lux", online = true, class = "PALADIN" },
        { name = "Torben Eisenbart", online = true, class = "WARRIOR" },
    } })
    w:advance(40)
    return w
end

test("Gruppen: Hauptreiter öffnet „Offene Gruppen“, Unterreiter „Eigene Gruppe“ zeigt das Formular", function()
    local w = Welt()
    w.ns.UI:Show("gruppen")
    local UI = w.ns.UI
    check(UI.panels.gruppen:IsShown(), "Offene Gruppen nicht offen")
    check(UI.subnav:IsShown(), "keine Unterleiste")
    check(UI.subTabs.gruppen:IsShown() and UI.subTabs.gruppe:IsShown(), "Unterreiter fehlen")
    check(not UI.subTabs.raid:IsShown(), "Raid-Unterreiter sichtbar")
    UI:Show("gruppe")
    check(UI.panels.gruppe:IsShown() and not UI.panels.gruppen:IsShown(), "Eigene Gruppe nicht offen")
    check(UI.panels.gruppen.post:IsVisible() or UI.panels.gruppen.post:IsShown(), "Knopf „Gruppe suchen“ fehlt")
    -- Raid zeigt wieder seine Unterreiter
    UI:Show("raid")
    check(UI.subTabs.raid:IsShown() and not UI.subTabs.gruppe:IsShown(), "Unterreiter nicht umgeschaltet")
    noErrors(w)
end)

test("Wer ist dabei: Suchender schickt Meldungen, andere sehen sie mit Rolle", function()
    local w = Welt()
    local G = w.ns.Groups
    G:Post("Halle der Thanen", { tank = 1, heal = 1, dd = 3 }, "", "heal")
    w:advance(3)
    local id = G.mine.id
    w:receive(table.concat({ "LFGJOIN", id, "dd", "PRIEST", "" }, "\t"), "WHISPER", "Greta Glutherz")
    w:receive(table.concat({ "LFGJOIN", id, "tank", "PALADIN", "Beta Eisenfuss" }, "\t"), "WHISPER", "Beta Lux")
    local who = G:Who(G.mine)
    equal(#who, 3)
    -- der Suchende selbst steht vorn, mit seiner Rolle
    equal(who[1].state, "leitet")
    equal(who[1].role, "heal")
    w:clear()
    w:advance(4)
    seen(w, "comm", "LFGWHO")
    seen(w, "comm", "heal,[^,]+,PALADIN,leitet")
    -- Rolle während der Suche ändern
    G:SetMyRole("tank")
    equal(G:Who(G.mine)[1].role, "tank")
    -- Meldung „Eigene Gruppe“: rote Plakette
    equal(G:NewApplicants(), 2)
    noErrors(w)

    -- Ein anderer bekommt Gesuch und „Wer ist dabei?“
    local w2 = Welt()
    local now = 0
    w2:receive(table.concat({ "LFG", "4711", "Halle der Thanen", 1, 1, 3, "", now, "" }, "\t"), "GUILD", "Torben Eisenbart")
    local data = "4711\ndd,Greta Glutherz,PRIEST,gemeldet\ntank,Beta Eisenfuss,PALADIN,umloggen"
    w2:receive(table.concat({ "LFGWHO", "9", 1, 1, data }, "\t"), "GUILD", "Torben Eisenbart")
    local g = w2.ns.Groups.list["4711"]
    equal(#g.who, 2)
    equal(g.who[2].name, "Beta Eisenfuss")
    -- nur vom Suchenden selbst
    w2:receive(table.concat({ "LFGWHO", "10", 1, 1, "4711\ndd,Fremd,MAGE,gemeldet" }, "\t"), "GUILD", "Beta Lux")
    equal(#w2.ns.Groups.list["4711"].who, 2)
    -- neues LFG (z. B. weniger gesucht) behält die Liste
    w2:receive(table.concat({ "LFG", "4711", "Halle der Thanen", 1, 1, 2, "", 30, "" }, "\t"), "GUILD", "Torben Eisenbart")
    equal(#w2.ns.Groups.list["4711"].who, 2)
    -- angezeigt rechts unter „Wer ist dabei?“, Tank zuerst
    w2.ns.UI:Show("gruppen")
    local p = w2.ns.UI.panels.gruppen
    p.selected = "4711"
    w2:call(p.Refresh, p)
    check(p.whoTitle:GetText() == "Halle der Thanen", p.whoTitle:GetText())
    check(p.whoRows[1]:GetText():find("Tank", 1, true) and p.whoRows[1]:GetText():find("Beta Eisenfuss", 1, true), p.whoRows[1]:GetText())
    check(p.whoRows[2]:GetText():find("Greta Glutherz", 1, true) and p.whoRows[2]:GetText():find("gemeldet", 1, true), p.whoRows[2]:GetText())
    noErrors(w2)
end)

test("Wer ist dabei: ohne Angaben ein Hinweis, Absagen fallen raus", function()
    local w = Welt()
    w:receive(table.concat({ "LFG", "55", "Todesminen", 1, 0, 0, "", 0, "" }, "\t"), "GUILD", "Torben Eisenbart")
    w.ns.UI:Show("gruppen")
    local p = w.ns.UI.panels.gruppen
    p.selected = "55"
    w:call(p.Refresh, p)
    check(p.whoRows[1]:GetText():find("Noch keine Angaben", 1, true), p.whoRows[1]:GetText())
    local G = w.ns.Groups
    G:Post("Gnomeregan", { tank = 1, heal = 0, dd = 1 }, "")
    w:receive(table.concat({ "LFGJOIN", G.mine.id, "dd", "PRIEST", "" }, "\t"), "WHISPER", "Greta Glutherz")
    G:Decline(G.applicants[w.ns.NameKey("Greta Glutherz")])
    equal(#G:Who(G.mine), 1) -- nur noch der Suchende selbst
    -- eigenes Gesuch anklicken: Suchender oben, darunter der Hinweis
    p.selected = G.mine.id
    w:call(p.Refresh, p)
    check(p.whoRows[1]:GetText():find("sucht die Gruppe", 1, true), p.whoRows[1]:GetText())
    check(p.whoRows[2]:GetText():find("Noch niemand gemeldet", 1, true), p.whoRows[2]:GetText())
    noErrors(w)
end)

test("Eigene Gruppe: Knopf „Ich gehe mit als“ wechselt Tank, Heiler, DD und zurück", function()
    local w = Welt()
    w.ns.UI:Show("gruppe")
    local p = w.ns.UI.panels.gruppen
    check(p.myRole:GetText():find("wählen", 1, true), p.myRole:GetText())
    p.myRole:Click()
    equal(w.ns.db.groups.myRole, "tank")
    p.myRole:Click()
    p.myRole:Click()
    equal(w.ns.db.groups.myRole, "dd")
    check(p.myRole:GetText():find("DD", 1, true), p.myRole:GetText())
    p.myRole:Click()
    equal(w.ns.db.groups.myRole, nil)
    noErrors(w)
end)

test("Eigene Gruppe: der eigene Platz wird nicht mitgesucht", function()
    local w = Welt()
    w.ns.UI:Show("gruppe")
    local p = w.ns.UI.panels.gruppen
    local function need() return p.need.tank .. "/" .. p.need.heal .. "/" .. p.need.dd end
    equal(need(), "1/1/3", "ohne eigene Rolle: volle Gruppe")
    p.myRole:Click()                 -- Tank
    equal(need(), "0/1/3")
    p.myRole:Click()                 -- Heiler
    equal(need(), "1/0/3")
    p.myRole:Click()                 -- DD
    equal(need(), "1/1/2")
    check(p.needButtons.dd:GetText():find("2", 1, true), p.needButtons.dd:GetText())
    p.myRole:Click()                 -- keine
    equal(need(), "1/1/3")
    p.myRole:Click(); p.myRole:Click(); p.myRole:Click()   -- wieder DD, bleibt gespeichert
    noErrors(w)
    w = login({ guild = "Elternabend", db = w.env.ElternabendDB })
    w.ns.UI:Show("gruppe")
    p = w.ns.UI.panels.gruppen
    equal(need(), "1/1/2", "nach /reload mit gespeicherter Rolle DD")
    noErrors(w)
end)

-- Viele Heiler und Tanks online: Zeilen unter „Wer ist dabei?“ für ein Gesuch von Torben Eisenbart
local function OnlineZeilen(heals, tanks)
    local roster = { { name = "Torben Eisenbart", online = true, class = "WARRIOR" } }
    for i = 1, heals do roster[#roster + 1] = { name = "Heila Nummer" .. string.char(64 + i), online = true, classFile = "PRIEST" } end
    for i = 1, tanks do roster[#roster + 1] = { name = "Tanka Nummer" .. string.char(64 + i), online = true, classFile = "WARRIOR" } end
    local w = login({ guild = "Elternabend", roster = roster })
    w:advance(40)
    for i = 2, #roster do
        local name = roster[i].name
        local code = name:find("Heila", 1, true) and "h" or "t"
        w:receive("PRF\t" .. table.concat({ name, w.env.time(), "", 0, "", 0, "", 0, w.ns.NameKey(name) .. "=" .. code }, "^"), "GUILD", name)
    end
    w:receive(table.concat({ "LFG", "77", "Stratholme", 1, 1, 2, "", 0, "" }, "\t"), "GUILD", "Torben Eisenbart")
    w:receive(table.concat({ "LFGWHO", "9", 1, 1, "77\ndd,Torben Eisenbart,WARRIOR,leitet\ndd,Coshira Stargazer,HUNTER,dabei" }, "\t"), "GUILD", "Torben Eisenbart")
    w.ns.UI:Show("gruppen")
    local p = w.ns.UI.panels.gruppen
    p.selected = "77"
    w:call(p.Refresh, p)
    noErrors(w)
    local out = {}
    for _, r in ipairs(p.whoRows) do out[#out + 1] = r:GetText() or "" end
    return out, table.concat(out, "\n")
end

local function Zahl(text, what) local _, n = text:gsub(what, "") return n end

test("Wer ist dabei: wer online auch heilt, steht untereinander und vollständig", function()
    local rows, all = OnlineZeilen(7, 2)
    equal(Zahl(all, "Heila Nummer"), 7)
    equal(Zahl(all, "Tanka Nummer"), 2)
    for _, r in ipairs(rows) do check(Zahl(r, "Nummer") <= 1, "mehrere Namen in einer Zeile: " .. r) end
    check(not all:find("weitere", 1, true), all)
end)

test("Wer ist dabei: bei sehr vielen zwei Namen pro Zeile, der Rest wird gezählt", function()
    local _, all = OnlineZeilen(14, 6)
    equal(Zahl(all, "Heila Nummer"), 14)
    equal(Zahl(all, "Tanka Nummer"), 6)
    check(not all:find("weitere", 1, true), all)
    _, all = OnlineZeilen(24, 24)
    for _, art in ipairs({ { "Heila Nummer", "heilen" }, { "Tanka Nummer", "tanken" } }) do
        check(all:find("Online und " .. art[2], 1, true), art[2] .. " fehlt")
        local shown = Zahl(all, art[1])
        check(shown > 0 and all:find("und " .. (24 - shown) .. " weitere", 1, true), art[1] .. ": " .. shown .. "\n" .. all)
    end
end)

test("Offene Gruppen: lange Texte brechen um, die Zeile der Liste wird höher", function()
    local w = Welt()
    local notiz = "Wir machen erst die Quests und danach noch einmal alles für die Schlüssel, bitte Zeit mitbringen"
    w:receive(table.concat({ "LFG", "55", "Stratholme", 1, 1, 3, notiz, 0, "" }, "\t"), "GUILD", "Torben Eisenbart")
    w.ns.UI:Show("gruppen")
    local p = w.ns.UI.panels.gruppen
    local heights = {}
    local row = p.list.rows[1]
    row.SetHeight = function(_, h) heights[#heights + 1] = h end
    p.selected = "55"
    w:call(p.Refresh, p)
    check(row.cols.what:GetText():find("Zeit mitbringen", 1, true), row.cols.what:GetText())
    check(heights[#heights] > 22, "Zeile nicht höher: " .. tostring(heights[#heights]))
    check(p.whoRows[1]:GetText():find("nächsten Stand des Suchenden", 1, true), p.whoRows[1]:GetText())
    check(p.whoRows[1]:GetStringHeight() > 11, "Hinweis bricht nicht um")
    noErrors(w)
end)

test("Wer ist dabei: Stufe hinter dem Namen, wer zum Dungeon passt zuerst und grün", function()
    local roster = { { name = "Torben Eisenbart", online = true, class = "WARRIOR" } }
    for _, m in ipairs({ { "Heila Hoch", 60 }, { "Heila Knapp", 23 }, { "Heila Passend", 15 }, { "Heila Grenze", 20 } }) do
        roster[#roster + 1] = { name = m[1], level = m[2], online = true, classFile = "PRIEST" }
    end
    local w = login({ guild = "Elternabend", roster = roster })
    w:advance(40)
    for i = 2, #roster do
        local name = roster[i].name
        w:receive("PRF\t" .. table.concat({ name, w.env.time(), "", 0, "", 0, "", 0, w.ns.NameKey(name) .. "=h" }, "^"), "GUILD", name)
    end
    local function Zeilen(id, what)
        w:receive(table.concat({ "LFG", id, what, 0, 1, 2, "", 0, "" }, "\t"), "GUILD", "Torben Eisenbart")
        w:receive(table.concat({ "LFGWHO", id, 1, 1, id .. "\ntank,Torben Eisenbart,WARRIOR,leitet\ndd,Coshira Stargazer,HUNTER,dabei" }, "\t"), "GUILD", "Torben Eisenbart")
        w.ns.UI:Show("gruppen")
        local p = w.ns.UI.panels.gruppen
        p.selected = id
        w:call(p.Refresh, p)
        local out = {}
        for i = 4, 7 do out[#out + 1] = p.whoRows[i]:GetText() end
        return out
    end
    -- Halle der Thanen: 13–20
    local z = Zeilen("81", "Halle der Thanen")
    local all = table.concat(z, "\n")
    check((z[1] .. z[2]):find("Heila Passend", 1, true) and (z[1] .. z[2]):find("Heila Grenze", 1, true), all)
    check(z[3]:find("Heila Knapp", 1, true) and z[4]:find("Heila Hoch", 1, true), all)
    local green = w.ns.Theme and w.ns.Theme.hex.green
    for i = 1, 4 do
        equal(z[i]:find("passt", 1, true) ~= nil, i <= 2, z[i])
        check(z[i]:find("Stufe %d%d"), z[i])
        if green then equal(z[i]:find("|c" .. green .. "Stufe", 1, true) ~= nil, i <= 2, z[i]) end
    end
    -- freies Ziel ohne Stufenbereich: nur die Stufe
    all = table.concat(Zeilen("82", "Hogger"), "\n")
    check(all:find("Stufe 60", 1, true) and not all:find("passt", 1, true), all)
    noErrors(w)
end)
