-- Elternabend: Auswürfeln ohne Tippen
--
-- 1. Nachfrage beim Plündermeister: Liegt ein episches Item in der Leiche, das niemand im Raid auf der Wunschliste
--    (oder als Soft-Reserve) hat, fragt das Addon sofort „Jetzt auswürfeln?“.
-- 2. Fenster für alle: Startet eine Würfelrunde, bekommt jeder mit Addon Knöpfe für Hauptspez, Zweitspez und Passen.
--    Wer kein Addon hat, würfelt wie bisher nach der Ansage im Chat mit /roll.
--
-- Beides hängt mit Absicht an keiner Einstellung – sonst fehlt es genau dann, wenn jemand sie vergessen hat.
local _, ns = ...
local T = ns.Theme
local Loot = ns.Loot

local Prompt = {}
ns.RollPrompt = Prompt

-- Fenster zum Würfeln --------------------------------------------------------------------------------
local WIDTH = 340

local function Roll(max)
    if RandomRoll then
        RandomRoll(1, max)
    else
        ns.Print("Bitte selbst würfeln: /roll " .. max)
    end
    Prompt:Close()
end

local function Create()
    local f = CreateFrame("Frame", "ElternabendRollPrompt", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, 112)
    f:SetPoint("TOP", UIParent, "TOP", 0, -170)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    T.Backdrop(f, T.colors.navy, 0.95, 0.7)

    f.kicker = T.Text(f, "kicker")
    f.kicker:SetPoint("TOPLEFT", 14, -12)
    f.kicker:SetText("AUSWÜRFELN")
    f.timer = T.Text(f, "heading", "RIGHT")
    f.timer:SetPoint("TOPRIGHT", -14, -10)

    -- Symbol und Name; Maus darüber zeigt den Gegenstand
    local item = CreateFrame("Button", nil, f)
    item:SetPoint("TOPLEFT", 14, -30)
    item:SetPoint("RIGHT", -14, 0)
    item:SetHeight(22)
    item.icon = item:CreateTexture(nil, "ARTWORK")
    item.icon:SetSize(20, 20)
    item.icon:SetPoint("LEFT")
    item.name = T.Text(item, "body")
    item.name:SetPoint("LEFT", item.icon, "RIGHT", 6, 0)
    item.name:SetPoint("RIGHT")
    item.name:SetWordWrap(false)
    item:SetScript("OnEnter", function(self)
        if not f.round then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, f.round.link)
        GameTooltip:Show()
    end)
    item:SetScript("OnLeave", GameTooltip_Hide)
    f.item = item

    f.note = T.Text(f, "small")
    f.note:SetPoint("TOPLEFT", 14, -56)
    f.note:SetPoint("RIGHT", -14, 0)
    f.note:SetWordWrap(false)

    f.main = T.Button(f, "Hauptspez (100)", 118, "primary")
    f.main:SetPoint("BOTTOMLEFT", 14, 12)
    f.main:SetScript("OnClick", function() if f.round then Roll(f.round.ms) end end)
    f.off = T.Button(f, "Zweitspez (50)", 110)
    f.off:SetPoint("LEFT", f.main, "RIGHT", 6, 0)
    f.off:SetScript("OnClick", function() if f.round then Roll(f.round.os) end end)
    f.pass = T.Button(f, "Passen", 72)
    f.pass:SetPoint("BOTTOMRIGHT", -14, 12)
    f.pass:SetScript("OnClick", function() Prompt:Close() end)

    f:SetScript("OnUpdate", function(self)
        local left = self.round and math.ceil(self.round.endsAt - GetTime()) or 0
        if left <= 0 then Prompt:Close() return end
        if left ~= self.left then
            self.left = left
            self.timer:SetText(left)
        end
    end)
    f:Hide()
    return f
end

local NOTES = {
    tie = "Gleichstand auf der Wunschliste – du würfelst mit.",
    sr = "Deine Soft-Reserve wird ausgewürfelt.",
    mount = "Reittier – alle, die es möchten.",
    pet = "Haustier – alle, die es möchten.",
    recipe = "Nur, wenn du es sofort lernen kannst. Gilde zuerst.",
}

-- round: { link, seconds, mode = nil | "tie" | "sr" | "mount" | "pet" | "recipe", ms, os }
function Prompt:Open(round)
    local f = self.frame or Create()
    self.frame = f
    round.endsAt = GetTime() + round.seconds
    f.round, f.left = round, nil
    f.item.icon:SetTexture(ns.Rolls.ItemIcon(round.link))
    f.item.name:SetText(round.link)
    f.note:SetText(NOTES[round.mode] or "Hauptspez geht vor Zweitspez.")
    -- Zweitspez gibt es nur bei normaler Beute; sonst zählt allein der Wurf bis 100
    local single = NOTES[round.mode] ~= nil
    f.main:SetText((single and "Würfeln (%d)" or "Hauptspez (%d)"):format(round.ms))
    f.off:SetText(("Zweitspez (%d)"):format(round.os))
    f.off:SetShown(not single)
    f:Show()
end

function Prompt:Close()
    if self.frame then
        self.frame.round = nil
        self.frame:Hide()
    end
end

-- Nachfrage beim Plündermeister ------------------------------------------------------------------------
local EPIC = 4
local ASK_AGAIN = 30 * 60 -- „Später“ gilt für dieselbe Leiche; danach ist der Eintrag veraltet
local answered = {}

-- Dieselbe Leiche wiedererkennen, damit nach „Später“ nicht bei jedem Öffnen erneut gefragt wird
local function AskKey(item)
    local ok, guid
    if GetLootSourceInfo then ok, guid = pcall(GetLootSourceInfo, item.slot) end
    if not ok or type(guid) ~= "string" or ns.IsSecret(guid) then guid = "?" end
    return guid .. ":" .. item.itemId .. ":" .. (item.slot or 0)
end

-- Episch und niemand Anwesendes hat es auf der Wunschliste oder als Soft-Reserve
function Prompt.NeedsRoll(item)
    local quality = item.quality or ns.GetItemQuality(item.link)
    if not quality or quality < EPIC or ns.DKP:Active() then return false end
    return #Loot:GetPresentReservers(item.itemId) == 0 and ns.WL:Next(item.itemId) == nil
end

-- Worauf stützt sich die Frage? Ohne oder mit alter Wunschliste wäre „niemand hat es auf der Liste“ falsch.
local OLD_LIST = 12 * 3600
function Prompt.Reason(item)
    if ns.Web:LootMode() ~= "wunschliste" then return "Niemand im Raid hat es reserviert. Jetzt auswürfeln?" end
    local d = ns.WL:Data()
    if not d then
        return "|cffff9933Achtung: Es ist keine Wunschliste geladen.|r Bitte erst auf der Webseite nachsehen, wer dran ist. Trotzdem auswürfeln?"
    end
    local at = d.importedAt or 0
    local stand = date("%d.%m. %H:%M", at)
    if time() - at > OLD_LIST then
        return "|cffff9933Achtung: Die Wunschliste ist alt (geladen " .. stand .. ").|r Dort hat es niemand im Raid. Trotzdem auswürfeln?"
    end
    local capped = item and ns.WL:CappedPresent(item.itemId) or {}
    if #capped > 0 then
        return table.concat(capped, ", ") .. (#capped == 1 and " möchte" or " möchten") .. " es für den Zweitspec, "
            .. (#capped == 1 and "hat" or "haben") .. " heute aber schon ein Zweitspec-Item. Jetzt unter allen auswürfeln?"
    end
    return "Niemand im Raid hat es auf der Wunschliste (geladen " .. stand .. "). Jetzt auswürfeln?"
end

function Prompt:Ask()
    if self.asking or not ns.IsMasterLooter() or (Loot.current and Loot.current.active) then return end
    for _, item in ipairs(Loot.items) do
        local key = AskKey(item)
        local at = answered[key]
        if not (at and GetTime() - at < ASK_AGAIN) and self.NeedsRoll(item) then
            self.asking = key
            StaticPopup_Show("ELTERNABEND_ASK_ROLL", item.link, self.Reason(item), { item = item, key = key })
            return
        end
    end
end

local function Answered(data)
    if data then answered[data.key] = GetTime() end
    Prompt.asking = nil
end

StaticPopupDialogs["ELTERNABEND_ASK_ROLL"] = {
    text = "%s\n\n%s",
    button1 = "Auswürfeln",
    button2 = "Später",
    OnAccept = function(_, data)
        Answered(data)
        if data then Loot:StartRoll(data.item) end
    end,
    OnCancel = function(_, data, reason)
        -- nur ein Klick auf „Später“ zählt als Antwort
        if reason and reason ~= "clicked" then Prompt.asking = nil return end
        Answered(data)
        C_Timer.After(0.1, function() Prompt:Ask() end)
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = false,
}

local function StopAsking()
    if not Prompt.asking then return end
    Prompt.asking = nil
    if StaticPopup_Hide then StaticPopup_Hide("ELTERNABEND_ASK_ROLL") end
end

ns:On("LOOT_OPENED", function() Prompt:Ask() end) -- nach Loot:Scan (Loot.lua lädt vorher)
ns:On("LOOT_CLOSED", StopAsking)
ns:On("LOOT_SLOT_CLEARED", function()
    -- Das Item, nach dem gerade gefragt wird, ist schon weg (z. B. von Hand vergeben)
    if not Prompt.asking then return end
    for _, item in ipairs(Loot.items) do
        if AskKey(item) == Prompt.asking then return end
    end
    StopAsking()
    Prompt:Ask()
end)
-- Runde gestartet: Frage weg. Vergeben, abgebrochen oder ohne gültigen Wurf beendet: nächstes Item.
ns:Listen("ROLL_UPDATE", function()
    local cur = Loot.current
    if cur and cur.active then StopAsking() return end
    local best = cur and Loot:GetSortedRolls()[1]
    if not (best and best.valid) then Prompt:Ask() end
end)
