-- Raid-Bericht: startet in der Raid-Instanz, endet nur von Hand; beim Verlassen ein Hinweis.
-- Vergebene Beute kommt bei allen an, damit jeder Bericht vollständig ist.

test("Raid-Bericht: Gruppe verlassen – Leitung wird gefragt, nichts endet von selbst", function()
    local w = login({ guild = "Elternabend", officer = true, rankIndex = 0, raid = true, leader = true })
    w:advance(30)
    local ns = w.ns
    ns.Web:StartSession(true)
    w:clear()
    w:fire("GROUP_LEFT")
    w:advance(3)
    seen(w, "popup", "ELTERNABEND_END_REPORT")
    check(ns.Web:IsRunning(), "Raid-Bericht wurde von selbst beendet")
    -- nicht gleich noch einmal fragen
    w:clear()
    w:fire("GROUP_LEFT")
    w:advance(3)
    notSeen(w, "popup", "ELTERNABEND_END_REPORT")
    noErrors(w)
end)

test("Raid-Bericht: normales Mitglied wird nicht gefragt", function()
    local w = login({ guild = "Elternabend", raid = true })
    w:advance(30)
    local ns = w.ns
    ns.IsTrusted = function() return false end
    ns.Web:StartSession(true)
    w:clear()
    w:fire("GROUP_LEFT")
    w:advance(3)
    notSeen(w, "popup", "ELTERNABEND_END_REPORT")
    noErrors(w)
end)

test("Raid-Bericht: Beute, die die Raidleitung vergibt, steht auch im eigenen Beute-Bericht", function()
    local w = login({ guild = "Elternabend", officer = true, rankIndex = 0, raid = true })
    w:advance(30)
    local ns = w.ns
    ns.IsTrusted = function(name) return ns.SameName(name, "Greta Glutherz") end
    ns.Web:StartSession(true)
    local link = "|cffa335ee|Hitem:278914::::::::60:::::|h[Crystalheart Skullcap]|h|r"
    w:receive(table.concat({ "AWARD", link, "Beta Lux", "", "Wunschliste", "" }, "\t"), "RAID", "Greta Glutherz")
    local h = ns.db.history[1]
    check(h ~= nil, "nicht im Beute-Bericht")
    equal(h.winner, "Beta Lux")
    equal(h.label, "Wunschliste")
    equal(h.by, "Greta Glutherz")
    equal(h.session, ns.db.session.id)
    -- doppelt ankommen: nur einmal drin
    w:receive(table.concat({ "AWARD", link, "Beta Lux", "", "Wunschliste", "" }, "\t"), "RAID", "Greta Glutherz")
    equal(#ns.db.history, 1)
    -- älteres Addon (nur Link und Gewinner)
    w:receive(table.concat({ "AWARD", link:gsub("278914", "278942"), "Taomin" }, "\t"), "RAID", "Greta Glutherz")
    equal(ns.db.history[1].label, "direkt")
    noErrors(w)
end)
