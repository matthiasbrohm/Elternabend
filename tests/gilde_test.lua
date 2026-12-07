-- Twinks und Mains im Chat, Antworten im Protokoll, Schalter aus „Einstellungen“.

-- Eine kleine Gilde: Beta Lux ist Main, Alpha Elternabend sein Twink (Offiziersnotiz „Beta Lux“)
local function Gilde(extra)
    local opts = {
        guild = "Elternabend", officer = true,
        roster = {
            { name = "Anna Sturmwind", online = true },
            { name = "Beta Lux", online = true, classFile = "PRIEST" },
            { name = "Alpha Elternabend", online = true, officerNote = "Beta Lux" },
        },
    }
    for k, v in pairs(extra or {}) do opts[k] = v end
    local w = login(opts)
    w:advance(30) -- Gildenliste ist nach 8 s eingelesen
    return w
end

local ONLINE = "|Hplayer:Alpha Elternabend|h[Alpha Elternabend]|h ist jetzt online."

-- Twinks im Chat ------------------------------------------------------------------------------------
test("Einlog-Meldung eines Twinks bekommt den Main dazu", function()
    local w = Gilde()
    local line = w:chatLine("CHAT_MSG_SYSTEM", ONLINE)
    check(line and line:find("%(Twink von .*Beta.*%)$"), "kein Main an der Einlog-Meldung: " .. tostring(line))
    noErrors(w)
end)

test("Einlog-Meldung eines Mains bleibt, wie sie ist", function()
    local w = Gilde()
    local msg = "|Hplayer:Beta Lux|h[Beta Lux]|h ist jetzt online."
    equal(w:chatLine("CHAT_MSG_SYSTEM", msg), msg)
end)

test("Gildenchat: vor Nachrichten von Twinks steht der Vorname des Mains", function()
    local w = Gilde()
    local line = w:chatLine("CHAT_MSG_GUILD", "Wer kommt mit?", "Alpha Elternabend")
    check(line and line:find("Beta") and line:find("Wer kommt mit%?$"), "kein Main vor der Nachricht: " .. tostring(line))
end)

test("Gildenchat: Nachrichten von Mains bleiben, wie sie sind", function()
    local w = Gilde()
    equal(w:chatLine("CHAT_MSG_GUILD", "Hallo", "Beta Lux"), "Hallo")
end)

test("Schalter aus: kein Main an Einlog-Meldung und im Gildenchat", function()
    local w = Gilde()
    w.ns.SetOpt("chatOnline", false)
    w.ns.SetOpt("chatMain", false)
    equal(w:chatLine("CHAT_MSG_SYSTEM", ONLINE), ONLINE)
    equal(w:chatLine("CHAT_MSG_GUILD", "Wer kommt mit?", "Alpha Elternabend"), "Wer kommt mit?")
end)

-- Protokoll: worauf andere Addons warten ------------------------------------------------------------
test("HELLO aus der Gruppe wird mit der eigenen Version beantwortet", function()
    local w = Gilde({ group = true, version = "4.16.0" })
    w:clear()
    w:receive("HELLO\t4.15.0", "PARTY", "Beta Lux")
    w:advance(5)
    seen(w, "comm", "^WHISPER Beta Lux VER 4%.16%.0")
end)

test("eine neuere Version in der Gilde wird einmal gemeldet", function()
    local w = Gilde({ version = "4.15.0" })
    w:clear()
    w:receive("VER\t4.20.0", "GUILD", "Beta Lux")
    w:receive("VER\t4.20.0", "GUILD", "Alpha Elternabend")
    seen(w, "print", "Neue Version 4%.20%.0")
    equal(#w:entries("print"), 1, "Zahl der Hinweise")
end)

-- Töne ------------------------------------------------------------------------------------------------
test("neuer Auftrag: Ton und Chatzeile", function()
    local w = Gilde()
    w:clear()
    w:receive("ORDER\tauftrag1\t2580\tAnna Sturmwind\t", "WHISPER", "Beta Lux")
    w:advance(2) -- Addon-Nachrichten gehen gedrosselt aus einer Warteschlange raus
    seen(w, "sound", ".")
    seen(w, "print", "Neuer Auftrag von Beta")
    seen(w, "comm", "^WHISPER Beta Lux ORDERACK auftrag1")
end)

test("Schalter „Töne“ aus: Auftrag kommt an, aber ohne Ton", function()
    local w = Gilde()
    w.ns.SetOpt("sounds", false)
    w:clear()
    w:receive("ORDER\tauftrag1\t2580\tAnna Sturmwind\t", "WHISPER", "Beta Lux")
    w:advance(2) -- Addon-Nachrichten gehen gedrosselt aus einer Warteschlange raus
    notSeen(w, "sound")
    seen(w, "print", "Neuer Auftrag von Beta")
    seen(w, "comm", "ORDERACK auftrag1")
end)

-- Begrüßung -------------------------------------------------------------------------------------------
test("erster Start in der Gilde: das Fenster öffnet sich einmal zur Begrüßung", function()
    local w = Gilde()
    seen(w, "window", "^ElternabendFrame$")
    local w2 = login({ guild = "Elternabend", db = w.env.ElternabendDB })
    w2:advance(30)
    notSeen(w2, "window", "^ElternabendFrame$")
end)

-- Mitgliederliste: niemand darf verschwinden -------------------------------------------------------
local function Sichtbar(w, name)
    local M = w.ns.Members
    for _, m in ipairs(M.mains) do
        if m.name == name then return "main" end
        for _, t in ipairs(m.twinks) do if t.name == name then return "twink von " .. m.name end end
    end
end

test("Mitgliederliste: gegenseitig eingetragen (Kreis) – beide bleiben sichtbar", function()
    local w = login({ guild = "Elternabend", officer = true, roster = {
        { name = "Beta Lux", online = true },
        { name = "Everec Scaven", online = true, officerNote = "Alpha Elternabend" },
        { name = "Alpha Elternabend", online = false, officerNote = "Everec Scaven" },
    } })
    w:advance(30)
    equal(Sichtbar(w, "Alpha Elternabend"), "main")
    equal(Sichtbar(w, "Everec Scaven"), "twink von Alpha Elternabend")
    noErrors(w)
end)

test("Mitgliederliste: Twink eines Twinks landet beim obersten Main", function()
    local w = login({ guild = "Elternabend", officer = true, roster = {
        { name = "Beta Lux", online = true },
        { name = "Alpha Elternabend", online = true, officerNote = "Beta Lux" },
        { name = "Everec Scaven", online = true, officerNote = "Alpha Elternabend" },
    } })
    w:advance(30)
    equal(Sichtbar(w, "Everec Scaven"), "twink von Beta Lux")
    equal(Sichtbar(w, "Alpha Elternabend"), "twink von Beta Lux")
    noErrors(w)
end)

test("Mitgliederliste: „Nur mit Hinweis“ und Suche über die Offiziersnotiz finden Twinks eines ausgetretenen Mains", function()
    local w = login({ guild = "Elternabend", officer = true, roster = {
        { name = "Beta Lux", online = true },
        { name = "Alpha Elternabend", online = false, officerNote = "Beta Lux" },
        { name = "Everec Scaven", online = false, officerNote = "Gonzo Weg" }, -- Main hat die Gilde verlassen
    } })
    w:advance(30)
    local ns = w.ns
    ns.UI:Show("mitglieder")
    local p = ns.UI.panels.mitglieder
    local function Namen()
        local out = {}
        for _, row in ipairs(p.list.rows) do if row:IsShown() and row.data then table.insert(out, row.data.name) end end
        return table.concat(out, ",")
    end
    p.filter = "hinweis"
    p:Refresh()
    equal(Namen(), "Everec Scaven")
    p.filter = nil
    p.search:SetText("gonzo")
    p:Refresh()
    equal(Namen(), "Everec Scaven")
    noErrors(w)
end)

test("Mitgliederliste: Filter nach Klasse – Spieler mit einem Charakter dieser Klasse, Twinks anderer Klassen ausgeblendet", function()
    local w = login({ guild = "Elternabend", officer = true, roster = {
        { name = "Beta Lux", online = true, class = "Krieger", classFile = "WARRIOR" },
        { name = "Alpha Elternabend", online = false, officerNote = "Beta Lux", class = "Jäger", classFile = "HUNTER" },
        { name = "Gamma Grau", online = false, class = "Magier", classFile = "MAGE" },
    } })
    w:advance(30)
    local ns = w.ns
    ns.UI:Show("mitglieder")
    local p = ns.UI.panels.mitglieder
    local function Namen()
        local out = {}
        for _, row in ipairs(p.list.rows) do if row:IsShown() and row.data then table.insert(out, row.data.name) end end
        return table.concat(out, ",")
    end
    p.filter = "class:HUNTER"
    p:Refresh()
    equal(Namen(), "Beta Lux,Alpha Elternabend") -- Main zur Orientierung, dazu der Jäger-Twink
    p.filter = "class:MAGE"
    p:Refresh()
    equal(Namen(), "Gamma Grau")
    noErrors(w)
end)

test("Mitgliederliste: Stufe 60 ist ein eigener Stufenbereich", function()
    local w = login({ guild = "Elternabend", roster = {
        { name = "Beta Lux", online = true, level = 60 },
        { name = "Gamma Grau", online = false, level = 59 },
        { name = "Delta Klein", online = false, level = 12 },
    } })
    w:advance(30)
    local M = w.ns.Members
    equal(M.LEVEL_RANGES[M.LevelRange(60)], "60")
    equal(M.LEVEL_RANGES[M.LevelRange(59)], "51–59")
    equal(M.LEVEL_RANGES[M.LevelRange(12)], "11–20")
    local p = w.ns.UI.panels.mitglieder
    w.ns.UI:Show("mitglieder")
    p.levelRange = #M.LEVEL_RANGES
    p:Refresh()
    local out = {}
    for _, row in ipairs(p.list.rows) do if row:IsShown() and row.data then table.insert(out, row.data.name) end end
    equal(table.concat(out, ","), "Beta Lux")
    noErrors(w)
end)
