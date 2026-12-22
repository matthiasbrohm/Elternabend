-- Würfeln ohne Wunsch: Hauptspezialisierung /roll 100 vor Zweitspezialisierung /roll 50 (Lootregeln der Gilde)

local LINK = "|cffa335ee|Hitem:30904::::::::60:::::|h[Savior's Grasp]|h|r"

local function Raid()
    local w = login({ guild = "Elternabend", raid = true, leader = true })
    w:advance(30)
    local ns = w.ns
    local me = ns.UnitFullName("player")
    ns.IsTrusted = function(name) return ns.SameName(name, me) end
    ns.Raid.members, ns.Raid.byKey = {}, {}
    for _, name in ipairs({ me, "Beta Lux", "Greta Glutherz", "Cora Kessel" }) do
        local m = { name = name, key = ns.NameKey(name), online = true }
        table.insert(ns.Raid.members, m)
        ns.Raid.byKey[m.key] = m
    end
    w:clear()
    return w
end

test("Würfeln: Ansage Hauptspez /roll 100, Zweitspez /roll 50 – 100er-Wurf schlägt jeden 50er", function()
    local w = Raid()
    local ns = w.ns
    equal(ns.db.settings.osMax, 50)
    ns.Loot:StartRoll({ itemId = 30904, link = LINK })
    w:advance(1)
    seen(w, "chat", "Hauptspez /roll 100, Zweitspez /roll 50")
    notSeen(w, "chat", "roll 99")
    w.env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)" -- wie im englischen Client
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 50 (1-50)")
    w:fire("CHAT_MSG_SYSTEM", "Greta Glutherz rolls 12 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Cora Kessel rolls 77 (1-99)")
    local sorted = ns.Loot:GetSortedRolls()
    equal(#sorted, 3)
    equal(sorted[1].name, "Greta Glutherz")
    equal(sorted[1].label, "MS")
    equal(sorted[2].name, "Beta Lux")
    equal(sorted[2].label, "OS/Twink")
    equal(sorted[3].valid, false) -- /roll 99 gilt nicht mehr
    noErrors(w)
end)

test("Würfeln: Wer noch die alte Einstellung 99 gespeichert hat, wird auf 50 umgestellt", function()
    local w = login({ guild = "Elternabend", db = { settings = { osMax = 99 }, optionsVersion = 3 } })
    equal(w.ns.db.settings.osMax, 50)
    noErrors(w)
end)

-- Item-Arten wie im Spiel: Klasse 15/5 = Reittier, 15/2 = Haustier, 9 = Rezept
local function Arten(w)
    w.env.C_Item.GetItemInfoInstant = function(id)
        local art = ({ [111] = { 15, 5 }, [222] = { 15, 2 }, [333] = { 9, 2 }, [444] = { 4, 4 } })[tonumber(id)]
        if not art then return nil end
        return id, "Typ", "Untertyp", "", 134400, art[1], art[2]
    end
end

test("Würfeln: Reittier und Haustier – alle /roll 100, Rezept – nur wer es lernen kann, Gilde zuerst", function()
    local w = Raid()
    local ns = w.ns
    Arten(w)
    equal(ns.Loot.ItemKind(111), "mount")
    equal(ns.Loot.ItemKind(222), "pet")
    equal(ns.Loot.ItemKind(333), "recipe")
    equal(ns.Loot.ItemKind(444), nil)
    ns.Loot:StartRoll({ itemId = 111, link = "[Zügel des Schlachtrosses]" })
    w:advance(1)
    seen(w, "chat", "Reittier: alle, die es möchten, /roll 100")
    ns.Loot:CancelRoll()
    w:clear()
    -- Rezept: Cora ist nicht in der Gilde – würfelt sie höher, stehen Gildenmitglieder trotzdem vorne
    ns.Members.list = { { key = "beta lux", name = "Beta Lux" } }
    ns.Members.byKey = { ["beta lux"] = ns.Members.list[1] }
    ns.Members.byFirst = {}
    ns.Loot:StartRoll({ itemId = 333, link = "[Muster: Tolle Handschuhe]" })
    w:advance(1)
    seen(w, "chat", "Rezept: nur wer es sofort lernen kann, /roll 100 – Gilde zuerst")
    w.env.RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
    w:fire("CHAT_MSG_SYSTEM", "Cora Kessel rolls 99 (1-100)")
    w:fire("CHAT_MSG_SYSTEM", "Beta Lux rolls 3 (1-100)")
    local sorted = ns.Loot:GetSortedRolls()
    equal(sorted[1].name, "Beta Lux")
    equal(sorted[1].label, "Rezept")
    equal(sorted[2].label, "Gast")
    noErrors(w)
end)

test("Wunschliste: „Passt“ gibt das Item an den Nächsten weiter – nur für heute", function()
    local w = Raid()
    local ns = w.ns
    check(ns.Web:Import(table.concat({
        "#ELTERNABEND-RAID 1",
        "raid;abcd1234;Hyjalgipfel;hyjal;2026-12-20 21:00",
        "loot;wunschliste",
        "wunsch;Beta Lux;18813;1",
        "wunsch;Greta Glutherz;18813;2",
        "prio;18813;Beta Lux,Greta Glutherz",
        "#ENDE",
    }, "\n")), "Import fehlgeschlagen")
    equal(ns.WL:Next(18813).name, "Beta Lux")
    ns.WL:Pass(18813, "Beta Lux")
    equal(ns.WL:Next(18813).name, "Greta Glutherz")
    -- Am nächsten Abend ist Beta wieder dran
    w:advance(13 * 3600)
    equal(ns.WL:Next(18813).name, "Beta Lux")
    -- Der Knopf im Reiter Beute
    ns.Loot.items = { { itemId = 18813, link = "[Ring der Bindung]", slot = 1 } }
    ns.UI:Show("loot")
    local p = ns.UI.panels.loot
    p:Refresh()
    local row
    for _, r in ipairs(p.lootList.rows) do if r:IsShown() and r.data then row = r end end
    check(row, "keine Zeile im Reiter Beute")
    check(row.passBtn:IsShown(), "Knopf Passt fehlt")
    w:call(row.passBtn:GetScript("OnClick"), row.passBtn)
    w:advance(1)
    seen(w, "chat", "Beta Lux passt – als Nächstes dran: Greta Glutherz")
    noErrors(w)
end)
