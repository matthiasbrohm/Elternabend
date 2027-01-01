-- Taktikbilder: Jedes Bild in Taktik.lua liegt als passende TGA im Ordner Taktik/

local function TgaKopf(pfad)
    local f = io.open(pfad, "rb")
    if not f then return nil end
    local b = f:read(18)
    f:close()
    return { typ = b:byte(3), w = b:byte(13) + b:byte(14) * 256, h = b:byte(15) + b:byte(16) * 256, bpp = b:byte(17) }
end

local function Zweierpotenz(n) return n > 0 and math.floor(2 ^ math.floor(math.log(n) / math.log(2) + 0.5)) == n end

test("Taktik: Bilder und Raidkarten vorhanden und passend zu Taktik.lua", function()
    local w = login({ guild = "Elternabend" })
    local all = w.ns.Tactics:All()
    check(#all >= 28, "zu wenige Taktikbilder")
    local ids = {}
    for _, t in ipairs(all) do
        check(not ids[t.id], "doppelte ID " .. t.id)
        ids[t.id] = true
        local kopf = TgaKopf(require("wow").root .. "/" .. t.file:gsub("\\", "/") .. ".tga")
        check(kopf, "Datei fehlt: " .. t.file)
        check(kopf.typ == 2 or kopf.typ == 10, t.id .. ": weder unkomprimiert noch RLE")
        equal(kopf.bpp, 32, t.id .. " Farbtiefe")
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
    equal(v.title:GetText(), "2. Urtum des Verfalls")
    check(v.kicker:GetText():find("ANCIENT OF DECAY", 1, true), "englischer Name fehlt")
    w.ns.UI:ShowTactic(w.ns.Tactics:Get("hyjal-bandalar"))
    equal(v.kicker:GetText(), "HYJALGIPFEL")
    noErrors(w)
end)

test("Taktik: je Raid erst die Karte, dann die Bosse mit fortlaufender Nummer", function()
    local w = login({ guild = "Elternabend" })
    local T = w.ns.Tactics
    local raid, nr
    local zahl = {}
    for _, t in ipairs(T:All()) do
        if t.raid ~= raid then
            check(t.isMap, t.raid .. ": die Karte steht nicht vorn")
            check(not zahl[t.raid], t.raid .. " steht nicht zusammen")
            raid, nr = t.raid, 0
            zahl[raid] = 0
        else
            check(not t.isMap, t.raid .. ": zweite Karte")
            zahl[raid] = zahl[raid] + 1
            if t.nr then nr = nr + 1; equal(t.nr, nr, t.id .. " Nummer") end
        end
        check(not T:IsDungeon(t), t.id .. " gilt als Dungeon")
    end
    equal(zahl["Tiefengrabhügel"], 9)
    equal(zahl["Hyjalgipfel"], 13)
    equal(zahl["Onyxias Hort"], 3)
    w.ns.UI:Show("taktik")
    equal(w.ns.UI.panels.taktik.current.id, "raidkarte-barrow")
    w.ns.UI:ShowTactic(T:Get("raidkarte-hyjal"), "Beta Lux")
    w.ns.UI:ShowTactic(T:Get("barrow-umbrinoth"))
    equal(w.ns.UI.tacticViewer.title:GetText(), "9. Umbrinoth")
    equal(w.ns.UI.tacticViewer.kicker:GetText(), "TIEFENGRABHÜGEL")
    noErrors(w)
end)
