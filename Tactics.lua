-- Elternabend Raid: Taktikbilder
--
-- Die Bilder liegen als TGA im Ordner Taktik/ und stehen in Taktik.lua; beides
-- erzeugt Taktik-Werkstatt/taktik-bilder.py. Ein Addon kann keine Bilder aus dem
-- Internet laden oder verschicken: „Dem Raid zeigen“ sendet deshalb nur die ID,
-- und jeder öffnet das Bild aus seinem eigenen Addon-Ordner.
local ADDON, ns = ...

local Tactics = {}
ns.Tactics = Tactics

function Tactics:All()
    return ns.TACTICS or {}
end

-- Dungeon-Taktiken: nur Text, ohne Bild (DungeonTaktik.lua)
function Tactics:Dungeons()
    return ns.DUNGEON_TACTICS or {}
end

-- Die Dungeons (Reihenfolge nach Stufe) und die Bosse eines Dungeons
function Tactics:DungeonList()
    return ns.DUNGEON_LIST or {}
end

function Tactics:ForDungeon(key)
    local out = {}
    for _, t in ipairs(self:Dungeons()) do
        if t.dungeon == key then table.insert(out, t) end
    end
    return out
end

-- Steht man gerade in einem der Dungeons? Vergleicht den Namen der Instanz (deutscher Client) – sonst nil
function Tactics:CurrentDungeon()
    local inInstance, kind = IsInInstance()
    if not inInstance or kind ~= "party" then return nil end
    local name = (GetInstanceInfo() or ""):lower()
    if name == "" then return nil end
    for _, d in ipairs(self:DungeonList()) do
        if d.name:lower() == name then return d.key end
    end
    -- Flügel und Teile: „Scharlachrotes Kloster“ → erster Flügel, „Schwarzfelsspitze“ → Untere Schwarzfelsspitze
    for _, d in ipairs(self:DungeonList()) do
        if d.name:lower():find(name, 1, true) then return d.key end
    end
end

function Tactics:IsDungeon(t)
    return t ~= nil and t.file == nil
end

function Tactics:Get(id)
    for _, t in ipairs(self:All()) do
        if t.id == id then return t end
    end
    for _, t in ipairs(self:Dungeons()) do
        if t.id == id then return t end
    end
end

function Tactics:Path(t)
    return "Interface\\AddOns\\" .. ADDON .. "\\" .. t.file
end

-- Bild so groß wie möglich in den Rahmen einpassen, Seitenverhältnis bleibt
function Tactics:Fit(texture, t, maxWidth, maxHeight)
    local scale = math.min(maxWidth / t.width, maxHeight / t.height)
    texture:SetTexture(self:Path(t))
    texture:SetTexCoord(0, t.width / t.texWidth, 0, t.height / t.texHeight)
    texture:SetSize(t.width * scale, t.height * scale)
end

function Tactics:ShowToRaid(t)
    if not IsInGroup() then
        ns.Print("Du bist in keiner Gruppe.")
        return
    end
    if not ns.IsTrusted(ns.UnitFullName("player")) then
        ns.Print("Nur die Gruppenleitung bzw. Raidleitung und Assistenten können eine Taktik zeigen.")
        return
    end
    ns.Comm:Send("TAKTIK", t.id)
    ns.Print("Taktik „" .. t.boss .. "“ wird allen mit Addon gezeigt.")
end

ns.Comm.handlers.TAKTIK = function(sender, parts)
    if not ns.IsTrusted(sender) then return end
    local t = Tactics:Get(parts[2])
    if not t then
        ns.Print(ns.ShortName(sender) .. " zeigt eine Taktik, die deine Addon-Version noch nicht kennt – bitte das Addon aktualisieren.")
        return
    end
    ns.UI:ShowTactic(t, ns.ShortName(sender))
end
