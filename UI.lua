-- Elternabend Raid: Oberfläche (Hauptfenster mit Reitern, Textdialog, Minimap-Button)
local _, ns = ...
local T = ns.Theme

local UI = { panels = {}, tabs = {}, subTabs = {}, viewTabs = {}, lastSub = {}, lastView = {} }
ns.UI = UI

local ROW_H = 22
local TABS = {
    { key = "start", label = "Start" },
    { key = "mitglieder", label = "Gilde" },
    { key = "kalender", label = "Kalender" },
    { key = "gruppen", label = "Gruppen", home = true }, -- home: nur für Charaktere in der Gilde
    { key = "raid", label = "Raid", guests = true }, -- Gilde – und Gäste, solange sie in der Gruppe sind
    { key = "gildenbank", label = "Handel", home = true, first = "markt" }, -- first: öffnet beim ersten Mal den Gildenmarkt
    { key = "pinnwand", label = "Pinnwand", home = true },
    { key = "leitung", label = "Leitung", lead = true }, -- Leitung – und wer einladen darf (nur „Anfragen“)
}
-- Unterreiter von „Raid“: eigene Leiste unter der Kopfzeile
local RAID_TABS = {
    { key = "raid", label = "Übersicht" },
    { key = "sr", label = "Beute" },
    { key = "taktik", label = "Taktik" },
    { key = "web", label = "Webseite" }, -- Raid einfügen und Raid-Bericht: Gildenleitung und Raidleitung
}
local IN_RAID_GROUP = { raid = true, raidgruppen = true, abstimmung = true, sr = true, loot = true, history = true, taktik = true, web = true }
-- Ansichten innerhalb eines Unterreiters: rechts in der Unterleiste umschaltbar
local VIEW_SETS = {
    { owner = "raid", views = { { key = "raid", label = "Übersicht" }, { key = "raidgruppen", label = "Raidgruppen" }, { key = "abstimmung", label = "Abstimmung" } } },
    { owner = "sr", views = { { key = "sr", label = "Wunschliste" }, { key = "loot", label = "Plündermeister" }, { key = "history", label = "Vergeben" } } },
}
local VIEW_SET = {}
for _, set in ipairs(VIEW_SETS) do
    for _, v in ipairs(set.views) do VIEW_SET[v.key] = set end
end
-- Unterreiter von „Gruppen“: offene Gesuche (Standard) und die eigene Gruppensuche
local GROUP_TABS = {
    { key = "gruppen", label = "Offene Gruppen" },
    { key = "gruppe", label = "Eigene Gruppe" },
    { key = "dtaktik", label = "Dungeon-Taktik" },
}
local IN_GROUPS = { gruppen = true, gruppe = true, dtaktik = true }
-- Unterreiter von „Gilde“: die Mitgliederliste (Standard) und die Spielzeiten
local GUILD_TABS = {
    { key = "mitglieder", label = "Mitglieder" },
    { key = "spielzeiten", label = "Spielzeiten" },
    { key = "auswertung", label = "Auswertung" },
}
local IN_GUILD = { mitglieder = true, spielzeiten = true, auswertung = true }
-- Unterreiter von „Handel“: alles rund um Gegenstände – Gildenmarkt (Standard beim ersten Öffnen), Gildenbank, Berufe
local PROF_TABS = {
    { key = "markt", label = "Gildenmarkt" },
    { key = "gildenbank", label = "Gildenbank" },
    { key = "berufe", label = "Berufe" },
}
local IN_PROF = { gildenbank = true, markt = true, berufe = true }
-- Unterreiter von „Leitung“: Chronik, Gildenanfragen (Invite) und das Quiz (öffnet sein eigenes Fenster)
local LEAD_TABS = {
    { key = "leitung", label = "Chronik" },
    { key = "gilde", label = "Anfragen" },
    { key = "quiz", label = "Quiz", action = function() ns.Quiz:Open() end },
}
local IN_LEAD = { leitung = true, gilde = true, quiz = true }
-- Welche Unterleiste zu welchem Hauptreiter gehört
local SUB_SETS = {
    { tabs = RAID_TABS, keys = IN_RAID_GROUP, parent = "raid" },
    { tabs = GROUP_TABS, keys = IN_GROUPS, parent = "gruppen" },
    { tabs = GUILD_TABS, keys = IN_GUILD, parent = "mitglieder" },
    { tabs = PROF_TABS, keys = IN_PROF, parent = "gildenbank" },
    { tabs = LEAD_TABS, keys = IN_LEAD, parent = "leitung" },
}
local function SubSet(key)
    for _, set in ipairs(SUB_SETS) do
        if set.keys[key or ""] then return set end
    end
end
local PANEL_TOP, SUBNAV_H = 116, 30

local LOOT_METHODS = {
    master = "Plündermeister", group = "Als Gruppe", freeforall = "Jeder gegen jeden",
    roundrobin = "Reihum", needbeforegreed = "Bedarf vor Gier", personal = "Persönlich",
}

local ROLE_NAMES = { tank = "Tank", heal = "Heiler", dd = "DD" }

local SIGNUP_STATES = {
    ok = { "Dabei", "green" },
    bench = { "Ersatzbank", "orange" },
    declined = { "Abgemeldet", "red" },
    unplanned = { "Nicht angemeldet", "muted" },
    missing = { "Fehlt noch", "red" },
    benchMissing = { "Ersatzbank", "dim" },
    maybe = { "Vielleicht", "orange" },
    maybeMissing = { "Vielleicht", "dim" },
}

-- Klassennamen aus dem Raidplaner (deutsch oder englisch) für die Klassenfarbe
local CLASS_FILES = {
    krieger = "WARRIOR", warrior = "WARRIOR", paladin = "PALADIN", ["jäger"] = "HUNTER", hunter = "HUNTER",
    schurke = "ROGUE", rogue = "ROGUE", priester = "PRIEST", priest = "PRIEST", schamane = "SHAMAN",
    shaman = "SHAMAN", magier = "MAGE", mage = "MAGE", hexenmeister = "WARLOCK", warlock = "WARLOCK",
    druide = "DRUID", druid = "DRUID",
}

-- Hilfsfunktionen ----------------------------------------------------------
local function ClassHex(classFile)
    local color = classFile and RAID_CLASS_COLORS[classFile]
    return color and color.colorStr or T.hex.cream
end

local function ClassFileFromName(name)
    return name and CLASS_FILES[ns.Lower(strtrim(name))]
end

local function ItemInfo(itemId)
    local name, link, quality, _, _, _, _, _, _, icon = ns.GetItemInfo(itemId)
    return name, link, quality, icon or ns.GetItemIcon(itemId)
end

local function ItemLabel(itemId, fallbackName)
    local name, link = ItemInfo(itemId)
    return link or ("[" .. (fallbackName or name or ("Item " .. itemId)) .. "]")
end

local function ShowItemTooltip(owner, itemId, link)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(link or ("item:" .. itemId))
    GameTooltip:Show()
end

-- Liste mit Spalten in einer dunklen Karte
-- wrap: lange Texte brechen um, die Zeile wird dann höher (jede Spalte braucht dafür eine feste Breite w)
local function CreateList(parent, columns, setup, wrap)
    local panel = T.Panel(parent)
    for _, col in ipairs(columns) do
        if col.label then
            local fs = T.Text(panel, "kicker")
            fs:SetPoint("TOPLEFT", col.x + 8, -9)
            fs:SetText(col.label:upper())
            col.head = fs
        end
    end
    local line = T.GoldLine(panel, 0.5)
    line:SetPoint("TOPLEFT", 8, -24)
    line:SetPoint("TOPRIGHT", -8, -24)

    local sf = T.Scroll(panel)
    sf:SetPoint("TOPLEFT", 8, -28)
    sf:SetPoint("BOTTOMRIGHT", -6, 6)
    local content = sf.content

    local list = { panel = panel, rows = {} }

    local function NewRow(i)
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(ROW_H)
        if wrap and i > 1 then
            row:SetPoint("TOPLEFT", list.rows[i - 1], "BOTTOMLEFT")
        else
            row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        end
        row:SetPoint("RIGHT", content, "RIGHT")
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], 0.10)
        if i % 2 == 0 then
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(1, 1, 1, 0.025)
        end
        row.cols = {}
        for _, col in ipairs(columns) do
            if col.icon then
                local t = row:CreateTexture(nil, "ARTWORK")
                t:SetSize(ROW_H - 4, ROW_H - 4)
                t:SetPoint("LEFT", col.x, 0)
                row.cols[col.key] = t
            else
                local fs = T.Text(row, "small")
                fs:SetPoint("LEFT", col.x, 0)
                if col.w then fs:SetWidth(col.w) else fs:SetPoint("RIGHT", col.right or -4, 0) end
                if not wrap then fs:SetHeight(ROW_H) end
                fs:SetWordWrap(wrap == true)
                row.cols[col.key] = fs
            end
        end
        row:SetScript("OnEnter", function(self)
            if list.onEnter and self.data then list.onEnter(self, self.data) end
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", function(self, button)
            if list.onClick and self.data then list.onClick(self, self.data, button) end
        end)
        if setup then setup(row) end
        return row
    end

    function list:SetData(data, update)
        local total = 0
        for i, d in ipairs(data) do
            local row = self.rows[i] or NewRow(i)
            self.rows[i] = row
            row.data = d
            update(row, d, i)
            row:Show()
            local height = ROW_H
            if wrap then
                for _, col in ipairs(columns) do
                    if not col.icon then height = math.max(height, (row.cols[col.key]:GetStringHeight() or 0) + 8) end
                end
                row:SetHeight(height)
            end
            total = total + height
        end
        for i = #data + 1, #self.rows do
            self.rows[i]:Hide()
            self.rows[i].data = nil
        end
        content:SetHeight(math.max(1, total))
        sf.UpdateThumb()
    end

    return list
end

-- Knöpfe nebeneinander anordnen
UI.CreateList = CreateList

local function Row(parent, x, y, buttons)
    local prev
    for _, b in ipairs(buttons) do
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", x, y) end
        prev = b
    end
end

-- Hauptfenster ---------------------------------------------------------------
-- Fensterbreite; Inhalt = Breite minus 2 × 18 Rand
local WIN_W = 1120
local CONTENT_W = WIN_W - 36
UI.CONTENT_W, UI.ROW_H = CONTENT_W, ROW_H
local SCALE_MIN, SCALE_MAX = 60, 120 -- Fenstergröße in Prozent (darunter wird die Schrift unlesbar)

-- Fenstergröße in Prozent (Einstellung, /ea größe, Strg + Mausrad)
function UI:WindowScale()
    local s = ns.db and ns.db.settings
    local v = tonumber(s and s.windowScale) or 100
    return math.max(SCALE_MIN, math.min(SCALE_MAX, math.floor(v + 0.5)))
end

function UI:SetWindowScale(percent)
    percent = math.max(SCALE_MIN, math.min(SCALE_MAX, math.floor((tonumber(percent) or 100) / 5 + 0.5) * 5))
    ns.db.settings.windowScale = percent
    self:ApplyWindowScale()
    if self.optionsDialog and self.optionsDialog:IsShown() then self.optionsDialog:Refresh() end
end

-- Eingestellte Größe; auf kleinen Bildschirmen zusätzlich so weit verkleinert, dass das Fenster passt
function UI:ApplyWindowScale()
    local f = self.frame
    if not f then return end
    local scale = self:WindowScale() / 100
    local screenW = UIParent:GetWidth()
    if screenW and screenW > 0 and screenW < WIN_W * scale + 40 then scale = (screenW - 40) / WIN_W end
    f:SetScale(scale)
end

-- Reiter -> Funktion, die ihn baut (siehe UI:Create)
local PANELS = {
    start = function(self) return self:CreateStartPanel() end,
    raid = function(self) return self:CreateRaidPanel() end,
    sr = function(self) return self:CreateSRPanel() end,
    loot = function(self) return self:CreateLootPanel() end,
    taktik = function(self) return self:CreateTacticPanel("raid") end,
    dtaktik = function(self) return self:CreateTacticPanel("dungeon") end,
    gruppen = function(self) return self:CreateGroupsPanel() end,
    gruppe = function(self) return self.panels.gruppen.own end,
    gilde = function(self) return self:CreateGuildPanel() end,
    mitglieder = function(self) return self:CreateMembersPanel() end,
    pinnwand = function(self) return self:CreateBoardPanel() end,
    berufe = function(self) return self:CreateProfessionsPanel() end,
    notizen = function(self) return self:CreateNotesPanel() end,
    history = function(self) return self:CreateHistoryPanel() end,
    web = function(self) return self:CreateWebPanel() end,
    kalender = function(self) return self:CreateCalendarPanel() end,
    raidgruppen = function(self) return self:CreateRaidGroupsPanel() end,
    abstimmung = function(self) return self:CreateVotePanel() end,
    leitung = function(self) return self:CreateLeadPanel() end,
    spielzeiten = function(self) return self:CreatePlayTimesPanel() end,
    auswertung = function(self) return self:CreateAnalysisPanel() end,
    markt = function(self) return self:CreateMarketPanel() end,
    gildenbank = function(self) return self:CreateGuildBankPanel() end,
}

function UI:Create()
    if self.frame then return end
    local c = T.colors

    local f = CreateFrame("Frame", "ElternabendFrame", UIParent, "BackdropTemplate")
    f:SetSize(WIN_W, 600 + SUBNAV_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    T.Backdrop(f, c.navy, 0.97, 0.6)
    f:Hide()
    tinsert(UISpecialFrames, "ElternabendFrame")

    -- Kopfbereich: Nachthimmel, Wappen, Gildenname, Reiter
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(100)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    -- Strg + Mausrad über dem Kopf: Fenster größer oder kleiner
    header:EnableMouseWheel(true)
    header:SetScript("OnMouseWheel", function(_, delta)
        if IsControlKeyDown() then UI:SetWindowScale(UI:WindowScale() + (delta > 0 and 5 or -5)) end
    end)

    local sky = header:CreateTexture(nil, "BACKGROUND")
    sky:SetAllPoints()
    sky:SetColorTexture(1, 1, 1, 1)
    sky:SetGradient("VERTICAL", CreateColor(c.navy[1], c.navy[2], c.navy[3], 1), CreateColor(c.skyBottom[1], c.skyBottom[2], c.skyBottom[3], 1))
    T.Stars(header, 70)

    -- Gildenwappen; der goldene Ring ist schon im Bild
    local ring = header:CreateTexture(nil, "ARTWORK")
    ring:SetSize(70, 70)
    ring:SetPoint("LEFT", 16, 4)
    ring:SetTexture(ns.LOGO)

    local kicker = T.Text(header, "kicker")
    kicker:SetPoint("TOPLEFT", ring, "TOPRIGHT", 16, -4)
    kicker:SetText("ALLIANZ · PVE · WOW FOREVER")
    local title = T.Text(header, "title")
    title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -4)
    title:SetText("Elternabend")

    local close = T.Button(header, "X", 26)
    close:SetPoint("TOPRIGHT", -12, -12)
    close:SetScript("OnClick", function() f:Hide() end)
    local design = T.Button(header, "Design", 70)
    design:SetPoint("RIGHT", close, "LEFT", -8, 0)
    design:SetScript("OnClick", function() UI:ShowSkinPicker() end)
    local options = T.Button(header, "Einstellungen", 110)
    options:SetPoint("RIGHT", design, "LEFT", -8, 0)
    options:SetScript("OnClick", function() UI:ShowOptions() end)
    -- Notizen: ein persönliches Werkzeug, kein Gildeninhalt – darum oben rechts statt als Reiter
    local notes = T.Button(header, "Notizen", 80)
    notes:SetPoint("RIGHT", options, "LEFT", -8, 0)
    notes:SetScript("OnClick", function() UI:ToggleTab("notizen") end)
    self.notesButton = notes

    for _, tab in ipairs(TABS) do
        local b = T.NavButton(header, tab.label)
        -- Reiter mit Unterleiste öffnen den zuletzt benutzten Unterreiter; „Leitung“ ohne Leitungsrechte die Anfragen
        b:SetScript("OnClick", function()
            local key = UI.lastSub[tab.key] or tab.first or tab.key
            if tab.lead and not UI:CanSee(key) then key = "gilde" end
            UI:Show(key)
        end)
        b.badge = T.Badge(b, tab.key == "pinnwand" and "gelb" or tab.key == "gildenbank" and "gruen" or nil)
        b.badge:SetPoint("TOPRIGHT", 4, 2)
        self.tabs[tab.key] = b
    end
    f:HookScript("OnShow", function() UI:UpdateBadges() end)
    self.header = header

    local line = T.GoldLine(f, 0.9)
    line:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")

    -- Unterreiter für den Raid: Übersicht, Soft-Reserve, Plündermeister, Taktik
    local subnav = CreateFrame("Frame", nil, f)
    subnav:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 8, -4)
    subnav:SetPoint("TOPRIGHT", line, "BOTTOMRIGHT", -8, -4)
    subnav:SetHeight(SUBNAV_H)
    for _, set in ipairs(SUB_SETS) do
        for _, tab in ipairs(set.tabs) do
            local b = T.NavButton(subnav, tab.label)
            -- Unterreiter mit Ansichten (Übersicht, Beute) öffnen die zuletzt benutzte Ansicht
            b:SetScript("OnClick", function()
                if tab.action then tab.action() return end -- z. B. Quiz: eigenes Fenster, kein Reiter
                UI:Show(UI.lastView[tab.key] or tab.key)
            end)
            self.subTabs[tab.key] = b
        end
    end
    -- Ansichten rechts in der Unterleiste (z. B. Beute: Soft-Reserve · Plündermeister · Loot)
    self.viewTabs = {}
    for _, set in ipairs(VIEW_SETS) do
        for _, v in ipairs(set.views) do
            local b = T.NavButton(subnav, v.label)
            b:SetScript("OnClick", function() UI:Show(v.key) end)
            b:Hide()
            self.viewTabs[v.key] = b
        end
    end
    -- Rote Plakette an „Eigene Gruppe“: neue Meldungen auf dein Gesuch
    self.subTabs.gruppe.badge = T.Badge(self.subTabs.gruppe, "rot")
    self.subTabs.gruppe.badge:SetPoint("TOPRIGHT", 4, 2)
    -- Grüne Plakette an „Gildenmarkt“: offene Kaufwünsche an meine Angebote
    self.subTabs.markt.badge = T.Badge(self.subTabs.markt, "gruen")
    self.subTabs.markt.badge:SetPoint("TOPRIGHT", 4, 2)
    -- Grüne Plakette an „Gildenbank“ (Offiziere): Anfragen, die auf Freigabe oder Versand warten
    self.subTabs.gildenbank.badge = T.Badge(self.subTabs.gildenbank, "gruen")
    self.subTabs.gildenbank.badge:SetPoint("TOPRIGHT", 4, 2)
    -- Grüne Plakette an „Berufe“: neue Herstellungsaufträge an mich
    self.subTabs.berufe.badge = T.Badge(self.subTabs.berufe, "gruen")
    self.subTabs.berufe.badge:SetPoint("TOPRIGHT", 4, 2)
    -- Rote Plakette an „Anfragen“: wartende Gildenanfragen
    self.subTabs.gilde.badge = T.Badge(self.subTabs.gilde)
    self.subTabs.gilde.badge:SetPoint("TOPRIGHT", 4, 2)
    local subline = T.GoldLine(subnav, 0.35)
    subline:SetPoint("BOTTOMLEFT", 10, -2)
    subline:SetPoint("BOTTOMRIGHT", -10, -2)
    subnav:Hide()
    self.subnav = subnav

    -- Fußzeile mit dem Motto der Gilde
    local quote = T.Text(f, "muted")
    quote:SetPoint("BOTTOMLEFT", 18, 12)
    quote:SetText("„Die Kinder schlafen. Die Helden erwachen.“")
    local site = T.Text(f, "kicker", "RIGHT")
    site:SetPoint("BOTTOMRIGHT", -18, 13)
    site:SetText(ns.WEBSITE:upper() .. "  ·  " .. ns.VERSION)

    self.frame = f
    self:ApplyWindowScale()
    -- Die Reiter mit Unterleiste (Raid, Gruppen, Gilde) beginnen unter ihr
    local below = {}
    for _, set in ipairs(SUB_SETS) do
        for key in pairs(set.keys) do below[key] = true end
    end
    -- Jeder Reiter entsteht erst, wenn er zum ersten Mal gebraucht wird (UI.panels.<Reiter>). Alle 21 auf einmal
    -- hießen: ein spürbarer Ruckler beim ersten Öffnen und Speicher für Reiter, die nie jemand ansieht.
    -- pairs(self.panels) läuft nur über die schon gebauten.
    setmetatable(self.panels, { __index = function(panels, key)
        local build = PANELS[key]
        local p = build and build(self)
        if not p then return nil end -- „Quiz“ hat keinen eigenen Reiter, nur ein Fenster
        rawset(panels, key, p)
        if below[key] then
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", 18, -(PANEL_TOP + SUBNAV_H))
            p:SetPoint("BOTTOMRIGHT", -18, 36)
        end
        return p
    end })
    -- Ausnahme „Gilde“: enthält sichere Knöpfe (Rang ändern), die sich im Kampf nicht anlegen lassen
    local _ = self.panels.mitglieder

    f:SetScript("OnShow", function() UI:Refresh() end)
end

function UI:NewPanel()
    local p = CreateFrame("Frame", nil, self.frame)
    p:SetPoint("TOPLEFT", 18, -PANEL_TOP)
    p:SetPoint("BOTTOMRIGHT", -18, 36)
    p:Hide()
    return p
end

-- Den Plündermeister-Reiter brauchen Plündermeister, Raidleitung und Assistenten,
-- Offiziere und Gildenleitung (immer, z. B. für Rückfragen) – und wer gerade Beute vergibt
function UI:LootTabVisible()
    return self.currentTab == "loot" or ns.IsMasterLooter() or ns.IsTrusted(ns.UnitFullName("player"))
        or self:IsLeader() or ns.Loot.current ~= nil or #ns.Loot.items > 0
end

-- Offiziere und Gildenleitung: dürfen Offiziersnotizen lesen oder haben einen der
-- obersten drei Ränge (Gildenmeister, Gildenleitung, Offizier)
function UI:IsLeader()
    if not IsInGuild() then return false end
    if ns.Members:CanView() then return true end
    local _, _, rankIndex = GetGuildInfo("player")
    return type(rankIndex) == "number" and rankIndex <= 2
end

-- Wer darf einen Reiter sehen? „Invite“ nur, wer in die Gilde einladen darf;
-- „Webseite“ nur Offiziere und Gildenleitung
local TAB_BY_KEY = {}
for _, tab in ipairs(TABS) do TAB_BY_KEY[tab.key] = tab end

function UI:CanSee(key)
    local tab = TAB_BY_KEY[key]
    -- Raid » Webseite (Raid einfügen, Raid-Bericht): Gildenleitung – und wer im Raid Leiter oder Assistent ist
    if key == "web" then return self:IsLeader() or (IsInGroup() and ns.IsTrusted(ns.UnitFullName("player"))) or false end
    -- „Raid“ mit seinen Unterreitern (Beute, Taktik …): für die Gilde – und für Gäste,
    -- solange sie in einer Gruppe oder einem Schlachtzug sind (wir nehmen Gäste mit in den Raid)
    if (tab and tab.guests) or (not tab and IN_RAID_GROUP[key]) then
        return ns.Info:AtHome() or IsInGroup()
    end
    -- Leitung: Chronik und Webseite für Offiziere und Gildenleitung, „Anfragen“ für alle, die einladen dürfen
    if key == "gilde" then return IsInGuild() and CanGuildInvite() and true or false end
    if IN_LEAD[key] then return self:IsLeader() end
    if IN_GROUPS[key] or IN_PROF[key] then return ns.Info:AtHome() end
    if not tab and IN_GUILD[key] then return true end
    if not tab then return true end
    if tab.home then return ns.Info:AtHome() end
    return true
end

-- Hauptreiter in der Leiste: „Leitung“ auch für alle, die einladen dürfen (sie sehen darin nur „Anfragen“)
function UI:TabVisible(tab)
    if tab.lead then return self:IsLeader() or self:CanSee("gilde") end
    return self:CanSee(tab.key)
end

-- Reiter von rechts nach links anordnen; Unterreiter von links, ausgeblendete überspringen
local function SetNavText(b, text)
    if b and b:GetText() ~= text then
        b:SetText(text)
        b:SetWidth(b:GetFontString():GetStringWidth() + 18)
    end
end

function UI:LayoutTabs()
    -- Beute: je nach Lootregel des Raids „Wunschliste“ oder „Soft-Reserve“
    SetNavText(self.viewTabs.sr, ns.Web:LootMode() == "sr" and "Soft-Reserve" or "Wunschliste")
    local prev
    for i = #TABS, 1, -1 do
        local tab = TABS[i]
        local b = self.tabs[tab.key]
        local visible = self:TabVisible(tab)
        b:SetShown(visible)
        b:ClearAllPoints()
        if visible then
            if prev then b:SetPoint("RIGHT", prev, "LEFT", 0, 0) else b:SetPoint("BOTTOMRIGHT", self.header, "BOTTOMRIGHT", -12, 2) end
            prev = b
        end
    end
    prev = nil
    -- In der Unterleiste stehen je nach Reiter die Unterreiter von Raid, Gruppen, Gilde, Handel oder Leitung
    local active = SubSet(self.currentTab) or SUB_SETS[1]
    for _, set in ipairs(SUB_SETS) do
        if set ~= active then
            for _, tab in ipairs(set.tabs) do self.subTabs[tab.key]:Hide() end
        end
    end
    for _, tab in ipairs(active.tabs) do
        local b = self.subTabs[tab.key]
        local visible = self:CanSee(tab.key)
        b:SetShown(visible)
        b:ClearAllPoints()
        if visible then
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 0, 0) else b:SetPoint("LEFT", self.subnav, "LEFT", 0, 0) end
            prev = b
        end
    end
    -- Ansichten rechts (nur im Unterreiter, zu dem sie gehören)
    local vset = VIEW_SET[self.currentTab or ""]
    for _, b in pairs(self.viewTabs) do b:Hide() end
    if vset then
        local right
        for i = #vset.views, 1, -1 do
            local v = vset.views[i]
            local b = self.viewTabs[v.key]
            if v.key ~= "loot" or self:LootTabVisible() then
                b:ClearAllPoints()
                if right then b:SetPoint("RIGHT", right, "LEFT", 0, 0) else b:SetPoint("RIGHT", self.subnav, "RIGHT", 0, 0) end
                b:Show()
                right = b
            end
        end
    end
end

function UI:Show(key)
    self:Create()
    if key and not self:CanSee(key) then
        ns.Print(key == "gilde" and "Die Gildenanfragen (Leitung » Anfragen) sieht nur, wer in die Gilde einladen darf."
            or key == "web" and "Raid » Webseite ist für Offiziere, Gildenleitung und die Raidleitung (Leiter oder Assistent im Raid)."
            or IN_RAID_GROUP[key] and "Den Reiter „Raid“ sehen Charaktere außerhalb der Gilde nur, solange sie in einer Gruppe oder einem Schlachtzug sind."
            or (key == "pinnwand" or IN_PROF[key] or IN_GROUPS[key]) and "Pinnwand, Handel und Gruppensuche gibt es nur für Charaktere in der Gilde."
            or "Dieser Reiter ist nur für Offiziere und Gildenleitung.")
        key = nil
    end
    self.currentTab = key or self.currentTab or "start"
    local set = SubSet(self.currentTab)
    local vset = VIEW_SET[self.currentTab]
    if set then self.lastSub[set.parent] = self.currentTab end
    if vset then self.lastView[vset.owner] = self.currentTab end
    self:LayoutTabs()
    local _ = self.panels[self.currentTab] -- beim ersten Mal jetzt bauen
    for k, panel in pairs(self.panels) do panel:SetShown(k == self.currentTab) end
    for k, b in pairs(self.tabs) do b:SetActive(k == self.currentTab or (set ~= nil and k == set.parent)) end
    for k, b in pairs(self.subTabs) do b:SetActive(k == self.currentTab or (vset ~= nil and k == vset.owner)) end
    for k, b in pairs(self.viewTabs) do b:SetActive(k == self.currentTab) end
    self.subnav:SetShown(set ~= nil)
    self.frame:Show()
    self:Refresh()
    self:UpdateBadges()
end

function UI:Toggle()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end

-- Für die Tastenbelegung: Reiter öffnen; ist er schon offen, das Fenster schließen
function UI:ToggleTab(key)
    if self.frame and self.frame:IsShown() and self.currentTab == key then
        self.frame:Hide()
    else
        self:Show(key)
    end
end

BINDING_NAME_ELTERNABEND_FENSTER = "Fenster öffnen / schließen"
BINDING_NAME_ELTERNABEND_GILDE = "Reiter Gilde öffnen"
BINDING_NAME_ELTERNABEND_GRUPPEN = "Reiter Gruppen öffnen"
BINDING_NAME_ELTERNABEND_RAID = "Reiter Raid öffnen"
BINDING_NAME_ELTERNABEND_KALENDER = "Reiter Kalender öffnen"
BINDING_NAME_ELTERNABEND_PINNWAND = "Reiter Pinnwand öffnen"
BINDING_NAME_ELTERNABEND_LEITUNG = "Reiter Leitung öffnen (nur Offiziere)"

function UI:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    self:LayoutTabs()
    local panel = self.panels[self.currentTab]
    if panel then panel:Refresh() end
end

-- Mehrere Events kurz hintereinander nur einmal neu zeichnen
function UI:QueueRefresh()
    if self.refreshQueued then return end
    -- Fenster zu: nichts zu zeichnen (beim Öffnen zeichnet UI:Show ohnehin neu)
    if not self.frame or not self.frame:IsShown() then return end
    self.refreshQueued = true
    C_Timer.After(0.1, function()
        UI.refreshQueued = false
        UI:Refresh()
    end)
end

for _, msg in ipairs({ "ROSTER_UPDATE", "SR_UPDATE", "LOOT_UPDATE", "ROLL_UPDATE", "HISTORY_UPDATE", "SESSION_UPDATE", "NOTES_UPDATE", "INFO_UPDATE", "MEMBERS_UPDATE", "JOIN_UPDATE", "PROF_UPDATE",
    "GROUPS_UPDATE", "VOTE_UPDATE", "WISHLIST_UPDATE", "DKP_UPDATE", "ORDERS_UPDATE", "MARKET_UPDATE", "GUILDBANK_UPDATE", "LEVELUP_UPDATE", "READY_UPDATE", "BOARD_UPDATE", "CALENDAR_UPDATE", "GUILDLOG_UPDATE", "PROFILE_UPDATE", "RAIDINVITE_UPDATE" }) do
    ns:Listen(msg, function() UI:QueueRefresh() end)
end

-- Plaketten an Minimap und Reitern – jede Sorte in ihrer Farbe, damit man sie auseinanderhält:
--   rot   = neue Gruppensuchen (Reiter „Gruppen“) und still wartende Gildenanfragen
--   gelb  = neue Zettel an der Pinnwand (Reiter „Pinnwand“)
--   grün  = neue Herstellungsaufträge an mich, noch ohne Antwort (Reiter „Berufe“)
-- An der Minimap sitzen sie an verschiedenen Ecken und können gleichzeitig da sein.
function UI:UpdateBadges()
    local open = self.frame and self.frame:IsShown()
    -- Gruppensuchen: nur neue, die man im Reiter „Gruppen“ noch nicht gesehen hat
    local groups = (open and self.currentTab == "gruppen") and 0 or ns.Groups:UnseenCount()
    -- an der Minimap zählen auch Gildenanfragen mit, die still warten (Fenster stumm geschaltet)
    local waiting = ns.Recruit:Quiet() and #ns.Recruit.queue or 0
    local notes = (open and self.currentTab == "pinnwand") and 0 or ns.Board:UnreadCount()
    -- Aufträge bleiben markiert, bis man sie annimmt oder ablehnt; nur im Reiter selbst ist die Plakette weg
    local orders = ns.Orders:NewCount()
    -- Gildenmarkt: offene Kaufwünsche an meine Angebote (grün wie die Aufträge)
    local market = (open and self.currentTab == "markt") and 0 or ns.Market:OpenRequestCount()
    local bank = ns.GuildBank:OpenCount()
    if self.subTabs.gildenbank and self.subTabs.gildenbank.badge then self.subTabs.gildenbank.badge:SetCount(bank) end
    if open and self.currentTab == "gildenbank" then bank = 0 end
    local mm = self.minimapButton
    if mm and mm.badge then
        mm.badge:SetCount(groups + waiting)
        mm.badgeBoard:SetCount(notes)
        -- grün am Minimap-Knopf: Aufträge, Kaufwünsche im Gildenmarkt und (Offiziere) Anfragen an die Gildenbank
        mm.badgeOrders:SetCount(orders + market + bank)
    end
    -- Neue Meldungen auf das eigene Gesuch: rot am Unterreiter „Eigene Gruppe“ und am Reiter „Gruppen“
    local applied = (open and self.currentTab == "gruppe") and 0 or ns.Groups:NewApplicants()
    if self.tabs.gruppen and self.tabs.gruppen.badge then self.tabs.gruppen.badge:SetCount(groups + applied) end
    if self.subTabs.gruppe and self.subTabs.gruppe.badge then self.subTabs.gruppe.badge:SetCount(applied) end
    if self.tabs.pinnwand and self.tabs.pinnwand.badge then self.tabs.pinnwand.badge:SetCount(notes) end
    -- „Handel“: Aufträge an mich, Kaufwünsche an meine Angebote und (Offiziere) Anfragen an die Gildenbank
    local ordersShown = (open and self.currentTab == "berufe") and 0 or orders
    if self.tabs.gildenbank and self.tabs.gildenbank.badge then self.tabs.gildenbank.badge:SetCount(ordersShown + market + bank) end
    if self.subTabs.berufe and self.subTabs.berufe.badge then self.subTabs.berufe.badge:SetCount(ordersShown) end
    if self.subTabs.markt and self.subTabs.markt.badge then self.subTabs.markt.badge:SetCount(market) end
    -- Wartende Gildenanfragen (vor allem, wenn das Fenster stumm geschaltet ist)
    local waitingInvites = (open and self.currentTab == "gilde") and 0 or #ns.Recruit.queue
    if self.tabs.leitung and self.tabs.leitung.badge then self.tabs.leitung.badge:SetCount(waitingInvites) end
    if self.subTabs.gilde and self.subTabs.gilde.badge then self.subTabs.gilde.badge:SetCount(waitingInvites) end
end
-- Beim Abgleich kommen viele Meldungen kurz hintereinander: die Plaketten nur einmal neu zählen
function UI:QueueBadges()
    if self.badgesQueued then return end
    self.badgesQueued = true
    C_Timer.After(0.1, function()
        UI.badgesQueued = false
        UI:UpdateBadges()
    end)
end
for _, msg in ipairs({ "GROUPS_UPDATE", "BOARD_UPDATE", "MEMBERS_UPDATE", "RECRUIT_UPDATE", "ORDERS_UPDATE", "MARKET_UPDATE", "GUILDBANK_UPDATE" }) do
    ns:Listen(msg, function() UI:QueueBadges() end)
end
ns:Listen("INIT", function()
    -- Gesuche laufen nach 90 Minuten ab, ohne dass jemand Bescheid sagt
    C_Timer.NewTicker(30, function() UI:UpdateBadges() end)
end)
ns:On("GET_ITEM_INFO_RECEIVED", function() UI:QueueRefresh() end)

-- Reiter: Start (Begrüßung, Gildeninfos, was das Addon kann) -----------------
-- Link zum Kopieren: WoW kann keine Webseiten öffnen, also markieren und Strg+C
local function LinkBox(parent, url, width)
    local eb = T.EditBox(parent, width)
    eb:SetText(url)
    eb:SetCursorPosition(0)
    eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    eb:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    eb:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(url)
            self:HighlightText()
        end
    end)
    return eb
end

-- Textfeld mit Rollbalken (erscheint nur, wenn der Text nicht hineinpasst)
local function ScrollText(card, style, width, spacing)
    local sf = T.Scroll(card)
    local fs = T.Text(sf.content, style)
    fs:SetPoint("TOPLEFT")
    fs:SetWidth(width - 10) -- rechts bleibt Platz für den Regler
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetSpacing(spacing or 3)
    sf.text = fs
    function sf:SetBody(text)
        if self.body ~= text then
            self.body = text
            fs:SetText(text)
            self:SetVerticalScroll(0)
        end
        self.content:SetHeight(math.max(1, fs:GetStringHeight() or 1))
        self.UpdateThumb()
    end
    -- Die Texthöhe steht erst fest, wenn das Feld einmal gezeichnet wurde
    sf:HookScript("OnShow", function(self)
        C_Timer.After(0, function() if self.body then self:SetBody(self.body) end end)
    end)
    return sf
end

local function StartCard(parent, kicker, height)
    local card = T.Panel(parent)
    card:SetHeight(height)
    local k = T.Text(card, "kicker")
    k:SetPoint("TOPLEFT", 16, -12)
    k:SetText(kicker:upper())
    card.kicker = k
    return card
end

function UI:CreateStartPanel()
    local p = self:NewPanel()
    local G = ns.Info.GUILD
    local leftWidth = 440

    -- Willkommen
    -- Unter der Begrüßung steht die Gildeninformation aus dem Spiel (mit Rollbalken, wenn sie länger ist).
    -- Solange sie nicht bekannt ist – oder wer nicht in der Gilde ist –, steht dort der feste Vorstellungstext.
    local welcome = StartCard(p, "Willkommen bei " .. G.name, 170)
    welcome:SetPoint("TOPLEFT")
    welcome:SetWidth(leftWidth)
    p.hello = T.Text(welcome, "heading")
    p.hello:SetPoint("TOPLEFT", welcome.kicker, "BOTTOMLEFT", 0, -4)
    -- Eigene Stufe-60-Prognose (nur für dich, verschwindet auf Stufe 60)
    p.forecast = T.Text(welcome, "muted")
    p.forecast:SetPoint("TOPLEFT", p.hello, "BOTTOMLEFT", 0, -4)
    p.forecast:SetWidth(leftWidth - 32)
    p.forecast:SetWordWrap(false)
    p.about = ScrollText(welcome, "small", leftWidth - 32)
    p.about:SetPoint("TOPLEFT", p.forecast, "BOTTOMLEFT", 0, -6)
    p.about:SetPoint("BOTTOMRIGHT", -16, 34)
    p.about:SetBody(G.about)
    local motto = T.Text(welcome, "muted")
    motto:SetPoint("BOTTOMLEFT", 16, 12)
    motto:SetText(G.motto)

    -- Nachricht des Tages (live aus dem Spiel), ebenfalls mit Rollbalken, wenn sie länger ist
    local motd = StartCard(p, "Nachricht des Tages", 96)
    motd:SetPoint("TOPLEFT", welcome, "BOTTOMLEFT", 0, -10)
    motd:SetWidth(leftWidth)
    p.motdScroll = ScrollText(motd, "body", leftWidth - 32, 2)
    p.motdScroll:SetPoint("TOPLEFT", motd.kicker, "BOTTOMLEFT", 0, -6)
    p.motdScroll:SetPoint("BOTTOMRIGHT", -16, 10)
    -- Wer noch nicht in der Gilde ist, sieht hier stattdessen den Beitritt (Text, Knopf, Kopierfeld)
    p.motd = T.Text(motd, "body")
    p.motd:SetPoint("TOPLEFT", motd.kicker, "BOTTOMLEFT", 0, -6)
    p.motd:SetWidth(leftWidth - 32)
    p.motd:SetHeight(40)
    p.motd:SetJustifyV("TOP")
    p.motd:SetSpacing(2)
    p.motdCard = motd
    -- Noch nicht in der Gilde: ein Klick schickt die Beitrittsanfrage an alle Einladenden
    p.joinBtn = T.Button(motd, "Der Gilde beitreten", 170, "primary")
    p.joinBtn:SetPoint("RIGHT", -16, -6)
    p.joinBtn:SetScript("OnClick", function() ns.Join:Click(false) end)
    -- Nach dem ersten Klick: „Ich bin neu“ (Knopf oben) oder „Ich bin ein Twink“ (dieser Knopf)
    p.joinTwinkBtn = T.Button(motd, "Ich bin ein Twink", 170)
    p.joinTwinkBtn:SetPoint("TOP", p.joinBtn, "BOTTOM", 0, -4)
    p.joinTwinkBtn:SetScript("OnClick", function() ns.Join:Click(true) end)
    p.joinTwinkBtn:Hide()
    -- Notlösung zum Kopieren, falls gerade niemand erreichbar ist: „/w Name ginv“
    p.joinCopy = T.EditBox(motd, leftWidth - 32 - 186)
    p.joinCopy:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
    p.joinCopy:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    p.joinCopy:HookScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(self.value or "")
            self:HighlightText()
        end
    end)
    p.joinCopy:SetPoint("BOTTOMLEFT", 16, 10)
    p.joinCopy:Hide()

    -- Raidzeiten
    local raid = StartCard(p, "Raidzeiten", 66)
    raid:SetPoint("TOPLEFT", motd, "BOTTOMLEFT", 0, -10)
    raid:SetWidth(leftWidth)
    local times = T.Text(raid, "body")
    times:SetPoint("TOPLEFT", raid.kicker, "BOTTOMLEFT", 0, -6)
    times:SetWidth(leftWidth - 32)
    times:SetText(T.Hex("goldBright", G.raidTimes))
    p.raidLine = times
    p.nextRaid = T.Text(raid, "muted")
    p.nextRaid:SetPoint("TOPLEFT", times, "BOTTOMLEFT", 0, -4)
    p.nextRaid:SetWidth(leftWidth - 32)
    p.nextRaid:SetWordWrap(false)
    -- Nur solange jemand für einen Raid einlädt (RaidInvite.lua)
    p.raidInvite = T.Button(raid, "Einladen lassen", 130, "primary")
    p.raidInvite:SetPoint("RIGHT", -16, 0)
    p.raidInvite:SetScript("OnClick", function() ns.RaidInvite:Request() end)
    p.raidInvite:Hide()

    -- Discord und Webseite
    local links = StartCard(p, "Discord & Webseite", 0)
    links:SetPoint("TOPLEFT", raid, "BOTTOMLEFT", 0, -10)
    links:SetPoint("BOTTOMLEFT")
    links:SetWidth(leftWidth)
    local discordLabel = T.Text(links, "small")
    discordLabel:SetPoint("TOPLEFT", 16, -32)
    discordLabel:SetWidth(80)
    discordLabel:SetText("Discord")
    local discord = LinkBox(links, G.discord, leftWidth - 128)
    discord:SetPoint("LEFT", discordLabel, "RIGHT", 8, 0)
    local siteLabel = T.Text(links, "small")
    siteLabel:SetPoint("TOPLEFT", discordLabel, "BOTTOMLEFT", 0, -20)
    siteLabel:SetWidth(80)
    siteLabel:SetText("Webseite")
    local site = LinkBox(links, G.website, leftWidth - 128)
    site:SetPoint("LEFT", siteLabel, "RIGHT", 8, 0)
    local copyHint = T.Text(links, "muted")
    copyHint:SetPoint("TOPLEFT", siteLabel, "BOTTOMLEFT", 0, -16)
    copyHint:SetText("Ins Feld klicken und mit Strg+C kopieren.")

    -- Rechts: Was gerade los ist – mit Sprung in den passenden Reiter
    local now = StartCard(p, "Aktuell", 0)
    now:SetPoint("TOPLEFT", welcome, "TOPRIGHT", 12, 0)
    now:SetPoint("BOTTOMRIGHT")
    local NOW_ROWS = {
        { key = "online", title = "Gilde", button = "Öffnen", tab = "mitglieder" },
        { key = "levelups", title = "Stufenaufstiege", button = "Alle" },
        { key = "calendar", title = "Kalender", button = "Öffnen", tab = "kalender" },
        { key = "board", title = "Pinnwand", button = "Öffnen", tab = "pinnwand" },
        { key = "orders", title = "Aufträge", button = "Öffnen", tab = "berufe" },
        { key = "groups", title = "Gruppen", button = "Öffnen", tab = "gruppen" },
        { key = "bank", title = "Gildenbank", button = "Öffnen", tab = "gildenbank" },
        { key = "away", title = "Elternknopf", button = "An/Aus" },
        { key = "steps", title = "Erste Schritte", button = "Ansehen" }, -- nur solange noch etwas offen ist
    }
    local rowHeight = 46
    p.now = {}
    for i, r in ipairs(NOW_ROWS) do
        local row = CreateFrame("Frame", nil, now)
        row:SetPoint("TOPLEFT", 16, -30 - (i - 1) * rowHeight)
        row:SetPoint("TOPRIGHT", -16, -30 - (i - 1) * rowHeight)
        row:SetHeight(rowHeight)
        local title = T.Text(row, "body")
        title:SetPoint("TOPLEFT", 0, -6)
        title:SetText(T.Hex("goldBright", r.title))
        -- Kurze Zusatzinfo neben der Überschrift (z. B. Anzahl der Gesuche)
        row.extra = T.Text(row, "muted")
        row.extra:SetPoint("LEFT", title, "RIGHT", 10, 0)
        row.text = T.Text(row, "muted")
        row.text:SetPoint("TOPLEFT", 0, -24)
        row.text:SetPoint("TOPRIGHT", -94, -24)
        row.text:SetWordWrap(false)
        local open = T.Button(row, r.button, 86)
        open:SetHeight(22)
        open:SetPoint("RIGHT", 0, 0)
        open:SetScript("OnClick", function()
            if r.key == "away" then
                ns.db.away.showButton = not ns.db.away.showButton
                ns.Print("Elternknopf: " .. (ns.db.away.showButton and "an – er erscheint, sobald du in einer Gruppe bist" or "aus"))
                ns.Away:UpdateButton()
                p:Refresh()
            elseif r.key == "steps" then
                UI:ShowSteps()
            elseif r.key == "levelups" then
                UI:ShowLevelUps()
            else
                UI:Show(r.tab)
            end
        end)
        if i > 1 then
            local line = row:CreateTexture(nil, "ARTWORK")
            line:SetHeight(1)
            line:SetPoint("TOPLEFT")
            line:SetPoint("TOPRIGHT")
            line:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], 0.15)
        end
        p.now[r.key] = row
    end

    function p:RefreshNow()
        -- Gesuche der anderen, neuestes zuerst (die Liste ist schon so sortiert)
        local others = {}
        for _, g in ipairs(ns.Groups:List()) do
            if g ~= ns.Groups.mine then table.insert(others, g) end
        end
        local function Cut(text, max)
            if #text <= max then return text end
            -- nicht mitten in einem Umlaut abschneiden
            return (text:sub(1, max):gsub("[\192-\255][\128-\191]*$", "")) .. "…"
        end
        local m = ns.Groups.mine
        local row = p.now.groups
        if not ns.Info:AtHome() then
            row.extra:SetText("")
            row.text:SetText("Nur für Charaktere in der Gilde.")
        elseif m then
            -- Eigenes Gesuch: wofür, wer noch fehlt, neue Meldungen; daneben die Gesuche der anderen
            local new = 0
            for _, ap in ipairs(ns.Groups:Applicants()) do
                if ap.state == "new" then new = new + 1 end
            end
            -- Neben der Überschrift: neue Meldungen und Gesuche der anderen (dort ist Platz)
            local extra = {}
            if new > 0 then table.insert(extra, T.Hex("goldBright", new == 1 and "1 neue Meldung" or (new .. " neue Meldungen"))) end
            if #others > 0 then table.insert(extra, #others == 1 and "+1 weiteres Gesuch" or ("+" .. #others .. " weitere Gesuche")) end
            row.extra:SetText(table.concat(extra, "  ·  "))
            row.text:SetText(T.Hex("green", "Dein Gesuch: " .. Cut(m.what, 22)) .. "  ·  " .. ns.Groups.NeedText(m.need))
        elseif #others > 0 then
            local g = others[1]
            local name = ns.ShortName(g.leader) or "?"
            name = name:match("^(%S+)") or name
            row.extra:SetText(#others > 1 and (#others .. " offene Gesuche") or "")
            row.text:SetText(T.Hex("cream", name .. ": " .. Cut(g.what, 22)) .. "  ·  " .. ns.Groups.NeedText(g.need))
        else
            row.extra:SetText("")
            row.text:SetText("Gerade sucht niemand eine Gruppe.")
        end

        local unread, open = ns.Board:UnreadCount(), #ns.Board:List()
        p.now.board.extra:SetText(unread > 0 and T.Hex("goldBright", unread == 1 and "1 neuer Zettel" or (unread .. " neue Zettel")) or "")
        p.now.board.text:SetText(not ns.Board:Open() and "Nur für Charaktere in der Gilde."
            or open == 0 and "Noch hängt nichts – heft doch was an."
            or (open == 1 and "1 Zettel hängt an der Pinnwand." or (open .. " Zettel hängen an der Pinnwand.")))

        local home = ns.Info:AtHome()
        local orders = ns.Orders:OpenCount()
        local newOrders = ns.Orders:NewCount()
        p.now.orders.extra:SetText(newOrders > 0 and T.Hex("green", newOrders == 1 and "1 neuer Auftrag" or (newOrders .. " neue Aufträge")) or "")
        p.now.orders.text:SetText(not home and "Nur für Charaktere in der Gilde."
            or orders > 0 and T.Hex("goldBright", orders == 1 and "1 offener Auftrag an dich"
            or (orders .. " offene Aufträge an dich")) or "Keine offenen Aufträge an dich.")

        local online = 0
        for _, m in ipairs(ns.Members.mains) do
            if m.onlineAs then online = online + 1 end
        end
        p.now.online.text:SetText(not IsInGuild() and "Du bist noch in keiner Gilde."
            or online == 1 and "1 Spieler gerade online" or (online .. " Spieler gerade online"))

        -- Stufenaufstiege: die neuesten in einer Zeile, „Alle“ zeigt die Liste
        local ups = ns.Leveling:Ups()
        local today = 0
        for _, u in ipairs(ups) do
            if time() - u.t < 86400 then today = today + 1 end
        end
        p.now.levelups.extra:SetText(today > 0 and T.Hex("goldBright", today == 1 and "1 in den letzten 24 Std." or (today .. " in den letzten 24 Std.")) or "")
        if not IsInGuild() then
            p.now.levelups.text:SetText("Nur für Charaktere in der Gilde.")
        elseif #ups == 0 then
            p.now.levelups.text:SetText("Noch keine bemerkt – sie erscheinen, sobald jemand aufsteigt.")
        else
            local parts = {}
            for i = 1, math.min(3, #ups) do
                local u = ups[i]
                local col = u.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[u.class]
                parts[#parts + 1] = "|c" .. (col and col.colorStr or T.hex.cream) .. (ns.ShortName(u.name) or u.name) .. "|r "
                    .. u.from .. " » " .. T.Hex("goldBright", u.to)
            end
            p.now.levelups.text:SetText(table.concat(parts, "  ·  "))
        end

        -- Kalender: was gerade läuft (Jahrmarkt, PvP), nächster Raid
        local running, nextRaid, nextDmf = ns.Calendar:Summary()
        local calRow = p.now.calendar
        calRow.extra:SetText(nextRaid and T.Hex("goldBright", "Raid " .. date("%d.%m. %H:%M", nextRaid.start)) or "")
        if #running > 0 then
            calRow.text:SetText(T.Hex("cream", "Jetzt: " .. table.concat(running, "  ·  ")))
        elseif nextDmf then
            calRow.text:SetText("Nächster Dunkelmond-Jahrmarkt ab " .. date("%d.%m.", nextDmf))
        else
            calRow.text:SetText("Raids, Jahrmarkt und PvP-Wochenenden auf einen Blick")
        end

        local bankOpen = ns.GuildBank:OpenCount()
        p.now.bank.extra:SetText(bankOpen > 0 and T.Hex("green", bankOpen .. " offen") or "")
        p.now.bank.text:SetText(not home and "Nur für Charaktere in der Gilde."
            or "Gegenstände anfragen – und sehen, was rein- und rausgeht")

        p.now.away.text:SetText(ns.db.away.showButton and "Knopf auf dem Bildschirm: " .. T.Hex("green", "an")
            or "Knopf auf dem Bildschirm: aus  ·  /ea kind geht immer")

        -- Erste Schritte: verschwindet, sobald alles erledigt ist
        local open = ns.Profile.OpenSteps(ns.Profile:StepMask())
        p.now.steps:SetShown(#open > 0)
        p.now.steps.extra:SetText(T.Hex("goldBright", #open .. " von " .. #ns.Profile.STEPS .. " offen"))
        p.now.steps.text:SetText(table.concat(open, "  ·  "))
    end

    function p:Refresh()
        local first = ns.ShortName(ns.UnitFullName("player")) or ""
        first = first:match("^(%S+)") or first
        p.hello:SetText("Schön, dass du da bist, " .. first .. "!")
        p.forecast:SetText(ns.Leveling:ForecastText())

        if ns.Comm.newest then
            p.hello:SetText("Schön, dass du da bist, " .. first .. "!  " .. T.Hex("green", "Update " .. ns.Comm.newest .. " auf " .. ns.DOWNLOAD))
        end
        if IsInGuild() then
            -- Gildeninformation: versuchen, sie aus dem Spiel zu lesen; gezeigt wird der zuletzt bekannte Text
            -- (nur in der eigenen Gilde – unter „Willkommen bei Elternabend“ steht kein Text einer anderen Gilde)
            local info = ""
            if ns.Info:IsOurGuild() then
                ns.Info:RefreshGuildText()
                info = ns.Info:GuildText()
            end
            p.about:SetBody(info ~= "" and info or G.about)
            local text = ns.Info:MOTD()
            p.motdCard.kicker:SetText("NACHRICHT DES TAGES")
            p.motdScroll:SetBody(text ~= "" and text or T.Hex("dim", "Gerade keine Nachricht des Tages."))
            p.motdScroll:Show()
            p.motd:Hide()
            p.joinBtn:Hide()
            p.joinTwinkBtn:Hide()
            p.joinCopy:Hide()
        else
            p.about:SetBody(G.about)
            p.motdScroll:Hide()
            p.motd:Show()
            local status = ns.Join:StatusText()
            p.motdCard.kicker:SetText("MITMACHEN")
            p.motd:SetWidth(leftWidth - 32 - 186)
            p.motd:SetText(status and T.Hex(ns.Join.state == "nobody" and "orange" or "goldBright", status)
                or "Noch nicht in der Gilde? Ein Klick genügt.")
            local fallback = ns.Join.state == "nobody" and ns.Join:FallbackCommand()
            if fallback and p.joinCopy.value ~= fallback then
                p.joinCopy.value = fallback
                p.joinCopy:SetText(fallback)
                p.joinCopy:SetCursorPosition(0)
            end
            p.joinCopy:SetShown(fallback and true or false)
            p.motd:SetHeight(fallback and 16 or 40)
            local confirm = ns.Join.state == "confirm"
            p.joinBtn:Show()
            p.joinBtn:ClearAllPoints()
            p.joinBtn:SetPoint("RIGHT", -16, confirm and 9 or -6)
            p.joinBtn:SetText(confirm and "Ich bin neu" or "Der Gilde beitreten")
            p.joinBtn:SetEnabled(ns.Join.state ~= "sending")
            p.joinTwinkBtn:SetShown(confirm)
        end

        -- Lädt gerade jemand ein, steht das statt der Raidzeiten da. Die Texte enden vor dem Knopf, in jeder Schriftart.
        local lead = not IsInGroup() and ns.RaidInvite:Leads()[1] or nil
        local textWidth = leftWidth - 32 - (lead and 146 or 0)
        p.raidInvite:SetShown(lead ~= nil)
        raid.kicker:SetText(lead and "RAID-EINLADUNG" or "RAIDZEITEN")
        times:SetWidth(textWidth)
        times:SetWordWrap(not lead)
        times:SetText(T.Hex("goldBright", lead and (ns.ShortName(lead.name) .. " lädt ein") or G.raidTimes))
        p.nextRaid:SetWidth(textWidth)
        local plan = ns.db.plan
        local nextRaid = ns.Ready:NextRaid()
        if nextRaid then
            p.nextRaid:SetText("Nächster Raid: " .. (nextRaid.title or "?") .. "  ·  " .. date("%d.%m. %H:%M Uhr", nextRaid.at))
        elseif plan and plan.title then
            p.nextRaid:SetText("Geladen: " .. plan.title .. (plan.date and ("  ·  " .. plan.date) or ""))
        else
            p.nextRaid:SetText(G.raidHint)
        end
        p:RefreshNow()
    end

    return p
end

-- Reiter: Mitglieder (Mains und Twinks) ------------------------------------------
-- Flüsterfenster an einen Spieler öffnen
local function Whisper(name)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(name)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(name)
    end
end

-- In die Gruppe einladen (Gruppeneinladungen sind Addons erlaubt, Gildeneinladungen nicht)
local function InviteToGroup(name)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not invite then return ns.Print("Einladen geht hier leider nicht – bitte /einladen " .. ns.ShortName(name)) end
    invite(name)
    ns.Print("Gruppeneinladung an " .. ns.ShortName(name) .. " geschickt.")
end

function UI:CreateMembersPanel()
    local RoleHit, RoleFilterLabel
    local p = self:NewPanel()
    local M = ns.Members
    local rightWidth = 330

    -- Hinweis für Offiziere: Twinks werden im Addon zugeordnet, nicht mehr per Offiziersnotiz
    local copyCard = StartCard(p, "Twinks zuordnen", 104)
    copyCard:SetPoint("TOPRIGHT")
    copyCard:SetWidth(rightWidth)
    local copyHint = T.Text(copyCard, "small")
    copyHint:SetPoint("TOPLEFT", copyCard.kicker, "BOTTOMLEFT", 0, -6)
    copyHint:SetWidth(rightWidth - 32)
    copyHint:SetSpacing(3)
    copyHint:SetText("Rechtsklick auf einen Charakter » " .. T.Hex("goldBright", "„Twink von …“") ..
        ". Die ganze Gilde bekommt es mit – keine Offiziersnotiz nötig. Wer das Addon hat, meldet seine Twinks selbst.")

    -- Links: Übersicht
    p.summary = T.Text(p, "body")
    p.summary:SetPoint("TOPLEFT", 2, -6)
    p.summary:SetWidth(280)
    p.summary:SetWordWrap(false)
    local search = T.EditBox(p, 160, "Name suchen …")
    T.AddClearButton(search)
    search:SetPoint("TOPRIGHT", -(rightWidth + 12), 0)
    search:HookScript("OnTextChanged", function(_, user)
        if user then p.showKeys, p.showLabel = nil, nil end
        p:Refresh()
    end)
    p.search = search
    -- Nur bestimmte Charaktere zeigen (aus der Chronik: was ist nach einem Austritt noch da?)
    function p:ShowOnly(chars, label)
        self.filter, self.levelRange = nil, nil
        search:SetText("")
        self.showKeys = {}
        for _, e in ipairs(chars) do self.showKeys[e.key] = true end
        self.showLabel = label
        self:Refresh()
    end

    -- Filter: alle, nur wer online ist, oder ein Rang
    p.filter = nil -- nil = alle, "online" oder ein Rangname
    local FILTER_W = 170
    local filterBtn = T.Button(p, "Alle Spieler", FILTER_W)
    filterBtn:SetPoint("RIGHT", search, "LEFT", -8, 0)
    -- Aufklappmenü unter einem Knopf; entries = { { label = …, value = … }, … }
    local menus = {}
    local function NewMenu(anchor, width)
        local m = T.Panel(p)
        m:SetFrameStrata("DIALOG")
        m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
        m:SetWidth(width)
        m:EnableMouse(true)
        m:Hide()
        m.buttons = {}
        function m:Open(entries, current, onPick)
            for _, other in ipairs(menus) do other:Hide() end
            for i, e in ipairs(entries) do
                local b = self.buttons[i]
                if not b then
                    b = T.Button(self, "", width - 12)
                    b:SetHeight(22)
                    b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
                    self.buttons[i] = b
                end
                b:SetText(e.value == current and T.Hex("goldBright", e.label) or e.label)
                b:SetScript("OnClick", function()
                    self:Hide()
                    onPick(e.value)
                end)
                b:Show()
            end
            for i = #entries + 1, #self.buttons do self.buttons[i]:Hide() end
            self:SetHeight(10 + #entries * 24)
            self:Show()
        end
        table.insert(menus, m)
        return m
    end
    local menu = NewMenu(filterBtn, FILTER_W)
    -- Spielt der Spieler (Main oder ein Twink) diese Rolle? online = nur Charaktere, die gerade online sind
    RoleHit = function(m, role, online)
        if (not online or m.online) and ns.Profile:Plays(m.key, m.classFile, role) then return true end
        for _, t in ipairs(m.twinks) do
            if (not online or t.online) and ns.Profile:Plays(t.key, t.classFile, role) then return true end
        end
        return false
    end
    RoleFilterLabel = function(value)
        local role, online = value:match("^role:(%a+)"), value:find(":online", 1, true) ~= nil
        return T.Hex("goldBright", role == "tank" and "Tanks" or "Heiler") .. (online and (" " .. T.Hex("green", "online")) or "")
    end
    local function OpenMenu()
        local online, ranks, order = 0, {}, {}
        for _, m in ipairs(M.mains) do
            if m.onlineAs then online = online + 1 end
        end
        for _, e in ipairs(M.list) do
            local r = e.rank
            if r and r ~= "" then
                if not ranks[r] then ranks[r] = 0; table.insert(order, { name = r, index = e.rankOrder or 99 }) end
                ranks[r] = ranks[r] + 1
            end
        end
        table.sort(order, function(a, b)
            if a.index ~= b.index then return a.index < b.index end
            return a.name < b.name
        end)
        local hints = 0
        for _, e in ipairs(M.list) do if #e.issues > 0 then hints = hints + 1 end end
        local entries = { { label = "Alle Spieler" }, { label = "Nur online  (" .. online .. ")", value = "online" },
            { label = "Nur mit Hinweis  (" .. hints .. ")", value = "hinweis" } }
        -- Rollen: Spieler, die mit Main oder einem Twink diese Rolle spielen können (eingetragen unter „Meine Rollen“)
        for _, role in ipairs({ "tank", "heal" }) do
            local n, on = 0, 0
            for _, m in ipairs(M.mains) do
                if RoleHit(m, role, false) then n = n + 1 end
                if RoleHit(m, role, true) then on = on + 1 end
            end
            local label = ns.Profile.RoleIcons(role, nil, 12) .. " " .. (role == "tank" and "Tanks" or "Heiler")
            table.insert(entries, { label = label .. "  (" .. n .. ")", value = "role:" .. role })
            table.insert(entries, { label = label .. " " .. T.Hex("green", "online") .. "  (" .. on .. ")", value = "role:" .. role .. ":online" })
        end
        for _, r in ipairs(order) do table.insert(entries, { label = r.name .. "  (" .. ranks[r.name] .. ")", value = r.name }) end
        -- Klassen (Zahl der Charaktere), in Klassenfarbe
        local classes, corder = {}, {}
        for _, e in ipairs(M.list) do
            local c = e.classFile
            if c and c ~= "" then
                if not classes[c] then classes[c] = 0; table.insert(corder, c) end
                classes[c] = classes[c] + 1
            end
        end
        local function ClassLabel(c) return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c end
        table.sort(corder, function(a, b) return ClassLabel(a) < ClassLabel(b) end)
        for _, c in ipairs(corder) do
            table.insert(entries, { label = "|c" .. ClassHex(c) .. ClassLabel(c) .. "|r  (" .. classes[c] .. ")", value = "class:" .. c })
        end
        menu:Open(entries, p.filter, function(value)
            p.filter = value
            p.showKeys, p.showLabel = nil, nil
            p:Refresh()
        end)
    end
    filterBtn:SetScript("OnClick", function()
        if menu:IsShown() then menu:Hide() else OpenMenu() end
    end)

    -- Stufenbereich: wer hat einen Charakter in meiner Nähe (zum gemeinsamen Leveln)?
    p.levelRange = nil -- nil = alle, sonst 1–7 (siehe Members.LEVEL_RANGES; 7 = Stufe 60)
    local LEVEL_W = 130
    local levelBtn = T.Button(p, "Alle Stufen", LEVEL_W)
    levelBtn:SetPoint("RIGHT", filterBtn, "LEFT", -8, 0)
    local levelMenu = NewMenu(levelBtn, LEVEL_W)
    levelBtn:SetScript("OnClick", function()
        if levelMenu:IsShown() then
            levelMenu:Hide()
            return
        end
        local counts = M:LevelCounts()
        local entries = { { label = "Alle Stufen" } }
        for i, text in ipairs(M.LEVEL_RANGES) do
            table.insert(entries, { label = "Stufe " .. text .. "  (" .. counts[i] .. ")", value = i })
        end
        levelMenu:Open(entries, p.levelRange, function(value)
            p.levelRange = value
            p:Refresh()
        end)
    end)
    levelBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Stufenbereich")
        GameTooltip:AddLine("Zeigt, wer einen Charakter in diesem Bereich hat – zum gemeinsamen Leveln. "
            .. "In Klammern steht die Zahl der Charaktere.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    levelBtn:SetScript("OnLeave", GameTooltip_Hide)
    p:HookScript("OnHide", function()
        for _, m in ipairs(menus) do m:Hide() end
    end)

    -- Unter der Liste: Aktualisieren und der Stand der Twink-Zuordnung
    local reload = T.Button(p, "Aktualisieren", 120)
    reload:SetPoint("BOTTOMLEFT", 0, 0)
    reload:SetScript("OnClick", function() C_GuildInfo.GuildRoster() end)
    -- Addon-Check: alle Gildenmitglieder mit Addon melden ihre Version
    local check = T.Button(p, "Addon-Check", 120)
    check:SetPoint("LEFT", reload, "RIGHT", 8, 0)
    check:SetScript("OnClick", function()
        ns.Comm:Send("HELLO", ns.VERSION, "GUILD")
        ns.Print("Addon-Check gesendet – die Versionen erscheinen gleich in der Spalte „Status“.")
    end)
    p.stand = T.Text(p, "muted")
    p.stand:SetPoint("LEFT", check, "RIGHT", 12, 0)
    p.stand:SetWidth(CONTENT_W - rightWidth - 12 - 120 - 8 - 120 - 12)
    p.stand:SetWordWrap(false)

    local columns = {
        { key = "name", label = "Charakter", x = 4, w = 140 },
        { key = "rank", label = "Rang", x = 146, w = 80 },
        { key = "class", label = "Klasse", x = 228, w = 76 },
        { key = "level", label = "Stufe", x = 306, w = 34 },
        { key = "status", label = "Status", x = 342, w = 160 },
        { key = "zone", label = "Zone", x = 504, w = 136 },
        { key = "issue", label = "Hinweis", x = 642, right = -6 },
    }
    local list = CreateList(p, columns)
    p.list = list
    list.panel:SetPoint("TOPLEFT", 0, -36)
    list.panel:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 36)

    -- Sortieren: Klick auf eine Spaltenüberschrift, noch ein Klick dreht die Reihenfolge um.
    -- Twinks bleiben unter ihrem Main – sortiert werden die Spieler nach ihrem Main (Status: nach dem ganzen Spieler).
    -- Stufe und Hinweis fangen absteigend an (höchste Stufe, Hinweise zuerst). Gemerkt in ns.db.memberSort.
    local SORT_FIRST_DESC = { level = true, issue = true }
    local ARROW_UP, ARROW_DOWN = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:-2|t", "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:2|t"
    local function SortState()
        local st = ns.db.memberSort
        if type(st) ~= "table" or not st.key then st = { key = "name", desc = false } end
        return st
    end
    function p:SortBy(key)
        local st = SortState()
        if st.key == key then
            ns.db.memberSort = { key = key, desc = not st.desc }
        else
            ns.db.memberSort = { key = key, desc = SORT_FIRST_DESC[key] or false }
        end
        self:Refresh()
    end
    local function UpdateHeads()
        local st = SortState()
        for _, col in ipairs(columns) do
            if col.head then
                local text = col.label:upper()
                if col.key == st.key then
                    col.head:SetText(T.Hex("goldBright", text) .. " " .. (st.desc and ARROW_DOWN or ARROW_UP))
                else
                    col.head:SetText(text)
                end
            end
        end
    end
    p.UpdateSortHeads = UpdateHeads
    for _, col in ipairs(columns) do
        if col.head then
            local b = CreateFrame("Button", nil, list.panel)
            b:SetPoint("TOPLEFT", col.x + 4, -4)
            b:SetSize((col.w or 120) + 4, 18)
            b:SetScript("OnClick", function() p:SortBy(col.key) end)
            b:SetScript("OnEnter", function(self)
                col.head:SetAlpha(0.75)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine("Nach " .. col.label .. " sortieren")
                GameTooltip:AddLine("Noch ein Klick dreht die Reihenfolge um. Twinks bleiben unter ihrem Main.", 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function()
                col.head:SetAlpha(1)
                GameTooltip:Hide()
            end)
            col.sortButton = b
        end
    end
    UpdateHeads()

    -- Sortierwerte; nil = leer (steht immer hinten)
    local function SortValue(e, key, group)
        if key == "name" then return e.key
        elseif key == "rank" then return e.rankOrder or 99
        elseif key == "class" then return e.class and e.class ~= "" and ns.Lower(e.class) or nil
        elseif key == "level" then return (e.level or 0) > 0 and e.level or nil
        elseif key == "status" then
            -- online < mit einem Twink online < offline (kürzlich zuerst) < unbekannt
            if e.online then return 0 end
            if group and e.onlineAs then return 1 end
            local off = e.offline
            if group then
                for _, t in ipairs(e.twinks or {}) do
                    if t.offline and (not off or t.offline < off) then off = t.offline end
                end
            end
            return off and (2 + off) or nil
        elseif key == "zone" then
            local where = e.online and e or (group and e.onlineAs) or nil
            local zone = where and where.zone
            if not zone or ns.IsSecret(zone) or zone == "" then return nil end
            return ns.Lower(zone)
        elseif key == "issue" then
            if not M:CanView() then return nil end -- Hinweise sehen nur Offiziere
            return #e.issues > 0 and #e.issues or nil
        end
    end
    -- Zeilen (Mains, darunter ihre Twinks) gruppenweise sortieren
    local function SortRows(rows)
        local st = SortState()
        local key, desc = st.key, st.desc
        if key == "name" and not desc then return rows end -- so kommt die Liste schon
        local function Less(a, b, group)
            local va, vb = SortValue(a, key, group), SortValue(b, key, group)
            if va ~= vb then
                if va == nil then return false end
                if vb == nil then return true end
                if desc then return va > vb end
                return va < vb
            end
            return a.key < b.key
        end
        local groups, current = {}, nil
        for _, e in ipairs(rows) do
            if not current or not e.main or (e.main ~= current.head and e.main ~= current.head.main) then
                current = { head = e, twinks = {} }
                table.insert(groups, current)
            else
                table.insert(current.twinks, e)
            end
        end
        table.sort(groups, function(a, b) return Less(a.head, b.head, true) end)
        local out = {}
        for _, g in ipairs(groups) do
            table.insert(out, g.head)
            table.sort(g.twinks, function(a, b) return Less(a, b, false) end)
            for _, t in ipairs(g.twinks) do table.insert(out, t) end
        end
        return out
    end
    p.SortRows = SortRows
    -- Rechtsklick-Menü: anflüstern, in die Gruppe einladen, Charaktere zeigen
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:Hide()
    local ctx = T.Panel(catcher)
    ctx:SetFrameStrata("DIALOG")
    ctx:SetFrameLevel(catcher:GetFrameLevel() + 10)
    ctx:SetWidth(240)
    ctx:EnableMouse(true)
    ctx.title = T.Text(ctx, "small")
    ctx.title:SetPoint("TOPLEFT", 10, -9)
    ctx.title:SetPoint("RIGHT", -10, 0)
    ctx.title:SetWordWrap(false)
    ctx.buttons = {}
    -- Rang ändern: Blizzard erlaubt Addons GuildPromote() nicht direkt, wohl aber den Chatbefehl
    -- /gpromote bzw. /gdemote, wenn ihn der Spieler selbst auslöst. Dafür liegen über den Rang-Zeilen
    -- unsichtbare sichere Knöpfe (SecureActionButton mit Makro) – der Klick zählt als eigene Aktion.
    -- Sie hängen an UIParent (nicht am Addon-Fenster), damit das Fenster im Kampf frei bleibt.
    -- Nach einem Rangwechsel die Gildenliste nachziehen, bis der neue Rang angekommen ist. Eine einzelne Anfrage
    -- reicht oft nicht: Das Spiel beantwortet höchstens eine alle zehn Sekunden und verwirft die übrigen stumm.
    local function FollowRank(name, oldOrder)
        local tries = 0
        local function Step()
            tries = tries + 1
            if not IsInGuild() then return end
            local now = M.byKey[ns.NameKey(name)]
            if not now or now.rankOrder ~= oldOrder then return end -- angekommen (oder nicht mehr in der Gilde)
            C_GuildInfo.GuildRoster()
            if tries < 6 then C_Timer.After(2.5, Step) end
        end
        C_Timer.After(1, Step)
    end

    local rankOverlays = {}
    local function HideOverlays()
        if InCombatLockdown() then return end
        for _, o in ipairs(rankOverlays) do
            o:Hide()
            o:ClearAllPoints() -- Anker lösen, sonst wäre das Menü im Kampf nicht verschiebbar
        end
    end
    -- Sicherer Knopf, der beim Klick ein Makro ausführt; o.onFire läuft danach genau einmal je Klick
    local function NewOverlay()
        local o = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
        o:SetFrameStrata("FULLSCREEN_DIALOG")
        o:RegisterForClicks("AnyUp", "AnyDown")
        o:SetAttribute("type", "macro")
        o:HookScript("OnClick", function(self, _, down)
            -- Registriert für Drücken und Loslassen; das Makro läuft nur bei einem davon – Meldung auch nur einmal
            if (down and true or false) ~= (GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false) then return end
            if self.visual then self.visual:UnlockHighlight() end
            if self.onFire then self.onFire(self) end
        end)
        o:SetScript("OnEnter", function(self) if self.visual then self.visual:LockHighlight() end end)
        o:SetScript("OnLeave", function(self) if self.visual then self.visual:UnlockHighlight() end end)
        o:Hide()
        return o
    end

    -- Mehrere Stufen auf einmal ---------------------------------------------------------------------------
    -- Das Spiel lässt Addons weder befördern noch einen Zielrang setzen (GuildPromote und
    -- C_GuildInfo.SetGuildRankOrder sind geschützt). Erlaubt ist nur /gpromote bzw. /gdemote über einen sicheren
    -- Knopf – eine Stufe je Klick. Für „gleich zum Mitglied“ führt deshalb ein kleines Fenster durch die übrigen
    -- Stufen: Es erscheint dort, wo eben geklickt wurde, und zeigt „Weiter“, sobald die nächste Stufe dran ist.
    -- Mehr Klicks, als Stufen fehlen, lässt es nie zu – auch wenn die Gildenliste noch den alten Rang zeigt.
    local CHAIN_GAP = 3   -- Sekunden Abstand zwischen zwei Klicks, solange keine Bestätigung da ist
    local CHAIN_LOST = 20 -- so lange gilt ein Klick ohne Bestätigung als unterwegs, danach als verpufft
    local function MsgPattern(fmt)
        if type(fmt) ~= "string" then return nil end
        fmt = fmt:gsub("%%%d%$", "%%")
        fmt = fmt:gsub("([%(%)%.%-%+%[%]%*%?%^%$])", "%%%1")
        fmt = fmt:gsub("%%s", "(.+)")
        return "^" .. fmt .. "$"
    end
    local PROMOTED, DEMOTED = MsgPattern(ERR_GUILD_PROMOTE_SSS), MsgPattern(ERR_GUILD_DEMOTE_SSS)
    local function RankName(r) return GuildControlGetRankName(r + 1) or ("Rang " .. (r + 1)) end

    if ns.db and ns.db.settings then ns.db.settings.rankDirectBlocked = nil end -- Rest aus einer Testversion
    local chain -- { name, display, key, target, up, known, sent = { Zeitpunkte }, lock, told, asked }
    local chainBox = T.Panel(UIParent)
    chainBox:SetFrameStrata("DIALOG")
    chainBox:SetSize(300, 116)
    chainBox:EnableMouse(true)
    chainBox:SetClampedToScreen(true)
    chainBox:Hide()
    chainBox.title = T.Text(chainBox, "small")
    chainBox.title:SetPoint("TOPLEFT", 10, -10)
    chainBox.title:SetPoint("RIGHT", -10, 0)
    chainBox.title:SetWordWrap(false)
    chainBox.status = T.Text(chainBox, "small")
    chainBox.status:SetPoint("TOPLEFT", 10, -28)
    chainBox.status:SetPoint("RIGHT", -10, 0)
    chainBox.status:SetWordWrap(false)
    chainBox.go = T.Button(chainBox, "", 280)
    chainBox.go:SetHeight(28)
    chainBox.go:SetPoint("TOPLEFT", 10, -50)
    chainBox.stop = T.Button(chainBox, "Abbrechen", 280)
    chainBox.stop:SetHeight(20)
    chainBox.stop:SetPoint("TOPLEFT", 10, -86)
    local chainOverlay = NewOverlay()
    chainOverlay.visual = chainBox.go

    local function StopChain(text)
        chain = nil
        chainBox:Hide()
        if not InCombatLockdown() then
            chainOverlay:Hide()
            chainOverlay:ClearAllPoints()
        end
        if text then ns.Print(text) end
    end
    local function ChainUpdate()
        if not chain then return end
        local now = GetTime()
        local e = IsInGuild() and M.byKey[chain.key] or nil
        if not e then return StopChain(chain.display .. " steht nicht mehr in der Gildenliste – Rangwechsel abgebrochen.") end
        -- Wo steht der Charakter? Die Gildenliste hinkt nach, die Systemmeldung („… zum Rang X befördert“) ist schneller.
        local known = e.rankOrder - 1
        if chain.told then known = chain.up and math.min(known, chain.told) or math.max(known, chain.told) end
        local moved = chain.up and (chain.known - known) or (known - chain.known)
        if moved > 0 then
            for _ = 1, moved do table.remove(chain.sent, 1) end -- bestätigte Klicks abhaken
            chain.known, chain.lock = known, nil
        end
        local left = chain.up and (chain.known - chain.target) or (chain.target - chain.known)
        if left <= 0 then return StopChain(chain.display .. " ist jetzt " .. RankName(chain.known) .. ".") end
        -- Klicks ohne Wirkung verfallen (z. B. weil das Spiel beim Klick noch den alten Stand hatte)
        while chain.sent[1] and now - chain.sent[1] > CHAIN_LOST do table.remove(chain.sent, 1) end
        local ready = #chain.sent < left and (not chain.lock or now - chain.lock >= CHAIN_GAP)
        chainBox.title:SetText(T.Hex("goldBright", chain.display) .. "  »  " .. RankName(chain.target))
        chainBox.status:SetText("Jetzt: " .. RankName(chain.known) .. "  ·  noch " .. left .. (left == 1 and " Stufe" or " Stufen"))
        if ready then
            local nextRank = RankName(chain.known + (chain.up and -1 or 1) * (#chain.sent + 1))
            chainBox.go:SetText(T.Hex("goldBright", (chain.up and "Weiter: Befördern zu " or "Weiter: Zurückstufen zu ") .. nextRank))
        else
            chainBox.go:SetText(#chain.sent >= left and "Warte auf die Gildenliste …" or "Einen Moment …")
        end
        chainBox.go:SetEnabled(ready)
        if not InCombatLockdown() then
            if ready then
                chainOverlay:SetAttribute("macrotext", (chain.up and "/gpromote " or "/gdemote ") .. chain.name)
                chainOverlay:ClearAllPoints()
                chainOverlay:SetAllPoints(chainBox.go)
                chainOverlay:Show()
            else
                chainOverlay:Hide()
            end
        end
    end
    -- Start nach dem ersten Klick im Menü (der hat die erste Stufe schon ausgelöst)
    local function StartChain(c)
        if InCombatLockdown() then return end
        chain = { name = c.name, display = c.display, key = c.key, target = c.target, up = c.up, known = c.from,
            sent = { GetTime() }, lock = GetTime() }
        -- so legen, dass „Weiter“ unter dem Mauszeiger erscheint
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        chainBox:ClearAllPoints()
        chainBox:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 150, y / scale + 64)
        chainBox:Show()
        local mine = chain
        local function Tick()
            if chain ~= mine then return end
            ChainUpdate()
            if chain ~= mine then return end
            -- Solange Klicks unterwegs sind, die Gildenliste regelmäßig nachfragen. Erst hier, nach ChainUpdate:
            -- Die Antwort kann ChainUpdate sofort wieder auslösen und den Vorgang dabei beenden.
            local now = GetTime()
            if #chain.sent > 0 and now - (chain.asked or 0) >= 2.5 then
                chain.asked = now
                C_GuildInfo.GuildRoster()
            end
            if chain == mine then C_Timer.After(0.5, Tick) end
        end
        Tick()
    end
    chainOverlay.onFire = function()
        if not chain then return end
        table.insert(chain.sent, GetTime())
        chain.lock = GetTime()
        ChainUpdate()
    end
    chainBox.stop:SetScript("OnClick", function()
        if chain then StopChain(chain.display .. ": Rangwechsel abgebrochen – Rang jetzt " .. RankName(chain.known) .. ".") end
    end)
    ns:On("CHAT_MSG_SYSTEM", function(msg)
        if not chain or type(msg) ~= "string" or ns.IsSecret(msg) then return end
        local pattern = chain.up and PROMOTED or DEMOTED
        if not pattern then return end
        local _, who, rank = msg:match(pattern)
        if not who or not ns.SameName(who, chain.name) then return end
        for i = 1, GuildControlGetNumRanks and GuildControlGetNumRanks() or 0 do
            if GuildControlGetRankName(i) == rank then chain.told = i - 1 end
        end
        ChainUpdate()
    end)
    ns:Listen("MEMBERS_UPDATE", ChainUpdate) -- interne Nachricht, kein Spiel-Ereignis

    local function RankOverlay(i)
        local o = rankOverlays[i]
        if o then return o end
        o = NewOverlay()
        o.onFire = function(self)
            if not InCombatLockdown() then catcher:Hide() end
            if self.message then ns.Print(self.message) end
            if self.chain then StartChain(self.chain) elseif self.follow then FollowRank(self.follow.name, self.follow.order) end
        end
        rankOverlays[i] = o
        return o
    end
    catcher:HookScript("OnHide", HideOverlays)
    -- Kampfbeginn: Menü schließen, solange sichere Knöpfe noch ausgeblendet werden dürfen
    ns:On("PLAYER_REGEN_DISABLED", function()
        for _, o in ipairs(rankOverlays) do
            o:Hide()
            o:ClearAllPoints()
        end
        chainOverlay:Hide()
        chainOverlay:ClearAllPoints()
        if chain then StopChain(chain.display .. ": Rangwechsel wegen Kampf abgebrochen – Rang jetzt " .. RankName(chain.known) .. ".") end
        catcher:Hide()
    end)

    -- Ränge, auf die ich diesen Charakter setzen darf (nur unter meinem eigenen Rang)
    local function RankEntries(e)
        if not IsInGuild() or InCombatLockdown() or not e.rankOrder then return {} end
        local canUp = CanGuildPromote and CanGuildPromote() or false
        local canDown = CanGuildDemote and CanGuildDemote() or false
        if not canUp and not canDown then return {} end
        local myRank = select(3, GetGuildInfo("player"))
        local current = e.rankOrder - 1
        if not myRank or current <= myRank or ns.SameName(e.name, ns.UnitFullName("player")) then return {} end
        local num = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
        -- Pro Klick genau eine Stufe (mehrere Befehle auf einmal rechnet das Spiel alle vom alten Rang aus). Liegt das
        -- Ziel weiter weg, löst der Klick die erste Stufe aus und das kleine Fenster führt durch die übrigen.
        local list = {}
        local function Add(r, up)
            local rankName = RankName(r)
            local steps = math.abs(r - current)
            local entry = {
                label = (up and "Befördern: " or "Zurückstufen: ") .. rankName,
                macro = (up and "/gpromote " or "/gdemote ") .. e.name,
            }
            if steps == 1 then
                entry.message = ns.ShortName(e.name) .. " wird " .. (up and "befördert" or "zurückgestuft") .. " – neuer Rang: " .. rankName .. "."
                entry.follow = { name = e.name, order = e.rankOrder }
            else
                entry.message = ns.ShortName(e.name) .. " wird " .. (up and "befördert" or "zurückgestuft") .. " – Ziel: " .. rankName
                    .. " (" .. steps .. " Stufen). Das kleine Fenster führt durch die übrigen Stufen."
                entry.chain = { name = e.name, display = ns.ShortName(e.name), key = e.key, target = r, up = up, from = current }
            end
            table.insert(list, entry)
        end
        if canUp then for r = current - 1, myRank + 1, -1 do Add(r, true) end end
        if canDown then for r = current + 1, num - 1 do Add(r, false) end end
        return list
    end

    catcher:SetScript("OnClick", function() catcher:Hide() end)
    p:HookScript("OnHide", function() catcher:Hide() end)
    local function OpenContext(e)
        -- Wer ist erreichbar? Der Charakter selbst, sonst (beim Main) der Twink, mit dem der Spieler online ist
        local target = e.online and e or (not e.main and e.onlineAs) or nil
        ctx.title:SetText("|c" .. ClassHex(e.classFile) .. e.display .. "|r"
            .. (target and target ~= e and T.Hex("green", "  als " .. target.display) or target and T.Hex("green", "  online") or T.Hex("dim", "  offline")))
        local entries = {}
        if target then
            table.insert(entries, { "Anflüstern", function() Whisper(target.name) end })
            if not ns.SameName(target.name, ns.PlayerKey()) then
                table.insert(entries, { "In Gruppe einladen", function() InviteToGroup(target.name) end })
            end
        else
            table.insert(entries, { T.Hex("dim", "Gerade nicht online"), nil })
        end
        -- Twink zuordnen (Offiziere) – im Addon, ohne Offiziersnotiz
        if ns.Board:AmOfficer() then
            table.insert(entries, { "Twink von …", function() UI:ShowMainPicker(e) end })
            if e.main then
                table.insert(entries, { "Ist kein Twink (Main)", function() M:SetLink(e.name, "") end })
            end
        end
        local ranks = RankEntries(e)
        local firstRank = #entries + 1
        for _, r in ipairs(ranks) do table.insert(entries, { r.label, function() end, rank = r }) end
        HideOverlays()
        for i, en in ipairs(entries) do
            local b = ctx.buttons[i]
            if not b then
                b = T.Button(ctx, "", 220)
                b:SetHeight(22)
                b:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 26)
                ctx.buttons[i] = b
            end
            b:SetText(en.rank and T.Hex("goldBright", en[1]) or en[1])
            b:SetEnabled(en[2] ~= nil)
            b:SetScript("OnClick", function()
                catcher:Hide()
                if en[2] then en[2]() end
            end)
            b:Show()
            if en.rank then
                local o = RankOverlay(i - firstRank + 1)
                o.visual, o.message, o.follow, o.chain = b, en.rank.message, en.rank.follow, en.rank.chain
                o:SetAttribute("macrotext", en.rank.macro)
                o:ClearAllPoints()
                o:SetAllPoints(b)
                o:Show()
            end
        end
        for i = #entries + 1, #ctx.buttons do ctx.buttons[i]:Hide() end
        ctx:SetHeight(36 + #entries * 26)
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        ctx:ClearAllPoints()
        ctx:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 4, y / scale - 4)
        ctx:SetClampedToScreen(true)
        catcher:Show()
    end

    p.guildList, p.ctx, p.rankOverlays, p.chainBox, p.chainOverlay = list, ctx, rankOverlays, chainBox, chainOverlay -- für Tests
    list.onClick = function(_, e, button)
        if button == "RightButton" then return OpenContext(e) end
        p.selected = (p.selected ~= e.key) and e.key or nil
        p:Refresh()
    end
    list.onEnter = function(row, e)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|c" .. ClassHex(e.classFile) .. e.display .. "|r")
        GameTooltip:AddLine((e.class or "") .. (e.level and (", Stufe " .. e.level) or ""), 0.78, 0.75, 0.68)
        GameTooltip:AddLine(e.main and ("Twink von " .. e.main.display) or "Main", 1, 1, 1)
        do
            local rmain, ralso, implicit = ns.Profile:RoleOf(e.key, e.classFile)
            if rmain and not implicit then
                GameTooltip:AddLine("Rolle: " .. ns.Profile.RoleIcons(rmain, ralso) .. " " .. ns.Profile.RoleText(rmain, ralso), 0.55, 0.85, 0.5, true)
            end
        end
        if e.main or e.link then
            local src
            if e.source == "addon" and e.link then
                src = e.link.k == "o" and ("von " .. ns.ShortName(e.link.by) .. " zugeordnet") or "selbst gemeldet"
                src = src .. ", " .. date("%d.%m.%Y", e.link.t)
            elseif e.source == "note" then
                src = "aus der Offiziersnotiz"
            elseif e.source == "account" then
                src = "dein Account"
            end
            if src then GameTooltip:AddLine("Zuordnung: " .. src, 0.78, 0.75, 0.68) end
        end
        if #e.twinks > 0 then
            local names = {}
            for _, t in ipairs(e.twinks) do table.insert(names, t.display) end
            GameTooltip:AddLine("Twinks: " .. table.concat(names, ", "), 0.78, 0.75, 0.68, true)
        end
        if not M:CanView() and not ns.db.twinkMap then
            GameTooltip:AddLine("Wer wessen Twink ist, kommt automatisch, sobald ein Offizier mit Addon online ist.", 0.78, 0.75, 0.68, true)
        end
        -- Spielzeiten (und für die Gildenleitung: offene erste Schritte)
        local prof = ns.Profile:For(e)
        if prof then
            local times = ns.Profile.TimesText(prof.times)
            if times ~= "" then
                GameTooltip:AddLine("Spielt meist: " .. times .. ((prof.note or "") ~= "" and (" – " .. prof.note) or ""), 0.55, 0.85, 0.5, true)
                local count, common = ns.Profile.Common(ns.Profile.Me().times, prof.times)
                if count > 0 and ns.db.profiles[ns.PlayerKey() or ""] ~= prof then
                    GameTooltip:AddLine("Wie du: " .. ns.Profile.TimesText(common), 0.95, 0.86, 0.6, true)
                end
            end
            local wish = ns.Profile.WishText(prof)
            if wish ~= "" then GameTooltip:AddLine("Raidwunsch: " .. wish, 0.95, 0.86, 0.6, true) end
            if UI:IsLeader() and (prof.steps or 0) < ns.Profile.ALL_STEPS then
                GameTooltip:AddLine("Erste Schritte offen: " .. table.concat(ns.Profile.OpenSteps(prof.steps), ", "), 0.78, 0.75, 0.68, true)
            end
        end
        GameTooltip:AddLine("Klick: Charaktere zeigen  ·  Rechtsklick: anflüstern, einladen"
            .. (ns.Board:AmOfficer() and ", Twink zuordnen" or "")
            .. (((CanGuildPromote and CanGuildPromote()) or (CanGuildDemote and CanGuildDemote())) and ", Rang ändern" or ""), 0.84, 0.69, 0.35)
        if M:CanView() then
            if e.note ~= "" then GameTooltip:AddLine("Offiziersnotiz: " .. e.note, 0.6, 0.6, 0.6) end
            for _, issue in ipairs(e.issues) do GameTooltip:AddLine(issue.long, 1, 0.7, 0.35, true) end
        end
        GameTooltip:Show()
    end

    local noAccess = T.Text(p, "muted", "CENTER")
    noAccess:SetPoint("CENTER", list.panel, "CENTER")
    noAccess:SetWidth(420)

    -- Rechts unten: eigene Charaktere (für alle)
    local mine = StartCard(p, "Meine Charaktere", 214)
    mine:SetPoint("BOTTOMRIGHT")
    mine:SetWidth(rightWidth)
    p.mine = T.Text(mine, "small")
    p.mine:SetPoint("TOPLEFT", mine.kicker, "BOTTOMLEFT", 0, -6)
    p.mine:SetWidth(rightWidth - 32)
    p.mine:SetSpacing(3)
    local setMine = T.Button(mine, "Diesen Charakter als Main festlegen", rightWidth - 32, "primary")
    setMine:SetPoint("BOTTOMLEFT", 16, 12)
    setMine:SetScript("OnClick", function() M:SetMyMain() end)
    -- Wann spiele ich meist? (für alle sichtbar, hilft beim Finden von Mitspielern)
    local myTimes = T.Button(mine, "Meine Spielzeiten und Raidlust", rightWidth - 32)
    myTimes:SetPoint("BOTTOMLEFT", setMine, "TOPLEFT", 0, 6)
    myTimes:SetScript("OnClick", function() UI:ShowPlayTimes() end)
    myTimes:SetScript("OnEnter", function(self)
        local own = ns.Profile.TimesText(ns.Profile.Me().times)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Meine Spielzeiten und Raidlust")
        GameTooltip:AddLine(own ~= "" and ("Eingetragen: " .. own) or "Noch nichts eingetragen.", 1, 1, 1, true)
        local wish = ns.Profile.WISHES[ns.Profile.Me().wish or 0]
        GameTooltip:AddLine("Willst du raiden? " .. (wish and wish.label or "Noch nicht beantwortet."), 1, 1, 1, true)
        GameTooltip:AddLine("Die Gilde sieht deine Angaben im Tooltip der Gildenliste – und du siehst, wer zur selben Zeit spielt.", 0.78, 0.75, 0.68, true)
        GameTooltip:Show()
    end)
    myTimes:SetScript("OnLeave", GameTooltip_Hide)
    -- Was spiele ich mit welchem Charakter? (Gildenliste, Gruppensuche, Webseite)
    local myRoles = T.Button(mine, "Meine Rollen", rightWidth - 32)
    myRoles:SetPoint("BOTTOMLEFT", myTimes, "TOPLEFT", 0, 6)
    myRoles:SetScript("OnClick", function() UI:ShowRoles() end)
    myRoles:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Meine Rollen")
        local any = false
        for _, c in ipairs(UI:MyRoleChars()) do
            local main, also = ns.Profile:RoleOf(c.key, c.classFile)
            local text = ns.Profile.RoleText(main, also)
            if text ~= "" then
                any = true
                GameTooltip:AddLine((ns.ShortName(c.name) or c.key) .. ": " .. text, 1, 1, 1, true)
            end
        end
        if not any then GameTooltip:AddLine("Noch nichts eingetragen.", 1, 1, 1, true) end
        GameTooltip:AddLine("Für jeden Charakter: Hauptrolle und was du notfalls auch spielen kannst. Die Gilde sieht es in der "
            .. "Gildenliste und bei der Gruppensuche, die Webseite schlägt es bei der Anmeldung vor.", 0.78, 0.75, 0.68, true)
        GameTooltip:Show()
    end)
    myRoles:SetScript("OnLeave", GameTooltip_Hide)

    -- Rechts Mitte: die zuletzt im Addon zugeordneten Twinks
    local sugg = StartCard(p, "Zuletzt zugeordnet", 0)
    sugg:SetPoint("TOPRIGHT", copyCard, "BOTTOMRIGHT", 0, -10)
    sugg:SetPoint("BOTTOMRIGHT", mine, "TOPRIGHT", 0, 10)
    sugg:SetWidth(rightWidth)
    p.suggEmpty = T.Text(sugg, "muted")
    p.suggEmpty:SetPoint("TOPLEFT", 16, -34)
    p.suggEmpty:SetWidth(rightWidth - 32)
    p.suggEmpty:SetText("Noch nichts im Addon zugeordnet. Rechtsklick auf einen Charakter » „Twink von …“ – oder Spieler legen mit dem Addon selbst ihren Main fest.")
    p.suggLines = {}
    for i = 1, 4 do
        local row = CreateFrame("Frame", nil, sugg)
        row:SetPoint("TOPLEFT", 16, -32 - (i - 1) * 24)
        row:SetPoint("TOPRIGHT", -12, -32 - (i - 1) * 24)
        row:SetHeight(22)
        row.text = T.Text(row, "small")
        row.text:SetPoint("LEFT")
        row.text:SetWidth(rightWidth - 110)
        row.text:SetWordWrap(false)
        row.by = T.Text(row, "muted", "RIGHT")
        row.by:SetPoint("RIGHT")
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            local r = self.link
            if not r then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(r.main == "" and (ns.ShortName(r.twink) .. " ist ein Main")
                or (ns.ShortName(r.twink) .. " ist ein Twink von " .. ns.ShortName(r.main)))
            GameTooltip:AddLine((r.k == "o" and ("Zugeordnet von " .. ns.ShortName(r.by)) or "Selbst gemeldet")
                .. " am " .. date("%d.%m.%Y, %H:%M", r.t), 1, 1, 1)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        p.suggLines[i] = row
    end

    function p:Refresh()
        local canView = M:CanView()

        -- Rechts unten: Main und Twinks des ausgewählten Spielers, sonst die eigenen Charaktere
        local selected = p.selected and M.byKey[p.selected]
        if p.selected and not selected then p.selected = nil end
        if selected then
            local m = selected.root or selected.main or selected
            local function Name(e)
                local text = "|c" .. ClassHex(e.classFile) .. e.display .. "|r"
                return e.online and (text .. T.Hex("green", " (online)")) or text
            end
            local twinks = {}
            for _, t in ipairs(m.twinks) do table.insert(twinks, Name(t)) end
            mine.kicker:SetText("CHARAKTERE VON " .. m.display:upper())
            p.mine:SetText("Main: " .. Name(m) .. "\n" ..
                (#twinks > 0 and ("Twinks: " .. table.concat(twinks, ", ")) or T.Hex("muted", "Keine Twinks eingetragen.")))
        else
            local main = M:MyMain()
            local here = ns.db.myChars[ns.PlayerKey()]
            local names = {}
            for key, c in pairs(ns.db.myChars) do
                if here and c.guild == here.guild then
                    table.insert(names, ns.ShortName(c.name) .. (key == ns.db.myMain and " (Main)" or ""))
                end
            end
            table.sort(names)
            mine.kicker:SetText("MEINE CHARAKTERE")
            p.mine:SetText((main and ("Main: " .. T.Hex("goldBright", ns.ShortName(main.name))) or T.Hex("orange", "Noch kein Main festgelegt.")) ..
                "\n" .. T.Hex("muted", "Bekannt: " .. table.concat(names, ", ")) ..
                (IsInGuild() and ("\n" .. T.Hex("dim", "Tipp: Spieler links anklicken, um seine Charaktere zu sehen.")) or ""))
        end
        setMine:SetShown(not selected)

        -- Alle sehen die Übersicht; Offiziere aus den Notizen, alle anderen aus der verteilten Zuordnung
        local map = ns.db.twinkMap
        list.panel:SetShown(IsInGuild())
        search:SetShown(IsInGuild())
        filterBtn:SetShown(IsInGuild())
        filterBtn:SetText(p.showKeys and T.Hex("goldBright", "Auswahl")
            or p.filter == "online" and T.Hex("goldBright", "Nur online")
            or p.filter == "hinweis" and T.Hex("goldBright", "Nur mit Hinweis")
            or p.filter and p.filter:sub(1, 5) == "role:" and RoleFilterLabel(p.filter)
            or p.filter and p.filter:sub(1, 6) == "class:" and ("|c" .. ClassHex(p.filter:sub(7))
                .. ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.filter:sub(7)]) or p.filter:sub(7)) .. "|r")
            or p.filter and T.Hex("goldBright", p.filter) or "Alle Spieler")
        levelBtn:SetShown(IsInGuild())
        levelBtn:SetText(p.levelRange and T.Hex("goldBright", "Stufe " .. M.LEVEL_RANGES[p.levelRange]) or "Alle Stufen")
        reload:SetShown(IsInGuild())
        p.stand:SetShown(IsInGuild())
        noAccess:SetShown(not IsInGuild())
        noAccess:SetText(IsInGuild()
            and "Noch keine Twink-Zuordnung empfangen.\n\nSie kommt automatisch, sobald ein Offizier mit Addon online ist."
            or "Du bist in keiner Gilde.\n\nSobald du in einer Gilde bist, siehst du hier alle Mitglieder mit ihren Twinks.")
        local officer = ns.Board:AmOfficer()
        copyCard:SetShown(officer)
        sugg:SetShown(officer)
        mine:ClearAllPoints()
        if officer then mine:SetPoint("BOTTOMRIGHT") else mine:SetPoint("TOPRIGHT") end
        if not IsInGuild() then
            p.summary:SetText(T.Hex("orange", "Du bist in keiner Gilde."))
            return
        end

        local twinks, online = 0, 0
        for _, e in ipairs(M.list) do
            if e.main then twinks = twinks + 1 end
        end
        for _, m in ipairs(M.mains) do
            if m.onlineAs then online = online + 1 end
        end
        p.summary:SetText(string.format("%d Spieler  ·  %d Twinks  ·  %d online", #M.mains, twinks, online))
        local nLinks = 0
        for _ in pairs(ns.db.links) do nLinks = nLinks + 1 end
        if nLinks > 0 then
            p.stand:SetText("Twinks im Addon zugeordnet" .. ((canView or map) and " (dazu alte Offiziersnotizen)" or ""))
        elseif canView then
            p.stand:SetText("Twinks aus den Offiziersnotizen")
        elseif map then
            p.stand:SetText("Twinks: Stand " .. date("%d.%m. %H:%M", map.time) .. " von " .. map.from)
        else
            p.stand:SetText(T.Hex("orange", "Noch keine Twinks bekannt – kommen von Offizieren und Spielern mit Addon."))
        end

        -- Mains mit ihren Twinks darunter; Suche findet die ganze Gruppe.
        -- „Nur online“: Spieler, die mit Main oder Twink online sind (Twinks nur, wenn online).
        -- Rang: Spieler, bei denen Main oder ein Twink diesen Rang hat.
        -- „Nur mit Hinweis“: Charaktere mit einem Hinweis (z. B. Main hat die Gilde verlassen).
        -- Die Suche findet auch die Offiziersnotiz – so tauchen nach dem Namen eines ausgetretenen Mains seine Twinks auf.
        local filter = ns.Lower(strtrim(search:GetText() or ""))
        local function Hit(e)
            return e.key:find(filter, 1, true) or (e.note and e.note ~= "" and ns.Lower(e.note):find(filter, 1, true))
        end
        -- Stufenbereich: Spieler, die dort einen Charakter haben; von den Twinks nur die passenden.
        local only, range = p.filter, p.levelRange
        local rows, shown = {}, 0
        if p.showKeys then
            for _, m in ipairs(M.mains) do
                local any = p.showKeys[m.key]
                for _, t in ipairs(m.twinks) do if p.showKeys[t.key] then any = true end end
                if any then
                    shown = shown + 1
                    if p.showKeys[m.key] then table.insert(rows, m) end
                    for _, t in ipairs(m.twinks) do if p.showKeys[t.key] then table.insert(rows, t) end end
                end
            end
            p.summary:SetText(T.Hex("goldBright", p.showLabel or "Auswahl") .. "  ·  Filter oder Suche zeigt wieder alle")
        end
        for _, m in ipairs(p.showKeys and {} or M.mains) do
            local match = filter == "" or Hit(m)
            for _, t in ipairs(m.twinks) do
                if not match and Hit(t) then match = true end
            end
            if match and only == "online" then
                match = m.onlineAs ~= nil
            elseif match and only == "hinweis" then
                local hit = #m.issues > 0
                for _, t in ipairs(m.twinks) do if #t.issues > 0 then hit = true end end
                match = hit
            elseif match and only and only:sub(1, 5) == "role:" then
                local role, online = only:match("^role:(%a+)"), only:find(":online", 1, true) ~= nil
                match = RoleHit(m, role, online)
            elseif match and only and only:sub(1, 6) == "class:" then
                local cls = only:sub(7)
                local hit = m.classFile == cls
                for _, t in ipairs(m.twinks) do if t.classFile == cls then hit = true end end
                match = hit
            elseif match and only then
                local hit = m.rank == only
                for _, t in ipairs(m.twinks) do if t.rank == only then hit = true end end
                match = hit
            end
            if match and range then
                local hit = M.LevelRange(m.level) == range
                for _, t in ipairs(m.twinks) do
                    if M.LevelRange(t.level) == range then hit = true end
                end
                match = hit
            end
            if match then
                table.insert(rows, m)
                shown = shown + 1
                for _, t in ipairs(m.twinks) do
                    -- Mit Stufenfilter zählt der Bereich (auch wenn der Twink gerade nicht online ist)
                    local keep
                    if range then keep = M.LevelRange(t.level) == range
                    elseif only == "hinweis" then keep = #t.issues > 0
                    elseif only and only:sub(1, 6) == "class:" then keep = t.classFile == only:sub(7)
                    elseif only and only:sub(1, 5) == "role:" then
                        keep = ns.Profile:Plays(t.key, t.classFile, only:match("^role:(%a+)"))
                            and (not only:find(":online", 1, true) or t.online)
                    else keep = only ~= "online" or t.online end
                    if keep then table.insert(rows, t) end
                end
            end
        end
        if p.showKeys then
            -- Zeile oben schon gesetzt
        elseif only then
            p.summary:SetText(string.format("%d von %d Spielern  ·  %s", shown, #M.mains,
                only == "online" and T.Hex("green", "online") or only == "hinweis" and T.Hex("orange", "mit Hinweis")
                or only:sub(1, 5) == "role:" and RoleFilterLabel(only)
                or only:sub(1, 6) == "class:" and ("|c" .. ClassHex(only:sub(7)) .. ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[only:sub(7)]) or only:sub(7)) .. "|r")
                or T.Hex("goldBright", only)))
        elseif range then
            p.summary:SetText(string.format("%d von %d Spielern", shown, #M.mains))
        end

        UpdateHeads()
        rows = SortRows(rows)
        list:SetData(rows, function(row, e)
            local c = row.cols
            local name = "|c" .. ClassHex(e.classFile) .. e.display .. "|r"
            if e.key == p.selected then name = T.Hex("goldBright", "» ") .. name end
            if e.main then name = "      " .. name end
            c.name:SetText(name)
            c.rank:SetText(e.main and T.Hex("muted", e.rank or "") or (e.rank or ""))
            do
                local rmain, ralso, implicit = ns.Profile:RoleOf(e.key, e.classFile)
                -- in der schmalen Spalte nur die Hauptrolle; alles weitere im Tooltip
                local icons = (rmain and not implicit) and (ns.Profile.RoleIcons(rmain, nil, 12) .. " ") or ""
                c.class:SetText(icons .. T.Hex("muted", e.class or ""))
            end
            -- Mit Stufenfilter: passende Stufe hervorheben, ein Main außerhalb des Bereichs blass
            local level = (e.level or 0) > 0 and e.level or ""
            if range and level ~= "" then
                c.level:SetText(T.Hex(M.LevelRange(e.level) == range and "goldBright" or "dim", level))
            else
                c.level:SetText(e.main and level ~= "" and T.Hex("muted", level) or level)
            end
            if e.online then
                -- Mit Addon die Version dazu: grün = aktuell, orange = veraltet
                local version = e.key == ns.PlayerKey() and ns.VERSION or ns.Comm.versions[e.key]
                if version then
                    local newest = ns.Comm.newest and ns.CompareVersions(ns.Comm.newest, ns.VERSION) > 0 and ns.Comm.newest or ns.VERSION
                    local old = ns.CompareVersions(version, newest) < 0
                    c.status:SetText(T.Hex(old and "orange" or "green", "online · " .. version))
                else
                    c.status:SetText(T.Hex("green", "online"))
                end
            elseif not e.main and e.onlineAs then
                c.status:SetText(T.Hex("green", "als " .. e.onlineAs.display))
            else
                c.status:SetText("")
            end
            -- Zone: wo der Charakter gerade ist; beim Main auch die Zone des Twinks, mit dem er spielt
            local where = e.online and e or (not e.main and e.onlineAs) or nil
            local zone = where and where.zone
            if zone and not ns.IsSecret(zone) and zone ~= "" then
                c.zone:SetText(where == e and zone or T.Hex("muted", zone))
            else
                c.zone:SetText("")
            end
            -- Unstimmigkeiten sind Sache der Offiziere; ausführlich im Tooltip
            local short = {}
            if canView then
                for _, issue in ipairs(e.issues) do table.insert(short, issue.short) end
            end
            c.issue:SetText(T.Hex("orange", table.concat(short, ", ")))
        end)

        -- Zuletzt zugeordnet
        local links = M:Links()
        p.suggEmpty:SetShown(#links == 0)
        for i, row in ipairs(p.suggLines) do
            local r = links[i]
            row.link = r
            if r then
                row.text:SetText(ns.ShortName(r.twink) .. T.Hex("muted", " » ")
                    .. (r.main == "" and T.Hex("muted", "Main") or T.Hex("goldBright", ns.ShortName(r.main))))
                row.by:SetText(r.k == "o" and ns.ShortName(r.by) or "selbst")
                row:Show()
            else
                row:Hide()
            end
        end
    end

    return p
end

-- Reiter: Raid -------------------------------------------------------------
local function InviteTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Raid-Einladung per Knopf")
    GameTooltip:AddLine("Die Raidleitung öffnet die Einladungen, die Raider klicken auf „Einladen lassen“. Wer angemeldet ist, "
        .. "wird von selbst eingeladen; bei allen anderen fragt das Addon die Raidleitung.", 1, 1, 1, true)
    GameTooltip:Show()
end

function UI:CreateRaidPanel()
    local p = self:NewPanel()

    -- Vier Kacheln wie auf der Startseite der Webseite
    local cards = {}
    local cardW = (CONTENT_W - 3 * 12) / 4
    for i, label in ipairs({ "Raid", "Anwesend", "Beute", "Wunschliste" }) do
        local card = T.Card(p, label)
        card:SetSize(cardW, 66)
        card:SetPoint("TOPLEFT", (i - 1) * (cardW + 12), 0)
        cards[i] = card
    end

    -- Mit der Abgleich-App: Stand der Webseitendaten und Knopf zum Neuladen (Addons lesen Dateien nur beim Laden)
    p.reload = T.Button(cards[1], "Neu laden", 78)
    p.reload:SetHeight(18)
    p.reload:SetPoint("TOPRIGHT", -4, -4)
    p.reload:SetScript("OnClick", function() ReloadUI() end)
    p.reload:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Neueste Anmeldungen holen")
        local stand = ns.Sync.AgeText(ns.Sync:Stamp())
        if stand then GameTooltip:AddLine("Stand der Webseite im Spiel: " .. stand, 0.78, 0.75, 0.68) end
        GameTooltip:AddLine("Was im Discord oder auf der Webseite passiert, holt die App alle 2 Minuten. Ins Spiel kommt es "
            .. "erst beim Neuladen (/reload) – das macht dieser Knopf.", 1, 1, 1, true)
        if IsInRaid() or ns.Web:IsRunning() then
            GameTooltip:AddLine("Läuft gerade ein Raid, übernimmt das Addon neue Raiddaten nicht von selbst – dann danach /ea abgleich.", 1, 0.7, 0.35, true)
        end
        GameTooltip:Show()
    end)
    p.reload:SetScript("OnLeave", GameTooltip_Hide)
    p.reload:Hide()

    -- Raider: „Einladen lassen“, Leitung: „Einladungen öffnen/schließen“ (RaidInvite.lua)
    p.raidInvite = T.Button(cards[2], "Einladen lassen", 176, "primary")
    p.raidInvite:SetHeight(18)
    p.raidInvite:SetPoint("BOTTOM", 0, 3)
    p.raidInvite:SetScript("OnClick", function() ns.RaidInvite:Click() end)
    p.raidInvite:SetScript("OnEnter", InviteTip)
    p.raidInvite:SetScript("OnLeave", GameTooltip_Hide)

    local rc = T.Button(p, "Bereitschaftscheck", 150, "primary")
    rc:SetScript("OnClick", function() C_PartyInfo.DoReadyCheck() end)
    local roles = T.Button(p, "Rollenabfrage", 120)
    roles:SetScript("OnClick", function() ns.Raid:RolePoll() end)
    roles:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Rollenabfrage")
        GameTooltip:AddLine("Alle in der Gruppe werden gefragt, ob sie Tank, Heiler oder Schaden sind – "
            .. "so stimmen die Symbole in den Raidfenstern. Nur für Leitung und Assistenten.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    roles:SetScript("OnLeave", GameTooltip_Hide)
    local prep = T.Button(p, "Vorbereitung", 120)
    prep:SetScript("OnClick", function() ns.Ready:Check(ns.IsTrusted(ns.UnitFullName("player"))) end)
    prep:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Vorbereitung prüfen")
        GameTooltip:AddLine("Fläschchen, Essen, Haltbarkeit, Verzauberungen und Lagerfeuer-Buffs aller mit Addon. " ..
            "Als Leitung wird danach angesagt, was fehlt.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    prep:SetScript("OnLeave", GameTooltip_Hide)
    p.pause = T.Button(p, "Pause 5 Min", 110)
    p.pause:SetScript("OnClick", function()
        if ns.Pause:IsRunning() then ns.Pause:End() else ns.Pause:Start(5) end
    end)
    local ms = T.Button(p, "Fehlende Anmeldungen", 160)
    ms:SetScript("OnClick", function() ns.Raid:AnnounceMissingSignups() end)
    -- Je nach Lootregel: wer hat noch nichts auf der Wunschliste (oder keine Soft-Reserve)?
    local msr = T.Button(p, "Fehlende Wunschlisten", 180)
    msr:SetScript("OnClick", function() ns.Raid:AnnounceMissingSR() end)
    p.msr = msr
    -- Countdown für alle (z. B. vor dem Pull): 5 oder 10 Sekunden
    local function CountdownTip(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Countdown " .. self.seconds .. " Sekunden")
        GameTooltip:AddLine("Bei allen in der Gruppe läuft die große Zahl in der Bildschirmmitte herunter – z. B. vor dem Pull. "
            .. "Im Schlachtzug nur für Leitung und Assistenten.", 1, 1, 1, true)
        GameTooltip:Show()
    end
    local cd5 = T.Button(p, "Countdown 5", 100)
    local cd10 = T.Button(p, "10", 40)
    for b, sec in pairs({ [cd5] = 5, [cd10] = 10 }) do
        b.seconds = sec
        b:SetScript("OnClick", function() ns.Raid:Countdown(sec) end)
        b:SetScript("OnEnter", CountdownTip)
        b:SetScript("OnLeave", GameTooltip_Hide)
    end
    Row(p, 0, -78, { rc, roles, prep, p.pause, cd5, cd10, ms, msr })

    -- Klassenverteilung im Tooltip der Kachel „Anwesend“
    cards[2]:EnableMouse(true)
    cards[2]:SetScript("OnEnter", function(self)
        if not p.classLines or #p.classLines == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Klassen im Raid")
        for _, line in ipairs(p.classLines) do GameTooltip:AddLine(line) end
        GameTooltip:Show()
    end)
    cards[2]:SetScript("OnLeave", GameTooltip_Hide)

    local columns = {
        { key = "grp", label = "Gr.", x = 4, w = 24 },
        { key = "name", label = "Name", x = 30, w = 118 },
        { key = "role", label = "Rolle", x = 150, w = 50 },
        { key = "class", label = "Klasse", x = 202, w = 84 },
        { key = "rank", label = "Rang", x = 288, w = 92 },
        { key = "signup", label = "Anmeldung", x = 382, w = 104 },
        { key = "status", label = "Status", x = 488, w = 84 },
        { key = "addon", label = "Addon", x = 574, w = 42 },
        { key = "prep", label = "Vorbereitung", x = 618, w = 92 },
        { key = "camp", label = "Lagerfeuer", x = 712, w = 78 },
        { key = "sr", label = "Wunschliste", x = 792 },
    }
    local list = CreateList(p, columns)
    list.panel:SetPoint("TOPLEFT", 0, -114)
    list.panel:SetPoint("BOTTOMRIGHT")
    p.list = list

    list.onEnter = function(row, r)
        local classFile = r.member and r.member.classFile or ClassFileFromName(r.signup and r.signup.class)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|c" .. ClassHex(classFile) .. ns.ShortName(r.name) .. "|r")
        if r.member and r.member.zone then GameTooltip:AddLine(r.member.zone, 0.78, 0.75, 0.68) end
        local state = ns.Ready:Get(r.key)
        if state then
            local problems = ns.Ready.Problems(state)
            if #problems == 0 then
                GameTooltip:AddLine("Vorbereitung: alles da", 0.55, 0.85, 0.5)
            else
                GameTooltip:AddLine("Fehlt: " .. table.concat(problems, " · "), 1, 0.7, 0.35, true)
            end
            local camp = ns.Ready.CampLine(state)
            if camp then GameTooltip:AddLine(camp, 0.78, 0.75, 0.68, true) end
        end
        if ns.Web:LootMode() == "wunschliste" then
            local wishes = ns.WL:PlayerItems(r.key)
            if #wishes == 0 then
                GameTooltip:AddLine("Nichts auf der Wunschliste", 0.6, 0.6, 0.6)
            else
                GameTooltip:AddLine("Wunschliste:", 0.95, 0.86, 0.6)
                for _, w in ipairs(wishes) do
                    GameTooltip:AddLine("#" .. (w.rank or "?") .. "  " .. ItemLabel(w.itemId) .. (w.won and " (erhalten)" or ""))
                end
            end
        else
            local items = ns.SR:GetPlayerItems(r.key)
            if #items == 0 then
                GameTooltip:AddLine("Keine Soft-Reserve", 0.6, 0.6, 0.6)
            else
                for _, itemId in ipairs(items) do GameTooltip:AddLine(ItemLabel(itemId)) end
            end
        end
        GameTooltip:Show()
    end

    local elapsed = 0
    p:SetScript("OnUpdate", function(_, e)
        elapsed = elapsed + e
        if elapsed > 3 then
            elapsed = 0
            ns.Raid:Update()
        end
    end)

    function p:Refresh()
        local members = ns.Raid.members
        local plan = ns.db.plan
        local hasSR = ns.SR:Count() > 0
        local playerKey = ns.PlayerKey()

        local online, classCount, classNames = 0, {}, {}
        for _, m in ipairs(members) do
            if m.online then online = online + 1 end
            if m.classFile then
                classCount[m.classFile] = (classCount[m.classFile] or 0) + 1
                classNames[m.classFile] = m.class
            end
        end

        local instName, instType, _, diffName = GetInstanceInfo()
        if plan and plan.title then
            cards[1].value:SetText(plan.title)
            cards[1].sub:SetText(plan.date or "aus dem Raidplaner")
        else
            cards[1].value:SetText(instType == "raid" and instName or "Kein Raid geladen")
            cards[1].sub:SetText(instType == "raid" and (diffName or "") or "Raidplaner: Raid » Webseite")
        end

        local stamp = ns.Sync:HasApp() and ns.Sync:Stamp() or nil
        p.reload:SetShown(stamp ~= nil)
        if stamp then
            local min = math.floor((time() - stamp) / 60)
            local stand = "Stand " .. date("%H:%M", stamp)
            if min >= 15 then stand = T.Hex("orange", stand) end
            cards[1].sub:SetText((plan and plan.date and (plan.date .. "  ·  ") or "") .. stand)
        end

        local planned = 0
        if plan then
            for _, s in pairs(plan.signups) do
                if s.status == "dabei" then planned = planned + 1 end
            end
        end
        cards[2].value:SetText(string.format("%d / %d", online, #members))
        cards[2].sub:SetText(plan and (planned .. " angemeldet") or "online / in der Gruppe")
        -- Der Knopf steht an der Stelle der Unterzeile; die Zahl der Angemeldeten rückt dann nach oben
        local inviteText = ns.RaidInvite:ButtonText()
        p.raidInvite:SetShown(inviteText ~= nil)
        cards[2].sub:SetShown(inviteText == nil)
        if inviteText then
            p.raidInvite:SetText(inviteText)
            if plan then cards[2].value:SetText(string.format("%d / %d  ·  %d angemeldet", online, #members, planned)) end
        end

        local method = ns.GetLootMethod()
        local ml = method == "master" and ns.Raid:GetMasterLooterName()
        cards[3].value:SetText(LOOT_METHODS[method] or method or "–")
        cards[3].sub:SetText(ml and ns.ShortName(ml) or " ")

        -- Vierte Kachel und Spalte nach der Lootregel des Raids: Wunschliste, Soft-Reserve oder DKP
        local mode = ns.Web:LootMode()
        local wl = mode == "wunschliste"
        if wl then
            local wishes, wishers = ns.WL:WishCount()
            cards[4].kicker:SetText("WUNSCHLISTE")
            cards[4].value:SetText(wishes > 0 and (wishes .. (wishes == 1 and " Wunsch" or " Wünsche")) or "–")
            cards[4].sub:SetText(wishes > 0 and (wishers .. " Spieler  ·  " .. ns.WL:Count() .. " Items mit Prio") or "noch keine Wünsche geladen")
        elseif mode == "dkp" then
            cards[4].kicker:SetText("DKP")
            cards[4].value:SetText("Bieterrunde")
            cards[4].sub:SetText("Punktestände in der Liste")
        else
            local players = 0
            for _ in pairs(ns.SR.byPlayer) do players = players + 1 end
            cards[4].kicker:SetText("SOFT-RESERVES")
            cards[4].value:SetText(hasSR and ns.SR:Count() or "–")
            cards[4].sub:SetText(hasSR and (players .. " Spieler") or "noch keine Liste")
        end
        p.msr:SetText(wl and "Fehlende Wunschlisten" or "Fehlende SR ansagen")
        p.msr:SetShown(mode ~= "dkp")
        local hasWL = wl and ns.WL:Data() ~= nil

        local parts = {}
        for classFile, n in pairs(classCount) do
            table.insert(parts, "|c" .. ClassHex(classFile) .. n .. " " .. classNames[classFile] .. "|r")
        end
        table.sort(parts)
        p.classLines = parts

        -- Beenden kann nur der Leiter, Assistenten sehen nur, dass die Pause läuft
        local running, canEnd = ns.Pause:IsRunning(), ns.Pause:CanEnd()
        p.pause:SetText(not running and "Pause 5 Min" or canEnd and "Pause beenden" or "Pause läuft")
        p.pause:SetEnabled(running and canEnd or not running and ns.Pause:CanControl())

        local dkp = ns.DKP:Active()
        if columns[11].head then columns[11].head:SetText(dkp and "DKP" or (wl and "WUNSCHLISTE" or "SOFT-RESERVE")) end
        local rows = ns.Raid:GetOverview()
        table.sort(rows, function(a, b)
            local ga = a.member and a.member.group or 99
            local gb = b.member and b.member.group or 99
            if ga ~= gb then return ga < gb end
            return a.name < b.name
        end)

        list:SetData(rows, function(row, r)
            local col, m, s = row.cols, r.member, r.signup
            local classFile = m and m.classFile or ClassFileFromName(s and s.class)
            local nameText = "|c" .. ClassHex(classFile) .. ns.ShortName(r.name) .. "|r"
            col.grp:SetText(m and m.group or T.Hex("dim", "–"))
            col.name:SetText(m and nameText or T.Hex("dim", ns.ShortName(r.name)))
            col.role:SetText(ROLE_NAMES[(s and s.role) or (m and m.combatRole)] or "")
            col.class:SetText((m and m.class) or (s and s.class) or "")

            local rank = ""
            if m then
                rank = m.rank == 2 and "Leitung" or (m.rank == 1 and "Assistent" or "")
                if m.isML then rank = rank ~= "" and (rank .. ", PM") or "Plündermeister" end
                if m.role == "MAINTANK" then rank = rank ~= "" and (rank .. ", MT") or "Main-Tank" end
            end
            col.rank:SetText(rank)

            local state = SIGNUP_STATES[r.state]
            col.signup:SetText((plan and state) and T.Hex(state[2], state[1]) or "")

            local ready = ns.Raid.ready[r.key]
            local awayLeft
            if m then
                local other = ns.Away:Get(m.key)
                awayLeft = (r.key == playerKey and ns.Away:Left()) or (other and other.ends - GetTime())
            end
            if not m then
                col.status:SetText("")
            elseif not m.online then
                col.status:SetText(T.Hex("dim", "Offline"))
            elseif awayLeft then
                local s = math.abs(math.floor(awayLeft + 0.5))
                col.status:SetText(T.Hex(awayLeft >= 0 and "orange" or "red",
                    string.format("Kind · %s%d:%02d", awayLeft >= 0 and "" or "+", math.floor(s / 60), s % 60)))
            elseif m.dead then
                col.status:SetText(T.Hex("red", "Tot"))
            elseif ready == "ready" then
                col.status:SetText(T.Hex("green", "Bereit"))
            elseif ready == "notready" then
                col.status:SetText(T.Hex("red", "Nicht bereit"))
            elseif ready == "waiting" then
                col.status:SetText(T.Hex("goldBright", "Wartet …"))
            elseif ready == "afk" then
                col.status:SetText(T.Hex("orange", "AFK – Kind ruft?"))
            else
                col.status:SetText(T.Hex("green", "Da"))
            end

            local version = m and (r.key == playerKey and ns.VERSION or ns.Comm.versions[m.key])
            col.addon:SetText(m and (version and T.Hex("green", version) or T.Hex("dim", "–")) or "")

            local prepState = m and ns.Ready:Get(r.key)
            if prepState then
                local short = ns.Ready.Short(prepState)
                col.prep:SetText(#short == 0 and T.Hex("green", "alles da") or T.Hex("orange", table.concat(short, ", ")))
                local camp, level = ns.Ready.CampShort(prepState)
                col.camp:SetText(camp and T.Hex(level == "ok" and "green" or (level == "low" and "orange" or "dim"), camp) or "")
            else
                col.prep:SetText("")
                col.camp:SetText("")
            end

            -- DKP-Raid: statt der Soft-Reserves den Kontostand zeigen (für alle sichtbar)
            local items = ns.SR:GetPlayerItems(r.key)
            local points = dkp and ns.DKP:Points(r.name)
            if dkp then
                col.sr:SetText(points and T.Hex("goldBright", points .. " DKP") or T.Hex("dim", "–"))
            elseif wl then
                -- Wunschliste: die aktiven Wünsche mit Platz („#1 Hexcalibur, #2 …“)
                local wishes = ns.WL:PlayerItems(r.key)
                if #wishes > 0 then
                    local names = {}
                    for _, w in ipairs(wishes) do
                        local label = "#" .. (w.rank or "?") .. " " .. (ItemInfo(w.itemId) or ("Item " .. w.itemId))
                        table.insert(names, w.won and T.Hex("dim", label) or label)
                    end
                    col.sr:SetText(T.Hex("goldBright", table.concat(names, ", ")))
                else
                    col.sr:SetText(hasWL and T.Hex("red", "keine") or "")
                end
            elseif #items > 0 then
                local names = {}
                for _, itemId in ipairs(items) do
                    table.insert(names, ItemInfo(itemId) or ("#" .. itemId))
                end
                col.sr:SetText(T.Hex("goldBright", table.concat(names, ", ")))
            else
                col.sr:SetText(hasSR and T.Hex("red", "keine") or "")
            end
        end)
    end

    return p
end

-- Reiter: Beute » Wunschliste (bzw. Soft-Reserve, je nach Lootregel des Raids) ----
function UI:CreateSRPanel()
    local p = self:NewPanel()

    local imp = T.Button(p, "Raid einfügen", 130, "primary")
    imp:SetScript("OnClick", function() UI:ShowImport() end)
    local send = T.Button(p, "An Gruppe senden", 140)
    send:SetScript("OnClick", function() ns.SR:Broadcast() end)
    -- Umschalter: nur die Items zeigen, die einer meiner Charaktere reserviert hat
    local mine = T.Button(p, "Meine Wünsche", 120)
    mine:SetScript("OnClick", function()
        p.onlyMine = not p.onlyMine
        p:Refresh()
    end)
    local clear = T.Button(p, "Leeren", 80)
    clear:SetScript("OnClick", function() StaticPopup_Show("ELTERNABEND_CLEAR_SR") end)
    Row(p, 0, 0, { imp, send, mine, clear })

    local search = T.EditBox(p, 200, "Spieler oder Item suchen …")
    T.AddClearButton(search)
    search:SetPoint("TOPRIGHT", 0, 0)
    search:HookScript("OnTextChanged", function() p:Refresh() end)

    p.info = T.Text(p, "muted")
    p.info:SetPoint("TOPLEFT", 2, -38)

    local columns = {
        { key = "icon", x = 4, icon = true },
        { key = "item", label = "Item", x = 26, w = 260 },
        { key = "boss", label = "Boss", x = 290, w = 150 },
        { key = "who", label = "Reserviert von", x = 444 },
    }
    local list = CreateList(p, columns)
    list.panel:SetPoint("TOPLEFT", 0, -58)
    list.panel:SetPoint("BOTTOMRIGHT")
    list.onEnter = function(row, d) ShowItemTooltip(row, d.itemId) end
    list.onClick = function(_, d)
        local _, link = ItemInfo(d.itemId)
        if link then HandleModifiedItemClick(link) end
    end

    -- Wunschliste: je Item die Prio (wer es in welcher Reihenfolge bekommt) und wer als Nächstes dran ist
    local function RefreshWishlist(filter)
        columns[3].head:SetText("ALS NÄCHSTES")
        columns[4].head:SetText("PRIO  (#  = PLATZ AUF DER WUNSCHLISTE)")
        mine:SetText(p.onlyMine and "Alle Wünsche" or "Meine Wünsche")
        clear:Hide()
        local d = ns.WL:Data()
        local rows = {}
        for itemId, wishes in pairs(d and d.wishes or {}) do
            local name = ItemInfo(itemId) or ("Item " .. itemId)
            local prio = ns.WL:Prio(itemId)
            local won = {}
            for key in pairs(d.won[itemId] or {}) do
                for _, w in ipairs(wishes) do
                    if ns.NameKey(w.name) == key then table.insert(won, w.name) break end
                end
            end
            local match = filter == "" or ns.Lower(name):find(filter, 1, true)
            if not match then
                for _, w in ipairs(wishes) do
                    if ns.Lower(w.name):find(filter, 1, true) then match = true break end
                end
            end
            if match and p.onlyMine then
                match = false
                for _, w in ipairs(wishes) do
                    if ns.Board:IsMine(w.name) then match = true break end
                end
            end
            if match then
                table.insert(rows, { itemId = itemId, name = name, prio = prio, won = won, nextUp = ns.WL:Next(itemId) })
            end
        end
        table.sort(rows, function(a, b)
            if (a.nextUp ~= nil) ~= (b.nextUp ~= nil) then return a.nextUp ~= nil end
            return a.name < b.name
        end)
        local wishCount, wishers = ns.WL:WishCount()
        if not d then
            p.info:SetText("Noch keine Wunschliste geladen. „Raid einfügen“ und den Text aus dem Raidplaner einfügen – "
                .. "eintragen geht auf " .. ns.WEBSITE .. "/wunschliste.php.")
        elseif p.onlyMine then
            p.info:SetText(#rows == 0 and T.Hex("orange", "Du hast für diesen Raid nichts auf der Wunschliste – weder mit diesem Charakter noch mit einem Twink.")
                or T.Hex("goldBright", "Nur deine Wünsche: " .. #rows .. (#rows == 1 and " Item" or " Items"))
                .. "  ·  „Alle Wünsche“ zeigt wieder die ganze Liste")
        else
            p.info:SetText(string.format("%d Wünsche von %d Spielern auf %d Items  ·  zuerst, was jemand im Raid bekommen kann  ·  %s",
                wishCount, wishers, #rows, d.importedAt and date("%d.%m. %H:%M", d.importedAt) or "?"))
        end
        list:SetData(rows, function(row, r)
            local _, _, _, icon = ItemInfo(r.itemId)
            row.cols.icon:SetTexture(icon or 134400)
            row.cols.item:SetText(ItemLabel(r.itemId, r.name))
            if r.nextUp then
                local m = ns.Raid:Find(r.nextUp.key)
                row.cols.boss:SetText("|c" .. ClassHex(m and m.classFile) .. ns.ShortName(r.nextUp.name) .. "|r")
            else
                row.cols.boss:SetText(T.Hex("dim", "niemand im Raid"))
            end
            local parts = {}
            for i, q in ipairs(r.prio) do
                local label = i .. ". " .. ns.ShortName(q.name) .. (q.rank and (" #" .. q.rank) or "")
                    .. (q.off and " (Zweitspec)" or "") .. ((q.tonight or q.capped) and " (heute schon)" or "")
                if ns.Raid:IsMember(q.key) and not q.tonight and not q.capped then
                    table.insert(parts, "|c" .. ClassHex(ns.Raid:Find(q.key).classFile) .. label .. "|r")
                else
                    table.insert(parts, T.Hex("dim", label))
                end
            end
            for _, n in ipairs(r.won) do table.insert(parts, T.Hex("dim", ns.ShortName(n) .. " (erhalten)")) end
            row.cols.who:SetText(table.concat(parts, ", "))
        end)
    end

    function p:Refresh()
        local filter = ns.Lower(strtrim(search:GetText() or ""))
        if ns.Web:LootMode() == "wunschliste" then return RefreshWishlist(filter) end
        columns[3].head:SetText("BOSS")
        columns[4].head:SetText("RESERVIERT VON")
        mine:SetText(p.onlyMine and "Alle Reserves" or "Meine Reserves")
        clear:Show()
        local data = ns.SR:Data()
        local rows = {}
        for itemId, entries in pairs(data.items) do
            local name = ItemInfo(itemId) or entries[1].itemName or ("Item " .. itemId)
            local reservers = ns.SR:GetReserverNames(itemId)
            local match = filter == "" or ns.Lower(name):find(filter, 1, true)
            if not match then
                for _, r in ipairs(reservers) do
                    if r.key:find(filter, 1, true) then
                        match = true
                        break
                    end
                end
            end
            if match and p.onlyMine then
                match = false
                for _, r in ipairs(reservers) do
                    if ns.Board:IsMine(r.name or r.key) then
                        match = true
                        break
                    end
                end
            end
            if match then
                table.insert(rows, { itemId = itemId, name = name, boss = entries[1].boss or "", reservers = reservers })
            end
        end
        table.sort(rows, function(a, b)
            if a.boss ~= b.boss then return a.boss < b.boss end
            return a.name < b.name
        end)

        local total = ns.SR:Count()
        if total == 0 then
            p.info:SetText("Noch keine Soft-Reserves. „Raid einfügen“ und den Text aus dem Raidplaner einfügen.")
        elseif p.onlyMine then
            p.info:SetText(#rows == 0 and T.Hex("orange", "Du hast in diesem Raid nichts reserviert – weder mit diesem Charakter noch mit einem Twink.")
                or T.Hex("goldBright", #rows == 1 and "Nur deine Reserves: 1 Item" or ("Nur deine Reserves: " .. #rows .. " Items"))
                .. "  ·  „Alle Reserves“ zeigt wieder die ganze Liste")
        else
            p.info:SetText(string.format("%d Reservierungen auf %d Items  ·  %s  ·  %s",
                total, #rows, data.source or "?", data.importedAt and date("%d.%m. %H:%M", data.importedAt) or "?"))
        end

        list:SetData(rows, function(row, d)
            local _, _, _, icon = ItemInfo(d.itemId)
            row.cols.icon:SetTexture(icon or 134400)
            row.cols.item:SetText(ItemLabel(d.itemId, d.name))
            row.cols.boss:SetText(T.Hex("muted", d.boss))
            local parts = {}
            for _, r in ipairs(d.reservers) do
                if r.won then
                    table.insert(parts, T.Hex("dim", r.label .. " (erhalten)"))
                elseif ns.Raid:IsMember(r.key) then
                    table.insert(parts, "|c" .. ClassHex(ns.Raid:Find(r.key).classFile) .. r.label .. "|r")
                else
                    table.insert(parts, T.Hex("dim", r.label))
                end
            end
            row.cols.who:SetText(table.concat(parts, ", "))
        end)
    end

    return p
end

-- Reiter: Plündermeister ------------------------------------------------
function UI:CreateLootPanel()
    local p = self:NewPanel()

    p.mlInfo = T.Text(p, "body")
    p.mlInfo:SetPoint("TOPLEFT", 2, -2)
    -- Gruppenleitung: Plündermeister direkt hier einrichten (statt Rechtsklick aufs Porträt)
    local mlBtn = T.Button(p, "Plündermeister einrichten", 190)
    mlBtn:SetHeight(20)
    mlBtn:SetPoint("LEFT", p.mlInfo, "RIGHT", 12, 0)
    mlBtn:SetScript("OnClick", function()
        if ns.GetLootMethod() == "master" then
            if not ns.SetGroupLoot() then ns.Print("Dein Client kann die Plündermethode nicht per Addon setzen – bitte über dein Porträt (Rechtsklick).") end
            return
        end
        -- Ziel in der Gruppe? Dann das Ziel, sonst man selbst
        local name
        if UnitExists("target") and UnitIsPlayer("target") and (UnitInRaid("target") or UnitInParty("target")) then
            name = ns.UnitFullName("target")
        end
        if ns.SetMasterLooter(name) then
            ns.Print("Plündermeister: " .. (ns.ShortName(name or ns.UnitFullName("player")) or "dein Ziel") .. " · Schwelle Selten (blau).")
        else
            ns.Print("Dein Client kann die Plündermethode nicht per Addon setzen – bitte über dein Porträt (Rechtsklick).")
        end
    end)
    mlBtn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        if ns.GetLootMethod() == "master" then
            GameTooltip:AddLine("Zurück auf „Als Gruppe plündern“")
            GameTooltip:AddLine("Zum Beispiel nach dem Raid.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Plündermeister einrichten")
            GameTooltip:AddLine("Setzt dich als Plündermeister – oder dein Ziel, wenn es in der Gruppe ist. Die Schwelle steht danach auf Selten (blau): Alles darunter verteilt das Spiel wie gewohnt.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    mlBtn:HookScript("OnLeave", GameTooltip_Hide)
    p.mlButton = mlBtn
    -- Regeln rechts oben: je nach Lootregel des Raids (Wunschliste, Soft-Reserve oder DKP)
    -- Regeln in einer eigenen Zeile unter dem Plündermeister – nebeneinander überlappten die Texte
    local rules = T.Text(p, "muted")
    rules:SetPoint("TOPLEFT", p.mlInfo, "BOTTOMLEFT", 0, -6)
    rules:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    rules:SetWordWrap(false)

    local lootColumns = {
        { key = "icon", x = 4, icon = true },
        { key = "item", label = "Beute", x = 26, w = 270 },
        { key = "sr", label = "Wunschliste – als Nächstes dran", x = 300, right = -256 },
    }
    local lootList = CreateList(p, lootColumns, function(row)
        row.rollBtn = T.Button(row, "Würfeln", 84, "primary")
        row.rollBtn:SetHeight(19)
        row.rollBtn:SetPoint("RIGHT", -4, 0)
        row.rollBtn:SetScript("OnClick", function(self) ns.Loot:StartRoll(self:GetParent().data) end)
        row.srBtn = T.Button(row, "An SR", 84)
        row.srBtn:SetHeight(19)
        row.srBtn:SetPoint("RIGHT", row.rollBtn, "LEFT", -6, 0)
        row.srBtn:SetScript("OnClick", function(self)
            local d = self:GetParent().data
            if d.tie then
                -- Gleichstand auf der Wunschliste: nur die Betroffenen würfeln
                ns.Loot:StartRoll(d, { tie = d.tie })
                return
            end
            StaticPopup_Show("ELTERNABEND_AWARD", d.link, d.srWinner.label, { name = d.srWinner.name, item = d })
        end)
        -- Passen: Wer laut Wunschliste dran ist, braucht das Item gerade nicht – weiter an den Nächsten (nur heute)
        row.passBtn = T.Button(row, "Passt", 60)
        row.passBtn:SetHeight(19)
        row.passBtn:SetPoint("RIGHT", row.srBtn, "LEFT", -6, 0)
        row.passBtn:SetScript("OnClick", function(self)
            local d = self:GetParent().data
            if not (d and d.srWinner and d.srWinner.prio) then return end
            local who = d.srWinner.name
            ns.WL:Pass(d.itemId, who)
            local nextUp = ns.WL:Next(d.itemId)
            ns.Announce(string.format("%s: %s passt – %s", d.link, ns.ShortName(who),
                nextUp and ("als Nächstes dran: " .. ns.ShortName(nextUp.name)) or "kein weiterer Wunsch im Raid, wird ausgewürfelt"))
            ns:Fire("LOOT_UPDATE")
        end)
        row.passBtn:SetScript("OnEnter", function(self)
            local d = self:GetParent().data
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Passt")
            GameTooltip:AddLine((d and d.srWinner and ns.ShortName(d.srWinner.name) or "Wer dran ist") .. " braucht das Item gerade nicht: "
                .. "Es geht an den Nächsten auf der Wunschliste. Gilt nur für heute – auf der Wunschliste bleibt er stehen.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row.passBtn:SetScript("OnLeave", GameTooltip_Hide)
    end)
    p.lootList = lootList
    lootList.panel:SetPoint("TOPLEFT", 0, -46)
    lootList.panel:SetPoint("RIGHT")
    lootList.panel:SetHeight(36 + ROW_H * 5)
    lootList.onEnter = function(row, d) ShowItemTooltip(row, d.itemId, d.link) end
    lootList.onClick = function(_, d) HandleModifiedItemClick(d.link) end

    -- Aktuelle Würfelrunde
    local top = -22 - (36 + ROW_H * 5) - 14
    local kicker = T.Text(p, "kicker")
    kicker:SetPoint("TOPLEFT", 2, top)
    kicker:SetText("AKTUELLE WÜRFELRUNDE")
    p.rollTitle = T.Text(p, "heading")
    p.rollTitle:SetPoint("TOPLEFT", 2, top - 14)
    p.rollTitle:SetWidth(600)
    p.rollTitle:SetWordWrap(false)
    p.timer = T.Text(p, "title", "RIGHT")
    p.timer:SetPoint("TOPRIGHT", -4, top - 2)

    local endBtn = T.Button(p, "Beenden", 100, "primary")
    endBtn:SetScript("OnClick", function() ns.Loot:EndRoll() end)
    local cancelBtn = T.Button(p, "Abbrechen", 100)
    cancelBtn:SetScript("OnClick", function() ns.Loot:CancelRoll() end)
    local manual = T.EditBox(p, 150, "Spielername")
    local giveBtn = T.Button(p, "Vergeben", 100)
    giveBtn:SetScript("OnClick", function()
        local cur = ns.Loot.current
        local name = strtrim(manual:GetText() or "")
        if cur and name ~= "" then
            StaticPopup_Show("ELTERNABEND_AWARD", cur.link, name, { name = name })
        end
    end)
    Row(p, 0, top - 44, { endBtn, cancelBtn, manual, giveBtn })
    p.endBtn, p.cancelBtn, p.giveBtn = endBtn, cancelBtn, giveBtn

    p.warning = T.Text(p, "small")
    p.warning:SetPoint("LEFT", giveBtn, "RIGHT", 12, 0)
    p.warning:SetPoint("RIGHT", -4, 0)

    local rollColumns = {
        { key = "pos", label = "#", x = 4, w = 22 },
        { key = "name", label = "Spieler", x = 28, w = 150 },
        { key = "roll", label = "Wurf", x = 180, w = 50 },
        { key = "type", label = "Art", x = 232, w = 80 },
        { key = "sr", label = "SR", x = 314, w = 40 }, -- nur bei Soft-Reserve-Raids
        { key = "note", label = "Hinweis", x = 356 },
    }
    local rollList = CreateList(p, rollColumns)
    rollList.panel:SetPoint("TOPLEFT", 0, top - 80)
    rollList.panel:SetPoint("BOTTOMRIGHT")
    rollList.onClick = function(_, r)
        local cur = ns.Loot.current
        if cur then StaticPopup_Show("ELTERNABEND_AWARD", cur.link, ns.ShortName(r.name), { name = r.name }) end
    end
    rollList.onEnter = function(row)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Klicken, um das Item an diesen Spieler zu vergeben")
        GameTooltip:Show()
    end

    local elapsed = 0
    p:SetScript("OnUpdate", function(_, e)
        elapsed = elapsed + e
        if elapsed < 0.2 then return end
        elapsed = 0
        local cur = ns.Loot.current
        if cur and cur.active then
            p.timer:SetText(math.max(0, math.ceil(cur.endsAt - GetTime())))
        else
            p.timer:SetText("")
        end
    end)

    function p:Refresh()
        local method = ns.GetLootMethod()
        -- Knopf nur für die Gruppenleitung
        mlBtn:SetShown(IsInGroup() and UnitIsGroupLeader("player"))
        mlBtn:SetText(method == "master" and "Als Gruppe plündern" or "Plündermeister einrichten")
        if ns.IsMasterLooter() then
            p.mlInfo:SetText(T.Hex("green", "Du bist Plündermeister.") .. T.Hex("muted", "  Öffne eine Leiche, um die Beute hier zu sehen."))
        elseif method == "master" then
            p.mlInfo:SetText("Plündermeister: " .. T.Hex("goldBright", ns.ShortName(ns.Raid:GetMasterLooterName()) or "?"))
        else
            p.mlInfo:SetText(T.Hex("goldBright", "Kein Plündermeister aktiv") .. T.Hex("muted", " – Würfelrunden per /ea roll gehen trotzdem."))
        end

        local mode = ns.Web:LootMode()
        if mode == "wunschliste" then
            rules:SetText("Auf der Wunschliste: „An Prio“ gibt es dem Nächsten in der Prio, bei Gleichstand „Auswürfeln“  ·  ohne Wunsch: Hauptspez /roll 100 vor Zweitspez /roll 50")
            lootColumns[3].head:SetText("WUNSCHLISTE – ALS NÄCHSTES DRAN")
            rollColumns[5].head:SetText("")
        elseif mode == "dkp" then
            rules:SetText("DKP: Bieterrunde, das höchste Gebot gewinnt  ·  ohne Gebot: Hauptspez vor Zweitspez")
            lootColumns[3].head:SetText("SOFT-RESERVE / PRIO")
            rollColumns[5].head:SetText("SR")
        else
            rules:SetText("Reserviert: nur SR würfelt, bei einer Person direkt  ·  sonst Hauptspez vor Zweitspez")
            lootColumns[3].head:SetText("SOFT-RESERVE")
            rollColumns[5].head:SetText("SR")
        end

        local rolling = ns.Loot.current and ns.Loot.current.active
        lootList:SetData(ns.Loot.items, function(row, d)
            local _, _, _, icon = ItemInfo(d.itemId)
            row.cols.icon:SetTexture(icon)
            row.cols.item:SetText(d.link)
            local present = ns.Loot:GetPresentReservers(d.itemId)
            local names = {}
            for _, n in ipairs(present) do table.insert(names, n.label) end
            -- Ohne Soft-Reserve: wer laut Wunschliste (Prio) dran ist
            local prioLabel = #names == 0 and ns.WL:Label(d.itemId)
            if #names > 0 then
                row.cols.sr:SetText(T.Hex("green", table.concat(names, ", ")))
            elseif prioLabel then
                row.cols.sr:SetText(T.Hex("goldBright", "Prio: ") .. T.Hex("green", prioLabel))
            else
                local kind = ns.Loot.ItemKind(d.itemId)
                if kind == "mount" or kind == "pet" then
                    row.cols.sr:SetText(T.Hex("goldBright", ns.Loot.KIND_LABEL[kind]) .. T.Hex("muted", " – alle, die es möchten, /roll 100"))
                elseif kind == "recipe" then
                    row.cols.sr:SetText(T.Hex("goldBright", "Rezept") .. T.Hex("muted", " – nur wer es sofort lernen kann, Gilde zuerst"))
                else
                    if mode == "wunschliste" and not ns.WL:Data() then
                        row.cols.sr:SetText(T.Hex("orange", "Keine Wunschliste geladen"))
                    else
                        row.cols.sr:SetText(T.Hex("dim", mode == "wunschliste"
                            and (#ns.WL:CappedPresent(d.itemId) > 0 and "nur 2. Zweitspec-Item – würfeln" or "kein Wunsch – würfeln") or "–"))
                    end
                end
            end
            d.srWinner = #present == 1 and present[1] or nil
            d.tie = nil
            if not d.srWinner and #present == 0 then
                local nextUp = ns.WL:Next(d.itemId)
                d.srWinner = nextUp and { name = nextUp.name, label = ns.ShortName(nextUp.name), prio = true } or nil
                d.tie = nextUp and nextUp.tie or nil
            end
            row.srBtn:SetText(d.tie and "Auswürfeln" or (d.srWinner and d.srWinner.prio and "An Prio" or "An SR"))
            row.srBtn:SetShown(d.srWinner ~= nil)
            row.passBtn:SetShown(d.srWinner ~= nil and d.srWinner.prio == true and not d.tie)
            row.srBtn:SetEnabled(not (d.tie and rolling))
            row.rollBtn:SetText(ns.DKP:Active() and "Bieten" or "Würfeln")
            row.rollBtn:SetEnabled(not rolling)
            -- Laut Wunschliste ist jemand dran: kein „Würfeln“ daneben, das verwirrt nur. Es kommt wieder, wenn alle
            -- gepasst haben oder keiner davon da ist. Für Ausnahmen gibt es /ea roll [Itemlink].
            local prioTurn = d.srWinner ~= nil and d.srWinner.prio == true and not ns.DKP:Active()
            row.rollBtn:SetShown(not prioTurn)
            row.srBtn:ClearAllPoints()
            if prioTurn then
                row.srBtn:SetPoint("RIGHT", -4, 0)
            else
                row.srBtn:SetPoint("RIGHT", row.rollBtn, "LEFT", -6, 0)
            end
        end)

        local cur = ns.Loot.current
        if cur then
            p.rollTitle:SetText((cur.active and "" or T.Hex("muted", "Beendet: ")) .. cur.link)
        else
            p.rollTitle:SetText(T.Hex("dim", "Gerade wird nichts ausgewürfelt"))
        end
        p.endBtn:SetEnabled(cur ~= nil and cur.active == true)
        p.cancelBtn:SetEnabled(cur ~= nil)
        p.giveBtn:SetEnabled(cur ~= nil)
        p.warning:SetText(cur and cur.secretRolls and T.Hex("orange", "Chat-Sperre: Würfe während des Kampfes sind nicht lesbar – bitte danach würfeln.") or "")

        local playerHex = {}
        for _, m in ipairs(ns.Raid.members) do playerHex[m.key] = ClassHex(m.classFile) end

        rollList:SetData(ns.Loot:GetSortedRolls(), function(row, r, i)
            local col = row.cols
            col.pos:SetText(T.Hex("muted", i))
            col.name:SetText("|c" .. (playerHex[r.key] or T.hex.cream) .. ns.ShortName(r.name) .. "|r")
            col.roll:SetText(T.Hex("goldBright", r.roll))
            local typeColor = r.label == "SR" and "green" or ((r.label == "MS" or r.tier == 2) and "cream" or (r.valid and "muted" or "red"))
            col.type:SetText(T.Hex(typeColor, r.label))
            col.sr:SetText(mode ~= "wunschliste" and r.sr and T.Hex("green", "ja") or "")
            local notes = {}
            if r.label == "nicht dabei" then
                table.insert(notes, "nicht im Gleichstand")
            elseif not r.valid then
                table.insert(notes, string.format("Bereich %d-%d", r.min, r.max))
            end
            if r.capped then table.insert(notes, "heute schon ein Zweitspez-Item")
            elseif r.had then table.insert(notes, "heute schon Beute") end
            if r.rerolls then table.insert(notes, "mehrfach gewürfelt (" .. (r.rerolls + 1) .. "x)") end
            col.note:SetText(T.Hex("orange", table.concat(notes, ", ")))
        end)
    end

    return p
end

-- Reiter: Beute » Vergeben (alles, was im Raid vergeben wurde) ------------
function UI:CreateHistoryPanel()
    local p = self:NewPanel()

    -- Nur die Liste; den Raid-Bericht für die Webseite gibt es unter Raid » Webseite
    local clear = T.Button(p, "Leeren", 80)
    clear:SetScript("OnClick", function() StaticPopup_Show("ELTERNABEND_CLEAR_HISTORY") end)
    Row(p, 0, 0, { clear })
    local hint = T.Text(p, "muted")
    hint:SetPoint("LEFT", clear, "RIGHT", 12, 0)
    hint:SetText("Was im Raid vergeben wurde – steht automatisch im Raid-Bericht (Raid » Webseite).")

    local columns = {
        { key = "time", label = "Zeit", x = 4, w = 96 },
        { key = "item", label = "Item", x = 102, w = 260 },
        { key = "winner", label = "Gewinner", x = 366, w = 120 },
        { key = "type", label = "Art", x = 488, w = 80 },
        { key = "roll", label = "Wurf", x = 570, w = 40 },
        { key = "note", label = "Hinweis", x = 612 },
    }
    local list = CreateList(p, columns)
    list.panel:SetPoint("TOPLEFT", 0, -38)
    list.panel:SetPoint("BOTTOMRIGHT")
    list.onEnter = function(row, h) ShowItemTooltip(row, h.itemId, h.link) end
    list.onClick = function(_, h) HandleModifiedItemClick(h.link) end
    p.empty = T.Text(list.panel, "muted", "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetText("Noch keine Beute vergeben. Was im Raid verteilt wird, steht hier.")

    function p:Refresh()
        p.empty:SetShown(#ns.db.history == 0)
        list:SetData(ns.db.history, function(row, h)
            local col = row.cols
            col.time:SetText(T.Hex("muted", date("%d.%m. %H:%M", h.time)))
            col.item:SetText(h.link)
            col.winner:SetText(h.winner)
            col.type:SetText(h.sr and T.Hex("green", "SR") or (h.label == "Wunschliste" and T.Hex("goldBright", h.label) or h.label))
            col.roll:SetText(h.roll or "")
            local notes = {}
            if h.trade then table.insert(notes, T.Hex("goldBright", "per Handel")) end
            if h.by then table.insert(notes, T.Hex("muted", "vergeben von " .. h.by)) end
            if h.zone and h.zone ~= "" then table.insert(notes, T.Hex("muted", h.zone)) end
            col.note:SetText(table.concat(notes, "  "))
        end)
    end

    return p
end

-- Reiter: Ruhmeshalle – die Erstkills der Gilde ------------------------------
-- Unterreiter Raid » Abstimmung: Frage stellen (Leitung), abstimmen, wer wie gestimmt hat
function UI:CreateVotePanel()
    local p = self:NewPanel()
    local V = ns.Vote
    local LEFT_W = 330

    -- Links: neue Abstimmung (für die Leitung)
    local new = StartCard(p, "Neue Abstimmung", 0)
    new:SetPoint("TOPLEFT")
    new:SetPoint("BOTTOMLEFT")
    new:SetWidth(LEFT_W)
    local inner = LEFT_W - 32
    p.question = T.EditBox(new, inner, "Frage, z. B. „Noch ein Boss?“")
    p.question:SetPoint("TOPLEFT", 16, -32)
    p.question:SetMaxLetters(V.MAX_LEN)
    -- Schnellwahl für häufige Fragen
    local QUICK = { "Noch ein Boss?", "Kurze Pause?", "Nächste Woche weiter?" }
    local prev
    for i, q in ipairs(QUICK) do
        local b = T.Button(new, q, inner)
        b:SetHeight(22)
        b:SetPoint("TOPLEFT", prev or p.question, "BOTTOMLEFT", 0, i == 1 and -8 or -4)
        b:SetScript("OnClick", function() p.question:SetText(q) end)
        prev = b
    end
    ns.db.vote = ns.db.vote or { announce = true }
    p.announce = T.Checkbox(new, "Frage auch im Raidchat ansagen")
    p.announce:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -10)
    p.announce:SetChecked(ns.db.vote.announce ~= false)
    p.announce.onChange = function(checked) ns.db.vote.announce = checked end
    p.start = T.Button(new, "Abstimmung starten", inner, "primary")
    p.start:SetPoint("TOPLEFT", p.announce, "BOTTOMLEFT", 0, -10)
    p.start:SetScript("OnClick", function()
        p.question:ClearFocus()
        if V:Start(p.question:GetText(), ns.db.vote.announce ~= false) then p.question:SetText("") end
    end)
    p.stop = T.Button(new, "Beenden", (inner - 8) / 2)
    p.stop:SetPoint("TOPLEFT", p.start, "BOTTOMLEFT", 0, -8)
    p.stop:SetScript("OnClick", function() V:End() end)
    p.post = T.Button(new, "Ergebnis posten", (inner - 8) / 2)
    p.post:SetPoint("LEFT", p.stop, "RIGHT", 8, 0)
    p.post:SetScript("OnClick", function() V:Announce() end)
    p.post:SetScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Ergebnis posten")
        GameTooltip:AddLine("Schreibt das Ergebnis in den Raidchat, z. B. „29 dafür, 1 dagegen, 10 passt beides“ – so sehen es alle, auch ohne Addon.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.post:SetScript("OnLeave", GameTooltip_Hide)
    p.leadHint = T.Text(new, "muted")
    p.leadHint:SetPoint("TOPLEFT", p.stop, "BOTTOMLEFT", 0, -12)
    p.leadHint:SetWidth(inner)
    p.leadHint:SetJustifyH("LEFT")
    p.leadHint:SetSpacing(3)

    -- Rechts: aktuelle Abstimmung
    local cur = StartCard(p, "Abstimmung", 0)
    cur:SetPoint("TOPLEFT", new, "TOPRIGHT", 12, 0)
    cur:SetPoint("BOTTOMRIGHT")
    p.title = T.Text(cur, "heading")
    p.title:SetPoint("TOPLEFT", cur.kicker, "BOTTOMLEFT", 0, -8)
    p.title:SetPoint("RIGHT", -16, 0)
    p.title:SetJustifyH("LEFT")
    p.sub = T.Text(cur, "muted")
    p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -4)
    p.sub:SetPoint("RIGHT", -16, 0)
    p.sub:SetJustifyH("LEFT")
    p.vote = {}
    p.cols = {}
    for i, choice in ipairs(V.CHOICES) do
        local b = T.Button(cur, choice.label, 150)
        b:SetHeight(28)
        if i == 1 then b:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -12) else b:SetPoint("LEFT", p.vote[i - 1], "RIGHT", 8, 0) end
        b:SetScript("OnClick", function() V:Cast(i) end)
        p.vote[i] = b
        local col = CreateFrame("Frame", nil, cur)
        col.head = T.Text(col, "heading")
        col.head:SetPoint("TOPLEFT")
        col.names = T.Text(col, "small")
        col.names:SetPoint("TOPLEFT", col.head, "BOTTOMLEFT", 0, -6)
        col.names:SetPoint("RIGHT")
        col.names:SetJustifyH("LEFT")
        col.names:SetJustifyV("TOP")
        col.names:SetSpacing(3)
        p.cols[i] = col
    end
    local COL_GAP = 12
    cur:SetScript("OnSizeChanged", function(_, w)
        local colW = (w - 32 - 2 * COL_GAP) / 3
        for i, col in ipairs(p.cols) do
            col:ClearAllPoints()
            col:SetPoint("TOPLEFT", p.vote[1], "BOTTOMLEFT", (i - 1) * (colW + COL_GAP), -16)
            col:SetSize(colW, 200)
            col.names:SetWidth(colW)
        end
    end)
    p.missing = T.Text(cur, "muted")
    p.missing:SetPoint("BOTTOMLEFT", 16, 14)
    p.missing:SetPoint("RIGHT", -16, 0)
    p.missing:SetJustifyH("LEFT")
    p.missing:SetSpacing(3)

    local function Names(list)
        local out = {}
        for _, e in ipairs(list) do
            local m = ns.Members and ns.Members:Find(e.name)
            local classFile = m and m.classFile
            if not classFile then
                for _, r in ipairs(ns.Raid.members) do
                    if ns.SameName(r.name, e.name) then classFile = r.classFile end
                end
            end
            out[#out + 1] = "|c" .. ClassHex(classFile) .. (ns.ShortName(e.name) or e.name) .. "|r"
        end
        return table.concat(out, ", ")
    end

    p.Refresh = function()
        local v = V.current
        local lead = V.CanStart()
        p.start:SetEnabled(lead and not (v and v.open))
        p.stop:SetEnabled(lead and v ~= nil and v.open)
        p.post:SetEnabled(lead and v ~= nil)
        p.leadHint:SetText(lead and "Alle mit Addon bekommen ein kleines Fenster mit drei Knöpfen. Haben alle abgestimmt, sagt dir das Addon Bescheid – dann „Ergebnis posten“."
            or "Abstimmungen startet die Leitung der Gruppe (Leiter oder Assistent). Du stimmst rechts oder im Fenster ab.")
        if not v then
            p.title:SetText("Gerade läuft keine Abstimmung.")
            p.sub:SetText("Stellt die Leitung eine Frage, kannst du hier und im kleinen Fenster abstimmen.")
            for _, b in ipairs(p.vote) do b:Hide() end
            for _, col in ipairs(p.cols) do col:Hide() end
            p.missing:SetText("")
            return
        end
        p.title:SetText(v.question)
        local t = V:Tally()
        local state = v.open and (v.complete and T.Hex("green", "alle haben abgestimmt") or T.Hex("green", "läuft"))
            or T.Hex("goldBright", "beendet")
        p.sub:SetText("von " .. (ns.ShortName(v.host) or "?") .. "  ·  " .. state .. "  ·  " .. V:CountText())
        local mine = V:Mine()
        for i, b in ipairs(p.vote) do
            local choice = V.CHOICES[i]
            b:Show()
            b:SetEnabled(v.open)
            b:SetText(mine == i and T.Hex(choice.color, "» " .. choice.label .. " «") or choice.label)
        end
        for i, col in ipairs(p.cols) do
            col:Show()
            local choice = V.CHOICES[i]
            col.head:SetText(T.Hex(choice.color, choice.label .. "  " .. #t[i]))
            col.names:SetText(#t[i] > 0 and Names(t[i]) or T.Hex("muted", "–"))
        end
        if #t.missing > 0 and v.open then
            p.missing:SetText("Noch nicht abgestimmt (" .. #t.missing .. "): " .. Names(t.missing))
        else
            p.missing:SetText("")
        end
    end
    return p
end

-- Reiter: Webseite ---------------------------------------------------------
local function InfoCard(parent, kicker, heading, body)
    local card = T.Panel(parent)
    local k = T.Text(card, "kicker")
    k:SetPoint("TOPLEFT", 20, -18)
    k:SetText(kicker:upper())
    local h = T.Text(card, "heading")
    h:SetPoint("TOPLEFT", k, "BOTTOMLEFT", 0, -6)
    h:SetText(heading)
    local b = T.Text(card, "body")
    b:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12)
    b:SetPoint("RIGHT", -20, 0)
    b:SetSpacing(4)
    b:SetText(body)
    card.status = T.Text(card, "small")
    card.status:SetPoint("BOTTOMLEFT", 20, 60)
    card.status:SetPoint("RIGHT", -20, 0)
    card.status:SetSpacing(4)
    return card
end

function UI:CreateWebPanel()
    local p = self:NewPanel()
    local half = (CONTENT_W - 16) / 2

    local left = InfoCard(p, "Vom Raidplaner", "Raid ins Spiel holen",
        "1.  Auf " .. ns.WEBSITE .. " den Raidplaner öffnen.\n" ..
        "2.  Beim Raid den Text „Für das Addon“ kopieren.\n" ..
        "3.  Hier „Raid einfügen“ klicken und mit Strg+V einfügen.\n\n" ..
        T.Hex("muted", "Danach siehst du Anmeldungen, Ersatzbank und Wunschlisten direkt im Spiel – " ..
        "und wer angemeldet ist, aber noch fehlt."))
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(half)
    local imp = T.Button(left, "Raid einfügen", 140, "primary")
    imp:SetScript("OnClick", function() UI:ShowImport() end)
    local drop = T.Button(left, "Raid entfernen", 130)
    drop:SetScript("OnClick", function()
        ns.db.plan = nil
        ns.WL:Clear()
        ns.DKP:Clear()
        ns:Fire("ROSTER_UPDATE")
    end)
    imp:SetPoint("BOTTOMLEFT", 20, 20)
    drop:SetPoint("LEFT", imp, "RIGHT", 8, 0)

    local right = InfoCard(p, "Für die Webseite", "Raid-Bericht",
        "Während des Raids schreibt das Addon mit, wer da ist, welche Bosse fallen und wer welche Beute bekommt.\n\n" ..
        "Er startet von selbst in der Raid-Instanz und endet nur von Hand: nach dem Raid „Raid-Bericht beenden“. " ..
        "Mit der App kommt er dann von selbst auf die Webseite, sonst „Bericht erzeugen“ und im Raidplaner unter " ..
        "„Für die Gildenleitung“ einfügen. Wer den Raid verlässt, wird daran erinnert.")
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(half)
    local report = T.Button(right, "Bericht erzeugen", 150, "primary")
    report:SetScript("OnClick", function() UI:ShowReport() end)
    local toggle = T.Button(right, "Raid-Bericht starten", 180)
    toggle:SetScript("OnClick", function()
        if ns.Web:IsRunning() then ns.Web:EndSession() else ns.Web:StartSession() end
    end)
    report:SetPoint("BOTTOMLEFT", 20, 20)
    toggle:SetPoint("LEFT", report, "RIGHT", 8, 0)
    -- Kampflog für Warcraft Logs: läuft mit dem Raid-Bericht (CombatLog.lua)
    local logBox = T.Checkbox(right, "Kampflog für Warcraft Logs")
    logBox:SetPoint("LEFT", toggle, "RIGHT", 14, 0)
    logBox.onChange = function(on)
        ns.db.settings.combatLog = on
        if on then ns.CombatLog:Follow() end
        p:Refresh()
    end
    logBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Kampflog für Warcraft Logs")
        GameTooltip:AddLine("Solange der Raid-Bericht läuft, schreibt das Spiel das Kampflog mit (erweitertes Kampflog). " ..
            "Nach dem Raid die Datei Logs/WoWCombatLog.txt mit dem Uploader von Warcraft Logs hochladen. " ..
            "Es reicht, wenn einer im Raid loggt: Automatisch loggt darum nur die Raidleitung, alle anderen nicht. " ..
            "Als Reserve von Hand: /ea log", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    logBox:SetScript("OnLeave", GameTooltip_Hide)
    p.logBox = logBox

    function p:Refresh()
        local plan = ns.db.plan
        if plan then
            local counts = {}
            for _, s in pairs(plan.signups) do counts[s.status] = (counts[s.status] or 0) + 1 end
            left.status:SetText(T.Hex("goldBright", plan.title or "Raid") .. "  " .. T.Hex("muted", plan.date or "") .. "\n" ..
                string.format("%d dabei  ·  %d Ersatzbank  ·  %d vielleicht  ·  %s",
                    counts.dabei or 0, counts.ersatz or 0, counts.vielleicht or 0,
                    ns.Web:LootMode() == "wunschliste" and (select(1, ns.WL:WishCount()) .. " Wünsche")
                        or (ns.SR:Count() .. " Soft-Reserves")))
        else
            left.status:SetText(T.Hex("dim", "Noch kein Raid geladen."))
        end
        drop:SetEnabled(plan ~= nil)

        local s = ns.db.session
        if s then
            local players, kills, loot = 0, 0, 0
            for _ in pairs(s.players) do players = players + 1 end
            for _, b in ipairs(s.bosses) do if b.kill then kills = kills + 1 end end
            for _, h in ipairs(ns.db.history) do if h.session == s.id then loot = loot + 1 end end
            local head = s.ended and T.Hex("muted", "Beendet: ") or T.Hex("green", "Läuft seit ")
            right.status:SetText(head .. date("%d.%m. %H:%M", s.start) .. (s.instance and ("  ·  " .. s.instance) or "") .. "\n" ..
                string.format("%d Spieler  ·  %d Bosse besiegt  ·  %d Items vergeben", players, kills, loot))
        else
            right.status:SetText(T.Hex("dim", "Noch kein Raid-Bericht. Er startet von selbst, sobald ihr eine Raid-Instanz betretet."))
        end
        if ns.CombatLog:Available() then
            right.status:SetText(right.status:GetText() .. "\n" .. (ns.CombatLog:IsOn() and T.Hex("green", "Kampflog läuft")
                or T.Hex("muted", "Kampflog aus")) .. T.Hex("muted", "  ·  für Warcraft Logs"))
        end
        logBox:SetChecked(ns.db.settings.combatLog ~= false)
        report:SetEnabled(s ~= nil)
        toggle:SetText(ns.Web:IsRunning() and "Raid-Bericht beenden" or "Raid-Bericht starten")
    end

    return p
end

-- Unterreiter: Raidgruppen (aus dem Raidplaner, im Spiel nachbauen) -------------------
function UI:CreateRaidGroupsPanel()
    local p = self:NewPanel()
    local R = ns.Raid
    local ROLE_SHORT = { tank = "Tank", heal = "Heiler", dd = "DD" }

    local build = T.Button(p, "Gruppen bauen", 150, "primary")
    build:SetScript("OnClick", function() R:BuildGroups() end)
    local invite = T.Button(p, "Fehlende einladen", 150)
    invite:SetScript("OnClick", function() R:InviteMissing() end)
    local open = T.Button(p, "Einladungen öffnen", 170)
    open:SetScript("OnClick", function() ns.RaidInvite:Toggle() end)
    open:SetScript("OnEnter", InviteTip)
    open:SetScript("OnLeave", GameTooltip_Hide)
    p.openInvites = open
    local announce = T.Button(p, "Im Raid ansagen", 140)
    announce:SetScript("OnClick", function() R:AnnounceGroups() end)
    local import = T.Button(p, "Raid einfügen", 120)
    import:SetScript("OnClick", function() UI:ShowImport() end)
    Row(p, 0, 0, { build, open, invite, announce, import })

    p.status = T.Text(p, "small")
    p.status:SetPoint("TOPLEFT", 4, -36)
    p.status:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    p.status:SetWordWrap(false)

    p.empty = T.Text(p, "body")
    p.empty:SetPoint("TOPLEFT", 4, -60)
    p.empty:SetWidth(760)
    p.empty:SetSpacing(4)
    p.empty:SetText("Noch keine Raidgruppen geladen.\n\n"
        .. T.Hex("muted", "Auf der Webseite im Raidplaner beim Raid unter „Raidgruppen planen“ die Fünfergruppen festlegen (oder den Vorschlag lassen), "
        .. "dann den Text unter „Für das Addon Elternabend“ kopieren und hier mit „Raid einfügen“ einfügen. "
        .. "Im Schlachtzug sortiert „Gruppen bauen“ alle in ihre Gruppe."))

    local gap, top = 10, 60
    local cardW = math.floor((CONTENT_W - 3 * gap) / 4)
    local cardH = 150
    p.cards = {}
    for g = 1, 8 do
        local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
        local card = T.Panel(p)
        card:SetSize(cardW, cardH)
        card:SetPoint("TOPLEFT", col * (cardW + gap), -top - row * (cardH + gap))
        card.title = T.Text(card, "kicker")
        card.title:SetPoint("TOPLEFT", 12, -10)
        card.title:SetText("GRUPPE " .. g)
        card.count = T.Text(card, "muted", "RIGHT")
        card.count:SetPoint("TOPRIGHT", -12, -9)
        card.lines = {}
        for i = 1, 5 do
            local name = T.Text(card, "small")
            name:SetPoint("TOPLEFT", 12, -8 - i * 22)
            name:SetWidth(cardW - 100)
            name:SetWordWrap(false)
            local note = T.Text(card, "muted", "RIGHT")
            note:SetPoint("TOPRIGHT", -12, -8 - i * 22)
            card.lines[i] = { name = name, note = note }
        end
        p.cards[g] = card
    end

    p.rest = T.Text(p, "muted")
    p.rest:SetPoint("TOPLEFT", 4, -top - 2 * (cardH + gap) - 4)
    p.rest:SetPoint("RIGHT", p, "RIGHT", -4, 0)
    p.rest:SetWordWrap(false)

    function p:Refresh()
        local view = R:GroupView()
        local has = view ~= nil
        p.empty:SetShown(not has)
        p.rest:SetShown(has)
        for _, card in ipairs(p.cards) do card:SetShown(has) end
        local leader = UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
        build:SetEnabled(has and IsInRaid() and leader and not R.build)
        invite:SetEnabled(has and (not IsInGroup() or leader))
        open:SetEnabled(ns.RaidInvite:IsOpen() or ns.RaidInvite:MayOpen())
        open:SetText(ns.RaidInvite:IsOpen() and "Einladungen schließen" or "Einladungen öffnen")
        announce:SetEnabled(has and IsInGroup())
        if not has then
            p.status:SetText("")
            return
        end

        local planned, present, missing = 0, 0, 0
        local plannedKeys = {}
        for g, card in ipairs(p.cards) do
            local list = view[g]
            local here = 0
            for i, line in ipairs(card.lines) do
                local e = list[i]
                if e then
                    planned = planned + 1
                    local classFile = (e.member and e.member.classFile) or ClassFileFromName(e.class)
                    local role = ROLE_SHORT[e.role]
                    if e.member then plannedKeys[e.member.key] = true end
                    if e.state == "missing" then
                        missing = missing + 1
                        line.name:SetText(T.Hex("dim", ns.ShortName(e.name)))
                        local gm = ns.Members and ns.Members:Find(e.name)
                        line.note:SetText(gm and gm.online and T.Hex("orange", "nicht im Raid") or T.Hex("dim", "fehlt"))
                    else
                        present = present + 1
                        here = here + 1
                        line.name:SetText("|c" .. ClassHex(classFile) .. ns.ShortName(e.name) .. "|r")
                        if e.state == "wrong" then
                            line.note:SetText(T.Hex("orange", "in Gruppe " .. (e.member.group or "?")))
                        else
                            line.note:SetText(T.Hex("muted", role or ""))
                        end
                    end
                else
                    line.name:SetText(T.Hex("dim", "– frei –"))
                    line.note:SetText("")
                end
            end
            card.count:SetText(#list > 0 and (here .. "/" .. #list) or "")
        end

        -- Im Raid, aber nicht eingeplant
        local extra = {}
        for _, m in ipairs(R.members) do
            if not plannedKeys[m.key] then table.insert(extra, ns.ShortName(m.name)) end
        end
        p.rest:SetText(#extra > 0 and ("Nicht eingeplant (" .. #extra .. "): " .. table.concat(extra, ", ")
            .. "  –  kommen auf freie Plätze") or "")

        local wrong = R:GroupMismatches()
        local plan = ns.db.plan
        local text = (plan.title or "Raid") .. "  ·  " .. present .. " von " .. planned .. " geplanten Spielern da"
        if R.build then
            text = text .. "  ·  " .. T.Hex("goldBright", "baue Gruppen …")
        elseif not IsInRaid() then
            text = text .. "  ·  " .. T.Hex("muted", "noch kein Schlachtzug")
        elseif wrong > 0 then
            text = text .. "  ·  " .. T.Hex("orange", wrong .. (wrong == 1 and " steht falsch" or " stehen falsch"))
        else
            text = text .. "  ·  " .. T.Hex("green", "Gruppen stehen")
        end
        p.status:SetText(text)
    end

    return p
end

-- Reiter: Leitung – Gildenchronik (nur Offiziere und Gildenleitung) -------------------
function UI:CreateLeadPanel()
    local p = self:NewPanel()
    local L = ns.GuildLog
    local M = ns.Members
    local rightWidth = 420
    local leftWidth = CONTENT_W - rightWidth - 12

    -- Links: Chronik mit Filter
    local FILTERS = { { nil, "Alle", 60 }, { "join", "Eintritte", 86 }, { "leave", "Austritte", 86 }, { "back", "Wieder da", 90 }, { "rank", "Ränge", 70 }, { "level", "Stufe 60", 80 }, { "jubilee", "Jubiläen", 84 } }
    p.filterButtons = {}
    local buttons = {}
    for i, f in ipairs(FILTERS) do
        local b = T.Button(p, f[2], f[3])
        b:SetScript("OnClick", function()
            p.filter = f[1]
            p:Refresh()
        end)
        p.filterButtons[i] = b
        buttons[i] = b
    end
    Row(p, 0, 0, buttons)

    local columns = {
        { key = "time", label = "Wann", x = 4, w = 86 },
        { key = "kind", label = "Was", x = 92, w = 70 },
        { key = "name", label = "Wer", x = 164, w = 150 },
        { key = "text", label = "", x = 316, right = -6 },
    }
    local list = CreateList(p, columns)
    list.panel:SetPoint("TOPLEFT", 0, -36)
    list.panel:SetPoint("BOTTOMLEFT")
    list.panel:SetWidth(leftWidth)
    p.chronik = list -- für Tests
    list.onEnter = function(row, e)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|c" .. ClassHex(e.class) .. ns.ShortName(e.name) .. "|r")
        GameTooltip:AddLine(date("%d.%m.%Y, %H:%M Uhr", e.t), 0.78, 0.75, 0.68)
        GameTooltip:AddLine(L.Describe(e), 1, 1, 1, true)
        if e.old then GameTooltip:AddLine("Aus Blizzards Gildenprotokoll – Zeit ungefähr", 0.6, 0.6, 0.6)
        elseif e.since then GameTooltip:AddLine("Bemerkt beim Abgleich – passiert seit " .. date("%d.%m. %H:%M", e.since), 0.6, 0.6, 0.6) end
        if e.type == "leave" then
            if e.joined then
                GameTooltip:AddLine("Eingetreten am " .. date("%d.%m.%Y", e.joined) .. " – war " .. L.Duration(math.max(0, e.t - e.joined)) .. " dabei", 0.95, 0.86, 0.6, true)
            elseif e.before then
                GameTooltip:AddLine("Eingetreten vor dem " .. date("%d.%m.%Y", e.before) .. " – weiter reicht deine Chronik nicht zurück", 0.6, 0.6, 0.6, true)
            else
                GameTooltip:AddLine("Eintritt unbekannt", 0.6, 0.6, 0.6)
            end
        end
        local m = M:Find(e.name)
        if m and m.main then GameTooltip:AddLine("Twink von " .. m.main.display, 0.78, 0.75, 0.68) end
        local rest
        if e.type == "leave" and e.name and not m then
            local main
            rest, main = M:LeftBehind(e.name, e.main)
            GameTooltip:AddLine(" ")
            if main then GameTooltip:AddLine("War Twink von " .. main.display .. " – der ist noch in der Gilde", 0.78, 0.75, 0.68, true)
            elseif e.main then GameTooltip:AddLine("War Twink von " .. ns.ShortName(e.main) .. " – auch nicht mehr in der Gilde", 0.78, 0.75, 0.68, true) end
            if #rest > 0 then
                GameTooltip:AddLine("Noch in der Gilde:", 0.84, 0.69, 0.35)
                for i, c in ipairs(rest) do
                    if i > 12 then GameTooltip:AddLine("… und " .. (#rest - 12) .. " weitere", 0.6, 0.6, 0.6); break end
                    GameTooltip:AddLine("|c" .. ClassHex(c.classFile) .. c.display .. "|r" .. (c == main and "  (Main)" or "")
                        .. T.Hex("muted", "  ·  " .. (c.rank or "?") .. (c.level and (", Stufe " .. c.level) or "")), 1, 1, 1)
                end
            else
                GameTooltip:AddLine("Keine weiteren Charaktere in der Gilde bekannt", 0.6, 0.6, 0.6, true)
            end
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine("Klick: anflüstern" .. (m and "" or " (klappt nur, wenn er oder sie gerade online ist)"), 0.84, 0.69, 0.35, true)
        if m and L.Congrats(e) then GameTooltip:AddLine("Rechtsklick: im Gildenchat gratulieren", 0.84, 0.69, 0.35) end
        if rest and #rest > 0 then GameTooltip:AddLine("Rechtsklick: in der Mitgliederliste zeigen", 0.84, 0.69, 0.35) end
        GameTooltip:Show()
    end
    -- Klick: Flüsterfenster öffnen (z. B. um nach einem Austritt nachzufragen).
    -- Rechtsklick bei Jubiläum oder Stufe 60: Glückwunsch für den Gildenchat vorschlagen (abschicken muss man selbst)
    list.onClick = function(_, e, button)
        if button ~= "RightButton" then
            if e.name and not ns.IsSecret(e.name) then Whisper(e.name) end
            return
        end
        if e.type == "leave" and e.name and not M:Find(e.name) then
            local rest = M:LeftBehind(e.name, e.main)
            if #rest == 0 then return end
            UI:Show("mitglieder")
            UI.panels.mitglieder:ShowOnly(rest, "Noch da von " .. ns.ShortName(e.name))
            return
        end
        local text = L.Congrats(e)
        if not text or not M:Find(e.name) then return end
        UI:TextDialog("Glückwunsch im Gildenchat", "So geht der Text in den Gildenchat – du kannst ihn vorher ändern.", text, function(msg)
            msg = strtrim(((msg or ""):gsub("[\r\n]+", " ")))
            if msg == "" then return false end
            if #msg > 250 then msg = (msg:sub(1, 250):gsub("[\192-\255][\128-\191]*$", "")) end
            ns.WhenChatFree(function() C_ChatInfo.SendChatMessage(msg, "GUILD") end)
        end, "In den Gildenchat")
    end
    p.empty = T.Text(list.panel, "muted", "CENTER")
    p.empty:SetPoint("CENTER", 0, 0)
    p.empty:SetWidth(leftWidth - 80)
    p.empty:SetSpacing(3)

    -- Rechts oben: Zahlen
    local stats = StartCard(p, "Die Gilde in Zahlen", 196)
    stats:SetPoint("TOPRIGHT")
    stats:SetWidth(rightWidth)
    p.numbers = {}
    local numW = math.floor((rightWidth - 32) / 4)
    for i, label in ipairs({ "Spieler", "Charaktere", "Online", "Ø Stufe" }) do
        local value = T.Text(stats, "heading", "CENTER")
        value:SetPoint("TOPLEFT", 16 + (i - 1) * numW, -34)
        value:SetWidth(numW)
        local kicker = T.Text(stats, "kicker", "CENTER")
        kicker:SetPoint("TOP", value, "BOTTOM", 0, -4)
        kicker:SetWidth(numW)
        kicker:SetText(label:upper())
        p.numbers[i] = value
    end
    p.month = T.Text(stats, "small")
    p.month:SetPoint("TOPLEFT", 16, -84)
    p.month:SetWidth(rightWidth - 32)
    -- Klassen in drei Spalten, jede in ihrer Klassenfarbe
    p.classCells = {}
    local cellW = math.floor((rightWidth - 32) / 3)
    for i = 1, 12 do
        local cell = T.Text(stats, "small")
        cell:SetPoint("TOPLEFT", 16 + ((i - 1) % 3) * cellW, -108 - math.floor((i - 1) / 3) * 17)
        cell:SetWidth(cellW - 6)
        cell:SetWordWrap(false)
        p.classCells[i] = cell
    end
    p.since = T.Text(stats, "muted")
    p.since:SetPoint("BOTTOMLEFT", 16, 10)
    -- Klassenliste für die Webseite (Name, Klasse, Stufe, Rang, Main/Twink)
    local roster = T.Button(stats, "Für die Webseite", 130)
    roster:SetHeight(20)
    roster:SetPoint("BOTTOMRIGHT", -12, 8)
    roster:SetScript("OnClick", function() UI:ShowRoster() end)
    roster:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Klassenliste für die Webseite")
        GameTooltip:AddLine("Erstellt einen Text mit allen Mitgliedern: Name, Klasse, Stufe, Rang und wer wessen Twink ist. "
            .. "Kopieren und auf " .. ns.WEBSITE .. " unter Gilde » Klassenliste einfügen.", 1, 1, 1, true)
        GameTooltip:AddLine("Nicht dabei: wann jemand zuletzt online war und die Notizen.", 0.78, 0.75, 0.68, true)
        GameTooltip:Show()
    end)
    roster:SetScript("OnLeave", GameTooltip_Hide)
    -- Erste Schritte der Mitglieder: wer hat noch etwas offen?
    local steps = T.Button(stats, "Erste Schritte", 110)
    steps:SetHeight(20)
    steps:SetPoint("RIGHT", roster, "LEFT", -8, 0)
    steps:SetScript("OnClick", function() UI:ShowStepsReport() end)
    steps:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Erste Schritte der Mitglieder")
        GameTooltip:AddLine("Zeigt, wer bei den ersten Schritten noch etwas offen hat (Discord, Main, Berufe, Spielzeiten, "
            .. "Raidtermine) – und welche Neuen sich noch gar nicht gemeldet haben.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    steps:SetScript("OnLeave", GameTooltip_Hide)

    -- Rechts unten: lange nicht online
    local inactive = StartCard(p, "Lange nicht online", 0)
    inactive:SetPoint("TOPRIGHT", stats, "BOTTOMRIGHT", 0, -12)
    inactive:SetPoint("BOTTOMRIGHT")
    inactive:SetWidth(rightWidth)
    p.threshold = T.Button(inactive, "", 130)
    p.threshold:SetHeight(20)
    p.threshold:SetPoint("TOPRIGHT", -12, -8)
    p.threshold:SetScript("OnClick", function() L:NextThreshold() end)
    p.threshold:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Ab wann gilt jemand als lange weg?")
        GameTooltip:AddLine("Klick wechselt zwischen 1, 2, 3, 6 und 12 Monaten. Gilt für diese Liste und für die Meldung "
            .. "„Wieder da“, wenn so jemand wieder einloggt.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.threshold:SetScript("OnLeave", GameTooltip_Hide)
    local inColumns = {
        { key = "name", label = "Spieler", x = 4, w = 150 },
        { key = "rank", label = "Rang", x = 156, w = 96 },
        { key = "last", label = "Zuletzt online", x = 254, right = -6 },
    }
    local inList = CreateList(inactive, inColumns)
    inList.panel:SetPoint("TOPLEFT", 6, -30)
    inList.panel:SetPoint("BOTTOMRIGHT", -6, 6)
    inList.panel:SetBackdrop(nil)
    inList.onEnter = function(row, d)
        local m = d.member
        GameTooltip:SetOwner(row, "ANCHOR_LEFT")
        GameTooltip:AddLine("|c" .. ClassHex(m.classFile) .. m.display .. "|r")
        GameTooltip:AddLine((m.class or "") .. ", Stufe " .. (m.level or "?") .. " · " .. (m.rank or ""), 1, 1, 1)
        GameTooltip:AddLine("Zuletzt online am " .. date("%d.%m.%Y", d.last) .. " (vor " .. L.Duration(d.away, true) .. ")", 0.78, 0.75, 0.68)
        if #m.twinks > 0 then
            local names = {}
            for _, t in ipairs(m.twinks) do table.insert(names, t.display) end
            GameTooltip:AddLine("Twinks (auch nicht online): " .. table.concat(names, ", "), 0.78, 0.75, 0.68, true)
        end
        GameTooltip:Show()
    end
    p.inEmpty = T.Text(inactive, "muted", "CENTER")
    p.inEmpty:SetPoint("CENTER", 0, -10)
    p.inEmpty:SetText("Niemand – alle waren in dieser Zeit online.")

    p:SetScript("OnShow", function()
        -- Blizzards Protokoll höchstens alle 30 Sekunden neu holen
        if GetTime() - (p.lastQuery or -100) > 30 then
            p.lastQuery = GetTime()
            L:RequestBlizzardLog()
        end
    end)

    function p:Refresh()
        for i, f in ipairs(FILTERS) do
            p.filterButtons[i]:SetText(p.filter == f[1] and T.Hex("goldBright", f[2]) or f[2])
        end

        local events = L:Events(p.filter)
        list:SetData(events, function(row, e)
            local c = row.cols
            local kind = L.TYPES[e.type] or { label = e.type, color = "cream" }
            c.time:SetText(T.Hex("muted", date("%d.%m. %H:%M", e.t)))
            c.kind:SetText(T.Hex(kind.color, kind.label))
            c.name:SetText("|c" .. ClassHex(e.class) .. ns.ShortName(e.name) .. "|r")
            c.text:SetText(L.Describe(e))
        end)
        p.empty:SetShown(#events == 0)
        p.empty:SetText(p.filter and "Dazu steht noch nichts in der Chronik."
            or "Noch keine Einträge. Die Chronik füllt sich, sobald jemand ein- oder austritt, befördert wird "
            .. "oder nach langer Pause wieder einloggt.")

        local s = L:Stats()
        p.numbers[1]:SetText(s.players)
        p.numbers[2]:SetText(s.chars)
        p.numbers[3]:SetText(T.Hex("green", s.online))
        p.numbers[4]:SetText(s.avgLevel)
        p.month:SetText("Letzte 30 Tage:  "
            .. T.Hex(s.joined > 0 and "green" or "muted", (s.joined > 0 and "+" or "") .. s.joined .. (s.joined == 1 and " Eintritt" or " Eintritte"))
            .. "  ·  " .. T.Hex(s.left > 0 and "red" or "muted", (s.left > 0 and "-" or "") .. s.left .. (s.left == 1 and " Austritt" or " Austritte"))
            .. "  ·  " .. T.Hex(s.back > 0 and "goldBright" or "muted", s.back .. " wieder da")
            .. (s.max > 0 and ("  ·  " .. T.Hex("goldBright", s.max .. " auf Stufe 60")) or ""))
        local classes = {}
        for file, n in pairs(s.classes) do
            local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or file
            table.insert(classes, { name, n, file })
        end
        table.sort(classes, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
        for i, cell in ipairs(p.classCells) do
            local cl = classes[i]
            cell:SetText(cl and ("|c" .. ClassHex(cl[3]) .. cl[1] .. "|r  " .. T.Hex("cream", cl[2])) or "")
        end
        p.since:SetText(s.since and ("Chronik seit " .. date("%d.%m.%Y", s.since)) or "")

        local days = L:Threshold()
        p.threshold:SetText("über " .. (L.THRESHOLD_LABEL[days] or (days .. " Tage")))
        local away = L:Inactive()
        inactive.kicker:SetText(("Lange nicht online (" .. #away .. ")"):upper())
        inList:SetData(away, function(row, d)
            local c, m = row.cols, d.member
            c.name:SetText("|c" .. ClassHex(m.classFile) .. m.display .. "|r" .. (#m.twinks > 0 and T.Hex("dim", " +" .. #m.twinks) or ""))
            c.rank:SetText(T.Hex("muted", m.rank or ""))
            c.last:SetText("vor " .. L.Duration(d.away, true))
        end)
        p.inEmpty:SetShown(#away == 0)
    end

    return p
end

-- Reiter: Kalender (Raids, Dunkelmond-Jahrmarkt, PvP-Wochenende, Feiertage) ----------
local MONTHS = { "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August",
    "September", "Oktober", "November", "Dezember" }
local WEEKDAYS = { "Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag" }
local KIND_HEX = { raid = "goldBright", held = "ff8fc4ff", weekly = "orange", dmf = "ffc79bf2", pvp = "red", guild = "green", other = "muted" }
local KIND_RGB = {
    raid = T.colors.goldBright, held = { 0.56, 0.77, 1 }, weekly = { 1, 0.70, 0.35 }, dmf = { 0.78, 0.61, 0.95 }, pvp = { 0.95, 0.45, 0.40 },
    guild = { 0.55, 0.85, 0.50 }, other = { 0.78, 0.745, 0.678 },
}

local function DaysIn(year, month)
    return date("*t", time({ year = year, month = month + 1, day = 0, hour = 12 })).day
end

function UI:CreateCalendarPanel()
    local p = self:NewPanel()
    local Cal = ns.Calendar
    local gridW, cellH, headH = 650, 62, 54
    local cellW = math.floor((gridW - 24) / 7)
    local today = date("*t")
    p.year, p.month, p.day = today.year, today.month, today.day

    -- Links: Monatsansicht
    local grid = T.Panel(p)
    grid:SetPoint("TOPLEFT")
    grid:SetPoint("BOTTOMLEFT")
    grid:SetWidth(gridW)

    local prev = T.Button(grid, "<", 30)
    prev:SetPoint("TOPLEFT", 12, -12)
    local nextB = T.Button(grid, ">", 30)
    nextB:SetPoint("LEFT", prev, "RIGHT", 6, 0)
    p.title = T.Text(grid, "heading")
    p.title:SetPoint("LEFT", nextB, "RIGHT", 14, 0)
    local todayB = T.Button(grid, "Heute", 80)
    todayB:SetPoint("TOPRIGHT", -12, -12)
    local function Move(delta)
        local m = p.month + delta
        p.year, p.month = p.year + math.floor((m - 1) / 12), (m - 1) % 12 + 1
        p.day = (p.year == today.year and p.month == today.month) and today.day or 1
        p:Refresh()
    end
    prev:SetScript("OnClick", function() Move(-1) end)
    nextB:SetScript("OnClick", function() Move(1) end)
    todayB:SetScript("OnClick", function()
        local t = date("*t")
        p.year, p.month, p.day = t.year, t.month, t.day
        p:Refresh()
    end)

    for i, name in ipairs({ "Mo", "Di", "Mi", "Do", "Fr", "Sa", "So" }) do
        local fs = T.Text(grid, "kicker", "CENTER")
        fs:SetPoint("TOPLEFT", 12 + (i - 1) * cellW, -headH + 6)
        fs:SetWidth(cellW)
        fs:SetText(name:upper())
    end

    p.cells = {}
    for i = 1, 42 do
        local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
        local cell = CreateFrame("Button", nil, grid, "BackdropTemplate")
        cell:SetSize(cellW - 2, cellH - 2)
        cell:SetPoint("TOPLEFT", 12 + col * cellW, -headH - 10 - row * cellH)
        T.Backdrop(cell, T.colors.ink, 0.5, 0.12)
        cell.num = T.Text(cell, "small")
        cell.num:SetPoint("TOPLEFT", 5, -4)
        cell.lines = {}
        for l = 1, 3 do
            local bar = cell:CreateTexture(nil, "ARTWORK")
            bar:SetSize(3, 10)
            bar:SetPoint("TOPLEFT", 4, -6 - l * 12)
            local fs = T.Text(cell, "muted")
            fs:SetFont(fs:GetFont(), 9, "")
            fs:SetPoint("LEFT", bar, "RIGHT", 3, 0)
            fs:SetWidth(cellW - 14)
            fs:SetWordWrap(false)
            cell.lines[l] = { bar = bar, text = fs }
        end
        local hl = cell:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(1, 1, 1, 0.06)
        cell:SetScript("OnClick", function(self)
            if self.day then
                p.day = self.day
                p:Refresh()
            end
        end)
        p.cells[i] = cell
    end

    -- Rechts: der gewählte Tag, Filter, Raidtermine
    local side = T.Panel(p)
    side:SetPoint("TOPLEFT", grid, "TOPRIGHT", 12, 0)
    side:SetPoint("BOTTOMRIGHT")
    local k = T.Text(side, "kicker")
    k:SetPoint("TOPLEFT", 16, -14)
    k:SetText("TAG")
    p.dayTitle = T.Text(side, "heading")
    p.dayTitle:SetPoint("TOPLEFT", k, "BOTTOMLEFT", 0, -4)

    local sf = T.Scroll(side)
    sf:SetPoint("TOPLEFT", 16, -56)
    sf:SetPoint("BOTTOMRIGHT", -12, 194)
    p.detail = T.Text(sf.content, "small")
    p.detail:SetPoint("TOPLEFT")
    p.detail:SetPoint("RIGHT", sf.content, "RIGHT", -6, 0)
    p.detail:SetSpacing(3)
    p.detail:SetJustifyV("TOP")

    local line = side:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 16, 186)
    line:SetPoint("BOTTOMRIGHT", -16, 186)
    line:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], 0.25)

    local fk = T.Text(side, "kicker")
    fk:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -10)
    fk:SetText("ANZEIGEN")
    p.filters = {}
    local prevBox
    for i, kind in ipairs(Cal.ORDER) do
        local cb = T.Checkbox(side, T.Hex(KIND_HEX[kind], Cal.KINDS[kind].label))
        if i == 1 then
            cb:SetPoint("TOPLEFT", fk, "BOTTOMLEFT", 0, -6)
        elseif i % 2 == 0 then
            cb:SetPoint("LEFT", prevBox, "LEFT", 190, 0)
        else
            cb:SetPoint("TOPLEFT", p.filters[Cal.ORDER[i - 2]], "BOTTOMLEFT", 0, -4)
        end
        cb.onChange = function(checked)
            -- nil = anzeigen (Standard), false = ausgeblendet
            if checked then ns.db.calendar.show[kind] = nil else ns.db.calendar.show[kind] = false end
            p:Refresh()
        end
        p.filters[kind] = cb
        if i % 2 == 1 then prevBox = cb end
    end

    p.raidInfo = T.Text(side, "muted")
    p.raidInfo:SetPoint("BOTTOMLEFT", 16, 44)
    p.raidInfo:SetPoint("RIGHT", -16, 0)
    p.raidInfo:SetSpacing(2)
    p.importBtn = T.Button(side, "Raidtermine einfügen", 180, "primary")
    p.importBtn:SetPoint("BOTTOMLEFT", 16, 12)
    p.importBtn:SetScript("OnClick", function() UI:ShowCalendarImport() end)

    -- Ein Ereignis für die Tagesansicht
    local function Describe(e)
        local hex = KIND_HEX[e.kind]
        local out = {}
        if e.kind == "raid" then
            local r = e.raid
            local finish = r.start + (r.dur or 120) * 60
            table.insert(out, T.Hex(hex, "Raid  ·  " .. date("%H:%M", r.start) .. " – " .. date("%H:%M Uhr", finish)))
            table.insert(out, T.Hex("cream", r.name) .. (r.status == "abgesagt" and ("  " .. T.Hex("red", "abgesagt")) or ""))
            local slots = (r.slots or 0) > 0 and (" von " .. r.slots) or ""
            table.insert(out, (r.yes or 0) .. slots .. " Zusagen  ·  Anmelden im Raidplaner auf " .. ns.WEBSITE)
        elseif e.kind == "held" then
            local h = e.held
            table.insert(out, T.Hex(hex, "Heldenstunde  ·  " .. date("%H:%M", h.start) .. " – " .. date("%H:%M Uhr", h.start + h.dur * 60))
                .. (h.off and ("  " .. T.Hex("red", "fällt aus")) or ""))
            if not h.off then
                table.insert(out, "Dungeon-Treff ab Stufe " .. h.level .. ", ohne Platzgrenze.")
                local now
                for _, x in ipairs(ns.WebGroups:Heroes()) do if x.start == h.start then now = x end end
                if now then
                    table.insert(out, T.Hex("cream", ns.WebGroups.HeroCount(now) .. " dabei") .. "  ·  mehr unter Gruppen » Offene Gruppen")
                end
                table.insert(out, T.Hex("dim", "Anmelden im Discord oder auf " .. ns.WEBSITE .. ", ab 24 Stunden vorher."))
            end
        elseif e.kind == "weekly" then
            local w = e.weekly
            table.insert(out, T.Hex(hex, "Weekly ab Stufe 60  ·  bis " .. date("%d.%m. %H:%M Uhr", w.finish)))
            table.insert(out, T.Hex("cream", "Gefragt: " .. w.name))
            for _, goal in ipairs(w.goals) do if goal ~= "" then table.insert(out, "– " .. goal) end end
            table.insert(out, "Vorher annehmen: Pix Xizzix, Beutebucht (28.4, 75.8)")
            if w.tip ~= "" then table.insert(out, T.Hex("dim", w.tip)) end
            if e.last then table.insert(out, T.Hex("red", "Letzter Tag – heute noch abgeben!")) end
        else
            local head = Cal.KINDS[e.kind].label
            if e.kind == "pvp" or e.kind == "other" or e.kind == "guild" then head = e.title end
            local span = ""
            if e.start and e.finish and date("%d%m", e.start) ~= date("%d%m", e.finish) then
                span = date("%d.%m.", e.start) .. " – " .. date("%d.%m.", e.finish)
            elseif e.start and e.kind == "guild" then
                span = date("%H:%M Uhr", e.start)
            end
            table.insert(out, T.Hex(hex, head) .. (span ~= "" and ("  ·  " .. span) or ""))
            local text = e.text
            if e.kind == "dmf" then
                local place = Cal:Place(text)
                if place then table.insert(out, "Ort: " .. T.Hex("cream", place)) end
            end
            if text then
                if #text > 360 then text = (text:sub(1, 360):gsub("[\192-\255][\128-\191]*$", "")) .. "…" end
                table.insert(out, T.Hex("dim", text))
            end
        end
        return table.concat(out, "\n")
    end

    function p:Refresh()
        today = date("*t")
        p.title:SetText(MONTHS[p.month] .. " " .. p.year)
        local days = Cal:Month(p.year, p.month)
        local numDays = DaysIn(p.year, p.month)
        if p.day > numDays then p.day = numDays end
        local first = date("*t", time({ year = p.year, month = p.month, day = 1, hour = 12 })).wday
        local lead = (first + 5) % 7 -- Montag = 0

        for i, cell in ipairs(p.cells) do
            local d = i - lead
            if d >= 1 and d <= numDays then
                cell.day = d
                cell:Show()
                cell.num:SetText(d)
                local isToday = p.year == today.year and p.month == today.month and d == today.day
                local isSel = d == p.day
                cell:SetBackdropColor(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], isSel and 0.95 or 0.5)
                cell:SetBackdropBorderColor(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], isSel and 0.9 or (isToday and 0.6 or 0.12))
                cell.num:SetFontObject(isToday and T.fonts.value or T.fonts.small)
                local shown = {}
                for _, e in ipairs(days[d] or {}) do
                    if Cal:Shown(e.kind) and not e.quiet then table.insert(shown, e) end
                end
                for l = 1, 3 do
                    local slot, e = cell.lines[l], shown[l]
                    if e and l == 3 and #shown > 3 then
                        slot.bar:Hide()
                        slot.text:SetText(T.Hex("dim", "+" .. (#shown - 2) .. " weitere"))
                        slot.text:Show()
                    elseif e then
                        local rgb = KIND_RGB[e.kind]
                        slot.bar:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.9)
                        slot.bar:Show()
                        slot.text:SetText(T.Hex(KIND_HEX[e.kind], Cal:Short(e)))
                        slot.text:Show()
                    else
                        slot.bar:Hide()
                        slot.text:Hide()
                    end
                end
            else
                cell.day = nil
                cell:Hide()
            end
        end

        -- Tagesansicht
        local wday = date("*t", time({ year = p.year, month = p.month, day = p.day, hour = 12 })).wday
        p.dayTitle:SetText(WEEKDAYS[wday] .. ", " .. p.day .. ". " .. MONTHS[p.month])
        local blocks = {}
        for _, e in ipairs(days[p.day] or {}) do
            if Cal:Shown(e.kind) then table.insert(blocks, Describe(e)) end
        end
        if #blocks == 0 then
            blocks[1] = T.Hex("dim", Cal:Available() and "An diesem Tag steht nichts an." or "Der Ingame-Kalender ist hier nicht verfügbar.")
        end
        p.detail:SetText(table.concat(blocks, "\n\n"))
        sf.content:SetHeight(math.max(1, p.detail:GetStringHeight() + 8))
        sf:SetVerticalScroll(0)
        sf.UpdateThumb()

        for kind, cb in pairs(p.filters) do cb:SetChecked(Cal:Shown(kind)) end

        local raids = ns.db.calendar.raids
        local count = 0
        for _, r in ipairs(raids.list) do
            if r.start > time() - 3600 then count = count + 1 end
        end
        if #raids.list > 0 and (raids.version or 0) > 0 then
            p.raidInfo:SetText(count .. (count == 1 and " kommender Raid" or " kommende Raids") .. " aus dem Raidplaner"
                .. ((raids.from or "") ~= "" and ("  ·  eingetragen von " .. ns.ShortName(raids.from)) or ""))
        else
            p.raidInfo:SetText("Noch keine Raidtermine. Ein Offizier fügt sie aus dem Raidplaner ein, dann bekommt sie die ganze Gilde.")
        end
        p.importBtn:SetShown(ns.Board:AmOfficer())
    end

    return p
end

function UI:ShowCalendarImport()
    self:TextDialog("Raidtermine einfügen",
        "Im Raidplaner auf " .. ns.WEBSITE .. " unter „Termine fürs Addon“ auf „Kopieren“ klicken und hier mit Strg+V einfügen.\n" ..
        "Das Addon schickt die Termine an alle in der Gilde. Der Text „Für das Addon“ eines Raids geht hier auch – er enthält die Termine.",
        "", function(text)
            -- Der Raid-Text („Für das Addon“) bringt die Termine mit: dann gleich alles einlesen
            if (text or ""):find("#ELTERNABEND%-RAID") then return ns.Web:Import(text) end
            local ok, result = ns.Calendar:Import(text)
            if not ok then
                ns.Print(result)
                return false
            end
            ns.Print(result == 1 and "1 Raidtermin eingetragen und an die Gilde geschickt."
                or (result .. " Raidtermine eingetragen und an die Gilde geschickt."))
        end, "Einfügen")
end

-- Reiter: Taktik ------------------------------------------------------------
-- kind „raid“: Raid » Taktik (Aufstellungsbilder). kind „dungeon“: Gruppen » Dungeon-Taktik – oben die Dungeons
-- zum Auswählen, darunter die Karte mit empfohlenem Weg und die Bosse des gewählten Dungeons (Kurzfassung
-- ohne Bild, mit der Nummer von der Karte).
-- Zeile über dem Bossnamen: Raid, dazu der englische Name, wenn der Boss auf Deutsch anders heißt
local function TacticKicker(t)
    return t.raid:gsub("ü", "Ü"):upper() .. (t.en and ("  ·  " .. t.en:upper()) or "")
end

function UI:CreateTacticPanel(kind)
    local p = self:NewPanel()
    local dungeon = kind == "dungeon"
    p.kind = kind

    -- Breite linke Spalte, damit Dungeon mit Stufenbereich und die deutschen Bossnamen ganz zu lesen sind
    -- (bei den Raids etwas breiter: vor dem Namen steht noch die Nummer von der Raidkarte)
    local leftW = dungeon and 300 or 345
    local columns = dungeon and { { key = "boss", label = "Boss", x = 4, w = 270 } }
        or { { key = "boss", label = "Boss", x = 4, w = 218 }, { key = "raid", label = "Raid", x = 227 } }

    local list = CreateList(p, columns)
    if dungeon then
        local dungeons = ns.Tactics:DungeonList()
        local dcols = {
            { key = "name", label = "Dungeon", x = 4, w = 205 },
            { key = "stufe", label = "Stufe", x = 215 },
        }
        local dlist = CreateList(p, dcols)
        dlist.panel:SetPoint("TOPLEFT")
        dlist.panel:SetWidth(leftW)
        -- Höchstens 12 Zeilen hoch (bei 30 Dungeons wird gescrollt), damit darunter Platz für die Bosse bleibt
        dlist.panel:SetHeight(36 + math.min(math.max(#dungeons, 1), 12) * UI.ROW_H)
        dlist.onClick = function(_, d)
            p.dungeon = d.key
            p.selected = nil
            p:Refresh()
        end
        p.dungeonList = dlist
        list.panel:SetPoint("TOPLEFT", dlist.panel, "BOTTOMLEFT", 0, -8)
    else
        list.panel:SetPoint("TOPLEFT")
    end
    list.panel:SetPoint("BOTTOMLEFT")
    list.panel:SetWidth(leftW)
    list.onClick = function(_, t)
        p.selected = t.id
        p:Refresh()
    end

    local view = T.Panel(p)
    -- Die Ansicht rechts nutzt die volle Höhe (bei Dungeons neben Dungeon- und Boss-Liste)
    view:SetPoint("TOPLEFT", p, "TOPLEFT", leftW + 12, 0)
    view:SetPoint("BOTTOMRIGHT")

    local kicker = T.Text(view, "kicker")
    kicker:SetPoint("TOPLEFT", 18, -16)
    local title = T.Text(view, "heading")
    title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -4)

    local show = T.Button(view, "Dem Raid zeigen", 150, "primary")
    show:SetPoint("TOPRIGHT", -16, -16)
    show:SetScript("OnClick", function() if p.current then ns.Tactics:ShowToRaid(p.current) end end)
    local big = T.Button(view, "Groß anzeigen", 130)
    big:SetPoint("RIGHT", show, "LEFT", -8, 0)
    big:SetScript("OnClick", function() if p.current then UI:ShowTactic(p.current) end end)

    local image = view:CreateTexture(nil, "ARTWORK")
    image:SetPoint("TOP", 0, -64)
    local imageButton = CreateFrame("Button", nil, view)
    imageButton:SetAllPoints(image)
    imageButton:SetScript("OnClick", function() if p.current then UI:ShowTactic(p.current) end end)

    local text = T.Text(view, "body")
    text:SetSpacing(3)

    -- Link zur ausführlichen Taktik auf der Webseite (Addons dürfen keinen Browser öffnen: zum Kopieren)
    local webLabel = T.Text(view, "muted")
    webLabel:SetPoint("BOTTOMLEFT", 18, 16)
    webLabel:SetText("Ausführlich auf der Webseite:")
    local web = T.EditBox(view, 300)
    web:SetPoint("LEFT", webLabel, "RIGHT", 10, 0)
    web:SetPoint("RIGHT", view, "RIGHT", -18, 0)
    web:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    web:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    web:SetScript("OnTextChanged", function(self, userInput)
        if userInput then self:SetText(self.url or ""); self:HighlightText() end
    end)
    web:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Link zur Taktik")
        GameTooltip:AddLine("Reinklicken, mit Strg+C (Mac: Cmd+C) kopieren und im Browser einfügen.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    web:HookScript("OnLeave", GameTooltip_Hide)
    p.webLink = web

    function p:Refresh()
        local all
        if dungeon then
            -- Erster Aufruf: steht man gerade in einem der Dungeons, gleich diesen zeigen
            local dl = ns.Tactics:DungeonList()
            p.dungeon = p.dungeon or ns.Tactics:CurrentDungeon() or (dl[1] and dl[1].key)
            p.dungeonList:SetData(dl, function(row, d)
                row.cols.name:SetText(d.key == p.dungeon and T.Hex("goldBright", d.name) or d.name)
                row.cols.stufe:SetText(T.Hex("muted", d.min .. "–" .. d.max))
            end)
            all = ns.Tactics:ForDungeon(p.dungeon)
        else
            all = ns.Tactics:All()
        end
        local current = ns.Tactics:Get(p.selected)
        if current and (ns.Tactics:IsDungeon(current) ~= dungeon or (dungeon and current.dungeon ~= p.dungeon)) then current = nil end
        current = current or all[1]
        p.current = current

        list:SetData(all, function(row, t)
            local label = ns.Tactics:BossNumber(t) and (ns.Tactics:BossNumber(t) .. ".  " .. t.boss) or t.boss
            row.cols.boss:SetText(t == current and T.Hex("goldBright", label) or label)
            if row.cols.raid then row.cols.raid:SetText(dungeon and "" or T.Hex("muted", t.raid)) end
        end)

        local top = 64
        if not current then
            kicker:SetText("TAKTIK")
            title:SetText("Noch keine Taktikbilder")
            image:Hide()
            imageButton:Hide()
            show:Hide()
            big:Hide()
            webLabel:Hide()
            web:Hide()
            text:SetText(T.Hex("muted", "Sobald die Taktikbilder auf " .. ns.WEBSITE .. " stehen, kommen sie mit einer neuen Addon-Version hierher."))
        else
            p.selected = current.id
            kicker:SetText(TacticKicker(current))
            local nr = ns.Tactics:BossNumber(current)
            title:SetText(nr and (nr .. ". " .. current.boss) or current.boss)
            show:Show()
            big:Show()
            show:SetText(dungeon and "Der Gruppe zeigen" or "Dem Raid zeigen")
            show:SetEnabled(IsInGroup() and ns.IsTrusted(ns.UnitFullName("player")))
            web.url = current.web and ("https://www." .. ns.WEBSITE .. "/" .. current.web) or nil
            webLabel:SetShown(web.url ~= nil)
            web:SetShown(web.url ~= nil)
            web:SetText(web.url or "")
            web:SetCursorPosition(0)
            if not current.file then
                -- Dungeon-Bosse: kein Bild, nur die Kurzfassung (ausführlich über den Link unten)
                image:Hide()
                imageButton:Hide()
                big:Hide()
                top = top + 8
            else
                -- Platz für den Text darunter: bei der Dungeon-Karte ist die Wegbeschreibung länger
                local width, height = view:GetWidth() - 36, view:GetHeight() - top - (web.url and 116 or 80) - (current.isMap and 48 or 0)
                if width <= 0 or height <= 0 then width, height = 600, 300 end
                ns.Tactics:Fit(image, current, width, height)
                image:Show()
                imageButton:Show()
                top = top + image:GetHeight() + 12
            end
            text:SetText(current.text or "")
        end
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", 18, -top)
        text:SetPoint("TOPRIGHT", -18, -top)
    end

    return p
end

-- Großansicht, auch wenn die Raidleitung eine Taktik zeigt
function UI:ShowTactic(t, from)
    local v = self.tacticViewer
    if not v then
        v = CreateFrame("Frame", "ElternabendTaktikFrame", UIParent, "BackdropTemplate")
        v:SetFrameStrata("DIALOG")
        v:SetToplevel(true)
        v:SetMovable(true)
        v:SetClampedToScreen(true)
        v:EnableMouse(true)
        v:RegisterForDrag("LeftButton")
        v:SetScript("OnDragStart", v.StartMoving)
        v:SetScript("OnDragStop", v.StopMovingOrSizing)
        T.Backdrop(v, T.colors.navy, 0.97, 0.7)
        tinsert(UISpecialFrames, "ElternabendTaktikFrame")

        v.kicker = T.Text(v, "kicker")
        v.kicker:SetPoint("TOPLEFT", 16, -14)
        v.title = T.Text(v, "heading")
        v.title:SetPoint("TOPLEFT", v.kicker, "BOTTOMLEFT", 0, -4)
        local close = T.Button(v, "X", 26)
        close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() v:Hide() end)
        v.image = v:CreateTexture(nil, "ARTWORK")
        v.image:SetPoint("TOPLEFT", 16, -58)
        v.text = T.Text(v, "body")
        v.text:SetPoint("TOPLEFT", v.image, "BOTTOMLEFT", 0, -10)
        v.text:SetSpacing(3)
        self.tacticViewer = v
    end

    v.kicker:SetText(TacticKicker(t) .. (from and ("  ·  GEZEIGT VON " .. from:upper()) or ""))
    local nr = ns.Tactics:BossNumber(t)
    v.title:SetText(nr and (nr .. ". " .. t.boss) or t.boss)
    if not t.file then
        -- Dungeon-Boss ohne Bild: nur der Text
        v.image:SetTexture(nil)
        v.image:SetSize(520, 1)
        v.image:Hide()
    else
        v.image:Show()
        ns.Tactics:Fit(v.image, t, UIParent:GetWidth() * 0.8, UIParent:GetHeight() * 0.72)
    end
    v.text:SetWidth(v.image:GetWidth())
    v.text:SetText(t.text or "")
    local textHeight = (t.text and t.text ~= "") and (v.text:GetStringHeight() + 14) or 0
    v:SetSize(v.image:GetWidth() + 32, v.image:GetHeight() + 72 + textHeight)
    v:ClearAllPoints()
    v:SetPoint("CENTER")
    v:Show()
    if from then ns.Sound(SOUNDKIT.READY_CHECK) end
end

-- Reiter: Gilde (Flüster-Einladung) -------------------------------------------
local RECRUIT_COLORS = {
    angefragt = "goldBright", ["angefragt (Addon)"] = "goldBright", ["angefragt (Twink)"] = "goldBright", eingeladen = "cream", beigetreten = "green",
    abgelehnt = "red", verworfen = "dim", ["schon in einer Gilde"] = "orange",
}

function UI:CreateGuildPanel()
    local p = self:NewPanel()
    local function S() return ns.db.recruit end

    local card = T.Panel(p)
    card:SetPoint("TOPLEFT")
    card:SetPoint("BOTTOMLEFT")
    card:SetWidth(330)

    local kicker = T.Text(card, "kicker")
    kicker:SetPoint("TOPLEFT", 18, -16)
    kicker:SetText("FLÜSTER-EINLADUNG")
    local heading = T.Text(card, "heading")
    heading:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -4)
    heading:SetText("Neue Mitglieder")
    local intro = T.Text(card, "small")
    intro:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -10)
    intro:SetWidth(294)
    intro:SetSpacing(3)
    intro:SetText("Wer dich mit einem Stichwort anflüstert, landet in der Liste. „Einladen“ zeigt den Befehl /ginvite Name markiert zum Kopieren – dann im Chat einfügen und Enter. Einladen darf in WoW Forever nur man selbst, kein Addon.")

    local toggle = T.Button(card, "", 294, "primary")
    toggle:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -14)
    toggle:SetScript("OnClick", function()
        S().enabled = not S().enabled
        ns:Fire("RECRUIT_UPDATE") -- auch den versteckten Anfrage-Kanal betreten oder verlassen
        p:Refresh()
    end)

    -- Fenster und Ton bei neuen Anfragen: schnell aus, wenn man gerade keine Zeit hat – die Anfragen sammeln sich
    local popupBtn = T.Button(card, "", 294)
    popupBtn:SetPoint("TOPLEFT", toggle, "BOTTOMLEFT", 0, -8)
    popupBtn:SetScript("OnClick", function() ns.Recruit:SetPopup(S().popup == false) end)
    popupBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Fenster bei Anfragen")
        GameTooltip:AddLine("An: Bei jeder neuen Gildenanfrage erscheint das kleine Fenster mit Ton.", 1, 1, 1, true)
        GameTooltip:AddLine("Aus: Nichts poppt auf. Die Anfragen sammeln sich in der Liste rechts (mit Plakette unter Leitung » Anfragen), "
            .. "und du lädst ein, wenn du Zeit hast.", 1, 1, 1, true)
        GameTooltip:AddLine("Auch im Anfrage-Fenster über „Stumm“ oder mit /ea anfragen.", 0.78, 0.75, 0.68, true)
        GameTooltip:Show()
    end)
    popupBtn:SetScript("OnLeave", GameTooltip_Hide)
    local quietBox = T.Checkbox(card, "In Dungeons und Raids automatisch stumm")
    quietBox:SetPoint("TOPLEFT", popupBtn, "BOTTOMLEFT", 0, -10)
    quietBox.onChange = function(checked)
        S().quietInstance = checked
        ns:Fire("RECRUIT_UPDATE")
    end

    local kwLabel = T.Text(card, "kicker")
    kwLabel:SetPoint("TOPLEFT", quietBox, "BOTTOMLEFT", 0, -14)
    kwLabel:SetText("STICHWÖRTER, MIT KOMMA GETRENNT")
    local keywords = T.EditBox(card, 294)
    keywords:SetPoint("TOPLEFT", kwLabel, "BOTTOMLEFT", 0, -6)
    keywords:HookScript("OnEditFocusLost", function(self) S().keywords = self:GetText() end)

    local replyLabel = T.Text(card, "kicker")
    replyLabel:SetPoint("TOPLEFT", keywords, "BOTTOMLEFT", 0, -14)
    replyLabel:SetText("ANTWORT NACH DER EINLADUNG (LEER = KEINE)")
    local reply = T.EditBox(card, 294)
    reply:SetPoint("TOPLEFT", replyLabel, "BOTTOMLEFT", 0, -6)
    reply:SetMaxLetters(240)
    reply:HookScript("OnEditFocusLost", function(self) S().reply = strtrim(self:GetText()) end)

    local hint = T.Text(card, "muted")
    hint:SetPoint("BOTTOMLEFT", 18, 16)
    hint:SetWidth(294)
    hint:SetSpacing(3)
    hint:SetText("Noch schneller: In den Tastaturbelegungen unter AddOns » Elternabend eine Taste für „Nächste Gildenanfrage einladen“ festlegen. Dann markiert ein Tastendruck den Befehl für die nächste Anfrage zum Kopieren.")

    p.summary = T.Text(p, "body")
    p.summary:SetPoint("TOPLEFT", card, "TOPRIGHT", 14, -6)
    local nextBtn = T.Button(p, "Nächste einladen", 150, "primary")
    nextBtn:SetPoint("TOPRIGHT", 0, 0)
    ns.Recruit:SetupInviteButton(nextBtn, function() return ns.Recruit:NextName() end)

    local columns = {
        { key = "name", label = "Spieler", x = 4, w = 140 },
        { key = "time", label = "Zeit", x = 146, w = 90 },
        { key = "status", label = "Status", x = 238, right = -200 },
    }
    local list = CreateList(p, columns, function(row)
        row.inviteBtn = T.Button(row, "Einladen", 90, "primary")
        row.inviteBtn:SetHeight(19)
        row.inviteBtn:SetPoint("RIGHT", -4, 0)
        ns.Recruit:SetupInviteButton(row.inviteBtn, function(self)
            local d = self:GetParent().data
            return d and d.pending and d.name or nil
        end)
        row.dropBtn = T.Button(row, "Verwerfen", 90)
        row.dropBtn:SetHeight(19)
        row.dropBtn:SetPoint("RIGHT", row.inviteBtn, "LEFT", -6, 0)
        row.dropBtn:SetScript("OnClick", function(self) ns.Recruit:Decline(self:GetParent().data.name) end)
    end)
    list.panel:SetPoint("TOPLEFT", card, "TOPRIGHT", 12, -36)
    list.panel:SetPoint("BOTTOMRIGHT")

    function p:Refresh()
        local s = S()
        toggle:SetText(s.enabled and "Flüster-Einladung ist an" or "Flüster-Einladung ist aus")
        local quiet, why = ns.Recruit:Quiet()
        popupBtn:SetText(s.popup == false and "Fenster bei Anfragen: " .. T.Hex("orange", "aus") .. " (still sammeln)"
            or why == "instanz" and "Fenster bei Anfragen: an (hier gerade stumm)"
            or "Fenster bei Anfragen: " .. T.Hex("green", "an"))
        popupBtn:SetEnabled(s.enabled and true or false)
        quietBox:SetChecked(s.quietInstance ~= false)
        if not keywords:HasFocus() then keywords:SetText(s.keywords or "") end
        if not reply:HasFocus() then reply:SetText(s.reply or "") end

        local queue = ns.Recruit.queue
        if not IsInGuild() then
            p.summary:SetText(T.Hex("orange", "Du bist in keiner Gilde."))
        elseif not CanGuildInvite() then
            p.summary:SetText(T.Hex("orange", "Dein Gildenrang darf niemanden einladen."))
        else
            p.summary:SetText(#queue == 0 and T.Hex("muted", "Keine offenen Anfragen")
                or T.Hex("goldBright", #queue == 1 and "1 offene Anfrage" or (#queue .. " offene Anfragen")))
        end
        nextBtn:SetEnabled(#queue > 0)

        local rows, pending = {}, {}
        for _, q in ipairs(queue) do
            pending[q.key] = true
            table.insert(rows, { name = q.name, time = q.time, status = q.twink and "angefragt (Twink)" or "angefragt", pending = true })
        end
        for _, e in ipairs(s.log) do
            if not pending[e.key] then table.insert(rows, e) end
        end

        list:SetData(rows, function(row, d)
            row.cols.name:SetText(ns.ShortName(d.name))
            row.cols.time:SetText(T.Hex("muted", date("%d.%m. %H:%M", d.time)))
            row.cols.status:SetText(T.Hex(RECRUIT_COLORS[d.status] or "cream", d.status))
            row.inviteBtn:SetShown(d.pending == true)
            row.dropBtn:SetShown(d.pending == true)
        end)
    end

    return p
end

-- Kleines Fenster, sobald jemand per Flüstern in die Gilde möchte
function UI:UpdateRecruitToast(focusName)
    local queue = ns.Recruit.queue
    local t = self.recruitToast
    -- Stumm (von Hand oder im Dungeon/Raid): Anfragen sammeln sich nur im Reiter Invite. Wer dort auf
    -- „Einladen“ klickt (focusName), bekommt das Fenster trotzdem.
    if #queue == 0 or (not focusName and ns.Recruit:Quiet()) then
        if t then t:Hide() end
        return
    end
    if not t then
        t = CreateFrame("Frame", "ElternabendGildenanfrage", UIParent, "BackdropTemplate")
        t:SetSize(420, 132)
        t:SetPoint("TOP", 0, -150)
        t:SetFrameStrata("DIALOG")
        t:SetMovable(true)
        t:SetClampedToScreen(true)
        t:EnableMouse(true)
        t:RegisterForDrag("LeftButton")
        t:SetScript("OnDragStart", t.StartMoving)
        t:SetScript("OnDragStop", t.StopMovingOrSizing)
        T.Backdrop(t, T.colors.navy, 0.97, 0.8)

        local kicker = T.Text(t, "kicker")
        kicker:SetPoint("TOPLEFT", 16, -12)
        kicker:SetText("GILDENANFRAGE · ELTERNABEND")
        t.name = T.Text(t, "navActive") -- etwas kleiner als eine Überschrift: lange Namen passen besser
        t.name:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -4)
        -- Befehl zum Kopieren: Addons dürfen weder einladen noch in die Eingabezeile schreiben
        -- noch in die Zwischenablage. Hier steht er markiert – Cmd/Strg+C, dann im Chat
        -- Enter, einfügen, Enter. Selbst eingefügt gilt er als selbst getippt.
        local copyKey = (IsMacClient and IsMacClient()) and "Cmd" or "Strg"
        t.cmdBox = T.EditBox(t, 270)
        t.cmdBox:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -8)
        t.cmdBox:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
        t.cmdBox:SetScript("OnMouseUp", function(self) self:HighlightText() end)
        t.cmdBox:HookScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(self.value or "")
                self:HighlightText()
            end
        end)
        -- Nach dem Kopieren den Fokus abgeben, damit Enter gleich den Chat öffnet
        t.cmdBox:SetScript("OnKeyUp", function(self, key)
            if key == "C" and (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) then
                C_Timer.After(0, function() self:ClearFocus() end)
            end
        end)
        t.hint = T.Text(t, "muted")
        t.hint:SetPoint("BOTTOMLEFT", 16, 16)
        t.hint:SetWidth(270)
        t.hint:SetJustifyH("LEFT")
        t.hint:SetText("Ins Feld klicken, " .. copyKey .. "+C – dann Enter, " .. copyKey .. "+V, Enter")
        t.more = T.Text(t, "muted", "RIGHT")
        t.more:SetPoint("TOPRIGHT", -46, -12)

        local close = T.Button(t, "X", 24)
        close:SetHeight(24)
        close:SetPoint("TOPRIGHT", -10, -8)
        close:SetScript("OnClick", function()
            local q = ns.Recruit.queue
            t.dismissedKey = q[#q] and q[#q].key
            t:Hide()
        end)
        -- Ein „Einladen“-Knopf geht in WoW Forever nicht (siehe Recruit.lua) – der Befehl steht oben
        local drop = T.Button(t, "Verwerfen", 100)
        drop:SetPoint("BOTTOMRIGHT", -12, 12)
        drop:SetScript("OnClick", function()
            local q = ns.Recruit.queue[1]
            if q then ns.Recruit:Decline(q.name) end
        end)
        -- Gerade keine Zeit: Fenster und Ton für neue Anfragen ausschalten (sie sammeln sich im Reiter Invite)
        local mute = T.Button(t, "Stumm", 100)
        mute:SetPoint("BOTTOMRIGHT", drop, "TOPRIGHT", 0, 6)
        mute:SetScript("OnClick", function()
            GameTooltip:Hide()
            ns.Recruit:SetPopup(false)
        end)
        mute:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Gerade keine Zeit?")
            GameTooltip:AddLine("Schaltet Fenster und Ton für Gildenanfragen aus. Die Anfragen gehen nicht verloren: Sie sammeln sich "
                .. "unter Leitung » Anfragen. Wieder einschalten dort oder mit /ea anfragen.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        mute:SetScript("OnLeave", GameTooltip_Hide)
        self.recruitToast = t
    end

    -- Geschlossen? Erst bei einer neuen Anfrage wieder zeigen (oder nach Klick auf „Einladen“)
    if focusName then t.dismissedKey = nil end
    if t.dismissedKey and queue[#queue].key == t.dismissedKey then return end
    t.dismissedKey = nil
    local target = focusName or queue[1].name
    local entry
    for _, q in ipairs(queue) do
        if ns.SameName(q.name, target) then entry = q break end
    end
    t.name:SetText(ns.ShortName(target) .. (entry and entry.twink
        and (" (Twink" .. (entry.main and (" von " .. ns.ShortName(entry.main)) or "") .. ")") or "") .. " möchte in die Gilde")
    -- Langer Name (z. B. „… (Twink von …)“): Fenster breiter statt Text unter dem X
    t:SetWidth(math.min(720, math.max(420, (t.name:GetStringWidth() or 0) + 16 + 48)))
    local cmd = ns.Recruit:Command(target)
    if t.cmdBox.value ~= cmd then
        t.cmdBox.value = cmd
        t.cmdBox:SetText(cmd)
        t.cmdBox:SetCursorPosition(0)
    end
    t.more:SetText(#queue > 1 and ("+" .. (#queue - 1) .. " weitere") or "")
    t:Show()
    -- Nach Klick auf „Einladen“ (Reiter Invite oder Taste): Befehl gleich markieren
    if focusName then
        t.cmdBox:SetFocus()
        t.cmdBox:HighlightText()
    end
end

ns:Listen("RECRUIT_COPY", function(name) UI:UpdateRecruitToast(name) end)

ns:Listen("RECRUIT_UPDATE", function()
    UI:UpdateRecruitToast()
    UI:QueueRefresh()
end)

-- Reiter: Gruppen (Gruppensuche in der Gilde) -----------------------------------------
-- Reiter „Gruppen“ mit zwei Unterreitern: „Offene Gruppen“ (p, Standard) und „Eigene Gruppe“ (p.own)
function UI:CreateGroupsPanel()
    local p = self:NewPanel()
    local q = self:NewPanel()
    p.own = q
    local G = ns.Groups
    local rightWidth = 330
    local OWN_W = 400
    local leftWidth = CONTENT_W - rightWidth - 12
    local SENT = { sent = { "gemeldet", "goldBright" }, invited = { "Einladung kommt", "green" }, full = { "schon voll", "red" },
        relog = { "jetzt umloggen!", "green" } }

    -- Links: offene Gesuche der Gilde
    local list = CreateList(p, {
        { key = "who", label = "Wer", x = 4, w = 112 },
        { key = "what", label = "Wofür", x = 118, w = 290 },
        { key = "need", label = "Gesucht", x = 412, w = 146 },
        { key = "status", label = "Status", x = 562, w = 156 },
    }, nil, true)
    list.panel:SetPoint("TOPLEFT")
    list.panel:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 76)
    p.list = list
    list.onEnter = function(row, g)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        if g.held then
            GameTooltip:AddLine("Heldenstunde  ·  " .. ns.WebGroups.When(g))
            GameTooltip:AddLine("Dungeon-Treff ab Stufe " .. g.level .. ": Weekly, Klassenquest, Ruf, Set-Teile. Es gibt keine Platzgrenze – "
                .. "kurz vor dem Start werden aus den Anmeldungen Gruppen gebildet.", 1, 1, 1, true)
            if g.wishes ~= "" then GameTooltip:AddLine("Wünsche: " .. g.wishes, 1, 1, 1, true) end
            for _, gr in ipairs(g.groups) do
                local names = {}
                for _, m in ipairs(gr.people) do names[#names + 1] = m.name .. " (" .. G.ROLES[m.as] .. ")" end
                GameTooltip:AddLine("Gruppe " .. gr.nr .. " · " .. gr.what, 1, 0.86, 0.5)
                GameTooltip:AddLine(table.concat(names, ", ") .. (gr.missing ~= "" and ("  –  fehlt: " .. gr.missing) or ""), 1, 1, 1, true)
            end
            GameTooltip:AddLine("Anmelden im Discord oder auf der Webseite  ·  Klick: wer ist dabei?", 0.84, 0.69, 0.35, true)
            GameTooltip:AddLine("Stand " .. date("%H:%M", g.snap) .. " Uhr", 0.6, 0.6, 0.6)
            GameTooltip:Show()
            return
        end
        if g.web then
            -- Suche aus Discord oder der Gruppensuche der Webseite (Schnappschuss der Mac-App)
            GameTooltip:AddLine(G.Title(g) .. "  ·  " .. ns.WebGroups.When(g))
            GameTooltip:AddLine("Von " .. g.by .. "  ·  gesucht: " .. G.NeedOf(g), 1, 1, 1)
            if g.note ~= "" then GameTooltip:AddLine("„" .. g.note .. "“", 1, 1, 1, true) end
            GameTooltip:AddLine("Diese Suche steht im Discord bzw. in der Gruppensuche der Webseite – melden kannst du dich nur dort.", 0.84, 0.69, 0.35, true)
            GameTooltip:AddLine("Stand " .. date("%H:%M", g.snap) .. " Uhr – inzwischen kann sie schon voll sein.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
            return
        end
        GameTooltip:AddLine(ns.ShortName(g.leader) .. ": " .. G.Title(g))
        GameTooltip:AddLine("Gesucht: " .. G.NeedOf(g), 1, 1, 1)
        if g.note ~= "" then GameTooltip:AddLine("„" .. g.note .. "“", 1, 1, 1, true) end
        local d = G.Target(g)
        if d then
            local fits = G.Fits(d, UnitLevel("player"))
            GameTooltip:AddLine("Empfohlen: Stufe " .. d.min .. "–" .. d.max .. (d.zone and ("  ·  " .. d.zone) or ""),
                fits and 0.4 or 0.6, fits and 0.85 or 0.6, fits and 0.4 or 0.6)
        end
        GameTooltip:AddLine("Seit " .. math.floor((GetTime() - g.started) / 60) .. " Minuten", 0.6, 0.6, 0.6)
        if g ~= G:Mine() then GameTooltip:AddLine("Klick: auswählen  ·  Rechtsklick: anflüstern", 0.84, 0.69, 0.35) end
        GameTooltip:Show()
    end
    list.onClick = function(_, g, button)
        if g.held then
            p.selected, p.hero = nil, g.id
            p:Refresh()
            return
        end
        if g.web then
            ns.Print("„" .. G.Title(g) .. "“ (von " .. g.by .. ") – melden kannst du dich im Discord oder in der Gruppensuche der Webseite: " .. G.WEBSITE)
            return
        end
        if button == "RightButton" then
            if ChatFrame_SendTell then ChatFrame_SendTell(g.leader) elseif ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(g.leader) end
        else
            p.selected, p.hero = g.id, nil
            p:Refresh()
        end
    end
    p.empty = T.Text(list.panel, "muted", "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetWidth(leftWidth - 60)
    p.empty:SetText("Gerade sucht niemand eine Gruppe. Unter „Eigene Gruppe“ trägst du ein, wofür du Mitspieler suchst – die Gilde sieht es sofort.")

    -- Rechts: wer ist beim ausgewählten Gesuch schon dabei oder gemeldet?
    local whoCard = StartCard(p, "Wer ist dabei?", 0)
    whoCard:SetPoint("TOPRIGHT")
    whoCard:SetPoint("BOTTOMRIGHT")
    whoCard:SetWidth(rightWidth)
    -- Alle Texte brechen um; jede Zeile hängt an der vorigen und rutscht mit, wenn diese höher wird
    local WHO_W, WHO_GAP, WHO_H = rightWidth - 32, 8, 366 -- WHO_H: Platz für die Zeilen unter Titel und Unterzeile
    p.whoTitle = T.Text(whoCard, "heading")
    p.whoTitle:SetPoint("TOPLEFT", whoCard.kicker, "BOTTOMLEFT", 0, -8)
    p.whoSub = T.Text(whoCard, "muted")
    p.whoSub:SetPoint("TOPLEFT", p.whoTitle, "BOTTOMLEFT", 0, -4)
    p.whoRows = {}
    for i = 1, 18 do -- so viele einzeilige Zeilen passen in die Karte
        local row = T.Text(whoCard, "small")
        row:SetPoint("TOPLEFT", p.whoRows[i - 1] or p.whoSub, "BOTTOMLEFT", 0, i == 1 and -10 or -WHO_GAP)
        p.whoRows[i] = row
    end
    for _, fs in ipairs({ p.whoTitle, p.whoSub, unpack(p.whoRows) }) do
        fs:SetWidth(WHO_W)
        fs:SetWordWrap(true)
    end
    -- Nummer der ersten Zeile, die unten nicht mehr in die Karte passt (nil: alles passt)
    local function WhoOverflow()
        local free = WHO_H - math.max(0, p.whoTitle:GetStringHeight() - 16) - math.max(0, p.whoSub:GetStringHeight() - 11)
        for i, r in ipairs(p.whoRows) do
            if (r:GetText() or "") ~= "" then
                free = free - r:GetStringHeight() - WHO_GAP
                if free < -WHO_GAP then return i end
            end
        end
    end
    local function WhoClip()
        local first = WhoOverflow()
        if not first then return end
        for i = math.max(1, first - 1), #p.whoRows do p.whoRows[i]:SetText("") end
        p.whoRows[math.max(1, first - 1)]:SetText(T.Hex("muted", "… für mehr ist hier kein Platz"))
    end

    -- Darunter: beim ausgewählten Gesuch melden
    p.joinButtons = {}
    local prev
    for _, role in ipairs({ "tank", "heal", "dd" }) do
        local b = T.Button(p, "Als " .. G.ROLES[role], 100)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("BOTTOMLEFT", 0, 40) end
        b:SetScript("OnClick", function() if p.selected then G:Join(p.selected, role, p.alt) end end)
        p.joinButtons[role] = b
        prev = b
    end
    -- Beim Questen ist die Rolle egal: ein Knopf statt der drei
    p.joinQuest = T.Button(p, "Mitkommen", 316)
    p.joinQuest:SetPoint("BOTTOMLEFT", 0, 40)
    p.joinQuest:SetScript("OnClick", function() if p.selected then G:Join(p.selected, "dd", p.alt) end end)
    p.joinQuest:Hide()
    -- Mit welchem Charakter? Wer als Jäger online ist, aber mit seinem Tank mitkommen will, wählt ihn hier –
    -- der Suchende sieht dann „mit Thorin, loggt dafür um“. Klick: nächster Charakter, Rechtsklick: zurück.
    p.altButton = T.Button(p, "", 210)
    p.altButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p.altButton:SetPoint("LEFT", prev, "RIGHT", 12, 0)
    p.altButton:SetScript("OnClick", function(_, button)
        local chars = G:MyCharacters()
        if #chars < 2 then return end
        local index = 1
        for i, c in ipairs(chars) do
            if (p.alt and ns.SameName(c.name, p.alt)) or (not p.alt and c.current) then index = i end
        end
        index = index + (button == "RightButton" and -1 or 1)
        if index > #chars then index = 1 elseif index < 1 then index = #chars end
        p.alt = not chars[index].current and chars[index].name or nil
        p:Refresh()
    end)
    p.altButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Mit welchem Charakter kommst du mit?")
        GameTooltip:AddLine("Du bist als Jäger online, willst aber mit deinem Tank mit? Hier wählen – der Suchende sieht "
            .. "dann, mit wem du kommst, und dass du dafür umloggst. Sobald er einladen will, gibt das Addon dir Bescheid.", 1, 1, 1, true)
        GameTooltip:AddLine("Klick: nächster Charakter  ·  Rechtsklick: zurück", 0.84, 0.69, 0.35)
        if #G:MyCharacters() < 2 then
            GameTooltip:AddLine("Weitere Charaktere erscheinen hier, sobald du mit ihnen einmal mit dem Addon eingeloggt warst.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    p.altButton:SetScript("OnLeave", GameTooltip_Hide)
    prev = p.altButton
    p.selText = T.Text(p, "small")
    p.selText:SetPoint("LEFT", prev, "RIGHT", 12, 0)
    p.selText:SetPoint("RIGHT", list.panel, "RIGHT")
    p.selText:SetWordWrap(true) -- der Platz neben den Knöpfen ist schmal: bis zu drei Zeilen
    p.selText:SetMaxLines(3)

    local siteLabel = T.Text(p, "muted")
    siteLabel:SetPoint("BOTTOMLEFT", 2, 8)
    siteLabel:SetText("Gruppensuche auf der Webseite:")
    local site = LinkBox(p, G.WEBSITE, leftWidth - 210 - 220)
    site:SetPoint("LEFT", siteLabel, "RIGHT", 10, 0)
    -- Ist eine Heldenstunde ausgewählt, steht hier ihr Link
    local heroSite = LinkBox(p, G.HELDENSTUNDE, leftWidth - 210 - 220)
    heroSite:SetPoint("LEFT", siteLabel, "RIGHT", 10, 0)
    heroSite:Hide()
    p.heroSite = heroSite

    -- Wie aktuell sind die Suchen aus dem Discord? Mit App: Knopf zum Neuladen (Addons lesen Dateien nur beim Laden)
    p.webReload = T.Button(p, "Neu laden", 78)
    p.webReload:SetHeight(22)
    p.webReload:SetPoint("RIGHT", list.panel, "RIGHT", 0, 0)
    p.webReload:SetPoint("BOTTOM", 0, 6)
    p.webReload:SetScript("OnClick", function() ReloadUI() end)
    local stand = CreateFrame("Frame", nil, p)
    stand:SetSize(170, 22)
    stand:SetPoint("RIGHT", p.webReload, "LEFT", -8, 0)
    stand:EnableMouse(true)
    p.webStand = T.Text(stand, "small", "RIGHT")
    p.webStand:SetPoint("RIGHT")
    p.webStand:SetWordWrap(false)
    local function StandTip(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Gruppensuchen aus dem Discord")
        local text = ns.Sync.AgeText(ns.WebGroups:Stand())
        if text then
            GameTooltip:AddLine("Letzte Aktualisierung: " .. text, 0.78, 0.75, 0.68)
        else
            GameTooltip:AddLine("Noch keine Aktualisierung bekommen", 0.78, 0.75, 0.68)
        end
        GameTooltip:AddLine("Die Abgleich-App der Gildenleitung holt die Suchen alle 2 Minuten von der Webseite. Ins Spiel kommen sie "
            .. "erst, wenn dort jemand neu lädt (/reload) – dann bekommen alle mit Addon den neuen Stand.", 1, 1, 1, true)
        if ns.Sync:HasApp() then
            GameTooltip:AddLine("Du hast die App: „Neu laden“ holt den neuesten Stand.", 0.84, 0.69, 0.35, true)
        end
        GameTooltip:Show()
    end
    stand:SetScript("OnEnter", StandTip)
    stand:SetScript("OnLeave", GameTooltip_Hide)
    p.webReload:SetScript("OnEnter", StandTip)
    p.webReload:SetScript("OnLeave", GameTooltip_Hide)
    local standTick = 0
    stand:SetScript("OnUpdate", function(_, e)
        standTick = standTick + e
        if standTick > 30 then standTick = 0; p:UpdateWebStand() end
    end)
    function p:UpdateWebStand()
        local s = ns.WebGroups:Stand()
        if s then
            local text = "Discord: Stand " .. date("%H:%M", s)
            p.webStand:SetText(time() - s >= 15 * 60 and T.Hex("orange", text) or T.Hex("muted", text))
        else
            p.webStand:SetText(T.Hex("muted", "Discord: kein Stand"))
        end
        p.webReload:SetShown(ns.Sync:HasApp())
    end

    -- Unterreiter „Eigene Gruppe“, links: Gruppe suchen
    local own = StartCard(q, "Gruppe suchen", 266)
    own:SetPoint("TOPLEFT")
    own:SetWidth(OWN_W)
    local inner = OWN_W - 32
    -- Wofür: frei eintragen („Hogger“, „PvP“, „Weltboss“) oder einen Dungeon aus der Liste wählen
    local PICK_W, ZONE_W = 84, 74
    p.what = T.EditBox(own, inner - PICK_W - ZONE_W - 12, "Wofür? Frei eintragen")
    p.what:SetPoint("TOPLEFT", 16, -30)
    local function PickButton(text, width, anchor, title, tip)
        local b = T.Button(own, text, width)
        b:SetHeight(26)
        b:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(title)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        return b
    end
    p.pick = PickButton("Dungeons", PICK_W, p.what, "Dungeon wählen",
        "Liste aller Dungeons mit empfohlenem Stufenbereich. Für alles andere – PvP, Weltboss, Hogger – einfach links hineinschreiben.")
    p.pickZone = PickButton("Gebiete", ZONE_W, p.pick, "Gemeinsam questen",
        "Liste der Questgebiete mit empfohlenem Stufenbereich. Gesucht werden ein bis vier Mitspieler, die Rolle ist egal. "
        .. "Welche Quests, schreibst du in die Notiz.")

    -- Aufklapplisten unter dem Feld: scrollbar, Passendes für die eigene Stufe grün
    local PICK_ROWS = 12
    local function PickMenu(items, onPick, where)
        local menu = T.Panel(q)
        menu:SetFrameStrata("DIALOG")
        menu:SetPoint("TOPRIGHT", p.pickZone, "BOTTOMRIGHT", 0, -2)
        menu:SetSize(inner + 40, 12 + PICK_ROWS * ROW_H) -- etwas breiter als die Karte: lange Namen passen
        menu:EnableMouse(true)
        menu:Hide()
        menu.scroll = T.Scroll(menu)
        menu.scroll:SetPoint("TOPLEFT", 6, -6)
        menu.scroll:SetPoint("BOTTOMRIGHT", -4, 6)
        menu.scroll.content:SetHeight(#items * ROW_H)
        menu.rows = {}
        for i, d in ipairs(items) do
            local row = CreateFrame("Button", nil, menu.scroll.content)
            row:SetHeight(ROW_H)
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], 0.14)
            row.level = T.Text(row, "small", "RIGHT")
            row.level:SetPoint("RIGHT", -4, 0)
            row.level:SetWidth(44)
            row.name = T.Text(row, "small")
            row.name:SetPoint("LEFT", 6, 0)
            row.name:SetPoint("RIGHT", row.level, "LEFT", -6, 0)
            row.name:SetWordWrap(false)
            row.name:SetText(d.name)
            row.item = d
            row:SetScript("OnClick", function()
                menu:Hide()
                onPick(d)
                p.what:ClearFocus()
                p.what:SetCursorPosition(0) -- lange Namen von vorn zeigen
            end)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:AddLine(d.name)
                GameTooltip:AddLine(where(d) .. "empfohlen für Stufe " .. d.min .. "–" .. d.max, 1, 1, 1)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            menu.rows[i] = row
        end
        -- Zeilen in dieser Reihenfolge untereinander, Farben nach Stufe; here: Gebiet, in dem man gerade steht
        function menu:Arrange(rows, level, here)
            for i, row in ipairs(rows) do
                local d = row.item
                local fits = G.Fits(d, level)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
                row:SetPoint("RIGHT", self.scroll.content, "RIGHT")
                row.level:SetText(T.Hex(fits and "green" or "muted", d.min .. "–" .. d.max))
                row.name:SetText((fits and T.Hex("goldBright", d.name) or d.name) .. (d == here and T.Hex("muted", "  ·  du bist hier") or ""))
            end
        end
        return menu
    end
    local pickMenu = PickMenu(G.DUNGEONS, function(d)
        p.zone = nil
        p.what:SetText(d.name)
        -- Gesucht wird die volle Gruppe dieses Dungeons (z. B. 10 in der Oberen Schwarzfelsspitze), ohne den eigenen Platz
        p:SetNeed(G.Size(d))
    end, function(d) return d.zone .. "  ·  " end)
    p.pickMenu = pickMenu
    function pickMenu:Open()
        local level = UnitLevel("player")
        local first
        for i, row in ipairs(self.rows) do
            if not first and G.Fits(row.item, level) then first = i end
        end
        self:Arrange(self.rows, level)
        self:Show()
        -- So weit blättern, dass der erste passende Dungeon oben steht (eine Zeile Vorlauf)
        local most = math.max(0, (#self.rows - PICK_ROWS) * ROW_H)
        self.scroll:SetVerticalScroll(math.min(most, math.max(0, ((first or 1) - 2) * ROW_H)))
        self.scroll.UpdateThumb()
    end
    local zoneMenu = PickMenu(G.GEBIETE, function(z) p:SetZone(z) end, function() return "" end)
    p.zoneMenu = zoneMenu
    -- Oben das Gebiet, in dem man gerade steht, dann die passenden, dann der Rest (jeweils nach Stufe)
    function zoneMenu:Open()
        local level = UnitLevel("player")
        local here = GetRealZoneText and GetRealZoneText()
        here = here and not ns.IsSecret(here) and G.Zone(here) or nil
        local sorted = {}
        for pass = 1, 3 do
            for _, row in ipairs(self.rows) do
                local rank = row.item == here and 1 or (G.Fits(row.item, level) and 2 or 3)
                if rank == pass then sorted[#sorted + 1] = row end
            end
        end
        self.sorted = sorted
        self:Arrange(sorted, level, here)
        self:Show()
        self.scroll:SetVerticalScroll(0)
        self.scroll.UpdateThumb()
    end
    p.pick:SetScript("OnClick", function()
        zoneMenu:Hide()
        if pickMenu:IsShown() then pickMenu:Hide() else pickMenu:Open() end
    end)
    p.pickZone:SetScript("OnClick", function()
        pickMenu:Hide()
        if zoneMenu:IsShown() then zoneMenu:Hide() else zoneMenu:Open() end
    end)
    q:HookScript("OnHide", function() pickMenu:Hide(); zoneMenu:Hide() end)
    -- Gesucht wird eine volle Fünfergruppe – ohne den Platz, den man selbst belegt („Ich gehe mit als“).
    -- Wer einen Dungeon aus der Liste wählt, bekommt dessen Gruppengröße (SetNeed).
    local MAX = { tank = 2, heal = 3, dd = 9 }
    function p:SetNeed(size)
        self.need = { tank = size.tank, heal = size.heal, dd = size.dd }
        local mine = ns.db.groups.myRole
        if mine and self.need[mine] then self.need[mine] = math.max(0, self.need[mine] - 1) end
        if self.Refresh and self.needButtons and self.needButtons.dd then self:Refresh() end
    end
    p:SetNeed(G.SIZE)
    -- Gemeinsam questen: Gebiet gewählt, gesucht werden Mitspieler ohne Rolle (stehen im Feld DD)
    function p:SetZone(z)
        self.zone = z
        self.need = { tank = 0, heal = 0, dd = G.QUEST_DEFAULT }
        self.what:SetText(z.name)
        self:Refresh()
    end
    p.needButtons = {}
    prev = nil
    for _, role in ipairs({ "tank", "heal", "dd" }) do
        local b = T.Button(own, "", (inner - 16) / 3)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", p.what, "BOTTOMLEFT", 0, -8) end
        b:SetScript("OnClick", function(_, button)
            local n = p.need[role] + (button == "RightButton" and -1 or 1)
            if n > MAX[role] then n = 0 elseif n < 0 then n = MAX[role] end
            p.need[role] = n
            p:Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Klick: mehr  ·  Rechtsklick: weniger")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        p.needButtons[role] = b
        prev = b
    end
    -- Beim Questen statt der drei Rollen: ein Knopf für die Zahl der Mitspieler
    p.needQuest = T.Button(own, "", inner)
    p.needQuest:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p.needQuest:SetPoint("TOPLEFT", p.what, "BOTTOMLEFT", 0, -8)
    p.needQuest:SetScript("OnClick", function(_, button)
        local n = p.need.dd + (button == "RightButton" and -1 or 1)
        if n > G.QUEST_MAX then n = 1 elseif n < 1 then n = G.QUEST_MAX end
        p.need.dd = n
        p:Refresh()
    end)
    p.needQuest:SetScript("OnEnter", p.needButtons.dd:GetScript("OnEnter"))
    p.needQuest:SetScript("OnLeave", GameTooltip_Hide)
    p.needQuest:Hide()
    -- Als was gehst du selbst mit? Steht bei den anderen unter „Wer ist dabei?“ (Klick: weiter, Rechtsklick: zurück)
    -- Noch nie gewählt: die Hauptrolle aus „Meine Rollen“ für diesen Charakter
    if ns.db.groups.myRole == nil and not G:Mine() then
        local _, myClass = UnitClass("player")
        local rmain, _, implicit = ns.Profile:RoleOf(ns.PlayerKey(), myClass)
        if rmain and not implicit then
            ns.db.groups.myRole = rmain
            if p.need[rmain] and p.need[rmain] > 0 then p.need[rmain] = p.need[rmain] - 1 end
        end
    end
    local MY_ROLES = { "", "tank", "heal", "dd" }
    p.myRole = T.Button(own, "", inner)
    p.myRole:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p.myRole:SetPoint("TOPLEFT", p.needButtons.tank, "BOTTOMLEFT", 0, -8)
    p.myRole:SetScript("OnClick", function(_, button)
        local cur = ns.db.groups.myRole or ""
        local index = 1
        for i, r in ipairs(MY_ROLES) do if r == cur then index = i end end
        index = index + (button == "RightButton" and -1 or 1)
        if index > #MY_ROLES then index = 1 elseif index < 1 then index = #MY_ROLES end
        local new = MY_ROLES[index] ~= "" and MY_ROLES[index] or nil
        -- Eigener Platz: bei der alten Rolle wieder suchen, bei der neuen einen weniger
        if cur ~= "" and p.need[cur] and p.need[cur] < MAX[cur] then p.need[cur] = p.need[cur] + 1 end
        if new and p.need[new] > 0 then p.need[new] = p.need[new] - 1 end
        ns.db.groups.myRole = new
        G:SetMyRole(ns.db.groups.myRole)
        p:Refresh()
    end)
    p.myRole:SetScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Als was gehst du selbst mit?")
        GameTooltip:AddLine("Steht bei den anderen unter „Wer ist dabei?“ ganz oben – so sieht jeder, dass z. B. der Heiler schon da ist.", 1, 1, 1, true)
        GameTooltip:AddLine("Klick: weiter  ·  Rechtsklick: zurück", 0.84, 0.69, 0.35)
        GameTooltip:Show()
    end)
    p.myRole:SetScript("OnLeave", GameTooltip_Hide)
    p.note = T.EditBox(own, inner, "Notiz, z. B. „gemütlich, mit Erklärung“")
    p.note:SetPoint("TOPLEFT", p.myRole, "BOTTOMLEFT", 0, -8)
    -- Für Mitglieder ohne Addon: Gesuch einmal in den Gildenchat schreiben (Wahl wird gemerkt)
    p.toChat = T.Checkbox(own, "Auch im Gildenchat posten")
    p.toChat:SetPoint("TOPLEFT", p.note, "BOTTOMLEFT", 0, -8)
    p.toChat:SetChecked(ns.db.groups.chat)
    p.toChat.onChange = function(checked) ns.db.groups.chat = checked end
    p.toChat:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Auch im Gildenchat posten")
        GameTooltip:AddLine("Beim Start einmal: „Suche für … noch 1 DD. Mit Addon über /ea gruppen melden, sonst anflüstern!“ – so sehen es auch Mitglieder ohne Addon.", 1, 1, 1, true)
        GameTooltip:AddLine("Lädst du jemanden ein, kommt eine kurze Zeile hinterher, z. B. „Halle der Thanen: noch 1 Tank und 1 DD gesucht“ – und am Ende „Gruppe ist voll“.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.toChat:SetScript("OnLeave", GameTooltip_Hide)
    -- Idee von Saleos Garthran: Anmeldungen zusätzlich als Flüsternachricht (gleicher Schalter wie in den Einstellungen)
    p.whisperMe = T.Checkbox(own, "Bei Anmeldung anflüstern lassen")
    p.whisperMe:SetPoint("LEFT", p.toChat, "RIGHT", 24, 0)
    p.whisperMe.onChange = function(checked) ns.Groups:SetWhisper(checked) end
    p.whisperMe:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Bei Anmeldung anflüstern lassen")
        GameTooltip:AddLine("Meldet sich jemand für deine Gruppe, flüstert er dich zusätzlich an – so verpasst du keine Anmeldung, auch wenn das Fenster zu ist.", 1, 1, 1, true)
        GameTooltip:AddLine("Klappt bei allen mit Addon ab Version 4.38.0.", 0.84, 0.69, 0.35, true)
        GameTooltip:Show()
    end)
    p.whisperMe:SetScript("OnLeave", GameTooltip_Hide)
    p.post = T.Button(own, "Gruppe suchen", 170, "primary")
    p.post:SetPoint("TOPLEFT", p.toChat, "BOTTOMLEFT", 0, -8)
    p.post:SetScript("OnClick", function()
        pickMenu:Hide()
        zoneMenu:Hide()
        p.what:ClearFocus()
        p.note:ClearFocus()
        G:Post(p.what:GetText(), p.need, p.note:GetText(), ns.db.groups.myRole, p.zone ~= nil)
    end)
    p.close = T.Button(own, "Beenden", inner - 178)
    p.close:SetPoint("LEFT", p.post, "RIGHT", 8, 0)
    p.close:SetScript("OnClick", function() G:Close() end)
    p.ownState = T.Text(own, "muted")
    p.ownState:SetPoint("TOPLEFT", p.post, "BOTTOMLEFT", 0, -10)
    p.ownState:SetWidth(inner)
    p.ownState:SetJustifyH("LEFT")

    -- Rechts daneben: wer möchte mit?
    local apps = StartCard(q, "Meldungen", 0)
    apps:SetPoint("TOPLEFT", own, "TOPRIGHT", 12, 0)
    apps:SetPoint("BOTTOMRIGHT")
    p.appsHint = T.Text(apps, "muted")
    p.appsHint:SetPoint("TOPLEFT", apps.kicker, "BOTTOMLEFT", 0, -6)
    p.appsHint:SetPoint("RIGHT", -16, 0)
    p.appsHint:SetJustifyH("LEFT")
    p.appsHint:SetSpacing(3)
    p.appRows = {}
    local APP_H = 30
    local function AppRow(i)
        local row = CreateFrame("Frame", nil, apps)
        row:SetPoint("TOPLEFT", 16, -28 - (i - 1) * APP_H)
        row:SetPoint("TOPRIGHT", -16, -28 - (i - 1) * APP_H)
        row:SetHeight(APP_H)
        row.text = T.Text(row, "small")
        row.text:SetPoint("LEFT")
        row.text:SetPoint("RIGHT", -170, 0)
        row.text:SetWordWrap(false)
        row.no = T.Button(row, "Absagen", 76)
        row.no:SetHeight(20)
        row.no:SetPoint("RIGHT")
        row.yes = T.Button(row, "Einladen", 80, "primary")
        row.yes:SetHeight(20)
        row.yes:SetPoint("RIGHT", row.no, "LEFT", -6, 0)
        p.appRows[i] = row
        return row
    end

    -- Unter „Wer ist dabei?“: Rolle, Name in Klassenfarbe, Stand
    local STATE = { dabei = { "in der Gruppe", "green" }, eingeladen = { "eingeladen", "green" }, gemeldet = { "gemeldet", "goldBright" },
        umloggen = { "loggt um", "goldBright" }, leitet = { "sucht die Gruppe", "goldBright" } }
    local function WhoLine(e, quest)
        local role = quest and "" or T.Hex("muted", e.role ~= "" and G.ROLES[e.role] or "–") .. "   "
        local st = STATE[e.state] or STATE.gemeldet
        return role .. "|c" .. ClassHex(e.classFile ~= "" and e.classFile or nil) .. e.name .. "|r  " .. T.Hex(st[2], st[1])
    end
    local function RefreshWho(sel)
        for _, r in ipairs(p.whoRows) do r:SetText("") end
        if not sel then
            p.whoTitle:SetText("")
            p.whoSub:SetText("Ein Gesuch anklicken – dann steht hier, wer schon mitkommt und in welcher Rolle.")
            return
        end
        p.whoTitle:SetText(G.Title(sel))
        local leader = ns.Members and ns.Members:Find(sel.leader)
        p.whoSub:SetText("Sucht: |c" .. ClassHex(leader and leader.classFile) .. ns.ShortName(sel.leader) .. "|r"
            .. (sel.quest and leader and tonumber(leader.level) and (" (Stufe " .. leader.level .. ")") or "") .. "  ·  noch " .. G.NeedOf(sel))
        local who = G:Who(sel)
        if not who then
            p.whoRows[1]:SetText(T.Hex("muted", "Noch keine Angaben – kommt mit dem nächsten Stand des Suchenden."))
            return
        end

        -- nach Rolle: Tank, Heiler, DD, ohne Rolle
        local order = { tank = 1, heal = 2, dd = 3 }
        local sorted = {}
        for _, e in ipairs(who) do sorted[#sorted + 1] = e end
        table.sort(sorted, function(a, b)
            if (a.state == "leitet") ~= (b.state == "leitet") then return a.state == "leitet" end
            local x, y = order[a.role] or 4, order[b.role] or 4
            if x ~= y then return x < y end
            return a.name < b.name
        end)
        local others = 0
        for i, e in ipairs(sorted) do
            if p.whoRows[i] then p.whoRows[i]:SetText(WhoLine(e, sel.quest)) end
            if e.state ~= "leitet" then others = others + 1 end
        end
        local nextRow = #sorted + 1
        if others == 0 and p.whoRows[nextRow] then
            p.whoRows[nextRow]:SetText(T.Hex("muted", "Noch niemand gemeldet – sei der Erste!"))
            nextRow = nextRow + 1
        end
        -- Fehlt ein Tank oder Heiler? Wer ist gerade online und hat die Rolle unter „Meine Rollen“ eingetragen?
        local M = ns.Members
        if M and M.list then
            local taken = {}
            for _, e in ipairs(who) do taken[ns.NameKey(e.name) or ""] = true end
            taken[ns.NameKey(sel.leader) or ""] = true
            local blocks = {}
            -- Stufe hinter jedem Namen. Ist der Stufenbereich bekannt, stehen Passende zuerst und in Grün, dann die nächsten
            local target = G.Target(sel)
            local function Distance(level)
                if not target then return 0 end
                return level < target.min and target.min - level or math.max(0, level - target.max)
            end
            for _, role in ipairs({ "tank", "heal" }) do
                if (sel.need[role] or 0) > 0 then
                    local names = {}
                    for _, e in ipairs(M.list) do
                        if e.online and not taken[e.key] and ns.Profile:Plays(e.key, e.classFile, role) then
                            local level = tonumber(e.level) or 0
                            names[#names + 1] = { name = "|c" .. ClassHex(e.classFile) .. e.display .. "|r", level = level,
                                distance = Distance(level), fits = target ~= nil and G.Fits(target, level), pos = #names }
                        end
                    end
                    table.sort(names, function(a, b)
                        if a.distance ~= b.distance then return a.distance < b.distance end
                        return a.pos < b.pos
                    end)
                    if #names > 0 then blocks[#blocks + 1] = { role = role, names = names } end
                end
            end
            -- Ein Name pro Zeile. Reicht der Platz nicht, stehen zwei nebeneinander; was dann noch fehlt, wird gezählt.
            local free = #p.whoRows - nextRow + 1 - #blocks
            local perRow, needed = 1, 0
            for _, b in ipairs(blocks) do needed = needed + #b.names end
            if needed > free then perRow = 2 end
            for n, b in ipairs(blocks) do
                local lines = math.ceil(#b.names / perRow)
                local later = blocks[n + 1] and math.ceil(#blocks[n + 1].names / perRow) or 0
                -- der folgenden Rolle höchstens die Hälfte freihalten
                local room = math.min(lines, free - math.min(later, math.floor(free / 2)))
                if room < 1 then break end
                free = free - room
                p.whoRows[nextRow]:SetText(T.Hex("muted", "Online und " .. (b.role == "tank" and "tanken" or "heilen") .. " auch:"))
                local icon = ns.Profile.RoleIcons(b.role, nil, 12) .. " "
                local texts = {}
                for k, e in ipairs(b.names) do
                    texts[k] = e.name
                    if e.level > 0 then
                        texts[k] = e.name .. (perRow == 1 and "  " or " ") .. T.Hex(e.fits and "green" or "muted",
                            perRow == 1 and ("Stufe " .. e.level .. (e.fits and "  ·  passt" or "")) or e.level)
                    end
                end
                for line = 1, room do
                    local from = (line - 1) * perRow + 1
                    local text = icon .. table.concat(texts, ", ", from, math.min(from + perRow - 1, #b.names))
                    if line == room and room < lines then
                        text = T.Hex("muted", "… und " .. (#b.names - from + 1) .. " weitere")
                    end
                    p.whoRows[nextRow + line]:SetText(text)
                end
                nextRow = nextRow + room + 1
            end
        end
    end

    -- Ausgewählte Heldenstunde: erst die Anmeldungen nach Rolle, später die Gruppen (die eigene zuerst und ausführlich)
    -- compact = false: Namen und Wünsche einzeln untereinander; true: hintereinander, mit Umbruch
    local function HeroLines(e, me, compact)
        local lines = {}
        local function Add(text) lines[#lines + 1] = text end
        local function Person(m, role)
            return T.Hex("muted", G.ROLES[role]) .. "   |c" .. ClassHex(ClassFileFromName(m.class)) .. m.name .. "|r"
        end
        -- „Vielleicht: …“, „Wünsche: …“: ein Eintrag steht neben der Überschrift, mehrere darunter
        local function AddList(head, items)
            if #items == 0 then return end
            if #items > 1 and not compact then
                Add(T.Hex("muted", head .. ":"))
                for _, item in ipairs(items) do Add("   " .. T.Hex("muted", item)) end
                return
            end
            Add(T.Hex("muted", head .. ": " .. table.concat(items, ", ")))
        end
        local ORDER = { "tank", "heal", "dd" }
        if e.state == "abgesagt" then
            Add(T.Hex("red", "Diese Heldenstunde fällt aus."))
        elseif #e.groups > 0 then
            local mine = me and e.groups[me.group]
            local function Head(gr)
                Add(T.Hex("goldBright", (gr == mine and "Deine Gruppe" or ("Gruppe " .. gr.nr)) .. ": " .. gr.what))
            end
            if mine then
                Head(mine)
                for _, role in ipairs(ORDER) do
                    for _, m in ipairs(mine.people) do if m.as == role then Add(Person(m, role)) end end
                end
                if mine.missing ~= "" then Add(T.Hex("orange", "Fehlt noch: " .. mine.missing)) end
            end
            for _, gr in ipairs(e.groups) do
                if gr ~= mine then
                    Head(gr)
                    for _, role in ipairs(ORDER) do
                        local people = {}
                        for _, m in ipairs(gr.people) do if m.as == role then people[#people + 1] = m end end
                        if compact and #people > 0 then
                            local names = {}
                            for n, m in ipairs(people) do names[n] = "|c" .. ClassHex(ClassFileFromName(m.class)) .. m.name .. "|r" end
                            Add(T.Hex("muted", G.ROLES[role]) .. "   " .. table.concat(names, ", "))
                        else
                            for _, m in ipairs(people) do Add(Person(m, role)) end
                        end
                    end
                end
            end
            local rest = {}
            for _, m in ipairs(e.people) do if not m.maybe and not e.groups[m.group] then rest[#rest + 1] = m.name end end
            AddList("Noch ohne Gruppe", rest)
        else
            for _, role in ipairs(ORDER) do
                for _, m in ipairs(e.people) do
                    if not m.maybe and m.role == role then
                        local also = {}
                        for r in m.also:gmatch("%a+") do if G.ROLES[r] then also[#also + 1] = G.ROLES[r] end end
                        Add(Person(m, role) .. (#also > 0 and T.Hex("muted", "  auch " .. table.concat(also, ", ")) or ""))
                    end
                end
            end
            local maybe = {}
            for _, m in ipairs(e.people) do if m.maybe then maybe[#maybe + 1] = m.name end end
            AddList("Vielleicht", maybe)
            if #lines == 0 then Add(T.Hex("muted", "Noch niemand angemeldet – sei der Erste!")) end
            local wishes = {}
            for wish in e.wishes:gmatch("[^,]+") do wishes[#wishes + 1] = strtrim(wish) end
            AddList("Wünsche", wishes)
        end
        return lines
    end
    local function RefreshHero(e)
        local count, me = ns.WebGroups.HeroCount(e)
        p.whoTitle:SetText("Heldenstunde")
        p.whoSub:SetText(ns.WebGroups.When(e) .. "  ·  ab Stufe " .. e.level .. "  ·  " .. count .. " dabei")
        local rows = #p.whoRows
        local function Fill(lines)
            if #lines > rows then
                local more = #lines - rows + 1
                lines[rows] = T.Hex("muted", "… und " .. more .. " weitere Zeilen – alles im Discord")
            end
            for i, r in ipairs(p.whoRows) do r:SetText(lines[i] or "") end
        end
        local lines = HeroLines(e, me, false)
        local tooMany = #lines > rows
        Fill(lines)
        if tooMany or WhoOverflow() then Fill(HeroLines(e, me, true)) end
    end

    function p:Refresh()
        -- wer die Liste sieht, hat die Gesuche gesehen: Plakette weg bis zum nächsten neuen
        if not q:IsShown() then G:MarkSeen() end
        local mine = G:Mine()
        local groups = G:List()
        -- Heldenstunde (von der Webseite) steht ganz oben
        local heroes = ns.WebGroups:Heroes()
        local hero
        for _, e in ipairs(heroes) do if e.id == p.hero then hero = e end end
        if not hero then p.hero = nil end
        if not hero and (not p.selected or not G.list[p.selected]) then
            p.selected = nil
            for _, g in ipairs(groups) do
                if g ~= mine then p.selected = g.id; break end
            end
            if not p.selected and heroes[1] then hero = heroes[1]; p.hero = hero.id end
        end
        -- Dazu die Suchen aus Discord und Webseite (Hinweis, melden nur dort)
        local web = ns.WebGroups:Active()
        p:UpdateWebStand()
        local rows = {}
        for _, e in ipairs(heroes) do rows[#rows + 1] = e end
        for _, g in ipairs(groups) do rows[#rows + 1] = g end
        for _, e in ipairs(web) do
            e.web = true
            rows[#rows + 1] = e
        end
        p.empty:SetShown(#rows == 0)
        -- Empfohlene Stufe hinter bekannten Dungeons: grün, wenn sie zur eigenen Stufe passt
        local myLevel = UnitLevel("player")
        local function LevelText(g)
            local d = G.Target(g)
            if not d then return "" end
            return "  " .. T.Hex(G.Fits(d, myLevel) and "green" or "muted", d.min .. "–" .. d.max)
        end
        list:SetData(rows, function(row, g)
            if g.held then
                local count, me = ns.WebGroups.HeroCount(g)
                row.cols.who:SetText((g == hero and T.Hex("goldBright", "» ") or "") .. "Elternabend")
                row.cols.what:SetText(T.Hex("goldBright", "Heldenstunde") .. "  " .. T.Hex((myLevel or 0) >= g.level and "green" or "muted", "ab " .. g.level)
                    .. (me and not me.maybe and T.Hex("green", "  ·  du bist dabei") or ""))
                row.cols.need:SetText(count == 0 and T.Hex("muted", "noch niemand") or (count .. " dabei"))
                row.cols.status:SetText(g.state == "abgesagt" and T.Hex("red", "fällt aus")
                    or T.Hex("goldBright", ns.WebGroups.When(g)) .. (#g.groups > 0 and T.Hex("green", "  ·  Gruppen") or ""))
                return
            end
            if g.web then
                row.cols.who:SetText(T.Hex("muted", g.by))
                row.cols.what:SetText(T.Hex("cream", G.Title(g)) .. LevelText(g))
                row.cols.need:SetText(T.Hex("muted", G.NeedOf(g)))
                -- Zeit in der breiten Spalte „Status“, sonst wird sie hinter langen Dungeonnamen abgeschnitten
                row.cols.status:SetText(T.Hex("goldBright", ns.WebGroups.When(g)) .. T.Hex("muted", "  ·  ")
                    .. T.Hex("ff8f9bff", g.source == "web" and "Webseite" or "Discord"))
                return
            end
            local selected = g.id == p.selected
            row.cols.who:SetText((selected and T.Hex("goldBright", "» ") or "") .. ns.ShortName(g.leader))
            -- Notiz dezent hinter dem Ziel; zu lang wird sie gekürzt, im Tooltip steht sie ganz
            row.cols.what:SetText(T.Hex("goldBright", G.Title(g)) .. LevelText(g)
                .. (g.note ~= "" and T.Hex("muted", "  ·  " .. g.note) or ""))
            row.cols.need:SetText(G.NeedOf(g))
            local sent = G.sent[g.id]
            if g == mine then
                row.cols.status:SetText(T.Hex("green", "deine Gruppe"))
            elseif sent and SENT[sent.state] then
                row.cols.status:SetText(T.Hex(SENT[sent.state][2], SENT[sent.state][1])
                    .. (sent.alt and T.Hex("muted", " · " .. ns.ShortName(sent.alt)) or ""))
            else
                row.cols.status:SetText(T.Hex("muted", math.floor((GetTime() - g.started) / 60) .. " Min"))
            end
        end)

        -- Charakterwahl fürs Melden
        local chars = G:MyCharacters()
        if p.alt and not ns.db.myChars[ns.NameKey(p.alt) or ""] then p.alt = nil end
        local shown
        for _, c in ipairs(chars) do
            if (p.alt and ns.SameName(c.name, p.alt)) or (not p.alt and c.current) then shown = c end
        end
        if shown and not shown.current then
            p.altButton:SetText("Mit: |c" .. ClassHex(shown.classFile) .. ns.ShortName(shown.name) .. "|r (" .. shown.level .. ")")
        else
            p.altButton:SetText("Mit: diesem Charakter")
        end

        local sel = p.selected and G.list[p.selected]
        -- Beim eigenen Gesuch kann man sich nicht melden: Knöpfe aus, kurzer Hinweis
        local own = sel ~= nil and sel == mine
        -- Die eigenen Rollen des gewählten Charakters: Hauptrolle mit Stern, „kann auch“ +
        local asChar = shown or { key = ns.PlayerKey(), classFile = select(2, UnitClass("player")) }
        local rmain, ralso = ns.Profile:RoleOf(asChar.key, asChar.classFile)
        local quest = sel ~= nil and sel.quest == true
        p.joinQuest:SetShown(quest)
        p.joinQuest:SetEnabled(quest and not own and sel.need.dd > 0)
        for role, b in pairs(p.joinButtons) do
            b:SetShown(not quest)
            b:SetEnabled(sel ~= nil and not own and sel.need[role] > 0)
            b:SetText("Als " .. G.ROLES[role] .. (rmain == role and (" " .. ns.Profile.STAR) or (ralso and ralso[role]) and T.Hex("green", " +") or ""))
            b:SetSelected(rmain == role)
        end
        siteLabel:SetText(hero and "Heldenstunde, hier anmelden:" or "Gruppensuche auf der Webseite:")
        site:SetShown(not hero)
        heroSite:SetShown(hero ~= nil)
        if hero then
            p.selText:SetText(T.Hex("muted", "Anmelden im Discord oder auf der Webseite."))
        elseif own then
            p.selText:SetText(T.Hex("muted", "Das ist dein eigenes Gesuch."))
        else
            p.selText:SetText(sel and ("bei " .. T.Hex("goldBright", ns.ShortName(sel.leader)) .. ": " .. G.Title(sel))
                or T.Hex("muted", "Erst oben ein Gesuch anklicken."))
        end
        if hero then RefreshHero(hero) else RefreshWho(sel) end
        WhoClip()

        -- Laufendes Gesuch im Formular zeigen (nach neu laden, nach Einladungen, nach „Aktualisieren“),
        -- damit man es direkt ändern kann – eigene, noch nicht gespeicherte Änderungen bleiben stehen
        if mine then
            local key = table.concat({ mine.id, mine.what, mine.note, mine.need.tank, mine.need.heal, mine.need.dd, mine.quest and "gebiet" or "" }, "\t")
            if p.syncedKey ~= key then
                p.syncedKey = key
                p.need.tank, p.need.heal, p.need.dd = mine.need.tank, mine.need.heal, mine.need.dd
                p.zone = mine.quest and G.Zone(mine.what) or nil
                if p.zone or not p.what:HasFocus() then p.what:SetText(mine.what) end
                if not p.note:HasFocus() then p.note:SetText(mine.note or "") end
            end
        else
            p.syncedKey = nil
        end
        for role, b in pairs(p.needButtons) do
            b:SetShown(not p.zone)
            b:SetText(G.ROLES[role] .. ": " .. p.need[role])
        end
        p.needQuest:SetShown(p.zone ~= nil)
        p.needQuest:SetText("Mitspieler gesucht: " .. T.Hex("goldBright", p.need.dd))
        p.whisperMe:SetChecked(ns.db.groups.whisper == true)
        local myRole = ns.db.groups.myRole
        p.myRole:SetEnabled(not p.zone)
        p.myRole:SetText(p.zone and "Zum Questen ist jede Rolle willkommen" or "Ich gehe mit als: " .. (myRole and T.Hex("goldBright", G.ROLES[myRole]) or T.Hex("muted", "– (wählen)")))
        p:UpdatePost()
        p.close:SetEnabled(mine ~= nil)
        local applicants = G:Applicants()
        if mine then
            p.ownState:SetText(T.Hex("green", "Läuft") .. "  ·  seit " .. math.floor((GetTime() - mine.started) / 60) ..
                " Min  ·  noch " .. G.NeedOf(mine)
                .. (mine.target and ("\n" .. T.Hex("muted", "Schließt von selbst, sobald die Gruppe voll ist.")) or ""))
        else
            p.ownState:SetText(T.Hex("muted", "Tipp: Schau vorher kurz unter „Offene Gruppen“ – dort stehen auch die Suchen "
                .. "aus dem Discord und von der Webseite. Vielleicht sucht schon jemand dasselbe."))
        end

        p.appsHint:SetShown(#applicants == 0)
        p.appsHint:SetText(mine and "Noch hat sich niemand gemeldet." or
            "Wer sich auf dein Gesuch meldet, steht hier – mit Knopf zum Einladen.")
        local maxRows = 12
        for i = 1, math.max(#applicants, #p.appRows) do
            local a = applicants[i]
            local row = p.appRows[i] or (a and i <= maxRows and AppRow(i))
            if row then
                row:SetShown(a ~= nil and i <= maxRows)
                if a and i <= maxRows then
                    local state = a.state == "invited" and T.Hex("green", "  eingeladen")
                        or (a.state == "declined" and T.Hex("dim", "  abgesagt"))
                        or (a.state == "relog" and (a.altOnline and T.Hex("green", "  ist da") or T.Hex("goldBright", "  loggt um")))
                        or ""
                    -- Mit Twink: „Beta » Thorin“ – der Name in Klassenfarbe ist der, der mitkommt
                    local who = a.alt and (T.Hex("muted", ns.ShortName(a.name) .. " » ") .. "|c" .. ClassHex(a.classFile ~= "" and a.classFile or nil)
                        .. ns.ShortName(a.alt) .. "|r") or ("|c" .. ClassHex(a.classFile ~= "" and a.classFile or nil) .. ns.ShortName(a.name) .. "|r")
                    row.text:SetText(who .. (mine and mine.quest and "" or ("  " .. T.Hex("muted", G.ROLES[a.role]))) .. state)
                    row.yes:SetEnabled(a.state == "new" or a.state == "relog")
                    row.no:SetEnabled(a.state == "new")
                    row.yes:SetScript("OnClick", function() G:Invite(a) end)
                    row.no:SetScript("OnClick", function() G:Decline(a) end)
                end
            end
        end
    end

    -- „Aktualisieren“ ausgrauen, solange es nichts bewirkt: nichts geändert und der Gildenchat (Haken an)
    -- ist noch gesperrt (höchstens alle 5 Minuten) – bzw. ohne Haken einfach nichts geändert.
    function p:UpdatePost()
        local mine = G:Mine()
        if not mine then
            p.post:SetText("Gruppe suchen")
            p.post:SetEnabled(true)
            return
        end
        local changed = strtrim(p.what:GetText() or "") ~= mine.what
            or strtrim(p.note:GetText() or "") ~= (mine.note or "")
            or (p.zone ~= nil) ~= (mine.quest == true)
            or p.need.tank ~= mine.need.tank or p.need.heal ~= mine.need.heal or p.need.dd ~= mine.need.dd
        local wait = G:ChatWait()
        local chatNow = ns.db.groups.chat and wait <= 0
        p.post:SetEnabled(changed or chatNow)
        if not changed and ns.db.groups.chat and wait > 0 then
            p.post:SetText("Aktualisieren (" .. math.ceil(wait / 60) .. " Min)")
        else
            p.post:SetText("Aktualisieren")
        end
    end
    p.what:HookScript("OnTextChanged", function()
        -- Gebiet gewählt und dann etwas anderes hineingeschrieben: wieder ein gewöhnliches Gesuch mit Rollen
        if p.zone and strtrim(p.what:GetText() or "") ~= p.zone.name then
            p.zone = nil
            p:SetNeed(G.SIZE)
        end
        p:UpdatePost()
    end)
    p.note:HookScript("OnTextChanged", function() p:UpdatePost() end)
    local chatChange = p.toChat.onChange
    p.toChat.onChange = function(checked)
        if chatChange then chatChange(checked) end
        p:UpdatePost()
    end

    q.Refresh = function() p:Refresh() end

    -- Laufzeiten aktuell halten, solange der Reiter offen ist
    local elapsed = 0
    local function Tick(_, e)
        elapsed = elapsed + e
        if elapsed > 15 then
            elapsed = 0
            p:Refresh()
        end
    end
    p:SetScript("OnUpdate", Tick)
    q:SetScript("OnUpdate", Tick)

    return p
end

-- Reiter: Pinnwand -----------------------------------------------------------------
local WEEKDAYS_SHORT = { "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" }

local function DayLabel(t)
    local today = date("%Y%m%d")
    local d = date("%Y%m%d", t)
    if d == today then return "heute" end
    if d == date("%Y%m%d", time() + 86400) then return "morgen" end
    return WEEKDAYS_SHORT[tonumber(date("%w", t)) + 1] .. " " .. date("%d.%m.", t)
end

local function WhenLabel(t)
    return DayLabel(t) .. " " .. date("%H:%M", t)
end

-- „noch 3 Tage“ / „noch 5 Std.“
local function LeftLabel(expires)
    local left = expires - ns.Board.Now()
    if left <= 0 then return "abgelaufen" end
    if left < 3600 then return "noch " .. math.max(1, math.floor(left / 60)) .. " Min." end
    if left < 86400 then return "noch " .. math.floor(left / 3600) .. " Std." end
    local days = math.floor(left / 86400)
    return "noch " .. days .. (days == 1 and " Tag" or " Tage")
end

function UI:CreateBoardPanel()
    local p = self:NewPanel()
    local B = ns.Board
    local rightWidth = 360
    local leftWidth = CONTENT_W - rightWidth - 12
    local inner = rightWidth - 32
    p.mode = "detail"

    local function CatText(cat)
        local c = B.CAT[cat] or B.CAT.info
        return T.Hex(c.color, c.label)
    end

    -- Oben links: Filter und Zähler ---------------------------------------------------
    local FILTER_W = 160
    p.filter = nil
    local filterBtn = T.Button(p, "Alle Zettel", FILTER_W)
    filterBtn:SetPoint("TOPLEFT", 0, 0)
    local menu = T.Panel(p)
    menu:SetFrameStrata("DIALOG")
    menu:SetPoint("TOPLEFT", filterBtn, "BOTTOMLEFT", 0, -2)
    menu:SetWidth(FILTER_W)
    menu:EnableMouse(true)
    menu:Hide()
    menu.buttons = {}
    local FILTERS = { { label = "Alle Zettel" }, { label = "An mich", value = "mine" }, { label = "Von mir", value = "own" } }
    for _, c in ipairs(B.CATS) do table.insert(FILTERS, { label = c.label, value = c.key }) end
    local function FilterLabel(v)
        for _, f in ipairs(FILTERS) do if f.value == v then return f.label end end
        return "Alle Zettel"
    end
    for i, f in ipairs(FILTERS) do
        local b = T.Button(menu, f.label, FILTER_W - 12)
        b:SetHeight(22)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
        b:SetScript("OnClick", function()
            p.filter = f.value
            menu:Hide()
            p:Refresh()
        end)
        menu.buttons[i] = b
    end
    menu:SetHeight(10 + #FILTERS * 24)
    filterBtn:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
    p:HookScript("OnHide", function() menu:Hide() end)

    -- Umschalter: Karteikarten oder Liste (gemerkt in ns.db.board.view)
    local VIEW_W = 96
    p.summary = T.Text(p, "muted")
    p.summary:SetPoint("LEFT", filterBtn, "RIGHT", 12, 0)
    p.summary:SetWidth(leftWidth - FILTER_W - 12 - 140 - 12 - 2 * VIEW_W - 4 - 8)
    p.summary:SetWordWrap(false)

    local newBtn = T.Button(p, "Neuer Zettel", 140, "primary")
    newBtn:SetPoint("TOPRIGHT", -(rightWidth + 12), 0)
    newBtn:SetScript("OnClick", function()
        p.mode = (p.mode == "new") and "detail" or "new"
        p:Refresh()
    end)

    p.viewList = T.Button(p, "Liste", VIEW_W)
    p.viewList:SetPoint("RIGHT", newBtn, "LEFT", -12, 0)
    p.viewCards = T.Button(p, "Karteikarten", VIEW_W)
    p.viewCards:SetPoint("RIGHT", p.viewList, "LEFT", -4, 0)
    local function View()
        return ns.db.board.view == "list" and "list" or "cards"
    end
    p.View = View
    for btn, v in pairs({ [p.viewList] = "list", [p.viewCards] = "cards" }) do
        btn.view = v
        btn:SetScript("OnClick", function()
            ns.db.board.view = v
            p:Refresh()
        end)
    end

    -- Liste ------------------------------------------------------------------------------
    local list = CreateList(p, {
        { key = "mark", x = 2, w = 16 },
        { key = "cat", label = "Art", x = 18, w = 84 },
        { key = "title", label = "Zettel", x = 104, w = 248 },
        { key = "from", label = "Von", x = 354, w = 100 },
        { key = "to", label = "An", x = 456, w = 84 },
        { key = "when", label = "Wann", x = 542, w = 92 },
        { key = "echo", label = "Echo", x = 636 },
    })
    list.panel:SetPoint("TOPLEFT", 0, -36)
    list.panel:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 36)
    list.onClick = function(_, n, button)
        if button == "RightButton" then
            if ChatFrame_SendTell then ChatFrame_SendTell(n.author) elseif ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(n.author) end
            return
        end
        p.selected = n.id
        p.mode = "detail"
        p:Refresh()
    end
    list.onEnter = function(row, n)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(n.title, 0.95, 0.86, 0.6, true)
        if n.text ~= "" then GameTooltip:AddLine(B.Markup(n.text, true), 1, 1, 1, true) end
        GameTooltip:AddLine("Klick: lesen  ·  Rechtsklick: " .. (ns.ShortName(n.author) or "") .. " anflüstern", 0.84, 0.69, 0.35)
        GameTooltip:Show()
    end
    p.empty = T.Text(list.panel, "muted", "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetWidth(leftWidth - 80)
    p.empty:SetSpacing(3)

    -- Karteikarten: drei nebeneinander, darunter scrollen ------------------------------------
    local CARD_COLS, CARD_GAP, CARD_H = 3, 10, 158
    local CARD_W = math.floor((leftWidth - 10 - CARD_GAP * (CARD_COLS - 1)) / CARD_COLS)
    local REACT_W = 108
    local cards = CreateFrame("Frame", nil, p)
    cards:SetPoint("TOPLEFT", 0, -36)
    cards:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 36)
    local cardSf = T.Scroll(cards)
    cardSf:SetPoint("TOPLEFT")
    cardSf:SetPoint("BOTTOMRIGHT")
    p.cards, p.cardList = cards, {}

    local function Rgb(key)
        local h = T.hex[key] or key
        return tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, tonumber(h:sub(7, 8), 16) / 255
    end

    local function NewCard(i)
        local col = T.colors
        local c = CreateFrame("Button", nil, cardSf.content, "BackdropTemplate")
        c:SetSize(CARD_W, CARD_H)
        c:SetPoint("TOPLEFT", ((i - 1) % CARD_COLS) * (CARD_W + CARD_GAP), -math.floor((i - 1) / CARD_COLS) * (CARD_H + CARD_GAP))
        T.Backdrop(c, col.panel, 0.92, 0.45)
        c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local hl = c:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(col.gold[1], col.gold[2], col.gold[3], 0.07)
        -- Farbiges Schildchen mit der Art
        c.chip = c:CreateTexture(nil, "ARTWORK")
        c.chip:SetPoint("TOPLEFT", 12, -12)
        c.chip:SetHeight(16)
        c.chipText = T.Text(c, "kicker")
        c.chipText:SetPoint("LEFT", c.chip, "LEFT", 6, 0)
        c.chipText:SetTextColor(col.ink[1], col.ink[2], col.ink[3], 1)
        c.chipText:SetShadowOffset(0, 0)
        c.corner = T.Text(c, "kicker", "RIGHT")
        c.corner:SetPoint("TOPRIGHT", -12, -16)
        c.title = T.Text(c, "heading")
        c.title:SetPoint("TOPLEFT", 12, -38)
        c.title:SetWidth(CARD_W - 24)
        c.title:SetWordWrap(false)
        c.text = T.Text(c, "muted")
        c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -6)
        c.text:SetWidth(CARD_W - 24)
        c.text:SetHeight(44)
        c.text:SetJustifyV("TOP")
        c.text:SetSpacing(2)
        c.text:SetMaxLines(3)
        c.meta = T.Text(c, "small")
        c.meta:SetPoint("BOTTOMLEFT", 12, 40)
        c.meta:SetWidth(CARD_W - 24)
        c.meta:SetWordWrap(false)
        c.info = T.Text(c, "muted")
        c.info:SetPoint("BOTTOMLEFT", 12, 17)
        c.info:SetWidth(CARD_W - 24 - REACT_W - 6)
        c.info:SetWordWrap(false)
        -- Rückmelde-Knopf: golden, wenn man schon dabei ist
        local function React() if c.data then B:React(c.data.id) end end
        c.react = T.Button(c, "", REACT_W)
        c.react:SetHeight(24)
        c.react:SetPoint("BOTTOMRIGHT", -10, 10)
        c.react:SetScript("OnClick", React)
        c.reacted = T.Button(c, "", REACT_W, "primary")
        c.reacted:SetHeight(24)
        c.reacted:SetPoint("BOTTOMRIGHT", -10, 10)
        c.reacted:SetScript("OnClick", React)
        c:SetScript("OnClick", function(_, button) if c.data then list.onClick(c, c.data, button) end end)
        c:SetScript("OnEnter", function() if c.data then list.onEnter(c, c.data) end end)
        c:SetScript("OnLeave", GameTooltip_Hide)
        return c
    end

    local function FillCard(c, n)
        local col = T.colors
        local cat = B.CAT[n.cat] or B.CAT.info
        local done = n.state == "erledigt"
        local sel = n.id == p.selected
        c:SetAlpha(done and 0.6 or 1)
        if sel then
            c:SetBackdropBorderColor(col.goldBright[1], col.goldBright[2], col.goldBright[3], 1)
        else
            c:SetBackdropBorderColor(col.gold[1], col.gold[2], col.gold[3], n.pinned and 0.8 or 0.45)
        end
        local r, g, b = Rgb(done and "dim" or cat.color)
        c.chip:SetColorTexture(r, g, b, 1)
        c.chipText:SetText(cat.label:upper())
        c.chip:SetWidth(math.max(30, (c.chipText:GetStringWidth() or 40) + 12))
        local corner = {}
        if p.fresh[n.id] then table.insert(corner, T.Hex("goldBright", "NEU")) end
        if done then table.insert(corner, T.Hex("green", "ERLEDIGT")) elseif n.pinned then table.insert(corner, "ANGEPINNT") end
        c.corner:SetText(table.concat(corner, "  ·  "))
        c.title:SetText(n.title)
        c.text:SetText(n.text ~= "" and B.Markup(n.text, true) or T.Hex("dim", "Kein weiterer Text."))
        c.meta:SetText(T.Hex("dim", "von ") .. (ns.ShortName(n.author) or "?") .. T.Hex("dim", "  ·  an ")
            .. (n.to == "all" and "alle" or T.Hex("goldBright", B:ToLabel(n.to))))
        local info = n.when and T.Hex("goldBright", WhenLabel(n.when)) or LeftLabel(n.expires)
        local replies = #B:Replies(n)
        if replies > 0 then info = info .. "  ·  " .. replies .. " Antw." end
        c.info:SetText(info)
        local reacts, mine = #B:Reactions(n), B:HasReacted(n)
        local label = cat.react .. (reacts > 0 and ("  ·  " .. reacts) or "")
        c.react:SetShown(not mine)
        c.reacted:SetShown(mine)
        c.react:SetText(label)
        c.reacted:SetText(label)
        c.react:SetEnabled(not done)
    end

    local function ShowCards(notes)
        for i, n in ipairs(notes) do
            local c = p.cardList[i] or NewCard(i)
            p.cardList[i] = c
            c.data = n
            FillCard(c, n)
            c:Show()
        end
        for i = #notes + 1, #p.cardList do
            p.cardList[i]:Hide()
            p.cardList[i].data = nil
        end
        local rows = math.ceil(#notes / CARD_COLS)
        cardSf.content:SetHeight(math.max(1, rows * (CARD_H + CARD_GAP) - CARD_GAP))
        cardSf.UpdateThumb()
    end

    -- Unten links: Hinweis, alles gelesen, Export für die Webseite
    local readAll = T.Button(p, "Alles gelesen", 120)
    readAll:SetPoint("BOTTOMLEFT", 0, 0)
    readAll:SetScript("OnClick", function()
        p.fresh = {}
        B:MarkAllSeen()
    end)
    local export = T.Button(p, "Für die Webseite", 140)
    export:SetPoint("LEFT", readAll, "RIGHT", 8, 0)
    export:SetScript("OnClick", function()
        local text, count = B:ExportForWeb()
        UI:TextDialog("Pinnwand für die Webseite",
            count .. " Zettel an alle (persönliche Zettel und Gruppenzettel bleiben im Spiel). Mit Strg+C kopieren und auf "
            .. ns.WEBSITE .. "/pinnwand.php unter „Für die Gildenleitung“ einfügen.", text)
    end)
    p.export = export
    p.hint = T.Text(p, "muted")
    p.hint:SetPoint("LEFT", export, "RIGHT", 12, 0)
    p.hint:SetPoint("RIGHT", list.panel, "RIGHT")
    p.hint:SetWordWrap(false)
    p.hint:SetText("Zettel wandern von Addon zu Addon – sichtbar für alle mit Addon.")

    -- Rechts: gewählter Zettel ------------------------------------------------------------
    local detail = StartCard(p, "Zettel", 0)
    detail:SetPoint("TOPRIGHT")
    detail:SetPoint("BOTTOMRIGHT")
    detail:SetWidth(rightWidth)
    p.dTitle = T.Text(detail, "heading")
    p.dTitle:SetPoint("TOPLEFT", 16, -28)
    p.dTitle:SetWidth(inner)
    p.dTitle:SetSpacing(2)
    p.dMeta = T.Text(detail, "muted")
    p.dMeta:SetPoint("TOPLEFT", p.dTitle, "BOTTOMLEFT", 0, -6)
    p.dMeta:SetWidth(inner)
    p.dMeta:SetSpacing(3)

    -- Unten: Knöpfe und Antwortfeld
    local reply = T.EditBox(detail, inner - 100, "Antworten …")
    reply:SetPoint("BOTTOMLEFT", 16, 72)
    reply:SetMaxLetters(B.REPLY_MAX)
    local send = T.Button(detail, "Senden", 92)
    send:SetPoint("LEFT", reply, "RIGHT", 8, 0)
    local function SendReply()
        if p.selected and B:Reply(p.selected, reply:GetText()) then reply:SetText("") end
        reply:ClearFocus()
    end
    send:SetScript("OnClick", SendReply)
    reply:SetScript("OnEnterPressed", SendReply)

    p.react = T.Button(detail, "", (inner - 8) / 2, "primary")
    p.react:SetPoint("BOTTOMLEFT", 16, 42)
    p.react:SetScript("OnClick", function() if p.selected then B:React(p.selected) end end)
    p.whisper = T.Button(detail, "Anflüstern", (inner - 8) / 2)
    p.whisper:SetPoint("LEFT", p.react, "RIGHT", 8, 0)
    p.whisper:SetScript("OnClick", function()
        local n = p.selected and ns.db.board.notes[p.selected]
        if not n then return end
        if ChatFrame_SendTell then ChatFrame_SendTell(n.author) elseif ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(n.author) end
    end)
    local third = (inner - 16) / 3
    p.done = T.Button(detail, "Erledigt", third)
    p.done:SetPoint("BOTTOMLEFT", 16, 12)
    p.done:SetScript("OnClick", function()
        local n = p.selected and ns.db.board.notes[p.selected]
        if n then B:SetState(n.id, n.state == "erledigt" and "offen" or "erledigt") end
    end)
    p.remove = T.Button(detail, "Abnehmen", third)
    p.remove:SetPoint("LEFT", p.done, "RIGHT", 8, 0)
    p.remove:SetScript("OnClick", function()
        -- Zweiter Klick bestätigt
        if p.removeArmed == p.selected and GetTime() - (p.removeAt or 0) < 4 then
            B:SetState(p.selected, "entfernt")
            p.removeArmed, p.selected = nil, nil
        else
            p.removeArmed, p.removeAt = p.selected, GetTime()
            C_Timer.After(4.1, function() if p:IsShown() then p:Refresh() end end)
        end
        p:Refresh()
    end)
    p.pin = T.Button(detail, "Anpinnen", third)
    p.pin:SetPoint("LEFT", p.remove, "RIGHT", 8, 0)
    p.pin:SetScript("OnClick", function()
        local n = p.selected and ns.db.board.notes[p.selected]
        if n then B:SetPinned(n.id, not n.pinned) end
    end)

    -- Mitte: Text, Rückmeldungen und Antworten (scrollbar)
    local sf = T.Scroll(detail)
    sf:SetPoint("TOPLEFT", p.dMeta, "BOTTOMLEFT", 0, -10)
    sf:SetPoint("BOTTOMRIGHT", -10, 132)

    -- Dauerhaft auf der Webseite: Offiziere schalten um, alle anderen sehen nur den Hinweis
    p.dKeep = T.Checkbox(detail, "Auf der Webseite dauerhaft behalten")
    p.dKeep:SetPoint("BOTTOMLEFT", 16, 104)
    p.dKeep.onChange = function(checked)
        if p.selected then B:SetKeep(p.selected, checked) end
    end
    p.dKeepHint = T.Text(detail, "muted")
    p.dKeepHint:SetPoint("BOTTOMLEFT", 16, 108)
    p.dKeepHint:SetText("Bleibt dauerhaft auf der Webseite.")
    p.dBody = T.Text(sf.content, "body")
    p.dBody:SetPoint("TOPLEFT")
    p.dBody:SetWidth(inner - 8)
    p.dBody:SetSpacing(3)
    p.dBody:SetJustifyV("TOP")
    -- Gegenstände im Text: Tooltip beim Drüberfahren, Klick zeigt ihn groß, Umschalt-Klick verlinkt ihn im Chat
    sf.content:SetHyperlinksEnabled(true)
    sf.content:SetScript("OnHyperlinkEnter", function(self, link)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    sf.content:SetScript("OnHyperlinkLeave", GameTooltip_Hide)
    sf.content:SetScript("OnHyperlinkClick", function(_, link, text, button)
        if IsModifiedClick("CHATLINK") then
            local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
            if insert then pcall(insert, text) end
        elseif SetItemRef then
            pcall(SetItemRef, link, text, button)
        end
    end)
    p.dNone = T.Text(detail, "muted", "CENTER")
    p.dNone:SetPoint("CENTER", 0, 20)
    p.dNone:SetWidth(inner)
    p.dNone:SetSpacing(3)
    p.dNone:SetText("Links einen Zettel anklicken – oder oben mit „Neuer Zettel“ selbst etwas anheften.")
    p.detailParts = { p.dTitle, p.dMeta, sf, reply, send, p.react, p.whisper, p.done, p.remove, p.pin, p.dKeep, p.dKeepHint }

    -- Rechts (statt Detail): neuer Zettel ---------------------------------------------------
    local form = StartCard(p, "Neuer Zettel", 0)
    form:SetPoint("TOPRIGHT")
    form:SetPoint("BOTTOMRIGHT")
    form:SetWidth(rightWidth)
    form:Hide()
    p.form = form
    p.newCat, p.newTo, p.newDays, p.newDay = "info", "all", 3, 1

    local catButtons = {}
    local catW = (inner - 16) / 3
    for i, c in ipairs(B.CATS) do
        local b = T.Button(form, c.label, catW)
        b:SetHeight(22)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        b:SetPoint("TOPLEFT", 16 + col * (catW + 8), -30 - row * 26)
        b:SetScript("OnClick", function()
            p.newCat = c.key
            p:Refresh()
        end)
        catButtons[c.key] = b
    end

    local toLabel = T.Text(form, "small")
    toLabel:SetPoint("TOPLEFT", 16, -96)
    toLabel:SetText("An")
    local toBtn = T.Button(form, "Alle", inner - 40)
    toBtn:SetPoint("LEFT", toLabel, "LEFT", 40, 0)
    local toMenu = T.Panel(form)
    toMenu:SetFrameStrata("DIALOG")
    toMenu:SetPoint("TOPLEFT", toBtn, "BOTTOMLEFT", 0, -2)
    toMenu:SetWidth(inner - 40)
    toMenu:EnableMouse(true)
    toMenu:Hide()
    toMenu.buttons = {}
    local function OpenToMenu()
        local entries = { { "Alle", "all" }, { "Offiziere", "off" } }
        local ranks, seenRank, classes, seenClass = {}, {}, {}, {}
        for _, e in ipairs(ns.Members.list) do
            if e.rank and e.rank ~= "" and not seenRank[e.rank] then
                seenRank[e.rank] = true
                table.insert(ranks, { name = e.rank, order = e.rankOrder or 99 })
            end
            if e.classFile and not seenClass[e.classFile] then
                seenClass[e.classFile] = true
                table.insert(classes, e.classFile)
            end
        end
        table.sort(ranks, function(a, b) return a.order < b.order end)
        for _, r in ipairs(ranks) do table.insert(entries, { "Rang " .. r.name, "rank:" .. r.name }) end
        table.sort(classes)
        for _, cf in ipairs(classes) do table.insert(entries, { B:ToLabel("class:" .. cf), "class:" .. cf }) end
        table.insert(entries, { "Eine Person …", "person" })
        -- Zwei Spalten, damit das Menü nicht aus dem Fenster ragt
        local colW = (inner - 40 - 18) / 2
        local rows = math.ceil(#entries / 2)
        for i, en in ipairs(entries) do
            local b = toMenu.buttons[i]
            if not b then
                b = T.Button(toMenu, "", colW)
                b:SetHeight(22)
                toMenu.buttons[i] = b
            end
            local col, row = math.floor((i - 1) / rows), (i - 1) % rows
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 6 + col * (colW + 6), -6 - row * 24)
            b:SetText(en[1])
            b:SetScript("OnClick", function()
                p.newTo = en[2]
                toMenu:Hide()
                p:Refresh()
                if en[2] == "person" then p.person:SetFocus() end
            end)
            b:Show()
        end
        for i = #entries + 1, #toMenu.buttons do toMenu.buttons[i]:Hide() end
        toMenu:SetHeight(10 + rows * 24)
        toMenu:Show()
    end
    toBtn:SetScript("OnClick", function()
        if toMenu:IsShown() then toMenu:Hide() else OpenToMenu() end
    end)
    form:HookScript("OnHide", function() toMenu:Hide() end)

    p.person = T.EditBox(form, inner - 40, "Name, z. B. Anna Sturmwind")
    p.person:SetPoint("TOPLEFT", toBtn, "BOTTOMLEFT", 0, -6)

    p.newTitle = T.EditBox(form, inner, "Überschrift (Pflicht)")
    p.newTitle:SetMaxLetters(B.TITLE_MAX)

    -- Beschreibung: mehrzeilig, mit Bildlauf und Zeichenzähler
    local TEXT_H = 104
    local textBox = T.Panel(form)
    textBox:SetBackdropColor(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], 0.9)
    textBox:SetSize(inner, TEXT_H)
    local textSf = T.Scroll(textBox)
    textSf:SetPoint("TOPLEFT", 8, -6)
    textSf:SetPoint("BOTTOMRIGHT", -6, 6)
    local newText = CreateFrame("EditBox", nil, textSf.content)
    newText:SetPoint("TOPLEFT")
    newText:SetPoint("RIGHT", textSf.content, "RIGHT")
    newText:SetHeight(TEXT_H - 12)
    newText:SetMultiLine(true)
    newText:SetAutoFocus(false)
    newText:SetMaxLetters(B.TEXT_MAX)
    newText:SetFontObject(T.fonts.body)
    newText:SetScript("OnEscapePressed", newText.ClearFocus)
    local textHint = T.Text(textBox, "muted")
    textHint:SetPoint("TOPLEFT", 8, -8)
    textHint:SetText("Beschreibung: was, wann, wo, wer … (Enter = neue Zeile)")
    local textCount = T.Text(form, "small")
    textCount:SetPoint("TOPRIGHT", textBox, "BOTTOMRIGHT", 0, -3)
    newText:SetScript("OnTextChanged", function(self)
        textSf.content:SetHeight(math.max(self:GetHeight(), 1))
        textSf.UpdateThumb()
        local len = strlenutf8 and strlenutf8(self:GetText()) or #self:GetText()
        textHint:SetShown(len == 0 and not self:HasFocus())
        textCount:SetText(T.Hex(len >= B.TEXT_MAX and "orange" or "dim", len .. " / " .. B.TEXT_MAX))
    end)
    newText:SetScript("OnEditFocusGained", function() textHint:Hide() end)
    newText:SetScript("OnEditFocusLost", function(self) textHint:SetShown(self:GetText() == "") end)
    newText:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local offset, view, cur = -y, textSf:GetHeight(), textSf:GetVerticalScroll()
        if offset < cur then
            textSf:SetVerticalScroll(offset)
        elseif offset + h > cur + view then
            textSf:SetVerticalScroll(math.min(textSf:GetVerticalScrollRange(), offset + h - view))
        end
        textSf.UpdateThumb()
    end)
    textSf:SetScript("OnMouseDown", function() newText:SetFocus() end)
    textBox:EnableMouse(true)
    textBox:SetScript("OnMouseDown", function() newText:SetFocus() end)
    p.newText, p.newTextBox = newText, textBox
    textCount:SetText(T.Hex("dim", "0 / " .. B.TEXT_MAX))
    local linkHint = T.Text(form, "small")
    linkHint:SetPoint("TOPLEFT", textBox, "BOTTOMLEFT", 0, -3)
    linkHint:SetText(T.Hex("dim", "Umschalt-Klick auf einen Gegenstand fügt ihn ein"))

    -- Umschalt-Klick auf einen Gegenstand (Tasche, Berufsfenster, Chat …): Link in die Beschreibung oder ins
    -- Antwortfeld setzen, wenn dort gerade der Cursor steht. Die Eingabezeile des Chats fasst das Addon nicht an.
    local lastLink, lastAt = nil, 0
    local function OnInsertLink(link)
        if type(link) ~= "string" or ns.IsSecret(link) or not link:find("|Hitem:", 1, true) then return end
        local box = (newText:IsVisible() and newText:HasFocus() and newText) or (reply:IsVisible() and reply:HasFocus() and reply)
        if not box then return end
        local now = GetTime()
        if link == lastLink and now - lastAt < 0.3 then return end -- beide Wege melden denselben Klick
        lastLink, lastAt = link, now
        box:Insert(link)
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsertLink) end
    if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", OnInsertLink) end

    -- Termin (nur bei Aktionen): Tag durchklicken, Uhrzeit eintippen
    p.dayBtn = T.Button(form, "", inner - 108)
    p.dayBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p.dayBtn:SetScript("OnClick", function(_, button)
        p.newDay = (p.newDay + (button == "RightButton" and -1 or 1)) % 14
        p:Refresh()
    end)
    p.dayBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Klick: nächster Tag  ·  Rechtsklick: zurück")
        GameTooltip:Show()
    end)
    p.dayBtn:SetScript("OnLeave", GameTooltip_Hide)
    p.timeBox = T.EditBox(form, 100, "21:00")
    p.timeBox:SetMaxLetters(5)
    p.timeBox:SetPoint("LEFT", p.dayBtn, "RIGHT", 8, 0)

    -- Laufzeit
    p.durButtons = {}
    local durW = (inner - 24) / 4
    for i, d in ipairs(B.DURATIONS) do
        local b = T.Button(form, d.label, durW)
        b:SetHeight(22)
        b:SetScript("OnClick", function()
            p.newDays = d.days
            p:Refresh()
        end)
        p.durButtons[i] = b
    end
    p.durLabel = T.Text(form, "small")
    p.durLabel:SetText("Hängt")

    p.pinBox = T.Checkbox(form, "Oben anpinnen")
    -- Offiziere: auf der Webseite dauerhaft behalten (im Spiel läuft der Zettel trotzdem ab)
    p.keepBox = T.Checkbox(form, "Bleibt auf der Webseite")
    p.formError = T.Text(form, "muted")
    p.formError:SetWidth(inner)
    p.formError:SetSpacing(3)

    local post = T.Button(form, "Anheften", inner - 108, "primary")
    post:SetPoint("BOTTOMLEFT", 16, 12)
    local cancel = T.Button(form, "Abbrechen", 100)
    cancel:SetPoint("LEFT", post, "RIGHT", 8, 0)
    cancel:SetScript("OnClick", function()
        p.mode = "detail"
        p:Refresh()
    end)

    local function TermTime()
        local h, m = strtrim(p.timeBox:GetText()):match("^(%d%d?)[:%.]?(%d%d)$")
        if not h then h, m = strtrim(p.timeBox:GetText()):match("^(%d%d?)$"), "00" end
        h, m = tonumber(h), tonumber(m)
        if not h or h > 23 or m > 59 then return nil end
        local t = date("*t", time() + p.newDay * 86400)
        t.hour, t.min, t.sec = h, m, 0
        return time(t)
    end

    post:SetScript("OnClick", function()
        p.newTitle:ClearFocus()
        p.newText:ClearFocus()
        local to = p.newTo
        if to == "person" then
            local e = ns.Members:Find(strtrim(p.person:GetText()))
            if not e then
                p.formError:SetText(T.Hex("red", "Diesen Namen gibt es in der Gilde nicht."))
                return
            end
            to = "p:" .. e.name
        end
        local when
        if B.CAT[p.newCat].date then
            when = TermTime()
            if not when then
                p.formError:SetText(T.Hex("red", "Bitte eine Uhrzeit wie 21:00 eingeben."))
                return
            end
        end
        local ok, err = B:Post({ cat = p.newCat, to = to, title = p.newTitle:GetText(), text = p.newText:GetText(),
            days = p.newDays, when = when, pinned = p.pinBox:GetChecked(), keep = p.keepBox:GetChecked() })
        if not ok then
            p.formError:SetText(T.Hex("red", err))
            return
        end
        p.newTitle:SetText("")
        p.newText:SetText("")
        p.person:SetText("")
        p.pinBox:SetChecked(false)
        p.keepBox:SetChecked(false)
        p.formError:SetText("")
        p.selected = err.id
        p.mode = "detail"
        p:Refresh()
    end)

    -- Formular je nach Art und Empfänger anordnen
    local function LayoutForm()
        local y = -96
        toLabel:SetPoint("TOPLEFT", 16, y - 6)
        toBtn:ClearAllPoints()
        toBtn:SetPoint("TOPLEFT", 56, y)
        y = y - 32
        p.person:SetShown(p.newTo == "person")
        if p.newTo == "person" then y = y - 32 end
        p.newTitle:SetPoint("TOPLEFT", 16, y)
        y = y - 32
        p.newTextBox:SetPoint("TOPLEFT", 16, y)
        y = y - (TEXT_H + 24)
        local isDate = B.CAT[p.newCat].date
        p.dayBtn:SetShown(isDate)
        p.timeBox:SetShown(isDate)
        for _, b in ipairs(p.durButtons) do b:SetShown(not isDate) end
        p.durLabel:ClearAllPoints()
        p.durLabel:SetPoint("TOPLEFT", 16, y)
        if isDate then
            p.durLabel:SetText("Termin")
            y = y - 18
            p.dayBtn:SetPoint("TOPLEFT", 16, y)
            y = y - 32
        else
            p.durLabel:SetText("Hängt")
            y = y - 18
            for i, b in ipairs(p.durButtons) do
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", 16 + (i - 1) * (durW + 8), y)
            end
            y = y - 30
        end
        local officer = B:AmOfficer()
        p.pinBox:SetShown(officer)
        p.keepBox:SetShown(officer)
        if officer then
            p.pinBox:SetPoint("TOPLEFT", 16, y - 4)
            p.keepBox:SetPoint("TOPLEFT", 16 + math.floor(inner * 0.42), y - 4)
            y = y - 28
        end
        p.formError:SetPoint("TOPLEFT", 16, y - 4)
    end

    function p:Refresh()
        local notes = B:List(p.filter)
        filterBtn:SetText(FilterLabel(p.filter))

        -- Was beim Öffnen neu war, bleibt markiert, solange der Reiter offen ist
        p.fresh = p.fresh or {}
        local unread = 0
        for _, n in ipairs(B:List()) do
            if B:IsUnread(n) then
                p.fresh[n.id] = true
                B:MarkSeen(n)
                unread = unread + 1
            end
        end
        local freshCount = 0
        for _, n in ipairs(notes) do if p.fresh[n.id] then freshCount = freshCount + 1 end end
        p.summary:SetText(#notes .. (#notes == 1 and " Zettel" or " Zettel")
            .. (freshCount > 0 and ("  ·  " .. T.Hex("goldBright", freshCount .. " neu")) or ""))

        if not p.selected or not ns.db.board.notes[p.selected] or not B:IsVisible(ns.db.board.notes[p.selected]) then
            p.selected = notes[1] and notes[1].id or nil
        end

        -- Ansicht: Karteikarten oder Liste
        local view = View()
        local asCards = view == "cards"
        cards:SetShown(asCards)
        list.panel:SetShown(not asCards)
        local c = T.colors
        for _, btn in ipairs({ p.viewCards, p.viewList }) do
            local on = btn.view == view
            btn:SetSelected(on)
            btn:SetText(on and T.Hex("goldBright", btn.view == "cards" and "Karteikarten" or "Liste") or (btn.view == "cards" and "Karteikarten" or "Liste"))
        end
        p.empty:SetParent(asCards and cards or list.panel)
        p.empty:ClearAllPoints()
        p.empty:SetPoint("CENTER", asCards and cards or list.panel, "CENTER")

        p.empty:SetShown(#notes == 0)
        p.empty:SetText(p.filter and "Hier hängt gerade nichts." or
            "Die Pinnwand ist noch leer.\n\nHefte mit „Neuer Zettel“ etwas an: eine Aktion mit Termin, ein Gesuch, ein Dankeschön – oder eine Nachricht an jemanden, der gerade offline ist.")
        if asCards then ShowCards(notes) end
        if not asCards then list:SetData(notes, function(row, n)
            local sel = n.id == p.selected
            local done = n.state == "erledigt"
            row.cols.mark:SetText(sel and T.Hex("goldBright", "»") or (p.fresh[n.id] and T.Hex("goldBright", "•") or ""))
            row.cols.cat:SetText(done and T.Hex("dim", (B.CAT[n.cat] or B.CAT.info).label) or CatText(n.cat))
            local title = (n.pinned and T.Hex("gold", "[Angepinnt] ") or "") .. (done and T.Hex("dim", n.title .. " (erledigt)") or n.title)
            row.cols.title:SetText(title)
            row.cols.from:SetText(ns.ShortName(n.author) or "")
            row.cols.to:SetText(n.to == "all" and T.Hex("muted", "Alle") or T.Hex("goldBright", B:ToLabel(n.to)))
            row.cols.when:SetText(n.when and T.Hex("goldBright", WhenLabel(n.when)) or T.Hex("muted", LeftLabel(n.expires)))
            local reacts, replies = #B:Reactions(n), #B:Replies(n)
            local echo = {}
            if reacts > 0 then table.insert(echo, reacts .. ((n.cat == "aktion") and " dabei" or " Rückm.")) end
            if replies > 0 then table.insert(echo, replies .. " Antw.") end
            row.cols.echo:SetText(T.Hex("muted", table.concat(echo, " · ")))
        end) end
        export:SetShown(B:AmOfficer())

        -- Rechts: Formular oder Detail
        local isNew = p.mode == "new"
        form:SetShown(isNew)
        detail:SetShown(not isNew)
        newBtn:SetText(isNew and "Zurück zur Pinnwand" or "Neuer Zettel")
        if isNew then
            for key, b in pairs(catButtons) do
                b:SetText(key == p.newCat and T.Hex("goldBright", "» " .. B.CAT[key].label) or B.CAT[key].label)
            end
            toBtn:SetText(p.newTo == "person" and "Eine Person …" or B:ToLabel(p.newTo))
            local t = date("*t", time() + p.newDay * 86400)
            p.dayBtn:SetText(DayLabel(time(t)))
            for i, b in ipairs(p.durButtons) do
                local d = B.DURATIONS[i]
                b:SetText(d.days == p.newDays and T.Hex("goldBright", d.label) or d.label)
            end
            LayoutForm()
            return
        end

        local n = p.selected and ns.db.board.notes[p.selected]
        for _, part in ipairs(p.detailParts) do part:SetShown(n ~= nil) end
        p.dNone:SetShown(n == nil)
        detail.kicker:SetText(n and ((B.CAT[n.cat] or B.CAT.info).label:upper() .. (n.pinned and "  ·  ANGEPINNT" or "")) or "ZETTEL")
        if not n then return end
        p.dTitle:SetText(n.title)
        local meta = { "von " .. T.Hex("cream", ns.ShortName(n.author) or "?") .. "  ·  an " .. T.Hex("cream", B:ToLabel(n.to))
            .. "  ·  " .. date("%d.%m. %H:%M", n.created) }
        if n.when then table.insert(meta, "Termin: " .. T.Hex("goldBright", WhenLabel(n.when) .. " Uhr")) end
        table.insert(meta, (n.state == "erledigt" and (T.Hex("green", "Erledigt") .. "  ·  ") or "") .. "hängt " .. LeftLabel(n.expires))
        p.dMeta:SetText(table.concat(meta, "\n"))

        local body = {}
        if n.text ~= "" then table.insert(body, B.Markup(n.text)) end
        local reacts = B:Reactions(n)
        if #reacts > 0 then
            local names = {}
            for _, r in ipairs(reacts) do table.insert(names, ns.ShortName(r.name) or "?") end
            table.insert(body, T.Hex("green", ((n.cat == "aktion") and "Dabei" or B.CAT[n.cat].react) .. " (" .. #reacts .. "):")
                .. " " .. table.concat(names, ", "))
        end
        local replies = B:Replies(n)
        if #replies > 0 then
            table.insert(body, T.Hex("gold", "ANTWORTEN"))
            for _, a in ipairs(replies) do
                table.insert(body, T.Hex("goldBright", ns.ShortName(a.author) or "?") .. T.Hex("dim", "  " .. date("%d.%m. %H:%M", a.time))
                    .. "\n" .. B.Markup(a.text))
            end
        end
        if #body == 0 then table.insert(body, T.Hex("muted", "Kein weiterer Text.")) end
        p.dBody:SetText(table.concat(body, "\n\n"))
        sf.content:SetHeight(math.max(1, p.dBody:GetStringHeight() + 6))
        sf.UpdateThumb()

        local cat = B.CAT[n.cat] or B.CAT.info
        local reacted = B:HasReacted(n)
        p.react:SetText(reacted and ("Nicht mehr: " .. cat.react) or cat.react)
        p.react:SetEnabled(n.state ~= "erledigt" or reacted)
        p.whisper:SetEnabled(not B:IsMine(n.author))
        local manage = B:CanManage(n)
        p.done:SetEnabled(manage)
        p.done:SetText(n.state == "erledigt" and "Wieder offen" or "Erledigt")
        p.remove:SetEnabled(manage)
        local armed = p.removeArmed == n.id and GetTime() - (p.removeAt or 0) < 4
        p.remove:SetText(armed and T.Hex("red", "Wirklich?") or "Abnehmen")
        local officer = B:AmOfficer()
        p.pin:SetEnabled(officer)
        p.pin:SetText(n.pinned and "Lösen" or "Anpinnen")
        -- Webseite: nur Zettel an alle landen dort
        local web = n.to == "all"
        p.dKeep:SetShown(officer and web)
        p.dKeep:SetChecked(n.keep and true or false)
        p.dKeepHint:SetShown(not officer and web and n.keep and true or false)
    end

    p:HookScript("OnHide", function() p.fresh = nil end)
    return p
end

-- Reiter: Berufe ---------------------------------------------------------------

function UI:CreateProfessionsPanel()
    local p = self:NewPanel()
    local P, M = ns.Professions, ns.Members
    local rightWidth = 330
    local leftWidth = CONTENT_W - rightWidth - 12

    local FILTER_W, SLOT_W, VIEW_W = 180, 140, 136
    local search = T.EditBox(p, leftWidth - FILTER_W - SLOT_W - VIEW_W - 24, "Rezept oder Gegenstand suchen …")
    T.AddClearButton(search)
    search:SetPoint("TOPLEFT", 0, 0)
    search:HookScript("OnTextChanged", function(_, userInput)
        if userInput then p.detailRecipe = nil end
        p:Refresh()
    end)

    -- Filter nach Beruf: zeigt nur Charaktere (bzw. Rezepte) mit diesem Beruf
    p.profFilter, p.specFilter = nil, nil -- specFilter: Schlüssel aus P.SPECS (Drachen, Elementar …)
    local function Matches(pr)
        if p.profFilter and pr.name ~= p.profFilter then return false end
        if not p.specFilter then return true end
        local spec = P:Spec(pr)
        return spec ~= nil and spec.key == p.specFilter
    end
    local filterBtn = T.Button(p, "Alle Berufe", FILTER_W)
    filterBtn:SetPoint("LEFT", search, "RIGHT", 8, 0)
    local menu = T.Panel(p)
    menu:SetFrameStrata("DIALOG")
    menu:SetPoint("TOPLEFT", filterBtn, "BOTTOMLEFT", 0, -2)
    menu:SetWidth(FILTER_W)
    menu:EnableMouse(true)
    menu:Hide()
    menu.buttons = {}
    p.filterBtn, p.filterMenu = filterBtn, menu -- für die Tests
    local function KnownProfessions()
        local count, specs = {}, {} -- specs: Beruf -> Schlüssel der Spezialisierung -> Anzahl
        for key, c in pairs(ns.db.professions) do
            if #M.list == 0 or M.byKey[key] then
                for _, pr in ipairs(c.profs) do
                    if pr.name then
                        count[pr.name] = (count[pr.name] or 0) + 1
                        local spec = P:Spec(pr)
                        if spec then
                            specs[pr.name] = specs[pr.name] or {}
                            specs[pr.name][spec.key] = (specs[pr.name][spec.key] or 0) + 1
                        end
                    end
                end
            end
        end
        local names = {}
        for n in pairs(count) do table.insert(names, n) end
        table.sort(names)
        return names, count, specs
    end
    local function OpenMenu()
        local names, count, specs = KnownProfessions()
        local entries = { { label = "Alle Berufe" } }
        for _, n in ipairs(names) do
            table.insert(entries, { label = n .. "  (" .. count[n] .. ")", value = n })
            -- Darunter die Spezialisierungen, die es in der Gilde gibt
            for _, spec in ipairs(P.SPECS) do
                local c = specs[n] and specs[n][spec.key]
                if c then table.insert(entries, { label = "» " .. spec.short .. "  (" .. c .. ")", value = n, spec = spec.key }) end
            end
        end
        table.insert(entries, { label = (p.onlySpecial and "Alle Rezepte zeigen" or "Nur Sonderrezepte"), special = true })
        -- Was beim Aufheben gebunden wird, kann der Hersteller nicht weitergeben: von Haus aus ausgeblendet
        table.insert(entries, { label = ns.db.settings.profShowBound and "Gebundenes ausblenden" or "Auch Gebundenes zeigen", bound = true })
        for i, e in ipairs(entries) do
            local b = menu.buttons[i]
            if not b then
                b = T.Button(menu, "", FILTER_W - 12)
                b:SetHeight(22)
                b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
                menu.buttons[i] = b
            end
            b:SetText(e.special and (P.SPECIAL_ICON .. e.label) or ((not e.bound and e.value == p.profFilter and e.spec == p.specFilter) and T.Hex("goldBright", e.label) or e.label))
            b:SetScript("OnClick", function()
                if e.bound then
                    ns.db.settings.profShowBound = not ns.db.settings.profShowBound or nil
                    menu:Hide()
                    p:Refresh()
                    return
                end
                if e.special then
                    -- Sonderrezepte gibt es nur in Rezeptlisten: dafür in die Ansicht „Nach Rezepten“ wechseln
                    p.onlySpecial = not p.onlySpecial
                    if p.onlySpecial and not p.detail then p.byRecipe = true end
                    menu:Hide()
                    p:Refresh()
                    return
                end
                p.profFilter, p.specFilter = e.value, e.spec
                p.detail, p.detailRecipe = nil, nil -- zurück zur Übersicht mit allen, die diesen Beruf haben
                -- Mit gewähltem Platz gleich die passenden Rezepte dieses Berufs zeigen
                if p.slotFilter then p.byRecipe = true end
                menu:Hide()
                p:Refresh()
            end)
            b:Show()
        end
        for i = #entries + 1, #menu.buttons do menu.buttons[i]:Hide() end
        menu:SetHeight(10 + #entries * 24)
        menu:Show()
    end
    -- Filter nach Rüstungsplatz: was gibt es für den Kopf, die Brust, als Waffe …? (gilt für Rezeptlisten)
    p.slotFilter, p.sortSlot = nil, false
    local slotBtn = T.Button(p, "Alle Plätze", SLOT_W)
    slotBtn:SetPoint("LEFT", filterBtn, "RIGHT", 8, 0)
    local slotMenu = T.Panel(p)
    slotMenu:SetFrameStrata("DIALOG")
    slotMenu:SetPoint("TOPLEFT", slotBtn, "BOTTOMLEFT", 0, -2)
    slotMenu:SetWidth(SLOT_W + 24)
    slotMenu:EnableMouse(true)
    slotMenu:Hide()
    slotMenu.buttons = {}
    -- Wie viele Rezepte gibt es je Platz (im gewählten Beruf)?
    local function SlotCounts()
        local count, seen = {}, {}
        for key, c in pairs(ns.db.professions) do
            if #M.list == 0 or M.byKey[key] then
                for _, pr in ipairs(c.profs) do
                    if Matches(pr) then
                        for _, id in ipairs(pr.recipes or {}) do
                            if not seen[id] then
                                seen[id] = true
                                if ns.db.settings.profShowBound or P:RecipeBound(id) ~= true then
                                    local slot = P:RecipeSlot(id)
                                    local key = slot and slot.key or "none" -- none: nichts zum Anlegen (Rüstungssets, Tränke …)
                                    count[key] = (count[key] or 0) + 1
                                end
                            end
                        end
                    end
                end
            end
        end
        return count
    end
    local function OpenSlotMenu()
        local count = SlotCounts()
        local entries = { { label = "Alle Plätze" } }
        for _, slot in ipairs(P.SLOTS) do
            if count[slot.key] or slot.key == p.slotFilter then
                table.insert(entries, { label = slot.label .. "  (" .. (count[slot.key] or 0) .. ")", value = slot.key })
            end
        end
        if count.none or p.slotFilter == "none" then
            table.insert(entries, { label = "Verschiedenes  (" .. (count.none or 0) .. ")", value = "none" })
        end
        table.insert(entries, { label = p.sortSlot and T.Hex("goldBright", "Nach Platz sortiert") or "Nach Platz sortieren", sort = true })
        for i, e in ipairs(entries) do
            local b = slotMenu.buttons[i]
            if not b then
                b = T.Button(slotMenu, "", SLOT_W + 12)
                b:SetHeight(22)
                b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
                slotMenu.buttons[i] = b
            end
            b:SetText((not e.sort and e.value == p.slotFilter) and T.Hex("goldBright", e.label) or e.label)
            b:SetScript("OnClick", function()
                if e.sort then
                    p.sortSlot = not p.sortSlot
                else
                    p.slotFilter = e.value
                    p.detailRecipe = nil
                end
                -- Plätze gibt es nur in Rezeptlisten: dafür in die Ansicht „Nach Rezepten“ wechseln
                if (p.slotFilter or p.sortSlot) and not p.detail then p.byRecipe = true end
                slotMenu:Hide()
                p:Refresh()
            end)
            b:Show()
        end
        for i = #entries + 1, #slotMenu.buttons do slotMenu.buttons[i]:Hide() end
        slotMenu:SetHeight(10 + #entries * 24)
        slotMenu:Show()
    end

    filterBtn:SetScript("OnClick", function()
        slotMenu:Hide()
        if menu:IsShown() then menu:Hide() else OpenMenu() end
    end)
    slotBtn:SetScript("OnClick", function()
        menu:Hide()
        if slotMenu:IsShown() then slotMenu:Hide() else OpenSlotMenu() end
    end)
    slotBtn:SetScript("OnEnter", function(self)
        if slotMenu:IsShown() then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Nach Rüstungsplatz")
        GameTooltip:AddLine("Zeigt nur Rezepte für einen Platz – zum Beispiel alles für den Kopf. Zusammen mit dem Beruf: "
            .. "„Lederverarbeitung“ und „Kopf“. Auf Wunsch wird die Liste auch nach Platz sortiert.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    slotBtn:SetScript("OnLeave", GameTooltip_Hide)

    -- Ansicht umschalten: nach Personen (wer hat welche Berufe) oder nach Rezepten (wer kann was)
    p.byRecipe = false
    local viewBtn = T.Button(p, "Nach Rezepten", VIEW_W)
    viewBtn:SetPoint("LEFT", slotBtn, "RIGHT", 8, 0)
    viewBtn:SetScript("OnClick", function()
        p.byRecipe = not p.byRecipe
        p.detail, p.detailRecipe = nil, nil
        menu:Hide()
        slotMenu:Hide()
        p:Refresh()
    end)
    p:HookScript("OnHide", function() menu:Hide() slotMenu:Hide() end)

    local function Online(key)
        local m = M.byKey[key]
        local main = m and (m.main or m)
        if m and m.online then return T.Hex("green", "online") end
        if main and main.onlineAs then return T.Hex("green", "als " .. main.onlineAs.display) end
        return ""
    end

    -- Tooltip zu einem Rezept: hergestellter Gegenstand wie im Spiel, sonst der Zauber; dazu Materialien
    local function RecipeTooltip(owner, id, crafters, hint)
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        local sch = P:Schematic(id)
        if sch and sch.item and GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(sch.item)
        elseif GameTooltip.SetSpellByID then
            GameTooltip:SetSpellByID(id)
        else
            GameTooltip:AddLine(P:RecipeName(id) or ("Rezept " .. id))
        end
        if sch and #sch.reagents > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Materialien", 0.84, 0.69, 0.35)
            for _, r in ipairs(sch.reagents) do
                GameTooltip:AddLine(r[2] .. "× " .. (P:ItemName(r[1]) or ("Gegenstand " .. r[1])), 1, 1, 1)
            end
        end
        local special = P:SpecialItem(id)
        if special then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(P.SPECIAL_ICON .. "Sonderrezept", 0.95, 0.86, 0.6)
            local recipeName = P:ItemName(special)
            GameTooltip:AddLine("Nicht beim Lehrer – man lernt es über "
                .. (recipeName and ("„" .. recipeName .. "“") or "einen Rezept-Gegenstand")
                .. " von einem Händler, als Beute oder aus einer Quest.", 1, 1, 1, true)
        end
        if crafters and #crafters > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Hergestellt von", 0.84, 0.69, 0.35)
            GameTooltip:AddLine(crafters, 1, 1, 1, true)
        end
        if hint then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(hint, 0.84, 0.69, 0.35)
        end
        GameTooltip:Show()
    end

    -- Suchergebnisse: wer kann das herstellen?
    local hitList = CreateList(p, {
        { key = "recipe", label = "Rezept", x = 4, w = 300 },
        { key = "char", label = "Wer kann es?", x = 306, w = 160 },
        { key = "prof", label = "Beruf", x = 468, w = 130 },
        { key = "status", label = "Status", x = 600 },
    })
    hitList.panel:SetPoint("TOPLEFT", 0, -36)
    hitList.panel:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 30)
    hitList.onEnter = function(row, h)
        RecipeTooltip(row, h.id, nil, "Klick: Auftrag an " .. ns.ShortName(h.char) .. "  ·  Rechtsklick: anflüstern")
    end
    hitList.onClick = function(_, h, button)
        if button == "RightButton" then
            Whisper(h.char)
        elseif ns.db.professions[h.key] and ns.db.professions[h.key].mine then
            ns.Print("Das ist dein eigener Charakter.")
        else
            UI:TextDialog("Auftrag an " .. ns.ShortName(h.char),
                "Rezept: " .. h.recipe .. "\nSchreib eine kurze Notiz dazu, z. B. „Mats habe ich“ oder „eilt nicht“ – oder lass das Feld leer.",
                "", function(note)
                    ns.Orders:Send(h.char, h.id, ((note or ""):gsub("[\r\n]+", " ")))
                end, "Auftrag schicken")
        end
    end

    -- Ohne Suche: Übersicht, wer welche Berufe hat
    local allList = CreateList(p, {
        { key = "char", label = "Charakter", x = 4, w = 160 },
        { key = "profs", label = "Berufe", x = 166, w = 452 },
        { key = "status", label = "Status", x = 620 },
    })
    allList.panel:SetPoint("TOPLEFT", 0, -36)
    allList.panel:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 30)
    allList.onEnter = function(row, c)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.ShortName(c.name))
        for _, pr in ipairs(c.profs) do
            GameTooltip:AddLine(P:NameWithSpec(pr) .. " " .. (pr.level or "?") .. "/" .. (pr.max or "?") .. "  ·  " .. #(pr.recipes or {}) .. " Rezepte", 1, 1, 1)
        end
        if c.time then GameTooltip:AddLine("Stand " .. date("%d.%m. %H:%M", c.time) .. (c.from and (" von " .. c.from) or ""), 0.6, 0.6, 0.6) end
        GameTooltip:AddLine("Klick: Rezepte anzeigen  ·  Rechtsklick: anflüstern", 0.84, 0.69, 0.35)
        GameTooltip:Show()
    end
    allList.onClick = function(_, c, button)
        if button == "RightButton" then
            Whisper(c.name)
        else
            p.detail = c.key
            p:Refresh()
        end
    end

    -- Nach Rezepten: jedes Rezept einmal, daneben alle, die es herstellen können
    local recipeList = CreateList(p, {
        { key = "recipe", label = "Rezept", x = 4, w = 236 },
        { key = "slot", label = "Platz", x = 242, w = 150 },
        { key = "who", label = "Wer kann es?", x = 394, w = 222 },
        { key = "prof", label = "Beruf", x = 620 },
    })
    recipeList.panel:SetPoint("TOPLEFT", 0, -36)
    recipeList.panel:SetPoint("BOTTOMRIGHT", -(rightWidth + 12), 30)
    recipeList.onEnter = function(row, r)
        RecipeTooltip(row, r.id, r.whoText, "Klick: alle Hersteller mit Auftrag  ·  Rechtsklick: " .. (r.firstOnline and (ns.ShortName(r.firstOnline) .. " anflüstern") or "anflüstern"))
    end
    recipeList.onClick = function(_, r, button)
        if button == "RightButton" then
            Whisper(r.firstOnline or r.crafters[1].name)
        else
            p.detailRecipe = r.id
            p:Refresh()
        end
    end

    -- Unten: zurück zur Übersicht (nur in der Rezeptliste eines Charakters) und Zusammenfassung
    local back = T.Button(p, "« Alle Berufe", 120)
    back:SetPoint("BOTTOMLEFT", 0, 0)
    back:SetScript("OnClick", function()
        p.detail, p.detailRecipe = nil, nil
        p:Refresh()
    end)
    p.summary = T.Text(p, "muted")

    -- Rechts: eigene Berufe und Erklärung
    local mine = StartCard(p, "Meine Berufe", 214)
    mine:SetPoint("TOPRIGHT")
    mine:SetWidth(rightWidth)
    p.mine = T.Text(mine, "small")
    p.mine:SetPoint("TOPLEFT", mine.kicker, "BOTTOMLEFT", 0, -6)
    p.mine:SetWidth(rightWidth - 32)
    p.mine:SetSpacing(3)
    local export = T.Button(mine, "Für die Webseite exportieren", rightWidth - 32)
    export:SetPoint("BOTTOMLEFT", 16, 12)
    local ask = T.Button(mine, "Berufe der Gilde neu anfragen", rightWidth - 32)
    ask:SetPoint("BOTTOMLEFT", export, "TOPLEFT", 0, 8)
    ask:SetScript("OnClick", function() P:RequestAll() end)

    -- Export: Addons dürfen nicht in die Zwischenablage schreiben, also markiert
    -- ins Feld legen – Strg+C bzw. Cmd+C, dann auf der Webseite einfügen
    local box = T.Panel(p)
    box:SetFrameStrata("DIALOG")
    box:SetSize(560, 168)
    box:SetPoint("CENTER", p, "CENTER", 0, 40)
    box:EnableMouse(true)
    box:Hide()
    box.kicker = T.Text(box, "kicker")
    box.kicker:SetPoint("TOPLEFT", 16, -14)
    box.kicker:SetText("EXPORT FÜR DIE WEBSEITE")
    box.info = T.Text(box, "small")
    box.info:SetPoint("TOPLEFT", box.kicker, "BOTTOMLEFT", 0, -8)
    box.info:SetWidth(528)
    box.info:SetSpacing(3)
    box.edit = T.EditBox(box, 528)
    box.edit:SetPoint("TOPLEFT", 16, -88)
    box.edit:SetMaxLetters(0)
    box.edit:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box.edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    box.edit:HookScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(box.value or "")
            self:HighlightText()
        end
    end)
    local close = T.Button(box, "Schließen", 120)
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetScript("OnClick", function() box:Hide() end)
    p:HookScript("OnHide", function() box:Hide() end)
    export:SetScript("OnClick", function()
        if export.busy then return end
        local only
        if #M.list > 0 then only = M.byKey end
        export.busy = true
        export:SetText("Gegenstände werden geladen …")
        P:PrepareExport(only, function(ready, total)
            export:SetText("Gegenstände werden geladen … " .. ready .. "/" .. total)
        end, function(text, count)
            export.busy = false
            export:SetText("Für die Webseite exportieren")
            box.value = text
            box.info:SetText(count .. (count == 1 and " Beruf" or " Berufe") .. " von Gildenmitgliedern, mit Werten und Materialien. "
                .. "Text kopieren (Strg+C bzw. Cmd+C) und auf " .. T.Hex("goldBright", "gilde-elternabend.de/berufe.php")
                .. " unter „Aus dem Addon importieren“ einfügen.")
            box.edit:SetText(text)
            box.edit:SetCursorPosition(0)
            box:Show()
            box.edit:SetFocus()
            box.edit:HighlightText()
        end)
    end)

    -- Aufträge: an mich (mit Knöpfen) und von mir
    local orders = StartCard(p, "Aufträge", 0)
    orders:SetPoint("TOPRIGHT", mine, "BOTTOMRIGHT", 0, -10)
    orders:SetPoint("BOTTOMRIGHT")
    orders:SetWidth(rightWidth)
    p.ordersHint = T.Text(orders, "muted")
    p.ordersHint:SetPoint("TOPLEFT", orders.kicker, "BOTTOMLEFT", 0, -6)
    p.ordersHint:SetWidth(rightWidth - 32)
    p.ordersHint:SetSpacing(3)
    p.ordersHint:SetText("Klick auf ein Rezept schickt dem Hersteller einen Auftrag, Rechtsklick öffnet ein Flüsterfenster.\n\n" ..
        "Damit deine Rezepte in der Liste stehen, öffne einmal dein Berufsfenster. Du siehst nur Rezepte von Mitgliedern mit Addon.")
    p.orderRows = {}
    local ORDER_H = 44
    local function OrderRow(i)
        local row = CreateFrame("Frame", nil, orders)
        row:SetPoint("TOPLEFT", 16, -28 - (i - 1) * ORDER_H)
        row:SetPoint("TOPRIGHT", -16, -28 - (i - 1) * ORDER_H)
        row:SetHeight(ORDER_H)
        row.text = T.Text(row, "small")
        row.text:SetPoint("TOPLEFT", 0, -4)
        row.text:SetPoint("RIGHT")
        row.text:SetWordWrap(false)
        row.state = T.Text(row, "muted")
        row.state:SetPoint("TOPLEFT", 0, -22)
        row.state:SetPoint("RIGHT", -150, 0)
        row.state:SetWordWrap(false)
        row.b2 = T.Button(row, "", 72)
        row.b2:SetHeight(20)
        row.b2:SetPoint("TOPRIGHT", 0, -19)
        row.b1 = T.Button(row, "", 72)
        row.b1:SetHeight(20)
        row.b1:SetPoint("RIGHT", row.b2, "LEFT", -6, 0)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            local o = self.order
            if not o then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(o.recipeId) else GameTooltip:AddLine(o.recipe or "") end
            if o.note ~= "" then GameTooltip:AddLine("„" .. o.note .. "“", 1, 1, 1, true) end
            GameTooltip:AddLine(date("%d.%m. %H:%M", o.time), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        local line = row:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], 0.15)
        p.orderRows[i] = row
        return row
    end
    local function SetButton(b, label, fn)
        b:SetShown(label ~= nil)
        if label then
            b:SetText(label)
            b:SetScript("OnClick", fn)
        end
    end
    function p:RefreshOrders()
        local O = ns.Orders
        local rows = {}
        for _, o in ipairs(O:Incoming()) do table.insert(rows, { o = o, inc = true }) end
        for _, o in ipairs(O:Outgoing()) do table.insert(rows, { o = o }) end
        local maxRows = 5
        p.ordersHint:SetShown(#rows == 0)
        for i = 1, math.max(#rows, #p.orderRows) do
            local r = rows[i]
            local row = p.orderRows[i] or (r and i <= maxRows and OrderRow(i))
            if row then
                row:SetShown(r ~= nil and i <= maxRows)
                if r and i <= maxRows then
                    local o = r.o
                    row.order = o
                    local st = O.STATES[o.state] or { o.state, "muted" }
                    local recipe = T.Hex("goldBright", o.recipe or ("Rezept " .. o.recipeId))
                    if r.inc then
                        row.text:SetText(ns.ShortName(o.from) .. " » " .. recipe)
                        row.state:SetText("an dich  ·  " .. T.Hex(st[2], st[1]))
                        if o.state == "neu" then
                            SetButton(row.b1, "Annehmen", function() O:SetState(o.id, "angenommen") end)
                            SetButton(row.b2, "Ablehnen", function() O:SetState(o.id, "abgelehnt") end)
                        elseif o.state == "angenommen" then
                            SetButton(row.b1, "Flüstern", function() Whisper(o.from) end)
                            SetButton(row.b2, "Fertig", function() O:SetState(o.id, "fertig") end)
                        else
                            SetButton(row.b1, nil)
                            SetButton(row.b2, "Weg", function() O:Remove(o.id) end)
                        end
                    else
                        row.text:SetText("Du » " .. ns.ShortName(o.crafter) .. ": " .. recipe)
                        row.state:SetText(T.Hex(st[2], st[1]))
                        local done = o.state == "fertig" or o.state == "abgelehnt"
                        SetButton(row.b1, (o.state == "fertig" or o.state == "angenommen") and "Flüstern" or nil,
                            function() Whisper(o.crafter) end)
                        SetButton(row.b2, done and "Weg" or "Zurück", function() O:Cancel(o.id) end)
                    end
                end
            end
        end
        orders.kicker:SetText(#rows > maxRows and ("AUFTRÄGE  ·  " .. #rows .. " INSGESAMT, " .. maxRows .. " GEZEIGT") or "AUFTRÄGE")
    end

    function p:Refresh()
        -- Eigene Berufe (alle Charaktere dieses Accounts)
        local lines = {}
        for _, c in pairs(ns.db.professions) do
            if c.mine then
                local profs = {}
                for _, pr in ipairs(c.profs) do table.insert(profs, P:NameWithSpec(pr)) end
                table.insert(lines, T.Hex("goldBright", ns.ShortName(c.name)) .. ": " .. table.concat(profs, ", "))
            end
        end
        table.sort(lines)
        p.mine:SetText(#lines > 0 and table.concat(lines, "\n")
            or T.Hex("orange", "Noch keine Berufe erfasst – öffne einmal dein Berufsfenster."))

        local chars, recipes = P:Count()
        local summary = chars .. " Charaktere  ·  " .. recipes .. " Rezepte bekannt"
        for _, t in ipairs({ "PROF2", "PROF" }) do
            for _, e in ipairs(ns.Comm:Progress(t)) do
                summary = summary .. "  ·  " .. T.Hex("goldBright", string.format("empfange %s: %d von %d",
                    ns.ShortName(e.sender), e.got, e.total))
            end
        end
        p.summary:SetText(summary)
        p:RefreshOrders()

        local filter = p.profFilter
        local filterLabel = filter
        for _, spec in ipairs(P.SPECS) do
            if spec.key == p.specFilter then filterLabel = spec.label end
        end
        filterBtn:SetText((p.onlySpecial and P.SPECIAL_ICON or "") .. (filter and T.Hex("goldBright", filterLabel) or "Alle Berufe"))
        local slotFilter = p.slotFilter
        local slotLabel = slotFilter == "none" and "Verschiedenes"
            or slotFilter and P.SLOT_BY_KEY[slotFilter] and P.SLOT_BY_KEY[slotFilter].label or nil
        local showBound = ns.db.settings.profShowBound
        slotBtn:SetText(slotLabel and T.Hex("goldBright", slotLabel) or (p.sortSlot and "Nach Platz sortiert" or "Alle Plätze"))
        local function SlotOrder(id)
            local slot = P:RecipeSlot(id)
            return slot and slot.order or 99
        end
        local function Shown(id)
            if p.onlySpecial and P:SpecialItem(id) == nil then return false end
            -- Beim Aufheben Gebundenes kann niemand weitergeben (solange die Daten laden, bleibt es stehen)
            if not showBound and P:RecipeBound(id) == true then return false end
            if slotFilter then
                local slot = P:RecipeSlot(id)
                if slotFilter == "none" then return slot == nil end -- Verschiedenes: alles ohne Platz
                return slot ~= nil and slot.key == slotFilter
            end
            return true
        end
        local slotNote = (slotLabel and ("  ·  Platz: " .. T.Hex("goldBright", slotLabel)) or "")
            .. (showBound and "" or "  ·  ohne Gebundenes")

        viewBtn:SetText(p.byRecipe and T.Hex("goldBright", "Nach Rezepten") or "Nach Personen")
        local text = strtrim(search:GetText() or "")
        local searching = text ~= ""
        local detail = not p.byRecipe and not searching and p.detail and ns.db.professions[p.detail] or nil
        if not detail then p.detail = nil end
        local recipeDetail = p.byRecipe and p.detailRecipe or nil
        local recipeView = p.byRecipe and not recipeDetail
        hitList.panel:SetShown(not recipeView and (searching or detail ~= nil or recipeDetail ~= nil))
        allList.panel:SetShown(not p.byRecipe and not searching and not detail)
        recipeList.panel:SetShown(recipeView)
        back:SetText(recipeDetail and "« Alle Rezepte" or "« Alle Berufe")
        back:SetShown((detail or recipeDetail) and true or false)
        p.summary:ClearAllPoints()
        if detail or recipeDetail then p.summary:SetPoint("LEFT", back, "RIGHT", 12, 0) else p.summary:SetPoint("BOTTOMLEFT", 2, 8) end

        local function Colored(id, name)
            local hex = P:RecipeColor(id)
            return (P:SpecialItem(id) and P.SPECIAL_ICON or "") .. (hex and (hex .. name .. "|r") or T.Hex("goldBright", name))
        end
        local function IsOnline(key)
            local m = M.byKey[key]
            local main = m and (m.main or m)
            return (m and m.online) or (main and main.onlineAs) and true or false
        end

        if recipeView then
            -- Alle Rezepte der Gilde (gefiltert nach Beruf und Suchtext), je Rezept alle Hersteller
            local byId, rows = {}, {}
            local needle = ns.Lower(text)
            for key, c in pairs(ns.db.professions) do
                if #M.list == 0 or M.byKey[key] then
                    for _, pr in ipairs(c.profs) do
                        if Matches(pr) then
                            for _, id in ipairs(pr.recipes or {}) do
                                local name = P:RecipeName(id)
                                if name and Shown(id) and (needle == "" or ns.Lower(name):find(needle, 1, true)) then
                                    local r = byId[id]
                                    if not r then
                                        r = { id = id, recipe = name, prof = pr.name, crafters = {} }
                                        byId[id] = r
                                        table.insert(rows, r)
                                    end
                                    table.insert(r.crafters, { name = c.name, key = key, online = IsOnline(key) })
                                end
                            end
                        end
                    end
                end
            end
            for _, r in ipairs(rows) do
                table.sort(r.crafters, function(a, b)
                    if a.online ~= b.online then return a.online end
                    return a.name < b.name
                end)
                local parts = {}
                for _, cr in ipairs(r.crafters) do
                    if cr.online and not r.firstOnline then r.firstOnline = cr.name end
                    table.insert(parts, cr.online and T.Hex("green", ns.ShortName(cr.name)) or ns.ShortName(cr.name))
                end
                r.who = table.concat(parts, ", ")
                r.whoText = r.who
            end
            if p.sortSlot then for _, r in ipairs(rows) do r.slotOrder = SlotOrder(r.id) end end
            table.sort(rows, function(a, b)
                if a.prof ~= b.prof then return a.prof < b.prof end
                if p.sortSlot and a.slotOrder ~= b.slotOrder then return a.slotOrder < b.slotOrder end
                return a.recipe < b.recipe
            end)
            recipeList:SetData(rows, function(row, r)
                local slot, kind = P:RecipeSlot(r.id)
                row.cols.recipe:SetText(Colored(r.id, r.recipe))
                row.cols.slot:SetText(slot and (slot.label .. (kind and T.Hex("muted", " · " .. kind) or "")) or "")
                row.cols.who:SetText(r.who)
                row.cols.prof:SetText(T.Hex("muted", r.prof))
            end)
            p.summary:SetText(#rows == 0 and T.Hex("orange", "Kein passendes Rezept gefunden.")
                or (#rows .. (#rows == 1 and " Rezept" or " Rezepte") .. (p.onlySpecial and " (nur Sonderrezepte)" or "")
                    .. (filter and (" in " .. T.Hex("goldBright", filterLabel)) or "") .. slotNote
                    .. "  ·  " .. T.Hex("green", "grün") .. " = online  ·  " .. P.SPECIAL_ICON .. "= Sonderrezept"))
        elseif recipeDetail then
            -- Alle Hersteller eines Rezepts, mit Auftrag per Klick
            local rows, name = {}, P:RecipeName(recipeDetail) or ("Rezept " .. recipeDetail)
            for key, c in pairs(ns.db.professions) do
                if #M.list == 0 or M.byKey[key] then
                    for _, pr in ipairs(c.profs) do
                        for _, id in ipairs(pr.recipes or {}) do
                            if id == recipeDetail then
                                table.insert(rows, { recipe = name, id = id, char = c.name, key = key, prof = pr.name, online = IsOnline(key) })
                            end
                        end
                    end
                end
            end
            table.sort(rows, function(a, b)
                if a.online ~= b.online then return a.online end
                return a.char < b.char
            end)
            hitList:SetData(rows, function(row, h)
                local m = M.byKey[h.key]
                row.cols.recipe:SetText(Colored(h.id, h.recipe))
                row.cols.char:SetText(m and ("|c" .. ClassHex(m.classFile) .. ns.ShortName(h.char) .. "|r") or ns.ShortName(h.char))
                row.cols.prof:SetText(T.Hex("muted", h.prof))
                row.cols.status:SetText(Online(h.key))
            end)
            p.summary:SetText(Colored(recipeDetail, name) .. "  ·  " .. #rows .. (#rows == 1 and " Hersteller" or " Hersteller") .. "  ·  Klick schickt einen Auftrag")
        elseif detail then
            -- Alle Rezepte eines Charakters, nach Beruf und Name
            local rows = {}
            for _, pr in ipairs(detail.profs) do
                for _, id in ipairs(Matches(pr) and pr.recipes or {}) do
                    if Shown(id) then
                        table.insert(rows, { recipe = P:RecipeName(id) or ("Rezept " .. id), id = id, char = detail.name, key = p.detail, prof = pr.name })
                    end
                end
            end
            if p.sortSlot then for _, r in ipairs(rows) do r.slotOrder = SlotOrder(r.id) end end
            table.sort(rows, function(a, b)
                if a.prof ~= b.prof then return a.prof < b.prof end
                if p.sortSlot and a.slotOrder ~= b.slotOrder then return a.slotOrder < b.slotOrder end
                return a.recipe < b.recipe
            end)
            hitList:SetData(rows, function(row, h)
                row.cols.recipe:SetText((P:SpecialItem(h.id) and P.SPECIAL_ICON or "") .. T.Hex("goldBright", h.recipe))
                row.cols.char:SetText(ns.ShortName(h.char))
                row.cols.prof:SetText(T.Hex("muted", h.prof))
                row.cols.status:SetText(Online(h.key))
            end)
            p.summary:SetText("Rezepte von " .. T.Hex("goldBright", ns.ShortName(detail.name)) .. "  ·  " .. #rows .. " Rezepte"
                .. (p.onlySpecial and " (nur Sonderrezepte)" or "") .. slotNote .. "  ·  " .. P.SPECIAL_ICON .. "= Sonderrezept")
        elseif searching then
            local hits = P:Search(text, slotFilter and 2000 or 200)
            if filter or p.onlySpecial or slotFilter or not showBound then
                local only = {}
                local function HitMatches(h)
                    if not p.specFilter then return not filter or h.prof == filter end
                    local c = ns.db.professions[h.key]
                    for _, pr in ipairs(c and c.profs or {}) do
                        if pr.name == h.prof then return Matches(pr) end
                    end
                    return false
                end
                for _, h in ipairs(hits) do
                    if HitMatches(h) and Shown(h.id) then table.insert(only, h) end
                end
                hits = only
            end
            hitList:SetData(hits, function(row, h)
                local m = M.byKey[h.key]
                row.cols.recipe:SetText((P:SpecialItem(h.id) and P.SPECIAL_ICON or "") .. T.Hex("goldBright", h.recipe))
                row.cols.char:SetText(m and ("|c" .. ClassHex(m.classFile) .. ns.ShortName(h.char) .. "|r") or ns.ShortName(h.char))
                row.cols.prof:SetText(T.Hex("muted", h.prof))
                row.cols.status:SetText(Online(h.key))
            end)
            if #hits == 0 then
                p.summary:SetText(T.Hex("orange", "Niemand gefunden, der „" .. text .. "“ herstellen kann"
                    .. (filter and (" (" .. filterLabel .. ")") or "") .. "."))
            end
        else
            local rows = {}
            for key, c in pairs(ns.db.professions) do
                if #c.profs > 0 and (#M.list == 0 or M.byKey[key]) then
                    local match
                    for _, pr in ipairs(c.profs) do if filter and Matches(pr) then match = pr end end
                    if not filter or match then
                        table.insert(rows, { key = key, name = c.name, profs = c.profs, time = c.time, from = c.from, match = match })
                    end
                end
            end
            -- Mit Filter: höchste Stufe zuerst, sonst alphabetisch
            table.sort(rows, function(a, b)
                local la, lb = a.match and a.match.level or 0, b.match and b.match.level or 0
                if la ~= lb then return la > lb end
                return a.name < b.name
            end)
            allList:SetData(rows, function(row, c)
                local m = M.byKey[c.key]
                row.cols.char:SetText(m and ("|c" .. ClassHex(m.classFile) .. ns.ShortName(c.name) .. "|r") or ns.ShortName(c.name))
                local names = {}
                if c.match then
                    local pr = c.match
                    table.insert(names, T.Hex("goldBright", P:NameWithSpec(pr) .. " " .. (pr.level or "?") .. "/" .. (pr.max or "?"))
                        .. T.Hex("muted", "  ·  " .. #(pr.recipes or {}) .. " Rezepte"))
                end
                for _, pr in ipairs(c.profs) do
                    if pr ~= c.match then table.insert(names, c.match and T.Hex("muted", P:NameWithSpec(pr)) or P:NameWithSpec(pr)) end
                end
                row.cols.profs:SetText(table.concat(names, c.match and "  ·  " or ", "))
                row.cols.status:SetText(Online(c.key))
            end)
            if filter then
                p.summary:SetText(#rows == 0 and T.Hex("orange", "Niemand mit " .. filterLabel .. " gefunden.")
                    or (#rows .. (#rows == 1 and " Charakter" or " Charaktere") .. " mit " .. T.Hex("goldBright", filterLabel)
                        .. "  ·  Klick auf einen Namen zeigt seine Rezepte"))
            end
        end
    end

    return p
end

-- Reiter: Notizen -------------------------------------------------------------
function UI:CreateNotesPanel()
    local p = self:NewPanel()
    local function Current() return ns.Notes:Get(p.selected) end

    local new = T.Button(p, "Neue Notiz", 130, "primary")
    new:SetPoint("TOPLEFT")
    new:SetScript("OnClick", function()
        local n = ns.Notes:New()
        p.selected = n.id
        p:Refresh()
        p.title:SetFocus()
        p.title:HighlightText()
    end)
    local del = T.Button(p, "Löschen", 110)
    del:SetPoint("LEFT", new, "RIGHT", 8, 0)
    del:SetScript("OnClick", function()
        local n = Current()
        if n then StaticPopup_Show("ELTERNABEND_DELETE_NOTE", n.title, nil, n.id) end
    end)

    local list = CreateList(p, { { key = "title", label = "Notiz", x = 4, w = 168 }, { key = "pin", x = 176 } })
    list.panel:SetPoint("TOPLEFT", 0, -36)
    list.panel:SetPoint("BOTTOMLEFT")
    list.panel:SetWidth(248)
    list.onClick = function(_, n)
        p.selected = n.id
        p:Refresh()
    end

    -- Bearbeiten
    local editor = T.Panel(p)
    editor:SetPoint("TOPLEFT", list.panel, "TOPRIGHT", 12, 36)
    editor:SetPoint("BOTTOMRIGHT")

    local titleLabel = T.Text(editor, "kicker")
    titleLabel:SetPoint("TOPLEFT", 18, -16)
    titleLabel:SetText("TITEL")
    p.title = T.EditBox(editor, 300)
    p.title:SetPoint("TOPLEFT", 18, -32)
    p.title:SetPoint("TOPRIGHT", -18, -32)
    p.title:SetMaxLetters(60)
    p.title:SetScript("OnTextChanged", function(self, userInput)
        local n = Current()
        if userInput and n then
            n.title = self:GetText()
            ns.Notes:Changed(n)
        end
    end)

    local textLabel = T.Text(editor, "kicker")
    textLabel:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -14)
    textLabel:SetText("TEXT")

    local box = T.Panel(editor)
    box:SetBackdropColor(T.colors.ink[1], T.colors.ink[2], T.colors.ink[3], 0.9)
    box:SetPoint("TOPLEFT", textLabel, "BOTTOMLEFT", 0, -6)
    box:SetPoint("BOTTOMRIGHT", -18, 96)
    local sf = T.Scroll(box)
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -6, 8)
    local text = CreateFrame("EditBox", nil, sf.content)
    text:SetPoint("TOPLEFT")
    text:SetPoint("RIGHT", sf.content, "RIGHT")
    text:SetHeight(200)
    text:SetMultiLine(true)
    text:SetAutoFocus(false)
    text:SetMaxLetters(0)
    text:SetFontObject(T.fonts.body)
    text:SetScript("OnEscapePressed", text.ClearFocus)
    text:SetScript("OnTextChanged", function(self, userInput)
        sf.content:SetHeight(math.max(self:GetHeight(), 1))
        sf.UpdateThumb()
        local n = Current()
        if userInput and n then
            n.text = self:GetText()
            ns.Notes:Changed(n)
        end
    end)
    text:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local offset, view, cur = -y, sf:GetHeight(), sf:GetVerticalScroll()
        if offset < cur then
            sf:SetVerticalScroll(offset)
        elseif offset + h > cur + view then
            sf:SetVerticalScroll(math.min(sf:GetVerticalScrollRange(), offset + h - view))
        end
        sf.UpdateThumb()
    end)
    sf:SetScript("OnMouseDown", function() text:SetFocus() end)
    p.text = text

    -- Anzeige auf dem Bildschirm
    local showLabel = T.Text(editor, "kicker")
    showLabel:SetPoint("BOTTOMLEFT", 18, 72)
    showLabel:SetText("AUF DEM BILDSCHIRM")

    local pin = T.Button(editor, "", 170, "primary")
    pin:SetPoint("BOTTOMLEFT", 18, 40)
    pin:SetScript("OnClick", function()
        local n = Current()
        if n then ns.Notes:SetPinned(n, not n.pinned) end
    end)
    local lock = T.Button(editor, "", 130)
    lock:SetPoint("LEFT", pin, "RIGHT", 8, 0)
    lock:SetScript("OnClick", function()
        local n = Current()
        if n then
            n.locked = not n.locked
            ns.Notes:Changed(n)
        end
    end)
    local smaller = T.Button(editor, "A-", 34)
    smaller:SetPoint("LEFT", lock, "RIGHT", 16, 0)
    smaller:SetScript("OnClick", function()
        local n = Current()
        if n then
            n.fontSize = (n.fontSize or 13) - 1
            ns.Notes:Changed(n)
        end
    end)
    local bigger = T.Button(editor, "A+", 34)
    bigger:SetPoint("LEFT", smaller, "RIGHT", 4, 0)
    bigger:SetScript("OnClick", function()
        local n = Current()
        if n then
            n.fontSize = (n.fontSize or 13) + 1
            ns.Notes:Changed(n)
        end
    end)
    local sizeText = T.Text(editor, "muted")
    sizeText:SetPoint("LEFT", bigger, "RIGHT", 8, 0)

    local alphaText = T.Text(editor, "small")
    alphaText:SetPoint("BOTTOMLEFT", 18, 16)
    local slider = T.Slider(editor, 200, 0, 100, 5)
    slider:SetPoint("LEFT", alphaText, "LEFT", 150, 0)
    slider:SetScript("OnValueChanged", function(_, value, userInput)
        local n = Current()
        if userInput and n then
            n.alpha = value
            ns.Notes:Changed(n)
        end
    end)
    local hint = T.Text(editor, "muted")
    hint:SetPoint("LEFT", slider, "RIGHT", 14, 0)
    hint:SetText("0 % = ganz durchsichtig")

    local empty = T.Text(editor, "muted", "CENTER")
    empty:SetPoint("CENTER")
    empty:SetText("Noch keine Notizen – „Neue Notiz“ klicken.")
    local editorParts = { titleLabel, p.title, textLabel, box, showLabel, pin, lock, smaller, bigger, sizeText, alphaText, slider, hint }

    function p:Refresh()
        local all = ns.Notes:All()
        local n = Current() or all[1]
        p.selected = n and n.id

        list:SetData(all, function(row, note)
            local title = note.title ~= "" and note.title or "(ohne Titel)"
            row.cols.title:SetText(note == n and T.Hex("goldBright", title) or title)
            row.cols.pin:SetText(note.pinned and T.Hex("green", "angezeigt") or "")
        end)

        for _, part in ipairs(editorParts) do part:SetShown(n ~= nil) end
        empty:SetShown(n == nil)
        del:SetEnabled(n ~= nil)
        if not n then return end

        if not p.title:HasFocus() then p.title:SetText(n.title or "") end
        if not text:HasFocus() then text:SetText(n.text or "") end
        pin:SetText(n.pinned and "Vom Bildschirm nehmen" or "Auf dem Bildschirm zeigen")
        lock:SetText(n.locked and "Fixiert" or "Verschiebbar")
        lock:SetEnabled(n.pinned)
        sizeText:SetText("Schrift " .. (n.fontSize or 13))
        alphaText:SetText(string.format("Hintergrund: %d %%", n.alpha or 85))
        slider:SetValue(n.alpha or 85)
    end

    return p
end

-- Textdialog (Import / Export) ---------------------------------------------
-- Twink zuordnen: Main aus der Gildenliste wählen (nur Offiziere) ------------------------
function UI:ShowMainPicker(e)
    local M = ns.Members
    local d = self.mainPicker
    if not d then
        local c = T.colors
        d = CreateFrame("Frame", "ElternabendMainPicker", UIParent, "BackdropTemplate")
        d:SetSize(360, 400)
        d:SetPoint("CENTER")
        d:SetFrameStrata("DIALOG")
        d:SetToplevel(true)
        d:SetMovable(true)
        d:EnableMouse(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", d.StartMoving)
        d:SetScript("OnDragStop", d.StopMovingOrSizing)
        T.Backdrop(d, c.navy, 0.98, 0.7)
        tinsert(UISpecialFrames, "ElternabendMainPicker")

        local kicker = T.Text(d, "kicker")
        kicker:SetPoint("TOPLEFT", 20, -18)
        kicker:SetText("TWINK ZUORDNEN")
        d.title = T.Text(d, "heading")
        d.title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -6)
        d.title:SetPoint("RIGHT", -50, 0)
        d.title:SetWordWrap(false)
        local close = T.Button(d, "X", 26)
        close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() d:Hide() end)

        d.search = T.EditBox(d, 320, "Main suchen …")
        d.search:SetPoint("TOPLEFT", 20, -68)
        d.search:HookScript("OnTextChanged", function() if d.Fill and d.entry then d:Fill() end end)
        d.search:SetScript("OnEnterPressed", function()
            if d.first then d.Pick(d.first) end
        end)

        d.buttons = {}
        for i = 1, 10 do
            local b = T.Button(d, " ", 320) -- mit Text, sonst gibt es noch keine Schrift zum Ausrichten
            b:SetHeight(24)
            b:SetPoint("TOPLEFT", 20, -102 - (i - 1) * 27)
            b:GetFontString():SetJustifyH("LEFT")
            b:GetFontString():ClearAllPoints()
            b:GetFontString():SetPoint("LEFT", 10, 0)
            b:SetScript("OnClick", function(self) if self.main then d.Pick(self.main) end end)
            d.buttons[i] = b
        end
        d.more = T.Text(d, "muted")
        d.more:SetPoint("BOTTOMLEFT", 20, 14)

        function d.Pick(main)
            M:SetLink(d.entry.name, main.name)
            d:Hide()
        end

        -- Mains, die passen (ohne den Charakter selbst und seine eigenen Twinks)
        function d:Fill()
            local filter = ns.Lower(strtrim(self.search:GetText() or ""))
            local list = {}
            for _, m in ipairs(M.mains) do
                local own = m == self.entry or m.main == self.entry
                if not own and (filter == "" or m.key:find(filter, 1, true)) then table.insert(list, m) end
            end
            -- Wer gerade online ist, zuerst (meist sitzt der Spieler daneben)
            table.sort(list, function(a, b)
                if (a.onlineAs ~= nil) ~= (b.onlineAs ~= nil) then return a.onlineAs ~= nil end
                return a.name < b.name
            end)
            self.first = list[1]
            for i, b in ipairs(self.buttons) do
                local m = list[i]
                b.main = m
                if m then
                    local current = self.entry.main == m
                    b:SetText("|c" .. ClassHex(m.classFile) .. m.display .. "|r"
                        .. (m.onlineAs and T.Hex("green", "  online") or "")
                        .. (#m.twinks > 0 and T.Hex("dim", "  · " .. #m.twinks .. (#m.twinks == 1 and " Twink" or " Twinks")) or "")
                        .. (current and T.Hex("goldBright", "  (aktuell)") or ""))
                    b:Show()
                else
                    b:Hide()
                end
            end
            self.more:SetText(#list > #self.buttons and ("… und " .. (#list - #self.buttons) .. " weitere – oben suchen")
                or (#list == 0 and "Kein Main gefunden." or ""))
        end
        self.mainPicker = d
    end
    d.entry = e
    d.title:SetText("|c" .. ClassHex(e.classFile) .. e.display .. "|r" .. T.Hex("muted", " ist ein Twink von …"))
    d.search:SetText("")
    d:Fill()
    d:Show()
    d.search:SetFocus()
end

-- Design wählen ------------------------------------------------------------------
-- Jede Zeile ist eine kleine Vorschau in den Farben und der Titelschrift des Designs.
-- Übernommen wird es beim nächsten Laden der Oberfläche.
function UI:ShowSkinPicker()
    local d = self.skinPicker
    if not d then
        local c = T.colors
        d = CreateFrame("Frame", "ElternabendSkinPicker", UIParent, "BackdropTemplate")
        d:SetSize(480, 486 + (#T.SKIN_ORDER - 4) * 88)
        d:SetPoint("CENTER")
        d:SetFrameStrata("DIALOG")
        d:SetToplevel(true)
        d:SetMovable(true)
        d:EnableMouse(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", d.StartMoving)
        d:SetScript("OnDragStop", d.StopMovingOrSizing)
        T.Backdrop(d, c.navy, 0.98, 0.7)
        tinsert(UISpecialFrames, "ElternabendSkinPicker")

        local kicker = T.Text(d, "kicker")
        kicker:SetPoint("TOPLEFT", 20, -18)
        kicker:SetText("ELTERNABEND · DESIGN")
        local title = T.Text(d, "heading")
        title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -6)
        title:SetText("Wie soll das Addon aussehen?")
        local close = T.Button(d, "X", 26)
        close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() d:Hide() end)

        d.rows = {}
        for i, key in ipairs(T.SKIN_ORDER) do
            local skin = T.SKINS[key]
            local sc = skin.colors
            local row = CreateFrame("Button", nil, d, "BackdropTemplate")
            row:SetSize(440, 80)
            row:SetPoint("TOPLEFT", 20, -68 - (i - 1) * 88)
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            row:SetBackdropColor(0, 0, 0, 0)
            row:SetBackdropBorderColor(sc.gold[1], sc.gold[2], sc.gold[3], 0.6)
            local sky = row:CreateTexture(nil, "BACKGROUND")
            sky:SetPoint("TOPLEFT", 1, -1)
            sky:SetPoint("BOTTOMRIGHT", -1, 1)
            sky:SetColorTexture(1, 1, 1, 1)
            sky:SetGradient("VERTICAL", CreateColor(sc.navy[1], sc.navy[2], sc.navy[3], 1),
                CreateColor(sc.skyBottom[1], sc.skyBottom[2], sc.skyBottom[3], 1))
            local p = skin.particles or { 0 }
            for _ = 1, math.floor((p[1] or 0) / 4) do
                local st = row:CreateTexture(nil, "BACKGROUND", nil, 2)
                st:SetSize(1, 1)
                st:SetColorTexture(p[2], p[3], p[4], 0.3 + math.random() * 0.6)
                st:SetPoint("TOPLEFT", math.random(4, 430), -math.random(3, 74))
            end
            local name = row:CreateFontString(nil, "OVERLAY")
            name:SetFont(skin.title, 24, "")
            name:SetShadowColor(0, 0, 0, 0.8)
            name:SetShadowOffset(1, -1)
            name:SetTextColor(sc.goldBright[1], sc.goldBright[2], sc.goldBright[3])
            name:SetPoint("TOPLEFT", 14, -12)
            name:SetText(skin.label)
            local text = row:CreateFontString(nil, "OVERLAY")
            text:SetFont("Fonts\\FRIZQT__.TTF", 11, "")
            text:SetTextColor(sc.cream[1], sc.cream[2], sc.cream[3])
            text:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
            text:SetText(skin.text)
            -- Muster: ein goldener und ein umrandeter Knopf (mit den Bedienelementen des Spiels: zwei rote Spielknöpfe)
            local b1 = row:CreateTexture(nil, "ARTWORK")
            b1:SetSize(54, 18)
            b1:SetPoint("RIGHT", -76, -10)
            local b2 = CreateFrame("Frame", nil, row, "BackdropTemplate")
            b2:SetSize(54, 18)
            b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
            if skin.controls == "blizzard" then
                b1:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
                b1:SetTexCoord(0, 0.625, 0, 0.6875)
                local t2 = b2:CreateTexture(nil, "ARTWORK")
                t2:SetAllPoints()
                t2:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
                t2:SetTexCoord(0, 0.625, 0, 0.6875)
            else
                b1:SetColorTexture(1, 1, 1, 1)
                b1:SetGradient("VERTICAL", CreateColor(sc.gold[1], sc.gold[2], sc.gold[3], 1),
                    CreateColor(sc.goldBright[1], sc.goldBright[2], sc.goldBright[3], 1))
                b2:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
                b2:SetBackdropColor(sc.ink[1], sc.ink[2], sc.ink[3], 0.5)
                b2:SetBackdropBorderColor(sc.gold[1], sc.gold[2], sc.gold[3], 0.9)
            end
            row.state = row:CreateFontString(nil, "OVERLAY")
            row.state:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
            row.state:SetPoint("TOPRIGHT", -12, -12)
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetPoint("TOPLEFT", 1, -1)
            hl:SetPoint("BOTTOMRIGHT", -1, 1)
            hl:SetColorTexture(1, 1, 1, 0.06)
            row:SetScript("OnClick", function()
                ns.db.skin = key
                d:Refresh()
            end)
            row.key = key
            d.rows[key] = row
        end

        d.hint = T.Text(d, "muted")
        d.hint:SetPoint("BOTTOMLEFT", 20, 22)
        d.hint:SetPoint("RIGHT", -190, 0)
        d.hint:SetSpacing(2)
        d.reload = T.Button(d, "Jetzt neu laden", 150, "primary")
        d.reload:SetPoint("BOTTOMRIGHT", -20, 16)
        d.reload:SetScript("OnClick", function() ReloadUI() end)

        function d:Refresh()
            local chosen = ns.db.skin or "elternabend"
            local active = T.skin
            for key, row in pairs(self.rows) do
                local sc = T.SKINS[key].colors
                local isChosen = key == chosen
                row:SetBackdropBorderColor(sc.gold[1], sc.gold[2], sc.gold[3], isChosen and 1 or 0.35)
                if T.SKINS[key] == active and isChosen then
                    row.state:SetText("AKTIV")
                elseif isChosen then
                    row.state:SetText("GEWÄHLT")
                else
                    row.state:SetText("")
                end
                row.state:SetTextColor(sc.goldBright[1], sc.goldBright[2], sc.goldBright[3])
            end
            local pending = T.SKINS[chosen] ~= active
            self.reload:SetShown(pending)
            self.hint:SetText(pending
                and "Das neue Design gilt nach dem Neuladen der Oberfläche (dauert ein paar Sekunden)."
                or "Das Design gilt nur für dich – jeder in der Gilde kann sein eigenes wählen.")
        end
        self.skinPicker = d
    end
    d:Refresh()
    d:Show()
end

-- Kleines Dialogfenster im Stil des Addons: Titel oben, „Schließen“ unten rechts
local function NewDialog(name, width, height, title)
    local d = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    d:SetSize(width, height)
    d:SetPoint("CENTER")
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:SetMovable(true)
    d:EnableMouse(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    T.Backdrop(d, T.colors.navy, 0.98, 0.7)
    tinsert(UISpecialFrames, name)
    local kicker = T.Text(d, "kicker")
    kicker:SetPoint("TOPLEFT", 20, -18)
    kicker:SetText("ELTERNABEND")
    d.title = T.Text(d, "heading")
    d.title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -6)
    d.title:SetText(title)
    d.close = T.Button(d, "Schließen", 110)
    d.close:SetPoint("BOTTOMRIGHT", -20, 18)
    d.close:SetScript("OnClick", function() d:Hide() end)
    d:Hide()
    return d
end

-- Gilde » Spielzeiten: Wochentage × Tageszeiten zum Anklicken, daneben wer zu ähnlichen Zeiten spielt.
-- Die Zahl in jedem Feld: so viele aus der Gilde spielen dann meist (Drüberfahren zeigt die Namen).
function UI:ShowPlayTimes()
    self:Show("spielzeiten")
end

function UI:CreatePlayTimesPanel()
    local p = self:NewPanel()
    local P = ns.Profile
    local col = T.colors
    local leftWidth = 620
    local rightWidth = CONTENT_W - leftWidth - 12
    local TILE_W, TILE_H, GAP, X0, Y0 = 60, 42, 6, 136, -62
    p.days = { 0, 0, 0, 0, 0, 0, 0 } -- Entwurf, bis „Speichern“
    p.dirty = false

    local function Has(d, s) return math.floor((p.days[d] or 0) / P.SLOTS[s].bit) % 2 == 1 end

    -- Links: meine Zeiten ---------------------------------------------------------------------
    local mine = StartCard(p, "Meine Spielzeiten", 0)
    mine:SetPoint("TOPLEFT")
    mine:SetPoint("BOTTOMLEFT")
    mine:SetWidth(leftWidth)
    for d, day in ipairs(P.DAYS) do
        local t = T.Text(mine, "kicker", "CENTER")
        t:SetPoint("TOPLEFT", X0 + (d - 1) * (TILE_W + GAP), Y0 + 18)
        t:SetWidth(TILE_W)
        t:SetText(day:upper())
    end
    p.tiles = {}
    for s, slot in ipairs(P.SLOTS) do
        local y = Y0 - (s - 1) * (TILE_H + GAP)
        local label = T.Text(mine, "body")
        label:SetPoint("TOPLEFT", 16, y - 7)
        label:SetText(slot.label)
        local hint = T.Text(mine, "muted")
        hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
        hint:SetText(slot.hint)
        p.tiles[s] = {}
        for d = 1, 7 do
            local b = CreateFrame("Button", nil, mine, "BackdropTemplate")
            b:SetSize(TILE_W, TILE_H)
            b:SetPoint("TOPLEFT", X0 + (d - 1) * (TILE_W + GAP), y)
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            b:SetBackdropColor(col.ink[1], col.ink[2], col.ink[3], 0.55)
            b.fill = b:CreateTexture(nil, "BORDER")
            b.fill:SetPoint("TOPLEFT", 1, -1)
            b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
            b.fill:SetColorTexture(1, 1, 1, 1)
            b.fill:SetGradient("VERTICAL", CreateColor(col.gold[1], col.gold[2], col.gold[3], 1),
                CreateColor(col.goldBright[1], col.goldBright[2], col.goldBright[3], 1))
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.08)
            b.count = T.Text(b, "small", "CENTER")
            b.count:SetPoint("CENTER")
            b:SetScript("OnClick", function()
                local bit = P.SLOTS[s].bit
                p.days[d] = Has(d, s) and (p.days[d] - bit) or (p.days[d] + bit)
                p.dirty = true
                p:Refresh()
            end)
            b:SetScript("OnEnter", function()
                local who = p.slots and p.slots[d][s] or {}
                GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
                GameTooltip:AddLine(P.DAYS[d] .. " " .. slot.short .. " (" .. slot.hint .. ")")
                if #who == 0 then
                    GameTooltip:AddLine("Noch niemand aus der Gilde hat diese Zeit eingetragen.", 0.78, 0.75, 0.68, true)
                else
                    GameTooltip:AddLine(#who .. (#who == 1 and " spielt" or " spielen") .. " dann meist:", 0.78, 0.75, 0.68)
                    for i = 1, math.min(#who, 15) do
                        local m = who[i]
                        GameTooltip:AddLine("|c" .. ClassHex(m.classFile) .. (ns.ShortName(m.name) or m.name) .. "|r"
                            .. (m.onlineAs and T.Hex("green", "  online") or ""))
                    end
                    if #who > 15 then GameTooltip:AddLine("… und " .. (#who - 15) .. " weitere", 0.78, 0.75, 0.68) end
                end
                GameTooltip:AddLine("Klick: " .. (Has(d, s) and "abwählen" or "ankreuzen"), 0.84, 0.69, 0.35)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", GameTooltip_Hide)
            p.tiles[s][d] = b
        end
    end
    local legend = T.Text(mine, "muted")
    legend:SetPoint("TOPLEFT", X0, Y0 - #P.SLOTS * (TILE_H + GAP) - 2)
    legend:SetWidth(leftWidth - X0 - 16)
    legend:SetText("Die Zahl im Feld: so viele aus der Gilde spielen dann meist.")

    -- Willst du raiden? Ein Klick speichert sofort, noch einer nimmt die Antwort zurück
    local ask = T.Text(mine, "body")
    ask:SetPoint("BOTTOMLEFT", 16, 94)
    ask:SetText("Willst du raiden?")
    p.wish = {}
    for i, w in ipairs(P.WISHES) do
        local b = T.Button(mine, w.label, 110)
        b:SetPoint("BOTTOMLEFT", X0 + (i - 1) * 118, 88)
        b:SetScript("OnClick", function()
            P:SetWish(P.Me().wish ~= i and i or nil)
            p:Refresh()
        end)
        p.wish[i] = b
    end

    p.note = T.EditBox(mine, leftWidth - 32, "Notiz, z. B. meist ab 20:30, am Wochenende auch länger")
    p.note:SetPoint("BOTTOMLEFT", 16, 52)
    p.note:SetMaxLetters(60)
    p.note:SetScript("OnTextChanged", function(_, user)
        if user then
            p.dirty = true
            p.state:SetText(T.Hex("orange", "Noch nicht gespeichert"))
        end
    end)

    p.save = T.Button(mine, "Speichern", 140, "primary")
    p.save:SetPoint("BOTTOMLEFT", 16, 14)
    p.save:SetScript("OnClick", function()
        p.note:ClearFocus()
        P:SetTimes(P.Pack(p.days), p.note:GetText())
        p.dirty = false
        local text = P.TimesText(P.Me().times)
        ns.Print(text ~= "" and ("Deine Spielzeiten: " .. text .. ".") or "Deine Spielzeiten sind geleert.")
        p:Refresh()
    end)
    p.clear = T.Button(mine, "Alles leeren", 120)
    p.clear:SetPoint("LEFT", p.save, "RIGHT", 8, 0)
    p.clear:SetScript("OnClick", function()
        p.days = { 0, 0, 0, 0, 0, 0, 0 }
        p.dirty = true
        p:Refresh()
    end)
    p.state = T.Text(mine, "muted")
    p.state:SetPoint("LEFT", p.clear, "RIGHT", 12, 0)
    p.state:SetPoint("RIGHT", mine, "RIGHT", -16, 0)
    p.state:SetWordWrap(false)

    -- Rechts: wer spielt zu ähnlichen Zeiten? --------------------------------------------------
    local right = StartCard(p, "Spielen zu ähnlichen Zeiten", 0)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(rightWidth)
    local ROW_N, ROW_STEP = 14, 26
    p.rows = {}
    for i = 1, ROW_N do
        local row = CreateFrame("Button", nil, right)
        row:SetPoint("TOPLEFT", 16, -34 - (i - 1) * ROW_STEP)
        row:SetPoint("TOPRIGHT", -16, -34 - (i - 1) * ROW_STEP)
        row:SetHeight(ROW_STEP - 2)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(col.gold[1], col.gold[2], col.gold[3], 0.08)
        row.text = T.Text(row, "body")
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", -4, 0)
        row.text:SetWordWrap(false)
        row:SetScript("OnEnter", function()
            local m = row.match
            if not m then return end
            p.compare = P.Parse(m.times)
            p:PaintTiles()
            GameTooltip:SetOwner(row, "ANCHOR_LEFT")
            GameTooltip:AddLine(ns.ShortName(m.member.name) or m.member.name)
            GameTooltip:AddLine("Gemeinsam: " .. P.TimesText(m.common), 0.95, 0.86, 0.6, true)
            if (m.note or "") ~= "" then GameTooltip:AddLine("„" .. m.note .. "“", 1, 1, 1, true) end
            GameTooltip:AddLine("Links sind die Zeiten von " .. (ns.ShortName(m.member.name) or "") .. " umrandet.", 0.78, 0.75, 0.68, true)
            GameTooltip:AddLine("Klick: anflüstern", 0.84, 0.69, 0.35)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            p.compare = nil
            p:PaintTiles()
            GameTooltip:Hide()
        end)
        row:SetScript("OnClick", function()
            local m = row.match
            if not m then return end
            local target = (m.member.onlineAs or m.member).name
            if ChatFrame_SendTell then ChatFrame_SendTell(target) elseif ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(target) end
        end)
        p.rows[i] = row
    end
    p.more = T.Text(right, "muted")
    p.more:SetPoint("TOPLEFT", 20, -34 - ROW_N * ROW_STEP - 2)
    p.empty = T.Text(right, "muted", "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetWidth(rightWidth - 60)
    p.empty:SetSpacing(3)

    -- Felder einfärben: angekreuzt = golden, beim Drüberfahren über einen Namen dessen Zeiten umrandet
    p.PaintTiles = function()
        for s, slot in ipairs(P.SLOTS) do
            for d = 1, 7 do
                local b, on = p.tiles[s][d], Has(d, s)
                b.fill:SetShown(on)
                local theirs = p.compare and math.floor(p.compare[d] / slot.bit) % 2 == 1
                if theirs then
                    b:SetBackdropBorderColor(col.cream[1], col.cream[2], col.cream[3], 1)
                else
                    b:SetBackdropBorderColor(col.gold[1], col.gold[2], col.gold[3], on and 0.9 or 0.3)
                end
                local n = p.slots and #p.slots[d][s] or 0
                b.count:SetText(n > 0 and n or "")
                if on then b.count:SetTextColor(col.ink[1], col.ink[2], col.ink[3], 1) else b.count:SetTextColor(col.muted[1], col.muted[2], col.muted[3], 1) end
            end
        end
    end

    p.Refresh = function()
        local me = P.Me()
        if not p.dirty then
            local days = P.Parse(me.times) or {}
            for d = 1, 7 do p.days[d] = days[d] or 0 end
            if not p.note:HasFocus() then p.note:SetText(me.note or "") end
        end
        p.slots = P:Slots()
        p:PaintTiles()
        for i, b in ipairs(p.wish) do
            b:SetText(me.wish == i and T.Hex("goldBright", P.WISHES[i].label) or P.WISHES[i].label)
            b:SetSelected(me.wish == i)
        end
        local packed = P.Pack(p.days)
        p.state:SetText(p.dirty and T.Hex("orange", "Noch nicht gespeichert")
            or (P.Parse(packed) and T.Hex("green", "Gespeichert – die Gilde sieht deine Zeiten") or "Noch nichts eingetragen"))

        local list = P:Matches(packed)
        for i, row in ipairs(p.rows) do
            local m = list[i]
            row.match = m
            if m then
                local r = P:For(m.member)
                m.times = r and r.times
                row.text:SetText("|c" .. ClassHex(m.member.classFile) .. (ns.ShortName(m.member.name) or m.member.name) .. "|r"
                    .. T.Hex("muted", "  ·  " .. m.count .. (m.count == 1 and " gemeinsame Zeit" or " gemeinsame Zeiten"))
                    .. (m.member.onlineAs and T.Hex("green", "  ·  online") or ""))
            end
            row:SetShown(m ~= nil)
        end
        p.more:SetText(#list > #p.rows and ("… und " .. (#list - #p.rows) .. " weitere") or "")
        p.empty:SetShown(#list == 0)
        p.empty:SetText(P.Parse(packed) and "Noch niemand mit denselben Zeiten – oder die anderen haben ihre noch nicht eingetragen."
            or "Kreuze links an, wann du meist spielst. Hier stehen dann alle, die zu ähnlichen Zeiten online sind.")
    end

    p:HookScript("OnHide", function()
        -- Ungespeicherte Klicks verwerfen, beim nächsten Öffnen steht wieder der gespeicherte Stand
        p.dirty = false
        p.compare = nil
    end)
    return p
end

-- Erste Schritte: kleine Liste für Neue, mit Sprung an die passende Stelle
function UI:ShowSteps()
    local P = ns.Profile
    local d = self.stepsDialog
    if not d then
        local ROW = 56
        d = NewDialog("ElternabendSteps", 600, 152 + #P.STEPS * ROW, "Erste Schritte")
        local hint = T.Text(d, "muted")
        hint:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -8)
        hint:SetWidth(560)
        hint:SetText("Ein paar Dinge, mit denen du in der Gilde gut ankommst. Was erledigt ist, wird abgehakt.")
        d.rows = {}
        for i, step in ipairs(P.STEPS) do
            local row = CreateFrame("Frame", nil, d)
            row:SetPoint("TOPLEFT", 20, -98 - (i - 1) * ROW)
            row:SetPoint("TOPRIGHT", -20, -98 - (i - 1) * ROW)
            row:SetHeight(ROW - 4)
            row.box = T.Checkbox(row, "")
            row.box:SetPoint("TOPLEFT", 0, -3)
            row.box:EnableMouse(false)
            row.label = T.Text(row, "body")
            row.label:SetPoint("TOPLEFT", 26, 0)
            row.hint = T.Text(row, "muted")
            row.hint:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
            row.hint:SetWidth(400)
            row.hint:SetSpacing(2)
            row.hint:SetText(step.hint)
            if step.button then
                row.button = T.Button(row, step.button, 118)
                row.button:SetHeight(22)
                row.button:SetPoint("TOPRIGHT", 0, -2)
                row.button:SetScript("OnClick", function()
                    if step.manual then P:MarkDone(step.key) end
                    if step.times then
                        d:Hide()
                        UI:ShowPlayTimes()
                    elseif step.tab then
                        d:Hide()
                        UI:Show(step.tab)
                    else
                        d:Refresh()
                    end
                end)
            end
            d.rows[i] = row
        end
        function d:Refresh()
            for i, step in ipairs(P.STEPS) do
                local row, done = self.rows[i], P:StepDone(step)
                row.box:SetChecked(done)
                row.label:SetText(T.Hex(done and "green" or "goldBright", step.label))
                -- „Bin drin“ braucht man nach dem Abhaken nicht mehr; Sprünge bleiben
                if row.button then row.button:SetShown(not done or step.tab ~= nil or step.times == true) end
            end
        end
        ns:Listen("PROFILE_UPDATE", function() if d:IsShown() then d:Refresh() end end)
        self.stepsDialog = d
    end
    d:Refresh()
    d:Show()
end

-- Für die Gildenleitung: wer hat bei den ersten Schritten noch etwas offen?
function UI:ShowStepsReport()
    if not self:IsLeader() then return end
    local P = ns.Profile
    local lines, done, silent = P:StepsReport()
    local out = { done .. (done == 1 and " Spieler hat" or " Spieler haben") .. " alles erledigt." }
    if #lines > 0 then
        table.insert(out, "")
        table.insert(out, "Noch etwas offen (" .. #lines .. "):")
        for _, l in ipairs(lines) do table.insert(out, "  " .. l) end
    end
    if #silent > 0 then
        table.insert(out, "")
        table.insert(out, "Neu in den letzten 30 Tagen und noch ohne Meldung (kein Addon oder eine ältere Version):")
        table.insert(out, "  " .. table.concat(silent, ", "))
    end
    local labels = {}
    for _, step in ipairs(P.STEPS) do table.insert(labels, step.label) end
    self:TextDialog("Erste Schritte der Mitglieder",
        "Ihren Stand melden nur Mitglieder mit dem Addon ab Version 4.11. Die Schritte: " .. table.concat(labels, ", ") .. ".",
        table.concat(out, "\n"))
end


-- Liste der Stufenaufstiege ---------------------------------------------------------------------
-- Stufenaufstiege: eigenes Fenster mit Klassenfarben und etwas größerer Schrift
-- Zeilen: { kind = "live" | "head" | "off" | "empty", left = Text links (Zeit), text = farbiger Text, plain = ohne Farben }
function UI.LevelUpLines()
    local out, ups, i = {}, ns.Leveling:Ups(), 1
    local function Entry(u)
        local name = ns.ShortName(u.name) or u.name
        return "|c" .. ClassHex(u.class) .. name .. "|r  " .. T.Hex("muted", u.from .. " »") .. " " .. T.Hex("goldBright", tostring(u.to)),
            string.format("%s  %d » %d", name, u.from, u.to)
    end
    while i <= #ups do
        local u = ups[i]
        if u.since then
            -- beim Einloggen auf einmal bemerkt: als Block, nach Namen sortiert
            local batch = {}
            while ups[i] and ups[i].since == u.since and ups[i].t == u.t do
                batch[#batch + 1] = ups[i]
                i = i + 1
            end
            table.sort(batch, function(a, b) return (ns.ShortName(a.name) or a.name) < (ns.ShortName(b.name) or b.name) end)
            local head = string.format("Während du offline warst (%s bis %s) – %d:", date("%d.%m. %H:%M", u.since), date("%d.%m. %H:%M", u.t), #batch)
            out[#out + 1] = { kind = "head", text = head, plain = head }
            for _, e in ipairs(batch) do
                local text, plain = Entry(e)
                out[#out + 1] = { kind = "off", text = text, plain = plain }
            end
        else
            local text, plain = Entry(u)
            out[#out + 1] = { kind = "live", left = ns.Leveling.Ago(u.t), text = text, plain = ns.Leveling.Ago(u.t) .. "  " .. plain }
            i = i + 1
        end
    end
    if #out == 0 then out[1] = { kind = "empty", text = "Noch keine Stufenaufstiege bemerkt.", plain = "Noch keine Stufenaufstiege bemerkt." } end
    return out
end

local LEVEL_SIZE = 14 -- Schriftgröße der Liste (die anderen Textfenster haben 11)

function UI:ShowLevelUps()
    local d = self.levelDialog
    if not d then
        local c = T.colors
        d = CreateFrame("Frame", "ElternabendLevelUps", UIParent, "BackdropTemplate")
        d:SetSize(640, 540)
        d:SetPoint("CENTER")
        d:SetFrameStrata("DIALOG")
        d:SetToplevel(true)
        d:SetMovable(true)
        d:EnableMouse(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", d.StartMoving)
        d:SetScript("OnDragStop", d.StopMovingOrSizing)
        T.Backdrop(d, c.navy, 0.98, 0.7)
        tinsert(UISpecialFrames, "ElternabendLevelUps")
        local kicker = T.Text(d, "kicker")
        kicker:SetPoint("TOPLEFT", 20, -18)
        kicker:SetText("ELTERNABEND · " .. ns.WEBSITE:upper())
        local title = T.Text(d, "heading")
        title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -6)
        title:SetText("Stufenaufstiege in der Gilde")
        local hint = T.Text(d, "muted")
        hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
        hint:SetPoint("RIGHT", -20, 0)
        hint:SetSpacing(3)
        hint:SetText("Was das Addon in den letzten zwei Wochen bemerkt hat. Aufstiege, während du offline warst, stehen als eigener Block, nach Namen sortiert.")
        local box = T.Panel(d)
        box:SetBackdropColor(c.ink[1], c.ink[2], c.ink[3], 0.9)
        box:SetPoint("TOPLEFT", 20, -100)
        box:SetPoint("BOTTOMRIGHT", -20, 56)
        d.sf = T.Scroll(box)
        d.sf:SetPoint("TOPLEFT", 12, -10)
        d.sf:SetPoint("BOTTOMRIGHT", -6, 10)
        d.rows = {}
        local close = T.Button(d, "Schließen", 110)
        close:SetPoint("BOTTOMRIGHT", -20, 18)
        close:SetScript("OnClick", function() d:Hide() end)
        self.levelDialog = d
    end
    local file = T.fonts.body:GetFont()
    local lines, plain, y = UI.LevelUpLines(), {}, 0
    for k, line in ipairs(lines) do
        local r = d.rows[k]
        if not r then
            r = { left = T.Text(d.sf.content, "muted"), text = T.Text(d.sf.content, "body") }
            if file then
                r.left:SetFont(file, LEVEL_SIZE - 1, "")
                r.text:SetFont(file, LEVEL_SIZE, "")
            end
            d.rows[k] = r
        end
        if line.kind == "head" and k > 1 then y = y + 10 end -- Abstand vor dem Block
        local x = line.kind == "live" and 112 or line.kind == "off" and 18 or 2
        r.left:ClearAllPoints()
        r.left:SetPoint("TOPLEFT", d.sf.content, "TOPLEFT", 2, -y)
        r.left:SetText(line.left or "")
        r.left:SetShown(line.left ~= nil)
        r.text:ClearAllPoints()
        r.text:SetPoint("TOPLEFT", d.sf.content, "TOPLEFT", x, -y)
        r.text:SetPoint("RIGHT", d.sf.content, "RIGHT", -4, 0)
        r.text:SetText(line.kind == "head" and T.Hex("goldBright", line.text) or line.text)
        r.text:Show()
        y = y + (line.kind == "head" and 26 or 22)
        plain[#plain + 1] = line.plain
    end
    for k = #lines + 1, #d.rows do
        d.rows[k].left:Hide()
        d.rows[k].text:Hide()
    end
    d.plain = table.concat(plain, "\n")
    d.sf.content:SetHeight(math.max(y, 1))
    d.sf:SetVerticalScroll(0)
    d.sf.UpdateThumb()
    d:Show()
end

function UI:TextDialog(title, hint, text, onAccept, acceptLabel)
    local d = self.dialog
    if not d then
        local c = T.colors
        d = CreateFrame("Frame", "ElternabendTextDialog", UIParent, "BackdropTemplate")
        d:SetSize(620, 440)
        d:SetPoint("CENTER")
        d:SetFrameStrata("DIALOG")
        d:SetToplevel(true)
        d:SetMovable(true)
        d:EnableMouse(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", d.StartMoving)
        d:SetScript("OnDragStop", d.StopMovingOrSizing)
        T.Backdrop(d, c.navy, 0.98, 0.7)
        tinsert(UISpecialFrames, "ElternabendTextDialog")

        local kicker = T.Text(d, "kicker")
        kicker:SetPoint("TOPLEFT", 20, -18)
        kicker:SetText("ELTERNABEND · " .. ns.WEBSITE:upper())
        d.title = T.Text(d, "heading")
        d.title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -6)
        d.hint = T.Text(d, "muted")
        d.hint:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -8)
        d.hint:SetPoint("RIGHT", -20, 0)
        d.hint:SetSpacing(3)

        local box = T.Panel(d)
        box:SetBackdropColor(c.ink[1], c.ink[2], c.ink[3], 0.9)
        box:SetPoint("TOPLEFT", 20, -100)
        box:SetPoint("BOTTOMRIGHT", -20, 56)

        local sf = T.Scroll(box)
        sf:SetPoint("TOPLEFT", 8, -8)
        sf:SetPoint("BOTTOMRIGHT", -6, 8)
        local eb = CreateFrame("EditBox", nil, sf.content)
        eb:SetPoint("TOPLEFT")
        eb:SetPoint("RIGHT", sf.content, "RIGHT")
        eb:SetHeight(300)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetMaxLetters(0)
        eb:SetFontObject(T.fonts.small)
        eb:SetScript("OnEscapePressed", eb.ClearFocus)
        eb:SetScript("OnTextChanged", function(self)
            sf.content:SetHeight(math.max(self:GetHeight(), 1))
            sf.UpdateThumb()
        end)
        eb:SetScript("OnCursorChanged", function(_, _, y, _, h)
            local offset = -y
            local view = sf:GetHeight()
            local cur = sf:GetVerticalScroll()
            if offset < cur then
                sf:SetVerticalScroll(offset)
            elseif offset + h > cur + view then
                sf:SetVerticalScroll(math.min(sf:GetVerticalScrollRange(), offset + h - view))
            end
            sf.UpdateThumb()
        end)
        sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
        d.edit = eb

        d.close = T.Button(d, "Schließen", 110)
        d.close:SetPoint("BOTTOMRIGHT", -20, 18)
        d.close:SetScript("OnClick", function() d:Hide() end)
        d.ok = T.Button(d, "OK", 140, "primary")
        d.ok:SetPoint("RIGHT", d.close, "LEFT", -8, 0)
        d.ok:SetScript("OnClick", function()
            if d.onAccept and d.onAccept(d.edit:GetText()) ~= false then d:Hide() end
        end)
        self.dialog = d
    end

    d.title:SetText(title)
    d.hint:SetText(hint or "")
    d.onAccept = onAccept
    d.ok:SetShown(onAccept ~= nil)
    d.ok:SetText(acceptLabel or "OK")
    d.edit:SetText(text or "")
    d:Show()
    d.edit:SetFocus()
    if text and text ~= "" then d.edit:HighlightText() end
end

function UI:ShowImport()
    self:TextDialog("Raid einfügen",
        "Im Raidplaner auf " .. ns.WEBSITE .. " den Text „Für das Addon“ kopieren und hier mit Strg+V einfügen.\n" ..
        "Ein Text für alles: Aufstellung, Raidgruppen, Wunschliste (oder Soft-Reserves) und die Raidtermine für den Kalender. Ein CSV-Export von softres.it geht auch.",
        "", function(text)
            -- Versehentlich die Termine eingefügt? Dann in den Kalender damit
            if strtrim(text or ""):sub(1, 5) == "EART1" then
                local ok, result = ns.Calendar:Import(text)
                ns.Print(ok and ("Das waren Raidtermine – " .. result .. " davon stehen jetzt im Kalender.") or result)
                return ok
            end
            return ns.Web:Import(text)
        end, "Einfügen")
end

function UI:ShowReport()
    local report = ns.Web:BuildReport()
    if not report then
        ns.Print("Noch kein Raid-Bericht vorhanden – er startet in der Raid-Instanz oder unter Raid » Webseite.")
        return
    end
    self:TextDialog("Raid-Bericht für die Webseite",
        "Der Text ist markiert: mit Strg+C kopieren und im Raidplaner unter „Für die Gildenleitung“ einfügen.",
        report)
end

function UI:ShowRoster()
    if not self:IsLeader() then
        ns.Print("Die Klassenliste für die Webseite erstellt die Gildenleitung.")
        return
    end
    local text, count = ns.Web:BuildRoster()
    if not text then
        ns.Print("Die Gildenliste ist noch nicht geladen – bitte gleich noch einmal versuchen.")
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
        return
    end
    self:TextDialog("Klassenliste für die Webseite",
        count .. " Charaktere. Der Text ist markiert: mit Strg+C kopieren und auf " .. ns.WEBSITE ..
        " unter Gilde » Klassenliste bei „Für die Gildenleitung“ einfügen.\n" ..
        "Enthält Name, Klasse, Stufe, Rang und Main/Twink – nicht, wann jemand zuletzt online war.",
        text)
end

-- Bestätigungsdialoge --------------------------------------------------------
StaticPopupDialogs["ELTERNABEND_AWARD"] = {
    text = "%s an %s vergeben?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, data) ns.Loot:Award(data.name, data.item) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

StaticPopupDialogs["ELTERNABEND_DELETE_NOTE"] = {
    text = "Notiz „%s“ wirklich löschen?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, id) ns.Notes:Delete(id) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

StaticPopupDialogs["ELTERNABEND_CLEAR_SR"] = {
    text = "Soft-Reserve-Liste wirklich leeren?",
    button1 = YES,
    button2 = NO,
    OnAccept = function() ns.SR:Clear() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

StaticPopupDialogs["ELTERNABEND_CLEAR_HISTORY"] = {
    text = "Beute-Verlauf wirklich leeren?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        wipe(ns.db.history)
        ns:Fire("HISTORY_UPDATE")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- Minimap-Button -----------------------------------------------------------
-- Einstellungen: jeder Bereich, der außerhalb des Fensters etwas am Spiel verändert, mit eigenem Schalter
function UI:ShowOptions()
    local d = self.optionsDialog
    if not d then
        local rows, groups = 0, 0
        for _, o in ipairs(ns.OPTIONS) do
            if o.key then rows = rows + 1 else groups = groups + 1 end
        end
        -- Zeilen eng gesetzt: Das Fenster muss auch bei großer Oberflächen-Skalierung auf den Bildschirm passen
        d = NewDialog("ElternabendOptions", 640, 202 + rows * 21 + groups * 30, "Einstellungen")
        local hint = T.Text(d, "muted")
        hint:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -8)
        hint:SetWidth(600)
        hint:SetSpacing(3)
        hint:SetText("Was das Addon außerhalb dieses Fensters tut. Stört dich etwas, schalte es ab – "
            .. "alles andere läuft weiter, und die Gilde merkt davon nichts. „Ruhig“: nichts öffnet sich "
            .. "von selbst, Töne nur, wenn jemand auf dich wartet.")

        d.boxes = {}
        local y = -116
        for _, o in ipairs(ns.OPTIONS) do
            if o.group then
                y = y - 8
                local head = T.Text(d, "kicker")
                head:SetPoint("TOPLEFT", 20, y)
                head:SetText(o.group)
                y = y - 22
            else
                local box = T.Checkbox(d, o.label .. (o.hint and ("   " .. T.Hex("muted", o.hint)) or ""))
                box:SetPoint("TOPLEFT", 20, y)
                box.onChange = function(checked) ns.SetOpt(o.key, checked) end
                d.boxes[o.key] = box
                if o.text then
                    -- Eigener Text (Gruß, Abschied): leer = Vorgabe
                    local eb = T.EditBox(d, 330, o.text.default())
                    eb:SetHeight(20)
                    eb:SetPoint("TOPLEFT", 290, y + 1)
                    eb:SetMaxLetters(200)
                    eb:SetScript("OnTextChanged", function(self, userInput)
                        if userInput then ns.db.settings[o.text.field] = strtrim(self:GetText()) end
                    end)
                    d.texts = d.texts or {}
                    d.texts[o.text.field] = eb
                end
                y = y - 21
            end
        end

        -- Fenstergröße (auch: Strg + Mausrad über dem Kopf des Fensters, /ea größe 80)
        local sizeLabel = T.Text(d, "small")
        sizeLabel:SetPoint("BOTTOMLEFT", 20, 62)
        sizeLabel:SetText("Fenstergröße")
        local sizeSlider = T.Slider(d, 220, SCALE_MIN, SCALE_MAX, 5)
        sizeSlider:SetPoint("LEFT", sizeLabel, "LEFT", 110, 0)
        local sizeValue = T.Text(d, "small")
        sizeValue:SetPoint("LEFT", sizeSlider, "RIGHT", 12, 0)
        local sizeHint = T.Text(d, "muted")
        sizeHint:SetPoint("LEFT", sizeValue, "RIGHT", 14, 0)
        sizeHint:SetText("oder Strg + Mausrad über dem Fensterkopf")
        sizeSlider:SetScript("OnValueChanged", function(_, value, userInput)
            sizeValue:SetText(math.floor(value + 0.5) .. " %")
            if userInput then UI:SetWindowScale(value) end
        end)
        d.sizeSlider = sizeSlider

        local function Preset(name)
            ns.SetPreset(name)
            d:Refresh()
        end
        local quiet = T.Button(d, "Ruhig", 100)
        quiet:SetPoint("BOTTOMLEFT", 20, 18)
        quiet:SetScript("OnClick", function() Preset("ruhig") end)
        local allOn = T.Button(d, "Alles an", 100)
        allOn:SetPoint("LEFT", quiet, "RIGHT", 8, 0)
        allOn:SetScript("OnClick", function() Preset("an") end)
        local allOff = T.Button(d, "Alles aus", 100)
        allOff:SetPoint("LEFT", allOn, "RIGHT", 8, 0)
        allOff:SetScript("OnClick", function() Preset("aus") end)

        function d:Refresh()
            for key, box in pairs(self.boxes) do box:SetChecked(ns.Opt(key)) end
            for field, eb in pairs(self.texts or {}) do
                if not eb:HasFocus() then eb:SetText(ns.db.settings[field] or "") end
            end
            self.sizeSlider:SetValue(UI:WindowScale())
        end
        d:SetScript("OnShow", function(self) self:Refresh() end)
        self.optionsDialog = d
    end
    d:Refresh()
    d:Show()
end

function UI:UpdateMinimapButton()
    local b = self.minimapButton
    if not b then return end
    local s = ns.db.settings
    b:SetShown(not s.minimapHidden)
    local angle = math.rad(s.minimapAngle or 220)
    local radius = (Minimap:GetWidth() / 2) + 8
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function UI:CreateMinimapButton()
    local b = CreateFrame("Button", "ElternabendMinimapButton", Minimap)
    b:SetSize(29, 29) -- etwas kleiner als früher (32), aber noch gut zu treffen
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(ns.LOGO_SMALL)
    b.icon = icon -- unter diesem Namen suchen Oberflächen-Addons das Bild, wenn sie Minimap-Knöpfe einsammeln
    -- Hervorhebung am Bild verankert, nicht am Knopf: Oberflächen-Addons rücken das Bild in ihrer Knopfleiste ein,
    -- die Hervorhebung soll dann mitgehen und nicht als größere Scheibe über den Rand stehen
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(icon)
    hl:SetColorTexture(1, 1, 1, 0.2)
    T.Round(hl, b)

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then UI:Show("mitglieder") else UI:Toggle() end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            ns.db.settings.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
            UI:UpdateMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Elternabend", 0.95, 0.86, 0.6)
        GameTooltip:AddLine("Linksklick: Fenster öffnen", 1, 1, 1)
        GameTooltip:AddLine("Rechtsklick: Gilde", 1, 1, 1)
        GameTooltip:AddLine("Ziehen: verschieben", 0.7, 0.7, 0.7)
        local groups = ns.Groups:OpenCount()
        local notes = ns.Board:UnreadCount()
        local orders = ns.Orders:NewCount()
        local market = ns.Market:OpenRequestCount()
        if groups + notes + orders + market + ns.GuildBank:OpenCount() > 0 then GameTooltip:AddLine(" ") end
        if market > 0 then
            GameTooltip:AddLine(market == 1 and "1 Kaufwunsch im Gildenmarkt" or (market .. " Kaufwünsche im Gildenmarkt"), 0.55, 0.85, 0.50)
        end
        local bank = ns.GuildBank:OpenCount()
        if bank > 0 then
            GameTooltip:AddLine(bank == 1 and "1 offene Anfrage an die Gildenbank" or (bank .. " offene Anfragen an die Gildenbank"), 0.55, 0.85, 0.50)
        end
        if groups > 0 then
            GameTooltip:AddLine(groups == 1 and "1 offene Gruppensuche in der Gilde" or (groups .. " offene Gruppensuchen in der Gilde"), 0.95, 0.45, 0.40)
        end
        if notes > 0 then
            GameTooltip:AddLine(notes == 1 and "1 neuer Zettel an der Pinnwand" or (notes .. " neue Zettel an der Pinnwand"), 0.95, 0.80, 0.25)
        end
        if orders > 0 then
            GameTooltip:AddLine(orders == 1 and "1 neuer Herstellungsauftrag an dich" or (orders .. " neue Herstellungsaufträge an dich"), 0.55, 0.85, 0.50)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    -- Drei kleine Plaketten an drei Ecken, etwas nach außen gerückt, damit das Mondsymbol sichtbar bleibt:
    -- rot oben rechts (Gruppen), gelb oben links (Pinnwand), grün unten links (Aufträge). Unten links statt
    -- unten rechts, weil Oberflächen-Addons die Knöpfe oft untereinander am rechten Kartenrand aufreihen.
    b.badge = T.Badge(b, "rot", 13)
    b.badge:SetPoint("TOPRIGHT", 6, 6)
    b.badgeBoard = T.Badge(b, "gelb", 13)
    b.badgeBoard:SetPoint("TOPLEFT", -6, 6)
    b.badgeOrders = T.Badge(b, "gruen", 13)
    b.badgeOrders:SetPoint("BOTTOMLEFT", -6, -6)
    self.minimapButton = b
    self:UpdateMinimapButton()
    self:UpdateBadges()
end

ns:Listen("INIT", function() UI:CreateMinimapButton() end)
