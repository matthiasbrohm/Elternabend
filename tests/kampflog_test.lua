-- Kampflog für Warcraft Logs: läuft mit dem Raid-Bericht, /ea log von Hand

local function Logging(w)
    local state = { on = false, cvar = nil }
    w.env.LoggingCombat = function(v) if v ~= nil then state.on = v end return state.on end
    w.env.C_CVar = { SetCVar = function(k, v) if k == "advancedCombatLogging" then state.cvar = v end end }
    return state
end

test("Kampflog: an mit dem Raid-Bericht, aus mit dessen Ende", function()
    local w = login({ guild = "Elternabend" })
    local st = Logging(w)
    w:clear()
    w.ns.Web:StartSession(true)
    check(st.on, "Kampflog nicht an")
    equal(st.cvar, "1", "erweitertes Kampflog nicht an")
    seen(w, "print", "Kampflog für Warcraft Logs läuft")
    w.ns.Web:EndSession()
    check(not st.on, "Kampflog nicht aus")
    seen(w, "print", "WoWCombatLog.txt")
    noErrors(w)
end)

test("Kampflog: von Hand eingeschaltet bleibt an, Haken aus = nichts automatisch", function()
    local w = login({ guild = "Elternabend" })
    local st = Logging(w)
    st.on = true -- schon per /combatlog an
    w.ns.Web:StartSession(true)
    w.ns.Web:EndSession()
    check(st.on, "fremd eingeschaltetes Kampflog ausgeschaltet")
    st.on = false
    w.ns.db.settings.combatLog = false
    w.ns.Web:StartSession(true)
    check(not st.on, "trotz Haken aus eingeschaltet")
    w.ns.Web:EndSession()
    noErrors(w)
end)

test("Kampflog: /ea log schaltet um, Reiter zeigt den Stand", function()
    local w = login({ guild = "Elternabend" })
    local st = Logging(w)
    w:slash("/ea log")
    check(st.on, "/ea log schaltet nicht ein")
    w.ns.UI:Show("start")
    local p = w.ns.UI.panels.web
    w:call(p.Refresh, p)
    check(p.logBox:GetChecked(), "Haken nicht gesetzt")
    w:slash("/ea log")
    check(not st.on, "/ea log schaltet nicht aus")
    seen(w, "print", "Warcraft Logs hochladen")
    w:call(p.logBox:GetScript("OnClick"), p.logBox)
    equal(w.ns.db.settings.combatLog, false)
    noErrors(w)
end)

test("Kampflog: Client ohne Funktion gibt einen Hinweis", function()
    local w = login({ guild = "Elternabend" })
    w.env.LoggingCombat = false
    w:clear()
    w:slash("/ea log")
    seen(w, "print", "/combatlog")
    w.ns.Web:StartSession(true)
    noErrors(w)
end)

test("Kampflog: im Raid loggt automatisch nur die Raidleitung", function()
    local w = login({ guild = "Elternabend", raid = true, leader = false })
    local st = Logging(w)
    w.ns.Web:StartSession(true)
    check(not st.on, "Kampflog bei einfachem Mitglied eingeschaltet")
    -- Leitung wird übergeben → ab da loggt man mit
    w.opts.leader = true
    w:fire("PARTY_LEADER_CHANGED")
    check(st.on, "neue Raidleitung loggt nicht")
    -- Leitung wieder abgegeben → läuft bis zum Ende des Raid-Berichts weiter
    w.opts.leader = false
    w:fire("PARTY_LEADER_CHANGED")
    check(st.on, "Kampflog beim Abgeben der Leitung unterbrochen")
    w.ns.Web:EndSession()
    check(not st.on, "Kampflog nach dem Raid nicht aus")
    noErrors(w)
end)
