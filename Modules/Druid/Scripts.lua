-- Combat Forever Assistant — Druid module: main rotation hub.
-- Isolated inside addon.modules.DRUID. Uses Core + Shared utilities globally:
--   * Global spec detection with Forever's real tree order: { "FER", "BAL", "REST" }
--   * Single Feral spec that adapts dynamically to Bear (Tank) or Cat (Melee DPS)
--   * Extra buff suggestions (Mark of the Wild / Thorns) via BuffLib + cast beliefs
--   * Shared rotation editor with BAL / FER / REST + Extra tabs
local _, addon = ...

local Druid = addon.modules.DRUID
local L = addon.L

local EXTRA_KEYS = { mark = true, thorns = true, aquatic = true, travel = true, ally_help = true }
local TRAVEL_RUN_DELAY = 4
local lastLandForm = nil
local pendingRestoreForm = nil
local pendingRestoreUntil = 0
local wasInAquaticForm = false
local runningSince = nil

local BUFF_RESTORE_SPELLS = {
    [1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true, [9884] = true, [9885] = true, [26990] = true, -- Mark of the Wild
    [21849] = true, [21850] = true, [26991] = true, -- Gift of the Wild
    [467] = true, [782] = true, [1075] = true, [8914] = true, [9756] = true, [9910] = true, [26992] = true, -- Thorns
    [16864] = true, -- Omen of Clarity (cross-tree Balance 11-pt self-buff used by Feral/Balance hybrids)
    [2893] = true, [8946] = true, [2782] = true, [29166] = true, -- Abolish/Cure Poison, Remove Curse, Innervate
}

local function rememberFeralPreference(formKey)
    if formKey ~= "CAT" and formKey ~= "BEAR" then return end
    if addon.charDb then
        addon.charDb.druidLastFeralForm = formKey
    end
end

function Druid.GetFavoriteFeralForm()
    local saved = addon.charDb and addon.charDb.druidLastFeralForm
    if saved == "CAT" or saved == "BEAR" then return saved end
    if lastLandForm == "CAT" or lastLandForm == "BEAR" then return lastLandForm end
    local knowsCat = addon.Compat and addon.Compat.SpellKnown and addon.Compat.SpellKnown(768)
    if knowsCat then return "CAT" end
    return "BEAR"
end

-- ---------------------------------------------------------------------------
-- Event tracker (beliefs, form memory & talent cache invalidation)
-- ---------------------------------------------------------------------------
local tracker = CreateFrame("Frame", "CombatForeverAssistantDruidTracker", UIParent)
tracker:RegisterEvent("PLAYER_ENTERING_WORLD")
tracker:RegisterEvent("PLAYER_TARGET_CHANGED")
tracker:RegisterEvent("PLAYER_DEAD")
tracker:RegisterEvent("SPELLS_CHANGED")
tracker:RegisterEvent("PLAYER_TALENT_UPDATE")
tracker:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(tracker.RegisterEvent, tracker, "TRAIT_CONFIG_UPDATED")

tracker:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_TARGET_CHANGED" then
        Druid.OnTargetChanged()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        Druid.ClearAllBeliefs()
        pendingRestoreForm = nil
        wasInAquaticForm = false
        pendingRestoreUntil = 0
        runningSince = nil
        addon:InvalidateSpecTalentCache("DRUID")
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "TRAIT_CONFIG_UPDATED" then
        addon:InvalidateSpecTalentCache("DRUID")
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" then
            local sid = addon.SafeNumber(spellID, nil)
            local nowT = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
            if sid == 1066 then
                wasInAquaticForm = true
            elseif sid == 5487 or sid == 9634 then
                rememberFeralPreference("BEAR")
                lastLandForm = "BEAR"
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreUntil = 0
            elseif sid == 768 then
                rememberFeralPreference("CAT")
                lastLandForm = "CAT"
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreUntil = 0
            elseif sid == 24858 or sid == 24907 then
                lastLandForm = "MOONKIN"
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreUntil = 0
            elseif sid == 783 then
                runningSince = nil
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreUntil = 0
            elseif sid and BUFF_RESTORE_SPELLS[sid] then
                -- After casting a self-buff/dispel on ourselves OR helping a friendly player,
                -- remember to return to our previous shapeshift form (never triggers on friendly NPCs).
                local onFriendlyNPC = addon.TargetIsFriendlyOther and addon.TargetIsFriendlyOther()
                    and not (addon.TargetIsFriendlyOtherPlayer and addon.TargetIsFriendlyOtherPlayer())
                if not onFriendlyNPC then
                    local prevForm = lastLandForm
                    if prevForm == "BEAR" or prevForm == "CAT" or prevForm == "MOONKIN" then
                        pendingRestoreForm = prevForm
                        pendingRestoreUntil = nowT + 15
                    end
                end
            end
            pcall(Druid.RegisterCast, spellID)
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Global spec detection registration
-- Forever visual tree order left-to-right: { "BAL", "FER", "REST" }
-- (Balance = left, Feral Combat = middle, Restoration = right).
-- ---------------------------------------------------------------------------
addon:RegisterSpecDetection(Druid, {
    charDbKey       = "druidSpec",
    treeOrder       = { "BAL", "FER", "REST" },
    validSpecs      = { "FER", "BAL", "REST" },
    signatures      = {
        { spellID = 24858, spec = "BAL",  source = "Moonkin Form" },
        { spellID = 18562, spec = "REST", source = "Swiftmend" },
        { spellID = 16979, spec = "FER",  source = "Feral Charge" },
        { spellID = 33876, spec = "FER",  source = "Mangle (Cat)" },
        { spellID = 33878, spec = "FER",  source = "Mangle (Bear)" },
    },
    defaultSpec     = "FER",
    defaultTiebreak = "FER",
})

function Druid:DetectSpec()
    return addon:DetectSpec(self)
end

function Druid:SetSpecOverride(specKey)
    if not addon.charDb then return false end
    if specKey == "auto" then
        addon.charDb.druidSpec = nil
        addon:InvalidateSpecTalentCache("DRUID")
        return true
    end
    if specKey ~= "BAL" and specKey ~= "FER" and specKey ~= "REST" then return false end
    addon.charDb.druidSpec = specKey
    return true
end

function Druid:IsExtraSuggestionEnabled(key)
    if not EXTRA_KEYS[key] then return false end
    local settings = addon.charDb and addon.charDb.druidExtras
    return type(settings) ~= "table" or settings[key] ~= false
end

function Druid:SetExtraSuggestionEnabled(key, enabled)
    if not EXTRA_KEYS[key] or type(enabled) ~= "boolean" or not addon.charDb then return false end
    if type(addon.charDb.druidExtras) ~= "table" then addon.charDb.druidExtras = {} end
    local settings = addon.charDb.druidExtras
    if enabled then
        settings[key] = nil
        if not next(settings) then addon.charDb.druidExtras = nil end
    else
        settings[key] = false
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Env helpers (secret-safe, using global Shared helpers)
-- ---------------------------------------------------------------------------
local function readNum(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    return ok and addon.SafeNumber(v, nil) or nil
end

local function healthPct(unit)
    local cur = readNum(UnitHealth, unit)
    local max = readNum(UnitHealthMax, unit)
    if not cur or not max or max <= 0 then return nil end
    return math.max(0, math.min(100, math.floor((cur / max) * 100 + 0.5)))
end

local function powerPct(unit, powerType)
    local cur = readNum(UnitPower, unit, powerType)
    local max = readNum(UnitPowerMax, unit, powerType)
    if not cur or not max or max <= 0 then return nil end
    return math.max(0, math.min(100, math.floor((cur / max) * 100 + 0.5)))
end

local function inCombat(unit)
    if type(UnitAffectingCombat) == "function" then
        local ok, v = pcall(UnitAffectingCombat, unit or "player")
        if ok and not (_G.issecretvalue and issecretvalue(v)) then return v == true end
    end
    if type(InCombatLockdown) == "function" then
        local ok, v = pcall(InCombatLockdown)
        if ok and not (_G.issecretvalue and issecretvalue(v)) then return v == true end
    end
    return false
end

local function playerIsFriendlyTarget()
    if not UnitExists("target") or type(UnitIsFriend) ~= "function" then return false end
    local ok, friendly = pcall(UnitIsFriend, "player", "target")
    return ok and not (_G.issecretvalue and issecretvalue(friendly)) and friendly == true
end

local function chooseHealTarget()
    local selfHP = healthPct("player")
    local targetHP
    if playerIsFriendlyTarget() then targetHP = healthPct("target") end
    if targetHP and targetHP < 95 and (not selfHP or targetHP < selfHP) then
        return "target", targetHP
    end
    if selfHP and selfHP < 95 then return "player", selfHP end
    if targetHP and targetHP < 95 then return "target", targetHP end
    return "player", selfHP
end

local function countEnemies(hasEnemy, isMeleeForm)
    if type(addon.CountActiveEnemies) == "function" then
        return addon.CountActiveEnemies(hasEnemy, isMeleeForm and { meleeOnly = true } or nil)
    end
    return hasEnemy and 1 or 0
end

local function playerIsMoving()
    if type(GetUnitSpeed) == "function" then
        local ok, s = pcall(GetUnitSpeed, "player")
        local spd = ok and addon.SafeNumber(s, nil) or nil
        if spd ~= nil then return spd > 0 end
    end
    if type(IsPlayerMoving) == "function" then
        local ok, m = pcall(IsPlayerMoving)
        if ok and addon.SafeBoolean(m, false) == true then return true end
    end
    return false
end

local function playerIsOutdoors()
    if type(IsOutdoors) == "function" then
        local ok, v = pcall(IsOutdoors)
        if ok then return addon.SafeBoolean(v, false) == true end
    end
    return false
end

local function playerIsStealthed()
    if type(IsStealthed) == "function" then
        local ok, v = pcall(IsStealthed)
        if ok and addon.SafeBoolean(v, false) == true then return true end
    end
    return addon.HasBuff and addon.HasBuff("player", 5215) or false
end

-- Strict melee range check for Druid Feral (never suggest melee abilities when far from target):
-- Uses spell range probe (Claw/Maul/Mangle), IsInMeleeRange, TargetDistance, and CheckInteractDistance.
local function resolveDruidMeleeRange(hasEnemy, isBear, isCat)
    if not hasEnemy then return false end
    -- 1) Direct melee spell probe (Claw 1082 in Cat, Maul 6807 in Bear, or either in Travel/Aquatic/Humanoid)
    if type(addon.IsSpellInRangeEx) == "function" then
        local probes = isCat and { 1082, 1822, 33876 }
            or (isBear and { 6807, 779, 33878 })
            or { 1082, 6807, 5211 }
        for _, pid in ipairs(probes) do
            local known = addon.Compat and addon.Compat.HighestKnownSpellID
                and addon.Compat.HighestKnownSpellID(pid)
            local nm = known and addon.SpellName and addon.SpellName(known)
            if nm then
                local r = addon:IsSpellInRangeEx(nm, "target")
                if r ~= nil then return r == true end
            end
        end
    end
    -- 2) Core melee helper (Attack action slot / UnitDistanceSquared <= 5yd)
    if type(addon.IsInMeleeRange) == "function" then
        local r = addon:IsInMeleeRange("target")
        if r ~= nil then return r == true end
    end
    -- 3) TargetDistance fallback
    if type(addon.TargetDistance) == "function" then
        local dist = addon:TargetDistance("target")
        if dist ~= nil then return dist <= 6 end
    end
    -- 4) CheckInteractDistance(target, 3) (~9.9yd duel range; false guarantees far away)
    if type(CheckInteractDistance) == "function" then
        local ok, close = pcall(CheckInteractDistance, "target", 3)
        if ok then
            local b = addon.SafeBoolean(close, nil)
            if b ~= nil then return b end
        end
    end
    return false
end

function Druid:BuildEnv(specKey)
    local hasEnemy = addon.UnitTargetExistsAndAttackable()
    local form = Druid.ActiveForm()
    local isCat = form == "CAT"
    local isBear = form == "BEAR"
    local isCaster = not isCat and not isBear and form ~= "AQUATIC" and form ~= "TRAVEL"
    if isCat then rememberFeralPreference("CAT") elseif isBear then rememberFeralPreference("BEAR") end

    local healUnit, healHealth = "player", nil
    local hasHoT = false
    if specKey == "REST" then
        healUnit, healHealth = chooseHealTarget()
        local rejuvName = addon.SpellName(774)
        local regrowthName = addon.SpellName(8936)
        if healUnit and addon.Compat and addon.Compat.CheckBuff then
            hasHoT = (rejuvName and addon.Compat.CheckBuff(rejuvName, healUnit))
                or (regrowthName and addon.Compat.CheckBuff(regrowthName, healUnit))
                or false
        end
    end

    local enemies = hasEnemy and countEnemies(hasEnemy, isBear or isCat) or 0
    local combo = 0
    if isCat and hasEnemy then
        combo = readNum(GetComboPoints, "player", "target")
        if combo == nil then combo = readNum(GetComboPoints, "player") end
        if combo == nil then combo = readNum(UnitPower, "player", 4) end
        combo = combo or 0
    end

    local inMelee = resolveDruidMeleeRange(hasEnemy, isBear, isCat)
    local targetCast = hasEnemy and addon.IsTargetInterruptibleCasting("target") or false
    local lostAggro = hasEnemy and (addon.PlayerLostAggro and addon.PlayerLostAggro("target") or false) or false
    local canAttackBehind = hasEnemy and isCat and (addon.CanUseBehindAttack and addon.CanUseBehindAttack("target") or false) or false

    local ffActive = hasEnemy and (isCaster or isCat or isBear)
        and Druid.IsTargetDebuffActive(770, "faerie_fire", false) or false

    local env = {
        spec = specKey,
        form = form,
        myHP = healthPct("player"),
        targetHP = hasEnemy and healthPct("target") or nil,
        manaPct = powerPct("player", 0),
        hasMana = (readNum(UnitPowerMax, "player", 0) or 0) > 0,
        rage = isBear and readNum(UnitPower, "player", 1) or nil,
        energy = isCat and readNum(UnitPower, "player", 3) or nil,
        combo = isCat and (combo or 0) or 0,
        hasActiveEnemy = hasEnemy,
        inCombat = inCombat("player"),
        isMoving = playerIsMoving(),
        isOutdoors = playerIsOutdoors(),
        isStealthed = isCat and playerIsStealthed() or false,
        isPvP = addon.IsPvPEnvironment(),
        targetDistance = hasEnemy and addon:TargetDistance("target") or nil,
        inMeleeRange = inMelee,
        isMelee = inMelee,
        tooCloseForRanged = inMelee,
        enemyCount = enemies,
        isAoE = enemies >= 2,
        targetCasting = targetCast,
        targetInterruptible = targetCast,
        lostAggro = lostAggro,
        canAttackBehind = canAttackBehind,
        hasTargetTarget = hasEnemy and UnitExists("targettarget") and true or false,
        targetTargetIsPlayer = hasEnemy and UnitExists("targettarget") and addon.UnitIsSame("targettarget", "player") or
            false,
        healUnit = healUnit,
        healHealth = healHealth,
        emergencyHealing = specKey == "REST" and healHealth ~= nil and healHealth <= 35,
        hasHoT = hasHoT,

        -- Debuffs (API HARMFUL|PLAYER + slot belief with miss-reconciliation) — only scan debuffs relevant to current form
        targetDebuffRake = hasEnemy and isCat and Druid.IsTargetDebuffActive(1822, "rake", true, combo) or false,
        targetDebuffRip = hasEnemy and isCat and Druid.IsTargetDebuffActive(1079, "rip", true, combo) or false,
        targetDebuffMoonfire = hasEnemy and isCaster and Druid.IsTargetDebuffActive(8921, "moonfire", true) or false,
        targetDebuffInsectSwarm = hasEnemy and isCaster and Druid.IsTargetDebuffActive(5570, "insect_swarm", true) or
            false,
        targetDebuffFaerieFire = ffActive,
        targetDebuffFaerieFireFeral = ffActive,
        targetDebuffMangleCat = hasEnemy and isCat and Druid.IsTargetDebuffActive(33876, "mangle_cat", false) or false,
        targetDebuffMangleBear = hasEnemy and isBear and Druid.IsTargetDebuffActive(33878, "mangle_bear", false) or false,
        targetDebuffDemoralizingRoar = hasEnemy and isBear and Druid.IsTargetDebuffActive(99, "demoralizing_roar", false) or
            false,

        -- Player combat buffs
        tigerFuryActive = isCat and Druid.IsPlayerBuffActive(5217, "tiger_fury", "TigersFury") or false,
        barkskinActive = Druid.IsPlayerBuffActive(22812, "barkskin", "Barkskin"),
        naturesSwiftnessActive = Druid.IsPlayerBuffActive(17116, "natures_swiftness"),
    }
    return env
end

-- ---------------------------------------------------------------------------
-- Suggestion plumbing (uses global Compat.HighestKnownSpellID + CheckCastable)
-- ---------------------------------------------------------------------------
Druid.TickFlashUsed = nil
Druid.PendingSuggestion = nil

function Druid:Suggest(spellID, color, asAdditional)
    if self.TickFlashUsed then return false end
    self.TickFlashUsed = true
    local knownID = addon.Compat and addon.Compat.HighestKnownSpellID
        and addon.Compat.HighestKnownSpellID(spellID) or spellID
    local suggestion = { spellID = knownID or spellID, color = color or "Utility" }
    if asAdditional and self.PendingSuggestion then
        self.PendingSuggestion.additional = self.PendingSuggestion.additional or {}
        table.insert(self.PendingSuggestion.additional, suggestion)
    else
        self.PendingSuggestion = suggestion
    end
    return true
end

function Druid:TryFlash(spellID, color, condition, name, env, opts, asAdditional)
    if self.TickFlashUsed then return false end
    opts = opts or {}
    local knownID = addon.Compat and addon.Compat.HighestKnownSpellID
        and addon.Compat.HighestKnownSpellID(spellID)
    if not knownID then return false end
    local localizedName = addon.SpellName(knownID)
    if not localizedName then return false end
    if addon:IsPressSuppressed(localizedName) then return false end
    if type(condition) == "function" then
        local ok, passed = pcall(condition, env)
        if not ok or not passed then return false end
    end

    local unit = opts.unit
    if opts.unitKey and type(env) == "table" then unit = env[opts.unitKey] end
    local dbg = {}
    local castable = addon.CheckCastable({
        SpellID = knownID,
        SpellName = localizedName,
        EnemyTargetNeeded = opts.noEnemy ~= true,
        Unit = unit or (opts.noEnemy and "player" or "target"),
        NoRangeCheck = (opts.noRange or opts.noRangeCheck) and true or nil,
        NotIfActive = opts.notIfActive and true or nil,
        Debug = dbg,
    })
    if not castable then
        addon:DebugPrint("Druid", tostring(name or spellID), "BLOQUEADO:", tostring(dbg.reason))
        return false
    end
    return self:Suggest(knownID, color or "Damage", asAdditional)
end

-- ---------------------------------------------------------------------------
-- Smart Shapeshift Management:
--   1) In water + enemy selected in melee range -> immediately enter favorite
--      Feral form (Cat or Bear) to fight!
--   2) In water out of combat (not melee fighting) -> Aquatic Form (1066) +
--      remember previous land form to restore on land.
--   3) In Travel Form (783): NEVER drop Travel Form just because you entered
--      combat; ONLY switch to favorite Feral form when in combat + melee + target.
--   4) Outdoors, not mounted, not swimming, running >= 4s -> Travel Form (783).
--   5) After leaving water OR casting buffs (Mark/Thorns) -> restore previous
--      land form (Bear / Cat / Moonkin) once missing buffs are done.
-- ---------------------------------------------------------------------------
local function playerIsSwimming()
    if type(IsSwimming) == "function" then
        local ok, v = pcall(IsSwimming)
        if ok and addon.SafeBoolean(v, false) == true then return true end
    end
    return false
end

local function formRestoreSpellID(formKey)
    if formKey == "BEAR" then
        return (addon.Compat and addon.Compat.HighestKnownSpellID and addon.Compat.HighestKnownSpellID(5487)) or 5487
    elseif formKey == "CAT" then
        return 768
    elseif formKey == "MOONKIN" then
        return 24858
    end
    -- HUMANOID / nil: clicking Aquatic Form (1066) again cancels Aquatic Form
    return 1066
end

local function trySuggestSelfSpell(spellID, color)
    local knownID = (addon.Compat and addon.Compat.HighestKnownSpellID
        and addon.Compat.HighestKnownSpellID(spellID)) or spellID
    if not knownID then return nil end
    local name = addon.SpellName and addon.SpellName(knownID)
    if not name or addon:IsPressSuppressed(name) then return nil end
    if addon.CheckCastable({
            SpellID = knownID, SpellName = name, EnemyTargetNeeded = false,
            Unit = "player", NoRangeCheck = true,
        }) then
        return { spellID = knownID, color = color or "Utility" }
    end
    return nil
end

local function trySuggestAllySpell(spellID, unit, color, maxYards)
    local knownID = (addon.Compat and addon.Compat.HighestKnownSpellID
        and addon.Compat.HighestKnownSpellID(spellID))
    if not knownID then return nil end
    local name = addon.SpellName and addon.SpellName(knownID)
    if not name or addon:IsPressSuppressed(name) then return nil end
    if unit ~= "player" and addon.Healer and type(addon.Healer.IsUnitInRange) == "function" then
        local inRange = addon.Healer.IsUnitInRange(unit, knownID, maxYards or 30)
        if not inRange then return nil end
    end
    if addon.CheckCastable({
            SpellID = knownID, SpellName = name, EnemyTargetNeeded = false,
            Unit = unit, NoRangeCheck = (unit == "player"),
        }) then
        return { spellID = knownID, color = color or "Utility" }
    end
    return nil
end

local function unitHasAbolishPoison(unit)
    if unit == "target" and Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("abolish_poison") then
        return true
    end
    if unit == "player" and Druid.IsPlayerBuffActive and Druid.IsPlayerBuffActive(2893, "abolish_poison") then
        return true
    end
    if addon.HasBuff and (addon.HasBuff(unit, 2893) or addon.HasBuff(unit, 3137)) then
        return true
    end
    return false
end

-- Friendly PLAYER target assistance (strictly ignores NPCs/enemies):
--   1) Dead ally: Rebirth (in combat) / Revive (out of combat, standing)
--   2) Dispellable debuffs: Poison -> Abolish Poison (2893) / Cure Poison (8946);
--                           Curse  -> Remove Curse (2782)
--   3) Emergency / injury heals (when ally HP is readable)
--   4) Low-mana caster ally in combat -> Innervate (29166)
--   5) Missing buffs (when ally auras are readable, never loops on secret auras):
--      Mark of the Wild (1126) & Thorns (467)
local function allySupportSuggestion(env)
    if not Druid:IsExtraSuggestionEnabled("ally_help") then return nil end
    if not (addon.TargetIsFriendlyOtherPlayer and addon.TargetIsFriendlyOtherPlayer()) then
        return nil
    end

    local isDead = addon.Healer and addon.Healer.IsUnitDead and addon.Healer.IsUnitDead("target") or false
    if isDead then
        if env.inCombat then
            local s = trySuggestAllySpell(20484, "target", "Defensive", 30) -- Rebirth (Battle Res)
            if s then return s end
        elseif not env.isMoving then
            local s = trySuggestAllySpell(50769, "target", "Utility", 30) -- Revive (out-of-combat Res)
            if s then return s end
        end
        return nil
    end

    -- 2) Remove Poison (Abolish Poison preferred, Cure Poison fallback) & Remove Curse
    if addon.Healer and type(addon.Healer.ScanUnitDispellable) == "function" then
        local disp = addon.Healer.ScanUnitDispellable("target")
        if disp.poison and not unitHasAbolishPoison("target") then
            local s = trySuggestAllySpell(2893, "target", "Defensive", 30) -- Abolish Poison
            if s then return s end
            if not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("cure_poison")) then
                local s2 = trySuggestAllySpell(8946, "target", "Defensive", 30) -- Cure Poison
                if s2 then return s2 end
            end
        end
        if disp.curse and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("remove_curse")) then
            local s = trySuggestAllySpell(2782, "target", "Defensive", 30) -- Remove Curse
            if s then return s end
        end
    end

    -- 3) Save injured ally (when HP is readable, OR via official C_CurveUtil in combat!)
    local allyHP = healthPct("target")
    if allyHP ~= nil and allyHP < 90 then
        local hasHoT = (addon.HasBuff and (addon.HasBuff("target", 774) or addon.HasBuff("target", 8936))) or false
        if allyHP <= 45 then
            if env.inCombat and not env.naturesSwiftnessActive then
                local ns = trySuggestSelfSpell(17116, "Defensive")
                if ns then return ns end
            end
            if hasHoT then
                local sm = trySuggestAllySpell(18562, "target", "Defensive", 40) -- Swiftmend
                if sm then return sm end
            end
            if not env.isMoving then
                local rg = trySuggestAllySpell(8936, "target", "Defensive", 40) -- Regrowth
                if rg then return rg end
                local ht = trySuggestAllySpell(5185, "target", "Defensive", 40) -- Healing Touch
                if ht then return ht end
            end
        elseif allyHP <= 70 and not env.isMoving then
            local rg = trySuggestAllySpell(8936, "target", "Defensive", 40)
            if rg then return rg end
        end
        if not hasHoT then
            local rj = trySuggestAllySpell(774, "target", "Defensive", 40) -- Rejuvenation
            if rj then return rj end
        end
    elseif allyHP == nil and env.inCombat and addon.SupportsVitalCurves and addon.SupportsVitalCurves()
        and env.form ~= "CAT" and env.form ~= "BEAR" then
        local hasHoT = (addon.HasBuff and (addon.HasBuff("target", 774) or addon.HasBuff("target", 8936))) or false
        if not hasHoT then
            local rj = trySuggestAllySpell(774, "target", "Defensive", 40)
            if rj then
                rj.alphaRule = { kind = "health", unit = "target", mode = "below", threshold = 75 }
                return rj
            end
        end
    end

    -- 4) Innervate low-mana caster/healer ally in combat
    if env.inCombat and addon.TargetUsesMana and addon.TargetUsesMana()
        and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("innervate"))
        and not (addon.HasBuff and addon.HasBuff("target", 29166)) then
        local allyMana = powerPct("target", 0)
        if allyMana ~= nil and allyMana <= 25 then
            local iv = trySuggestAllySpell(29166, "target", "Utility", 30)
            if iv then return iv end
        end
    end

    -- 5) Missing buffs on friendly player (Mark of the Wild & Thorns)
    -- Only suggest when target auras are readable (never spam if auras are secret),
    -- and avoid dropping Bear/Cat during combat for non-urgent stat buffs.
    if not (env.inCombat and (env.form == "CAT" or env.form == "BEAR")) and not env.isStealthed then
        if Druid:IsExtraSuggestionEnabled("mark")
            and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("mark"))
            and addon.InspectBuff then
            local hasMark, readable = addon.InspectBuff("target", 1126, "MarkOfTheWild")
            if readable and not hasMark then
                local s = trySuggestAllySpell(1126, "target", "Utility", 30)
                if s then return s end
            end
        end
        if Druid:IsExtraSuggestionEnabled("thorns")
            and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("thorns"))
            and addon.InspectBuff then
            local hasThorns, readable = addon.InspectBuff("target", 467, "Thorns")
            if readable and not hasThorns then
                local s = trySuggestAllySpell(467, "target", "Utility", 30)
                if s then return s end
            end
        end
    end

    return nil
end

-- Self-cleanse Poison / Curse when not targeting a friendly NPC and not fighting in Bear/Cat
local function selfDispelSuggestion(env)
    if not Druid:IsExtraSuggestionEnabled("ally_help") then return nil end
    if env.isStealthed then return nil end
    if env.inCombat and (env.form == "CAT" or env.form == "BEAR") then return nil end
    if addon.TargetIsFriendlyOther and addon.TargetIsFriendlyOther() then return nil end
    if not (addon.Healer and type(addon.Healer.ScanUnitDispellable) == "function") then return nil end
    local disp = addon.Healer.ScanUnitDispellable("player")
    if disp.poison and not unitHasAbolishPoison("player") then
        local s = trySuggestSelfSpell(2893, "Defensive")
        if s then return s end
        local s2 = trySuggestSelfSpell(8946, "Defensive")
        if s2 then return s2 end
    end
    if disp.curse then
        local s = trySuggestSelfSpell(2782, "Defensive")
        if s then return s end
    end
    return nil
end

local function needsAnyExtraBuff()
    -- Omen of Clarity (16864, Balance 11-pt talent) is self-only: safe even when targeting an NPC!
    if addon.Compat and addon.Compat.SpellKnown and addon.Compat.SpellKnown(16864) == true
        and not Druid.IsPlayerBuffActive(16864, "omen_of_clarity") then
        local s = trySuggestSelfSpell(16864)
        if s then return s end
    end
    -- Never recommend targetable self-buffs while targeting a friendly NPC or another ally:
    -- pressing the spell would cast it on the NPC instead of on the player and loop.
    if addon.TargetIsFriendlyOther and addon.TargetIsFriendlyOther() then
        return nil
    end
    if Druid:IsExtraSuggestionEnabled("mark")
        and not Druid.IsPlayerBuffActive(1126, "mark_of_the_wild", "MarkOfTheWild") then
        local s = trySuggestSelfSpell(1126)
        if s then return s end
    end
    if Druid:IsExtraSuggestionEnabled("thorns")
        and not Druid.IsPlayerBuffActive(467, "thorns", "Thorns") then
        local s = trySuggestSelfSpell(467)
        if s then return s end
    end
    return nil
end

local function smartFormAndExtraSuggestion(env)
    local swimming = playerIsSwimming()
    local form = env.form
    local now = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
    local favForm = Druid.GetFavoriteFeralForm()
    local favSpellID = formRestoreSpellID(favForm)

    if form == "AQUATIC" then
        wasInAquaticForm = true
        if pendingRestoreForm == nil and lastLandForm and lastLandForm ~= "TRAVEL" then
            pendingRestoreForm = lastLandForm
        end
    end

    -- A) IN WATER (swimming):
    if swimming then
        runningSince = nil
        -- Rule 5: Inside water + enemy target selected at melee range -> immediately shift into Cat/Bear!
        if env.spec == "FER" and env.hasActiveEnemy and env.inMeleeRange == true then
            if form ~= "CAT" and form ~= "BEAR" then
                return trySuggestSelfSpell(favSpellID)
            end
            return nil
        end
        -- Otherwise, out of combat in water -> Aquatic Form (1066)
        if Druid:IsExtraSuggestionEnabled("aquatic") and not env.inCombat and form ~= "AQUATIC" then
            local sug = trySuggestSelfSpell(1066)
            if sug then
                if pendingRestoreForm == nil then
                    pendingRestoreForm = (lastLandForm and lastLandForm ~= "TRAVEL") and lastLandForm or form
                end
                return sug
            end
        end
        return nil
    end

    -- B) CURRENTLY IN TRAVEL FORM (on land):
    -- Rule 4: Do NOT leave Travel Form just because you entered combat;
    -- ONLY switch to favorite Feral form (Bear/Cat) when in combat + melee + enemy target!
    if form == "TRAVEL" then
        runningSince = nil
        if env.spec == "FER" and env.inCombat and env.hasActiveEnemy and env.inMeleeRange == true then
            return trySuggestSelfSpell(favSpellID)
        end
        local allyHelp = allySupportSuggestion(env)
        if allyHelp then return allyHelp end
        return nil
    end

    -- C) RUNNING OUTDOORS >= 4s -> TRAVEL FORM (783):
    -- Rule 4: When unmounted, outdoors, not swimming, running for 4s continuously
    -- (and NOT actively fighting an enemy in melee), recommend Travel Form.
    local inMeleeFight = env.inCombat and env.hasActiveEnemy and env.inMeleeRange == true
    if Druid:IsExtraSuggestionEnabled("travel") and env.isOutdoors and env.isMoving and not inMeleeFight and not env.isStealthed then
        if not runningSince then runningSince = now end
        if (now - runningSince) >= TRAVEL_RUN_DELAY then
            local sug = trySuggestSelfSpell(783)
            if sug then return sug end
        end
    else
        runningSince = nil
    end

    -- C2) TARGETED FRIENDLY PLAYER SUPPORT (Revive/Rebirth, Remove Poison/Curse, Heal, Innervate, Mark/Thorns):
    -- Strictly ignores NPCs (UnitIsPlayer == true); takes priority over form restore until ally is helped!
    local allyHelp = allySupportSuggestion(env)
    if allyHelp then
        if pendingRestoreForm ~= nil and pendingRestoreUntil > 0 then
            pendingRestoreUntil = now + 15
        end
        return allyHelp
    end

    -- C3) SELF-CLEANSE Poison / Curse (when safe and not targeting a friendly NPC):
    local selfDispel = selfDispelSuggestion(env)
    if selfDispel then
        return selfDispel
    end

    -- D) MISSING EXTRA BUFFS (Mark of the Wild / Thorns) — never force dropping Bear/Cat in combat:
    local missingBuff = nil
    if not (env.inCombat and (form == "CAT" or form == "BEAR")) and not env.isStealthed then
        missingBuff = needsAnyExtraBuff()
    end

    -- E) RESTORE PREVIOUS FORM after leaving water OR after casting a buff (Rule 3 + Aquatic):
    if wasInAquaticForm or (pendingRestoreForm ~= nil and pendingRestoreUntil > 0) then
        -- If leaving water while still in Aquatic and previous form was HUMANOID, cancel Aquatic
        if wasInAquaticForm and (not pendingRestoreForm or pendingRestoreForm == "HUMANOID") then
            if form == "AQUATIC" and not env.inCombat then
                local sug = trySuggestSelfSpell(1066)
                if sug then return sug end
            end
            wasInAquaticForm = false
            pendingRestoreForm = nil
            pendingRestoreUntil = 0
        elseif pendingRestoreForm and form == pendingRestoreForm then
            -- Already back in the previous form!
            wasInAquaticForm = false
            pendingRestoreForm = nil
            pendingRestoreUntil = 0
            lastLandForm = form
        else
            -- If a buff is still missing (e.g. just cast Mark, still need Thorns), finish buffing first!
            if missingBuff then
                pendingRestoreUntil = now + 15
                return missingBuff
            end
            if pendingRestoreUntil == 0 then
                pendingRestoreUntil = now + 15
            end
            if now < pendingRestoreUntil and pendingRestoreForm then
                if not env.inCombat or (env.hasActiveEnemy and env.inMeleeRange == true) then
                    local sug = trySuggestSelfSpell(formRestoreSpellID(pendingRestoreForm))
                    if sug then return sug end
                end
            else
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreUntil = 0
            end
        end
    end

    -- Track current land form (for future water/buff restore)
    if form == "BEAR" or form == "CAT" or form == "MOONKIN" or form == "HUMANOID" then
        lastLandForm = form
    end

    -- Return missing buff (Mark/Thorns) if applicable
    if missingBuff then
        return missingBuff
    end

    return nil
end

local function nextExtraSuggestion(env)
    return smartFormAndExtraSuggestion(env)
end

local function isSpellInFamily(spellID, baseID)
    if not spellID then return false end
    if spellID == baseID then return true end
    local fam = addon.Compat and addon.Compat.FamilyOf
    return fam ~= nil and fam[spellID] ~= nil and fam[spellID] == fam[baseID]
end

local function appendFlatSuggestion(primary, item)
    if not item then return primary end
    if not primary then return item end
    primary.additional = primary.additional or {}
    local sub = item.additional
    if sub then item.additional = nil end
    primary.additional[#primary.additional + 1] = item
    if type(sub) == "table" then
        for _, s in ipairs(sub) do
            primary.additional[#primary.additional + 1] = s
        end
    end
    return primary
end

-- Determines target HP execute cutoffs for Ferocious Bite vs Rip / Rake:
--   * Normal / trivial / minus mobs (especially in a group) melt fast -> switch from
--     bleeds to Ferocious Bite early (40-45% for Rip, 35-40% for 3-4 CP early Bite).
--   * Elites, bosses and PvP players live longer -> let bleeds tick until <= 25% (20% early Bite).
local function druidTargetExecuteCutoffs(env)
    local cls = nil
    if type(UnitClassification) == "function" then
        local ok, c = pcall(UnitClassification, "target")
        if ok then cls = addon.SafeString(c, nil) end
    end
    local isTough = (cls == "worldboss" or cls == "elite" or cls == "rareelite") or (env.isPvP == true)
    if isTough then
        return 25, 20
    end
    local inGroup = addon.Healer and addon.Healer.IsInGroup and addon.Healer.IsInGroup() or false
    if inGroup then
        return 45, 40
    end
    return 40, 35
end

local function tryBuildCatAbility(spellID, color)
    local knownID = addon.Compat and addon.Compat.HighestKnownSpellID
        and addon.Compat.HighestKnownSpellID(spellID)
    if not knownID then return nil end
    local name = addon.SpellName and addon.SpellName(knownID)
    if not name or addon:IsPressSuppressed(name) then return nil end
    if addon.CheckCastable({
            SpellID = knownID, SpellName = name, EnemyTargetNeeded = true,
            Unit = "target", NoRangeCheck = true,
        }) then
        return { spellID = knownID, color = color or "Damage" }
    end
    return nil
end

-- Applies official Blizzard 12.0 target-HP curves so Cat Form smoothly switches from
-- bleeds (Rip / Rake) to Ferocious Bite (or direct Claw) when the target is near death!
local function applyCatExecuteCurves(rotation, env)
    if not rotation or env.form ~= "CAT" or not env.hasActiveEnemy or env.inMeleeRange ~= true then
        return rotation
    end
    if env.targetHP ~= nil or not (addon.SupportsVitalCurves and addon.SupportsVitalCurves()) then
        return rotation
    end
    local cp = env.combo or 0
    local ripCutoff, earlyBiteCutoff = druidTargetExecuteCutoffs(env)

    -- 1) At 5 CP when Rip was chosen: Rip glows while target HP > ripCutoff;
    --    Ferocious Bite automatically takes over when target HP <= ripCutoff!
    if isSpellInFamily(rotation.spellID, 1079) then
        local bite = tryBuildCatAbility(22568, "Damage")
        if bite then
            rotation.alphaRule = { kind = "health", unit = "target", mode = "above", threshold = ripCutoff }
            bite.alphaRule = { kind = "health", unit = "target", mode = "below", threshold = ripCutoff }
            appendFlatSuggestion(rotation, bite)
        end
        return rotation
    end

    -- 2) At 3-4 CP when Rake or a builder (Claw/Shred/Mangle) was chosen:
    --    switch straight to Ferocious Bite when target HP <= earlyBiteCutoff!
    if cp >= 3 and (isSpellInFamily(rotation.spellID, 1822)
        or isSpellInFamily(rotation.spellID, 1082)
        or isSpellInFamily(rotation.spellID, 5221)
        or isSpellInFamily(rotation.spellID, 33876)) then
        local bite = tryBuildCatAbility(22568, "Damage")
        if bite then
            rotation.alphaRule = { kind = "health", unit = "target", mode = "above", threshold = earlyBiteCutoff }
            bite.alphaRule = { kind = "health", unit = "target", mode = "below", threshold = earlyBiteCutoff }
            appendFlatSuggestion(rotation, bite)
        end
        return rotation
    end

    -- 3) At 0-2 CP when Rake (bleed) was chosen on a nearly-dead target (<= 20% HP):
    --    skip the 9s bleed and finish with Ferocious Bite (at 2 CP) or instant Claw (0-1 CP)!
    if cp < 3 and isSpellInFamily(rotation.spellID, 1822) then
        local finisher = (cp >= 2 and tryBuildCatAbility(22568, "Damage"))
            or tryBuildCatAbility(1082, "Damage")
        if finisher then
            rotation.alphaRule = { kind = "health", unit = "target", mode = "above", threshold = 20 }
            finisher.alphaRule = { kind = "health", unit = "target", mode = "below", threshold = 20 }
            appendFlatSuggestion(rotation, finisher)
        end
    end
    return rotation
end

-- Parallel curve-driven player-HP defensives (Frenzied Regeneration <= 50%, Barkskin <= 40%)
local function collectDruidCurveDefensives(env)
    if not env.inCombat or env.myHP ~= nil then return nil end
    if not (addon.SupportsVitalCurves and addon.SupportsVitalCurves()) then return nil end
    local list = {}
    if env.form == "BEAR" then
        local fr = trySuggestSelfSpell(22842, "Defensive") -- Frenzied Regeneration
        if fr then
            fr.alphaRule = { kind = "health", unit = "player", mode = "below", threshold = 50 }
            list[#list + 1] = fr
        end
    end
    if not env.barkskinActive then
        local bs = trySuggestSelfSpell(22812, "Defensive") -- Barkskin
        if bs then
            bs.alphaRule = { kind = "health", unit = "player", mode = "below", threshold = 40 }
            list[#list + 1] = bs
        end
    end
    return #list > 0 and list or nil
end

function Druid:GetSuggestion()
    if addon.db and addon.db.druidEnabled == false then return nil end
    local _, playerClass = UnitClass("player")
    if playerClass ~= "DRUID" then return nil end
    pcall(addon.HookActionButtonPress)
    if type(IsMounted) == "function" and IsMounted() then return nil end
    if addon.CastingOrChanneling(nil, "player") then return nil end

    self.PendingSuggestion = nil
    self.TickFlashUsed = nil

    local specKey = self:DetectSpec()
    local env = self:BuildEnv(specKey)
    -- Cross-tree / cross-form hybrid support: if a Balance/Resto hybrid shifts into
    -- Bear or Cat form, run the Feral rotation; if a Feral/Resto hybrid shifts into
    -- Moonkin form, run the Balance rotation.
    local runSpec = specKey
    if (env.form == "BEAR" or env.form == "CAT") and specKey ~= "FER" then
        runSpec = "FER"
    elseif env.form == "MOONKIN" and specKey ~= "BAL" then
        runSpec = "BAL"
    end
    addon:RunDeclaredRotation(self, runSpec, env)

    local extra = nextExtraSuggestion(env)
    local rotation = applyCatExecuteCurves(self.PendingSuggestion, env)
    local curveDefs = collectDruidCurveDefensives(env)

    local result = nil
    if extra then
        if rotation and env.emergencyHealing then
            result = appendFlatSuggestion(rotation, extra)
        else
            result = appendFlatSuggestion(extra, rotation)
        end
    elseif rotation then
        result = rotation
    elseif addon.SuggestRacial and addon:SuggestRacial(self, env) then
        result = self.PendingSuggestion
    end

    if curveDefs then
        for _, def in ipairs(curveDefs) do
            result = appendFlatSuggestion(result, def)
        end
    end
    return result
end

-- ---------------------------------------------------------------------------
-- /cfa status & /cfa debug
-- ---------------------------------------------------------------------------
function Druid:GetStatus()
    local specKey, source = self:DetectSpec()
    local form = Druid.ActiveForm()
    local title = self.RotationSpecs[specKey] and self.RotationSpecs[specKey].title or specKey
    return string.format("Druid — %s (%s) [forma: %s]", tostring(title), tostring(source), tostring(form))
end

function Druid:DebugRotation()
    local specKey, source = self:DetectSpec()
    local env = self:BuildEnv(specKey)
    print(string.format(
        "|cff44ddff[CFA dbg]|r Druid spec=%s (%s) | forma=%s | inimigo=%s | combate=%s | mana=%s | energia=%s | raiva=%s | cp=%s | enemies=%s aoe=%s | lostAggro=%s | castInt=%s",
        tostring(specKey), tostring(source), tostring(env.form), tostring(env.hasActiveEnemy),
        tostring(env.inCombat), tostring(env.manaPct), tostring(env.energy),
        tostring(env.rage), tostring(env.combo), tostring(env.enemyCount), tostring(env.isAoE),
        tostring(env.lostAggro), tostring(env.targetInterruptible)))
    local nodes = self:GetEffectiveNodes(specKey) or {}
    for _, node in ipairs(nodes) do
        local condOK = node.enabled ~= false and addon.NodeConditionPass(self, env, node, true)
        local knownID = addon.Compat and addon.Compat.HighestKnownSpellID(node.spellID)
        print(string.format("|cff44ddff[CFA dbg]|r %-22s cond=%-5s known=%s",
            tostring(node.id), tostring(condOK), tostring(knownID ~= nil)))
    end
end

-- ---------------------------------------------------------------------------
-- Attach shared rotation editor (3 specs: Balance, Feral, Restoration + Extra)
-- ---------------------------------------------------------------------------
if addon.RotationEditor and addon.RotationEditor.Attach then
    local EXTRAS = {
        { key = "mark",    labelKey = "druid_extra_mark",    fallback = "Mark of the Wild" },
        { key = "thorns",  labelKey = "druid_extra_thorns",  fallback = "Thorns" },
        { key = "aquatic",   labelKey = "druid_extra_aquatic",   fallback = "Aquatic Form (swimming)" },
        { key = "travel",    labelKey = "druid_extra_travel",    fallback = "Travel Form (running 4s outdoors)" },
        { key = "ally_help", labelKey = "druid_extra_ally_help", fallback = "Help selected friendly player (buffs, dispel, res)" },
    }
    local function renderExtraTab(scrollChild, mod, rows)
        local y = -4
        for _, entry in ipairs(EXTRAS) do
            local extraKey, labelKey, fallback = entry.key, entry.labelKey, entry.fallback
            local row = CreateFrame("Frame", nil, scrollChild)
            row:SetHeight(30)
            row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, y)

            local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            check:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
            check:SetChecked(mod:IsExtraSuggestionEnabled(extraKey))
            local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            label:SetPoint("LEFT", check, "RIGHT", 4, 0)
            label:SetText((L and L[labelKey]) or fallback)
            check:SetScript("OnClick", function(self)
                mod:SetExtraSuggestionEnabled(extraKey, self:GetChecked() and true or false)
            end)
            rows[#rows + 1] = row
            y = y - 34
        end
        scrollChild:SetHeight(math.max(-y, 1))
    end

    addon.RotationEditor.Attach(Druid, {
        title = (L and L["druid_tab"]) or "Druid",
        storageKey = "druidRotation",
        specOrder = { "BAL", "FER", "REST" },
        extraTabs = {
            {
                key = "EXTRA",
                label = (L and L["rotation_editor_extra"]) or "Extra",
                render = renderExtraTab,
                hint = (L and L["druid_extra_hint"]) or "",
            },
        },
    })
end

addon:RegisterModule("DRUID", Druid)
