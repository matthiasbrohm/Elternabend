-- Leitung » Chronik: Bei einem Austritt steht, wann der Charakter eingetreten war.

local TAG = 86400
local function Welt()
    local w = login({ guild = "Elternabend", officer = true, rank = "Gildenleitung", rankIndex = 0, roster = {
        { name = "Anna Sturmwind", online = true }, { name = "Beta Lux", online = true }, { name = "Cora Funkel", online = true } } })
    w:advance(30)
    local L = w.ns.GuildLog
    return w, L, L.Store()
end
local function Weg(w, L, store, name)
    -- fehlt bei zwei Abgleichen
    local list = w.ns.Members.list
    for i = #list, 1, -1 do if list[i].name:find(name, 1, true) then table.remove(list, i) end end
    L:Check()
    w.now = w.now + 31
    L:Check()
    return L:Events("leave")[1]
end

test("Austritt: Eintritt aus der Chronik, auch wenn er dort inzwischen herausgefallen ist", function()
    local w, L, store = Welt()
    local now = w.env.time()
    store.since = now - 60 * TAG
    for _, s in pairs(store.snapshot) do s.joined, s.before = nil, nil end -- Stand einer älteren Version
    store.events = { { t = now - 20 * TAG, type = "join", name = w.ns.Members:Find("Beta Lux").name } }
    L.filled = nil
    L:Check()
    store.events = {}
    local e = Weg(w, L, store, "Beta Lux")
    check(e, "kein Austritt")
    equal(e.joined, now - 20 * TAG)
    check(L.Describe(e):find("dabei seit " .. os.date("%d.%m.%Y", now - 20 * TAG), 1, true), L.Describe(e))
    -- ohne Eintritt in der Chronik: vor ihrem Beginn
    e = Weg(w, L, store, "Cora Funkel")
    equal(e.joined, nil)
    equal(e.before, now - 60 * TAG)
    check(L.Describe(e):find("vor dem", 1, true), L.Describe(e))
    noErrors(w)
end)

test("Austritt: frühere Austritte bekommen das Datum nachgetragen; wer zwischendurch weg war, bleibt offen", function()
    local w, L, store = Welt()
    local now = w.env.time()
    store.since = now - 60 * TAG
    store.events = {
        { t = now - 1 * TAG, type = "leave", name = "Dora Weg" },
        { t = now - 2 * TAG, type = "leave", name = "Emil Zurück" },
        { t = now - 3 * TAG, type = "leave", name = "Fritz Alt" },
        { t = now - 10 * TAG, type = "join", name = "Dora Weg" },
        { t = now - 12 * TAG, type = "leave", name = "Emil Zurück" },
        { t = now - 30 * TAG, type = "join", name = "Emil Zurück" },
    }
    L.filled = nil
    L:Check()
    local ev = store.events
    equal(ev[1].joined, now - 10 * TAG)
    equal(ev[2].joined, nil)
    equal(ev[2].before, nil)
    equal(ev[3].before, now - 60 * TAG)
    equal(ev[5].joined, now - 30 * TAG)
    -- Tooltip
    w.ns.UI:Show("leitung")
    local lines = {}
    w.env.GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
    local list = w.ns.UI.panels.leitung.chronik
    for i = 1, 3 do w:call(list.onEnter, w.env.CreateFrame("Frame"), ev[i]) end
    local alle = table.concat(lines, "\n")
    check(alle:find("war 9 Tage dabei", 1, true), alle)
    check(alle:find("Eintritt unbekannt", 1, true), alle)
    check(alle:find("Eingetreten vor dem", 1, true), alle)
    noErrors(w)
end)

test("Austritt: neue Mitglieder merken sich ihren Eintritt sofort", function()
    local w, L, store = Welt()
    local m = w.ns.Members:Find("Beta Lux")
    store.snapshot[m.key] = nil
    L:Check()
    equal(store.snapshot[m.key].joined, w.env.time())
    equal(L:Events("join")[1].name, m.name)
    noErrors(w)
end)
