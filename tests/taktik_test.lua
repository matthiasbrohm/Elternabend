-- Taktikbilder: Jedes Bild in Taktik.lua liegt als passende TGA im Ordner Taktik/

local function TgaKopf(pfad)
    local f = io.open(pfad, "rb")
    if not f then return nil end
    local b = f:read(18)
    f:close()
    return { typ = b:byte(3), w = b:byte(13) + b:byte(14) * 256, h = b:byte(15) + b:byte(16) * 256, bpp = b:byte(17) }
end

local function Zweierpotenz(n) return n > 0 and math.floor(2 ^ math.floor(math.log(n) / math.log(2) + 0.5)) == n end

test("Taktik: Barrow-Deeps-Bilder vorhanden und passend zu Taktik.lua", function()
    local w = login({ guild = "Elternabend" })
    local all = w.ns.Tactics:All()
    check(#all >= 21, "zu wenige Taktikbilder")
    local ids = {}
    for _, t in ipairs(all) do
        check(not ids[t.id], "doppelte ID " .. t.id)
        ids[t.id] = true
        local kopf = TgaKopf(require("wow").root .. "/" .. t.file:gsub("\\", "/") .. ".tga")
        check(kopf, "Datei fehlt: " .. t.file)
        equal(kopf.typ, 2, t.id .. " unkomprimiert")
        equal(kopf.w, t.texWidth, t.id .. " Breite")
        equal(kopf.h, t.texHeight, t.id .. " Höhe")
        check(Zweierpotenz(t.texWidth) and Zweierpotenz(t.texHeight), t.id .. ": keine Zweierpotenz")
        check(t.width <= t.texWidth and t.height <= t.texHeight, t.id .. ": Bild größer als Textur")
    end
    check(w.ns.Tactics:Get("barrow-chillhowl"), "Chillhowl fehlt")
    noErrors(w)
end)

test("Taktik: „Dem Raid zeigen“ schickt nur die ID, Großansicht öffnet sich", function()
    local w = login({ guild = "Elternabend", officer = true, rankIndex = 0, raid = true, leader = true })
    w.ns.IsTrusted = function() return true end
    w:clear()
    w.ns.Tactics:ShowToRaid(w.ns.Tactics:Get("barrow-amethrax"))
    seen(w, "print", "Amethrax")
    w:advance(5)
    seen(w, "comm", "TAKTIK")
    w.ns.UI:ShowTactic(w.ns.Tactics:Get("barrow-well"), "Beta Lux")
    noErrors(w)
end)

test("Taktik: Link zur ausführlichen Taktik auf der Webseite", function()
    local w = login({ guild = "Elternabend" })
    for _, t in ipairs(w.ns.Tactics:All()) do
        check(t.web and t.web:match("^raidinfo%.php%?r=%a+#[a-z0-9%-]+$"), t.id .. ": web fehlt oder falsch")
    end
    w.ns.UI:Show("taktik")
    local p = w.ns.UI.panels.taktik
    p.selected = "barrow-chillhowl"
    w:call(p.Refresh, p)
    equal(p.webLink:GetText(), "https://www.gilde-elternabend.de/raidinfo.php?r=barrow#chillhowl")
    check(p.webLink:IsShown(), "Link nicht sichtbar")
    noErrors(w)
end)

test("Taktik: deutsche Bossnamen, englischer Name klein darüber", function()
    local w = login({ guild = "Elternabend" })
    local t = w.ns.Tactics:Get("hyjal-ancient")
    equal(t.boss, "Urtum des Verfalls")
    w.ns.UI:ShowTactic(t)
    local v = w.ns.UI.tacticViewer
    equal(v.title:GetText(), "Urtum des Verfalls")
    check(v.kicker:GetText():find("ANCIENT OF DECAY", 1, true), "englischer Name fehlt")
    w.ns.UI:ShowTactic(w.ns.Tactics:Get("hyjal-bandalar"))
    equal(v.kicker:GetText(), "HYJALGIPFEL")
    noErrors(w)
end)
