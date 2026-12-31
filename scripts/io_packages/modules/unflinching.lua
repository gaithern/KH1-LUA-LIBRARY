---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local call_redirect = require("helpers.call_redirect")

cffi.cdef[[
    typedef uint32_t (*UnflinchingDispatchHit)(uint64_t victim, uint64_t hit_record);
]]

local ACTOR_STATS = 0x6C
local ACTOR_FLAGS = 0x374
local HAS_AI_SCRIPT = 0x10000

local STATS_HP = 0x3C

local HIT_RECORD_FLAGS = 0x00
local HIT_RECORD_DAMAGE = 0x08
local HIT_RECORD_ATTRIBUTES = 0x0C
local HIT_HAS_NO_EFFECT = 0x20

local REACTION_MASK = 0x1F
local REACTION_NONE = 1
local REACTION_PUSH = 2
local REACTION_BLOW_AWAY = 5

local DAMAGE_TYPE_SHIFT = 6
local DAMAGE_TYPE_MASK = 0xF
local LAST_DAMAGE_TYPE = 8

local is_unflinching = nil
local script_must_see_hit = nil
local hit_watcher = nil
local original_dispatch_hit = nil
local installed = false

local function log(message)
    native.log_debug("[unflinching] " .. message)
end

local function hp_of(actor)
    local stats_handle = ReadInt(actor + ACTOR_STATS, true) & 0xFFFFFFFF
    local _, stats = native.call_function(fnc_resolve_resource_handle, stats_handle)
    return ReadInt(stats + STATS_HP, true)
end

local function damage_type_of(hit_record)
    local attributes = ReadInt(hit_record + HIT_RECORD_ATTRIBUTES, true)
    return (attributes >> DAMAGE_TYPE_SHIFT) & DAMAGE_TYPE_MASK
end

local function makes_enemy_flinch(hit_record)
    local flags = ReadInt(hit_record + HIT_RECORD_FLAGS, true)
    if flags & HIT_HAS_NO_EFFECT ~= 0 then
        return false
    end
    if damage_type_of(hit_record) > LAST_DAMAGE_TYPE then
        return false
    end
    local attributes = ReadInt(hit_record + HIT_RECORD_ATTRIBUTES, true)
    local reaction = attributes & REACTION_MASK
    return reaction >= REACTION_PUSH and reaction <= REACTION_BLOW_AWAY
end

local function defeats(victim, hit_record)
    local damage = ReadInt(hit_record + HIT_RECORD_DAMAGE, true)
    return damage >= hp_of(victim)
end

local function should_ignore_flinch(victim, hit_record)
    if not is_unflinching(victim) then
        return false
    end
    if defeats(victim, hit_record) then
        return false
    end
    return makes_enemy_flinch(hit_record)
end

local function remove_reaction(hit_record)
    local attributes = ReadInt(hit_record + HIT_RECORD_ATTRIBUTES, true)
    local without_reaction = attributes & ~REACTION_MASK
    WriteInt(hit_record + HIT_RECORD_ATTRIBUTES, without_reaction | REACTION_NONE, true)
end

local function dispatch_without_ai_script(victim, hit_record)
    local flags = ReadInt(victim + ACTOR_FLAGS, true)
    if flags & HAS_AI_SCRIPT == 0 then
        return original_dispatch_hit(victim, hit_record)
    end
    WriteInt(victim + ACTOR_FLAGS, flags & ~HAS_AI_SCRIPT, true)
    local result = original_dispatch_hit(victim, hit_record)
    local flags_after = ReadInt(victim + ACTOR_FLAGS, true)
    WriteInt(victim + ACTOR_FLAGS, flags_after | HAS_AI_SCRIPT, true)
    return result
end

local function needs_the_script(victim, hit_record)
    if script_must_see_hit == nil then
        return false
    end
    local ok, answer = pcall(script_must_see_hit, victim, hit_record)
    if not ok then
        log("error: " .. tostring(answer))
        return false
    end
    return answer
end

local function show_hit_to_watcher(victim, hit_record)
    if hit_watcher == nil then
        return
    end
    local ok, problem = pcall(hit_watcher, victim, hit_record)
    if not ok then
        log("error: " .. tostring(problem))
    end
end

local function dispatch_hit(victim, hit_record)
    local victim_address = cffi.tonumber(victim)
    local hit_record_address = cffi.tonumber(hit_record)
    show_hit_to_watcher(victim_address, hit_record_address)
    local ok, ignore_flinch = pcall(should_ignore_flinch, victim_address, hit_record_address)
    if not ok then
        log("error: " .. tostring(ignore_flinch))
        return original_dispatch_hit(victim, hit_record)
    end
    if not ignore_flinch then
        return original_dispatch_hit(victim, hit_record)
    end
    remove_reaction(hit_record_address)
    if needs_the_script(victim_address, hit_record_address) then
        return original_dispatch_hit(victim, hit_record)
    end
    return dispatch_without_ai_script(victim_address, hit_record_address)
end

local function start_unflinching(is_actor_unflinching, must_script_see_hit)
    is_unflinching = is_actor_unflinching
    script_must_see_hit = must_script_see_hit
    if installed then
        return true, nil
    end
    if fnc_hit_dispatch_to_victim == nil or fnc_hit_dispatch_to_victim_call_process_reactions == nil then
        return false, "this game version is missing the hit dispatch addresses"
    end
    original_dispatch_hit = cffi.cast("UnflinchingDispatchHit", BASE_ADDR + fnc_hit_dispatch_to_victim)
    if not call_redirect.redirect_call(fnc_hit_dispatch_to_victim_call_process_reactions, fnc_hit_dispatch_to_victim, "UnflinchingDispatchHit", dispatch_hit) then
        return false, "could not redirect the hit dispatch call"
    end
    installed = true
    return true, nil
end

local function set_hit_watcher(watcher)
    hit_watcher = watcher
end

return {
    start_unflinching = start_unflinching,
    set_hit_watcher = set_hit_watcher,
    damage_type_of = damage_type_of,
}
