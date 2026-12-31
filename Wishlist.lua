-- Elternabend: Loot-Wunschlisten (Vorbild „That's My BiS“)
--
-- Auf der Webseite (wunschliste.php) sortiert jeder pro Raid seine Wunsch-Items, die Gildenleitung legt pro Item
-- die Reihenfolge fest (Prio). Wird ein Raid nach Wunschliste verteilt, bringt der Raid-Text aus dem Raidplaner
-- diese Zeilen mit:
--   wunsch;Charakter;ItemID;Platz        wer das Item auf welchem Platz seiner Wunschliste hat
--   prio;ItemID;Charakter,Charakter,…    Reihenfolge, in der es vergeben wird
--   gleich;ItemID;Charakter,Charakter,…  Gleichstand (gleicher Listenplatz, gleich lange eingetragen): wird im Raid
--                                        ausgewürfelt – nur diese Spieler würfeln (Loot:StartRoll mit opts.tie)
--   zweit;ItemID;Charakter,Charakter,…   Wünsche für den Zweitspec: erst dran, wenn niemand im Raid das Item für den
--                                        Hauptspec möchte (wer den Zweitspec heute für den Raid spielt, steht hier nicht)
-- Das Addon zeigt die Prio im Tooltip und im Reiter Beute („An Prio“), merkt sich, wer schon etwas bekommen hat,
-- und verteilt die Liste mit „An Gruppe senden“ (zusammen mit den Soft-Reserves) an alle in der Gruppe.
-- Erhaltene Items landen wie immer im Raid-Bericht – die Webseite hakt sie dort ab.
local _, ns = ...

local WL = {}
ns.WL = WL

local SHOW_MAX = 5 -- so viele Namen im Tooltip
-- Höchstens ein Wunschlisten-Item pro Abend: Wer heute schon eins über die Wunschliste bekommen hat, rückt bei allen
-- anderen Items hinter alle, die noch nichts haben. Braucht es sonst niemand im Raid, bekommt er es trotzdem.
-- „Heute“ = in den letzten 12 Stunden (ein Raidabend), unabhängig davon, ob die Liste neu geladen wird.
local TONIGHT = 12 * 3600

local function Tonight()
    ns.db.wishlistTonight = ns.db.wishlistTonight or {}
    local now = time()
    for key, t in pairs(ns.db.wishlistTonight) do
        if now - t > TONIGHT then ns.db.wishlistTonight[key] = nil end
    end
    return ns.db.wishlistTonight
end
WL.Tonight = Tonight

-- Passen (Lootregeln: „Bist du dran und brauchst das Item nicht mehr, darfst du es an den Nächsten weitergeben“):
-- gilt nur für dieses Item und diesen Abend (12 Stunden). Auf der Wunschliste bleibt der Spieler stehen – wer es gar
-- nicht mehr braucht, streicht es auf der Webseite.
local function Passed()
    ns.db.wishlistPassed = ns.db.wishlistPassed or {}
    local now = time()
    for k, t in pairs(ns.db.wishlistPassed) do
        if now - t > TONIGHT then ns.db.wishlistPassed[k] = nil end
    end
    return ns.db.wishlistPassed
end

function WL:Pass(itemId, name)
    local key = ns.NameKey(name)
    if not key or not itemId then return end
    Passed()[itemId .. ":" .. key] = time()
    ns:Fire("WISHLIST_UPDATE")
end

function WL:HasPassed(itemId, key)
    return key ~= nil and Passed()[itemId .. ":" .. key] ~= nil
end

-- Höchstens ein Zweitspec-Item pro Abend, egal ob über die Wunschliste oder ausgewürfelt (/roll 50). Ein zweites gibt
-- es nur, wenn es sonst niemand möchte. Gilt nur in Raids nach Wunschliste.
local function OffTonight()
    ns.db.offspecTonight = ns.db.offspecTonight or {}
    local now = time()
    for key, t in pairs(ns.db.offspecTonight) do
        if now - t > TONIGHT then ns.db.offspecTonight[key] = nil end
    end
    return ns.db.offspecTonight
end

function WL:HadOffspec(key)
    return key ~= nil and ns.Web:LootMode() == "wunschliste" and OffTonight()[key] ~= nil
end

-- Beute von heute je Spieler (für Gleichstand und Würfeln). Reittiere, Haustiere, Rezepte und Eingesammeltes zählen nicht.
local COUNTS = { ["Wunschliste"] = true, SR = true, MS = true, ["OS/Twink"] = true, DKP = true, ["Bedarf/Gier"] = true }
local function WonTonight(key)
    local now, n = time(), 0
    for _, h in ipairs(ns.db.history) do
        if now - (h.time or 0) <= TONIGHT and COUNTS[h.label or ""] and ns.SameName(h.winner, key) then n = n + 1 end
    end
    return n
end

-- Hat der Spieler heute schon Beute bekommen, egal ob gewünscht oder ausgewürfelt? Nur in Raids nach Wunschliste.
function WL:HadLoot(key)
    return key ~= nil and ns.Web:LootMode() == "wunschliste" and WonTonight(key) > 0
end

function WL:AnyoneHadLoot()
    for _, m in ipairs(ns.Raid.members) do
        if self:HadOffspec(m.key) or self:HadLoot(m.key) then return true end
    end
    return false
end

function WL:Data()
    return ns.db and ns.db.wishlist
end

-- Anzahl Items mit Prio
function WL:Count()
    local d, n = self:Data(), 0
    if d then for _ in pairs(d.prio) do n = n + 1 end end
    return n
end

-- prio: { [ItemID] = { "Name", … } }, wishes: { [ItemID] = { { name = …, rank = … }, … } }
-- ties: { [ItemID] = { { "Name", "Name" }, … } } – Gleichstand-Gruppen, die im Raid ausgewürfelt werden
-- off: { [ItemID] = { [Schlüssel] = "Name" } } – Wünsche, die nur für den Zweitspec sind
function WL:Set(prio, wishes, title, importedAt, ties, off)
    if next(prio) == nil and next(wishes) == nil then
        ns.db.wishlist = nil
    else
        ns.db.wishlist = { prio = prio, wishes = wishes, ties = ties or {}, off = off or {}, won = {}, title = title, importedAt = importedAt or time() }
    end
    ns:Fire("WISHLIST_UPDATE")
end

function WL:Clear()
    ns.db.wishlist = nil
    ns:Fire("WISHLIST_UPDATE")
end

-- Aktive Wünsche eines Spielers (aus dem Raid-Text), nach Platz sortiert: { { itemId, rank, won }, … }
function WL:PlayerItems(key)
    local d, out = self:Data(), {}
    if not d or not key then return out end
    for itemId, list in pairs(d.wishes) do
        for _, w in ipairs(list) do
            if ns.NameKey(w.name) == key then
                table.insert(out, { itemId = itemId, rank = w.rank, won = d.won[itemId] and d.won[itemId][key] or nil })
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.rank or 99) ~= (b.rank or 99) then return (a.rank or 99) < (b.rank or 99) end
        return a.itemId < b.itemId
    end)
    return out
end

-- Anzahl Wünsche und Spieler mit Wünschen
function WL:WishCount()
    local d, n, players = self:Data(), 0, {}
    if not d then return 0, 0 end
    for _, list in pairs(d.wishes) do
        for _, w in ipairs(list) do
            n = n + 1
            local key = ns.NameKey(w.name)
            if key then players[key] = true end
        end
    end
    local p = 0
    for _ in pairs(players) do p = p + 1 end
    return n, p
end

-- Platz auf der Wunschliste (1 = am wichtigsten) oder nil
function WL:Rank(itemId, key)
    local d = self:Data()
    for _, w in ipairs(d and d.wishes[itemId] or {}) do
        if ns.NameKey(w.name) == key then return w.rank end
    end
end

-- Ist das Item für diesen Spieler nur ein Zweitspec-Wunsch?
function WL:IsOff(itemId, key)
    local d = self:Data()
    return (d and d.off and d.off[itemId] and d.off[itemId][key]) ~= nil
end

-- Prio eines Items ohne die, die es schon bekommen haben: { { name, key, rank, off, tonight, capped }, … }
-- Reihenfolge: Hauptspec, Hauptspec mit Wunsch-Item von heute, Zweitspec, Zweitspec mit Beute von heute
function WL:Prio(itemId)
    local d = self:Data()
    local out = {}
    if not d or not d.prio[itemId] then return out end
    local won = d.won[itemId] or {}
    local tonight = Tonight()
    local passed = Passed()
    local steps = { {}, {}, {}, {} }
    for _, name in ipairs(d.prio[itemId]) do
        local key = ns.NameKey(name)
        if key and not won[key] and not passed[itemId .. ":" .. key] then
            local p = { name = name, key = key, rank = self:Rank(itemId, key) }
            if tonight[key] then p.tonight = true end
            if self:IsOff(itemId, key) then
                p.off = true
                if self:HadOffspec(key) then p.capped = true end
            end
            table.insert(steps[(p.off and 2 or 0) + ((p.tonight or p.capped) and 2 or 1)], p)
        end
    end
    for _, step in ipairs(steps) do
        for _, p in ipairs(step) do table.insert(out, p) end
    end
    return out
end

-- Gleichstand-Gruppe eines Spielers für ein Item (Schlüssel aller Mitglieder) oder nil
function WL:TieGroup(itemId, key)
    local d = self:Data()
    for _, group in ipairs(d and d.ties and d.ties[itemId] or {}) do
        for _, name in ipairs(group) do
            if ns.NameKey(name) == key then return group end
        end
    end
end

-- Wer ist dran? Der Erste in der Prio, der gerade in der Gruppe ist.
-- Steht er mit anderen Anwesenden im Gleichstand, geht das Item an den, der heute weniger bekommen hat (die Beute der
-- letzten zwei Wochen hat die Webseite schon eingerechnet). Ist auch das gleich, enthält p.tie alle, die auswürfeln.
-- Wer es nur für den Zweitspec möchte und heute schon ein Zweitspec-Item hat, ist nicht dran: Dann wird ausgewürfelt,
-- damit alle anderen zuerst eine Chance haben (WL:CappedPresent).
function WL:Next(itemId)
    local prio = self:Prio(itemId)
    for _, p in ipairs(prio) do
        if ns.Raid:IsMember(p.key) and not p.capped then
            local group = self:TieGroup(itemId, p.key)
            if group then
                local inGroup = {}
                for _, name in ipairs(group) do inGroup[ns.NameKey(name) or ""] = true end
                local tie, least = {}, nil
                for _, q in ipairs(prio) do
                    -- nur Anwesende, die es noch nicht haben und heute gleich behandelt werden („hat heute schon eins“)
                    if inGroup[q.key] and ns.Raid:IsMember(q.key) and not q.capped
                        and (q.tonight or false) == (p.tonight or false) and (q.off or false) == (p.off or false) then
                        local n = WonTonight(q.key)
                        if not least or n < least then tie, least = {}, n end
                        if n == least then table.insert(tie, q) end
                    end
                end
                p = tie[1] or p
                if #tie > 1 then
                    p.tie = {}
                    for _, q in ipairs(tie) do table.insert(p.tie, { name = q.name, key = q.key }) end
                end
            end
            return p
        end
    end
end

-- Wer das Item im Raid für den Zweitspec möchte, heute aber schon ein Zweitspec-Item hat: { "Name", … }
function WL:CappedPresent(itemId)
    local names = {}
    for _, p in ipairs(self:Prio(itemId)) do
        if p.capped and ns.Raid:IsMember(p.key) then table.insert(names, ns.ShortName(p.name)) end
    end
    return names
end

-- label: Art der Vergabe („OS/Twink“ = mit /roll 50 für den Zweitspec gewonnen)
function WL:MarkWon(itemId, name, label)
    local d, key = self:Data(), ns.NameKey(name)
    if not key or not itemId then return end
    if label == "OS/Twink" and not ns.Loot.ItemKind(itemId) then OffTonight()[key] = time() end
    if not d then return end
    -- Stand er für dieses Item auf der Wunschliste? Dann zählt es als sein Wunschlisten-Item für heute
    for _, p in ipairs(self:Prio(itemId)) do
        if p.key == key then
            Tonight()[key] = time()
            if p.off then OffTonight()[key] = time() end
            break
        end
    end
    d.won[itemId] = d.won[itemId] or {}
    d.won[itemId][key] = true
    ns:Fire("WISHLIST_UPDATE")
end

-- Kurztext für Listen: „Beta Lux · danach Mira Mondschein“
function WL:Label(itemId)
    local nextUp = self:Next(itemId)
    if not nextUp then return nil end
    if nextUp.tie then
        local names = {}
        for _, q in ipairs(nextUp.tie) do table.insert(names, ns.ShortName(q.name)) end
        return "Gleichstand " .. table.concat(names, " / ") .. " – auswürfeln"
    end
    local after
    for _, p in ipairs(self:Prio(itemId)) do
        if p.key ~= nextUp.key and not p.capped and ns.Raid:IsMember(p.key) then after = p break end
    end
    return ns.ShortName(nextUp.name) .. (after and (" · danach " .. ns.ShortName(after.name)) or "")
end

-- Sync in der Gruppe -----------------------------------------------------
-- Format: Zeit;ItemID:Name,Name:Name/Platz,Name/Platz:Name+Name=Name+Name:Name,Name;… (Namen ohne Trennzeichen;
-- die letzten Felder sind die Gleichstand-Gruppen und die Zweitspec-Wünsche – ältere Versionen ignorieren sie)
local function Clean(s)
    return ((s or ""):gsub("[:;,/\t|+=]", " "))
end

function WL:Serialize()
    local d = self:Data()
    if not d then return nil end
    local parts = { tostring(d.importedAt or 0) }
    local ids = {}
    for itemId in pairs(d.prio) do ids[itemId] = true end
    for itemId in pairs(d.wishes) do ids[itemId] = true end
    for itemId in pairs(ids) do
        local prio, wishes, ties = {}, {}, {}
        for _, p in ipairs(self:Prio(itemId)) do table.insert(prio, Clean(p.name)) end
        for _, w in ipairs(d.wishes[itemId] or {}) do
            local key = ns.NameKey(w.name)
            if not (d.won[itemId] and d.won[itemId][key]) then table.insert(wishes, Clean(w.name) .. "/" .. (w.rank or 0)) end
        end
        for _, group in ipairs(d.ties and d.ties[itemId] or {}) do
            local names = {}
            for _, name in ipairs(group) do table.insert(names, Clean(name)) end
            table.insert(ties, table.concat(names, "+"))
        end
        local off = {}
        for _, name in pairs(d.off and d.off[itemId] or {}) do table.insert(off, Clean(name)) end
        table.insert(parts, itemId .. ":" .. table.concat(prio, ",") .. ":" .. table.concat(wishes, ",") .. ":" .. table.concat(ties, "=") .. ":" .. table.concat(off, ","))
    end
    return table.concat(parts, ";")
end

function WL:ImportSerialized(str, from)
    local importedAt
    local prio, wishes, ties, off = {}, {}, {}, {}
    for token in (str or ""):gmatch("[^;]+") do
        if not importedAt then
            importedAt = tonumber(token) or 0
        else
            local itemId, p, w, t, o = strsplit(":", token)
            itemId = tonumber(itemId)
            if itemId then
                for name in (p or ""):gmatch("[^,]+") do
                    prio[itemId] = prio[itemId] or {}
                    table.insert(prio[itemId], strtrim(name))
                end
                for entry in (w or ""):gmatch("[^,]+") do
                    local name, rank = strsplit("/", entry)
                    if name and strtrim(name) ~= "" then
                        wishes[itemId] = wishes[itemId] or {}
                        table.insert(wishes[itemId], { name = strtrim(name), rank = tonumber(rank) or 0 })
                    end
                end
                for name in (o or ""):gmatch("[^,]+") do
                    local key = ns.NameKey(strtrim(name))
                    if key then
                        off[itemId] = off[itemId] or {}
                        off[itemId][key] = strtrim(name)
                    end
                end
                for groupStr in (t or ""):gmatch("[^=]+") do
                    local group = {}
                    for name in groupStr:gmatch("[^+]+") do
                        name = strtrim(name)
                        if name ~= "" then table.insert(group, name) end
                    end
                    if #group > 1 then
                        ties[itemId] = ties[itemId] or {}
                        table.insert(ties[itemId], group)
                    end
                end
            end
        end
    end
    -- Eine neuere eigene Liste nicht überschreiben
    local own = self:Data()
    if own and (own.importedAt or 0) > (importedAt or 0) then return end
    self:Set(prio, wishes, "Sync von " .. (from or "?"), importedAt, ties, off)
    self:PrintOwn()
end

-- Was betrifft mich? „Du bist laut Wunschliste als Nächstes dran bei: …“
-- Nur wenn sich für einen selbst etwas geändert hat (ns.PrintNew); force beim Laden von Hand.
function WL:PrintOwn(force)
    local d = self:Data()
    if not d then return end
    local me = ns.PlayerKey()
    local first, later = {}, 0
    for itemId in pairs(d.prio) do
        for i, p in ipairs(self:Prio(itemId)) do
            if p.key == me then
                if i == 1 then
                    local _, link = ns.GetItemInfo(itemId)
                    table.insert(first, link or ("Item " .. itemId))
                else
                    later = later + 1
                end
            end
        end
    end
    if #first > 0 then
        ns.PrintNew("wunschliste", "Wunschliste: Du bist als Nächstes dran bei " .. table.concat(first, ", ")
            .. (later > 0 and (" – und auf " .. later .. " weiteren Prio-Listen") or "") .. ".", force)
    elseif later > 0 then
        ns.PrintNew("wunschliste", "Wunschliste: Du stehst auf " .. later .. (later == 1 and " Prio-Liste." or " Prio-Listen."), force)
    end
end

ns.Comm.handlers.WLS = function(sender, parts)
    ns.Comm.srqPending = false -- jemand anderes verteilt schon: nicht auch noch antworten
    local data = ns.Comm:Assemble(sender, parts)
    if data and IsInRaid() and ns.IsTrusted(sender) then
        WL:ImportSerialized(data, ns.ShortName(sender))
    end
end

-- Tooltip: Wer ist laut Wunschliste dran? --------------------------------
local function AddTooltipLines(tooltip, itemId)
    if not itemId or not WL:Data() then return end
    local prio = WL:Prio(itemId)
    if #prio == 0 then return end
    local parts = {}
    for i, p in ipairs(prio) do
        if i > SHOW_MAX then
            table.insert(parts, "|cffccccccund " .. (#prio - SHOW_MAX) .. " weitere|r")
            break
        end
        local color = ns.Raid:IsMember(p.key) and "ff40ff40" or "ffcccccc"
        table.insert(parts, i .. ". |c" .. color .. ns.ShortName(p.name) .. "|r" .. (p.rank and (" |cff888888#" .. p.rank .. "|r") or "")
            .. (WL:TieGroup(itemId, p.key) and " |cfff3dc9a(Gleichstand)|r" or "")
            .. (p.off and " |cff888888(Zweitspec)|r" or "")
            .. (p.capped and " |cff888888(hat heute schon ein Zweitspec-Item)|r" or p.tonight and " |cff888888(hat heute schon eins)|r" or ""))
    end
    tooltip:AddLine(" ")
    tooltip:AddLine("|cfff3dc9aPrio (Wunschliste):|r " .. table.concat(parts, ", "), 1, 1, 1, true)
end

ns:Listen("INIT", function()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if (tooltip == GameTooltip or tooltip == ItemRefTooltip) and data and not ns.IsSecret(data.id)
            and ns.Opt("tooltipSR") then
            AddTooltipLines(tooltip, data.id)
        end
    end)
end)
