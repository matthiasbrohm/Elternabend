-- Mitgliederübersicht: Sortieren per Klick auf die Spaltenüberschrift, Twinks bleiben unter ihrem Main

local function Welt()
    local roster = {
        { name = "Anna Sturmwind", online = true, level = 20, rank = "Offizier", rankIndex = 1, zone = "Westfall", class = "Magier" },
        { name = "Beta Lux", online = false, level = 30, rank = "Mitglied", rankIndex = 3, class = "Priester" },
        { name = "Cora Zwei", online = true, level = 60, rank = "Gildenmeister", rankIndex = 0, zone = "Ironforge", class = "Krieger" },
        { name = "Dora Twink", online = false, level = 50, rank = "Twink", rankIndex = 4, class = "Jäger" },
    }
    local w = login({ guild = "Elternabend", officer = true, roster = roster })
    w:advance(70)
    w:fire("GUILD_ROSTER_UPDATE")
    w:advance(10)
    w:receive("LNK\tDora Twink^Anna Sturmwind^" .. (w.env.time() + 5) .. "^Dora Twink^s", "GUILD", "Dora Twink")
    w:advance(6)
    return w, w.ns.UI.panels.mitglieder
end

local function Reihe(p)
    local out = {}
    for _, row in ipairs(p.list.rows) do
        if row:IsShown() and row.data then table.insert(out, (row.data.display:match("^(%S+)"))) end
    end
    return table.concat(out, ",")
end

test("Mitglieder sortieren: Standard nach Name, Twinks unter dem Main", function()
    local w, p = Welt()
    p:Refresh()
    equal(Reihe(p), "Anna,Dora,Beta,Cora")
    noErrors(w)
end)

test("Mitglieder sortieren: Stufe absteigend, nochmal klicken dreht um, gemerkt", function()
    local w, p = Welt()
    p:SortBy("level")
    equal(Reihe(p), "Cora,Beta,Anna,Dora")
    equal(w.ns.db.memberSort.key, "level")
    p:SortBy("level")
    equal(Reihe(p), "Anna,Dora,Beta,Cora")
    noErrors(w)
end)

test("Mitglieder sortieren: Rang nach Gildenrang, Status online zuerst", function()
    local w, p = Welt()
    p:SortBy("rank")
    equal(Reihe(p), "Cora,Anna,Dora,Beta")
    p:SortBy("status")
    -- Anna und Cora online (nach Name), Beta offline
    equal(Reihe(p), "Anna,Dora,Cora,Beta")
    p:SortBy("zone")
    -- leere Zone steht hinten
    equal(Reihe(p), "Cora,Anna,Dora,Beta")
    p:SortBy("name")
    p:SortBy("name")
    equal(Reihe(p), "Cora,Beta,Anna,Dora")
    noErrors(w)
end)

test("Mitglieder sortieren: nach Klasse", function()
    local w, p = Welt()
    p:SortBy("class")
    equal(Reihe(p), "Cora,Anna,Dora,Beta") -- Krieger < Magier < Priester
    noErrors(w)
end)
