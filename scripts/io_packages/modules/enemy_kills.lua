---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")

cffi.cdef[[
    typedef void (*EnemyKillsRecordDefeat)(uint64_t arguments);
]]

local LOW_32_BITS = 0xFFFFFFFF

local listeners = {}
local installed = false
local original_record_defeat = nil
local hook = nil
local hook_address = 0
local restore_when_lua_closes = nil

local function log(message)
    native.log_debug("[enemy_kills] " .. message)
end

local function tell_listeners(enemy)
    for _, listener in ipairs(listeners) do
        local ok, problem = pcall(listener, enemy)
        if not ok then
            log("listener error: " .. tostring(problem))
        end
    end
end

local function record_defeat(arguments)
    original_record_defeat(arguments)
    local arguments_address = cffi.tonumber(arguments)
    local enemy_handle = ReadInt(arguments_address, true) & LOW_32_BITS
    local _, enemy = native.call_function(fnc_resolve_resource_handle, enemy_handle)
    tell_listeners(enemy)
end

local function restore()
    if ReadLong(g_bd_verb_record_defeat_entry) == hook_address then
        WriteLong(g_bd_verb_record_defeat_entry, BASE_ADDR + fnc_bd_t0_AD_record_defeat)
    end
end

local function install()
    if installed then
        return true, nil
    end
    if g_bd_verb_record_defeat_entry == nil or fnc_bd_t0_AD_record_defeat == nil then
        return false, "this game version is missing the enemy defeat addresses"
    end
    if ReadLong(g_bd_verb_record_defeat_entry) ~= BASE_ADDR + fnc_bd_t0_AD_record_defeat then
        return false, "another script already listens to enemy kills"
    end
    original_record_defeat = cffi.cast("EnemyKillsRecordDefeat", BASE_ADDR + fnc_bd_t0_AD_record_defeat)
    hook = cffi.cast("EnemyKillsRecordDefeat", record_defeat)
    hook_address = cffi.tonumber(cffi.cast("uintptr_t", hook))
    WriteLong(g_bd_verb_record_defeat_entry, hook_address)
    restore_when_lua_closes = setmetatable({}, { __gc = restore })
    installed = true
    return true, nil
end

local function on_enemy_killed(listener)
    local ok, problem = install()
    if not ok then
        return false, problem
    end
    table.insert(listeners, listener)
    return true, nil
end

return {
    on_enemy_killed = on_enemy_killed,
}
