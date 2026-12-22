-- Elternabend: Fenster „Meine Rollen“
-- Für jeden eigenen Charakter in der Gilde: Hauptrolle und was er notfalls auch spielen kann.
-- Klick auf eine Rolle: aus, Hauptrolle, kann auch, aus. Es gibt nur eine Hauptrolle; wer eine neue
-- wählt, behält die alte als „kann auch“. Rollen, die die Klasse nicht kann, sind ausgegraut.
-- Die Angaben reisen mit dem Profil durch die Gilde (Profile:SetCharRole) und gehen mit der Klassenliste
-- an die Webseite.
local _, ns = ...
local T = ns.Theme
local UI = ns.UI

local ROW_H = 30
local MAX_ROWS = 10

local function ClassHex(classFile)
    local color = classFile and RAID_CLASS_COLORS[classFile]
    return color and color.colorStr or T.hex.cream
end

-- Eigene Charaktere in dieser Gilde (sonst alle eigenen): der aktuelle zuerst, dann Main, dann nach Stufe
function UI:MyRoleChars()
    local guild = IsInGuild() and GetGuildInfo("player") or nil
    local me = ns.PlayerKey()
    local list = {}
    for key, c in pairs(ns.db.myChars or {}) do
        if not guild or c.guild == guild then
            table.insert(list, { key = key, name = c.name, classFile = c.classFile, class = c.class, level = c.level or 0 })
        end
    end
    if me and #list == 0 then
        local class, classFile = UnitClass("player")
        table.insert(list, { key = me, name = ns.UnitFullName("player"), classFile = classFile, class = class, level = UnitLevel("player") })
    end
    table.sort(list, function(a, b)
        if (a.key == me) ~= (b.key == me) then return a.key == me end
        if (a.key == ns.db.myMain) ~= (b.key == ns.db.myMain) then return a.key == ns.db.myMain end
        if a.level ~= b.level then return a.level > b.level end
        return a.key < b.key
    end)
    return list
end

-- Zustand einer Rolle beim Charakter: "main", "also" oder nil
local function State(key, role)
    local main, also = ns.Profile.ParseRoles(ns.Profile.MyCharRoles()[key])
    if main == role then return "main" end
    if also and also[role] then return "also" end
    return nil
end

-- Klick auf eine Rolle: aus → Hauptrolle → kann auch → aus
function UI:CycleCharRole(key, role)
    local P = ns.Profile
    local main, also = P.ParseRoles(P.MyCharRoles()[key])
    also = also or {}
    local st = State(key, role)
    if st == nil then
        -- neue Hauptrolle; die alte bleibt als „kann auch“
        if main then also[main] = true end
        also[role] = nil
        main = role
    elseif st == "main" then
        -- Hauptrolle wird „kann auch“; nächste „kann auch“-Rolle rückt nach (sonst bleibt sie Hauptrolle)
        local nxt
        for _, r in ipairs(P.CHAR_ROLES) do if also[r] and not nxt then nxt = r end end
        if nxt then
            also[nxt] = nil
            also[role] = true
            main = nxt
        else
            -- einzige Rolle: als „kann auch“ geht nicht ohne Hauptrolle – also aus
            main = nil
        end
    else
        also[role] = nil
    end
    P:SetCharRole(key, main, also)
end

function UI:ShowRoles()
    local f = self.rolesFrame
    if not f then
        f = CreateFrame("Frame", "ElternabendMeineRollen", UIParent, "BackdropTemplate")
        f:SetSize(520, 150)
        f:SetFrameStrata("DIALOG")
        f:SetToplevel(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetPoint("CENTER", 0, 60)
        T.Backdrop(f, T.colors.navy, 0.97, 0.8)
        tinsert(UISpecialFrames, "ElternabendMeineRollen")
        f.kicker = T.Text(f, "kicker")
        f.kicker:SetPoint("TOPLEFT", 16, -14)
        f.kicker:SetText("ELTERNABEND · MEINE ROLLEN")
        f.title = T.Text(f, "navActive")
        f.title:SetPoint("TOPLEFT", f.kicker, "BOTTOMLEFT", 0, -6)
        f.title:SetText("Was kannst du spielen?")
        f.hint = T.Text(f, "muted")
        f.hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
        f.hint:SetPoint("RIGHT", -16, 0)
        f.hint:SetText("Klick auf eine Rolle: aus, dann " .. T.Hex("goldBright", "Hauptrolle") .. " " .. ns.Profile.STAR .. ", dann "
            .. T.Hex("green", "kann auch +") .. ", dann wieder aus. Die Gilde sieht es in der Gildenliste und bei der Gruppensuche, die Webseite schlägt es bei der Anmeldung vor.")
        f.close = T.Button(f, "Fertig", 100, "primary")
        f.close:SetPoint("BOTTOMRIGHT", -16, 14)
        f.close:SetScript("OnClick", function() f:Hide() end)
        f.rows = {}
        for i = 1, MAX_ROWS do
            local row = CreateFrame("Frame", nil, f)
            row:SetHeight(ROW_H)
            row:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", 0, -10 - (i - 1) * ROW_H)
            row:SetPoint("RIGHT", -16, 0)
            row.name = T.Text(row, "body")
            row.name:SetPoint("LEFT")
            row.name:SetWidth(170)
            row.name:SetWordWrap(false)
            row.buttons = {}
            local prev
            for _, role in ipairs(ns.Profile.CHAR_ROLES) do
                local b = T.Button(row, "", 98)
                b:SetHeight(24)
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", row.name, "RIGHT", 8, 0) end
                b:SetScript("OnClick", function()
                    if row.key then
                        UI:CycleCharRole(row.key, role)
                        UI:RefreshRoles()
                    end
                end)
                b:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:AddLine(ns.Profile.ROLE_LABEL[role])
                    GameTooltip:AddLine("Klick: aus, Hauptrolle, kann auch, aus", 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", GameTooltip_Hide)
                row.buttons[role] = b
                prev = b
            end
            f.rows[i] = row
        end
        self.rolesFrame = f
    end
    self:RefreshRoles()
    f:Show()
    f:Raise()
end

function UI:RefreshRoles()
    local f = self.rolesFrame
    if not f then return end
    local P = ns.Profile
    local chars = self:MyRoleChars()
    local n = math.min(#chars, MAX_ROWS)
    for i, row in ipairs(f.rows) do
        local c = chars[i]
        row.key = c and c.key
        row:SetShown(c ~= nil)
        if c then
            row.name:SetText("|c" .. ClassHex(c.classFile) .. (ns.ShortName(c.name) or c.key) .. "|r"
                .. ((c.level or 0) > 0 and T.Hex("muted", "  " .. c.level) or ""))
            for _, role in ipairs(P.CHAR_ROLES) do
                local b = row.buttons[role]
                local can = P.CanPlay(c.classFile, role) or State(c.key, role) ~= nil
                local st = State(c.key, role)
                local icon = "|T" .. P.ROLE_ICON[role] .. ":14:14:0:0:64:64:5:59:5:59|t "
                if st == "main" then
                    b:SetText(icon .. T.Hex("goldBright", P.ROLE_LABEL[role]) .. " " .. P.STAR)
                elseif st == "also" then
                    b:SetText(icon .. T.Hex("green", P.ROLE_LABEL[role] .. " +"))
                else
                    b:SetText(T.Hex("muted", P.ROLE_LABEL[role]))
                end
                b:SetSelected(st == "main")
                if can then b:Enable() else b:Disable() end
            end
        end
    end
    f:SetHeight(110 + f.hint:GetStringHeight() + n * ROW_H + 40)
end

ns:Listen("PROFILE_UPDATE", function() if UI.rolesFrame and UI.rolesFrame:IsShown() then UI:RefreshRoles() end end)

-- „Willst du raiden?“ ---------------------------------------------------------------------------
-- Kleines Fenster, das einmal fragt: wer 60 ist, nach dem Einloggen; sonst, sobald er 60 wird. Schließen ohne Antwort zählt als gefragt – ändern oder
-- nachholen geht jederzeit unter Gilde » Spielzeiten. Gefiltert wird danach in der Auswertung.
function UI:AskRaidWish()
    local P = ns.Profile
    local f = self.wishFrame
    if not f then
        f = CreateFrame("Frame", "ElternabendRaidfrage", UIParent, "BackdropTemplate")
        f:SetSize(420, 152)
        f:SetPoint("CENTER", 0, 160)
        f:SetFrameStrata("DIALOG")
        f:SetToplevel(true)
        f:EnableMouse(true)
        T.Backdrop(f, T.colors.navy, 0.97, 0.8)
        tinsert(UISpecialFrames, "ElternabendRaidfrage")
        f.kicker = T.Text(f, "kicker")
        f.kicker:SetPoint("TOPLEFT", 18, -14)
        f.kicker:SetText("ELTERNABEND · KURZE FRAGE")
        f.title = T.Text(f, "navActive")
        f.title:SetPoint("TOPLEFT", f.kicker, "BOTTOMLEFT", 0, -6)
        f.title:SetText("Willst du raiden?")
        f.hint = T.Text(f, "muted")
        f.hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
        f.hint:SetPoint("RIGHT", -18, 0)
        f.hint:SetText("Hilft uns bei der Planung und verpflichtet dich zu nichts. Die Gilde sieht deine Antwort; ändern kannst du sie unter Gilde » Spielzeiten.")
        f.buttons = {}
        for i, w in ipairs(P.WISHES) do
            local b = T.Button(f, w.label, 122)
            b:SetPoint("BOTTOMLEFT", 18 + (i - 1) * 131, 16)
            b:SetScript("OnClick", function()
                P:SetWish(i)
                f:Hide()
                ns.Print("Danke! Willst du raiden: " .. w.label .. ".")
            end)
            f.buttons[i] = b
        end
        f.close = T.Button(f, "X", 26)
        f.close:SetPoint("TOPRIGHT", -10, -10)
        f.close:SetScript("OnClick", function() f:Hide() end)
        self.wishFrame = f
    end
    P.Me().wishAsked = true
    f:Show()
    f:Raise()
end

-- Erst fragen, wenn Ruhe ist: nicht im Kampf und nicht in einer Instanz
local function AskWhenQuiet()
    if not ns.Profile:ShouldAskWish() then return end
    if InCombatLockdown() or (IsInInstance and IsInInstance()) then
        C_Timer.After(60, AskWhenQuiet)
        return
    end
    if ns.Opt("wishOpen") then
        UI:AskRaidWish()
    else
        ns.Profile.Me().wishAsked = true
        ns.Print("Willst du raiden? Antworten kannst du unter Gilde » Spielzeiten (/ea spielzeiten).")
    end
end
ns:Listen("INIT", function() C_Timer.After(45, AskWhenQuiet) end)
ns:On("PLAYER_LEVEL_UP", function(level)
    -- etwas warten: Erst einmal feiern
    if ns.Profile:ShouldAskWish(level) then C_Timer.After(30, AskWhenQuiet) end
end)
