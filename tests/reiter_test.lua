-- Neue Reiterstruktur: Start, Gilde, Kalender, Gruppen, Raid, Handel, Pinnwand, Leitung;
-- Ansichten rechts in der Unterleiste (Übersicht, Beute); Notizen als Knopf oben rechts

local function Sichtbar(UI)
    local out = {}
    for _, key in ipairs({ "start", "mitglieder", "kalender", "gruppen", "raid", "gildenbank", "pinnwand", "leitung" }) do
        if UI.tabs[key]:IsShown() then table.insert(out, key) end
    end
    return table.concat(out, ",")
end

test("Reiter: Mitglied sieht 7 Reiter, Leitung 8; Handel und Beute mit Unterreitern", function()
    local w = login({ guild = "Elternabend", roster = { { name = "Anna Sturmwind", online = true } } })
    w:advance(30)
    local UI = w.ns.UI
    UI:Show("start")
    equal(Sichtbar(UI), "start,mitglieder,kalender,gruppen,raid,gildenbank,pinnwand")
    -- Handel: Gildenmarkt zuerst, dann Gildenbank und Berufe
    w:call(UI.tabs.gildenbank:GetScript("OnClick"), UI.tabs.gildenbank)
    equal(UI.currentTab, "markt")
    check(UI.subTabs.gildenbank:IsShown() and UI.subTabs.berufe:IsShown(), "Unterreiter von Handel fehlen")
    UI:Show("berufe")
    UI:Show("start")
    w:call(UI.tabs.gildenbank:GetScript("OnClick"), UI.tabs.gildenbank)
    equal(UI.currentTab, "berufe") -- zuletzt benutzter Unterreiter
    -- Raid: Beute mit Ansichten rechts
    UI:Show("sr")
    check(UI.viewTabs.sr:IsShown() and UI.viewTabs.history:IsShown(), "Ansichten der Beute fehlen")
    UI:Show("history")
    check(not UI.viewTabs.raidgruppen:IsShown(), "Ansichten der Übersicht bei Beute")
    UI:Show("raid")
    check(UI.viewTabs.raidgruppen:IsShown() and UI.viewTabs.abstimmung:IsShown(), "Ansichten der Übersicht fehlen")
    check(not UI.viewTabs.sr:IsShown(), "Ansichten der Beute bei Übersicht")
    check(UI.subTabs.raidwunsch == nil and UI.panels.raidwunsch == nil, "Raidwünsche noch da")
    -- Beute merkt sich die Ansicht
    UI:Show("history")
    UI:Show("taktik")
    w:call(UI.subTabs.sr:GetScript("OnClick"), UI.subTabs.sr)
    equal(UI.currentTab, "history")
    -- Notizen oben rechts
    w:call(UI.notesButton:GetScript("OnClick"), UI.notesButton)
    equal(UI.currentTab, "notizen")
    -- keine Ruhmeshalle mehr
    check(UI.panels.fame == nil and UI.subTabs.fame == nil, "Ruhmeshalle noch da")
    noErrors(w)
end)

test("Reiter: Leitung mit Chronik, Anfragen und Quiz – Webseite unter Raid", function()
    local w = login({ guild = "Elternabend", officer = true, rank = "Gildenleitung", rankIndex = 0,
        roster = { { name = "Anna Sturmwind", online = true } } })
    w:advance(30)
    local UI = w.ns.UI
    UI:Show("start")
    equal(Sichtbar(UI), "start,mitglieder,kalender,gruppen,raid,gildenbank,pinnwand,leitung")
    w:call(UI.tabs.leitung:GetScript("OnClick"), UI.tabs.leitung)
    equal(UI.currentTab, "leitung")
    check(UI.subTabs.quiz:IsShown(), "Quiz fehlt unter Leitung")
    check(not UI.subTabs.web:IsShown(), "Webseite noch unter Leitung")
    -- Quiz öffnet sein Fenster, der Reiter bleibt
    local opened = false
    w.ns.Quiz.Open = function() opened = true end
    w:call(UI.subTabs.quiz:GetScript("OnClick"), UI.subTabs.quiz)
    check(opened, "Quiz nicht geöffnet")
    equal(UI.currentTab, "leitung")
    -- Webseite jetzt unter Raid
    UI:Show("raid")
    check(UI.subTabs.web:IsShown(), "Webseite fehlt unter Raid")
    UI:Show("web")
    equal(UI.currentTab, "web")
    check(UI.subTabs.raid:IsShown() and UI.tabs.raid.underline:IsShown(), "Webseite gehört nicht zum Raid")
    noErrors(w)
end)

test("Reiter: Raid » Webseite nur für Leitung und Raidleitung, nicht für Mitglieder", function()
    local w = login({ guild = "Elternabend", raid = true, roster = { { name = "Anna Sturmwind", online = true } } })
    w:advance(30)
    local UI, ns = w.ns.UI, w.ns
    UI:Show("raid")
    ns.IsTrusted = function() return false end
    UI:Show("raid")
    check(not UI.subTabs.web:IsShown(), "Webseite für Mitglied sichtbar")
    UI:Show("web")
    check(UI.currentTab ~= "web", "Webseite für Mitglied geöffnet")
    -- Assistent im Raid (Raidleitung ohne Offiziersrang)
    ns.IsTrusted = function() return true end
    UI:Show("raid")
    check(UI.subTabs.web:IsShown(), "Webseite fehlt für Raidleitung")
    noErrors(w)
end)

test("Reiter: Wer nur einladen darf, sieht unter Leitung nur die Anfragen", function()
    local w = login({ guild = "Elternabend", roster = { { name = "Anna Sturmwind", online = true } } })
    w.env.CanGuildInvite = function() return true end
    w:advance(30)
    local UI = w.ns.UI
    UI:Show("start")
    check(UI.tabs.leitung:IsShown(), "Leitung fehlt für Einlader")
    w:call(UI.tabs.leitung:GetScript("OnClick"), UI.tabs.leitung)
    equal(UI.currentTab, "gilde")
    check(not UI.subTabs.leitung:IsShown() and not UI.subTabs.quiz:IsShown(), "Chronik/Quiz für Einlader sichtbar")
    UI:Show("leitung")
    check(UI.currentTab ~= "leitung", "Chronik für Einlader geöffnet")
    noErrors(w)
end)

test("Befehl /ea ruhm verweist auf die Webseite", function()
    local w = login({ guild = "Elternabend", roster = { { name = "Anna Sturmwind", online = true } } })
    w:advance(5)
    w:clear()
    w:slash("/ea ruhm")
    seen(w, "print", "ruhmeshalle.html")
    noErrors(w)
end)
