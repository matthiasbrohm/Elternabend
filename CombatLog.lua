-- Elternabend: Kampflog für Warcraft Logs
--
-- Läuft der Raid-Bericht, schaltet das Addon das Kampflog des Spiels ein (wie /combatlog, mit erweitertem
-- Kampflog) und mit dem Ende des Raid-Berichts wieder aus. Die Datei Logs/WoWCombatLog.txt im WoW-Ordner lädt
-- man danach mit dem Uploader von Warcraft Logs hoch – hochladen kann ein Addon nicht. Es reicht, wenn einer im
-- Raid loggt: Der Bericht enthält alle Spieler. Darum loggt automatisch nur die Raidleitung (Gruppenleiter);
-- wer die Leitung im Raid übernimmt, loggt ab da mit. Alle anderen nur von Hand: /ea log (z. B. als Reserve).
-- Abschalten: Haken unter Raid » Webseite.
local _, ns = ...

local CL = {}
ns.CombatLog = CL

function CL:Available()
    return type(LoggingCombat) == "function"
end

-- Loggt automatisch: wer die Gruppe leitet (allein: man selbst)
function CL:IsLogger()
    if not IsInGroup() then return true end
    return UnitIsGroupLeader("player") and true or false
end

function CL:IsOn()
    return self:Available() and LoggingCombat() and true or false
end

-- Kampflog an oder aus. auto = vom Raid-Bericht eingeschaltet (dann schaltet das Addon es mit ihm auch wieder aus);
-- von Hand (/ea log) eingeschaltet bleibt es an, bis man es selbst ausschaltet.
function CL:Set(on, auto)
    if not self:Available() then return false end
    if on then
        -- Erweitertes Kampflog braucht Warcraft Logs für die volle Auswertung
        if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "advancedCombatLogging", "1")
        elseif SetCVar then pcall(SetCVar, "advancedCombatLogging", "1") end
        LoggingCombat(true)
    else
        LoggingCombat(false)
    end
    ns.db.combatLogOurs = (on and auto) and true or nil
    return true
end

local UPLOAD = "Jetzt die Datei Logs/WoWCombatLog.txt im WoW-Ordner mit dem Uploader von Warcraft Logs hochladen – " ..
    "den Link zum Log kann die Leitung im Raidplaner beim Raid eintragen."

-- Raid-Bericht läuft und man leitet die Gruppe → Kampflog an. Raid-Bericht beendet → aus, aber nur wenn das Addon
-- es eingeschaltet hat. Gibt man die Leitung mitten im Raid ab, läuft das Log bis zum Ende weiter (keine Lücke).
function CL:Follow()
    if not ns.db or ns.db.settings.combatLog == false or not self:Available() then return end
    if ns.Web:IsRunning() then
        if self:IsLogger() and not self:IsOn() and self:Set(true, true) then
            ns.Print("Kampflog für Warcraft Logs läuft – es endet mit dem Raid-Bericht.")
        end
    elseif ns.db.combatLogOurs and self:IsOn() then
        self:Set(false)
        ns.Print("Kampflog beendet. " .. UPLOAD)
    elseif ns.db.combatLogOurs then
        ns.db.combatLogOurs = nil
    end
end

-- /ea log: von Hand an oder aus
function CL:Toggle()
    if not self:Available() then
        ns.Print("Dein Client kann das Kampflog nicht per Addon schalten – im Chat /combatlog eingeben.")
        return
    end
    local on = not self:IsOn()
    self:Set(on)
    ns.Print(on and "Kampflog für Warcraft Logs läuft. Mit /ea log wieder ausschalten." or ("Kampflog beendet. " .. UPLOAD))
    ns:Fire("SESSION_UPDATE")
end

ns:Listen("SESSION_UPDATE", function() CL:Follow() end)
ns:On("PARTY_LEADER_CHANGED", function() CL:Follow() end)
ns:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, function() CL:Follow() end) end)
