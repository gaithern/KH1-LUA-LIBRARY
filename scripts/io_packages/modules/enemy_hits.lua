---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local call_redirect = require("helpers.call_redirect")

cffi.cdef[[
    typedef uint64_t (*EnemyHitsQueueHit)(uint64_t attack, uint32_t hit_bit, uint64_t target);
]]

local ATTACK_OWNER_HANDLE = 0x34
local ACTOR_TEAM_BITS = 0x374
local TEAM_SHIFT = 5
local TEAM_MASK = 3
local ENEMY_TEAM = 2
local LOW_32_BITS = 0xFFFFFFFF

local enemy_hits_sora_listeners = {}
local sora_hits_enemy_listeners = {}
local installed = false
local original_queue_hit = nil

local function log(message)
    native.log_debug("[enemy_hits] " .. message)
end

local function tell_listeners(listeners, enemy, attack, hit_record)
    for _, listener in ipairs(listeners) do
        local ok, problem = pcall(listener, enemy, attack, hit_record)
        if not ok then
            log("listener error: " .. tostring(problem))
        end
    end
end

local function team_of(actor)
    local team_bits = ReadInt(actor + ACTOR_TEAM_BITS, true)
    return (team_bits >> TEAM_SHIFT) & TEAM_MASK
end

local function attack_owner(attack)
    local owner_handle = ReadInt(attack + ATTACK_OWNER_HANDLE, true) & LOW_32_BITS
    local _, owner = native.call_function(fnc_resolve_resource_handle, owner_handle)
    return owner
end

local function queue_hit(attack, hit_bit, target)
    local hit_record = original_queue_hit(attack, hit_bit, target)
    if cffi.tonumber(hit_record) == 0 then
        return hit_record
    end
    local target_address = cffi.tonumber(target)
    local attack_address = cffi.tonumber(attack)
    local hit_record_address = cffi.tonumber(hit_record)
    local attacker = attack_owner(attack_address)
    if attacker == nil or attacker == 0 then
        return hit_record
    end
    local sora = ReadLong(soraPointer)
    if target_address == sora and team_of(attacker) == ENEMY_TEAM then
        tell_listeners(enemy_hits_sora_listeners, attacker, attack_address, hit_record_address)
    elseif attacker == sora and team_of(target_address) == ENEMY_TEAM then
        tell_listeners(sora_hits_enemy_listeners, target_address, attack_address, hit_record_address)
    end
    return hit_record
end

local function install()
    if installed then
        return true, nil
    end
    if fnc_queue_hit_on_victim_call_apply_damage == nil or fnc_queue_hit_on_victim == nil then
        return false, "this game version is missing the enemy hit addresses"
    end
    if call_redirect.call_target(fnc_queue_hit_on_victim_call_apply_damage) ~= BASE_ADDR + fnc_queue_hit_on_victim then
        return false, "another script already listens to enemy hits"
    end
    original_queue_hit = cffi.cast("EnemyHitsQueueHit", BASE_ADDR + fnc_queue_hit_on_victim)
    if not call_redirect.redirect_call(fnc_queue_hit_on_victim_call_apply_damage, fnc_queue_hit_on_victim, "EnemyHitsQueueHit", queue_hit) then
        return false, "could not redirect the hit call"
    end
    installed = true
    return true, nil
end

local function on_sora_hit_by_enemy(listener)
    local ok, problem = install()
    if not ok then
        return false, problem
    end
    table.insert(enemy_hits_sora_listeners, listener)
    return true, nil
end

local function on_enemy_hit_by_sora(listener)
    local ok, problem = install()
    if not ok then
        return false, problem
    end
    table.insert(sora_hits_enemy_listeners, listener)
    return true, nil
end

return {
    on_sora_hit_by_enemy = on_sora_hit_by_enemy,
    on_enemy_hit_by_sora = on_enemy_hit_by_sora,
}
