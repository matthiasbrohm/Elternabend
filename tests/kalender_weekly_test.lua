-- Heldenstunde und Weekly im Kalender: kommen mit den Discord-Suchen über die Abgleich-App

local function Welt(app, weg)
    local w = world({ guild = "Elternabend", roster = { { name = "Anna Sturmwind", online = true }, { name = "Beta Lux", online = true } } })
    w.clock0 = os.time({ year = 2026, month = 12, day = 25, hour = 12 }) - math.floor(w.now)
    if app ~= false then
        local mi = os.time({ year = 2026, month = 12, day = 23, hour = 5 })
        local fr = os.time({ year = 2026, month = 12, day = 25, hour = 21 })
        w.env.ElternabendAbgleich = { v = 1, gruppen = "#ELTERNABEND-GRUPPEN;1;" .. w.env.time() .. "\n"
            .. "held;20261225;" .. fr .. ";180;58;offen;Scholo 1\nheldp;20261225;Anna Sturmwind;Magier;dd;;0;;z\n"
            .. "heldk;180;58;" .. fr .. "," .. (fr + 2 * 86400) .. "," .. (fr + 3 * 86400) .. ";" .. (fr + 2 * 86400) .. "\n"
            .. (weg and "" or ("weekly;20261223;" .. mi .. ";" .. (mi + 7 * 86400) .. ";Seuchenaufzeichnungen;"
                .. "Scholomance: Dunkelmeister Gandling – Aufzeichnungen des Direktors;Stratholme lebendig: Dathrohan – Korrespondenz;"
                .. "Stratholme untot: Baron Rivendare – Protokolle;" .. ("Tipp mit Umlauten äöü. "):rep(8) .. "\n")) }
    end
    w:fire("ADDON_LOADED", "Elternabend")
    w:fire("PLAYER_LOGIN")
    w:fire("PLAYER_ENTERING_WORLD", true, false)
    w:fire("GUILD_ROSTER_UPDATE")
    w:advance(40)
    return w
end

local function Tag(w, d)
    local out = {}
    for _, e in ipairs(w.ns.Calendar:Month(2026, 12)[d] or {}) do out[#out + 1] = e.kind .. (e.quiet and "-" or "") end
    return table.concat(out, " ")
end

test("Kalender: Weekly steht von Mittwoch bis Dienstag, im Kästchen nur Anfang, Ende und heute", function()
    local w = Welt()
    equal(Tag(w, 22), "")
    equal(Tag(w, 23), "weekly")
    equal(Tag(w, 24), "weekly-")
    equal(Tag(w, 25), "held weekly")
    equal(Tag(w, 26), "weekly-")
    equal(Tag(w, 28), "held weekly-")
    equal(Tag(w, 29), "weekly")
    equal(Tag(w, 30), "")
    noErrors(w)
end)

test("Kalender: Tagesansicht mit Heldenstunde, Weekly, Absage und Filter", function()
    local w = Welt()
    local ns = w.ns
    ns.UI:Show("kalender")
    local p = ns.UI.panels.kalender
    local function Text(d) p.year, p.month, p.day = 2026, 12, d; w:call(p.Refresh, p) return p.detail:GetText() end
    local t = Text(25)
    for _, s in ipairs({ "Heldenstunde", "21:00 – 00:00 Uhr", "1 dabei", "Gefragt: Seuchenaufzeichnungen", "Dunkelmeister Gandling", "Pix Xizzix", "30.12. 05:00 Uhr" }) do
        check(t:find(s, 1, true), s .. " fehlt: " .. t)
    end
    check(Text(27):find("fällt aus", 1, true))
    check(Text(29):find("Letzter Tag", 1, true))
    ns.db.calendar.show.weekly = false
    check(not Text(25):find("Pix Xizzix", 1, true), "Filter greift nicht")
    local running = ns.Calendar:Summary()
    check(table.concat(running, " "):find("Weekly Seuchenaufzeichnungen bis 30.12.", 1, true))
    noErrors(w)
end)

test("Kalender: Weekly wird weitergegeben, bleibt nach dem Neustart und verschwindet, wenn die Webseite sie nicht mehr hat", function()
    local w = Welt()
    local stuecke = {}
    for _, e in ipairs(w.log) do
        local id, total, nr, rest = e.text:match("^GUILD HELD (%d+) (%d+) (%d+) (.*)$")
        if e.kind == "comm" and id then stuecke[#stuecke + 1] = table.concat({ "HELD", id, total, nr, rest }, "\t") end
    end
    local w2 = Welt(false)
    equal(w2.ns.Calendar:Weekly(), nil)
    for _, m in ipairs(stuecke) do w2:receive(m, "GUILD", "Beta Lux") end
    equal(w2.ns.Calendar:Weekly().name, "Seuchenaufzeichnungen")
    equal(#w2.ns.Calendar:Weekly().goals, 3)
    equal(Tag(w2, 25), "held weekly")
    -- nächste Woche: läuft nicht mehr, steht aber noch im Monat
    w2.now = w2.now + 6 * 86400
    equal(w2.ns.Calendar:Weekly(), nil)
    equal(Tag(w2, 23), "weekly")
    w2:receive(table.concat({ "HELD", "7", "1", "1", w2.env.time() .. "~" }, "\t"), "GUILD", "Beta Lux")
    equal(Tag(w2, 23), "weekly", "Vergangenes bleibt stehen")
    equal(Tag(w2, 25), "held weekly-")
    -- neuer Stand ohne Weekly, solange sie noch läuft: weg
    local w3 = Welt()
    w3:receive(table.concat({ "HELD", "8", "1", "1", (w3.env.time() + 60) .. "~" }, "\t"), "GUILD", "Beta Lux")
    equal(w3.ns.Calendar:Weekly(), nil)
    noErrors(w2)
    noErrors(w3)
end)
