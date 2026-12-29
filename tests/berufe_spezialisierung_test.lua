-- Berufs-Spezialisierung (Drachen, Elementar, Stamm …), erkannt an typischen Rezepten

local ROSTER = { { name = "Anna Sturmwind", online = true }, { name = "Bert Eichenfaust", online = true },
    { name = "Cora Silberblatt" }, { name = "Dora Funkelstein" } }

local function Fill(w)
    local function Add(name, prof, recipes)
        w.ns.db.professions[w.ns.NameKey(name)] = { name = name, time = 1,
            profs = { { name = prof, level = 300, max = 300, recipes = recipes } } }
    end
    Add("Anna Sturmwind", "Lederverarbeitung", { 2149, 10619, 10650 })
    -- Stammeslederer mit Drachenhelm und -gamaschen aus WoW Forever: bleibt Stamm
    Add("Bert Eichenfaust", "Lederverarbeitung", { 10621, 10647, 1254968, 1254970 })
    Add("Cora Silberblatt", "Lederverarbeitung", { 2149 })
    Add("Dora Funkelstein", "Schmiedekunst", { 9954 })
end

test("Spezialisierung: eindeutig erkannt, sonst keine Angabe", function()
    local w = login({ guild = "Elternabend", roster = ROSTER })
    local P = w.ns.Professions
    local function Key(...)
        local s = P:Spec({ name = "x", recipes = { ... } })
        return s and s.key
    end
    equal(Key(2149, 10619), "drachen")
    equal(Key(10630), "elementar")
    equal(Key(10621, 1254968, 1254970), "stamm")
    equal(Key(9974), "ruestung")
    equal(Key(10011), "waffen")
    equal(Key(12899), "gnomen")
    equal(Key(12716), "goblin")
    equal(Key(2149), nil)
    equal(Key(10619, 10621), nil, "widersprüchliche Rezepte")
    equal(P:Spec({ name = "Kochkunst" }), nil)
    -- jedes Rezept gehört zu genau einer Spezialisierung
    local seenId = {}
    for _, s in ipairs(P.SPECS) do
        for _, id in ipairs(s.recipes) do
            check(not seenId[id], "Rezept doppelt: " .. id)
            seenId[id] = true
        end
    end
    noErrors(w)
end)

test("Spezialisierung: Filter-Menü im Reiter Berufe", function()
    local w = login({ guild = "Elternabend", roster = ROSTER })
    w:advance(30)
    Fill(w)
    local UI = w.ns.UI
    UI:Show("berufe")
    local p = UI.panels.berufe
    local function Click(label)
        w:call(p.filterBtn:GetScript("OnClick"), p.filterBtn)
        for _, b in ipairs(p.filterMenu.buttons) do
            if b:IsShown() and (b:GetText() or ""):find(label, 1, true) then return w:call(b:GetScript("OnClick"), b) end
        end
        error("nicht im Menü: " .. label)
    end
    Click("» Drachen  (1)")
    equal(p.specFilter, "drachen")
    Click("» Rüstung  (1)")
    equal(p.profFilter, "Schmiedekunst")
    Click("Lederverarbeitung  (3)")
    equal(p.specFilter, nil)
    check(p.summary:GetText():find("^3 Charaktere"), p.summary:GetText())
    p.specFilter = "stamm"
    p:Refresh()
    check(p.summary:GetText():find("^1 Charakter mit") and p.summary:GetText():find("Stammeslederverarbeitung"), p.summary:GetText())
    p.byRecipe = true
    p:Refresh()
    p.byRecipe = false
    p.specFilter = "elementar"
    p:Refresh()
    check(p.summary:GetText():find("Niemand mit Elementarlederverarbeitung"), p.summary:GetText())
    equal(w.ns.Professions:NameWithSpec(w.ns.db.professions[w.ns.NameKey("Anna Sturmwind")].profs[1]), "Lederverarbeitung (Drachen)")
    noErrors(w)
end)
