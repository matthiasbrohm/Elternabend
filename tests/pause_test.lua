-- Raid-Pause: Ende kommt sofort an (an der Warteschlange vorbei, notfalls über die Chatzeile), „Weiter geht's!“ nur kurz

local function Raid(lead, assist)
    local w = login({ guild = "Elternabend", raid = true, leader = lead })
    w:advance(30)
    local ns = w.ns
    local me = ns.UnitFullName("player")
    -- Beta Lux leitet (oder ich), Carl Kupfer ist Assistent
    ns.UnitFullName = function(u)
        if u == "player" then return me end
        return ({ raid1 = lead and me or "Beta Lux", raid2 = "Carl Kupfer", raid3 = not lead and me or nil })[u]
    end
    w.env.GetRaidRosterInfo = function(i)
        return "x", i == 1 and 2 or (i == 2 or (i == 3 and assist)) and 1 or 0
    end
    w:clear()
    return w
end

test("Pause: „Beenden“ überholt eine volle Warteschlange", function()
    local w = Raid(true)
    local ns = w.ns
    ns.Pause:Start(5)
    w:advance(1)
    seen(w, "comm", "PAUSE 300")
    -- Viel los in der Gruppe: 30 Nachrichten warten
    for i = 1, 30 do ns.Comm:Send("TEST", tostring(i)) end
    w:clear()
    ns.Pause:End()
    w:advance(0.2)
    seen(w, "comm", "PAUSEEND")
    notSeen(w, "comm", "TEST 30")
    noErrors(w)
end)

test("Pause: Chatzeile der Leitung schließt sofort, „Weiter geht's!“ verschwindet nach 5 Sekunden", function()
    local w = Raid(false)
    local P = w.ns.Pause
    w:receive("PAUSE\t300", "RAID", "Beta Lux")
    check(P:IsRunning(), "Pause läuft nicht")
    check(P.frame:IsShown(), "Fenster fehlt")
    -- Nur die Chatzeile kommt an (Addon-Nachricht steckt noch fest)
    w:fire("CHAT_MSG_RAID_WARNING", "[Elternabend] Pause vorbei – weiter geht's!", "Beta Lux")
    check(not P:IsRunning(), "Pause läuft noch")
    check(P.frame:IsShown() and P.frame.close:IsShown(), "„Weiter geht's!“ mit OK fehlt")
    w:advance(6)
    check(not P.frame:IsShown(), "Fenster nach 6 Sekunden noch offen")
    -- Fremde dürfen die Pause nicht beenden
    w:receive("PAUSE\t300", "RAID", "Beta Lux")
    w:fire("CHAT_MSG_RAID", "[Elternabend] Pause vorbei – weiter geht's!", "Greta Glutherz")
    check(P:IsRunning(), "Fremder hat die Pause beendet")
    -- OK schließt sofort
    w:receive("PAUSEEND", "RAID", "Beta Lux")
    P.frame.close:Click()
    check(not P.frame:IsShown(), "OK schließt nicht")
    noErrors(w)
end)

test("Pause: Assistenten können sie nicht beenden, auch nicht mit älterer Addon-Version", function()
    local w = Raid(false)
    local P = w.ns.Pause
    w:receive("PAUSE\t300", "RAID", "Carl Kupfer")
    check(P:IsRunning(), "Assistent darf starten")
    w:receive("PAUSEEND", "RAID", "Carl Kupfer")
    check(P:IsRunning(), "Assistent hat beendet")
    w:fire("CHAT_MSG_RAID_WARNING", "[Elternabend] Pause vorbei – weiter geht's!", "Carl Kupfer")
    check(P:IsRunning(), "Chatzeile des Assistenten hat beendet")
    w:receive("PAUSE\t1", "RAID", "Carl Kupfer")
    check(P:Left() > 200, "Assistent hat gekürzt")
    w:receive("PAUSE\t420", "RAID", "Carl Kupfer")
    check(P:Left() > 400, "Assistent darf verlängern")
    w:receive("PAUSEEND", "RAID", "Beta Lux")
    check(not P:IsRunning(), "Leiter kann nicht beenden")
    noErrors(w)
end)

test("Pause: als Assistent oder Mitglied kein „Beenden“ und kein /ea weiter", function()
    for _, assist in ipairs({ true, false }) do
        local w = Raid(false, assist)
        local P = w.ns.Pause
        w:receive("PAUSE\t300", "RAID", "Beta Lux")
        check(not P.frame.stop:IsShown(), "„Beenden“ sichtbar")
        equal(P.frame.more:IsShown() and true or false, assist)
        w:clear()
        P:End()
        P:Start(1)
        w:advance(1)
        check(P:Left() > 200, "Pause beendet oder gekürzt")
        notSeen(w, "comm", "PAUSE")
        noErrors(w)
    end
    local w = Raid(true)
    w.ns.Pause:Start(5)
    check(w.ns.Pause.frame.stop:IsShown(), "Leiter sieht „Beenden“ nicht")
end)
