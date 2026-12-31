---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local call_redirect = require("helpers.call_redirect")

cffi.cdef[[
    typedef uint64_t (*EnemyStatsApplyPage)(uint64_t actor, uint64_t page);
]]

local BUFFER_KEY = "kh1_enemy_stats_page_v1"
local PAGE_SIZE = 0x6C
local FIRST_PAGE_OFFSET = 0x14
local BD_NAME_OFFSET = 0x04
local BD_NAME_LENGTH = 10
local BD_NAME_PATTERN = "^%l%l_%d%d%d%d%.bd$"
local MAX_PAGES = 32
local RESISTANCES_OFFSET = 0x28
local RESISTANCE_COUNT = 16
local PLACEMENT_RECORD_OFFSET = 0x130
local CHARACTER_ID_OFFSET = 0x4C
local ENTITY_ID_OFFSET = 0x04
local EMPTY_BUCKET = -1

local INTEGER_FIELDS = {
    hp = 0x00,
    atk_level = 0x04,
    def_level = 0x08,
    min_damage_taken = 0x0C,
    max_damage_taken = 0x10,
    mp_recovery_on_hit = 0x14,
    exp = 0x1C,
    hit_sound = 0x20,
    party_avoid_flags = 0x68,
}

local FLOAT_FIELDS = {
    knockback_weight = 0x18,
    outgoing_damage = 0x24,
}

local stats_handler = nil
local page_buffer = nil
local original_apply_page = nil
local installed = false
local known_enemies = {}
local replaced_enemies = {}

local function log(message)
    native.log_debug("[enemy_stats] " .. message)
end

local function read_bd_name(bd_address)
    local bytes = ReadArray(bd_address + BD_NAME_OFFSET, BD_NAME_LENGTH, true)
    local characters = {}
    for index = 1, BD_NAME_LENGTH do
        characters[index] = string.char(bytes[index])
    end
    return table.concat(characters)
end

local function find_bd(page_address)
    for page = 0, MAX_PAGES - 1 do
        local bd_address = page_address - FIRST_PAGE_OFFSET - page * PAGE_SIZE
        local bd_name = read_bd_name(bd_address)
        if string.match(bd_name, BD_NAME_PATTERN) then
            return bd_address, bd_name, page
        end
    end
    return nil
end

local function read_stats(page_address)
    local stats = {}
    for name, offset in pairs(INTEGER_FIELDS) do
        stats[name] = ReadInt(page_address + offset, true)
    end
    for name, offset in pairs(FLOAT_FIELDS) do
        stats[name] = ReadFloat(page_address + offset, true)
    end
    stats.resistances = {}
    for hit_type = 0, RESISTANCE_COUNT - 1 do
        stats.resistances[hit_type] = ReadInt(page_address + RESISTANCES_OFFSET + hit_type * 4, true)
    end
    return stats
end

local function write_stats(page_address, stats)
    for name, offset in pairs(INTEGER_FIELDS) do
        if stats[name] ~= nil then
            WriteInt(page_address + offset, stats[name], true)
        end
    end
    for name, offset in pairs(FLOAT_FIELDS) do
        if stats[name] ~= nil then
            WriteFloat(page_address + offset, stats[name], true)
        end
    end
    if stats.resistances ~= nil then
        for hit_type, percent in pairs(stats.resistances) do
            WriteInt(page_address + RESISTANCES_OFFSET + hit_type * 4, percent, true)
        end
    end
end

local function read_character_id(actor)
    local handle = ReadInt(actor + PLACEMENT_RECORD_OFFSET, true) & 0x7FFFFFFF
    if handle == 0 then
        return nil
    end
    local bucket = handle >> 25
    local offset = handle & 0x1FFFFFF
    local bucket_address = ReadLong(resource_handle_bucket_table + bucket * 8)
    if bucket_address == 0 or bucket_address == EMPTY_BUCKET then
        return nil
    end
    local record = bucket_address + offset
    local low_byte = ReadByte(record + CHARACTER_ID_OFFSET, true)
    local high_byte = ReadByte(record + CHARACTER_ID_OFFSET + 1, true)
    return low_byte + high_byte * 256
end

local function find_enemy(actor)
    local enemy = known_enemies[actor]
    if enemy == nil or enemy.entity_id ~= ReadInt(actor + ENTITY_ID_OFFSET, true) then
        return nil
    end
    return enemy
end

local function set_replaced_enemy(entity_id, enemy)
    replaced_enemies[entity_id] = enemy
end

local function choose_page(actor, page_address)
    if stats_handler == nil then
        return page_address
    end
    local bd_address, bd_name, page = find_bd(page_address)
    local first_page_address = page_address
    if bd_address == nil then
        page = 0
    else
        first_page_address = bd_address + FIRST_PAGE_OFFSET
    end
    local function read_page(page_number)
        return read_stats(first_page_address + page_number * PAGE_SIZE)
    end
    local entity_id = ReadInt(actor + ENTITY_ID_OFFSET, true)
    local character_id = read_character_id(actor)
    known_enemies[actor] = {
        entity_id = entity_id,
        bd_name = bd_name,
        level = read_page(page).atk_level,
        character_id = character_id,
    }
    local new_stats = stats_handler(bd_name, page, read_page, character_id, replaced_enemies[entity_id])
    if new_stats == nil then
        return page_address
    end
    native.copy_memory(page_buffer, page_address, PAGE_SIZE)
    write_stats(page_buffer, new_stats)
    return page_buffer
end

local function apply_page(actor, page)
    local ok, result = pcall(choose_page, cffi.tonumber(actor), cffi.tonumber(page))
    if not ok then
        log("stats handler error: " .. tostring(result))
        return original_apply_page(actor, page)
    end
    return original_apply_page(actor, result)
end

local function install()
    if installed then
        return true
    end
    if fnc_apply_bd_battle_params == nil or fnc_apply_bd_battle_params_jump == nil then
        return false
    end
    local block = native.persistent_block(BUFFER_KEY, PAGE_SIZE)
    if block == 0 then
        return false
    end
    page_buffer = block
    original_apply_page = cffi.cast("EnemyStatsApplyPage", BASE_ADDR + fnc_apply_bd_battle_params)
    installed = call_redirect.redirect_call(fnc_apply_bd_battle_params_jump, fnc_apply_bd_battle_params, "EnemyStatsApplyPage", apply_page)
    if not installed then
        log("could not redirect the jump to the stat page function")
    end
    return installed
end

local function set_enemy_stats_handler(handler)
    if not install() then
        return false
    end
    stats_handler = handler
    return true
end

return {
    set_enemy_stats_handler = set_enemy_stats_handler,
    find_enemy = find_enemy,
    set_replaced_enemy = set_replaced_enemy,
}
