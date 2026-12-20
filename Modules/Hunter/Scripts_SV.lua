-- Combat Forever Assistant — Hunter module: Survival rotation (declared data).
-- Order: shared melee/dead-zone prefix, then the Forever SV chain:
--   Deterrence -> Scatter Shot -> Rapid Fire -> Viper/Scorpid (PvP) ->
--   Multi-Shot/Aimed -> Serpent -> Arcane -> Volley.
-- Chute de Moa (Strider Kick, 1317257): talento de Survival, nível 30.
-- Dano de arma corpo a corpo (100%), cooldown 8s, +30% velocidade 3s.
local _, addon = ...

local Hunter = addon.modules.HUNTER
Hunter.RotationModuleName = "CombatForeverAssistant"
Hunter.RotationSpecs = Hunter.RotationSpecs or {}

-- A ordem é intencional (agressividade máxima, sem pausas em PvP/BG e PvE):
--   * Melee: Deterrence (PvP) + Golpe do Raptor (fora do GCD) + Contra-ataque +
--     Mordida do Mangusto + Armadilhas usam passthrough = true (brilham juntos!);
--     Chute de Moa lidera o dano melee, e Corte de Asa atua como slow + filler contínuo em PvP!
--   * Ranged: Scatter Shot (interrupt) -> Rapid Fire (passthrough) ->
--     Aimed Shot (somente parado; se correndo na BG, pula direto para os instantâneos!) ->
--     Multi-Shot (burst instantâneo single e AoE!) -> Arcane Shot (instantâneo) ->
--     Serpent Sting (pressão DoT + anti-stealth em PvP e PvE) -> Viper/Scorpid (com belief, sem loop) -> Volley.
Hunter.HunterMeleeNodes = {
    { id = "disengage",       spellID = 781,     name = "Disengage",       color = "Defensive", condition = "dead_zone_not_melee" },
    { id = "deterrence",      spellID = 19263,   name = "Deterrence",      color = "Defensive", condition = "pvp_melee_combat",          opts = { noEnemy = true, noRange = true },     passthrough = true },
    { id = "raptor_strike",   spellID = 2973,    name = "Raptor Strike",   color = "Damage",    condition = "melee_only",                opts = { noRange = true, notIfActive = true }, passthrough = true },
    { id = "counterattack",   spellID = 19306,   name = "Counterattack",   color = "Damage",    condition = "melee_or_close",            opts = { noRange = true, notIfActive = true }, passthrough = true },
    { id = "mongoose_bite",   spellID = 1495,    name = "Mongoose Bite",   color = "Damage",    condition = "melee_only",                opts = { noRange = true },                     passthrough = true },
    { id = "freezing_trap",   spellID = 1499,    name = "Freezing Trap",   color = "Interrupt", condition = "pvp_melee_player_casting",  opts = { noEnemy = true, noRange = true },     passthrough = true },
    { id = "explosive_trap",  spellID = 13813,   name = "Explosive Trap",  color = "AoE",       condition = "trap_aoe_close",            opts = { noEnemy = true, noRange = true },     passthrough = true },
    { id = "immolation_trap", spellID = 13795,   name = "Immolation Trap", color = "Damage",    condition = "trap_st_or_no_explosive",   opts = { noEnemy = true, noRange = true },     passthrough = true },
    { id = "strider_kick",    spellID = 1317257, name = "Chute de Moa",    color = "Damage",    condition = "melee_only",                opts = { noRange = true } },
    { id = "wing_clip",       spellID = 2974,    name = "Wing Clip",       color = "Interrupt", condition = "pvp_not_clipped_melee",     opts = { noRange = true } },
}

Hunter.RotationSpecs.SV = {
    title = "Survival",
    nodes = addon:ConcatCommonNodes(Hunter.HunterMeleeNodes, {
        { id = "intimidation",  spellID = 19577,   name = "Intimidation",  color = "Interrupt", condition = "pet_interruptible" },
        { id = "scatter_shot",  spellID = 19503,   name = "Scatter Shot",  color = "Interrupt", condition = "enemy_interruptible_not_cc" },
        { id = "rapid_fire",    spellID = 3045,    name = "Rapid Fire",    color = "Damage",    condition = "enemy_in_combat_not_too_close", opts = { noEnemy = true, noRange = true }, passthrough = true },
        { id = "sniper_shot",   spellID = 1310786, name = "Sniper Shot",   color = "Damage",    condition = "enemy_in_combat_not_too_close", passthrough = true },
        { id = "summon_hawk",   spellID = 1293241, name = "Summon Hawk",   color = "Damage",    condition = "has_enemy" },
        { id = "aimed_shot",    spellID = 19434,   name = "Aimed Shot",    color = "Damage",    condition = "ranged_standing",               opts = { notIfActive = true } },
        { id = "multi_shot",    spellID = 2643,  name = "Multi-Shot",    color = "AoE",       condition = "not_too_close_ranged" },
        { id = "arcane_shot",   spellID = 3044,  name = "Arcane Shot",   color = "Damage",    condition = "not_too_close_ranged" },
        { id = "serpent_sting", spellID = 1978,  name = "Serpent Sting", color = "Damage",    condition = "no_serpent_any" },
        { id = "viper_sting",   spellID = 3034,  name = "Viper Sting",   color = "Utility",   condition = "viper_pvp_mana" },
        { id = "scorpid_sting", spellID = 3043,  name = "Scorpid Sting", color = "Utility",   condition = "scorpid_pvp_melee" },
        { id = "volley",        spellID = 1510,  name = "Volley",        color = "AoE",       condition = "aoe_not_pvp_mana15",            opts = { notIfActive = true } },
    }),
}
