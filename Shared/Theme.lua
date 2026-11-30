-- Combat Forever Assistant — Dynamic Race & Class Theme Engine.
-- Provides:
--   - Player Race Crest watermark + thematic accent for the Main Menu (/cfa)
--   - Player Class Crest watermark + class accent for the Rotation Editor
--   - Crisp font outlines + drop shadow across all UI text for high readability
--   - Clean matte dark base (no noisy stains) + /cfa theme diagnostics/preview
local addonName, addon = ...

local Theme = {}
addon.Theme = Theme

local CREST_DIR = "Interface\\AddOns\\" .. addonName .. "\\Textures\\Crests\\"
local FALLBACK_CREST = "Interface\\AddOns\\" .. addonName .. "\\Textures\\CombatForeverAssistant_Background.tga"

-- Race metadata: token -> { key, file, accent (R,G,B) }
local RACE_THEMES = {
    Human              = { key = "Human",              file = "Race_Human.tga",              accent = { 0.95, 0.78, 0.28 } },
    Dwarf              = { key = "Dwarf",              file = "Race_Dwarf.tga",              accent = { 0.85, 0.65, 0.25 } },
    NightElf           = { key = "NightElf",           file = "Race_NightElf.tga",           accent = { 0.68, 0.56, 0.96 } },
    Gnome              = { key = "Gnome",              file = "Race_Gnome.tga",              accent = { 0.95, 0.60, 0.25 } },
    Orc                = { key = "Orc",                file = "Race_Orc.tga",                accent = { 0.88, 0.30, 0.22 } },
    Scourge            = { key = "Undead",             file = "Race_Undead.tga",             accent = { 0.62, 0.45, 0.88 } },
    Undead             = { key = "Undead",             file = "Race_Undead.tga",             accent = { 0.62, 0.45, 0.88 } },
    Tauren             = { key = "Tauren",             file = "Race_Tauren.tga",             accent = { 0.88, 0.58, 0.26 } },
    Troll              = { key = "Troll",              file = "Race_Troll.tga",              accent = { 0.28, 0.82, 0.62 } },
    HighOrderSkyborne  = { key = "HighOrderSkyborne",  file = "Race_HighOrderSkyborne.tga",  accent = { 0.45, 0.78, 1.00 } },
    WindshaperSkyborne = { key = "WindshaperSkyborne", file = "Race_WindshaperSkyborne.tga", accent = { 0.36, 0.88, 0.82 } },
}

local RACE_ALIASES = {
    ["human"]               = "Human",
    ["humano"]              = "Human",
    ["humana"]              = "Human",
    ["dwarf"]               = "Dwarf",
    ["anao"]                = "Dwarf",
    ["ana"]                 = "Dwarf",
    ["nightelf"]            = "NightElf",
    ["night elf"]           = "NightElf",
    ["elfo noturno"]        = "NightElf",
    ["elfa noturna"]        = "NightElf",
    ["gnome"]               = "Gnome",
    ["gnomo"]               = "Gnome",
    ["gnoma"]               = "Gnome",
    ["orc"]                 = "Orc",
    ["scourge"]             = "Undead",
    ["undead"]              = "Undead",
    ["forsaken"]            = "Undead",
    ["morto-vivo"]          = "Undead",
    ["morta-viva"]          = "Undead",
    ["mortovivo"]           = "Undead",
    ["renegado"]            = "Undead",
    ["tauren"]              = "Tauren",
    ["troll"]               = "Troll",
    ["highorderskyborne"]   = "HighOrderSkyborne",
    ["high order"]          = "HighOrderSkyborne",
    ["alta ordem"]          = "HighOrderSkyborne",
    ["skyborne"]            = "HighOrderSkyborne",
    ["windshaperskyborne"]  = "WindshaperSkyborne",
    ["windshaper"]          = "WindshaperSkyborne",
}

-- Class metadata: uppercase token -> { key, file, accent (R,G,B) }
-- Uses classic WoW class colors slightly brightened where needed for dark backgrounds.
local CLASS_THEMES = {
    WARRIOR = { key = "WARRIOR", file = "Class_WARRIOR.tga", accent = { 0.78, 0.61, 0.43 } },
    PALADIN = { key = "PALADIN", file = "Class_PALADIN.tga", accent = { 0.96, 0.55, 0.73 } },
    HUNTER  = { key = "HUNTER",  file = "Class_HUNTER.tga",  accent = { 0.67, 0.83, 0.45 } },
    ROGUE   = { key = "ROGUE",   file = "Class_ROGUE.tga",   accent = { 1.00, 0.96, 0.41 } },
    PRIEST  = { key = "PRIEST",  file = "Class_PRIEST.tga",  accent = { 0.92, 0.94, 1.00 } },
    SHAMAN  = { key = "SHAMAN",  file = "Class_SHAMAN.tga",  accent = { 0.18, 0.58, 0.96 } },
    MAGE    = { key = "MAGE",    file = "Class_MAGE.tga",    accent = { 0.41, 0.80, 0.94 } },
    WARLOCK = { key = "WARLOCK", file = "Class_WARLOCK.tga", accent = { 0.64, 0.53, 0.88 } },
    DRUID   = { key = "DRUID",   file = "Class_DRUID.tga",   accent = { 1.00, 0.52, 0.10 } },
}

local DEFAULT_ACCENT = { 1.0, 0.55, 0.10 }

Theme.previewRace = nil
Theme.previewClass = nil
local refreshListeners = {}

local function normalizeKey(s)
    if type(s) ~= "string" then return "" end
    local fold = {
        ["\195\128"] = "a", ["\195\129"] = "a", ["\195\130"] = "a", ["\195\131"] = "a",
        ["\195\160"] = "a", ["\195\161"] = "a", ["\195\162"] = "a", ["\195\163"] = "a",
        ["\195\137"] = "e", ["\195\138"] = "e", ["\195\169"] = "e", ["\195\170"] = "e",
        ["\195\141"] = "i", ["\195\173"] = "i",
        ["\195\147"] = "o", ["\195\148"] = "o", ["\195\149"] = "o",
        ["\195\179"] = "o", ["\195\180"] = "o", ["\195\181"] = "o",
        ["\195\154"] = "u", ["\195\186"] = "u",
        ["\195\135"] = "c", ["\195\167"] = "c",
    }
    s = (s:gsub("\195[\128-\191]", fold)):lower()
    return (s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function lookupRace(token, localizedName)
    if type(token) == "string" and RACE_THEMES[token] then
        return RACE_THEMES[token]
    end
    local normTok = normalizeKey(token)
    local alias = RACE_ALIASES[normTok]
    if alias and RACE_THEMES[alias] then return RACE_THEMES[alias] end
    local normName = normalizeKey(localizedName)
    alias = RACE_ALIASES[normName]
    if alias and RACE_THEMES[alias] then return RACE_THEMES[alias] end
    if normTok:find("windshaper", 1, true) or normName:find("windshaper", 1, true) then
        return RACE_THEMES.WindshaperSkyborne
    end
    if normTok:find("skyborne", 1, true) or normName:find("skyborne", 1, true) then
        return RACE_THEMES.HighOrderSkyborne
    end
    return nil
end

function Theme.GetRaceInfo()
    if Theme.previewRace then
        local info = lookupRace(Theme.previewRace, Theme.previewRace)
        if info then
            return { key = info.key, crest = CREST_DIR .. info.file, accent = info.accent }
        end
    end
    local locName, token
    if type(UnitRace) == "function" then
        local ok, n, t = pcall(UnitRace, "player")
        if ok then locName, token = n, t end
    end
    local info = lookupRace(token, locName)
    if info then
        return { key = info.key, crest = CREST_DIR .. info.file, accent = info.accent }
    end
    return { key = tostring(token or "Default"), crest = FALLBACK_CREST, accent = DEFAULT_ACCENT }
end

function Theme.GetClassInfo(classTag)
    local key = Theme.previewClass or classTag
    if type(key) ~= "string" or key == "" then
        if type(UnitClass) == "function" then
            local ok, _, cls = pcall(UnitClass, "player")
            if ok and type(cls) == "string" then key = cls end
        end
    end
    key = type(key) == "string" and key:upper() or ""
    local info = CLASS_THEMES[key]
    if info then
        return { key = info.key, crest = CREST_DIR .. info.file, accent = info.accent }
    end
    return { key = (key ~= "" and key or "Default"), crest = FALLBACK_CREST, accent = DEFAULT_ACCENT }
end

-- ---------------------------------------------------------------------------
-- Crisp font outline + dark drop shadow for readability over dark watermarks
-- ---------------------------------------------------------------------------
function Theme.StyleFont(fs, flags)
    if type(fs) ~= "table" or type(fs.GetFont) ~= "function" or type(fs.SetFont) ~= "function" then
        return
    end
    pcall(function()
        local fontPath, fontSize, curFlags = fs:GetFont()
        if not fontPath or fontPath == "" then
            fontPath = "Fonts\\FRIZQT__.TTF"
        end
        if not fontSize or fontSize <= 0 then
            fontSize = 11
        end
        local wantFlags = flags or "OUTLINE"
        if type(curFlags) ~= "string" or not curFlags:find("OUTLINE", 1, true) then
            fs:SetFont(fontPath, fontSize, wantFlags)
        end
        if type(fs.SetShadowColor) == "function" then
            fs:SetShadowColor(0, 0, 0, 0.95)
        end
        if type(fs.SetShadowOffset) == "function" then
            fs:SetShadowOffset(1, -1)
        end
    end)
end

function Theme.StyleTree(root, depth)
    if type(root) ~= "table" then return end
    depth = depth or 0
    if depth > 8 then return end

    if type(root.GetRegions) == "function" then
        local ok, regions = pcall(function() return { root:GetRegions() } end)
        if ok and type(regions) == "table" then
            for _, region in ipairs(regions) do
                if type(region) == "table" and type(region.GetObjectType) == "function" then
                    local okT, oType = pcall(region.GetObjectType, region)
                    if okT and oType == "FontString" then
                        Theme.StyleFont(region)
                    end
                end
            end
        end
    end

    if type(root.GetChildren) == "function" then
        local ok, children = pcall(function() return { root:GetChildren() } end)
        if ok and type(children) == "table" then
            for _, child in ipairs(children) do
                Theme.StyleTree(child, depth + 1)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Clean dark matte panel backdrop + centered subtle watermark crest
-- ---------------------------------------------------------------------------
function Theme.ApplyBackdrop(frame, accentRGB, bgAlpha)
    local rgb = accentRGB or DEFAULT_ACCENT
    local a = bgAlpha or 0.96
    if type(frame.SetBackdrop) == "function" then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = true, tileSize = 8, edgeSize = 1,
            insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
        frame:SetBackdropColor(0.02, 0.02, 0.02, a)
        frame:SetBackdropBorderColor(rgb[1], rgb[2], rgb[3], 0.65)
    end
    if not frame._cfaSolidBg then
        local solidBg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        solidBg:SetTexture("Interface\\Buttons\\WHITE8X8")
        solidBg:SetVertexColor(0.02, 0.02, 0.02, a)
        solidBg:SetAllPoints()
        frame._cfaSolidBg = solidBg
    else
        frame._cfaSolidBg:SetVertexColor(0.02, 0.02, 0.02, a)
    end
end

-- Creates or updates a centered, subtle crest watermark inside `frame`.
-- opts = { alpha = 0.24, scale = 0.76, offsetX = 0, offsetY = -12 }
function Theme.ApplyWatermark(frame, texturePath, opts)
    if type(frame) ~= "table" then return nil end
    opts = opts or {}
    local wm = frame._cfaWatermark
    if not wm then
        wm = frame:CreateTexture(nil, "BORDER", nil, -4)
        frame._cfaWatermark = wm
    end
    wm:SetTexture(texturePath or FALLBACK_CREST)
    wm:SetTexCoord(0, 1, 0, 1)
    wm:SetVertexColor(1, 1, 1, 1)
    wm:SetAlpha(opts.alpha or 0.24)

    local scale = opts.scale or 0.76
    local offsetX = opts.offsetX or 0
    local offsetY = opts.offsetY or -12
    local padX = opts.padX or 36
    local padY = opts.padY or 60

    local function updateSize(w, h)
        w = tonumber(w) or (frame.GetWidth and frame:GetWidth()) or 400
        h = tonumber(h) or (frame.GetHeight and frame:GetHeight()) or 360
        local availW = math.max(96, w - padX)
        local availH = math.max(96, h - padY)
        local size = math.floor(math.min(availW, availH) * scale)
        wm:SetSize(size, size)
        wm:ClearAllPoints()
        wm:SetPoint("CENTER", frame, "CENTER", offsetX, offsetY)
    end

    frame._cfaUpdateWatermarkSize = updateSize
    if not frame._cfaWatermarkSizeHooked then
        frame._cfaWatermarkSizeHooked = true
        frame:HookScript("OnSizeChanged", function(_, w, h)
            if frame._cfaUpdateWatermarkSize then frame._cfaUpdateWatermarkSize(w, h) end
        end)
    end
    updateSize(frame:GetWidth(), frame:GetHeight())
    return wm
end

function Theme.RegisterRefresh(fn)
    if type(fn) == "function" then
        refreshListeners[#refreshListeners + 1] = fn
    end
end

function Theme.RefreshAll()
    for _, fn in ipairs(refreshListeners) do
        pcall(fn)
    end
end

-- ---------------------------------------------------------------------------
-- Chat diagnostic & live preview command: /cfa theme [race <X> | class <X> | reset]
-- ---------------------------------------------------------------------------
function Theme.DebugCommand(rest)
    local function P(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        print("|cff44ddff[CFA theme]|r " .. table.concat(parts, " "))
    end

    rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local sub, val = rest:match("^(%S+)%s*(.*)$")
    sub = sub and sub:lower() or ""
    val = val and val:gsub("^%s+", ""):gsub("%s+$", "") or ""

    if sub == "reset" then
        Theme.previewRace = nil
        Theme.previewClass = nil
        Theme.RefreshAll()
        P("Preview limpo — voltando para sua Raça e Classe reais.")
    elseif sub == "race" and val ~= "" then
        local found = lookupRace(val, val)
        if found then
            Theme.previewRace = found.key
            Theme.RefreshAll()
            P("Preview de Raça ativado:", found.key, "-> abra /cfa para ver o brasão.")
        else
            P("Raça desconhecida:", val, "| Opções: Human, Dwarf, NightElf, Gnome, Orc, Undead, Tauren, Troll, HighOrderSkyborne, WindshaperSkyborne")
        end
        return
    elseif sub == "class" and val ~= "" then
        local up = val:upper()
        if CLASS_THEMES[up] then
            Theme.previewClass = up
            Theme.RefreshAll()
            P("Preview de Classe ativado:", up, "-> abra o Editor de Rotação para ver o brasão.")
        else
            P("Classe desconhecida:", val, "| Opções: WARRIOR, PALADIN, HUNTER, ROGUE, PRIEST, SHAMAN, MAGE, WARLOCK, DRUID")
        end
        return
    end

    local raceInfo = Theme.GetRaceInfo()
    local classInfo = Theme.GetClassInfo()
    local locRace, rawRace = UnitRace("player")
    local locClass, rawClass = UnitClass("player")
    P("===== DIAGNÓSTICO DE TEMA (RAÇA & CLASSE) =====")
    P(string.format("Raça real: %s (%s) | Ativa: %s | Textura: %s",
        tostring(locRace), tostring(rawRace), tostring(raceInfo.key), tostring(raceInfo.crest)))
    P(string.format("Classe real: %s (%s) | Ativa: %s | Textura: %s",
        tostring(locClass), tostring(rawClass), tostring(classInfo.key), tostring(classInfo.crest)))
    P("Dica de teste: /cfa theme race Orc  |  /cfa theme class PRIEST  |  /cfa theme reset")
end
