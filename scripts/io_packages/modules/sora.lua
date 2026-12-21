---@diagnostic disable: undefined-global

local native = require("helpers.native")
local actors = require("modules.actors")
local attacks = require("modules.attacks")

local ACTOR_FLAGS = 0x00
local REACTING = 0x80
local UNTOUCHABLE = 0x40

local STATS_MP = 0x44
local LOWEST_HP = 1
local LOW_32_BITS = 0xFFFFFFFF

local FIRST_RUMBLE_PATTERN = 0
local LAST_RUMBLE_PATTERN = 6

local FLINCH_ATTACK_ID = 21810
local NORMAL_CLASH = 0x10006
local NORMAL_CLASH_MOTION = 0x6E

local FLINCH_RECORD = {
    stat_source = attacks.STAT_SOURCE_NO_DAMAGE,
    reaction_vs_party = attacks.REACTION_FLINCH,
    reaction_vs_enemies = attacks.REACTION_FLINCH,
    bone = attacks.FREE_STANDING_BONE,
    min_damage_vs_party = 1,
    max_damage_vs_party = 1,
    hit_effect = attacks.NO_HIT_EFFECT,
    clash = NORMAL_CLASH,
    clash_motion = NORMAL_CLASH_MOTION,
    min_damage_vs_enemies = 1,
    max_damage_vs_enemies = 1,
    bone_segment_start = 1.0,
    unknown_0x64 = 1.0,
    attack_id = FLINCH_ATTACK_ID,
}

local function sora_actor()
    return ReadLong(soraPointer)
end

local function hurt_sora(amount)
    local sora = sora_actor()
    if sora == 0 then
        return
    end
    local hp = ReadInt(soraHP)
    local new_hp = hp - amount
    if new_hp < LOWEST_HP then
        new_hp = LOWEST_HP
    end
    if new_hp < hp then
        local hp_change = (new_hp - hp) & LOW_32_BITS
        native.call_function(fnc_add_hp, sora, hp_change)
    end
end

local function drain_sora_mp(amount)
    local sora = sora_actor()
    if sora == 0 then
        return
    end
    local mp_change = -amount & LOW_32_BITS
    native.call_function(fnc_add_mp, sora, mp_change)
end

local function drain_sora_mp_gauge()
    local sora = sora_actor()
    if sora == 0 then
        return
    end
    local stats = actors.stats_of(sora)
    if stats == 0 then
        return
    end
    local mp = ReadInt(stats + STATS_MP, true)
    local gauge_drained = math.max(mp, 1)
    native.call_function(fnc_spend_mp, sora, gauge_drained)
end

local function sora_is_reacting()
    local sora = sora_actor()
    if sora == 0 then
        return false
    end
    local flags = ReadInt(sora + ACTOR_FLAGS, true)
    return flags & REACTING ~= 0
end

local function sora_can_react()
    local sora = sora_actor()
    if sora == 0 then
        return false
    end
    local flags = ReadInt(sora + ACTOR_FLAGS, true)
    if flags & REACTING ~= 0 then
        return false
    end
    if flags & UNTOUCHABLE ~= 0 then
        return false
    end
    return true
end

local function sora_is_untouchable()
    local sora = sora_actor()
    if sora == 0 then
        return false
    end
    local flags = ReadInt(sora + ACTOR_FLAGS, true)
    return flags & UNTOUCHABLE ~= 0
end

local function flinch_sora()
    local sora = sora_actor()
    if sora == 0 then
        return false
    end
    local record = attacks.attack_record("sora_flinch", FLINCH_RECORD)
    if record == 0 then
        return false
    end
    local attack = attacks.build_attack(sora, record)
    if attack == 0 then
        return false
    end
    attacks.remove_owner(attack)
    attacks.set_attack_team(attack, actors.ENEMY_TEAM)
    local hit_record = attacks.hit_actor(attack, sora)
    if hit_record == 0 then
        return false
    end
    attacks.set_hit_damage(hit_record, 0)
    return true
end

local function rumble_pad(pattern)
    if pattern < FIRST_RUMBLE_PATTERN or pattern > LAST_RUMBLE_PATTERN then
        return false
    end
    native.call_function(fnc_pad_rumble, pattern)
    return true
end

return {
    sora_actor = sora_actor,
    rumble_pad = rumble_pad,
    hurt_sora = hurt_sora,
    drain_sora_mp = drain_sora_mp,
    drain_sora_mp_gauge = drain_sora_mp_gauge,
    sora_is_reacting = sora_is_reacting,
    sora_can_react = sora_can_react,
    sora_is_untouchable = sora_is_untouchable,
    flinch_sora = flinch_sora,
}
