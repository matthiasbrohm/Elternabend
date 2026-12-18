-- Raid-Bericht: Beute, die nicht über das Addon vergeben wurde (Bedarf/Gier, Blizzard-Menü), kommt aus dem Chat dazu

local BLAU = "|cff0070dd|Hitem:278992::::::::60:::::::|h[Barrow Bastion]|h|r"
local GRUEN = "|cff1eff00|Hitem:2000::::::::60:::::::|h[Grünes Schwert]|h|r"

local function Welt(laufend)
    local w = login({ guild = "Elternabend", raid = true, leader = true })
    w.env.LOOT_ITEM = "%s receives loot: %s."
    w.env.LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
    w.env.LOOT_ITEM_SELF = "You receive loot: %s."
    w.env.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
    w.env.LOOT_ROLL_WON = "%s won: %s"
    if laufend then w.ns.Web:StartSession(true) end
    w:advance(2)
    return w
end

local function Vergeben(w)
    local out = {}
    for _, h in ipairs(w.ns.db.history) do table.insert(out, (h.winner or "?") .. ":" .. (h.itemId or 0) .. ":" .. (h.label or "")) end
    return table.concat(out, ",")
end

test("Raid-Bericht: Bedarf/Gier-Gewinn und erhaltene Beute aus dem Chat, nicht doppelt", function()
    local w = Welt(true)
    w:fire("CHAT_MSG_LOOT", "Bilban Kolbenknall won: " .. BLAU)
    w:fire("CHAT_MSG_LOOT", "Bilban Kolbenknall receives loot: " .. BLAU .. ".")
    equal(Vergeben(w), "Bilban Kolbenknall:278992:Bedarf/Gier")
    equal(w.ns.db.history[1].session, w.ns.db.session.id)
    w:fire("CHAT_MSG_LOOT", "You receive loot: " .. BLAU .. ".")
    check(Vergeben(w):find("Plündern", 1, true), "eigene Beute fehlt")
    noErrors(w)
end)

test("Raid-Bericht: grüne Items und Beute ohne laufenden Bericht bleiben draußen", function()
    local w = Welt(true)
    w:fire("CHAT_MSG_LOOT", "Bilban Kolbenknall receives loot: " .. GRUEN .. ".")
    equal(#w.ns.db.history, 0)
    local w2 = Welt(false)
    w2:fire("CHAT_MSG_LOOT", "Bilban Kolbenknall receives loot: " .. BLAU .. ".")
    equal(#w2.ns.db.history, 0)
    noErrors(w)
    noErrors(w2)
end)
