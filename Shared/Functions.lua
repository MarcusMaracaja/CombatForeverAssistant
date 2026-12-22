-- Combat Forever Assistant — Shared utility functions (generic layer).
-- Exposed on the global addon namespace so ANY class module (Hunter, Shaman,
-- Druid, future classes) can consume them without duplicating code or
-- depending on another class folder.
--
-- Load order: after Core.lua, before Shared\Predicates.lua and class modules.
local _, addon = ...

-- ---------------------------------------------------------------------------
-- Safe number, boolean & string guards (WoW Forever degrades reads to secrets).
-- ---------------------------------------------------------------------------
function addon.IsSecretValue(v)
    if v == nil then return false end
    if type(_G.issecretvalue) ~= "function" then return false end
    local ok, secret = pcall(_G.issecretvalue, v)
    return ok and secret == true
end

function addon.SafeNumber(v, fallback)
    if type(v) ~= "number" then return fallback end
    if addon.IsSecretValue(v) then return fallback end
    if v ~= v or v == math.huge or v == -math.huge then return fallback end
    return v
end

function addon.SafeBoolean(v, fallback)
    if type(v) ~= "boolean" then return fallback end
    if addon.IsSecretValue(v) then return fallback end
    return v
end

function addon.SafeString(v, fallback)
    if type(v) ~= "string" then return fallback end
    if addon.IsSecretValue(v) then return fallback end
    return v
end

function addon.StripRank(name)
    if type(name) ~= "string" then return nil end
    return (name:gsub("%s*%(.-%)%s*$", ""))
end

local function normalizeSpellName(n)
    if type(n) ~= "string" then return "" end
    return n:lower():gsub("%s*%b()%s*$", "")
end

-- ---------------------------------------------------------------------------
-- Spell helpers
-- ---------------------------------------------------------------------------
function addon.SpellName(id)
    if not id then return nil end
    local name
    if addon.Compat and addon.Compat.SpellInfoByID then
        name = addon.Compat.SpellInfoByID(id)
    end
    if not name and type(GetSpellInfo) == "function" then
        local ok, n = pcall(GetSpellInfo, id)
        if ok then name = n end
    end
    if type(name) ~= "string" or (_G.issecretvalue and issecretvalue(name)) then
        return nil
    end
    return addon.StripRank(name)
end

function addon.SpellIDFromName(name)
    if type(name) ~= "string" or name == "" then return nil end
    if addon.Compat and addon.Compat.SpellIDFromName then
        return addon.Compat.SpellIDFromName(name)
    end
    return nil
end

function addon.SpellKnown(nameOrID)
    if type(nameOrID) == "number" and addon.Compat and addon.Compat.SpellKnown then
        return addon.Compat.SpellKnown(nameOrID)
    end
    if addon.Compat and addon.Compat.SpellBookItem then
        for i = 1, 300 do
            local n = addon.Compat.SpellBookItem(i, "spell")
            if n == nameOrID then return true end
            if n == nil then break end
        end
    end
    return false
end

function addon.IsPassiveSpell(spellID)
    if type(spellID) ~= "number" then return false end
    if C_Spell and type(C_Spell.IsSpellPassive) == "function" then
        local ok, p = pcall(C_Spell.IsSpellPassive, spellID)
        if ok and addon.SafeBoolean(p, false) == true then return true end
    end
    if type(IsPassiveSpell) == "function" then
        local ok, p = pcall(IsPassiveSpell, spellID)
        if ok and addon.SafeBoolean(p, false) == true then return true end
    end
    return false
end

function addon.IsOnCooldown(name, id)
    local known = id or addon.SpellIDFromName(name)
    if not known then return false end
    return addon:IsSpellOnCooldown(known)
end

-- ---------------------------------------------------------------------------
-- Castable engine wrapper (delegates to Core:CheckIfSpellCastable with ":").
-- ---------------------------------------------------------------------------
function addon.CheckCastable(z)
    if type(z) ~= "table" then return false end
    z.Unit = z.Unit or "target"
    return addon:CheckIfSpellCastable(z)
end

-- ---------------------------------------------------------------------------
-- Target & environment helpers (generic, secret-safe, fail-open where needed).
-- ---------------------------------------------------------------------------
function addon.UnitTargetExistsAndAttackable()
    if not UnitExists("target") then return false end
    local ok, dead = pcall(UnitIsDeadOrGhost, "target")
    if ok and dead then return false end
    local ok2, canAttack = pcall(UnitCanAttack, "player", "target")
    if not ok2 then return true end -- fail-open: never starve rotation on unreadable probe
    if _G.issecretvalue and issecretvalue(canAttack) then return true end
    return canAttack and true or false
end

function addon.IsPvPTarget()
    if not (type(UnitIsPlayer) == "function" and UnitIsPlayer("target")) then return false end
    local ok, canAttack = pcall(UnitCanAttack, "player", "target")
    if not ok or (_G.issecretvalue and issecretvalue(canAttack)) then return false end
    return canAttack and true or false
end

function addon.IsPvPInstance()
    if type(GetInstanceInfo) == "function" then
        local ok, _, instanceType = pcall(GetInstanceInfo)
        if ok and (instanceType == "pvp" or instanceType == "arena") then return true end
    end
    return false
end

function addon.IsPvPEnvironment(env)
    if env and env.isPvP then return true end
    return addon.IsPvPTarget() or addon.IsPvPInstance()
end

function addon.UnitIsSame(unit, other)
    if type(UnitIsUnit) ~= "function" then return false end
    local ok, same = pcall(UnitIsUnit, unit, other)
    if not ok or (_G.issecretvalue and issecretvalue(same)) then return false end
    return same == true
end

-- Returns true when "target" is a friendly unit OTHER than the player (friendly NPC,
-- quest giver, vendor, pet, or another friendly player). Used so self-buff prompts
-- (Mark of the Wild, Thorns, Fortitude, etc.) don't trigger while targeting an NPC/ally
-- (which would cast the buff onto the NPC instead of the player and loop forever).
function addon.TargetIsFriendlyOther()
    if not UnitExists("target") then return false end
    if addon.UnitIsSame("target", "player") then return false end
    if type(UnitIsFriend) == "function" then
        local ok, isFriend = pcall(UnitIsFriend, "player", "target")
        if ok and addon.SafeBoolean(isFriend, false) == true then return true end
    end
    if type(UnitCanAssist) == "function" then
        local ok, canAssist = pcall(UnitCanAssist, "player", "target")
        if ok and addon.SafeBoolean(canAssist, false) == true then return true end
    end
    return false
end

-- Returns true ONLY when "target" is another friendly PLAYER (never an NPC or pet,
-- never the player themselves, never an attackable enemy).
function addon.TargetIsFriendlyOtherPlayer()
    if not UnitExists("target") then return false end
    if addon.UnitIsSame("target", "player") then return false end
    if type(UnitIsPlayer) ~= "function" then return false end
    local okP, isPlayer = pcall(UnitIsPlayer, "target")
    if not okP or addon.SafeBoolean(isPlayer, false) ~= true then return false end
    if type(UnitCanAttack) == "function" then
        local okA, canAtk = pcall(UnitCanAttack, "player", "target")
        if okA and addon.SafeBoolean(canAtk, false) == true then return false end
    end
    if type(UnitIsFriend) == "function" then
        local okF, isFriend = pcall(UnitIsFriend, "player", "target")
        if okF and addon.SafeBoolean(isFriend, false) == true then return true end
    end
    if type(UnitCanAssist) == "function" then
        local okAs, canAssist = pcall(UnitCanAssist, "player", "target")
        if okAs and addon.SafeBoolean(canAssist, false) == true then return true end
    end
    return false
end

function addon.TargetUsesMana()
    if not UnitExists("target") then return false end
    local ok, t = pcall(UnitPowerType, "target")
    return ok and t == 0 or false
end

function addon.TargetIsMeleeClass()
    if not UnitExists("target") then return false end
    local _, cls = UnitClass("target")
    return cls == "WARRIOR" or cls == "ROGUE"
end

function addon.IsTargetInterruptibleCasting(unit)
    unit = unit or "target"
    if not UnitExists(unit) then return false end

    -- 1) Regular casts: name, text, texture, startMS, endMS, isTradeSkill, castID, notInterruptible, spellId
    if type(UnitCastingInfo) == "function" then
        local ok, name, _, _, startMS, endMS, _, _, notInterruptible = pcall(UnitCastingInfo, unit)
        if ok and (name ~= nil or (startMS ~= nil and endMS ~= nil)) then
            local immune = addon.SafeBoolean(notInterruptible, nil)
            if immune == true then return false end
            return true
        end
    end

    -- 2) Channeled casts: name, text, texture, startMS, endMS, isTradeSkill, notInterruptible, spellId
    if type(UnitChannelInfo) == "function" then
        local ok, name, _, _, startMS, endMS, _, notInterruptible = pcall(UnitChannelInfo, unit)
        if ok and (name ~= nil or (startMS ~= nil and endMS ~= nil)) then
            local immune = addon.SafeBoolean(notInterruptible, nil)
            if immune == true then return false end
            return true
        end
    end

    return false
end

-- ---------------------------------------------------------------------------
-- Global Tank Aggro / Taunt helper (fail-SAFE: returns true ONLY when there
-- is positive, non-secret evidence that the player does NOT have aggro).
-- Works across all tank specs (Druid Bear, Warrior Protection, future tanks).
-- ---------------------------------------------------------------------------
function addon.PlayerLostAggro(unit)
    unit = unit or "target"
    if not UnitExists(unit) then return false end

    -- 1) Native threat API: 0=no threat, 1=high threat (not tanking),
    --    2=tanking (losing threat), 3=securely tanking.
    if type(UnitThreatSituation) == "function" then
        local ok, rawStatus = pcall(UnitThreatSituation, "player", unit)
        local status = ok and addon.SafeNumber(rawStatus, nil) or nil
        if status ~= nil then
            if status >= 2 then
                return false -- Player IS tanking this mob!
            end
            -- status 0 or 1: player does not have aggro; confirm mob is actually targeting someone
            local tt = unit .. "target"
            local okTT, ttExists = pcall(UnitExists, tt)
            if okTT and addon.SafeBoolean(ttExists, false) then
                return true
            end
            -- Even if targettarget is hidden, status == 1 means we have threat but someone else is tanking
            return status == 1
        end
    end

    -- 2) Fallback via targettarget — STRICT 3-state check (never fire on secret value!)
    local tt = unit .. "target"
    if type(UnitExists) ~= "function" or type(UnitIsUnit) ~= "function" then
        return false
    end
    local okEx, exists = pcall(UnitExists, tt)
    if not okEx or addon.SafeBoolean(exists, false) ~= true then
        return false
    end
    local okSame, rawSame = pcall(UnitIsUnit, tt, "player")
    if not okSame then return false end
    local same = addon.SafeBoolean(rawSame, nil)
    if same == nil then
        return false -- Secret value: cannot prove we lost aggro -> do NOT taunt blindly
    end
    if same == true then
        return false -- Target is already attacking the player
    end
    -- Target is attacking someone else; confirm it's an ally/friendly unit (not itself/neutral)
    if type(UnitIsFriend) == "function" then
        local okF, rawF = pcall(UnitIsFriend, "player", tt)
        local isFriend = okF and addon.SafeBoolean(rawF, nil)
        if isFriend == false then return false end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Global AoE enemy counter (cached 0.25s, secret-safe, works for ALL classes).
-- Combines:
--   1) Visible enemy nameplates (C_NamePlate.GetNamePlates + nameplate1..40)
--      that are in combat or within close range (~12 yd),
--   2) Distinct enemy targets of party/raid/pet members (works even with
--      nameplates turned OFF!),
--   3) Optional MaxDps.SmartAoe() fallback if installed.
-- ---------------------------------------------------------------------------
local aoeCacheCount, aoeCacheAt, aoeCacheMelee = 0, 0, false

local function unitInCombatSafe(unit)
    if type(UnitAffectingCombat) ~= "function" then return nil end
    local ok, v = pcall(UnitAffectingCombat, unit)
    if not ok then return nil end
    return addon.SafeBoolean(v, nil)
end

local function unitIsCloseEnough(unit, maxYards)
    if type(UnitDistanceSquared) == "function" then
        local ok, sq, checked = pcall(UnitDistanceSquared, unit)
        if ok and checked == true then
            local sqNum = addon.SafeNumber(sq, nil)
            if sqNum ~= nil then
                return sqNum <= (maxYards * maxYards)
            end
        end
    end
    if type(CheckInteractDistance) == "function" then
        local ok, close = pcall(CheckInteractDistance, unit, 3) -- ~9.9 yd (duel range)
        if ok and addon.SafeBoolean(close, false) == true then
            return true
        end
    end
    return nil
end

function addon.CountActiveEnemies(hasEnemy, opts)
    local meleeOnly = type(opts) == "table" and opts.meleeOnly == true
    local now = (type(GetTime) == "function") and GetTime() or 0
    if (now - aoeCacheAt) < 0.25 and aoeCacheMelee == meleeOnly then
        if hasEnemy and aoeCacheCount < 1 then return 1 end
        return aoeCacheCount
    end

    local countedUnits = {}
    local seenGUIDs = {}
    local count = 0

    local function isAlreadyCounted(unit)
        if type(UnitGUID) == "function" then
            local ok, g = pcall(UnitGUID, unit)
            local guid = ok and addon.SafeString(g, nil) or nil
            if guid then
                if seenGUIDs[guid] then return true end
                seenGUIDs[guid] = true
                return false
            end
        end
        if type(UnitIsUnit) == "function" then
            for i = 1, #countedUnits do
                local ok, same = pcall(UnitIsUnit, unit, countedUnits[i])
                if ok and addon.SafeBoolean(same, false) == true then
                    return true
                end
            end
        end
        return false
    end

    local function considerUnit(unit, forceActive)
        if not unit or not UnitExists(unit) then return end
        if not (addon.Enemy and addon:Enemy(unit)) then return end
        if not forceActive then
            local inC = unitInCombatSafe(unit)
            local close = unitIsCloseEnough(unit, meleeOnly and 10 or 12)
            if meleeOnly then
                -- For melee/tanks: reject mobs confirmed far away (>10yd); accept if close or in combat
                if close == false then return end
                if close ~= true and inC ~= true then return end
            else
                if inC ~= true and close ~= true then return end
            end
        end
        if not isAlreadyCounted(unit) then
            countedUnits[#countedUnits + 1] = unit
            count = count + 1
        end
    end

    -- 0) Always count the player's current attackable target first
    if hasEnemy then
        considerUnit("target", true)
    end

    -- 1) Active enemy nameplates (C_NamePlate.GetNamePlates is the real WoW API)
    local usedAPI = false
    if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
        local ok, plates = pcall(C_NamePlate.GetNamePlates, false)
        if ok and type(plates) == "table" then
            usedAPI = true
            for i = 1, #plates do
                local plate = plates[i]
                local unit = plate and (plate.namePlateUnitToken
                    or (plate.UnitFrame and plate.UnitFrame.unit))
                if unit then
                    considerUnit(unit, false)
                end
            end
        end
    end
    if not usedAPI then
        for i = 1, 40 do
            local unit = "nameplate" .. i
            if UnitExists(unit) then
                considerUnit(unit, false)
            end
        end
    end

    -- 2) Group & pet targets (detects AoE even if nameplates are turned OFF!)
    if UnitExists("pettarget") then
        considerUnit("pettarget", false)
    end
    if type(IsInRaid) == "function" and IsInRaid() then
        local n = (type(GetNumGroupMembers) == "function" and GetNumGroupMembers()) or 0
        for i = 1, math.min(n, 40) do
            local ut = "raid" .. i .. "target"
            if UnitExists(ut) then considerUnit(ut, false) end
        end
    elseif type(IsInGroup) == "function" and IsInGroup() then
        for i = 1, 4 do
            local ut = "party" .. i .. "target"
            if UnitExists(ut) then considerUnit(ut, false) end
        end
    end

    -- 3) Optional MaxDps fallback if present
    if _G.MaxDps and type(_G.MaxDps.SmartAoe) == "function" then
        local ok, n = pcall(_G.MaxDps.SmartAoe)
        local smartN = ok and addon.SafeNumber(n, nil) or nil
        if smartN and smartN > count then count = smartN end
    end

    if hasEnemy and count < 1 then count = 1 end
    aoeCacheCount = count
    aoeCacheAt = now
    aoeCacheMelee = meleeOnly
    return count
end

-- ---------------------------------------------------------------------------
-- Global Behind-Target positional helper (for Druid Cat Shred/Ravage,
-- Rogue Backstab/Ambush, etc.).
-- WoW has no direct UnitIsBehind API, so we combine 3 reliable signals
-- verified non-secret on WoW Forever (16001):
--   1) UI_ERROR_MESSAGE listener: if the server reports "must be behind"
--      (ERR_NOT_BEHIND / ptBR / enUS), suppress behind-only attacks for 2.5s.
--   2) Stealth (IsStealthed) or target out of combat -> can position behind.
--   3) In combat: if target is attacking the player (targettarget == player
--      or UnitThreatSituation >= 2), the mob faces the player -> FALSE.
--      If target is attacking a tank/pet/ally (targettarget ~= player), TRUE.
-- ---------------------------------------------------------------------------
local notBehindUntil = 0

local behindTracker = CreateFrame("Frame", "CFA_BehindPositionTracker", UIParent)
behindTracker:RegisterEvent("UI_ERROR_MESSAGE")
behindTracker:RegisterEvent("PLAYER_TARGET_CHANGED")
behindTracker:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "PLAYER_TARGET_CHANGED" then
        notBehindUntil = 0
        return
    end
    if event == "UI_ERROR_MESSAGE" then
        local msg = type(arg2) == "string" and arg2 or (type(arg1) == "string" and arg1 or nil)
        msg = msg and addon.SafeString(msg, nil) or nil
        if msg then
            local low = msg:lower()
            if low:find("behind", 1, true)
                or low:find("atrás", 1, true)
                or low:find("atras", 1, true)
                or low:find("costas", 1, true)
                or (type(_G.SPELL_FAILED_NOT_BEHIND) == "string" and msg == _G.SPELL_FAILED_NOT_BEHIND) then
                local t = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
                notBehindUntil = t + 2.5
            end
        end
    end
end)

function addon.CanUseBehindAttack(unit)
    unit = unit or "target"
    if not UnitExists(unit) then return false end

    -- 1) Recent server positional error ("must be behind target") -> fall back to front attack
    local now = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
    if now < notBehindUntil then
        return false
    end

    -- 2) Stealthed player can position behind the target
    if type(IsStealthed) == "function" then
        local okS, st = pcall(IsStealthed)
        if okS and addon.SafeBoolean(st, false) == true then
            return true
        end
    end

    -- 3) Target out of combat -> player can open from behind
    local targetInCombat = unitInCombatSafe(unit)
    if targetInCombat == false then
        return true
    end

    -- 4) In combat: check if mob is facing the player (threat >= 2 or targettarget == player)
    if type(UnitThreatSituation) == "function" then
        local okT, rawT = pcall(UnitThreatSituation, "player", unit)
        local thr = okT and addon.SafeNumber(rawT, nil) or nil
        if thr ~= nil and thr >= 2 then
            return false -- Mob is actively tanked by / facing the player
        end
    end

    local tt = unit .. "target"
    if type(UnitExists) == "function" then
        local okE, ex = pcall(UnitExists, tt)
        if okE and addon.SafeBoolean(ex, false) == true and type(UnitIsUnit) == "function" then
            local okSame, rawSame = pcall(UnitIsUnit, tt, "player")
            local same = okSame and addon.SafeBoolean(rawSame, nil)
            if same == true then
                return false -- Mob is targeting / facing the player
            elseif same == false then
                return true  -- Mob is targeting a tank/pet/ally -> player can attack from behind
            end
        end
    end

    return false
end

-- ---------------------------------------------------------------------------
-- Aura / buff helpers (generic, C_UnitAuras-first, secret-safe).
-- ---------------------------------------------------------------------------
function addon.HasFamilyBuff(unit, family)
    if not addon.BuffLib or not addon.BuffLib.HasFamily then return false end
    return addon.BuffLib:HasFamily(unit, family) and true or false
end

function addon.HasFamilyDebuff(unit, family)
    if not addon.BuffLib or not addon.BuffLib.Has then return false end
    return addon.BuffLib:Has(unit, family) and true or false
end

local function scanAuraEx(unit, spellIDOrName, filter, onlyMine)
    if not UnitExists(unit) then return false, false end
    local wantIDs = nil
    local wantName
    if type(spellIDOrName) == "number" then
        wantName = addon.SpellName(spellIDOrName)
        wantIDs = { [spellIDOrName] = true }
        local fam = addon.Compat and addon.Compat.FamilyOf and addon.Compat.FamilyOf[spellIDOrName]
        if type(fam) == "table" then
            for _, fid in ipairs(fam) do wantIDs[fid] = true end
        end
    elseif type(spellIDOrName) == "string" then
        wantName = spellIDOrName
    end
    local wantClean = wantName and normalizeSpellName(wantName) or nil
    local queryFilter = (onlyMine and filter == "HARMFUL") and "HARMFUL|PLAYER" or filter

    if not (C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function") then
        return false, false
    end

    local readable = true
    for i = 1, 40 do
        local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, queryFilter)
        if not ok then
            readable = false
            break
        end
        if data == nil then
            break -- clean end of aura list
        end
        if type(data) ~= "table" then
            readable = false
            break
        end

        local rawID = data.spellId or data.spellID or data.auraSpellId or data.auraSpellID
        local rawName = data.name
        local idSecret = addon.IsSecretValue(rawID)
        local nameSecret = addon.IsSecretValue(rawName)
        if idSecret and nameSecret then
            readable = false
        end

        local sId = not idSecret and tonumber(rawID) or nil
        local nameMatch = (not nameSecret) and wantClean and wantClean ~= "" and type(rawName) == "string"
            and normalizeSpellName(rawName) == wantClean
        local idMatch = (sId ~= nil) and wantIDs and wantIDs[sId] == true

        if idMatch or nameMatch then
            if not onlyMine then
                return true, true
            end
            local src = data.sourceUnit
            if src == nil then
                if queryFilter == "HARMFUL|PLAYER" then return true, true end
            elseif not addon.IsSecretValue(src) then
                if addon.UnitIsSame(src, "player") then return true, true end
            else
                -- sourceUnit was secret inside HARMFUL|PLAYER (Blizzard already filtered to player!)
                if queryFilter == "HARMFUL|PLAYER" then return true, true end
                readable = false
            end
        end
    end
    return false, readable
end

function addon.HasBuff(unit, spellIDOrName)
    local found = scanAuraEx(unit or "player", spellIDOrName, "HELPFUL", false)
    return found
end

function addon.HasDebuff(unit, spellIDOrName, onlyMine)
    local found = scanAuraEx(unit or "target", spellIDOrName, "HARMFUL", onlyMine == true)
    return found
end

-- Returns (present, readable). When onlyMine=true, queries "HARMFUL|PLAYER" so another
-- player's debuff (e.g. another Druid's Rip or Rake) is never mistaken for ours.
function addon.InspectDebuff(unit, spellIDOrName, onlyMine)
    return scanAuraEx(unit or "target", spellIDOrName, "HARMFUL", onlyMine == true)
end

-- Returns (present, readable) for a HELPFUL buff on any unit (self or friendly target).
-- Checks BuffLib family first (if provided) and falls back to full C_UnitAuras scan.
function addon.InspectBuff(unit, spellIDOrName, familyName)
    unit = unit or "player"
    local buffLibReadable = false
    if familyName and addon.BuffLib and addon.BuffLib.Status then
        local ok, st = pcall(addon.BuffLib.Status, addon.BuffLib, unit, familyName)
        if ok and type(st) == "table" then
            if st.present then return true, true end
            if st.readable then buffLibReadable = true end
        end
    end
    local present, readable = scanAuraEx(unit, spellIDOrName, "HELPFUL", false)
    if present then return true, true end
    return false, (readable or buffLibReadable)
end

-- ---------------------------------------------------------------------------
-- Current spell / casting helpers (generic).
-- ---------------------------------------------------------------------------
function addon.IsCurrentSpell(spellName)
    if addon.Compat and addon.Compat.IsCurrentSpell then
        return addon.Compat.IsCurrentSpell(spellName)
    end
    if type(IsCurrentSpell) == "function" then
        local ok, c = pcall(IsCurrentSpell, spellName)
        if ok then return not not c end
    end
    return false
end

function addon.CastingOrChanneling(baseName, unit)
    unit = unit or "player"
    if addon.Compat and addon.Compat.CastingOrChanneling then
        return addon.Compat.CastingOrChanneling(baseName, unit)
    end
    if type(UnitCastingInfo) == "function" then
        local ok, name = pcall(UnitCastingInfo, unit)
        if ok and type(name) == "string" and name ~= "" then return true end
    end
    if type(UnitChannelInfo) == "function" then
        local ok, name = pcall(UnitChannelInfo, unit)
        if ok and type(name) == "string" and name ~= "" then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Global Character Resources (Mana, Rage, Focus, Energy, Combo Points, etc.)
-- Centralized here in Shared/Functions.lua so every class module (Druid,
-- Hunter, Shaman, Warrior, Rogue, Paladin, future classes), Equipment and
-- Core filter axes share one secret-safe, WoW Forever-compatible layer.
-- ---------------------------------------------------------------------------
local EPT = (type(_G.Enum) == "table" and type(_G.Enum.PowerType) == "table") and _G.Enum.PowerType or {}

addon.PowerType = {
    MANA         = EPT.Mana        or 0,
    RAGE         = EPT.Rage        or 1,
    FOCUS        = EPT.Focus       or 2,
    ENERGY       = EPT.Energy      or 3,
    COMBO_POINTS = EPT.ComboPoints or 4,
    RUNES        = EPT.Runes       or 5,
    RUNIC_POWER  = EPT.RunicPower  or 6,
    SOUL_SHARDS  = EPT.SoulShards  or 7,
    LUNAR_POWER  = EPT.LunarPower  or 8,
    HOLY_POWER   = EPT.HolyPower   or 9,
    MAELSTROM    = EPT.Maelstrom   or 11,
    INSANITY     = EPT.Insanity    or 13,
    FURY         = EPT.Fury        or 17,
    PAIN         = EPT.Pain        or 18,
}

local POWER_ALIASES = {
    mana         = addon.PowerType.MANA,
    rage         = addon.PowerType.RAGE,
    raiva        = addon.PowerType.RAGE,
    focus        = addon.PowerType.FOCUS,
    foco         = addon.PowerType.FOCUS,
    energy       = addon.PowerType.ENERGY,
    energia      = addon.PowerType.ENERGY,
    combo        = addon.PowerType.COMBO_POINTS,
    combopoints  = addon.PowerType.COMBO_POINTS,
    combo_points = addon.PowerType.COMBO_POINTS,
    runes        = addon.PowerType.RUNES,
    runic        = addon.PowerType.RUNIC_POWER,
    runicpower   = addon.PowerType.RUNIC_POWER,
    runic_power  = addon.PowerType.RUNIC_POWER,
    soulshards   = addon.PowerType.SOUL_SHARDS,
    soul_shards  = addon.PowerType.SOUL_SHARDS,
    lunarpower   = addon.PowerType.LUNAR_POWER,
    lunar_power  = addon.PowerType.LUNAR_POWER,
    holypower    = addon.PowerType.HOLY_POWER,
    holy_power   = addon.PowerType.HOLY_POWER,
    maelstrom    = addon.PowerType.MAELSTROM,
    insanity     = addon.PowerType.INSANITY,
    fury         = addon.PowerType.FURY,
    pain         = addon.PowerType.PAIN,
}

local POWER_NAMES = {}
for k, v in pairs(addon.PowerType) do
    if POWER_NAMES[v] == nil then POWER_NAMES[v] = k end
end

function addon.ResolvePowerType(powerType)
    if type(powerType) == "number" then return powerType end
    if type(powerType) == "string" then
        return POWER_ALIASES[powerType:lower():gsub("%s+", "")]
    end
    return nil
end

function addon.GetPowerType(unit)
    unit = unit or "player"
    if type(UnitPowerType) ~= "function" then return nil, nil, false, false end
    local ok, pType, pToken = pcall(UnitPowerType, unit)
    if not ok then return nil, nil, false, false end
    local typeSecret = addon.IsSecretValue(pType)
    local tokenSecret = addon.IsSecretValue(pToken)
    local safeType = addon.SafeNumber(pType, nil)
    local safeToken = addon.SafeString(pToken, nil)
    return safeType, safeToken, safeType ~= nil, (typeSecret or tokenSecret)
end

-- Safe raw reader for UnitPower / UnitPowerMax / GetComboPoints.
-- Returns: current, max, pct, readable, isSecret
function addon.GetResource(powerType, unit)
    unit = unit or "player"
    local pType = addon.ResolvePowerType(powerType)
    if pType == nil then
        pType = addon.GetPowerType(unit)
        if pType == nil then return nil, nil, nil, false, false end
    end

    local cur, maxVal
    local anySecret = false

    if type(UnitPower) == "function" then
        local okC, rawC = pcall(UnitPower, unit, pType)
        if okC then
            if addon.IsSecretValue(rawC) then
                anySecret = true
            else
                cur = addon.SafeNumber(rawC, nil)
            end
        end
    end

    if type(UnitPowerMax) == "function" then
        local okM, rawM = pcall(UnitPowerMax, unit, pType)
        if okM then
            if addon.IsSecretValue(rawM) then
                anySecret = true
            else
                maxVal = addon.SafeNumber(rawM, nil)
            end
        end
    end

    -- Combo points: some Classic/Forever builds still expose target combo points
    -- via GetComboPoints("player", "target") even when UnitPower(player, 4) is 0/nil.
    if pType == addon.PowerType.COMBO_POINTS and type(GetComboPoints) == "function" then
        local needFallback = (cur == nil) or (cur == 0 and unit == "player")
        if needFallback then
            local okCP, rawCP = pcall(GetComboPoints, unit, "target")
            if okCP then
                if addon.IsSecretValue(rawCP) then
                    anySecret = true
                else
                    local cp = addon.SafeNumber(rawCP, nil)
                    if cp ~= nil and (cur == nil or cp > cur) then cur = cp end
                end
            end
            if cur == nil then
                local okCP2, rawCP2 = pcall(GetComboPoints, unit)
                if okCP2 then
                    if addon.IsSecretValue(rawCP2) then
                        anySecret = true
                    else
                        local cp2 = addon.SafeNumber(rawCP2, nil)
                        if cp2 ~= nil then cur = cp2 end
                    end
                end
            end
        end
        if maxVal == nil or maxVal <= 0 then maxVal = 5 end
    end

    -- Defensive scaling guard: if a build ever returns Rage on a 0..1000 scale,
    -- normalize it back to the standard 0..100 scale.
    if pType == addon.PowerType.RAGE and maxVal ~= nil and maxVal >= 900 then
        if cur ~= nil then cur = cur / 10 end
        maxVal = maxVal / 10
    end

    local readable = (cur ~= nil)
    local pct = nil
    if cur ~= nil and maxVal ~= nil and maxVal > 0 then
        pct = math.max(0, math.min(100, (cur / maxVal) * 100))
    end
    return cur, maxVal, pct, readable, anySecret
end

-- Reads spell power cost via C_Spell.GetSpellPowerCost / GetSpellPowerCost.
-- Returns table { cost, minCost, powerType, name, readable, isSecret } or nil.
function addon.GetSpellPowerCost(spellID)
    if type(spellID) ~= "number" then return nil end
    local id = (addon.Compat and addon.Compat.ResolveKnownID and addon.Compat.ResolveKnownID(spellID)) or spellID
    local costs
    if C_Spell and type(C_Spell.GetSpellPowerCost) == "function" then
        local ok, result = pcall(C_Spell.GetSpellPowerCost, id)
        if ok and type(result) == "table" then costs = result end
    end
    if not costs and type(GetSpellPowerCost) == "function" then
        local ok, result = pcall(GetSpellPowerCost, id)
        if ok and type(result) == "table" then costs = result end
    end
    if type(costs) ~= "table" or #costs == 0 then return nil end

    local activeType = addon.GetPowerType("player")
    local chosen
    for _, entry in ipairs(costs) do
        if type(entry) == "table" then
            local pType = addon.SafeNumber(entry.type, nil)
            if not chosen then chosen = entry end
            if activeType ~= nil and pType == activeType then
                chosen = entry
                break
            end
        end
    end
    if type(chosen) ~= "table" then return nil end

    local rawCost, rawMin, rawType, rawName
    pcall(function()
        rawCost = chosen.cost
        rawMin  = chosen.minCost
        rawType = chosen.type
        rawName = chosen.name
    end)

    local secret = addon.IsSecretValue(rawCost) or addon.IsSecretValue(rawMin) or addon.IsSecretValue(rawType)
    local cost = addon.SafeNumber(rawCost, nil)
    local minCost = addon.SafeNumber(rawMin, nil)
    local pType = addon.SafeNumber(rawType, nil)
    local pName = addon.SafeString(rawName, nil)
    local effectiveCost = (minCost and minCost > 0) and minCost or cost

    return {
        cost = cost,
        minCost = minCost,
        effectiveCost = effectiveCost,
        powerType = pType,
        name = pName or (pType and POWER_NAMES[pType]) or nil,
        readable = (effectiveCost ~= nil and pType ~= nil),
        isSecret = secret,
    }
end

-- Secret-safe wrapper for C_ActionBar.IsUsableAction / IsUsableAction.
-- Returns: isUsable, notEnoughPower, readable, isSecret, slot
function addon.CheckActionUsable(spellID)
    if type(spellID) ~= "number" or type(addon.FindActionSlot) ~= "function" then
        return nil, nil, false, false, nil
    end
    local knownID = (addon.Compat and addon.Compat.ResolveKnownID and addon.Compat.ResolveKnownID(spellID)) or spellID
    local slot = addon:FindActionSlot(knownID) or (knownID ~= spellID and addon:FindActionSlot(spellID) or nil)
    if not slot then return nil, nil, false, false, nil end

    local fn = (C_ActionBar and type(C_ActionBar.IsUsableAction) == "function" and C_ActionBar.IsUsableAction)
        or (type(IsUsableAction) == "function" and IsUsableAction)
        or nil
    if not fn then return nil, nil, false, false, slot end

    local ok, rawUsable, rawNoPower = pcall(fn, slot)
    if not ok then return nil, nil, false, false, slot end
    local secret = addon.IsSecretValue(rawUsable) or addon.IsSecretValue(rawNoPower)
    local usable = addon.SafeBoolean(rawUsable, nil)
    local noPower = addon.SafeBoolean(rawNoPower, nil)
    local readable = (usable ~= nil or noPower ~= nil)
    return usable, noPower, readable, secret, slot
end

-- Authoritative resource-sufficiency check for a spell on WoW Forever.
-- Order:
--   1) C_Spell.IsSpellUsable (secret-safe)
--   2) C_ActionBar.IsUsableAction on the spell's action slot (secret-safe)
--   3) C_Spell.GetSpellPowerCost vs UnitPower (secret-safe)
--   4) Legacy IsUsableSpell (secret-safe)
--   5) Fail-open (true) when all APIs return secret/unreadable values so the
--      rotation is never starved during combat.
-- Returns: hasEnough (bool), source (string), details (table)
function addon.HasEnoughPowerForSpell(spellID, unit)
    unit = unit or "player"
    local details = { spellID = spellID }
    if type(spellID) ~= "number" then return true, "no_spell_id", details end

    local knownID = (addon.Compat and addon.Compat.ResolveKnownID and addon.Compat.ResolveKnownID(spellID)) or spellID
    details.knownID = knownID

    -- 1) C_Spell.IsSpellUsable
    if C_Spell and type(C_Spell.IsSpellUsable) == "function" then
        local ok, rawUsable, rawNoPower = pcall(C_Spell.IsSpellUsable, knownID)
        if ok then
            details.spellUsableSecret = addon.IsSecretValue(rawUsable) or addon.IsSecretValue(rawNoPower)
            local usable = addon.SafeBoolean(rawUsable, nil)
            local noPower = addon.SafeBoolean(rawNoPower, nil)
            details.spellUsable = usable
            details.spellNotEnoughPower = noPower
            if noPower == true then
                return false, "C_Spell.IsSpellUsable(notEnoughPower)", details
            end
            if usable == true and noPower == false then
                return true, "C_Spell.IsSpellUsable(ok)", details
            end
        end
    end

    -- 2) Action bar slot usability
    local aUsable, aNoPower, aReadable, aSecret, slot = addon.CheckActionUsable(knownID)
    details.actionSlot = slot
    details.actionUsable = aUsable
    details.actionNotEnoughPower = aNoPower
    details.actionSecret = aSecret
    if aReadable then
        if aNoPower == true then
            return false, "IsUsableAction(notEnoughPower)", details
        end
        if aUsable == true and aNoPower == false then
            return true, "IsUsableAction(ok)", details
        end
    end

    -- 3) Direct power cost comparison via UnitPower
    local costInfo = addon.GetSpellPowerCost(knownID)
    details.costInfo = costInfo
    if costInfo and costInfo.readable and costInfo.effectiveCost then
        local cur, maxVal, _, readable, isSecret = addon.GetResource(costInfo.powerType, unit)
        details.resourceCurrent = cur
        details.resourceMax = maxVal
        details.resourceReadable = readable
        details.resourceSecret = isSecret
        if readable then
            local okPower = cur >= costInfo.effectiveCost
            return okPower, string.format("UnitPower(%s=%s>=%s)", tostring(costInfo.name or costInfo.powerType),
                tostring(cur), tostring(costInfo.effectiveCost)), details
        end
    end

    -- 4) Legacy IsUsableSpell
    if type(IsUsableSpell) == "function" then
        local name = addon.SpellName and addon.SpellName(knownID)
        if name then
            local ok, rawUsable, rawNoPower = pcall(IsUsableSpell, name)
            if ok then
                local usable = addon.SafeBoolean(rawUsable, nil)
                local noPower = addon.SafeBoolean(rawNoPower, nil)
                if noPower == true then return false, "IsUsableSpell(notEnoughPower)", details end
                if usable == true and noPower == false then return true, "IsUsableSpell(ok)", details end
            end
        end
    end

    -- 5) Fail-open when all resource probes are secret/unreadable
    return true, "unreadable_fail_open", details
end

-- Threshold checks (secret-safe, configurable fail-open/fail-closed).
-- For minimum resource checks ("do I have at least X rage/energy/mana?"),
-- failOpen defaults to true so secret values never starve the rotation.
function addon.HasResourceAtLeast(powerType, minAmount, unit, opts)
    opts = opts or {}
    local cur, _, _, readable, isSecret = addon.GetResource(powerType, unit)
    if readable then
        return cur >= (minAmount or 0), cur, true, "unit_power"
    end
    if opts.spellID then
        local okSpell, src = addon.HasEnoughPowerForSpell(opts.spellID, unit)
        return okSpell, nil, false, src
    end
    local failOpen = (opts.failOpen ~= false)
    return failOpen, nil, false, isSecret and "secret_fallback" or "unreadable_fallback"
end

-- For maximum resource checks ("am I low on rage/energy/mana?"),
-- failOpen defaults to false so recovery cooldowns aren't spammed blindly.
function addon.HasResourceAtMost(powerType, maxAmount, unit, opts)
    opts = opts or {}
    local cur, _, _, readable, isSecret = addon.GetResource(powerType, unit)
    if readable then
        return cur <= (maxAmount or 0), cur, true, "unit_power"
    end
    local failOpen = (opts.failOpen == true)
    return failOpen, nil, false, isSecret and "secret_fallback" or "unreadable_fallback"
end

function addon.HasResourcePctAtLeast(powerType, minPct, unit, opts)
    opts = opts or {}
    local _, _, pct, readable, isSecret = addon.GetResource(powerType, unit)
    if readable and pct ~= nil then
        return pct >= (minPct or 0), pct, true, "unit_power_pct"
    end
    local failOpen = (opts.failOpen ~= false)
    return failOpen, nil, false, isSecret and "secret_fallback" or "unreadable_fallback"
end

function addon.HasResourcePctAtMost(powerType, maxPct, unit, opts)
    opts = opts or {}
    local _, _, pct, readable, isSecret = addon.GetResource(powerType, unit)
    if readable and pct ~= nil then
        return pct <= (maxPct or 0), pct, true, "unit_power_pct"
    end
    local failOpen = (opts.failOpen == true)
    return failOpen, nil, false, isSecret and "secret_fallback" or "unreadable_fallback"
end

-- Convenience accessors usable by any class module.
function addon.GetMana(unit)        return addon.GetResource(addon.PowerType.MANA, unit) end
function addon.GetRage(unit)        return addon.GetResource(addon.PowerType.RAGE, unit) end
function addon.GetFocus(unit)       return addon.GetResource(addon.PowerType.FOCUS, unit) end
function addon.GetEnergy(unit)      return addon.GetResource(addon.PowerType.ENERGY, unit) end
function addon.GetComboPoints(unit) return addon.GetResource(addon.PowerType.COMBO_POINTS, unit) end
function addon.GetRunicPower(unit)  return addon.GetResource(addon.PowerType.RUNIC_POWER, unit) end

function addon.GetManaPct(unit)
    local _, _, pct, readable, isSecret = addon.GetResource(addon.PowerType.MANA, unit)
    return pct, readable, isSecret
end

function addon.HasRage(minAmount, spellID, opts)
    local o = type(opts) == "table" and opts or {}
    if spellID and not o.spellID then o.spellID = spellID end
    return addon.HasResourceAtLeast(addon.PowerType.RAGE, minAmount, "player", o)
end

function addon.HasEnergy(minAmount, spellID, opts)
    local o = type(opts) == "table" and opts or {}
    if spellID and not o.spellID then o.spellID = spellID end
    return addon.HasResourceAtLeast(addon.PowerType.ENERGY, minAmount, "player", o)
end

function addon.HasFocus(minAmount, spellID, opts)
    local o = type(opts) == "table" and opts or {}
    if spellID and not o.spellID then o.spellID = spellID end
    return addon.HasResourceAtLeast(addon.PowerType.FOCUS, minAmount, "player", o)
end

function addon.HasManaPct(minPct, opts)
    return addon.HasResourcePctAtLeast(addon.PowerType.MANA, minPct, "player", opts)
end

function addon.HasComboPoints(minAmount, opts)
    local o = type(opts) == "table" and opts or { failOpen = false }
    if o.failOpen == nil then o.failOpen = false end
    return addon.HasResourceAtLeast(addon.PowerType.COMBO_POINTS, minAmount, "player", o)
end

-- Populates standard resource fields on any module's `env` table.
function addon.PopulateEnvResources(env, unit)
    env = env or {}
    unit = unit or "player"

    local pType, pToken, pTypeReadable, pTypeSecret = addon.GetPowerType(unit)
    local mana, manaMax, manaPct, manaReadable, manaSecret = addon.GetMana(unit)
    local rage, rageMax, ragePct, rageReadable, rageSecret = addon.GetRage(unit)
    local focus, focusMax, focusPct, focusReadable, focusSecret = addon.GetFocus(unit)
    local energy, energyMax, energyPct, energyReadable, energySecret = addon.GetEnergy(unit)
    local combo, comboMax, comboPct, comboReadable, comboSecret = addon.GetComboPoints(unit)
    local runic, runicMax, runicPct, runicReadable, runicSecret = addon.GetRunicPower(unit)

    env.powerType      = pType
    env.powerToken     = pToken
    env.mana           = mana
    env.manaMax        = manaMax
    env.manaPct        = manaPct
    env.manaReadable   = manaReadable
    env.hasMana        = (manaMax ~= nil and manaMax > 0) or (pType == addon.PowerType.MANA)

    env.rage           = rage
    env.rageMax        = rageMax
    env.rageReadable   = rageReadable

    env.focus          = focus
    env.focusMax       = focusMax
    env.focusReadable  = focusReadable

    env.energy         = energy
    env.energyMax      = energyMax
    env.energyReadable = energyReadable

    env.combo          = combo
    env.comboPoints    = combo
    env.comboMax       = comboMax
    env.comboReadable  = comboReadable

    env.runicPower     = runic
    env.runicPowerMax  = runicMax

    env.resources = {
        powerType  = { value = pType, token = pToken, readable = pTypeReadable, isSecret = pTypeSecret },
        mana       = { current = mana,   max = manaMax,   pct = manaPct,   readable = manaReadable,   isSecret = manaSecret },
        rage       = { current = rage,   max = rageMax,   pct = ragePct,   readable = rageReadable,   isSecret = rageSecret },
        focus      = { current = focus,  max = focusMax,  pct = focusPct,  readable = focusReadable,  isSecret = focusSecret },
        energy     = { current = energy, max = energyMax, pct = energyPct, readable = energyReadable, isSecret = energySecret },
        combo      = { current = combo,  max = comboMax,  pct = comboPct,  readable = comboReadable,  isSecret = comboSecret },
        runicPower = { current = runic,  max = runicMax,  pct = runicPct,  readable = runicReadable,  isSecret = runicSecret },
    }
    return env
end

-- Diagnostic chat dump for /cfa res [spellID] (and /cfa maul).
function addon.DebugDumpResources(spellID)
    local function P(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        print("|cff44ddff[CFA res]|r " .. table.concat(parts, " "))
    end

    local _, cls = UnitClass("player")
    local combat = false
    if type(UnitAffectingCombat) == "function" then
        local ok, v = pcall(UnitAffectingCombat, "player")
        if ok and not addon.IsSecretValue(v) then combat = v == true end
    end
    local pType, pToken, pReadable, pSecret = addon.GetPowerType("player")
    P("===== DIAGNÓSTICO DE RECURSOS =====")
    P("class=", cls, "combat=", combat, "powerType=", pType, "token=", pToken,
        "readable=", pReadable, "secret=", pSecret)

    local list = {
        { "MANA",         addon.PowerType.MANA },
        { "RAGE",         addon.PowerType.RAGE },
        { "FOCUS",        addon.PowerType.FOCUS },
        { "ENERGY",       addon.PowerType.ENERGY },
        { "COMBO_POINTS", addon.PowerType.COMBO_POINTS },
        { "RUNIC_POWER",  addon.PowerType.RUNIC_POWER },
    }
    for _, entry in ipairs(list) do
        local cur, maxVal, pct, readable, isSecret = addon.GetResource(entry[2], "player")
        local pctStr = pct and string.format("%.1f%%", pct) or "nil"
        P(string.format("  %-12s cur=%-6s max=%-6s pct=%-7s readable=%-5s secret=%s",
            entry[1], tostring(cur), tostring(maxVal), pctStr, tostring(readable), tostring(isSecret)))
    end

    if type(GetShapeshiftFormID) == "function" or type(GetShapeshiftForm) == "function" then
        local okID, rawFID = pcall(GetShapeshiftFormID or function() return nil end)
        local okIdx, rawIdx = pcall(GetShapeshiftForm or function() return nil end)
        local fid = okID and addon.SafeNumber(rawFID, nil) or nil
        local fidx = okIdx and addon.SafeNumber(rawIdx, nil) or nil
        local activeMod = addon.activeModule
        local specKey, specSrc
        if activeMod and type(activeMod.DetectSpec) == "function" then
            local okS, sk, ss = pcall(activeMod.DetectSpec, activeMod)
            if okS then specKey, specSrc = sk, ss end
        end
        P("shapeshift: GetShapeshiftFormID=", fid, "GetShapeshiftForm=", fidx,
            "spec=", specKey, "source=", specSrc)
    end

    -- Default probe spell for Druid: Maul (6807)
    if not spellID and cls == "DRUID" then spellID = 6807 end
    if type(spellID) == "number" then
        local knownID = (addon.Compat and addon.Compat.ResolveKnownID and addon.Compat.ResolveKnownID(spellID)) or spellID
        local name = addon.SpellName and addon.SpellName(knownID)
        local known = addon.Compat and addon.Compat.SpellKnown and addon.Compat.SpellKnown(spellID)
        P("--- Spell probe:", spellID, "-> knownID=", knownID, "name=", name, "known=", known, "---")

        local costInfo = addon.GetSpellPowerCost(knownID)
        if costInfo then
            P("  GetSpellPowerCost: cost=", costInfo.cost, "minCost=", costInfo.minCost,
                "effective=", costInfo.effectiveCost, "powerType=", costInfo.powerType,
                "name=", costInfo.name, "readable=", costInfo.readable, "secret=", costInfo.isSecret)
        else
            P("  GetSpellPowerCost: nil")
        end

        local hasPower, powerSrc, powerDbg = addon.HasEnoughPowerForSpell(knownID, "player")
        P("  HasEnoughPowerForSpell:", hasPower, "source=", powerSrc,
            "spellUsable=", powerDbg.spellUsable, "spellNoPower=", powerDbg.spellNotEnoughPower,
            "spellSecret=", powerDbg.spellUsableSecret,
            "slot=", powerDbg.actionSlot, "actUsable=", powerDbg.actionUsable,
            "actNoPower=", powerDbg.actionNotEnoughPower, "actSecret=", powerDbg.actionSecret)

        local onCD = addon.IsSpellOnCD and addon:IsSpellOnCD(knownID)
        local inRange = addon.IsSpellInRangeEx and addon:IsSpellInRangeEx(knownID, "target")
        local isCurrent = name and addon.IsCurrentSpell and addon.IsCurrentSpell(name)
        P("  onCD=", onCD, "inRange(target)=", inRange, "isCurrent=", isCurrent)

        if name and addon.CheckIfSpellCastable then
            local dbg = {}
            local castOK = addon:CheckIfSpellCastable({
                SpellID = knownID,
                SpellName = name,
                EnemyTargetNeeded = true,
                Unit = "target",
                NotIfActive = (spellID == 6807),
                Debug = dbg,
            })
            P("  CheckIfSpellCastable:", castOK, "reason=", dbg.reason or "OK")
        end

        if cls == "DRUID" and addon.modules and addon.modules.DRUID then
            local mod = addon.modules.DRUID
            if type(mod.BuildEnv) == "function" and type(mod.DetectSpec) == "function" then
                local sk = mod:DetectSpec()
                local env = mod:BuildEnv(sk)
                local pred = mod.RotationPredicates and mod.RotationPredicates.bear_maul
                local predOK = pred and pred.fn and select(2, pcall(pred.fn, env))
                P("  Druid env: spec=", env.spec, "form=", env.form, "enemy=", env.hasActiveEnemy,
                    "feral_bear_enemy=", env.feral_bear_enemy, "rage=", env.rage,
                    "rageReadable=", env.rageReadable, "bear_maul=", predOK)
            end
        end
    end
    P("===== FIM DIAGNÓSTICO =====")
end

-- ---------------------------------------------------------------------------
-- Player Loss-of-Control / Crowd Control detection (global, secret-safe).
-- Used by FilterAxes ("7. Controle (CC)") for Equipment (PvP Medallions),
-- rotation editors, and CC-break racials (Human Will to Survive, Undead
-- Will of the Forsaken, Gnome Escape Artist).
--
-- Multi-layer detection:
--   1) C_LossOfControl (GetActiveLossOfControlDataCount / Data)
--   2) HasFullControl() (built-in client boolean)
--   3) C_UnitAuras harmful debuffs on "player" (curated Vanilla/Forever IDs +
--      normalized ptBR/enUS debuff names when readable)
-- ---------------------------------------------------------------------------
local CC_STUN_IDS = {
    [853] = true, [5588] = true, [5589] = true, [10308] = true,         -- Hammer of Justice
    [408] = true, [8643] = true,                                         -- Kidney Shot
    [1833] = true,                                                       -- Cheap Shot
    [5211] = true, [6798] = true, [8983] = true,                         -- Bash
    [9005] = true, [9823] = true, [9827] = true,                         -- Pounce
    [24394] = true,                                                      -- Intimidation
    [12809] = true,                                                      -- Concussion Blow
    [20253] = true, [20614] = true, [20615] = true,                      -- Intercept Stun
    [7922] = true,                                                       -- Charge Stun
    [20549] = true,                                                      -- War Stomp
    [15269] = true,                                                      -- Blackout
    [12355] = true,                                                      -- Impact
    [20170] = true,                                                      -- Seal of Justice
    [4068] = true, [19769] = true, [19784] = true, [835] = true,         -- Grenades / Tidal Charm
    [16922] = true, [12798] = true, [5530] = true,                       -- Starfire / Revenge / Mace Stun
}

local CC_SLEEP_IDS = {
    [2637] = true, [18657] = true, [18658] = true,                       -- Hibernate
    [19386] = true, [24132] = true, [24133] = true,                      -- Wyvern Sting
    [700] = true, [1090] = true, [2937] = true,                          -- Sleep
}

local CC_FEAR_IDS = {
    [5782] = true, [6213] = true, [6215] = true,                         -- Fear
    [8122] = true, [8124] = true, [10888] = true, [10890] = true,        -- Psychic Scream
    [5484] = true, [17928] = true,                                       -- Howl of Terror
    [5246] = true, [20511] = true,                                       -- Intimidating Shout
    [1513] = true, [14326] = true, [14327] = true,                       -- Scare Beast
    [6789] = true, [17925] = true, [17926] = true,                       -- Death Coil (horror)
}

local CC_CHARM_IDS = {
    [6358] = true,                                                       -- Seduction
    [605] = true, [10911] = true, [10912] = true,                        -- Mind Control
}

local CC_INCAP_IDS = {
    [118] = true, [12824] = true, [12825] = true, [12826] = true,        -- Polymorph
    [28271] = true, [28272] = true,                                      -- Polymorph (Turtle/Pig)
    [3355] = true, [14308] = true, [14309] = true,                       -- Freezing Trap
    [6770] = true, [2070] = true, [11297] = true,                        -- Sap
    [1776] = true, [1777] = true, [8629] = true, [11285] = true, [11286] = true, -- Gouge
    [2094] = true,                                                       -- Blind
    [19503] = true,                                                      -- Scatter Shot
    [20066] = true,                                                      -- Repentance
    [33786] = true,                                                      -- Cyclone
    [710] = true, [18647] = true,                                        -- Banish
}

local CC_ROOT_IDS = {
    [339] = true, [1062] = true, [5195] = true, [5196] = true, [9852] = true, [9853] = true, -- Entangling Roots
    [122] = true, [865] = true, [6131] = true, [10230] = true,           -- Frost Nova
    [19675] = true,                                                      -- Feral Charge Effect
    [19306] = true, [20909] = true, [20910] = true,                      -- Counterattack
    [19229] = true,                                                      -- Improved Wing Clip
    [12494] = true,                                                      -- Frostbite
    [13099] = true, [13138] = true, [13120] = true,                      -- Net-o-Matic
}

local LOC_STUN = { STUN = true, STUN_MECHANIC = true }
local LOC_SLEEP = { SLEEP = true }
local LOC_FEAR = { FEAR = true, FEAR_MECHANIC = true, HORROR = true }
local LOC_CHARM = { CHARM = true, POSSESS = true }
local LOC_INCAP = {
    POLYMORPH = true, CONFUSE = true, DISORIENT = true, INCAPACITATE = true,
    SAP = true, FREEZE = true, CYCLONE = true, BANISH = true,
    SHACKLE_UNDEAD = true, TURN_UNDEAD = true, PACIFY = true, PACIFYSILENCE = true,
}
local LOC_ROOT = { ROOT = true }
local LOC_SILENCE = { SILENCE = true, SCHOOL_INTERRUPT = true }

local _ccCache = nil
local _ccCacheTime = 0

local ccTracker = CreateFrame("Frame", "CFA_ControlTracker", UIParent)
pcall(ccTracker.RegisterEvent, ccTracker, "LOSS_OF_CONTROL_ADDED")
pcall(ccTracker.RegisterEvent, ccTracker, "LOSS_OF_CONTROL_UPDATE")
pcall(ccTracker.RegisterUnitEvent, ccTracker, "UNIT_AURA", "player")
ccTracker:RegisterEvent("PLAYER_ENTERING_WORLD")
ccTracker:RegisterEvent("PLAYER_DEAD")
ccTracker:SetScript("OnEvent", function()
    _ccCache = nil
    _ccCacheTime = 0
end)

local function normCCString(s)
    if type(s) ~= "string" then return "" end
    if addon.NormalizeTalentName then return addon.NormalizeTalentName(s) end
    return s:lower()
end

local function classifyCCByText(norm, st)
    if norm == "" then return end
    if norm:find("atord", 1, true) or norm:find("stun", 1, true)
        or norm:find("golpe baixo", 1, true) or norm:find("cheap shot", 1, true)
        or norm:find("golpe nos rins", 1, true) or norm:find("kidney shot", 1, true)
        or norm:find("martelo da just", 1, true) or norm:find("hammer of justice", 1, true) then
        st.stunned = true; st.outOfControl = true; st.hasSpecificType = true
    elseif norm:find("dormind", 1, true) or norm:find("sono", 1, true)
        or norm:find("hibern", 1, true) or norm:find("sleep", 1, true) then
        st.sleeping = true; st.outOfControl = true; st.hasSpecificType = true
    elseif norm:find("medo", 1, true) or norm:find("amedront", 1, true)
        or norm:find("fear", 1, true) or norm:find("terror", 1, true)
        or norm:find("grito ps", 1, true) or norm:find("psychic scream", 1, true)
        or norm:find("horror", 1, true) then
        st.feared = true; st.outOfControl = true; st.hasSpecificType = true
    elseif norm:find("encant", 1, true) or norm:find("charm", 1, true)
        or norm:find("sedu", 1, true) or norm:find("controle mental", 1, true)
        or norm:find("mind control", 1, true) then
        st.charmed = true; st.outOfControl = true; st.hasSpecificType = true
    elseif norm:find("polimorf", 1, true) or norm:find("polymorph", 1, true)
        or norm:find("incapacit", 1, true) or norm:find("desorient", 1, true)
        or norm:find("disorient", 1, true) or norm:find("confus", 1, true)
        or norm:find("congel", 1, true) or norm:find("freezing trap", 1, true)
        or norm:find("aturd", 1, true) or norm == "sap"
        or norm:find("cegar", 1, true) or norm == "blind"
        or norm:find("gouge", 1, true)
        or norm:find("ciclone", 1, true) or norm:find("cyclone", 1, true) then
        st.incapacitated = true; st.outOfControl = true; st.hasSpecificType = true
    elseif norm:find("enraiz", 1, true) or norm:find("imobiliz", 1, true)
        or norm:find("root", 1, true) or norm:find("nova gel", 1, true)
        or norm:find("frost nova", 1, true) then
        st.rooted = true; st.hasSpecificType = true
    end
end

local function classifyCCBySpellID(sid, st)
    if not sid then return false end
    if CC_STUN_IDS[sid] then
        st.stunned = true; st.outOfControl = true; st.hasSpecificType = true; return true
    elseif CC_SLEEP_IDS[sid] then
        st.sleeping = true; st.outOfControl = true; st.hasSpecificType = true; return true
    elseif CC_FEAR_IDS[sid] then
        st.feared = true; st.outOfControl = true; st.hasSpecificType = true; return true
    elseif CC_CHARM_IDS[sid] then
        st.charmed = true; st.outOfControl = true; st.hasSpecificType = true; return true
    elseif CC_INCAP_IDS[sid] then
        st.incapacitated = true; st.outOfControl = true; st.hasSpecificType = true; return true
    elseif CC_ROOT_IDS[sid] then
        st.rooted = true; st.hasSpecificType = true; return true
    end
    return false
end

function addon.GetPlayerControlState()
    local now = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
    if _ccCache and (now - _ccCacheTime) < 0.08 then
        return _ccCache
    end

    local st = {
        outOfControl = false,
        stunned = false,
        sleeping = false,
        feared = false,
        charmed = false,
        incapacitated = false,
        rooted = false,
        silenced = false,
        hasSpecificType = false,
        locCount = 0,
        fullControl = true,
    }

    -- Dead, ghost, or on taxi flight is never a CC-break trigger.
    if type(UnitIsDeadOrGhost) == "function" then
        local okD, dead = pcall(UnitIsDeadOrGhost, "player")
        if okD and addon.SafeBoolean(dead, false) == true then
            _ccCache, _ccCacheTime = st, now
            return st
        end
    end
    if type(UnitOnTaxi) == "function" then
        local okT, taxi = pcall(UnitOnTaxi, "player")
        if okT and addon.SafeBoolean(taxi, false) == true then
            _ccCache, _ccCacheTime = st, now
            return st
        end
    end

    -- Layer 1: C_LossOfControl (modern Blizzard Loss-of-Control API)
    if C_LossOfControl and type(C_LossOfControl.GetActiveLossOfControlDataCount) == "function" then
        local okC, rawCount = pcall(C_LossOfControl.GetActiveLossOfControlDataCount)
        local count = okC and addon.SafeNumber(rawCount, 0) or 0
        st.locCount = count
        if count > 0 and type(C_LossOfControl.GetActiveLossOfControlData) == "function" then
            for i = 1, count do
                local okD, data = pcall(C_LossOfControl.GetActiveLossOfControlData, i)
                if okD and type(data) == "table" then
                    local locType = addon.SafeString(data.locType, nil)
                    if locType then locType = locType:upper() end
                    local sid = addon.SafeNumber(data.spellID, nil)
                    local disp = addon.SafeString(data.displayText, nil)
                    if locType and LOC_STUN[locType] then
                        st.stunned = true; st.outOfControl = true; st.hasSpecificType = true
                    elseif locType and LOC_SLEEP[locType] then
                        st.sleeping = true; st.outOfControl = true; st.hasSpecificType = true
                    elseif locType and LOC_FEAR[locType] then
                        st.feared = true; st.outOfControl = true; st.hasSpecificType = true
                    elseif locType and LOC_CHARM[locType] then
                        st.charmed = true; st.outOfControl = true; st.hasSpecificType = true
                    elseif locType and LOC_INCAP[locType] then
                        st.incapacitated = true; st.outOfControl = true; st.hasSpecificType = true
                    elseif locType and LOC_ROOT[locType] then
                        st.rooted = true; st.hasSpecificType = true
                    elseif locType and LOC_SILENCE[locType] then
                        st.silenced = true; st.hasSpecificType = true
                    else
                        local matched = classifyCCBySpellID(sid, st)
                        if not matched and disp then
                            classifyCCByText(normCCString(disp), st)
                        end
                    end
                end
            end
        end
    end

    -- Layer 2: HasFullControl() built-in client boolean (false on stun/fear/sleep/charm/poly/sap/freeze)
    if type(HasFullControl) == "function" then
        local okFC, fc = pcall(HasFullControl)
        if okFC then
            local b = addon.SafeBoolean(fc, nil)
            if b == false then
                st.fullControl = false
                st.outOfControl = true
            end
        end
    end

    -- Layer 3: Player harmful auras via C_UnitAuras (when readable)
    if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HARMFUL")
            if not ok or type(aura) ~= "table" then break end
            local sid = addon.SafeNumber(aura.spellId or aura.spellID, nil)
            local matched = classifyCCBySpellID(sid, st)
            if not matched then
                local nm = addon.SafeString(aura.name, nil)
                if nm then classifyCCByText(normCCString(nm), st) end
            end
        end
    end

    _ccCache, _ccCacheTime = st, now
    return st
end

function addon.IsPlayerOutOfControl()
    return addon.GetPlayerControlState().outOfControl == true
end

function addon.IsPlayerStunned()
    return addon.GetPlayerControlState().stunned == true
end

function addon.IsPlayerSleeping()
    return addon.GetPlayerControlState().sleeping == true
end

function addon.IsPlayerFearedOrCharmed()
    local st = addon.GetPlayerControlState()
    return st.feared == true or st.charmed == true
end

function addon.IsPlayerRooted()
    return addon.GetPlayerControlState().rooted == true
end

function addon.DebugControlState()
    _ccCache = nil
    local st = addon.GetPlayerControlState()
    local P = function(...) print("|cff44ddff[CFA cc]|r", ...) end
    P("===== DIAGNÓSTICO DE CONTROLE (CC) =====")
    local okFC, rawFC = pcall(HasFullControl or function() return nil end)
    P("HasFullControl:", okFC and (addon.IsSecretValue(rawFC) and "SECRET" or tostring(rawFC)) or "err",
        "| C_LossOfControl.count:", tostring(st.locCount))
    if C_LossOfControl and type(C_LossOfControl.GetActiveLossOfControlData) == "function" and st.locCount > 0 then
        for i = 1, st.locCount do
            local okD, d = pcall(C_LossOfControl.GetActiveLossOfControlData, i)
            if okD and type(d) == "table" then
                P("  LoC[" .. i .. "]: type=", tostring(addon.SafeString(d.locType, "SECRET")),
                    "spellID=", tostring(addon.SafeNumber(d.spellID, nil)),
                    "text=", tostring(addon.SafeString(d.displayText, "SECRET")))
            end
        end
    end
    P(string.format("Estado: outOfControl=%s stun=%s sleep=%s fear=%s charm=%s incap=%s root=%s specific=%s",
        tostring(st.outOfControl), tostring(st.stunned), tostring(st.sleeping),
        tostring(st.feared), tostring(st.charmed), tostring(st.incapacitated),
        tostring(st.rooted), tostring(st.hasSpecificType)))
    local okR, _, raceTok = pcall(UnitRace or function() return nil end, "player")
    if okR and type(raceTok) == "string" then
        local canon = (addon.RacialTokenAliases and addon.RacialTokenAliases[raceTok:lower()]) or raceTok
        local rd = addon.RacialData and addon.RacialData[canon]
        P("Raça:", tostring(canon), "| racialID:", tostring(rd and rd.spellID),
            "| cond:", tostring(rd and rd.condition),
            "| ativaAgora:", tostring(addon.ShouldUseRacial and addon:ShouldUseRacial(canon, nil)))
    end
    P("===== FIM DIAGNÓSTICO CC =====")
end

-- ---------------------------------------------------------------------------
-- Official Blizzard 12.0 Curve Alpha Sink (C_CurveUtil + UnitHealthPercent /
-- UnitPowerPercent). Evaluates HP/Mana thresholds inside the C++ client engine
-- and feeds the resulting alpha directly to frame:SetAlpha(...) — never reads
-- or branches on secret values in Lua.
--
-- rule = {
--   kind      = "health" | "mana",
--   unit      = "player" | "target" | ...,
--   mode      = "below"  | "above",   -- "below": <= threshold%; "above": > threshold%
--   threshold = number (1..99),
-- }
-- ---------------------------------------------------------------------------
local _vitalCurveCache = {}

function addon.SupportsVitalCurves()
    return C_CurveUtil ~= nil
        and type(C_CurveUtil.CreateColorCurve) == "function"
        and type(CreateColor) == "function"
        and Enum ~= nil and Enum.LuaCurveType ~= nil
        and type(UnitHealthPercent) == "function"
end

local function getVitalCurve(kind, mode, threshold)
    local pct = math.max(1, math.min(99, math.floor((tonumber(threshold) or 50) + 0.5)))
    local key = tostring(kind) .. ":" .. tostring(mode) .. ":" .. tostring(pct)
    if _vitalCurveCache[key] ~= nil then
        return _vitalCurveCache[key] or nil
    end
    if not addon.SupportsVitalCurves() then
        _vitalCurveCache[key] = false
        return nil
    end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        local bound = pct / 100 + 1e-9
        if mode == "above" then
            c:AddPoint(0, CreateColor(1, 1, 1, 0))
            c:AddPoint(bound, CreateColor(1, 1, 1, 1))
            c:AddPoint(1, CreateColor(1, 1, 1, 1))
        else
            -- "below": for health keep exact 0% (dead) hidden at alpha 0; for mana allow 0% mana.
            if kind == "health" then
                c:AddPoint(0, CreateColor(1, 1, 1, 0))
                c:AddPoint(1e-12, CreateColor(1, 1, 1, 1))
            else
                c:AddPoint(0, CreateColor(1, 1, 1, 1))
            end
            c:AddPoint(bound, CreateColor(1, 1, 1, 0))
            c:AddPoint(1, CreateColor(1, 1, 1, 0))
        end
        return c
    end)
    if ok and curve then
        _vitalCurveCache[key] = curve
        return curve
    end
    _vitalCurveCache[key] = false
    return nil
end

function addon.ApplyCurveAlpha(frame, rule)
    if not frame or type(frame.SetAlpha) ~= "function" then return end
    if type(rule) ~= "table" then
        frame:SetAlpha(1)
        return
    end
    local unit = rule.unit or "player"
    local kind = rule.kind or "health"
    local mode = rule.mode or "below"
    local threshold = tonumber(rule.threshold) or 50

    if not UnitExists(unit) then
        frame:SetAlpha(0)
        return
    end
    if type(UnitIsDeadOrGhost) == "function" then
        local okD, dead = pcall(UnitIsDeadOrGhost, unit)
        if okD and addon.SafeBoolean(dead, false) == true then
            frame:SetAlpha(0)
            return
        end
    end

    if kind == "mana" then
        if type(UnitPowerMax) == "function" then
            local okM, maxM = pcall(UnitPowerMax, unit, 0)
            local mNum = okM and addon.SafeNumber(maxM, nil) or nil
            if mNum ~= nil and mNum <= 0 then
                frame:SetAlpha(0)
                return
            end
            -- Direct numeric path when readable
            if mNum ~= nil and mNum > 0 and type(UnitPower) == "function" then
                local okC, curM = pcall(UnitPower, unit, 0)
                local cNum = okC and addon.SafeNumber(curM, nil) or nil
                if cNum ~= nil then
                    local p = (cNum / mNum) * 100
                    local pass = (mode == "above") and (p > threshold) or (p <= threshold)
                    frame:SetAlpha(pass and 1 or 0)
                    return
                end
            end
        end
    else
        if type(UnitHealthMax) == "function" and type(UnitHealth) == "function" then
            local okM, maxH = pcall(UnitHealthMax, unit)
            local okC, curH = pcall(UnitHealth, unit)
            local mNum = okM and addon.SafeNumber(maxH, nil) or nil
            local cNum = okC and addon.SafeNumber(curH, nil) or nil
            if mNum ~= nil and mNum > 0 and cNum ~= nil then
                local p = (cNum / mNum) * 100
                local pass = (mode == "above") and (p > threshold) or (cNum > 0 and p <= threshold)
                frame:SetAlpha(pass and 1 or 0)
                return
            end
        end
    end

    -- Official 12.0 curve path (evaluates secret vitals inside the client engine)
    local curve = getVitalCurve(kind, mode, threshold)
    if curve then
        local okQ, col
        if kind == "mana" and type(UnitPowerPercent) == "function" then
            okQ, col = pcall(UnitPowerPercent, unit, 0, false, curve)
        elseif kind == "health" and type(UnitHealthPercent) == "function" then
            okQ, col = pcall(UnitHealthPercent, unit, false, curve)
        end
        if okQ and col ~= nil then
            local okSet = pcall(function() frame:SetAlpha(col.a) end)
            if okSet then return end
        end
    end

    -- Fallback if curve API is unavailable
    frame:SetAlpha(rule.fallbackAlpha or (mode == "above" and 1 or 0))
end
