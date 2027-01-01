-- Elternabend: Einladung in den Schlachtzug per Knopf
--
-- Die Raidleitung klickt auf „Einladungen öffnen“. Damit ist klar, wer einlädt. Alle in der Gilde mit Addon
-- bekommen den Knopf „Einladen lassen“; wer im geladenen Raid eingeplant ist, zusätzlich ein kleines Fenster.
-- Ein Klick flüstert der Raidleitung eine Anfrage, deren Addon lädt von selbst ein:
--   eingeplant (oder kein Raid geladen und in der Gilde) → sofort
--   Ersatzbank, vielleicht, abgemeldet, nicht angemeldet → erst fragt ein Fenster die Raidleitung
-- Aus der Gruppe macht das Addon einen Schlachtzug, sobald der Erste da ist. Bis dahin passen nur fünf hinein,
-- alle weiteren warten in einer Schlange.
--
--   RINVO \t Name \t Raid \t eingeplant(0/1)   Raidleitung → Gilde bzw. Flüstern: Einladungen sind offen
--   RINVC                                     Raidleitung → Gilde: geschlossen
--   RINVQ                                     beim Einloggen → Gilde: Lädt gerade jemand ein?
--   RINVR \t Name                             Raider → Raidleitung (Flüstern): bitte einladen
--   RINVA \t Antwort                          Raidleitung → Raider: invited, wait, ask, declined, full, closed, cannot
local _, ns = ...
local T = ns.Theme

local RI = {
    leads = {},   -- wer gerade einlädt: Schlüssel -> { name, title, planned, at, state }
    queue = {},   -- Raidleitung: wartet auf einen freien Platz { name, key }
    asks = {},    -- Raidleitung: muss sie selbst entscheiden { name, key, why }
    invited = {}, -- Raidleitung: Schlüssel -> GetTime() der letzten Einladung
}
ns.RaidInvite = RI

local OPEN_TTL = 4 * 3600    -- so lange bleiben Einladungen höchstens offen
local PLAN_WINDOW = 12 * 3600 -- der geladene Raid zählt nur, wenn er ungefähr jetzt stattfindet
local INVITE_TTL = 60        -- so lange belegt eine unbeantwortete Einladung einen Platz
local ANSWER_WAIT = 20       -- Sekunden auf die Antwort der Raidleitung warten
local RAID_SIZE, PARTY_SIZE = 40, 5

local function Clean(s, max)
    s = (tostring(s or ""):gsub("[%c|]", " "))
    if #s > max then s = s:sub(1, max):gsub("[\192-\255][\128-\191]*$", "") end
    return s
end

-- Voller Name: Manche Absender kommen ohne Nachnamen an, deshalb schickt jeder seinen Namen mit.
-- Er zählt nur, wenn er zum Absender passt.
local function FullSender(sender, claimed)
    if claimed and claimed ~= "" and ns.NameKey(sender) == ns.FirstKey(sender) and ns.SameName(sender, claimed) then
        return ns.ShortName(claimed)
    end
    return ns.ShortName(sender)
end

local function GuildMember(name)
    return ns.Members and ns.Members:Find(name)
end

-- Genau dieser Charakter in meiner Gruppe? (Raid:Find nimmt auch gleiche Vornamen)
local function InMyGroup(key)
    return IsInGroup() and ns.Raid.byKey[key] ~= nil and ns.Raid.byKey[key].key == key
end

local function MayInvite()
    return not IsInGroup() or UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player")) or false
end

-- Raidleitung: öffnen und schließen -----------------------------------------------------------------
-- Gildenleitung, Offiziere, Rang „Raidleitung“ – und wer im Schlachtzug Leiter oder Assistent ist
function RI:MayOpen()
    if not ns.Info:AtHome() then return false end
    return ns.UI:IsLeader() or ns.Analysis:MaySend() or (IsInRaid() and ns.IsTrusted(ns.UnitFullName("player"))) or false
end

function RI:IsOpen()
    local o = ns.db and ns.db.raidInvite
    return o ~= nil and o.by == ns.PlayerKey() and time() - (o.at or 0) < OPEN_TTL
end

-- Der geladene Raid – aber nur, wenn er zu heute passt (sonst stünde die Aufstellung der letzten Woche da)
function RI:Plan()
    local plan = ns.db.plan
    if not plan or not next(plan.signups or {}) then return nil end
    local at = ns.Ready.ParseDate(plan.date)
    if at and math.abs(at - time()) > PLAN_WINDOW then return nil end
    return plan
end

-- Darf jemand ohne Rückfrage hinein? true oder false und der Grund
local WHY = { ersatz = "steht auf der Ersatzbank", abgemeldet = "ist abgemeldet", vielleicht = "hat „vielleicht“ angegeben" }
function RI:IsPlanned(key)
    local plan = self:Plan()
    if not plan then return true end
    local s = plan.signups[key] or plan.signups[ns.FirstKey(key) or ""]
    if not s then return false, "steht nicht in der Anmeldeliste" end
    if WHY[s.status] then return false, WHY[s.status] end
    return true
end

function RI:SendOpen(channel, target, planned)
    ns.Comm:Send("RINVO", table.concat({ ns.UnitFullName("player"), ns.db.raidInvite.title or "", planned and 1 or 0 }, "\t"),
        channel, target)
end

-- An die Gilde, und an alle Eingeplanten einzeln: bei ihnen geht das Fenster auf
function RI:Broadcast()
    self:SendOpen("GUILD")
    local plan = self:Plan()
    if not plan then return end
    local me = ns.PlayerKey()
    for key, s in pairs(plan.signups) do
        local m = not WHY[s.status] and GuildMember(s.name or key)
        if m and m.online and m.key ~= me and not InMyGroup(m.key) then self:SendOpen("WHISPER", m.name, true) end
    end
end

function RI:Open()
    if not self:MayOpen() then
        ns.Print("Einladungen öffnen kann nur die Gildenleitung, die Raidleitung oder wer den Schlachtzug leitet.")
        return
    end
    if not MayInvite() then
        ns.Print("Einladen darf nur, wer die Gruppe leitet oder im Schlachtzug Assistent ist.")
        return
    end
    for _, e in ipairs(self:Leads(true)) do
        if InMyGroup(e.key) then
            ns.Print(ns.ShortName(e.name) .. " lädt für euren Schlachtzug schon ein.")
            return
        end
    end
    local plan = self:Plan()
    ns.db.raidInvite = { by = ns.PlayerKey(), at = time(), title = plan and Clean(plan.title, 60) or "" }
    self.queue, self.asks, self.invited = {}, {}, {}
    self.wasRaid, self.convertTries = IsInRaid(), nil
    self:Broadcast()
    if plan then
        ns.Print("|cff40ff40Einladungen offen|r für „" .. (plan.title or "Raid") .. "“. Wer angemeldet ist und auf „Einladen lassen“ "
            .. "klickt, wird von selbst eingeladen. Bei allen anderen fragt dich das Addon.")
    else
        ns.Print("|cff40ff40Einladungen offen.|r " .. (ns.db.plan and "Der geladene Raid ist nicht von heute" or "Es ist kein Raid geladen")
            .. " – deshalb wird jeder aus der Gilde eingeladen, der auf „Einladen lassen“ klickt.")
    end
    self:CheckRaid()
    self:Changed()
end

function RI:Close(reason)
    if not self:IsOpen() then return end
    ns.db.raidInvite = nil
    for _, q in ipairs(self.queue) do self:Answer(q.name, "closed") end
    for _, a in ipairs(self.asks) do self:Answer(a.name, "closed") end
    self.queue, self.asks, self.invited = {}, {}, {}
    ns.Comm:Send("RINVC", nil, "GUILD")
    ns.Print("Einladungen geschlossen" .. (reason and (" – " .. reason) or "") .. ".")
    self:Changed()
end

function RI:Toggle()
    if self:IsOpen() then self:Close() else self:Open() end
end

-- Raidleitung: Anfragen bearbeiten --------------------------------------------------------------------
function RI:Answer(name, state)
    ns.Comm:SendUrgent("RINVA", state, "WHISPER", name)
end

local function Remove(list, key)
    for i = #list, 1, -1 do
        if list[i].key == key then table.remove(list, i) end
    end
end

ns.Comm.handlers.RINVR = function(sender, parts, channel)
    if channel ~= "WHISPER" then return end
    local name = FullSender(sender, parts[2])
    local key = ns.NameKey(name)
    if not key then return end
    local member = GuildMember(name)
    if member then name = member.name end
    if not RI:IsOpen() then return RI:Answer(name, "closed") end
    if InMyGroup(key) then return end
    if not MayInvite() then return RI:Answer(name, "cannot") end
    local planned, why = RI:IsPlanned(key)
    if not member then planned, why = false, "ist nicht in der Gilde" end
    if planned or (RI.allowed and RI.allowed[key] == ns.db.raidInvite.at) then return RI:Enqueue(name, key) end
    RI:Answer(name, "ask")
    for _, a in ipairs(RI.asks) do
        if a.key == key then return end -- fragt nur noch einmal nach
    end
    table.insert(RI.asks, { name = name, key = key, why = why })
    ns.Print(ns.ShortName(name) .. " möchte in den Raid, " .. why .. ".")
    if not InCombatLockdown() then ns.Sound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master", true) end
    RI:Changed()
end

-- Antwort der Raidleitung im Fenster
function RI:Decide(yes)
    local a = table.remove(self.asks, 1)
    if a then
        if yes then
            -- gemerkt, solange die Einladungen offen sind: nach einem Verbindungsabbruch nicht noch einmal fragen
            self.allowed = self.allowed or {}
            self.allowed[a.key] = ns.db.raidInvite and ns.db.raidInvite.at
            self:Enqueue(a.name, a.key)
        else
            self:Answer(a.name, "declined")
        end
    end
    self:Changed()
end

function RI:Enqueue(name, key)
    Remove(self.queue, key)
    table.insert(self.queue, { name = name, key = key })
    self:Process()
    for _, q in ipairs(self.queue) do
        if q.key == key then self:Answer(name, "wait") end
    end
end

-- Freie Plätze: offene Einladungen zählen mit
function RI:Room()
    local pending, now = 0, GetTime()
    for key, at in pairs(self.invited) do
        if InMyGroup(key) or now - at > INVITE_TTL then self.invited[key] = nil else pending = pending + 1 end
    end
    return (IsInRaid() and RAID_SIZE or PARTY_SIZE) - math.max(1, GetNumGroupMembers()) - pending
end

local function Invite(name)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    RI.lastInvite = { name = name, at = GetTime() }
    invite(name)
end

function RI:Process()
    if not self:IsOpen() then return end
    self:CheckRaid()
    if #self.queue > 0 and MayInvite() then
        local room = self:Room()
        if IsInRaid() and GetNumGroupMembers() >= RAID_SIZE then
            for _, q in ipairs(self.queue) do self:Answer(q.name, "full") end
            self.queue = {}
        end
        while room > 0 and #self.queue > 0 do
            local q = table.remove(self.queue, 1)
            -- Wer neu anfragt, hat noch eine alte Einladung offen: die zählt dann nur einmal
            if not self.invited[q.key] then room = room - 1 end
            self.invited[q.key] = GetTime()
            if ns.db.settings.inviteNeedsInput then
                ns.OnNextInput(function() Invite(q.name) end)
            else
                Invite(q.name)
            end
            self:Answer(q.name, "invited")
        end
    end
    if #self.queue > 0 and not self.waiting then
        self.waiting = true
        C_Timer.After(3, function()
            RI.waiting = false
            RI:Process()
        end)
    end
end

-- Blockiert das Spiel eine Einladung aus dem Hintergrund, geht sie mit dem nächsten Tastendruck oder Klick raus
-- (wie ns.SendChat in Core.lua)
pcall(ns.On, ns, "ADDON_ACTION_BLOCKED", function(addon, func)
    if addon ~= "Elternabend" or type(func) ~= "string" or not func:find("InviteUnit", 1, true) then return end
    if ns.db then ns.db.settings.inviteNeedsInput = true end
    local last = RI.lastInvite
    RI.lastInvite = nil
    if last and GetTime() - last.at < 2 then ns.OnNextInput(function() Invite(last.name) end) end
end)

-- Aus der Gruppe einen Schlachtzug machen, sobald jemand da ist – aber nicht, solange sie in einem Dungeon ist.
-- Zuerst sofort. Lässt das Spiel das ohne Eingabe nicht zu, geht es mit dem nächsten Tastendruck oder Klick,
-- und die Raidleitung sieht ein Fenster mit dem Knopf „Schlachtzug bilden“ (wer gerade nichts drückt, wartet sonst).
function RI:CanConvert()
    if not self:IsOpen() or not IsInGroup() or IsInRaid() or not UnitIsGroupLeader("player") then return false end
    local _, kind = IsInInstance()
    return kind ~= "party" and GetNumGroupMembers() >= 2
end

local CONVERT_TRIES = 5
local function Convert()
    if not RI:CanConvert() then return end
    local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
    convert()
end

function RI:CheckRaid()
    if IsInRaid() then self.convertTries = nil end
    if self.converting or not self:CanConvert() then return end
    self.convertTries = (self.convertTries or 0) + 1
    if self.convertTries > CONVERT_TRIES then
        if self.convertTries == CONVERT_TRIES + 1 then
            ns.Print("|cffffb35aDie Gruppe ließ sich nicht umwandeln.|r Bitte von Hand in einen Schlachtzug umwandeln, danach lädt das Addon weiter ein.")
        end
        return
    end
    self.converting = true
    local function Done()
        C_Timer.After(1.5, function()
            RI.converting = false
            RI:Process()
            RI:Changed()
        end)
    end
    if self.convertTries == 1 and not ns.db.settings.convertNeedsInput then
        Convert()
        Done()
    else
        ns.OnNextInput(function()
            Convert()
            Done()
        end)
        self:Changed()
    end
end

-- Wartet die Umwandlung gerade auf eine Eingabe der Raidleitung?
function RI:NeedsClick()
    return self:CanConvert() and ((self.convertTries or 0) > 1 or ns.db.settings.convertNeedsInput == true)
end

pcall(ns.On, ns, "ADDON_ACTION_BLOCKED", function(addon, func)
    if addon ~= "Elternabend" or type(func) ~= "string" or not func:find("ConvertToRaid", 1, true) then return end
    if ns.db then ns.db.settings.convertNeedsInput = true end
end)

-- Raider: wer lädt ein? ---------------------------------------------------------------------------------
-- Liste der Einladenden, zu denen man noch nicht gehört; eingeplante Raids zuerst. all = auch die eigene Gruppe
function RI:Leads(all)
    local list = {}
    for key, e in pairs(self.leads) do
        local m = GuildMember(e.name)
        -- Die Gildenliste hinkt etwas hinterher: „offline“ zählt erst nach einer Minute
        local gone = m and not m.online and time() - e.at > 60
        if time() - e.at > OPEN_TTL then
            self.leads[key] = nil
        elseif not gone and (all or not InMyGroup(key)) then
            table.insert(list, e)
        end
    end
    table.sort(list, function(a, b)
        if a.planned ~= b.planned then return a.planned end
        if a.at ~= b.at then return a.at > b.at end
        return a.key < b.key
    end)
    return list
end

local function RaidLabel(e)
    return e.title ~= "" and ("„" .. e.title .. "“") or "den Raid"
end

-- Bescheid geben: Eingeplante bekommen das Fenster, alle anderen eine Zeile im Chat
function RI:Notify(e)
    if self.leads[e.key] ~= e or InMyGroup(e.key) then return end
    if e.planned and not e.shown and ns.Opt("raidInvite") and not IsInGroup() then
        e.shown, e.told = true, true
        self.window = true
        ns.Sound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master", true)
    elseif not e.told then
        e.told = true
        ns.Print(ns.ShortName(e.name) .. " lädt für " .. RaidLabel(e) .. " ein. Mitkommen: /ea einladung oder Raid » Übersicht » „Einladen lassen“.")
    end
    self:Changed()
end

ns.Comm.handlers.RINVO = function(sender, parts, channel)
    if not ns.Info:AtHome() then return end
    local name = FullSender(sender, parts[2])
    local key = ns.NameKey(name)
    local member = GuildMember(name)
    if not key or not (channel == "GUILD" or member) then return end
    if member then name = member.name end
    local e = RI.leads[key]
    if not e then
        e = { key = key, planned = false }
        RI.leads[key] = e
    end
    e.name, e.title, e.at = name, Clean(parts[3], 60), time()
    if parts[4] == "1" then e.planned = true end
    if e.planned then
        RI:Notify(e)
    else
        -- Die Nachricht an die Eingeplanten kommt einzeln hinterher: kurz warten, sonst stünde beides da
        C_Timer.After(20, function() RI:Notify(e) end)
    end
    RI:Changed()
end

ns.Comm.handlers.RINVC = function(sender, parts)
    local key = ns.NameKey(sender)
    for k, e in pairs(RI.leads) do
        if k == key or ns.SameName(e.name, sender) then RI.leads[k] = nil end
    end
    RI:Changed()
end

-- Jemand hat sich gerade eingeloggt und fragt nach
ns.Comm.handlers.RINVQ = function(sender, parts)
    if not RI:IsOpen() then return end
    local name = FullSender(sender, parts[2])
    local key = ns.NameKey(name)
    if not key or InMyGroup(key) then return end
    RI:SendOpen("WHISPER", name, RI:Plan() ~= nil and RI:IsPlanned(key))
end

function RI:Request(e)
    if not e then
        local list = self:Leads()
        if #list == 0 then
            ns.Print("Gerade lädt niemand für einen Raid ein.")
            return
        end
        -- Zwei Raids gleichzeitig: erst auswählen – außer man ist nur in einem davon eingeplant
        if #list > 1 and list[1].planned == list[2].planned then
            self.window = true
            self:Changed()
            return
        end
        e = list[1]
    end
    if IsInGroup() then
        ns.Print("Du bist noch in einer Gruppe. Bitte erst die Gruppe verlassen, dann nochmal klicken.")
        return
    end
    if e.state == "sending" then return end
    e.state = "sending"
    local stamp = GetTime()
    e.asked = stamp
    ns.Comm:SendUrgent("RINVR", ns.UnitFullName("player"), "WHISPER", e.name)
    C_Timer.After(ANSWER_WAIT, function()
        if e.state == "sending" and e.asked == stamp then
            e.state = nil
            ns.Print("Keine Antwort von " .. ns.ShortName(e.name) .. ". Bitte gleich nochmal klicken oder kurz anflüstern.")
            RI:Changed()
        end
    end)
    self:Changed()
end

local ANSWERS = {
    invited = "%s hat dich eingeladen. Einfach annehmen!",
    wait = "Du stehst auf der Liste von %s. Die Einladung kommt, sobald ein Platz frei ist.",
    ask = "%s ist gefragt, ob du mitkannst, denn du bist für diesen Raid nicht fest eingeplant.",
    declined = "%s kann dich diesmal leider nicht mitnehmen.",
    full = "Der Schlachtzug von %s ist voll.",
    closed = "%s lädt gerade nicht mehr ein.",
    cannot = "%s darf in der Gruppe gerade nicht einladen. Bitte kurz Bescheid sagen.",
}
ns.Comm.handlers.RINVA = function(sender, parts)
    local state = parts[2]
    if not ANSWERS[state or ""] then return end
    for key, e in pairs(RI.leads) do
        if e.asked and ns.SameName(e.name, sender) then
            e.state = state
            ns.Print(string.format(ANSWERS[state], ns.ShortName(e.name)))
            if state == "closed" then RI.leads[key] = nil end
        end
    end
    RI:Changed()
end

-- Knopf in Raid » Übersicht und auf der Startseite: Beschriftung oder nil (kein Knopf)
function RI:ButtonText()
    if self:IsOpen() then return "Einladungen schließen" end
    if #self:Leads() > 0 and not IsInGroup() then return "Einladen lassen" end
    if self:MayOpen() and MayInvite() then return "Einladungen öffnen" end
end

function RI:Click()
    if not self:IsOpen() and #self:Leads() > 0 and not IsInGroup() then self:Request() else self:Toggle() end
end

-- Fenster -------------------------------------------------------------------------------------------------
local ROWS = 3
local W = 400

local function NewWindow(name, y)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(W, 100)
    f:SetPoint("TOP", 0, y)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    T.Backdrop(f, T.colors.navy, 0.94, 0.7)
    f.kicker = T.Text(f, "kicker")
    f.kicker:SetPoint("TOPLEFT", 16, -12)
    return f
end

local STATE_TEXT = { sending = "Anfrage läuft …", invited = "Einladung ist da, bitte annehmen", wait = "Du stehst auf der Warteliste",
    ask = "Die Raidleitung entscheidet", declined = "Diesmal leider nicht", full = "Schlachtzug ist voll",
    cannot = "Kann gerade nicht einladen" }

-- Raider: „Beta Lux lädt für … ein“ mit Knopf
function RI:CreateRaiderFrame()
    local f = NewWindow("ElternabendRaidEinladung", -190)
    f.kicker:SetText("RAID-EINLADUNG")
    f.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(W - 32, 38)
        row:SetPoint("TOPLEFT", 16, -32 - (i - 1) * 42)
        row.name = T.Text(row, "body")
        row.name:SetPoint("TOPLEFT", 0, -2)
        row.name:SetWidth(W - 32 - 142)
        row.name:SetWordWrap(false)
        row.info = T.Text(row, "muted")
        row.info:SetPoint("TOPLEFT", 0, -20)
        row.info:SetWidth(W - 32 - 142)
        row.info:SetWordWrap(false)
        row.btn = T.Button(row, "Einladen lassen", 132, "primary")
        row.btn:SetPoint("RIGHT", 0, 0)
        row.btn:SetScript("OnClick", function() RI:Request(row.entry) end)
        f.rows[i] = row
    end
    f.close = T.Button(f, "Später", 70)
    f.close:SetHeight(20)
    f.close:SetPoint("BOTTOMRIGHT", -16, 10)
    f.close:SetScript("OnClick", function()
        RI.window = false
        f:Hide()
    end)
    self.raiderFrame = f
    return f
end

function RI:UpdateRaiderFrame()
    local list = self.window and not IsInGroup() and self:Leads() or {}
    if #list == 0 then
        if self.raiderFrame then self.raiderFrame:Hide() end
        return
    end
    local f = self.raiderFrame or self:CreateRaiderFrame()
    for i, row in ipairs(f.rows) do
        local e = list[i]
        row:SetShown(e ~= nil)
        row.entry = e
        if e then
            row.name:SetText(T.Hex("goldBright", ns.ShortName(e.name)) .. " lädt ein")
            row.info:SetText(STATE_TEXT[e.state or ""] or (e.title ~= "" and e.title or "Raid"))
            row.btn:SetEnabled(e.state ~= "sending")
            row.btn:SetText(e.asked and e.state ~= "sending" and "Nochmal anfragen" or "Einladen lassen")
        end
    end
    f:SetHeight(32 + math.min(#list, ROWS) * 42 + 36)
    f:Show()
end

-- Raidleitung: „X möchte in den Raid, steht aber nicht in der Anmeldeliste“
function RI:CreateLeadFrame()
    local f = NewWindow("ElternabendRaidAnfrage", -190)
    f.name = T.Text(f, "body")
    f.name:SetPoint("TOPLEFT", 16, -32)
    f.name:SetWidth(W - 32)
    f.name:SetWordWrap(false)
    f.info = T.Text(f, "muted")
    f.info:SetPoint("TOPLEFT", 16, -52)
    f.info:SetWidth(W - 32)
    f.info:SetWordWrap(false)
    f.yes = T.Button(f, "Einladen", 120, "primary")
    f.yes:SetPoint("BOTTOMLEFT", 16, 12)
    f.yes:SetScript("OnClick", function()
        if RI.asks[1] then RI:Decide(true) else Convert() end
    end)
    f.no = T.Button(f, "Ablehnen", 100)
    f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)
    f.no:SetScript("OnClick", function() RI:Decide(false) end)
    f:SetHeight(116)
    self.leadFrame = f
    return f
end

function RI:UpdateLeadFrame()
    local a = self.asks[1]
    if not a and not self:NeedsClick() then
        if self.leadFrame then self.leadFrame:Hide() end
        return
    end
    local f = self.leadFrame or self:CreateLeadFrame()
    f.no:SetShown(a ~= nil)
    f.yes:SetWidth(a and 120 or 170)
    f.yes:SetText(a and "Einladen" or "Schlachtzug bilden")
    if not a then
        f.kicker:SetText("RAID-EINLADUNG")
        f.name:SetText(T.Hex("goldBright", "Die Gruppe ist noch kein Schlachtzug"))
        f.info:SetText("Ein Klick, und das Addon lädt alle weiteren ein.")
        f:Show()
        return
    end
    local m = GuildMember(a.name)
    f.kicker:SetText("RAID-ANFRAGE" .. (#self.asks > 1 and ("  ·  noch " .. (#self.asks - 1) .. " weitere") or ""))
    f.name:SetText(T.Hex("goldBright", ns.ShortName(a.name)) .. " möchte mitkommen")
    f.info:SetText((m and m.class and (m.class .. " " .. (m.level or "") .. ", ") or "") .. a.why)
    f:Show()
end

function RI:Changed()
    self:UpdateRaiderFrame()
    self:UpdateLeadFrame()
    ns:Fire("RAIDINVITE_UPDATE")
end

-- Ereignisse ------------------------------------------------------------------------------------------------
ns:On("GROUP_ROSTER_UPDATE", function()
    if RI:IsOpen() then
        if IsInRaid() then RI.wasRaid = true end
        for i = #RI.asks, 1, -1 do
            if InMyGroup(RI.asks[i].key) then table.remove(RI.asks, i) end
        end
        for i = #RI.queue, 1, -1 do
            if InMyGroup(RI.queue[i].key) then table.remove(RI.queue, i) end
        end
        RI:Process()
    end
    -- Im Schlachtzug angekommen: Anfrage erledigt (nach einem Verbindungsabbruch geht der Knopf wieder)
    for key, e in pairs(RI.leads) do
        if InMyGroup(key) then
            e.state, e.asked = nil, nil
            RI.window = false
        end
    end
    RI:Changed()
end)

-- Schlachtzug verlassen: Einladungen von selbst schließen
ns:On("GROUP_LEFT", function()
    C_Timer.After(2, function()
        if RI:IsOpen() and RI.wasRaid and not IsInGroup() then RI:Close("du hast den Schlachtzug verlassen") end
    end)
end)

ns:On("PLAYER_LOGIN", function()
    C_Timer.After(12 + math.random() * 6, function()
        if not ns.Info:AtHome() then return end
        if RI:IsOpen() then
            -- nach /reload oder Neustart: weiter offen, alle bekommen es noch einmal
            RI.wasRaid = IsInRaid()
            RI:Broadcast()
            RI:CheckRaid()
            ns.Print("Deine Raid-Einladungen sind noch offen. Schließen: /ea einladungen")
        end
        ns.Comm:Send("RINVQ", ns.UnitFullName("player"), "GUILD")
    end)
end)
