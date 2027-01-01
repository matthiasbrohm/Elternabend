-- Elternabend Raid: Plündermeister (Beute erkennen, Würfelrunden, Vergabe, Verlauf)
local _, ns = ...

local Loot = { items = {}, current = nil }
ns.Loot = Loot

-- Plündermethode (verschiedene APIs je nach Classic-Version) -----------
function ns.GetLootMethod()
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local method, partyID, raidID = C_PartyInfo.GetLootMethod()
        if type(method) == "number" then
            local ml = (Enum and Enum.LootMethod and (Enum.LootMethod.Masterlooter or Enum.LootMethod.MasterLooter)) or 2
            method = method == ml and "master" or tostring(method)
        end
        return method, partyID, raidID
    end
    if GetLootMethod then return GetLootMethod() end
end

-- Plündermethode setzen (nur die Gruppenleitung darf das). Liefert true, wenn der Client es kann.
local function LootEnum(...)
    local e = Enum and Enum.LootMethod
    if not e then return nil end
    for i = 1, select("#", ...) do
        local v = e[select(i, ...)]
        if v ~= nil then return v end
    end
end

-- Plündermeister: name = vollständiger Name (oder nil = man selbst), Schwelle Selten (blau)
function ns.SetMasterLooter(name)
    name = name or ns.UnitFullName("player")
    local ok = false
    if C_PartyInfo and C_PartyInfo.SetLootMethod and LootEnum("Masterlooter", "MasterLooter") then
        C_PartyInfo.SetLootMethod(LootEnum("Masterlooter", "MasterLooter"), name)
        ok = true
    elseif SetLootMethod then
        SetLootMethod("master", name)
        ok = true
    end
    if ok then
        -- Die Schwelle lässt das Spiel erst nach dem Wechsel zu – kurz warten
        C_Timer.After(1, function()
            if C_PartyInfo and C_PartyInfo.SetLootThreshold then C_PartyInfo.SetLootThreshold(2)
            elseif SetLootThreshold then SetLootThreshold(2) end
        end)
    end
    return ok
end

-- Zurück auf „Als Gruppe plündern“ (nach dem Raid)
function ns.SetGroupLoot()
    if C_PartyInfo and C_PartyInfo.SetLootMethod and LootEnum("Group") then
        C_PartyInfo.SetLootMethod(LootEnum("Group"))
        return true
    elseif SetLootMethod then
        SetLootMethod("group")
        return true
    end
    return false
end

ns:On("PARTY_LOOT_METHOD_CHANGED", function()
    ns:Fire("LOOT_UPDATE")
    C_Timer.After(1, function() Loot:MethodHint() end)
end)

-- Hinweis an die Raidleitung: Im Raid gilt die Wunschliste, geplündert wird aber nach Blizzard-Regeln
-- (Bedarf/Gier). Dann hakt das Addon nichts ab und zählt keine Würfe. Höchstens alle 10 Minuten.
local HINT_GAP = 10 * 60
function Loot:MethodHint(force)
    if not IsInRaid() or not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return false end
    if not (ns.db.plan or ns.WL:Data()) or ns.Web:LootMode() ~= "wunschliste" then return false end
    if ns.GetLootMethod() == "master" then return false end
    local now = GetTime()
    if not force and self.hintAt and now - self.hintAt < HINT_GAP then return false end
    self.hintAt = now
    ns.Print("|cffff9933Im Raid gilt die Wunschliste, geplündert wird aber mit Bedarf/Gier.|r Dann hakt das Addon nichts ab "
        .. "und zählt keine Würfe. " .. (UnitIsGroupLeader("player")
            and "Unter Raid » Beute „Plündermeister einrichten“ klicken."
            or "Die Gruppenleitung kann unter Raid » Beute „Plündermeister einrichten“ klicken."))
    return true
end
-- Ein Item geht an Bedarf/Gier, obwohl die Wunschliste gilt
pcall(ns.On, ns, "START_LOOT_ROLL", function() Loot:MethodHint() end)
-- Beim Betreten einer Raid-Instanz einmal prüfen
ns:On("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(5, function()
        local inInstance, kind = IsInInstance()
        if inInstance and kind == "raid" then Loot:MethodHint() end
    end)
end)

-- Kann der Client Beute direkt per Plündermeister zuteilen?
function ns.CanGiveMasterLoot()
    return GiveMasterLoot ~= nil and GetMasterLootCandidate ~= nil and ns.IsMasterLooter()
end

function ns.IsMasterLooter()
    local method, partyID, raidID = ns.GetLootMethod()
    if method ~= "master" then return false end
    if IsInRaid() then
        return raidID ~= nil and UnitIsUnit("raid" .. raidID, "player")
    end
    return partyID == 0
end

-- Würfelergebnisse aus dem Systemchat lesen (funktioniert in jeder Sprache)
local rollPattern
local function GetRollPattern()
    if not rollPattern then
        local fmt = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
        fmt = fmt:gsub("%%%d%$", "%%")
        fmt = fmt:gsub("([%(%)%.%-%+%[%]%*%?%^%$])", "%%%1")
        fmt = fmt:gsub("%%s", "(.+)")
        fmt = fmt:gsub("%%d", "(%%d+)")
        rollPattern = "^" .. fmt .. "$"
    end
    return rollPattern
end

-- Beute im Plündern-Fenster ------------------------------------------
function Loot:Scan()
    wipe(self.items)
    if ns.IsMasterLooter() then
        local minQuality = ns.db.settings.minQuality
        for slot = 1, GetNumLootItems() do
            local link = GetLootSlotLink(slot)
            local itemId = ns.ItemIDFromLink(link)
            if itemId then
                -- Qualität aus dem Plündern-Fenster: die kennt das Spiel immer. GetItemInfo ist beim ersten Mal
                -- oft noch leer (Item nicht im Zwischenspeicher) – dann fehlte das Item unter Beute.
                local quality = Loot.SlotQuality(slot) or ns.GetItemQuality(link)
                if quality == nil or quality >= minQuality or #ns.SR:GetReservers(itemId) > 0 or #ns.WL:Prio(itemId) > 0 then
                    table.insert(self.items, { slot = slot, link = link, itemId = itemId, quality = quality })
                end
            end
        end
        if #self.items > 0 and ns.db.settings.autoOpenLoot then ns.UI:Show("loot") end
    end
    ns:Fire("LOOT_UPDATE")
end

-- Qualität eines Plündern-Platzes (GetLootSlotInfo: Symbol, Name, Menge, Währung, Qualität, …)
function Loot.SlotQuality(slot)
    if not GetLootSlotInfo then return nil end
    local ok, _, _, _, _, quality = pcall(GetLootSlotInfo, slot)
    if ok and type(quality) == "number" and not ns.IsSecret(quality) then return quality end
end

function Loot:FindSlot(itemId, preferredSlot)
    if preferredSlot and ns.ItemIDFromLink(GetLootSlotLink(preferredSlot)) == itemId then
        return preferredSlot
    end
    for slot = 1, GetNumLootItems() do
        if ns.ItemIDFromLink(GetLootSlotLink(slot)) == itemId then return slot end
    end
end

function Loot:FindCandidate(slot, key)
    for i = 1, 40 do
        local candidate = GetMasterLootCandidate(slot, i)
        if candidate and ns.SameName(candidate, key) then return i end
    end
end

-- SR-Spieler, die gerade in der Gruppe sind
function Loot:GetPresentReservers(itemId)
    local present = {}
    for _, n in ipairs(ns.SR:GetReserverNames(itemId)) do
        if ns.Raid:IsMember(n.key) and not n.won then table.insert(present, n) end
    end
    return present
end

-- Was für ein Item? "mount", "pet", "recipe" oder nil (Ausrüstung und alles andere).
-- Laut Lootregeln stehen Mounts, Haustiere und Rezepte nicht auf der Wunschliste und werden anders ausgewürfelt:
-- Mounts und Haustiere /roll 100 unter allen Interessenten (auch Gäste), Rezepte /roll 100 nur unter denen, die
-- es sofort lernen können – Gildenmitglieder zuerst.
function Loot.ItemKind(itemId)
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info or not itemId then return nil end
    local ok, _, _, _, _, _, classID, subclassID = pcall(info, itemId)
    if not ok or type(classID) ~= "number" then return nil end
    if classID == 9 then return "recipe" end         -- Rezept
    if classID == 17 then return "pet" end           -- Kampfhaustier
    if classID == 15 then                             -- Verschiedenes
        if subclassID == 5 then return "mount" end
        if subclassID == 2 then return "pet" end
    end
    return nil
end
Loot.KIND_LABEL = { mount = "Reittier", pet = "Haustier", recipe = "Rezept" }

-- Gast = nicht in der Gilde (nur wenn die Gildenliste bekannt ist)
local function IsGuest(name)
    local M = ns.Members
    if not M or not M.list or #M.list == 0 then return false end
    return M:Find(name) == nil
end

-- Würfelrunde ------------------------------------------------------------
local function NewRound(item)
    return { itemId = item.itemId, link = item.link, slot = item.slot, rolls = {}, order = 0 }
end

-- Runde an alle melden: Wer das Addon hat, bekommt ein Fenster mit Knöpfen (RollPrompt.lua).
-- ROLL: Link \t Sekunden \t Namen (nur Gleichstand) \t Art \t Hauptspez \t Zweitspez – ältere Versionen lesen nur den Anfang
function Loot:SendRoll(cur, mode, names)
    local s = ns.db.settings
    ns.Comm:Send("ROLL", table.concat({ cur.link, s.rollTime, names and table.concat(names, ",") or "", mode or "",
        s.msMax, s.osMax }, "\t"))
    -- Das eigene Fenster sofort öffnen (klappt auch ohne Gruppe, zum Ausprobieren)
    local me = ns.PlayerKey()
    if (mode == "tie" and not cur.tie[me]) or (mode == "sr" and not ns.SR:HasReserved(cur.itemId, me)) then return end
    ns.RollPrompt:Open({ link = cur.link, seconds = s.rollTime, mode = mode, ms = s.msMax, os = s.osMax })
end

-- opts.tie: Gleichstand auf der Wunschliste – nur diese Spieler würfeln ({ { name, key }, … }, aus WL:Next)
function Loot:StartRoll(item, opts)
    if self.current and self.current.active then
        ns.Print("Es läuft bereits eine Würfelrunde.")
        return
    end
    local s = ns.db.settings
    local cur = NewRound(item)
    local reservers = self:GetPresentReservers(item.itemId)
    cur.active = true
    cur.hasSR = #reservers > 0
    cur.duration = s.rollTime
    cur.endsAt = GetTime() + s.rollTime
    self.current = cur

    local msg
    if opts and opts.tie then
        -- Gleichstand: gleicher Listenplatz, gleich lange eingetragen – nur die Betroffenen würfeln, der höchste Wurf gewinnt
        cur.hasSR = false
        cur.tie = {}
        local names, full = {}, {}
        for _, q in ipairs(opts.tie) do
            cur.tie[q.key] = true
            table.insert(names, ns.ShortName(q.name))
            table.insert(full, q.name)
        end
        msg = string.format("%s – Gleichstand auf der Wunschliste: %s – nur ihr /roll %d (%ds)",
            item.link, table.concat(names, ", "), s.msMax, s.rollTime)
        ns.Announce(msg, true)
        self:SendRoll(cur, "tie", full)
        self.lastCount = nil
        self.ticker = C_Timer.NewTicker(0.5, function() Loot:Tick() end)
        ns:Fire("ROLL_UPDATE")
        return
    elseif ns.DKP:Active() then
        -- DKP-Raid: verdeckte Bieterrunde statt Würfeln (siehe DKP.lua)
        cur.dkp, cur.hasSR = true, false
        cur.min = ns.DKP:Min()
        msg = string.format("%s – Bieterrunde (DKP): /ea biete <Zahl> oder „biete <Zahl>“ an %s flüstern, mind. %d (%ds)",
            item.link, ns.ShortName(ns.UnitFullName("player")), cur.min, s.rollTime)
        ns.Announce(msg, true)
        ns.Comm:SendUrgent("BIDOPEN", item.link .. "\t" .. s.rollTime .. "\t" .. cur.min)
        self.lastCount = nil
        self.ticker = C_Timer.NewTicker(0.5, function() Loot:Tick() end)
        ns:Fire("ROLL_UPDATE")
        return
    elseif cur.hasSR then
        local names = {}
        for _, n in ipairs(reservers) do table.insert(names, n.label) end
        msg = string.format("%s – SR: %s – nur SR-Spieler /roll %d (%ds)", item.link, table.concat(names, ", "), s.msMax, s.rollTime)
        if #msg > 250 then
            msg = string.format("%s – %d SR-Spieler – /roll %d (%ds)", item.link, #names, s.msMax, s.rollTime)
        end
    else
        cur.kind = Loot.ItemKind(item.itemId)
        if cur.kind == "mount" or cur.kind == "pet" then
            msg = string.format("%s – %s: alle, die es möchten, /roll %d (%ds)", item.link, Loot.KIND_LABEL[cur.kind], s.msMax, s.rollTime)
        elseif cur.kind == "recipe" then
            msg = string.format("%s – Rezept: nur wer es sofort lernen kann, /roll %d – Gilde zuerst (%ds)", item.link, s.msMax, s.rollTime)
        else
            msg = string.format("%s – Hauptspez /roll %d, Zweitspez /roll %d (%ds)", item.link, s.msMax, s.osMax, s.rollTime)
            local extra = " – wer heute schon Beute bekommen hat, kommt danach"
            if ns.WL:AnyoneHadLoot() and #msg + #extra <= 250 then msg = msg .. extra end
        end
    end
    ns.Announce(msg, true)
    self:SendRoll(cur, cur.hasSR and "sr" or cur.kind)

    self.lastCount = nil
    self.ticker = C_Timer.NewTicker(0.5, function() Loot:Tick() end)
    ns:Fire("ROLL_UPDATE")
end

function Loot:Tick()
    local cur = self.current
    if not cur or not cur.active then return end
    local left = math.ceil(cur.endsAt - GetTime())
    if left <= 0 then
        self:EndRoll()
        return
    end
    if (left == 5 or left <= 3) and self.lastCount ~= left then
        self.lastCount = left
        ns.Announce(left .. "…")
    end
end

function Loot:GetSortedRolls()
    local list = {}
    local cur = self.current
    if not cur then return list end
    local s = ns.db.settings
    for _, r in pairs(cur.rolls) do
        local tier, label
        if cur.dkp then
            tier, label = r.bid and 1 or 9, r.bid and "DKP" or "ungültig"
        elseif cur.tie then
            -- Gleichstand: nur die Betroffenen mit /roll 100 zählen
            if not cur.tie[r.key] then
                tier, label = 9, "nicht dabei"
            elseif r.min ~= 1 or r.max ~= s.msMax then
                tier, label = 9, "ungültig"
            else
                tier, label = 1, "Wunschliste"
            end
        elseif r.min ~= 1 then
            tier, label = 9, "ungültig"
        elseif r.max == s.msMax then
            if r.sr and cur.hasSR and s.srPriority then
                tier, label = 1, "SR"
            elseif cur.kind == "recipe" and IsGuest(r.name) then
                tier, label = 4, "Gast" -- Rezepte: Gildenmitglieder zuerst
            else
                tier, label = 2, cur.kind and Loot.KIND_LABEL[cur.kind] or "MS"
            end
        elseif r.max == s.osMax then
            tier, label = 3, "OS/Twink"
        else
            tier, label = 9, "ungültig"
        end
        -- Hauptspec vor Zweitspec; innerhalb davon zuerst, wer heute noch nichts bekommen hat, dann der höchste Wurf.
        -- Höchstens ein Zweitspec-Item pro Abend: Wer schon eins hat, kommt hinter alle anderen Würfe. Das gilt auch für
        -- einen Wurf bis 100, wenn das Item laut Wunschliste nur für den Zweitspec ist.
        r.capped, r.had = false, false
        if not cur.dkp and not cur.tie and not cur.kind and (tier == 2 or tier == 3) then
            if ns.WL:HadOffspec(r.key) and (tier == 3 or ns.WL:IsOff(cur.itemId, r.key)) then
                tier, label, r.capped = 4, "OS/Twink", true
            elseif ns.WL:HadLoot(r.key) then
                tier, r.had = tier + 0.5, true
            end
        end
        r.tier, r.label, r.valid = tier, label, tier < 9
        table.insert(list, r)
    end
    table.sort(list, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.roll ~= b.roll then return a.roll > b.roll end
        return a.order < b.order
    end)
    return list
end

function Loot:EndRoll(silent)
    local cur = self.current
    if not cur or not cur.active then return end
    cur.active = false
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
    if cur.dkp then
        ns.Comm:SendUrgent("BIDEND")
    else
        ns.RollPrompt:Close()
        ns.Comm:Send("ROLLEND") -- nicht eilig: darf ROLL in der Warteschlange nicht überholen
    end
    if not silent then
        local sorted = self:GetSortedRolls()
        local w, second = sorted[1], sorted[2]
        if cur.dkp then
            if not w or not w.valid then
                ns.Announce("Keine Gebote für " .. cur.link)
            elseif second and second.valid and second.roll == w.roll then
                ns.Announce(string.format("Gleichstand für %s: %s und %s bieten je %d DKP – die Leitung entscheidet.",
                    cur.link, ns.ShortName(w.name), ns.ShortName(second.name), w.roll))
            else
                ns.Announce(string.format("Höchstes Gebot für %s: %s (%d DKP)", cur.link, ns.ShortName(w.name), w.roll))
            end
        elseif not w or not w.valid then
            ns.Announce("Keine gültigen Würfe für " .. cur.link)
        elseif second and second.valid and second.tier == w.tier and second.roll == w.roll then
            ns.Announce(string.format("Gleichstand für %s: %s und %s (%d) – bitte nochmal würfeln!",
                cur.link, ns.ShortName(w.name), ns.ShortName(second.name), w.roll))
        else
            ns.Announce(string.format("Höchster Wurf für %s: %s (%d, %s)", cur.link, ns.ShortName(w.name), w.roll, w.label))
        end
    end
    ns:Fire("ROLL_UPDATE")
end

function Loot:CancelRoll()
    local cur = self.current
    if not cur then return end
    if cur.active then
        self:EndRoll(true)
        ns.Announce("Würfeln abgebrochen: " .. cur.link)
    end
    self.current = nil
    ns:Fire("ROLL_UPDATE")
end

-- Beute ohne das Addon (Bedarf/Gier, Plündermeister übers Blizzard-Menü, freies Plündern) ----------
-- Solange der Raid-Bericht läuft, kommt jedes Item ab der Mindestqualität aus dem Chat in „Vergeben“ –
-- sonst fehlte es im Raid-Bericht. Was das Addon selbst vergeben hat, steht schon drin (nicht doppelt).
local QUALITY_BY_COLOR = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5, e6cc80 = 6 }
local function LinkQuality(link)
    local q = ns.GetItemQuality(link)
    if q then return q end
    local color = type(link) == "string" and link:match("^|c%x%x(%x%x%x%x%x%x)")
    return color and QUALITY_BY_COLOR[color:lower()] or nil
end

function Loot:NoteLootFromChat(r)
    if not r or (r.kind ~= "got" and r.kind ~= "won") or not r.who or not r.item then return end
    if not ns.Web:IsRunning() then return end
    local itemId = ns.ItemIDFromLink(r.item)
    if not itemId then return end
    local quality = LinkQuality(r.item)
    if not quality or quality < (ns.db.settings.minQuality or 3) then return end
    local member = ns.Raid:Find(r.who)
    local winner = member and ns.ShortName(member.name) or ns.ShortName(r.who)
    local now = time()
    for i = 1, math.min(#ns.db.history, 30) do
        local h = ns.db.history[i]
        if h.itemId == itemId and ns.SameName(h.winner, winner) and now - (h.time or 0) < 300 then return end
    end
    table.insert(ns.db.history, 1, {
        time = now, itemId = itemId, link = r.item, winner = winner,
        label = r.kind == "won" and "Bedarf/Gier" or "Plündern", zone = GetRealZoneText(),
        session = ns.db.session.id,
    })
    ns:Fire("HISTORY_UPDATE")
end
ns:On("CHAT_MSG_LOOT", function(msg) Loot:NoteLootFromChat(ns.Rolls.Parse(msg)) end)

-- Vergabe ----------------------------------------------------------------
-- Wenn das Plündern-Fenster offen ist, wird das Item direkt per Plündermeister
-- vergeben, sonst nur notiert (zum Handeln innerhalb von 2 Stunden).
function Loot:Award(name, item)
    if item then
        if self.current and self.current.active then self:EndRoll(true) end
        self.current = NewRound(item)
    end
    local cur = self.current
    if not cur or not name or strtrim(name) == "" then return end
    if cur.active then self:EndRoll(true) end

    local key = ns.NameKey(name)
    local member = ns.Raid:Find(name)
    local displayName = member and ns.ShortName(member.name) or strtrim(name)
    local viaTrade = true

    local slot = ns.CanGiveMasterLoot() and self:FindSlot(cur.itemId, cur.slot)
    if slot then
        local candidate = self:FindCandidate(slot, key)
        if not candidate then
            ns.Print(displayName .. " kann dieses Item nicht erhalten (nicht berechtigt oder nicht in der Nähe).")
            return
        end
        GiveMasterLoot(slot, candidate)
        viaTrade = false
    end

    local roll = cur.rolls[key]
    local price = cur.dkp and roll and roll.bid and roll.roll or nil
    if price then ns.DKP:Spend(displayName, price) end
    local sr = ns.SR:HasReserved(cur.itemId, key)
    if sr then ns.SR:MarkWon(cur.itemId, key) end
    -- Stand der Gewinner für dieses Item auf der Wunschliste? Dann heißt die Art „Wunschliste“ (auch im Raid-Bericht)
    local viaWishlist = false
    for _, q in ipairs(ns.WL:Prio(cur.itemId)) do
        if q.key == key then viaWishlist = true break end
    end
    ns.WL:MarkWon(cur.itemId, key, roll and roll.label)

    table.insert(ns.db.history, 1, {
        time = time(), itemId = cur.itemId, link = cur.link, winner = displayName,
        roll = roll and roll.roll, label = (roll and roll.label) or (viaWishlist and "Wunschliste") or "direkt",
        sr = sr, trade = viaTrade, zone = GetRealZoneText(),
        session = ns.Web:IsRunning() and ns.db.session.id or nil,
    })

    ns.Announce(string.format("%s erhält %s%s", displayName, cur.link, viaTrade and " (per Handel)" or ""))
    -- An alle: Wunschliste/SR abhaken – und in ihre Liste „Vergeben“ übernehmen (Art und Wurf mitschicken)
    ns.Comm:Send("AWARD", table.concat({ cur.link, displayName, price and tostring(price) or "",
        (ns.db.history[1].label or ""):gsub("\t", " "), roll and roll.roll and tostring(roll.roll) or "" }, "\t"))
    self.current = nil
    ns:Fire("ROLL_UPDATE")
    ns:Fire("HISTORY_UPDATE")
end

-- Events -----------------------------------------------------------------
ns:On("LOOT_OPENED", function() Loot:Scan() end)
ns:On("LOOT_CLOSED", function()
    wipe(Loot.items)
    ns:Fire("LOOT_UPDATE")
end)
ns:On("LOOT_SLOT_CLEARED", function(slot)
    for i = #Loot.items, 1, -1 do
        if Loot.items[i].slot == slot then table.remove(Loot.items, i) end
    end
    ns:Fire("LOOT_UPDATE")
end)

ns:On("CHAT_MSG_SYSTEM", function(msg)
    local cur = Loot.current
    if not cur or not cur.active then return end
    -- Während der Chat-Sperre ist der Text verschleiert und nicht lesbar
    if ns.IsSecret(msg) then
        cur.secretRolls = true
        ns:Fire("ROLL_UPDATE")
        return
    end
    local name, roll, min, max = msg:match(GetRollPattern())
    if not name then return end
    local key = ns.NameKey(name)
    local existing = cur.rolls[key]
    if existing then
        existing.rerolls = (existing.rerolls or 0) + 1
    else
        cur.order = cur.order + 1
        cur.rolls[key] = { name = name, key = key, roll = tonumber(roll), min = tonumber(min), max = tonumber(max),
            order = cur.order, sr = ns.SR:HasReserved(cur.itemId, key) }
    end
    ns:Fire("ROLL_UPDATE")
end)

-- Hinweise für Raidmitglieder ohne Plündermeister-Rolle ----------------
-- Würfeln und Vergeben darf nur, wer die Beute verteilt: Leitung, Assistenten oder Plündermeister.
-- Sonst löst ein /ea roll eines Mitspielers bei allen „Deine Soft-Reserve wird ausgewürfelt“ aus.
local function FromLootLead(sender)
    if ns.IsTrusted(sender) then return true end
    local ml = ns.Raid:GetMasterLooterName()
    return ml ~= nil and ns.SameName(ml, sender)
end

ns.Comm.handlers.ROLL = function(sender, parts)
    if not FromLootLead(sender) then return end
    local link, seconds = parts[2], parts[3]
    local itemId = ns.ItemIDFromLink(link)
    if not itemId then return end
    local mode = parts[5] ~= "" and parts[5] or nil
    local function Window()
        if ns.SameName(sender, ns.UnitFullName("player")) then return end -- eigenes Fenster ist schon offen
        ns.RollPrompt.from = sender
        ns.RollPrompt:Open({ link = link, seconds = tonumber(seconds) or 20, mode = mode,
            ms = tonumber(parts[6]) or 100, os = tonumber(parts[7]) or 50 })
    end
    -- Gleichstand auf der Wunschliste: nur die genannten Spieler würfeln
    if parts[4] and parts[4] ~= "" then
        local me = ns.PlayerKey()
        for name in parts[4]:gmatch("[^,]+") do
            if ns.NameKey(strtrim(name)) == me then
                ns.Print(string.format("|cff40ff40Gleichstand auf der Wunschliste – du würfelst mit:|r %s – /roll %d (%ss)", link, ns.db.settings.msMax, seconds or "?"))
                ns.Sound(SOUNDKIT.RAID_WARNING, nil, true)
                mode = "tie"
                Window()
                break
            end
        end
        return
    end
    local reserved = ns.SR:HasReserved(itemId, ns.PlayerKey())
    if mode ~= "sr" or reserved then Window() end
    if reserved then
        ns.Print(string.format("|cff40ff40Deine Soft-Reserve wird ausgewürfelt:|r %s – /roll %d (%ss)", link, ns.db.settings.msMax, seconds or "?"))
        ns.Sound(SOUNDKIT.RAID_WARNING, nil, true)
    end
end

-- Runde vorbei oder abgebrochen: Fenster zu
ns.Comm.handlers.ROLLEND = function(sender)
    if ns.RollPrompt.from and ns.SameName(sender, ns.RollPrompt.from) then ns.RollPrompt:Close() end
end

ns.Comm.handlers.AWARD = function(sender, parts)
    if not FromLootLead(sender) then return end
    local link, winner = parts[2], parts[3]
    local itemId = ns.ItemIDFromLink(link)
    if itemId and winner then
        ns.SR:MarkWon(itemId, ns.NameKey(winner))
        ns.WL:MarkWon(itemId, winner, parts[5])
        local fromMe = ns.SameName(sender, ns.UnitFullName("player"))
        if tonumber(parts[4]) and not fromMe then ns.DKP:Spend(winner, tonumber(parts[4])) end
        -- In die eigene Liste „Vergeben“ übernehmen: so ist der Raid-Bericht jedes Offiziers vollständig,
        -- egal wer die Beute verteilt hat (nicht doppelt, wenn es schon drinsteht)
        if not fromMe then
            local now = time()
            for i = 1, math.min(#ns.db.history, 20) do
                local h = ns.db.history[i]
                if h.itemId == itemId and ns.SameName(h.winner, winner) and now - (h.time or 0) < 300 then return end
            end
            local label = parts[5] ~= nil and parts[5] ~= "" and parts[5] or (tonumber(parts[4]) and "DKP" or "direkt")
            table.insert(ns.db.history, 1, {
                time = now, itemId = itemId, link = link, winner = winner, roll = tonumber(parts[6]),
                label = label, sr = label == "SR", by = ns.ShortName(sender), zone = GetRealZoneText(),
                session = ns.Web:IsRunning() and ns.db.session.id or nil,
            })
            ns:Fire("HISTORY_UPDATE")
        end
    end
end
