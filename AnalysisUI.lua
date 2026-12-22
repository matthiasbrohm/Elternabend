-- Elternabend: Gilde » Auswertung
-- Oben die Filter, links die Trefferliste (Klick = anflüstern), rechts die Zahlen als Balken bzw. Raster –
-- ein Klick auf einen Balken oder ein Feld filtert danach. Gildenleitung, Offiziere und Raidleitung haken Spieler an und
-- schreiben ihnen einen gemeinsamen Text (Analysis:Send).
local _, ns = ...
local T = ns.Theme
local UI = ns.UI

local LEFT_W = 690
local BARS = 14

local function ClassHex(classFile)
    local color = classFile and RAID_CLASS_COLORS[classFile]
    return color and color.colorStr or T.hex.cream
end

local function Tell(name)
    if ChatFrame_SendTell then ChatFrame_SendTell(name)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(name) end
end

function UI:CreateAnalysisPanel()
    local p = self:NewPanel()
    local A, P = ns.Analysis, ns.Profile
    local RIGHT_W = self.CONTENT_W - LEFT_W - 12
    p.filter = {}
    p.checked = {}      -- Schlüssel der Spieler (Main), an die der Text gehen soll
    p.view = "classes"
    local f = p.filter

    -- Aufklappmenü, eins für alle Filterknöpfe -------------------------------------------------
    local menu = T.Panel(p)
    menu:SetFrameStrata("DIALOG")
    menu:EnableMouse(true)
    menu:Hide()
    menu.buttons = {}
    p.menu = menu
    local function OpenMenu(anchor, entries, current, pick)
        if menu:IsShown() and menu.anchor == anchor then menu:Hide() return end
        menu.anchor = anchor
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
        menu:SetWidth(182)
        for i, e in ipairs(entries) do
            local b = menu.buttons[i]
            if not b then
                b = T.Button(menu, "", 170)
                b:SetHeight(22)
                b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
                menu.buttons[i] = b
            end
            b:SetText(e.value == current and T.Hex("goldBright", e.label) or e.label)
            b:SetScript("OnClick", function()
                menu:Hide()
                pick(e.value)
                p:Refresh()
            end)
            b:Show()
        end
        for i = #entries + 1, #menu.buttons do menu.buttons[i]:Hide() end
        menu:SetHeight(10 + #entries * 24)
        menu:Show()
    end

    -- Filterleiste -------------------------------------------------------------------------------
    p.search = T.EditBox(p, 120, "Name suchen …")
    p.search:SetPoint("TOPLEFT")
    p.search:SetScript("OnTextChanged", function(_, user)
        if user then f.text = p.search:GetText() p:Refresh() end
    end)
    local prev = p.search
    p.buttons = {}
    local function Filter(key, width, onClick)
        local b = T.Button(p, "", width)
        b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        b:SetScript("OnClick", function() onClick(b) end)
        prev, p.buttons[key] = b, b
        return b
    end
    local function FromBars(list, all)
        local out = { { label = all } }
        for _, x in ipairs(list) do table.insert(out, { label = x.label .. "  (" .. x.n .. ")", value = x.value }) end
        return out
    end
    Filter("class", 112, function(b)
        OpenMenu(b, FromBars(A:Classes(f), "Alle Klassen"), f.class, function(v) f.class = v end)
    end)
    Filter("race", 108, function(b)
        OpenMenu(b, FromBars(A:Races(f), "Alle Rassen"), f.race, function(v) f.race = v end)
    end)
    Filter("role", 92, function(b)
        OpenMenu(b, FromBars(A:Roles(f), "Alle Rollen"), f.role, function(v) f.role = v end)
    end)
    Filter("level", 88, function(b)
        local e = { { label = "Alle Stufen" } }
        for _, l in ipairs(A.LEVELS) do table.insert(e, { label = l.label, value = l.key }) end
        OpenMenu(b, e, f.level, function(v) f.level = v end)
    end)
    Filter("day", 82, function(b)
        local e = { { label = "Alle Tage" } }
        for d, day in ipairs(P.DAYS) do table.insert(e, { label = day, value = d }) end
        OpenMenu(b, e, f.day, function(v) f.day, f.noTimes = v, nil end)
    end)
    Filter("slot", 112, function(b)
        local e = { { label = "Jede Zeit" } }
        for s, slot in ipairs(P.SLOTS) do table.insert(e, { label = slot.label .. "  (" .. slot.hint .. ")", value = s }) end
        table.insert(e, { label = "Keine Angabe", value = "none" })
        OpenMenu(b, e, f.noTimes and "none" or f.slot, function(v)
            f.noTimes = v == "none" or nil
            f.slot = v ~= "none" and v or nil
            if f.noTimes then f.day = nil end
        end)
    end)
    Filter("wish", 104, function(b)
        local list = A:Wishes(f)
        local e = { { label = "Raiden: alle" }, { label = "Ja oder ab und zu  (" .. (list[1].n + list[2].n) .. ")", value = "yes" } }
        for _, x in ipairs(list) do table.insert(e, { label = x.label .. "  (" .. x.n .. ")", value = x.value }) end
        OpenMenu(b, e, f.wish, function(v) f.wish = v end)
    end)
    Filter("mains", 84, function() f.mains = not f.mains or nil p:Refresh() end):SetText("Nur Mains")
    Filter("online", 66, function() f.online = not f.online or nil p:Refresh() end):SetText("Online")
    Filter("reset", 28, function()
        wipe(f)
        p.search:SetText("")
        p.search:ClearFocus()
        p:Refresh()
    end):SetText("X")
    p.buttons.reset:HookScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Alle Filter zurücksetzen")
        GameTooltip:Show()
    end)
    p.buttons.reset:HookScript("OnLeave", GameTooltip_Hide)

    -- Trefferliste -------------------------------------------------------------------------------
    local columns = {
        { key = "name", label = "Charakter", x = 24, w = 150 },
        { key = "class", label = "Klasse", x = 178, w = 80 },
        { key = "race", label = "Rasse", x = 262, w = 94 },
        { key = "level", label = "St.", x = 358, w = 26 },
        { key = "role", label = "Rolle", x = 388, w = 46 },
        { key = "times", label = "Spielt meist", x = 438, w = 142 },
        { key = "status", label = "Status", x = 584 },
    }
    p.list = self.CreateList(p, columns, function(row)
        row.check = T.Checkbox(row, "")
        row.check:SetWidth(20)
        row.check:SetPoint("LEFT", 4, 0)
        row.check.onChange = function(on)
            if row.data then p.checked[row.data.player.key] = on or nil end
            p:Refresh()
        end
    end)
    p.list.panel:SetPoint("TOPLEFT", 0, -34)
    p.list.panel:SetPoint("BOTTOMLEFT", 0, 34)
    p.list.panel:SetWidth(LEFT_W)
    p.empty = T.Text(p.list.panel, "muted", "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetText("Niemand passt zu diesen Filtern.")
    p.list.onClick = function(_, d)
        if A:IsMe(d.player) then return end
        if d.player.onlineAs then
            Tell(d.player.onlineAs.name)
        else
            ns.Print((ns.ShortName(d.player.name) or d.player.name) .. " ist gerade nicht online.")
        end
    end
    p.list.onEnter = function(row, d)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|c" .. ClassHex(d.e.classFile) .. d.e.display .. "|r")
        if d.player ~= d.e then GameTooltip:AddLine("Twink von " .. d.player.display, 1, 1, 1) end
        local main, also = P:RoleOf(d.e.key, d.e.classFile)
        if main then GameTooltip:AddLine("Rolle: " .. P.RoleText(main, also), 1, 1, 1, true) end
        local times = P.TimesText(d.times)
        GameTooltip:AddLine(times ~= "" and ("Spielt meist: " .. times) or "Noch keine Spielzeiten eingetragen", 0.95, 0.86, 0.6, true)
        GameTooltip:AddLine("Willst du raiden? " .. (d.wish and P.WISHES[d.wish].label or "keine Antwort"), 0.95, 0.86, 0.6, true)
        if (d.note or "") ~= "" then GameTooltip:AddLine("„" .. d.note .. "“", 1, 1, 1, true) end
        if d.player.onlineAs and not A:IsMe(d.player) then
            GameTooltip:AddLine("Klick: " .. d.player.onlineAs.display .. " anflüstern", 0.84, 0.69, 0.35)
        end
        GameTooltip:Show()
    end

    -- Unter der Liste: Anzahl und Text an mehrere -------------------------------------------------
    p.count = T.Text(p, "small")
    p.count:SetPoint("BOTTOMLEFT", 2, 8)
    p.write = T.Button(p, "Angehakte anschreiben", 190, "primary")
    p.write:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", LEFT_W, 0)
    p.write:SetScript("OnClick", function() UI:ShowGroupWhisper(p) end)
    p.all = T.Button(p, "Online anhaken", 130)
    p.all:SetPoint("RIGHT", p.write, "LEFT", -6, 0)
    p.all:SetScript("OnClick", function()
        if next(p.checked) then
            wipe(p.checked)
        else
            for _, r in ipairs(p.rows or {}) do
                if r.player.onlineAs and not A:IsMe(r.player) then p.checked[r.player.key] = true end
            end
        end
        p:Refresh()
    end)

    -- Rechts: Zahlen ----------------------------------------------------------------------------
    local card = T.Panel(p)
    card:SetPoint("TOPRIGHT", 0, -34)
    card:SetPoint("BOTTOMRIGHT")
    card:SetWidth(RIGHT_W)
    local VIEWS = { { "classes", "Klassen" }, { "races", "Rassen" }, { "roles", "Rollen" }, { "times", "Zeiten" }, { "raid", "Raiden" } }
    p.views = {}
    for i, v in ipairs(VIEWS) do
        local b = T.Button(card, v[2], 68)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 72, -12)
        b:SetScript("OnClick", function() p.view = v[1] p:Refresh() end)
        p.views[v[1]] = b
    end
    p.info = T.Text(card, "muted")
    p.info:SetPoint("BOTTOMLEFT", 14, 12)
    p.info:SetPoint("BOTTOMRIGHT", -14, 12)
    p.info:SetSpacing(3)

    p.bars = {}
    local BAR_X, BAR_W = 118, RIGHT_W - 118 - 60
    for i = 1, BARS do
        local b = CreateFrame("Button", nil, card)
        b:SetPoint("TOPLEFT", 12, -50 - (i - 1) * 24)
        b:SetPoint("RIGHT", -12, 0)
        b:SetHeight(22)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        b.label = T.Text(b, "small")
        b.label:SetPoint("LEFT", 2, 0)
        b.label:SetWidth(BAR_X - 16)
        b.label:SetWordWrap(false)
        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetPoint("LEFT", BAR_X - 12, 0)
        b.fill:SetHeight(12)
        b.num = T.Text(b, "small")
        b.num:SetPoint("LEFT", b.fill, "RIGHT", 6, 0)
        b:SetScript("OnClick", function()
            local key = p.view == "classes" and "class" or p.view == "races" and "race" or p.view == "raid" and "wish" or "role"
            f[key] = f[key] ~= b.value and b.value or nil -- noch ein Klick hebt den Filter auf
            p:Refresh()
        end)
        p.bars[i] = b
    end

    -- Zeiten: Wochentage × Tageszeiten, je mehr Spieler, desto heller
    p.grid = CreateFrame("Frame", nil, card)
    p.grid:SetPoint("TOPLEFT", 12, -50)
    p.grid:SetPoint("RIGHT", -12, 0)
    p.grid:SetHeight(230)
    p.cells = {}
    local CW, CH, CX = 36, 34, 72
    for s, slot in ipairs(P.SLOTS) do
        local l = T.Text(p.grid, "small")
        l:SetPoint("TOPLEFT", 2, -30 - (s - 1) * (CH + 4))
        l:SetText(slot.label)
        p.cells[s] = {}
        for d, day in ipairs(P.DAYS) do
            if s == 1 then
                local h = T.Text(p.grid, "kicker", "CENTER")
                h:SetPoint("TOPLEFT", CX + (d - 1) * (CW + 4), -2)
                h:SetWidth(CW)
                h:SetText(day:upper())
            end
            local b = CreateFrame("Button", nil, p.grid, "BackdropTemplate")
            b:SetSize(CW, CH)
            b:SetPoint("TOPLEFT", CX + (d - 1) * (CW + 4), -20 - (s - 1) * (CH + 4))
            T.Backdrop(b, T.colors.ink, 0.6, 0.3)
            b.fill = b:CreateTexture(nil, "BORDER")
            b.fill:SetPoint("TOPLEFT", 1, -1)
            b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
            b.num = T.Text(b, "small", "CENTER")
            b.num:SetPoint("CENTER")
            b:SetScript("OnClick", function()
                local same = f.day == d and f.slot == s
                f.day, f.slot, f.noTimes = not same and d or nil, not same and s or nil, nil
                p:Refresh()
            end)
            b:SetScript("OnEnter", function()
                GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
                GameTooltip:AddLine(day .. " " .. slot.short .. " (" .. slot.hint .. ")")
                GameTooltip:AddLine((b.n or 0) .. " Spieler spielen dann meist", 1, 1, 1)
                GameTooltip:AddLine("Klick: links nur diese zeigen", 0.84, 0.69, 0.35)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", GameTooltip_Hide)
            p.cells[s][d] = b
        end
    end
    p.best = T.Text(card, "body")
    p.best:SetPoint("TOPLEFT", p.grid, "TOPLEFT", 2, -186)
    p.best:SetPoint("RIGHT", card, "RIGHT", -14, 0)
    p.best:SetSpacing(4)
    p.noTimes = T.Button(card, "Ohne Angabe zeigen", 170)
    p.noTimes:SetPoint("TOPLEFT", p.best, "BOTTOMLEFT", 0, -12)
    p.noTimes:SetScript("OnClick", function()
        f.noTimes = not f.noTimes or nil
        f.day, f.slot = nil, nil
        p:Refresh()
    end)

    -- Knopf zeigt seinen Filter: golden, wenn gesetzt
    local function Label(key, value, all)
        p.buttons[key]:SetText(value and T.Hex("goldBright", value) or all)
        p.buttons[key]:SetSelected(value ~= nil)
    end
    local function LabelOf(list, value)
        for _, x in ipairs(list) do if x.value == value then return x.label end end
        return value == "?" and "noch unbekannt" or tostring(value)
    end

    function p:Refresh()
        local rows = A:Rows(f)
        self.rows = rows
        local officer = A:MaySend()
        Label("class", f.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[f.class] or LabelOf(A:Classes(f), f.class)), "Klasse")
        Label("race", f.race and (f.race == "?" and "unbekannt" or f.race), "Rasse")
        Label("role", f.role and (P.ROLE_LABEL[f.role] or "ohne Rolle"), "Rolle")
        local lvl
        for _, l in ipairs(A.LEVELS) do if l.key == f.level then lvl = l.label end end
        Label("level", lvl, "Stufe")
        Label("day", f.day and P.DAYS[f.day], "Tag")
        Label("slot", f.noTimes and "Keine Angabe" or f.slot and P.SLOTS[f.slot].label, "Tageszeit")
        Label("wish", f.wish and (f.wish == "yes" and "will raiden" or f.wish == "none" and "ohne Antwort" or P.WISHES[f.wish].label), "Raiden")
        self.buttons.mains:SetSelected(f.mains)
        self.buttons.online:SetSelected(f.online)

        self.list:SetData(rows, function(row, d)
            local e, c = d.e, row.cols
            local me = A:IsMe(d.player)
            row.check:SetShown(officer and not me)
            row.check:SetChecked(self.checked[d.player.key])
            c.name:SetText("|c" .. ClassHex(e.classFile) .. e.display .. "|r")
            c.class:SetText(T.Hex("muted", e.class or ""))
            c.race:SetText(T.Hex("muted", d.race or "?"))
            c.level:SetText(e.level or "")
            local main, also = P:RoleOf(e.key, e.classFile)
            c.role:SetText(P.RoleIcons(main, also, 12))
            local times = P.TimesText(d.times)
            c.times:SetText(times ~= "" and times or T.Hex("dim", "keine Angabe"))
            local on = d.player.onlineAs
            c.status:SetText(on and T.Hex("green", on == e and "online" or ("als " .. (on.display:match("^%S+") or ""))) or T.Hex("dim", "offline"))
        end)
        self.empty:SetShown(#rows == 0)

        local players, online, seen = 0, 0, {}
        for _, r in ipairs(rows) do
            if not seen[r.player] then
                seen[r.player] = true
                players = players + 1
                if r.player.onlineAs then online = online + 1 end
            end
        end
        self.count:SetText(#rows .. (#rows == 1 and " Charakter" or " Charaktere") .. "  ·  " .. players .. " Spieler  ·  "
            .. T.Hex("green", online .. " online"))
        local picked = #self:Picked()
        self.write:SetShown(officer)
        self.all:SetShown(officer)
        self.all:SetText(next(self.checked) and "Haken entfernen" or "Online anhaken")
        self.write:SetText("Anschreiben (" .. picked .. " online)")
        self.write:SetEnabled(picked > 0 or A.sending ~= nil)

        for key, b in pairs(self.views) do b:SetSelected(key == self.view) end
        local times = self.view == "times"
        self.grid:SetShown(times)
        self.best:SetShown(times)
        self.noTimes:SetShown(times)
        local data = times and {} or self.view == "classes" and A:Classes(f) or self.view == "races" and A:Races(f)
            or self.view == "raid" and A:Wishes(f) or A:Roles(f)
        local max = 1
        for _, x in ipairs(data) do max = math.max(max, x.n) end
        local current = self.view == "classes" and f.class or self.view == "races" and f.race or self.view == "roles" and f.role
            or self.view == "raid" and f.wish
        for i, b in ipairs(self.bars) do
            local x = data[i]
            b:SetShown(x ~= nil)
            b.value = x and x.value
            if x then
                local dim = current and current ~= x.value and not (current == "yes" and (x.value == 1 or x.value == 2))
                b.label:SetText(x.value == current and T.Hex("goldBright", x.label) or x.label)
                b.num:SetText(x.n)
                b.fill:SetWidth(math.max(2, BAR_W * x.n / max))
                local col = x.color
                local hex = x.tone and T.hex[x.tone] -- „ff8cd97f“: Deckkraft, Rot, Grün, Blau
                if hex then
                    col = { r = tonumber(hex:sub(3, 4), 16) / 255, g = tonumber(hex:sub(5, 6), 16) / 255, b = tonumber(hex:sub(7, 8), 16) / 255 }
                end
                if col then b.fill:SetColorTexture(col.r, col.g, col.b, dim and 0.35 or 0.9)
                else b.fill:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], dim and 0.35 or 0.9) end
            end
        end
        if times then self:RefreshTimes()
        elseif self.view == "races" then
            self.info:SetText((self.missing or 0) > 0
                and ("Bei " .. self.missing .. " Charakteren hat das Spiel die Rasse noch nicht verraten. Das Addon fragt weiter nach.")
                or "Klick auf einen Balken filtert die Liste.")
        elseif self.view == "raid" then
            local _, with, total = A:Wishes(f)
            self.info:SetText(with .. " von " .. total .. " Spielern haben „Willst du raiden?“ beantwortet. Eintragen: Gilde » Spielzeiten.")
        elseif self.view == "roles" then
            self.info:SetText("Mit „kann auch“ – wer mehrere Rollen spielt, zählt bei jeder. Eintragen: Gilde » Mitglieder » „Meine Rollen“.")
        else
            self.info:SetText("Klick auf einen Balken filtert die Liste.")
        end
    end

    function p:RefreshTimes()
        local t = A:Times(f)
        local best = {}
        for s, slot in ipairs(P.SLOTS) do
            for d = 1, 7 do
                local b, n = self.cells[s][d], t[d][s]
                b.n = n
                b.num:SetText(n > 0 and n or "")
                b.fill:SetColorTexture(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3], t.max > 0 and 0.75 * n / t.max or 0)
                local sel = (f.day or f.slot) and (not f.day or f.day == d) and (not f.slot or f.slot == s)
                local c = sel and T.colors.cream or T.colors.gold
                b:SetBackdropBorderColor(c[1], c[2], c[3], sel and 1 or 0.3)
                if n > 0 then table.insert(best, { n = n, d = d, s = s, text = P.DAYS[d] .. " " .. slot.short .. " (" .. n .. ")" }) end
            end
        end
        table.sort(best, function(a, b)
            if a.n ~= b.n then return a.n > b.n end
            if a.d ~= b.d then return a.d < b.d end
            return a.s < b.s
        end)
        local top = {}
        for i = 1, math.min(3, #best) do top[i] = best[i].text end
        self.best:SetText(#top > 0 and ("Am meisten los:\n" .. T.Hex("goldBright", table.concat(top, "  ·  "))) or "Noch keine Spielzeiten eingetragen.")
        self.noTimes:SetSelected(f.noTimes)
        self.info:SetText(t.with .. " von " .. t.total .. " Spielern haben ihre Spielzeiten eingetragen. Die Zahlen zeigen nur diese.")
    end

    -- Angehakte, die online sind (auch wenn sie der Filter gerade ausblendet)
    function p:Picked()
        local out = {}
        for _, m in ipairs(ns.Members.mains) do
            if self.checked[m.key] and m.onlineAs then table.insert(out, m) end
        end
        return out
    end

    -- Rassen nachfragen, solange der Reiter offen ist: Das Spiel kennt sie oft erst beim zweiten Mal
    local function Ask(try)
        if not p:IsShown() then return end
        local found, missing = A:LoadRaces()
        local changed = found > 0 or p.missing ~= missing
        p.missing = missing
        if changed then p:Refresh() end
        if missing > 0 and try < 10 then C_Timer.After(3, function() Ask(try + 1) end) end
    end
    p:HookScript("OnShow", function() Ask(1) end)
    p:HookScript("OnHide", function() menu:Hide() end)
    ns:Listen("ANALYSIS_SEND", function() if p:IsShown() then p:Refresh() end end)
    return p
end

-- Fenster: ein Text an alle Angehakten, die online sind
function UI:ShowGroupWhisper(panel)
    local A = ns.Analysis
    local d = self.groupWhisper
    if not d then
        d = CreateFrame("Frame", "ElternabendGruppentext", UIParent, "BackdropTemplate")
        d:SetSize(560, 230)
        d:SetPoint("CENTER", 0, 60)
        d:SetFrameStrata("DIALOG")
        d:SetToplevel(true)
        d:EnableMouse(true)
        T.Backdrop(d, T.colors.navy, 0.97, 0.8)
        tinsert(UISpecialFrames, "ElternabendGruppentext")
        d.title = T.Text(d, "navActive")
        d.title:SetPoint("TOPLEFT", 18, -16)
        d.who = T.Text(d, "muted")
        d.who:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -8)
        d.who:SetWidth(524)
        d.who:SetSpacing(3)
        d.text = T.EditBox(d, 524, "Dein Text, z. B. Hallo {name}, hast du Lust auf …")
        d.text:SetPoint("BOTTOMLEFT", 18, 78)
        d.text:SetMaxLetters(200)
        d.hint = T.Text(d, "muted")
        d.hint:SetPoint("BOTTOMLEFT", 18, 54)
        d.hint:SetWidth(524)
        d.go = T.Button(d, "", 180, "primary")
        d.go:SetPoint("BOTTOMRIGHT", -18, 16)
        d.go:SetScript("OnClick", function()
            if A.sending then A:Stop() return end
            local ok, why = A:Send(d.players, d.text:GetText())
            d.text:ClearFocus()
            if ok then d.running = true end
            d.note = why
            d:Refresh()
        end)
        d.close = T.Button(d, "Schließen", 110)
        d.close:SetPoint("RIGHT", d.go, "LEFT", -8, 0)
        d.close:SetScript("OnClick", function() d:Hide() end)
        function d:Refresh()
            local names = {}
            for i, m in ipairs(self.players) do
                if i <= 12 then table.insert(names, ns.ShortName(m.onlineAs and m.onlineAs.name or m.name)) end
            end
            self.title:SetText("Text an " .. #self.players .. " Spieler")
            self.who:SetText("Geht einzeln geflüstert an: " .. table.concat(names, ", ")
                .. (#self.players > 12 and (" und " .. (#self.players - 12) .. " weitere") or ""))
            if A.sending then
                self.hint:SetText(T.Hex("green", "Wird verschickt: " .. A.sending.sent .. " von " .. A.sending.total))
                self.go:SetText("Anhalten")
            else
                self.hint:SetText(self.note and T.Hex("orange", self.note) or "{name} wird zum Vornamen. Antworten bekommst du als Flüsternachricht.")
                self.go:SetText("An " .. #self.players .. " senden")
            end
        end
        ns:Listen("ANALYSIS_SEND", function()
            if not d:IsShown() then return end
            if d.running and not A.sending then
                d.running = nil
                d.text:SetText("")
                d:Hide()
            else
                d:Refresh()
            end
        end)
        self.groupWhisper = d
    end
    if not A.sending then
        d.players = panel:Picked()
        d.note = nil
    end
    d:Refresh()
    d:Show()
    d:Raise()
end
