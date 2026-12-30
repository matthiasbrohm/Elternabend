-- WoW Forever verschleiert im Kampf und in Dungeons Namen („secret values“). Solche Werte darf ein Addon
-- weder zerlegen noch vergleichen noch als Tabellenschlüssel benutzen – sonst meldet das Spiel
-- „attempt to perform string conversion on a secret string value“.

local MELDUNG = "attempt to perform string conversion on a secret string value"

-- Ein geheimer Text: type() sagt „string“, verketten geht, alles andere ist ein Fehler
local function Geheim(w)
    local secret
    local function Verboten() error(MELDUNG, 2) end
    secret = setmetatable({}, { __index = Verboten, __newindex = Verboten, __len = Verboten, __lt = Verboten,
        __tostring = function() return "<geheim>" end, __concat = function() return secret end })
    w.env.issecretvalue = function(v) return rawequal(v, secret) end
    w.env.type = function(v) return rawequal(v, secret) and "string" or type(v) end
    -- Der Namensspeicher in NameKey: geheime Schlüssel lehnt das Spiel ab
    for i = 1, 20 do
        local name, value = debug.getupvalue(w.ns.NameKey, i)
        if name == "nameKeyCache" then
            local function Pruefen(_, k) if rawequal(k, secret) then error(MELDUNG, 2) end end
            setmetatable(value, { __index = Pruefen, __newindex = function(t, k, v) Pruefen(t, k) rawset(t, k, v) end })
        end
    end
    return secret
end

local function Gruppe(opts)
    local w = login({ guild = "Elternabend", group = true, party = { "Beta Lux", "Greta Glutherz" }, leader = opts and opts.leader,
        groupLeader = "Beta Lux" })
    w:advance(30)
    w:fire("GROUP_ROSTER_UPDATE")
    w:advance(5)
    local offen = w.env.UnitName
    local secret = Geheim(w)
    return w, secret, offen
end

test("Geheime Namen: Dungeongruppe im Kampf ohne Lua-Fehler", function()
    local w, secret, offen = Gruppe()
    local ns = w.ns
    w.env.UnitName = function(u) if u == "player" then return offen(u) end return secret end
    equal(ns.NameKey(secret), nil)
    check(not ns.SameName(secret, "Beta Lux"), "geheimer Name darf niemandem gleichen")
    check(not ns.IsTrusted("Beta Lux"), "ohne lesbaren Namen kein Vertrauen")
    w:fire("GROUP_ROSTER_UPDATE")
    w:fire("READY_CHECK", secret, 30)
    w:fire("READY_CHECK_CONFIRM", "party1", true)
    w:fire("READY_CHECK_FINISHED")
    w:receive("PAUSE\t300", "PARTY", "Beta Lux")
    w:receive("HELLO\t4.61.1", "PARTY", "Beta Lux")
    for _, e in ipairs({ "SYSTEM", "GUILD", "OFFICER", "WHISPER", "PARTY", "PARTY_LEADER", "RAID", "LOOT", "CHANNEL" }) do
        w:fire("CHAT_MSG_" .. e, secret, secret, "", secret, "", "", 0, 0, secret)
        w:fire("CHAT_MSG_" .. e, "Hallo", secret, "", secret, "", "", 0, 0, secret)
        w:chatLine("CHAT_MSG_" .. e, secret, secret)
        w:chatLine("CHAT_MSG_" .. e, "Hallo", secret)
    end
    w:fire("ENCOUNTER_END", secret, secret, 1, 5, 1)
    ns.UI:Show("start")
    for _, tab in ipairs({ "raid", "loot", "groups", "members", "ready", "web" }) do w:call(ns.UI.Show, ns.UI, tab) end
    w:advance(120)
    noErrors(w)
end)

test("Geheime Namen: Gruppenliste bleibt im Kampf stehen und wird danach nachgeholt", function()
    local w, secret, offen = Gruppe()
    local Raid = w.ns.Raid
    equal(#Raid.members, 3)
    w.env.UnitName = function(u) if u == "player" then return offen(u) end return secret end
    w:fire("GROUP_ROSTER_UPDATE")
    equal(#Raid.members, 3, "alter Stand")
    check(Raid:IsMember("Beta Lux"), "Beta Lux fehlt")
    w.opts.party[3] = "Mira Mondschein"
    w:fire("GROUP_ROSTER_UPDATE")
    w.env.UnitName = offen
    w:fire("PLAYER_REGEN_ENABLED")
    w:advance(2)
    equal(#Raid.members, 4, "nach dem Kampf")
    check(Raid:IsMember("Mira Mondschein"), "Mira Mondschein fehlt")
    noErrors(w)
end)

test("Geheime Namen: der eigene Name bleibt bekannt, die eigene Leitung auch", function()
    local w, secret = Gruppe({ leader = true })
    local ns = w.ns
    w.env.UnitName = function() return secret, secret end
    equal(ns.UnitFullName("player"), "Anna Sturmwind")
    check(ns.IsTrusted(ns.UnitFullName("player")), "eigene Leitung nicht erkannt")
    noErrors(w)
end)
