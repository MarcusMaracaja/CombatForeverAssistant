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
local SELF_HEAL_THRESHOLD = 65        -- Heal self OOC when HP <= 65%; return to previous form once HP > 65%
local ALLY_HEAL_SELF_MIN_HP = 65      -- Only heal a friendly player when Druid's own HP > 65%
local ALLY_HEAL_TARGET_MAX_HP = 80    -- Friendly player considered injured at HP <= 80%
local FORM_RESTORE_WINDOW = 20        -- Seconds to keep suggesting returning to previous form on land
local SHAPESHIFT_MEMORY_GRACE = 15    -- Seconds to remember Cat/Bear/Moonkin after dropping to Humanoid to heal/buff
local lastLandForm = nil
local lastShapeshiftForm = nil        -- Last active CAT / BEAR / MOONKIN form (preserved across unshift-to-heal!)
local leftShapeshiftAt = 0            -- Timestamp when player dropped from Cat/Bear/Moonkin into Humanoid
local pendingRestoreForm = nil
local pendingRestoreReason = nil      -- "water" | "buff" | "heal" | "ally"
local pendingRestoreUntil = 0
local wasInAquaticForm = false
local runningSince = nil

local BUFF_RESTORE_SPELLS = {
    [1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true, [9884] = true, [9885] = true, [26990] = true, -- Mark of the Wild
    [21849] = true, [21850] = true, [26991] = true, -- Gift of the Wild
    [467] = true, [782] = true, [1075] = true, [8914] = true, [9756] = true, [9910] = true, [26992] = true, -- Thorns
    [16864] = true, -- Omen of Clarity (if active spell on bar)
    [2893] = true, [8946] = true, [2782] = true, [29166] = true, -- Abolish/Cure Poison, Remove Curse, Innervate
    [20484] = true, [20739] = true, [20742] = true, [20747] = true, [20748] = true, [26994] = true, -- Rebirth
    [50769] = true, [50768] = true, [50767] = true, [50766] = true, [50765] = true, [50764] = true, [50763] = true, -- Revive
}

local HEAL_RESTORE_SPELLS = {
    [774] = true, [1058] = true, [1430] = true, [2090] = true, [2091] = true, [3627] = true,
    [8910] = true, [9839] = true, [9840] = true, [9841] = true, [25299] = true, [26981] = true, -- Rejuvenation
    [8936] = true, [8938] = true, [8939] = true, [8940] = true, [8941] = true, [9750] = true,
    [9856] = true, [9857] = true, [9858] = true, [26980] = true, -- Regrowth
    [5185] = true, [5186] = true, [5187] = true, [5188] = true, [5189] = true, [6778] = true,
    [8903] = true, [9758] = true, [9888] = true, [9889] = true, [25297] = true, [26978] = true, [26979] = true, -- Healing Touch
    [18562] = true, -- Swiftmend
}

local HEAL_BASE_IDS = { 774, 8936, 5185, 18562 }
local BUFF_BASE_IDS = { 1126, 21849, 467, 2893, 8946, 2782, 29166, 20484, 50769 }
local restoreNamesCache = nil

-- Classifies a cast spellID as "heal", "buff", or nil using BOTH exact rank IDs
-- and localized base spell names (handles any custom WoW Forever rank spellIDs!).
local function classifyRestoreSpell(sid)
    if not sid then return nil end
    if HEAL_RESTORE_SPELLS[sid] then return "heal" end
    if BUFF_RESTORE_SPELLS[sid] then return "buff" end
    local castName = addon.SpellName and addon.SpellName(sid)
    if type(castName) ~= "string" or castName == "" then return nil end
    local low = castName:lower()
    if not restoreNamesCache then
        restoreNamesCache = {}
        for _, bid in ipairs(HEAL_BASE_IDS) do
            local nm = addon.SpellName and addon.SpellName(bid)
            if type(nm) == "string" and nm ~= "" then restoreNamesCache[nm:lower()] = "heal" end
        end
        for _, bid in ipairs(BUFF_BASE_IDS) do
            local nm = addon.SpellName and addon.SpellName(bid)
            if type(nm) == "string" and nm ~= "" then restoreNamesCache[nm:lower()] = "buff" end
        end
    end
    return restoreNamesCache[low]
end

local function resolveRecentShapeshiftForm(nowT)
    if pendingRestoreForm == "BEAR" or pendingRestoreForm == "CAT" or pendingRestoreForm == "MOONKIN" then
        return pendingRestoreForm
    end
    if lastLandForm == "BEAR" or lastLandForm == "CAT" or lastLandForm == "MOONKIN" then
        return lastLandForm
    end
    if (lastShapeshiftForm == "BEAR" or lastShapeshiftForm == "CAT" or lastShapeshiftForm == "MOONKIN")
        and (leftShapeshiftAt == 0 or (nowT - leftShapeshiftAt) <= SHAPESHIFT_MEMORY_GRACE) then
        return lastShapeshiftForm
    end
    return nil
end

local function armFormRestoreFromCast(sid, nowT)
    local kind = classifyRestoreSpell(sid)
    if not kind then return end
    local isFriendlyOther = addon.TargetIsFriendlyOther and addon.TargetIsFriendlyOther()
    local isFriendlyPlayer = addon.TargetIsFriendlyOtherPlayer and addon.TargetIsFriendlyOtherPlayer()
    local onFriendlyNPC = isFriendlyOther and not isFriendlyPlayer
    if onFriendlyNPC then return end
    local prevForm = resolveRecentShapeshiftForm(nowT)
    if prevForm == "BEAR" or prevForm == "CAT" or prevForm == "MOONKIN" then
        pendingRestoreForm = prevForm
        pendingRestoreUntil = nowT + FORM_RESTORE_WINDOW
        if kind == "heal" then
            pendingRestoreReason = isFriendlyPlayer and "ally" or "heal"
        elseif pendingRestoreReason ~= "heal" then
            pendingRestoreReason = "buff"
        end
    end
end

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
tracker:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
tracker:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(tracker.RegisterEvent, tracker, "TRAIT_CONFIG_UPDATED")

tracker:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_TARGET_CHANGED" then
        Druid.OnTargetChanged()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        Druid.ClearAllBeliefs()
        pendingRestoreForm = nil
        pendingRestoreReason = nil
        wasInAquaticForm = false
        pendingRestoreUntil = 0
        leftShapeshiftAt = 0
        runningSince = nil
        addon:InvalidateSpecTalentCache("DRUID")
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "TRAIT_CONFIG_UPDATED" then
        addon:InvalidateSpecTalentCache("DRUID")
    elseif event == "UNIT_SPELLCAST_START" then
        local unit, _, spellID = ...
        local u = addon.SafeString and addon.SafeString(unit, nil) or nil
        if u == nil or u == "player" then
            local sid = addon.SafeNumber(spellID, nil)
            local nowT = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
            armFormRestoreFromCast(sid, nowT)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        local u = addon.SafeString and addon.SafeString(unit, nil) or nil
        if u == nil or u == "player" then
            local sid = addon.SafeNumber(spellID, nil)
            local nowT = (type(GetTime) == "function" and addon.SafeNumber(GetTime(), 0)) or 0
            if sid == 1066 then
                wasInAquaticForm = true
                pendingRestoreUntil = 0
                if pendingRestoreForm == nil then
                    local prev = resolveRecentShapeshiftForm(nowT)
                    if prev then
                        pendingRestoreForm = prev
                    elseif lastLandForm == "HUMANOID" then
                        pendingRestoreForm = "HUMANOID"
                    else
                        local cur = Druid.ActiveForm and Druid.ActiveForm()
                        if cur == "BEAR" or cur == "CAT" or cur == "MOONKIN" then
                            pendingRestoreForm = cur
                            lastLandForm = cur
                            lastShapeshiftForm = cur
                        end
                    end
                    pendingRestoreReason = "water"
                end
            elseif sid == 5487 or sid == 9634 then
                rememberFeralPreference("BEAR")
                lastLandForm = "BEAR"
                lastShapeshiftForm = "BEAR"
                leftShapeshiftAt = 0
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreReason = nil
                pendingRestoreUntil = 0
            elseif sid == 768 then
                rememberFeralPreference("CAT")
                lastLandForm = "CAT"
                lastShapeshiftForm = "CAT"
                leftShapeshiftAt = 0
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreReason = nil
                pendingRestoreUntil = 0
            elseif sid == 24858 or sid == 24907 then
                lastLandForm = "MOONKIN"
                lastShapeshiftForm = "MOONKIN"
                leftShapeshiftAt = 0
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreReason = nil
                pendingRestoreUntil = 0
            elseif sid == 783 then
                runningSince = nil
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreReason = nil
                pendingRestoreUntil = 0
            elseif sid then
                armFormRestoreFromCast(sid, nowT)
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

local function isBossTarget()
    if not UnitExists("target") then return false end
    -- Enemy players (PvP) are never bosses: apply Rip at 3 CP first, renew at 5 CP!
    if type(UnitIsPlayer) == "function" then
        local okP, isP = pcall(UnitIsPlayer, "target")
        if okP and addon.SafeBoolean(isP, false) == true then return false end
    end
    local cls = nil
    if type(UnitClassification) == "function" then
        local okC, c = pcall(UnitClassification, "target")
        if okC then cls = addon.SafeString(c, nil) end
    end
    if cls == "worldboss" then return true end
    local tLvl = readNum(UnitLevel, "target")
    if tLvl ~= nil and tLvl < 0 then return true end -- Skull (??) boss
    if cls == "elite" or cls == "rareelite" then
        local pLvl = readNum(UnitLevel, "player")
        local inInst = false
        if type(IsInInstance) == "function" then
            local okI, isIn, instType = pcall(IsInInstance)
            if okI and addon.SafeBoolean(isIn, false) == true
                and (instType == "party" or instType == "raid") then
                inInst = true
            end
        end
        if inInst and tLvl and pLvl and tLvl >= (pLvl + 2) then
            return true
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
        if combo > 0 then Druid.lastObservedCombo = combo end
    end

    local inMelee = resolveDruidMeleeRange(hasEnemy, isBear, isCat)
    local targetCast = hasEnemy and addon.IsTargetInterruptibleCasting("target") or false
    local lostAggro = hasEnemy and (addon.PlayerLostAggro and addon.PlayerLostAggro("target") or false) or false
    local canAttackBehind = hasEnemy and isCat and (addon.CanUseBehindAttack and addon.CanUseBehindAttack("target") or false) or false

    local ffActive = hasEnemy and (isCaster or isCat or isBear)
        and Druid.IsTargetDebuffActive(770, "faerie_fire", false) or false
    local ripActive = hasEnemy and isCat and Druid.IsTargetDebuffActive(1079, "rip", true, combo) or false
    local targetIsBoss = hasEnemy and isBossTarget() or false
    local ripAlreadyApplied = Druid.targetHasBeenRipped == true
    -- Rip CP rule:
    --   * Boss fights: always 5 CP
    --   * Non-boss mobs (fast-dying fights) and PvP players: open bleed at 3 CP, renew ONLY at 5 CP!
    local ripRequiredCP = (targetIsBoss or ripAlreadyApplied) and 5 or 3
    local ripDisabled = self.GetRotationDisabled and self:GetRotationDisabled("FER")
    local canUseRip = (addon.Compat and addon.Compat.SpellKnown and addon.Compat.SpellKnown(1079) == true)
        and not (ripDisabled and ripDisabled["rip"]) or false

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
        targetIsBoss = targetIsBoss,
        targetHasBeenRipped = ripAlreadyApplied,
        ripRequiredCP = ripRequiredCP,
        canUseRip = canUseRip,
        hasActiveEnemy = hasEnemy,
        inCombat = inCombat("player"),
        isMoving = playerIsMoving(),
        isOutdoors = playerIsOutdoors(),
        isStealthed = playerIsStealthed(),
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
        targetDebuffRip = ripActive,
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

local function trySuggestSelfSpell(spellID, color, evenIfNotUsable)
    local knownID = (addon.Compat and addon.Compat.HighestKnownSpellID
        and addon.Compat.HighestKnownSpellID(spellID)) or spellID
    if not knownID then return nil end
    local name = addon.SpellName and addon.SpellName(knownID)
    if not name or addon:IsPressSuppressed(name) then return nil end
    if addon.CheckCastable({
            SpellID = knownID, SpellName = name, EnemyTargetNeeded = false,
            Unit = "player", NoRangeCheck = true,
            EvenIfNotUsable = evenIfNotUsable and true or nil,
        }) then
        return { spellID = knownID, color = color or "Utility" }
    end
    return nil
end

local function trySuggestAllySpell(spellID, unit, color, maxYards, evenIfNotUsable)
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
            EvenIfNotUsable = evenIfNotUsable and true or nil,
        }) then
        return { spellID = knownID, color = color or "Utility" }
    end
    return nil
end

local function allyHasBuffOrBelief(spellID, key, familyName)
    if addon.InspectBuff then
        local present, readable = addon.InspectBuff("target", spellID, familyName)
        if present then return true end
        if readable then
            local b = Druid.allyBuffBeliefs and Druid.allyBuffBeliefs[key]
            local now = addon.SafeNumber(GetTime(), 0) or 0
            if type(b) == "table" and b.castAt and (now - b.castAt) < 0.7 then
                return true
            end
            return false
        end
    end
    if Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive(key) then
        return true
    end
    return addon.HasBuff and addon.HasBuff("target", spellID) or false
end

local function unitHasAbolishPoison(unit)
    if unit == "target" then
        return allyHasBuffOrBelief(2893, "abolish_poison")
            or (addon.HasBuff and addon.HasBuff("target", 3137)) or false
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
--   * NEVER triggers while stealthed (Prowl / Shadowmeld)
--   * NEVER drops Bear Form while tanking in combat
--   * Works BOTH in combat AND out of combat
--   * Heals injured allies ONLY when Druid's own HP is healthy (> 65%) via dual C_CurveUtil curves!
--   Returns: (suggestion, isCurveOnlyHeal, curveHealCutoff)
local function allySupportSuggestion(env)
    if not Druid:IsExtraSuggestionEnabled("ally_help") then return nil, false, nil end
    if env.isStealthed then return nil, false, nil end
    if env.inCombat and env.form == "BEAR" then return nil, false, nil end
    if not (addon.TargetIsFriendlyOtherPlayer and addon.TargetIsFriendlyOtherPlayer()) then
        return nil, false, nil
    end

    local isDead = addon.Healer and addon.Healer.IsUnitDead and addon.Healer.IsUnitDead("target") or false
    if isDead then
        if env.inCombat then
            local s = trySuggestAllySpell(20484, "target", "Defensive", 30, true) -- Rebirth (Battle Res)
            if s then return s, false, nil end
        elseif not env.isMoving then
            local s = trySuggestAllySpell(50769, "target", "Utility", 30, true) -- Revive (out-of-combat Res)
            if s then return s, false, nil end
        end
        return nil, false, nil
    end

    -- 2) Remove Poison (Abolish Poison preferred, Cure Poison fallback) & Remove Curse
    if addon.Healer and type(addon.Healer.ScanUnitDispellable) == "function" then
        local disp = addon.Healer.ScanUnitDispellable("target")
        if disp.poison and not unitHasAbolishPoison("target") then
            local s = trySuggestAllySpell(2893, "target", "Defensive", 30, true) -- Abolish Poison
            if s then return s, false, nil end
            if not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("cure_poison")) then
                local s2 = trySuggestAllySpell(8946, "target", "Defensive", 30, true) -- Cure Poison
                if s2 then return s2, false, nil end
            end
        end
        if disp.curse and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("remove_curse")) then
            local s = trySuggestAllySpell(2782, "target", "Defensive", 30, true) -- Remove Curse
            if s then return s, false, nil end
        end
    end

    -- 3) Save injured friendly player (in combat OR out of combat), ONLY when our own HP > 65%!
    local allyHP = healthPct("target")
    local myHP = env.myHP
    local curveHeal = nil
    local curveHealCutoff = ALLY_HEAL_TARGET_MAX_HP

    if allyHP ~= nil then
        if allyHP <= ALLY_HEAL_TARGET_MAX_HP and (myHP == nil or myHP > ALLY_HEAL_SELF_MIN_HP) then
            local hasRejuv = allyHasBuffOrBelief(774, "rejuvenation", "Rejuvenation")
            local hasRegrowth = allyHasBuffOrBelief(8936, "regrowth", "Regrowth")
            local hasHoT = hasRejuv or hasRegrowth
            local healSug = nil
            if allyHP <= 45 then
                if env.inCombat and not env.naturesSwiftnessActive then
                    healSug = trySuggestSelfSpell(17116, "Defensive", true)
                end
                if not healSug and hasHoT then
                    healSug = trySuggestAllySpell(18562, "target", "Defensive", 40, true) -- Swiftmend
                end
                if not healSug and not env.isMoving then
                    healSug = trySuggestAllySpell(8936, "target", "Defensive", 40, true) -- Regrowth
                        or trySuggestAllySpell(5185, "target", "Defensive", 40, true)    -- Healing Touch
                end
            elseif allyHP <= 65 and not env.isMoving then
                healSug = (not hasRegrowth and trySuggestAllySpell(8936, "target", "Defensive", 40, true))
                    or trySuggestAllySpell(5185, "target", "Defensive", 40, true)
            end
            if not healSug and not hasRejuv then
                healSug = trySuggestAllySpell(774, "target", "Defensive", 40, true) -- Rejuvenation
            end
            if not healSug and not env.isMoving then
                healSug = trySuggestAllySpell(5185, "target", "Defensive", 40, true)
            end
            if healSug then
                if myHP == nil and addon.SupportsVitalCurves and addon.SupportsVitalCurves() then
                    healSug.alphaRule = { kind = "health", unit = "player", mode = "above", threshold = ALLY_HEAL_SELF_MIN_HP }
                end
                return healSug, false, nil
            end
        end
    elseif addon.SupportsVitalCurves and addon.SupportsVitalCurves() then
        -- Official Blizzard 12.0 dual-curve gate:
        -- Glows ONLY when BOTH (player HP > 65%) AND (target HP <= cutoff%)!
        local hasRejuv = allyHasBuffOrBelief(774, "rejuvenation", "Rejuvenation")
        local hasRegrowth = allyHasBuffOrBelief(8936, "regrowth", "Regrowth")
        local hasHoT = hasRejuv or hasRegrowth

        if not hasRejuv then
            curveHeal = trySuggestAllySpell(774, "target", "Defensive", 40, true) -- Rejuvenation
            curveHealCutoff = ALLY_HEAL_TARGET_MAX_HP
        end
        if not curveHeal and not env.isMoving then
            if not hasRegrowth then
                curveHeal = trySuggestAllySpell(8936, "target", "Defensive", 40, true) -- Regrowth
            end
            if not curveHeal then
                curveHeal = trySuggestAllySpell(5185, "target", "Defensive", 40, true) -- Healing Touch
            end
            curveHealCutoff = 75
        end
        if curveHeal then
            curveHeal.alphaRules = {
                { kind = "health", unit = "player", mode = "above", threshold = ALLY_HEAL_SELF_MIN_HP },
                { kind = "health", unit = "target", mode = "below", threshold = curveHealCutoff },
            }
            if env.inCombat and hasHoT then
                local sm = trySuggestAllySpell(18562, "target", "Defensive", 40, true) -- Swiftmend
                if sm then
                    sm.alphaRules = {
                        { kind = "health", unit = "player", mode = "above", threshold = ALLY_HEAL_SELF_MIN_HP },
                        { kind = "health", unit = "target", mode = "below", threshold = 50 },
                    }
                    curveHeal = appendFlatSuggestion(sm, curveHeal)
                end
            end
        end
    end

    -- 4) Innervate low-mana caster/healer ally in combat
    if env.inCombat and addon.TargetUsesMana and addon.TargetUsesMana()
        and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("innervate"))
        and not (addon.HasBuff and addon.HasBuff("target", 29166)) then
        local allyMana = powerPct("target", 0)
        if allyMana ~= nil and allyMana <= 25 then
            local iv = trySuggestAllySpell(29166, "target", "Utility", 30, true)
            if iv then return iv, false, nil end
        end
    end

    -- 5) Missing buffs on friendly player (Mark of the Wild & Thorns)
    -- Only suggest when target auras are readable (never spam if auras are secret),
    -- and avoid dropping Cat during combat for non-urgent stat buffs.
    local allyBuff = nil
    if not (env.inCombat and env.form == "CAT") then
        if Druid:IsExtraSuggestionEnabled("mark")
            and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("mark"))
            and addon.InspectBuff then
            local hasMark, readable = addon.InspectBuff("target", 1126, "MarkOfTheWild")
            if readable and not hasMark then
                allyBuff = trySuggestAllySpell(1126, "target", "Utility", 30, true)
            end
        end
        if not allyBuff and Druid:IsExtraSuggestionEnabled("thorns")
            and not (Druid.IsAllyBuffBeliefActive and Druid.IsAllyBuffBeliefActive("thorns"))
            and addon.InspectBuff then
            local hasThorns, readable = addon.InspectBuff("target", 467, "Thorns")
            if readable and not hasThorns then
                allyBuff = trySuggestAllySpell(467, "target", "Utility", 30, true)
            end
        end
    end

    if curveHeal and allyBuff then
        allyBuff.alphaRule = { kind = "health", unit = "target", mode = "above", threshold = curveHealCutoff }
        return appendFlatSuggestion(curveHeal, allyBuff), false, curveHealCutoff
    elseif allyBuff then
        return allyBuff, false, nil
    elseif curveHeal then
        return curveHeal, true, curveHealCutoff
    end

    return nil, false, nil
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
        local s = trySuggestSelfSpell(2893, "Defensive", true)
        if s then return s end
        local s2 = trySuggestSelfSpell(8946, "Defensive", true)
        if s2 then return s2 end
    end
    if disp.curse then
        local s = trySuggestSelfSpell(2782, "Defensive", true)
        if s then return s end
    end
    return nil
end

-- Out-of-combat self-healing (<= 65% HP):
--   * Never fires in combat (Bear tanks ONLY use Frenzied Regeneration in combat!)
--   * Never breaks stealth (Prowl / Shadowmeld)
--   * Never fires while targeting a friendly NPC/ally (pressing a heal would cast on target!)
--   Returns: (suggestion, isCurveGated)
local function selfHealSuggestion(env)
    if env.inCombat then return nil, false end
    if env.isStealthed then return nil, false end
    if addon.TargetIsFriendlyOther and addon.TargetIsFriendlyOther() then return nil, false end

    local readableHP = env.myHP
    local needCurve = false
    if readableHP ~= nil then
        if readableHP > SELF_HEAL_THRESHOLD then return nil, false end
    else
        if not (addon.SupportsVitalCurves and addon.SupportsVitalCurves()) then return nil, false end
        needCurve = true
    end

    local hasRejuv = Druid.IsPlayerBuffActive(774, "rejuvenation", "Rejuvenation")
    local hasRegrowth = Druid.IsPlayerBuffActive(8936, "regrowth", "Regrowth")
    local sug = nil

    if not hasRejuv then
        sug = trySuggestSelfSpell(774, "Defensive", true) -- Rejuvenation (instant, works moving)
    end
    if not sug and not env.isMoving then
        if not hasRegrowth then
            sug = trySuggestSelfSpell(8936, "Defensive", true) -- Regrowth
        end
        if not sug then
            sug = trySuggestSelfSpell(5185, "Defensive", true) -- Healing Touch
        end
    end

    if sug and needCurve then
        sug.alphaRule = { kind = "health", unit = "player", mode = "below", threshold = SELF_HEAL_THRESHOLD }
    end
    return sug, needCurve
end

local function isSpellOnVisibleBar(spellID)
    if not spellID then return false end
    if addon.Visuals and type(addon.Visuals.FindButtons) == "function" then
        local btns = addon.Visuals.FindButtons(spellID)
        if type(btns) == "table" and #btns > 0 then return true end
    end
    return false
end

local function isSpellOnAnyBar(spellID)
    if not spellID then return false end
    if isSpellOnVisibleBar(spellID) then return true end
    if type(addon.FindActionSlot) == "function" and addon:FindActionSlot(spellID) ~= nil then
        return true
    end
    return false
end

local function needsAnyExtraBuff()
    local friendlyOther = addon.TargetIsFriendlyOther and addon.TargetIsFriendlyOther()
    -- 1) Primary self-buffs first: Mark of the Wild (1126) & Thorns (467).
    -- Never recommend targetable self-buffs while targeting a friendly NPC or another ally
    -- (pressing the spell would cast it on them instead of the player and loop).
    if not friendlyOther then
        if Druid:IsExtraSuggestionEnabled("mark")
            and not Druid.IsPlayerBuffActive(1126, "mark_of_the_wild", "MarkOfTheWild") then
            local s = trySuggestSelfSpell(1126, "Utility", true)
            if s and isSpellOnAnyBar(s.spellID) then return s end
        end
        if Druid:IsExtraSuggestionEnabled("thorns")
            and not Druid.IsPlayerBuffActive(467, "thorns", "Thorns") then
            local s = trySuggestSelfSpell(467, "Utility", true)
            if s and isSpellOnAnyBar(s.spellID) then return s end
        end
    end
    -- 2) Omen of Clarity (16864): on WoW Forever it may be a passive talent (no cast/aura),
    -- so ONLY suggest it when it is genuinely active (not passive) AND placed on a visible bar!
    if addon.Compat and addon.Compat.SpellKnown and addon.Compat.SpellKnown(16864) == true
        and not (addon.IsPassiveSpell and addon.IsPassiveSpell(16864))
        and isSpellOnVisibleBar(16864)
        and not Druid.IsPlayerBuffActive(16864, "omen_of_clarity") then
        local s = trySuggestSelfSpell(16864, "Utility", true)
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

    -- Always keep lastLandForm & lastShapeshiftForm fresh BEFORE any early returns.
    -- When dropping from Cat/Bear/Moonkin to Humanoid (e.g. unshifting to heal or buff),
    -- preserve lastShapeshiftForm for SHAPESHIFT_MEMORY_GRACE seconds so casting a
    -- heal/buff ALWAYS knows which form to return to!
    if form == "BEAR" or form == "CAT" or form == "MOONKIN" then
        lastLandForm = form
        lastShapeshiftForm = form
        leftShapeshiftAt = 0
        if pendingRestoreForm == form then
            wasInAquaticForm = false
            pendingRestoreForm = nil
            pendingRestoreReason = nil
            pendingRestoreUntil = 0
        end
    elseif form == "HUMANOID" and not wasInAquaticForm and pendingRestoreForm == nil and not swimming then
        if lastShapeshiftForm ~= nil and leftShapeshiftAt == 0 then
            leftShapeshiftAt = now
        end
        if lastShapeshiftForm == nil or (now - leftShapeshiftAt) > SHAPESHIFT_MEMORY_GRACE then
            lastLandForm = "HUMANOID"
        end
    end

    if form == "AQUATIC" then
        wasInAquaticForm = true
        pendingRestoreUntil = 0
        if pendingRestoreForm == nil then
            if lastLandForm and lastLandForm ~= "TRAVEL" then
                pendingRestoreForm = lastLandForm
                pendingRestoreReason = "water"
            elseif env.spec == "FER" and favForm then
                pendingRestoreForm = favForm
                pendingRestoreReason = "water"
            end
        end
    end

    -- A) IN WATER (swimming):
    if swimming then
        runningSince = nil
        pendingRestoreUntil = 0 -- Reset timer so brief surface jumps never expire water restore!
        -- Rule 5: Inside water + enemy target selected at melee range -> immediately shift into Cat/Bear!
        if env.spec == "FER" and env.hasActiveEnemy and env.inMeleeRange == true then
            if form ~= "CAT" and form ~= "BEAR" then
                return trySuggestSelfSpell(favSpellID, "Utility", true)
            end
            return nil
        end
        -- Otherwise, out of combat in water (and NEVER while stealthed in Cat!) -> Aquatic Form (1066)
        if Druid:IsExtraSuggestionEnabled("aquatic") and not env.inCombat and not env.isStealthed and form ~= "AQUATIC" then
            local sug = trySuggestSelfSpell(1066)
            if sug then
                if pendingRestoreForm == nil then
                    pendingRestoreForm = (lastLandForm and lastLandForm ~= "TRAVEL") and lastLandForm or form
                    pendingRestoreReason = "water"
                end
                return sug
            end
        end
        return nil
    end

    -- B) CURRENTLY IN TRAVEL FORM (on land):
    -- Rule 4: Do NOT leave Travel Form just because you entered combat;
    -- ONLY switch to favorite Feral form (Bear/Cat) when in combat + melee + enemy target!
    -- While stopped out of combat in Travel Form, still allow self-heal and missing self-buffs.
    if form == "TRAVEL" then
        runningSince = nil
        if env.spec == "FER" and env.inCombat and env.hasActiveEnemy and env.inMeleeRange == true then
            return trySuggestSelfSpell(favSpellID, "Utility", true)
        end
        local allyHelp = allySupportSuggestion(env)
        if allyHelp then return allyHelp end
        if env.inCombat or env.isMoving then
            return nil
        end
    end

    -- C) RUNNING OUTDOORS >= 4s -> TRAVEL FORM (783):
    -- Do not hijack an active water/buff/heal form restore!
    local inMeleeFight = env.inCombat and env.hasActiveEnemy and env.inMeleeRange == true
    local restoringForm = wasInAquaticForm or (pendingRestoreForm ~= nil and pendingRestoreUntil > 0 and now < pendingRestoreUntil)
    if form ~= "TRAVEL" and not restoringForm
        and Druid:IsExtraSuggestionEnabled("travel") and env.isOutdoors and env.isMoving
        and not inMeleeFight and not env.isStealthed then
        if not runningSince then runningSince = now end
        if (now - runningSince) >= TRAVEL_RUN_DELAY then
            local sug = trySuggestSelfSpell(783)
            if sug then return sug end
        end
    else
        runningSince = nil
    end

    -- C2) TARGETED FRIENDLY PLAYER SUPPORT (Revive/Rebirth, Remove Poison/Curse, Heal, Innervate, Mark/Thorns):
    -- Strictly ignores NPCs; never triggers while stealthed or while tanking in Bear Form in combat!
    local allyHelp, allyIsCurveOnly, allyHealCutoff = allySupportSuggestion(env)
    if allyHelp then
        if pendingRestoreForm ~= nil and pendingRestoreUntil > 0 then
            pendingRestoreUntil = now + FORM_RESTORE_WINDOW
        end
        -- If only the curve-gated ally heal is pending and we need to restore our previous form
        -- after healing an ally, offer restoring form once ally HP > cutoff AND our HP > 65%!
        if allyIsCurveOnly and pendingRestoreForm and form ~= pendingRestoreForm
            and pendingRestoreForm ~= "HUMANOID"
            and (not env.inCombat or inMeleeFight or pendingRestoreForm == "MOONKIN" or pendingRestoreReason == "ally") then
            local restoreSug = trySuggestSelfSpell(formRestoreSpellID(pendingRestoreForm), "Utility", true)
            if restoreSug then
                restoreSug.alphaRules = {
                    { kind = "health", unit = "player", mode = "above", threshold = SELF_HEAL_THRESHOLD },
                    { kind = "health", unit = "target", mode = "above", threshold = allyHealCutoff or ALLY_HEAL_TARGET_MAX_HP },
                }
                return appendFlatSuggestion(allyHelp, restoreSug)
            end
        end
        return allyHelp
    end

    -- C3) SELF-CLEANSE Poison / Curse (when safe and not targeting a friendly NPC):
    local selfDispel = selfDispelSuggestion(env)
    if selfDispel then
        return selfDispel
    end

    -- D) OUT-OF-COMBAT SELF-HEAL (<= 65% HP) & MISSING EXTRA BUFFS (Mark / Thorns / Omen):
    local selfHeal, selfHealIsCurve = selfHealSuggestion(env)
    if selfHeal and not selfHealIsCurve then
        -- Direct readable HP <= 65%: heal FIRST before buffing or shifting back!
        if pendingRestoreForm ~= nil and pendingRestoreUntil > 0 then
            pendingRestoreUntil = now + FORM_RESTORE_WINDOW
        end
        return selfHeal
    end

    local missingBuff = nil
    if not (env.inCombat and (form == "CAT" or form == "BEAR")) and not env.isStealthed then
        missingBuff = needsAnyExtraBuff()
    end

    -- E) RESTORE PREVIOUS FORM after leaving water OR after casting a buff/heal:
    local restoreSug = nil
    if wasInAquaticForm or (pendingRestoreForm ~= nil and pendingRestoreUntil > 0) then
        -- If leaving water while still in Aquatic and previous form was HUMANOID, cancel Aquatic
        if wasInAquaticForm and (not pendingRestoreForm or pendingRestoreForm == "HUMANOID") then
            if form == "AQUATIC" and not env.inCombat then
                local sug = trySuggestSelfSpell(1066)
                if sug then return sug end
            end
            wasInAquaticForm = false
            pendingRestoreForm = nil
            pendingRestoreReason = nil
            pendingRestoreUntil = 0
        elseif pendingRestoreForm and form == pendingRestoreForm then
            -- Already back in the previous form!
            wasInAquaticForm = false
            pendingRestoreForm = nil
            pendingRestoreReason = nil
            pendingRestoreUntil = 0
            lastLandForm = form
        else
            if pendingRestoreUntil == 0 then
                pendingRestoreUntil = now + FORM_RESTORE_WINDOW
            end
            if missingBuff then
                -- Finish all missing buffs BEFORE returning to previous form!
                pendingRestoreUntil = now + FORM_RESTORE_WINDOW
            elseif now < pendingRestoreUntil and pendingRestoreForm then
                if not env.inCombat or inMeleeFight or pendingRestoreForm == "MOONKIN" or pendingRestoreReason == "ally" then
                    restoreSug = trySuggestSelfSpell(formRestoreSpellID(pendingRestoreForm), "Utility", true)
                end
            else
                wasInAquaticForm = false
                pendingRestoreForm = nil
                pendingRestoreReason = nil
                pendingRestoreUntil = 0
            end
        end
    end

    -- Combine OOC curve-gated self-heal (<= 65% HP) with above-65% buff or form restore:
    --   * Player HP <= 65% -> heal glows; buff / previous form stays hidden
    --   * Player HP >  65% -> heal hides; buff glows (or previous form lights right up!)
    local aboveAction = missingBuff or restoreSug
    if selfHeal and selfHealIsCurve then
        if aboveAction then
            aboveAction.alphaRule = { kind = "health", unit = "player", mode = "above", threshold = SELF_HEAL_THRESHOLD }
            return appendFlatSuggestion(selfHeal, aboveAction)
        end
        return selfHeal
    end

    -- Even if moving prevents another cast right after casting Rejuvenation,
    -- wait until player HP > 65% before lighting up the post-heal form restore!
    if restoreSug and env.myHP == nil
        and (pendingRestoreReason == "heal" or Druid.IsPlayerBuffActive(774, "rejuvenation", "Rejuvenation"))
        and addon.SupportsVitalCurves and addon.SupportsVitalCurves() then
        restoreSug.alphaRule = { kind = "health", unit = "player", mode = "above", threshold = SELF_HEAL_THRESHOLD }
    end

    return aboveAction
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

    -- 1) When Rip was chosen (at 3 CP opener on mobs/PvP, or 5 CP on bosses/renew):
    --    Rip glows while target HP > ripCutoff; Ferocious Bite automatically takes over when target HP <= ripCutoff!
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
        -- When OOC self-heal (below 65%) is active alongside Cat Prowl, top up past 65% before stealthing!
        if rotation and not env.inCombat and not rotation.alphaRule and not rotation.alphaRules
            and isSpellInFamily(rotation.spellID, 5215)
            and extra.alphaRule and extra.alphaRule.unit == "player"
            and extra.alphaRule.mode == "below" and extra.alphaRule.threshold == SELF_HEAL_THRESHOLD then
            rotation.alphaRule = { kind = "health", unit = "player", mode = "above", threshold = SELF_HEAL_THRESHOLD }
        end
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
        "|cff44ddff[CFA dbg]|r Druid spec=%s (%s) | forma=%s | stealth=%s | swim=%s | move=%s | inimigo=%s | combate=%s | mana=%s | energia=%s | raiva=%s | cp=%s (ripCP=%s boss=%s ripped=%s) | enemies=%s aoe=%s | lostAggro=%s | castInt=%s",
        tostring(specKey), tostring(source), tostring(env.form), tostring(env.isStealthed),
        tostring(playerIsSwimming()), tostring(env.isMoving), tostring(env.hasActiveEnemy),
        tostring(env.inCombat), tostring(env.manaPct), tostring(env.energy),
        tostring(env.rage), tostring(env.combo), tostring(env.ripRequiredCP),
        tostring(env.targetIsBoss), tostring(env.targetHasBeenRipped),
        tostring(env.enemyCount), tostring(env.isAoE),
        tostring(env.lostAggro), tostring(env.targetInterruptible)))
    local markDbg = {}
    local markID = (addon.Compat and addon.Compat.HighestKnownSpellID and addon.Compat.HighestKnownSpellID(1126)) or 1126
    local markName = addon.SpellName and addon.SpellName(markID)
    local markOK = markName and addon.CheckCastable({
        SpellID = markID, SpellName = markName, EnemyTargetNeeded = false,
        Unit = "player", NoRangeCheck = true, EvenIfNotUsable = true, Debug = markDbg,
    }) or false
    local markUsable, markNoPower = nil, nil
    if addon.Compat and addon.Compat.UsableSpell and markName then
        markUsable, markNoPower = addon.Compat.UsableSpell(markName, markID)
    end
    local thornsID = (addon.Compat and addon.Compat.HighestKnownSpellID and addon.Compat.HighestKnownSpellID(467)) or 467
    local omenPassive = addon.IsPassiveSpell and addon.IsPassiveSpell(16864) or false
    local omenKnown = addon.Compat and addon.Compat.SpellKnown and addon.Compat.SpellKnown(16864) or false
    print(string.format(
        "|cff44ddff[CFA dbg]|r restore: lastLand=%s lastShift=%s pending=%s reason=%s wasAquatic=%s | allyPlayer=%s",
        tostring(lastLandForm), tostring(lastShapeshiftForm), tostring(pendingRestoreForm),
        tostring(pendingRestoreReason), tostring(wasInAquaticForm),
        tostring(addon.TargetIsFriendlyOtherPlayer and addon.TargetIsFriendlyOtherPlayer())))
    print(string.format(
        "|cff44ddff[CFA dbg]|r buffs: mark=%s(id=%s ok=%s u=%s np=%s bar=%s vis=%s r=%s) thorns=%s(id=%s bar=%s) omen=(known=%s passive=%s vis=%s)",
        tostring(Druid.IsPlayerBuffActive(1126, "mark_of_the_wild", "MarkOfTheWild")),
        tostring(markID), tostring(markOK), tostring(markUsable), tostring(markNoPower),
        tostring(isSpellOnAnyBar(markID)), tostring(isSpellOnVisibleBar(markID)), tostring(markDbg.reason or "OK"),
        tostring(Druid.IsPlayerBuffActive(467, "thorns", "Thorns")),
        tostring(thornsID), tostring(isSpellOnAnyBar(thornsID)),
        tostring(omenKnown), tostring(omenPassive), tostring(isSpellOnVisibleBar(16864))))
    local curSug = self:GetSuggestion()
    if curSug then
        local function fmtRule(s)
            if type(s.alphaRules) == "table" then
                local parts = {}
                for _, r in ipairs(s.alphaRules) do
                    parts[#parts + 1] = string.format("%s:%s:%s%s", tostring(r.unit), tostring(r.kind), tostring(r.mode), tostring(r.threshold))
                end
                return "[" .. table.concat(parts, "&") .. "]"
            elseif type(s.alphaRule) == "table" then
                local r = s.alphaRule
                return string.format("[%s:%s:%s%s]", tostring(r.unit), tostring(r.kind), tostring(r.mode), tostring(r.threshold))
            end
            return ""
        end
        local parts = { string.format("%s(%s)%s", tostring(addon.SpellName(curSug.spellID)), tostring(curSug.spellID), fmtRule(curSug)) }
        if type(curSug.additional) == "table" then
            for _, a in ipairs(curSug.additional) do
                parts[#parts + 1] = string.format("%s(%s)%s", tostring(addon.SpellName(a.spellID)), tostring(a.spellID), fmtRule(a))
            end
        end
        print("|cff44ddff[CFA dbg]|r GetSuggestion -> " .. table.concat(parts, " + "))
    else
        print("|cff44ddff[CFA dbg]|r GetSuggestion -> nil")
    end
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
