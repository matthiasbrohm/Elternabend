-- Raid-Reiter: Mit der Abgleich-App zeigt die Kachel „Raid“ den Stand der Webseitendaten und einen Knopf „Neu laden“.

local function Welt(stamp)
    local w = world({ guild = "Elternabend", roster = { { name = "Anna Sturmwind", online = true } } })
    if stamp then w.env.ElternabendAbgleich = { v = 1, zeit = stamp } end
    w:fire("ADDON_LOADED", "Elternabend")
    w:fire("PLAYER_LOGIN")
    w:fire("PLAYER_ENTERING_WORLD", true, false)
    w:fire("GUILD_ROSTER_UPDATE")
    w:advance(30)
    w.ns.UI:Show("raid")
    return w
end

test("Neu laden: mit App Knopf und Stand, ohne App nichts", function()
    local w = Welt(nil)
    local p = w.ns.UI.panels.raid
    p:Refresh()
    check(not p.reload:IsShown(), "Knopf ohne App sichtbar")
    noErrors(w)

    local w2
    w2 = world({ guild = "Elternabend" })
    local now = w2.env.time()
    w = Welt(now - 20 * 60)
    p = w.ns.UI.panels.raid
    p:Refresh()
    check(p.reload:IsShown(), "Knopf fehlt")
    local reloaded = false
    w.env.ReloadUI = function() reloaded = true end
    w:call(p.reload:GetScript("OnClick"), p.reload)
    check(reloaded, "kein /reload")
    noErrors(w)
end)

test("Neu laden: Alter als Text", function()
    local w = Welt(nil)
    local S = w.ns.Sync
    equal(S.AgeText(nil), nil)
    local t = 1800000000
    check(S.AgeText(t, t + 30):find("gerade eben", 1, true), S.AgeText(t, t + 30))
    check(S.AgeText(t, t + 14 * 60):find("vor 14 Min", 1, true), S.AgeText(t, t + 14 * 60))
    check(S.AgeText(t, t + 3 * 3600):find("vor 3 Std", 1, true), S.AgeText(t, t + 3 * 3600))
    noErrors(w)
end)
