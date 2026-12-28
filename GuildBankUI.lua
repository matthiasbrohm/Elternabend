-- Elternabend: Reiter „Handel“ » „Gildenbank“
-- Links Bestand oder Anfragen (umschaltbar), rechts das Anfrageformular bzw. die gewählte Anfrage mit den
-- Knöpfen für Offiziere (Freigeben, Ablehnen, Aus der Bank holen, Brief vorbereiten, Erledigt).
local _, ns = ...
local T = ns.Theme
local UI = ns.UI

local DETAIL_W = 360

local function Fmt(t) return t and date("%d.%m. %H:%M", t) or "?" end

-- Name in Klassenfarbe; ohne bekannte Klasse (z. B. nicht mehr in der Gilde) in der Farbe fallback
local function ClassName(name, fallback)
    local m = ns.Members:Find(name)
    local col = m and m.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.classFile]
    return T.Hex(col and col.colorStr or fallback, ns.ShortName(name))
end

function UI:CreateGuildBankPanel()
    local p = self:NewPanel()
    local B = ns.GuildBank
    local M = ns.Market
    local listW = UI.CONTENT_W - DETAIL_W - 12
    p.view = "bestand"

    -- Kopfzeile ------------------------------------------------------------------------------------
    local search = T.EditBox(p, 220, "Gegenstand suchen …")
    T.AddClearButton(search)
    search:SetPoint("TOPLEFT", 0, 0)
    search:HookScript("OnTextChanged", function() p:Refresh() end)
    p.search = search
    p.viewButtons = {}
    local prev = search
    local L = ns.GuildBankLog
    for _, v in ipairs({ { key = "bestand", label = "Bestand", w = 96 }, { key = "anfragen", label = "Anfragen", w = 110 },
        { key = "protokoll", label = "Protokoll", w = 96 }, { key = "gold", label = "Gold", w = 64 } }) do
        local b = T.Button(p, v.label, v.w)
        b:SetPoint("LEFT", prev, "RIGHT", 8, 0)
        b:SetScript("OnClick", function()
            p.view = v.key
            p.selected, p.person, p.logSel = nil, nil, nil
            p:Refresh()
        end)
        p.viewButtons[v.key] = b
        prev = b
    end
    for _, key in ipairs({ "protokoll", "gold" }) do
        p.viewButtons[key]:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(key == "gold" and "Gold der Gildenbank" or "Protokoll der Gildenbank")
            GameTooltip:AddLine("Das Spiel zeigt pro Fach nur die letzten 25 Bewegungen – und nur, wer das Recht dazu hat. Öffnet "
                .. "jemand mit Addon und diesem Recht die Gildenbank, merkt sich das Addon alles und gibt es an die ganze Gilde weiter. "
                .. "Die Zeiten sind so genau wie im Spiel (Stunde, bei älteren Einträgen Tag).", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        p.viewButtons[key]:HookScript("OnLeave", GameTooltip_Hide)
    end
    -- Protokoll und Gold: alle Bewegungen, nur rein oder nur raus
    local DIRS = { { key = nil, label = "Rein & raus" }, { key = "in", label = T.Hex("green", "Nur rein") }, { key = "out", label = T.Hex("red", "Nur raus") } }
    p.dirButton = T.Button(p, DIRS[1].label, 110)
    p.dirButton:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    p.dirButton:SetScript("OnClick", function()
        local i = 1
        for k, v in ipairs(DIRS) do if v.key == p.dir then i = k end end
        local nxt = DIRS[i % #DIRS + 1]
        p.dir, p.logSel = nxt.key, nil
        p.dirButton:SetText(nxt.label)
        p:Refresh()
    end)
    p.dirButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Filter")
        GameTooltip:AddLine("Klick wechselt: alle Bewegungen · nur Eingelagertes bzw. Einzahlungen · nur Entnommenes bzw. Abhebungen.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.dirButton:HookScript("OnLeave", GameTooltip_Hide)
    -- Anfragen: nur offene (Standard), nur erledigte oder alle
    local REQ = { { key = "offen", label = "Nur offene" }, { key = "erledigt", label = T.Hex("muted", "Erledigte") }, { key = "alle", label = "Alle" } }
    p.reqFilter = "offen"
    p.reqButton = T.Button(p, REQ[1].label, 110)
    p.reqButton:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    p.reqButton:SetScript("OnClick", function()
        local i = 1
        for k, v in ipairs(REQ) do if v.key == p.reqFilter then i = k end end
        local nxt = REQ[i % #REQ + 1]
        p.reqFilter = nxt.key
        p.reqButton:SetText(nxt.label)
        p:Refresh()
    end)
    p.reqButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Filter")
        GameTooltip:AddLine("Klick wechselt: nur offene Anfragen (angefragt oder freigegeben) · nur erledigte (verschickt, abgelehnt, "
            .. "zurückgezogen) · alle.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.reqButton:HookScript("OnLeave", GameTooltip_Hide)
    p.goldButton = prev
    p.stand = T.Text(p, "muted")
    p.stand:SetPoint("LEFT", prev, "RIGHT", 12, 0)
    p.stand:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    p.stand:SetWordWrap(false)

    -- Liste ------------------------------------------------------------------------------------------
    local stockCols = {
        { key = "icon", x = 2, icon = true },
        { key = "name", label = "Gegenstand", x = 26, w = 300 },
        { key = "count", label = "Menge", x = 330, w = 80 },
        { key = "tabs", label = "Fach", x = 414 },
    }
    local reqCols = {
        { key = "icon", x = 2, icon = true },
        { key = "name", label = "Gegenstand", x = 26, w = 230 },
        { key = "who", label = "Wer", x = 260, w = 130 },
        { key = "when", label = "Wann", x = 394, w = 90 },
        { key = "st", label = "Stand", x = 488 },
    }
    local function MakeList(cols)
        local l = UI.CreateList(p, cols)
        l.panel:SetPoint("TOPLEFT", 0, -34)
        l.panel:SetPoint("BOTTOMLEFT", 0, 0)
        l.panel:SetWidth(listW)
        l.onEnter = function(row, e)
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            if not pcall(GameTooltip.SetHyperlink, GameTooltip, e.item) then GameTooltip:AddLine(e.name or "?") end
            GameTooltip:Show()
        end
        return l
    end
    p.stockList = MakeList(stockCols)
    p.reqList = MakeList(reqCols)
    -- Protokoll (für alle): Gegenstände über alle Fächer und Gold
    p.logList = MakeList({
        { key = "when", label = "Wann", x = 4, w = 128 },
        { key = "who", label = "Wer", x = 136, w = 120 },
        { key = "icon", x = 260, icon = true },
        { key = "name", label = "Gegenstand", x = 284, w = 300 },
        { key = "tab", label = "Fach", x = 590 },
    })
    p.goldList = MakeList({
        { key = "when", label = "Wann", x = 4, w = 128 },
        { key = "who", label = "Wer", x = 136, w = 140 },
        { key = "what", label = "Was", x = 280, w = 110 },
        { key = "amount", label = "Betrag", x = 394 },
    })
    p.goldList.onEnter = function(row, e)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine((L.MONEY_LABEL[e.kind] or e.kind) .. ": " .. L.Coins(e.amount))
        GameTooltip:AddLine(ns.ShortName(e.who) .. "  ·  " .. L.When(e.t, nil, e.prec), 1, 1, 1)
        GameTooltip:AddLine("Klick: Übersicht für " .. ns.ShortName(e.who), 0.84, 0.69, 0.35)
        GameTooltip:Show()
    end
    local logEnter = p.logList.onEnter
    p.logList.onEnter = function(row, e)
        logEnter(row, e)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.ShortName(e.who) .. " – " .. (L.ITEM_LABEL[e.kind] or e.kind) .. ", " .. e.count .. "x", 1, 1, 1)
        GameTooltip:AddLine(L.When(e.t, nil, e.prec) .. "  ·  " .. L:TabName(e.tab), 0.6, 0.6, 0.6)
        if e.req then
            GameTooltip:AddLine("Anfrage von " .. ns.ShortName(e.req.who) .. (e.req.note ~= "" and (": „" .. e.req.note .. "“") or ""), 0.4, 0.85, 0.4, true)
        end
        GameTooltip:AddLine(e.kind == "withdraw" and "Klick: rechts, wer es eingelagert hat"
            or e.kind == "deposit" and "Klick: rechts, wer es geholt hat" or "Klick: Einzelheiten rechts", 0.84, 0.69, 0.35)
        GameTooltip:Show()
    end
    p.logList.onClick = function(_, e)
        p.logSel = (p.logSel ~= e) and e or nil
        p:Refresh()
    end
    p.goldList.onClick = function(_, e)
        p.person = e.who
        p:Refresh()
    end
    p.stockList.onClick = function(_, e)
        p.selected = e.item
        p:Refresh()
    end
    p.reqList.onClick = function(_, r)
        p.selected = r.id
        p:Refresh()
    end
    p.empty = T.Text(p, "muted", "CENTER")
    p.empty:SetPoint("CENTER", p.stockList.panel, "CENTER", 0, -10)
    p.empty:SetWidth(listW - 60)

    -- Rechte Seite -----------------------------------------------------------------------------------
    local side = T.Panel(p)
    p.side = side
    side:SetPoint("TOPRIGHT", 0, -34)
    side:SetPoint("BOTTOMRIGHT", 0, 0)
    side:SetWidth(DETAIL_W)
    local d = CreateFrame("Frame", nil, side)
    d:SetAllPoints()
    p.det = d
    d.kicker = T.Text(d, "kicker")
    d.kicker:SetPoint("TOPLEFT", 14, -12)
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(36, 36)
    d.icon:SetPoint("TOPLEFT", 14, -30)
    d.name = T.Text(d, "navActive")
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -2)
    d.name:SetPoint("RIGHT", -14, 0)
    d.name:SetWordWrap(true)
    d.info = T.Text(d, "body")
    d.info:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -12)
    d.info:SetPoint("RIGHT", -14, 0)
    d.info:SetSpacing(3)

    -- Formular „Anfragen“
    d.qtyLabel = T.Text(d, "muted")
    d.qtyLabel:SetText("Menge")
    d.qty = T.EditBox(d, 60, "1")
    if d.qty.SetNumeric then d.qty:SetNumeric(true) end
    d.qty:SetMaxLetters(5)
    d.noteLabel = T.Text(d, "muted")
    d.noteLabel:SetText("Wofür")
    d.note = T.EditBox(d, DETAIL_W - 96, "optional, z. B. „für den Raid Mittwoch“")
    d.note:SetMaxLetters(80)
    d.ask = T.Button(d, "Bei der Leitung anfragen", 220, "primary")

    -- Knöpfe für Offiziere bzw. den Anfragenden
    d.free = T.Button(d, "Freigeben", 110, "primary")
    d.no = T.Button(d, "Ablehnen", 100)
    d.take = T.Button(d, "Aus der Bank holen", 160)
    d.mail = T.Button(d, "Brief vorbereiten", 150, "primary")
    d.done = T.Button(d, "Erledigt", 90)
    d.cancel = T.Button(d, "Anfrage zurückziehen", 190)
    d.only = T.Button(d, "Nur diese Person zeigen", 200)
    d.only:SetScript("OnClick", function()
        if p.person then p.person = nil elseif p.logSel then p.person = p.logSel.who end
        p:Refresh()
    end)

    d.msg = T.Text(d, "muted")
    d.msg:SetPoint("BOTTOMLEFT", 14, 12)
    d.msg:SetPoint("RIGHT", -14, 0)
    d.msg:SetWordWrap(true)
    local function Say(text) d.msg:SetText(text or "") end
    p.Say = Say

    d.ask:SetScript("OnClick", function()
        if not p.current then return end
        local ok, res = B:Ask(p.current.item, tonumber(d.qty:GetText()) or 1, d.note:GetText())
        if not ok then Say(T.Hex("red", res)) return end
        d.note:SetText("")
        d.qty:SetText("")
        Say("Anfrage ist an die Gildenleitung unterwegs – auch wenn gerade niemand online ist. Du bekommst Bescheid.")
        p.view, p.selected = "anfragen", res.id
        p:Refresh()
    end)
    d.free:SetScript("OnClick", function()
        if p.current and B:Decide(p.current.id, "frei") then Say("Freigegeben. Jetzt an der Gildenbank „Aus der Bank holen“, dann am Briefkasten „Brief vorbereiten“.") end
        p:Refresh()
    end)
    d.no:SetScript("OnClick", function()
        if p.current and B:Decide(p.current.id, "abgelehnt") then Say("Abgelehnt.") end
        p:Refresh()
    end)
    d.done:SetScript("OnClick", function()
        if p.current and B:Decide(p.current.id, "versandt") then Say("Als erledigt markiert (z. B. per Handel übergeben).") end
        p:Refresh()
    end)
    d.cancel:SetScript("OnClick", function()
        if p.current then B:Withdraw(p.current.id) end
        Say("Anfrage zurückgezogen.")
        p:Refresh()
    end)
    d.take:SetScript("OnClick", function()
        if not p.current then return end
        local name = p.current.name
        local ok, err = B:Take(p.current.id, function(success)
            Say(success and (name .. " liegt jetzt in deinen Taschen. Weiter am Briefkasten mit „Brief vorbereiten“.")
                or T.Hex("red", "Das Herausholen hat nicht geklappt – bitte selbst aus der Gildenbank nehmen."))
        end)
        if not ok then Say(T.Hex("red", err)) end
    end)
    d.mail:SetScript("OnClick", function()
        if not p.current then return end
        local r = p.current
        local ok, res, why = B:PrepareMail(r.id)
        if not ok then Say(T.Hex("red", res)) return end
        local what = (r.qty > 1 and (r.qty .. "x ") or "") .. (r.name or "")
        Say(res and "Brief ist fertig – nur noch abschicken. Danach steht die Anfrage auf „verschickt“."
            or why == "bank" and (what .. " ist noch nicht in deinen Taschen – erst an der Gildenbank „Aus der Bank holen“ oder selbst herausnehmen.")
            or ("Brief ist vorbereitet. Zieh noch " .. what .. " in den Brief und schick ihn ab."))
    end)
    for _, b in ipairs({ d.take, d.mail }) do
        b:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(self == d.take and "Erst die Gildenbank öffnen" or "Erst einen Briefkasten öffnen")
            GameTooltip:AddLine(self == d.take and "Holt die freigegebene Menge in deine Taschen (falls das Spiel es zulässt)."
                or "Füllt Empfänger und Betreff aus und legt die Ware ein – ohne Nachnahme.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", GameTooltip_Hide)
    end

    local ALL = { d.qtyLabel, d.qty, d.noteLabel, d.note, d.ask, d.free, d.no, d.take, d.mail, d.done, d.cancel, d.only }
    local ShowLogEntry
    local function Place(widget, x, y)
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", x, y)
        widget:Show()
    end

    local function ShowStockItem(e)
        p.current = e
        d.kicker:SetText("AUS DER GILDENBANK ANFRAGEN")
        d.icon:SetTexture(M:Icon(e))
        d.name:SetText(M:Link(e))
        d.info:SetText("In der Bank: " .. T.Hex("goldBright", e.count) .. "\n" .. T.Hex("muted", "Fach: " .. table.concat((function()
            local t = {}
            for name in pairs(e.tabs or {}) do table.insert(t, name) end
            table.sort(t)
            return t
        end)(), ", ")))
        local y = -(30 + 36 + 12 + d.info:GetStringHeight() + 16)
        local may = B:MayRequest(ns.UnitFullName("player"))
        if may then
            Place(d.qtyLabel, 14, y - 6)
            Place(d.qty, 80, y)
            y = y - 34
            Place(d.noteLabel, 14, y - 6)
            Place(d.note, 80, y)
            y = y - 40
            Place(d.ask, 14, y)
        else
            Say(T.Hex("goldBright", "Du kannst noch nicht anfragen.") .. "\n" .. T.Hex("muted", B:RequestBlock(ns.UnitFullName("player")) or ""))
        end
    end

    local function ShowRequest(r)
        p.current = r
        local st = B.STATES[r.st]
        d.kicker:SetText("ANFRAGE")
        d.icon:SetTexture(M:Icon(r))
        d.name:SetText((r.qty > 1 and (r.qty .. "x ") or "") .. M:Link(r))
        local lines = {
            "Von: " .. ClassName(r.who, "goldBright") .. T.Hex("muted", "  ·  " .. Fmt(r.created)),
            "Stand: " .. T.Hex(st[2], st[1]) .. ((r.by ~= "" and r.st ~= "neu" and r.st ~= "zurueck") and T.Hex("muted", " von " .. ns.ShortName(r.by)) or ""),
            "In der Bank: " .. B:StockOf(r.item),
        }
        if r.note ~= "" then table.insert(lines, T.Hex("muted", "„" .. r.note .. "“")) end
        d.info:SetText(table.concat(lines, "\n"))
        local y = -(30 + 36 + 12 + d.info:GetStringHeight() + 16)
        local officer = B:AmOfficer()
        if officer and r.st == "neu" then
            Place(d.free, 14, y)
            Place(d.no, 132, y)
        elseif officer and r.st == "frei" then
            Place(d.take, 14, y)
            d.take:SetEnabled(B.bankOpen == true)
            y = y - 34
            Place(d.mail, 14, y)
            d.mail:SetEnabled(M.mailOpen == true)
            Place(d.done, 172, y)
        elseif r.st == "neu" and ns.Board:IsMePerson(r.who) then
            Place(d.cancel, 14, y)
        end
    end

    -- Rechte Seite im Protokoll: Summen der letzten 7 Tage oder Übersicht für eine Person (30 Tage)
    local function ShowLogSummary(gold)
        p.current = nil
        d.icon:SetTexture(nil)
        local now = time()
        local lines = {}
        if p.person then
            local who = ns.ShortName(p.person)
            d.kicker:SetText("LETZTE 30 TAGE")
            d.name:SetText(who)
            local since = now - 30 * 86400
            local money = L:Money(function(e) return e.t >= since and ns.SameName(e.who, p.person) end)
            local inn, out = 0, 0
            for _, e in ipairs(money) do
                if L.MONEY_IN[e.kind] then inn = inn + e.amount else out = out + e.amount end
            end
            table.insert(lines, "Gold eingezahlt: " .. T.Hex("green", L.Coins(inn)))
            table.insert(lines, "Gold abgehoben: " .. T.Hex("red", L.Coins(out)))
            table.insert(lines, " ")
            local items = L:PersonItems(p.person, since)
            if #items == 0 then table.insert(lines, T.Hex("muted", "Keine Gegenstände bewegt.")) end
            for i, s in ipairs(items) do
                if i > 14 then table.insert(lines, T.Hex("muted", "… und " .. (#items - 14) .. " weitere")); break end
                local parts = {}
                if s.out > 0 then table.insert(parts, T.Hex("red", "−" .. s.out)) end
                if s.inn > 0 then table.insert(parts, T.Hex("green", "+" .. s.inn)) end
                table.insert(lines, table.concat(parts, " ") .. "  " .. s.name)
            end
            table.insert(lines, " ")
            table.insert(lines, T.Hex("muted", "Leere Suche oder Klick auf „" .. (gold and "Gold" or "Protokoll") .. "“ zeigt wieder alle."))
        else
            d.kicker:SetText("LETZTE 7 TAGE")
            local db = L.DB()
            local since = now - 7 * 86400
            local totals = L:Totals("money", since)
            do
                d.name:SetText(db.balance and ("Kontostand " .. L.Coins(db.balance.money)) or "Gold der Gildenbank")
                local inn, out = 0, 0
                for _, s in ipairs(totals) do inn, out = inn + s.inn, out + s.out end
                table.insert(lines, "Rein: " .. T.Hex("green", L.Coins(inn)) .. "   Raus: " .. T.Hex("red", L.Coins(out)))
                table.insert(lines, " ")
                for i, s in ipairs(totals) do
                    if i > 12 then break end
                    local net = s.inn - s.out
                    table.insert(lines, ns.ShortName(s.name) .. "  " .. T.Hex(net >= 0 and "green" or "red", (net >= 0 and "+" or "−") .. L.Coins(net)))
                end
            end
            if #totals == 0 then table.insert(lines, T.Hex("muted", "Keine Bewegungen.")) end
            table.insert(lines, " ")
            table.insert(lines, T.Hex("muted", "Links eine Zeile anklicken: alles von dieser Person (30 Tage)."))
        end
        d.info:SetText(table.concat(lines, "\n"))
    end

    -- Rechte Seite im Protokoll: ausgewählte Bewegung mit Anfrage – ohne Auswahl die Entnahmen für Anfragen
    function ShowLogEntry(e)
        p.current = nil
        local lines = {}
        if e then
            d.kicker:SetText(L.ITEM_LABEL[e.kind] and L.ITEM_LABEL[e.kind]:upper() or "BEWEGUNG")
            d.icon:SetTexture(M:Icon(e))
            d.name:SetText((e.count > 1 and (e.count .. "x ") or "") .. M:Link(e))
            table.insert(lines, "Wer: " .. T.Hex("goldBright", ns.ShortName(e.who)))
            table.insert(lines, "Wann: " .. L.When(e.t, nil, e.prec))
            table.insert(lines, "Fach: " .. (e.kind == "move" and (L:TabName(e.from) .. " → " .. L:TabName(e.to)) or L:TabName(e.tab)))
            table.insert(lines, " ")
            if e.req then
                local r = ns.db.guildbank.records[e.req.id]
                table.insert(lines, T.Hex("green", "Für die Anfrage von " .. ns.ShortName(e.req.who)))
                if e.req.note ~= "" then table.insert(lines, "„" .. e.req.note .. "“") end
                if r and r.kind == "R" then
                    local st = B.STATES[r.st]
                    table.insert(lines, T.Hex("muted", "Angefragt " .. Fmt(r.created) .. ", " .. r.qty .. " Stück"))
                    if st then
                        table.insert(lines, "Stand: " .. T.Hex(st[2], st[1]) .. ((r.by or "") ~= "" and T.Hex("muted", " von " .. ns.ShortName(r.by)) or ""))
                    end
                end
            elseif e.kind == "withdraw" then
                table.insert(lines, T.Hex("muted", "Keine passende Anfrage – ohne Kommentar entnommen."))
            end
            if e.kind == "withdraw" or e.kind == "deposit" then
                local parts, unknown = L:Trace(e)
                if e.req or e.kind == "withdraw" then table.insert(lines, " ") end
                table.insert(lines, T.Hex("goldBright", e.kind == "withdraw" and "Eingelagert hatte es" or "Geholt hat es"))
                local shown = 0
                for i, s in ipairs(parts) do
                    if i > 8 then table.insert(lines, T.Hex("muted", "   … und " .. (#parts - 8) .. " weitere")); break end
                    table.insert(lines, "   " .. s.n .. "x  " .. T.Hex("goldBright", ns.ShortName(s.who)) .. T.Hex("muted", "  ·  " .. L.When(s.t)))
                    shown = shown + s.n
                end
                if e.kind == "withdraw" then
                    if unknown > 0 then
                        table.insert(lines, "   " .. unknown .. "x  " .. T.Hex("muted", "eingelagert vor Beginn des Protokolls"))
                    end
                else
                    local left = e.count - shown
                    if #parts == 0 then table.insert(lines, T.Hex("muted", "   noch niemand – liegt in der Bank"))
                    elseif left > 0 then table.insert(lines, "   " .. left .. "x  " .. T.Hex("muted", "noch in der Bank")) end
                end
                if #parts > 1 or (#parts > 0 and (unknown > 0 or e.kind == "deposit")) then
                    table.insert(lines, T.Hex("muted", "Geschätzt: Was zuerst eingelagert wurde, geht zuerst raus."))
                end
            end
            d.info:SetText(table.concat(lines, "\n"))
            local y = -(30 + 36 + 12 + d.info:GetStringHeight() + 16)
            d.only:SetText(p.person and "Alle zeigen" or ("Nur " .. ns.ShortName(e.who) .. " zeigen"))
            Place(d.only, 14, y)
            return
        end
        d.kicker:SetText("LETZTE 7 TAGE")
        d.icon:SetTexture(nil)
        d.name:SetText(p.person and ns.ShortName(p.person) or "Gegenstände der Gildenbank")
        local since = time() - 7 * 86400
        local inn, out, nIn, nOut = 0, 0, 0, 0
        for _, x in ipairs(L:Items(function(x) return x.t >= since and (not p.person or ns.SameName(x.who, p.person)) end)) do
            if x.kind == "deposit" then inn, nIn = inn + x.count, nIn + 1 elseif x.kind == "withdraw" then out, nOut = out + x.count, nOut + 1 end
        end
        table.insert(lines, "Eingelagert: " .. T.Hex("green", inn .. " Stück") .. T.Hex("muted", " (" .. nIn .. "×)"))
        table.insert(lines, "Entnommen: " .. T.Hex("red", out .. " Stück") .. T.Hex("muted", " (" .. nOut .. "×)"))
        table.insert(lines, " ")
        table.insert(lines, "Klick auf eine " .. T.Hex("red", "Entnahme") .. ": hier steht, wer den Gegenstand eingelagert hatte.")
        table.insert(lines, " ")
        table.insert(lines, "Klick auf eine " .. T.Hex("green", "Einlagerung") .. ": hier steht, wer ihn geholt hat.")
        table.insert(lines, " ")
        table.insert(lines, T.Hex("muted", "„Rein & raus“ oben filtert auf Einlagerungen oder Entnahmen."))
        d.info:SetText(table.concat(lines, "\n"))
        if p.person then
            d.only:SetText("Alle zeigen")
            Place(d.only, 14, -(30 + 36 + 12 + d.info:GetStringHeight() + 16))
        end
    end

    function p:Refresh()
        for key, b in pairs(self.viewButtons) do b:SetSelected(self.view == key) end
        local count = B:OpenCount()
        self.viewButtons.anfragen:SetText(count > 0 and ("Anfragen " .. T.Hex("green", "(" .. count .. ")")) or "Anfragen")
        local scan = B:LastScan()
        self.stand:SetText(scan and ("Stand " .. Fmt(scan.time) .. " von " .. ns.ShortName(scan.by or "?")) or "")
        local text = search:GetText() or ""
        local stockView = self.view == "bestand"
        local logView = self.view == "protokoll" or self.view == "gold"
        local reqView = self.view == "anfragen"
        self.dirButton:SetShown(logView)
        self.reqButton:SetShown(reqView)
        self.stand:ClearAllPoints()
        self.stand:SetPoint("LEFT", logView and self.dirButton or reqView and self.reqButton or self.goldButton, "RIGHT", 12, 0)
        self.stand:SetPoint("RIGHT", self, "RIGHT", 0, 0)
        self.stockList.panel:SetShown(stockView)
        self.reqList.panel:SetShown(self.view == "anfragen")
        self.logList.panel:SetShown(self.view == "protokoll")
        self.goldList.panel:SetShown(self.view == "gold")
        local data
        if logView then
            local db = L.DB()
            self.stand:SetText((self.person and self.view == "protokoll") and ("Nur " .. T.Hex("goldBright", ns.ShortName(self.person))
                .. " – rechts „Alle zeigen“") or db.read and ("Gelesen " .. Fmt(db.read)) or "")
            local lower = ns.Lower(strtrim(text))
            if lower == "" and self.lastSearch ~= "" then self.person = nil end
            self.lastSearch = lower
            local dir = self.dir
            local function Match(e)
                if self.person and not ns.SameName(e.who, self.person) then return false end
                if dir then
                    local inn = e.amount and L.MONEY_IN[e.kind] or e.kind == "deposit"
                    local out = e.amount and not L.MONEY_IN[e.kind] or e.kind == "withdraw"
                    if (dir == "in" and not inn) or (dir == "out" and not out) then return false end
                end
                return lower == "" or ns.Lower(ns.ShortName(e.who)):find(lower, 1, true) or (e.name and ns.Lower(e.name):find(lower, 1, true))
            end
            if self.view == "gold" then
                data = L:Money(Match)
                self.goldList:SetData(data, function(row, e)
                    row.cols.when:SetText(T.Hex("muted", L.When(e.t, nil, e.prec)))
                    row.cols.who:SetText(ns.ShortName(e.who))
                    row.cols.what:SetText(L.MONEY_LABEL[e.kind] or e.kind)
                    local plus = L.MONEY_IN[e.kind]
                    row.cols.amount:SetText(T.Hex(plus and "green" or "red", (plus and "+ " or "− ") .. L.Coins(e.amount)))
                end)
            else
                data = L:Items(Match)
                self.logList:SetData(data, function(row, e)
                    row.cols.when:SetText(T.Hex("muted", L.When(e.t, nil, e.prec)))
                    row.cols.who:SetText(ns.ShortName(e.who))
                    row.cols.icon:SetTexture(M:Icon(e))
                    local sign = e.kind == "deposit" and T.Hex("green", "+" .. e.count) or e.kind == "withdraw" and T.Hex("red", "−" .. e.count)
                        or T.Hex("muted", e.count .. "x")
                    row.cols.name:SetText(sign .. "  " .. M:Link(e) .. (e.req and T.Hex("muted", "  ·  für " .. ns.ShortName(e.req.who)
                        .. (e.req.note ~= "" and (": „" .. e.req.note .. "“") or "")) or "")
                        .. (e == self.logSel and T.Hex("goldBright", "  «") or ""))
                    row.cols.tab:SetText(T.Hex("muted", e.kind == "move" and (L:TabName(e.from) .. " → " .. L:TabName(e.to)) or L:TabName(e.tab)))
                end)
            end
            self.empty:SetText(text ~= "" and "Nichts gefunden."
                or "Noch kein Protokoll. Sobald jemand mit Addon, der das Protokoll im Spiel sehen darf, die Gildenbank öffnet, steht hier alles – für die ganze Gilde.")
            self.empty:SetShown(#data == 0)
            for _, w in ipairs(ALL) do w:Hide() end
            Say(nil)
            if self.view == "gold" then ShowLogSummary(true) else ShowLogEntry(self.logSel) end
            return
        end

        if stockView then
            data = B:Stock(text)
            self.stockList:SetData(data, function(row, e)
                row.cols.icon:SetTexture(M:Icon(e))
                row.cols.name:SetText(M:Link(e) .. (e.item == self.selected and T.Hex("goldBright", "  «") or ""))
                row.cols.count:SetText(tostring(e.count))
                local tabs = {}
                for name in pairs(e.tabs) do table.insert(tabs, name) end
                table.sort(tabs)
                row.cols.tabs:SetText(T.Hex("muted", table.concat(tabs, ", ")))
            end)
            self.empty:SetText(scan and (text ~= "" and "Nichts gefunden." or "Die Gildenbank ist leer.")
                or "Noch kein Bestand bekannt. Sobald jemand mit Addon die Gildenbank öffnet, steht hier, was drin ist.")
        else
            local lower = ns.Lower(strtrim(text))
            local rf = self.reqFilter
            data = B:Requests(function(r)
                local open = B.OPEN_STATES[r.st] and true or false
                if (rf == "offen" and not open) or (rf == "erledigt" and open) then return false end
                return lower == "" or ns.Lower(r.name or ""):find(lower, 1, true) or ns.Lower(ns.ShortName(r.who)):find(lower, 1, true)
            end)
            self.reqList:SetData(data, function(row, r)
                local st = B.STATES[r.st]
                row.cols.icon:SetTexture(M:Icon(r))
                row.cols.name:SetText((r.qty > 1 and (r.qty .. "x ") or "") .. M:Link(r) .. (r.id == self.selected and T.Hex("goldBright", "  «") or ""))
                row.cols.who:SetText(ClassName(r.who, "cream"))
                row.cols.when:SetText(T.Hex("muted", Fmt(r.created)))
                row.cols.st:SetText(T.Hex(st[2], st[1]))
            end)
            self.empty:SetText(text ~= "" and "Nichts gefunden."
                or rf == "offen" and "Keine offenen Anfragen. Die erledigten zeigt der Filter „Erledigte“ bzw. „Alle“."
                or rf == "erledigt" and "Noch keine erledigten Anfragen."
                or "Noch keine Anfragen.")
        end
        self.empty:SetShown(#data == 0)

        for _, w in ipairs(ALL) do w:Hide() end
        local cur
        if self.selected then
            if stockView then
                for _, e in ipairs(B:Stock()) do if e.item == self.selected then cur = e end end
            else
                cur = ns.db.guildbank.records[self.selected]
            end
        end
        if cur and stockView then
            ShowStockItem(cur)
        elseif cur then
            ShowRequest(cur)
        else
            self.current = nil
            d.kicker:SetText("GILDENBANK")
            d.icon:SetTexture(nil)
            d.name:SetText("Etwas aus der Gildenbank haben?")
            d.info:SetText(T.Hex("muted", "Links einen Gegenstand anklicken, Menge eintragen und bei der Leitung anfragen – "
                .. "auch wenn gerade niemand online ist. Wird es freigegeben, kommt es per Brief.\n\n"
                .. "Den Bestand liest das Addon, wenn jemand mit Addon die Gildenbank öffnet."
                .. (B:AmOfficer() and "\n\nAls Offizier siehst du unter „Anfragen“ die Knöpfe zum Freigeben und Verschicken." or "")))
            local block = B:RequestBlock(ns.UnitFullName("player"))
            Say(block and (T.Hex("goldBright", "Du kannst noch nicht anfragen.") .. "\n" .. T.Hex("muted", block)) or nil)
        end
    end

    return p
end

-- Fenster neben der Gildenbank: freigegebene Anfragen mit einem Klick holen (Offiziere) ---------------------------
function UI:ShowBankPickup()
    local B = ns.GuildBank
    local list = B:ToTake()
    local f = self.bankPickup
    if #list == 0 then
        if f then f:Hide() end
        return
    end
    if not f then
        f = CreateFrame("Frame", "ElternabendGildenbankHolen", UIParent, "BackdropTemplate")
        f:SetSize(340, 200)
        f:SetFrameStrata("DIALOG")
        f:SetToplevel(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        T.Backdrop(f, T.colors.navy, 0.97, 0.8)
        f.kicker = T.Text(f, "kicker")
        f.kicker:SetPoint("TOPLEFT", 16, -14)
        f.kicker:SetText("ELTERNABEND · GILDENBANK")
        f.title = T.Text(f, "navActive")
        f.title:SetPoint("TOPLEFT", f.kicker, "BOTTOMLEFT", 0, -6)
        f.lines = T.Text(f, "body")
        f.lines:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
        f.lines:SetPoint("RIGHT", -16, 0)
        f.lines:SetSpacing(2)
        f.status = T.Text(f, "muted")
        f.status:SetPoint("BOTTOMLEFT", 16, 46)
        f.status:SetPoint("RIGHT", -16, 0)
        f.status:SetWordWrap(true)
        f.go = T.Button(f, "Alles holen", 150, "primary")
        f.go:SetPoint("BOTTOMLEFT", 16, 14)
        f.close = T.Button(f, "Später", 100)
        f.close:SetPoint("LEFT", f.go, "RIGHT", 8, 0)
        f.close:SetScript("OnClick", function() f:Hide() end)
        f.go:SetScript("OnClick", function()
            f.go:SetEnabled(false)
            f.status:SetText("Hole …")
            B:TakeAll(f.list, function(i, r, ok)
                f.status:SetText(string.format("%d von %d: %s%s", i, #f.list, r.name or "?", ok and "" or T.Hex("red", " – ging nicht")))
            end, function(got, failed)
                f.go:SetEnabled(true)
                if failed == 0 then
                    f.status:SetText(T.Hex("green", "Alles in deinen Taschen.") .. " Weiter am Briefkasten: Handel » Gildenbank » Anfragen » „Brief vorbereiten“.")
                    f.go:Hide()
                    f.close:SetText("Schließen")
                else
                    f.status:SetText(got .. " geholt, " .. T.Hex("red", failed .. " ging nicht")
                        .. " – bitte selbst aus der Gildenbank nehmen (Platz in den Taschen? Tageslimit?).")
                end
            end)
        end)
        self.bankPickup = f
    end
    f.list = list
    f.title:SetText(#list == 1 and "1 freigegebene Anfrage" or (#list .. " freigegebene Anfragen"))
    local lines = {}
    for i, r in ipairs(list) do
        if i > 6 then
            table.insert(lines, T.Hex("muted", "… und " .. (#list - 6) .. " weitere"))
            break
        end
        table.insert(lines, (r.qty > 1 and (r.qty .. "x ") or "") .. (r.name or "?") .. T.Hex("muted", " für " .. ns.ShortName(r.who)))
    end
    f.lines:SetText(table.concat(lines, "\n"))
    f:SetHeight(130 + math.min(#list, 7) * 17)
    f.status:SetText("")
    f.go:Show()
    f.go:SetEnabled(true)
    f.close:SetText("Später")
    f:ClearAllPoints()
    if GuildBankFrame and GuildBankFrame:IsShown() then
        f:SetPoint("TOPLEFT", GuildBankFrame, "TOPRIGHT", 8, 0)
    else
        f:SetPoint("CENTER", 300, 100)
    end
    f:Show()
end

ns:Listen("GUILDBANK_READY", function() UI:ShowBankPickup() end)
pcall(ns.On, ns, "GUILDBANKFRAME_CLOSED", function() if UI.bankPickup then UI.bankPickup:Hide() end end)
pcall(ns.On, ns, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function()
    if UI.bankPickup and not ns.GuildBank.bankOpen then UI.bankPickup:Hide() end
end)
