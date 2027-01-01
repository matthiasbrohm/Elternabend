-- Raid-Einladung per Knopf: Die Raidleitung öffnet, der Raider klickt, das Addon der Raidleitung lädt ein.

local ROSTER = {
    { name = "Anna Sturmwind", online = true }, { name = "Beta Lux", online = true },
    { name = "Carl Kupfer", online = true }, { name = "Dora Donner", online = true },
    { name = "Emil Erz", online = true }, { name = "Frida Funke", online = true },
    { name = "Greta Glutherz", online = true }, { name = "Hugo Hammer", online = false },
}

-- Gruppe zum Mitwachsen: members[1] ist die Leitung (ich)
local function Leitung(opts)
    opts = opts or {}
    local w = login({ guild = "Elternabend", officer = opts.officer ~= false, roster = ROSTER, db = opts.db })
    w.members, w.raid, w.invites = {}, false, {}
    local env = w.env
    local base = env.UnitName
    local function Split(full) return full:match("^(%S+)%s*(.-)$") end
    env.IsInGroup = function() return #w.members > 0 end
    env.IsInRaid = function() return w.raid end
    env.GetNumGroupMembers = function() return #w.members end
    env.UnitExists = function(u)
        if u == "player" then return true end
        local i = tonumber(u:match("^party(%d)$"))
        return i ~= nil and not w.raid and w.members[i + 1] ~= nil
    end
    env.UnitName = function(u)
        local i = tonumber(u:match("^raid(%d+)$"))
        local p = tonumber(u:match("^party(%d)$"))
        local full = i and w.members[i] or p and w.members[p + 1]
        if full then return Split(full) end
        return base(u)
    end
    env.UnitIsGroupLeader = function(u) return u == "player" and w.leads ~= false and #w.members > 0 end
    env.GetRaidRosterInfo = function(i)
        return w.members[i], i == 1 and 2 or 0, math.ceil(i / 5), 60, "Krieger", "WARRIOR", "Elwynn", true, false
    end
    env.C_PartyInfo = {
        InviteUnit = function(name) table.insert(w.invites, name) end,
        ConvertToRaid = function()
            w.converted = (w.converted or 0) + 1
            if opts.noConvert then return end
            w.raid = true
            w:fire("GROUP_ROSTER_UPDATE")
        end,
    }
    function w:join(name)
        if #self.members == 0 then self.members[1] = "Anna Sturmwind" end
        table.insert(self.members, name)
        self:fire("GROUP_ROSTER_UPDATE")
    end
    w:advance(30)
    w:clear()
    return w
end

local function Plan(w, when, status)
    local function S(name, st) return { name = name, status = st or "dabei" } end
    w.ns.db.plan = { id = "1", title = "Barrow Deeps", date = w.env.date("%Y-%m-%d %H:%M", w.env.time() + (when or 600)), signups = {
        ["anna sturmwind"] = S("Anna Sturmwind"), ["beta lux"] = S("Beta Lux"), ["carl kupfer"] = S("Carl Kupfer", status or "ersatz"),
        ["hugo hammer"] = S("Hugo Hammer"), ["dora"] = S("Dora"),
    } }
end

local function Ask(w, name) w:receive("RINVR\t" .. name, "WHISPER", name) w:advance(1) end

test("Raid-Einladung: Öffnen meldet es der Gilde und einzeln nur den Eingeplanten, die online sind", function()
    local w = Leitung()
    Plan(w)
    w.ns.RaidInvite:Open()
    w:advance(10)
    seen(w, "comm", "^GUILD RINVO Anna Sturmwind Barrow Deeps 0")
    seen(w, "comm", "^WHISPER Beta Lux RINVO Anna Sturmwind Barrow Deeps 1")
    seen(w, "comm", "^WHISPER Dora Donner RINVO") -- nur mit Vornamen angemeldet
    notSeen(w, "comm", "^WHISPER Carl Kupfer")
    notSeen(w, "comm", "^WHISPER Hugo Hammer")
    notSeen(w, "comm", "^WHISPER Anna Sturmwind")
    noErrors(w)
end)

test("Raid-Einladung: Angemeldete werden sofort eingeladen, bei anderen entscheidet die Raidleitung", function()
    local w = Leitung()
    Plan(w)
    local RI = w.ns.RaidInvite
    RI:Open()
    Ask(w, "Beta Lux")
    equal(w.invites[1], "Beta Lux")
    seen(w, "comm", "WHISPER Beta Lux RINVA invited")
    Ask(w, "Carl Kupfer")
    Ask(w, "Greta Glutherz")
    equal(#w.invites, 1, "ohne Rückfrage eingeladen")
    seen(w, "comm", "WHISPER Carl Kupfer RINVA ask")
    seen(w, "print", "Carl Kupfer möchte in den Raid, steht auf der Ersatzbank")
    check(RI.leadFrame:IsShown(), "Fenster für die Raidleitung fehlt")
    RI.leadFrame.yes:Click()
    equal(w.invites[2], "Carl Kupfer")
    RI.leadFrame.no:Click()
    w:advance(2)
    seen(w, "comm", "WHISPER Greta Glutherz RINVA declined")
    equal(#w.invites, 2)
    check(not RI.leadFrame:IsShown(), "Fenster noch offen")
    -- Einmal erlaubt: nach einem Verbindungsabbruch ohne neue Frage
    Ask(w, "Carl Kupfer")
    equal(w.invites[3], "Carl Kupfer")
    noErrors(w)
end)

test("Raid-Einladung: Fremde werden nicht von selbst eingeladen, geschlossen heißt geschlossen", function()
    local w = Leitung()
    w.ns.RaidInvite:Open()
    Ask(w, "Xaver Fremd")
    equal(#w.invites, 0)
    w.ns.RaidInvite:Close()
    w:advance(2)
    seen(w, "comm", "WHISPER Xaver Fremd RINVA closed")
    seen(w, "comm", "GUILD RINVC")
    Ask(w, "Beta Lux")
    equal(#w.invites, 0)
    seen(w, "comm", "WHISPER Beta Lux RINVA closed")
    noErrors(w)
end)

test("Raid-Einladung: erst fünf, dann sofort Schlachtzug ohne Tastendruck, dann der Rest", function()
    local w = Leitung()
    w.ns.RaidInvite:Open() -- kein Raid geladen: jeder aus der Gilde darf
    for _, n in ipairs({ "Beta Lux", "Carl Kupfer", "Dora Donner", "Emil Erz", "Frida Funke", "Greta Glutherz" }) do Ask(w, n) end
    equal(#w.invites, 4, "Einladungen vor dem Schlachtzug")
    seen(w, "comm", "WHISPER Frida Funke RINVA wait")
    w:join("Beta Lux")
    equal(w.converted, 1, "sofort umgewandelt")
    w:advance(4)
    equal(#w.invites, 6, "Einladungen danach")
    equal(#w.ns.RaidInvite.queue, 0)
    check(not w.ns.RaidInvite.leadFrame, "Fenster unnötig offen")
    noErrors(w)
end)

test("Raid-Einladung: Spiel blockiert das Umwandeln – Knopf „Schlachtzug bilden“, danach gemerkt", function()
    local w = Leitung()
    local convert, input = w.env.C_PartyInfo.ConvertToRaid, false
    w.env.C_PartyInfo.ConvertToRaid = function()
        if input then return convert() end
        w:fire("ADDON_ACTION_BLOCKED", "Elternabend", "ConvertToRaid()")
    end
    local RI = w.ns.RaidInvite
    RI:Open()
    w:join("Beta Lux")
    w:advance(2)
    check(RI.leadFrame and RI.leadFrame:IsShown(), "Fenster fehlt")
    equal(RI.leadFrame.yes:GetText(), "Schlachtzug bilden")
    input = true
    RI.leadFrame.yes:Click()
    equal(w.converted, 1)
    w:advance(2)
    check(not RI.leadFrame:IsShown(), "Fenster noch offen")
    equal(w.ns.db.settings.convertNeedsInput, true)
    noErrors(w)
end)

test("Raid-Einladung: Umwandeln klappt nicht – nach fünf Versuchen ein Hinweis, keine Endlosschleife", function()
    local w = Leitung({ noConvert = true })
    w.ns.RaidInvite:Open()
    for _, n in ipairs({ "Beta Lux", "Carl Kupfer", "Dora Donner", "Emil Erz", "Frida Funke" }) do Ask(w, n) end
    w:join("Beta Lux")
    for _ = 1, 20 do w:call(w.ns.HardwarePulse) w:advance(4) end
    equal(w.converted, 5)
    seen(w, "print", "von Hand in einen Schlachtzug")
    noErrors(w)
end)

test("Raid-Einladung: im Dungeon wird nicht umgewandelt", function()
    local w = Leitung()
    w.env.IsInInstance = function() return true, "party" end
    w.ns.RaidInvite:Open()
    w:join("Beta Lux")
    w:call(w.ns.HardwarePulse)
    w:advance(4)
    check(not w.converted, "Dungeongruppe umgewandelt")
    noErrors(w)
end)

test("Raid-Einladung: alter Raid von letzter Woche zählt nicht", function()
    local w = Leitung()
    Plan(w, -7 * 86400)
    w.ns.RaidInvite:Open()
    seen(w, "print", "nicht von heute")
    Ask(w, "Greta Glutherz")
    equal(w.invites[1], "Greta Glutherz")
    noErrors(w)
end)

test("Raid-Einladung: blockierte Einladung geht mit dem nächsten Tastendruck raus", function()
    local w = Leitung()
    w.ns.RaidInvite:Open()
    Ask(w, "Beta Lux")
    w:fire("ADDON_ACTION_BLOCKED", "Elternabend", "InviteUnit()")
    w:call(w.ns.HardwarePulse)
    equal(#w.invites, 2)
    Ask(w, "Carl Kupfer")
    equal(#w.invites, 2, "schon ohne Eingabe")
    w:call(w.ns.HardwarePulse)
    equal(w.invites[3], "Carl Kupfer")
    noErrors(w)
end)

test("Raid-Einladung: normale Mitglieder dürfen nicht öffnen", function()
    local w = Leitung({ officer = false })
    w.ns.RaidInvite:Open()
    check(not w.ns.RaidInvite:IsOpen(), "geöffnet")
    equal(w.ns.RaidInvite:ButtonText(), nil)
end)

test("Raid-Einladung: bleibt nach /reload offen, schließt beim Verlassen des Schlachtzugs", function()
    local w = Leitung()
    w.ns.RaidInvite:Open()
    local w2 = Leitung({ db = w.env.ElternabendDB })
    local RI = w2.ns.RaidInvite
    check(RI:IsOpen(), "nach /reload zu")
    w2.raid = true
    w2:join("Beta Lux")
    w2.members, w2.raid = {}, false
    w2:fire("GROUP_LEFT")
    w2:advance(3)
    check(not RI:IsOpen(), "noch offen")
    noErrors(w2)
end)

-- Raider ---------------------------------------------------------------------------------------------------
local function Raider(opts)
    opts = opts or {}
    opts.guild, opts.roster = "Elternabend", ROSTER
    local w = login(opts)
    w:advance(30)
    w:clear()
    return w
end

test("Raider: eingeplant – Fenster mit Knopf, ein Klick fragt an, Antwort steht da", function()
    local w = Raider()
    local RI = w.ns.RaidInvite
    w:receive("RINVO\tBeta Lux\tBarrow Deeps\t0", "GUILD", "Beta Lux")
    w:receive("RINVO\tBeta Lux\tBarrow Deeps\t1", "WHISPER", "Beta Lux")
    check(RI.raiderFrame and RI.raiderFrame:IsShown(), "Fenster fehlt")
    seen(w, "sound", "READY_CHECK")
    RI.raiderFrame.rows[1].btn:Click()
    w:advance(1)
    seen(w, "comm", "^WHISPER Beta Lux RINVR Anna Sturmwind")
    w:receive("RINVA\tinvited", "WHISPER", "Beta Lux")
    seen(w, "print", "Beta Lux hat dich eingeladen")
    w:advance(30)
    notSeen(w, "print", "Keine Antwort")
    notSeen(w, "print", "lädt für")
    noErrors(w)
end)

test("Raider: nicht eingeplant – nur eine Zeile im Chat, der Knopf geht trotzdem", function()
    local w = Raider()
    w:receive("RINVO\tBeta Lux\tBarrow Deeps\t0", "GUILD", "Beta Lux")
    w:advance(25)
    seen(w, "print", "Beta Lux lädt für „Barrow Deeps“ ein")
    notSeen(w, "sound")
    equal(w.ns.RaidInvite:ButtonText(), "Einladen lassen")
    w:slash("/ea einladung")
    w:advance(30)
    seen(w, "comm", "^WHISPER Beta Lux RINVR")
    seen(w, "print", "Keine Antwort von Beta Lux")
    w:receive("RINVC", "GUILD", "Beta Lux")
    equal(w.ns.RaidInvite:ButtonText(), nil)
    noErrors(w)
end)

test("Raider: Schalter aus – Zeile statt Fenster; in einer Gruppe erst verlassen", function()
    local w = Raider({ group = true, party = { "Carl Kupfer" } })
    w:receive("RINVO\tBeta Lux\tBarrow Deeps\t1", "WHISPER", "Beta Lux")
    seen(w, "print", "Beta Lux lädt")
    w:slash("/ea einladung")
    w:advance(1)
    seen(w, "print", "erst die Gruppe verlassen")
    notSeen(w, "comm", "RINVR")
    local w2 = Raider()
    w2.ns.SetOpt("raidInvite", false)
    w2:receive("RINVO\tBeta Lux\tBarrow Deeps\t1", "WHISPER", "Beta Lux")
    seen(w2, "print", "Beta Lux lädt")
    check(not w2.ns.RaidInvite.raiderFrame, "Fenster trotz Schalter aus")
    noErrors(w)
    noErrors(w2)
end)

test("Raider: zwei Raids gleichzeitig – eingeplanter zuerst, sonst Auswahl", function()
    local w = Raider()
    local RI = w.ns.RaidInvite
    w:receive("RINVO\tBeta Lux\tRaid A\t0", "GUILD", "Beta Lux")
    w:receive("RINVO\tCarl Kupfer\tRaid B\t0", "GUILD", "Carl Kupfer")
    RI:Request()
    w:advance(1)
    notSeen(w, "comm", "RINVR")
    check(RI.raiderFrame:IsShown() and RI.raiderFrame.rows[2]:IsShown(), "Auswahl fehlt")
    w:receive("RINVO\tCarl Kupfer\tRaid B\t1", "WHISPER", "Carl Kupfer")
    RI:Request()
    w:advance(1)
    seen(w, "comm", "^WHISPER Carl Kupfer RINVR")
    noErrors(w)
end)

test("Raider: Fremder außerhalb der Gilde kann kein Fenster öffnen", function()
    local w = Raider()
    w:receive("RINVO\tXaver Fremd\tFalle\t1", "WHISPER", "Xaver Fremd")
    check(not w.ns.RaidInvite.raiderFrame, "Fenster von Fremdem")
    equal(#w.ns.RaidInvite:Leads(), 0)
end)

test("Raid-Einladung: Reiter Raid, Raidgruppen und Start zeigen die Knöpfe", function()
    local w = Leitung()
    w.ns.UI:Show("raid")
    w:advance(1)
    equal(w.ns.UI.panels.raid.raidInvite:GetText(), "Einladungen öffnen")
    w.ns.UI.panels.raid.raidInvite:Click()
    w.ns.UI:Show("raidgruppen")
    w:advance(1)
    equal(w.ns.UI.panels.raidgruppen.openInvites:GetText(), "Einladungen schließen")
    local r = Raider()
    r.ns.UI:Show("start")
    check(not r.ns.UI.panels.start.raidInvite:IsShown(), "Knopf ohne Einladung")
    r:receive("RINVO\tBeta Lux\tRaid A\t0", "GUILD", "Beta Lux")
    r:advance(1)
    check(r.ns.UI.panels.start.raidInvite:IsShown(), "Knopf fehlt")
    check(r.ns.UI.panels.start.raidLine:GetText():find("Beta Lux lädt ein", 1, true), "Zeile neben dem Knopf")
    r:receive("RINVC", "GUILD", "Beta Lux")
    r:advance(1)
    check(not r.ns.UI.panels.start.raidInvite:IsShown(), "Knopf noch da")
    check(r.ns.UI.panels.start.raidLine:GetText():find("Raids starten", 1, true), "Raidzeiten fehlen wieder")
    noErrors(w)
    noErrors(r)
end)
