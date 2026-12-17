-- Beute: Items ab Selten (blau) erscheinen unter Raid » Beute, auch wenn das Spiel sie noch nicht kennt

local function Leiche(w, slots)
    w.env.C_PartyInfo = false
    w.env.GetLootMethod = function() return "master", 0 end
    w.env.GetNumLootItems = function() return #slots end
    w.env.GetLootSlotLink = function(i) return slots[i] and slots[i].link end
    w.env.GetLootSlotInfo = function(i)
        local s = slots[i]
        if not s then return nil end
        return 134400, "Item", 1, nil, s.quality, false
    end
end

local function Link(id, name) return "|cff0070dd|Hitem:" .. id .. "::::::::60:::::::|h[" .. name .. "]|h|r" end

test("Beute: blaue und epische Items ohne Wunsch zum Verwürfeln, grüne nicht", function()
    local w = login({ guild = "Elternabend", group = true, leader = true })
    Leiche(w, {
        { link = Link(5001, "Blauer Ring"), quality = 3 },
        { link = Link(5002, "Grünes Schwert"), quality = 2 },
        { link = Link(5003, "Epischer Helm"), quality = 4 },
    })
    w:fire("LOOT_OPENED")
    local ids = {}
    for _, it in ipairs(w.ns.Loot.items) do table.insert(ids, it.itemId) end
    equal(table.concat(ids, ","), "5001,5003")
    noErrors(w)
end)

test("Beute: Qualität unbekannt – lieber anzeigen als verschlucken", function()
    local w = login({ guild = "Elternabend", group = true, leader = true })
    Leiche(w, { { link = Link(5004, "Unbekannt"), quality = nil } })
    w.env.GetLootSlotInfo = nil
    w:fire("LOOT_OPENED")
    equal(#w.ns.Loot.items, 1)
    noErrors(w)
end)

test("Beute: alte Voreinstellung Episch wird einmal auf Selten umgestellt, eigene Werte bleiben", function()
    local w = login({ guild = "Elternabend", db = { optionsVersion = 2, settings = { minQuality = 4 } } })
    equal(w.ns.db.settings.minQuality, 3)
    local w2 = login({ guild = "Elternabend", db = { optionsVersion = 2, settings = { minQuality = 2 } } })
    equal(w2.ns.db.settings.minQuality, 2)
    local w3 = login({ guild = "Elternabend", db = { optionsVersion = 3, settings = { minQuality = 4 } } })
    equal(w3.ns.db.settings.minQuality, 4)
    noErrors(w)
end)
