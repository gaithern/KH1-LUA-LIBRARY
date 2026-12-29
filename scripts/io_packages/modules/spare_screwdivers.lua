---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local memory = require("helpers.memory")
local call_redirect = require("helpers.call_redirect")
local boss_records = require("modules.boss_records")

cffi.cdef[[
    typedef uint32_t (*SpareScrewdiversCountEnemies)(uint32_t group);
    typedef uint32_t (*SpareScrewdiversFindRecord)(uint32_t linked_id);
]]

local AQUATANK = "xa_ex_2240"
local SCREWDIVER = "xa_ex_2250"
local SPARES_IN_A_ROOM = boss_records.MOST_SPARE_SCREWDIVERS
local LINKED_ID_OF_SPARES = 0x13
local FIRST_SPARE_ID = 0x30E00
local RECORD_BLOCK_KEY = "enemy_swap_records_and_model_names"

local RECORD_SIZE = 0x78
local RECORD_ID = 0x00
local RECORD_POSITION_X = 0x1C
local RECORD_POSITION_Y = 0x20
local RECORD_POSITION_Z = 0x24
local RECORD_WAVE = 0x48
local RECORD_LINKED_ID = 0x4E
local RECORD_ENCOUNTER_GROUP = 0x58
local RECORD_COST = 0x59

local ENTITY_COUNT = 96
local ENTITY_SIZE = 0x4B0
local ENTITY_ID = 0x4
local ENTITY_POSITION_X = 0x10
local ENTITY_POSITION_Y = 0x14
local ENTITY_POSITION_Z = 0x18
local ENTITY_STATE = 0x374
local STATE_MASK = 0x3
local STATE_IS_ALIVE = 0x1
local STATE_IS_DEFEATED = 0x80000

local SCRIPT_BUFFER_COUNT = 32
local BUFFERS_KEPT_FREE = 6
local NO_RECORD = 0xFFFFFFFF
local MOST_COUNTS_WAITING_FOR_RELEASE = 300

local SPARE_SCREWDIVER = {
    record_flags = 0x1C22,
    record_radius = 100.0,
    placement_mode = 5,
    linked_id = LINKED_ID_OF_SPARES,
    character_id = 0x144,
}

local installed = false
local group_of_aquatank = {}
local group_of_spare = {}
local counts_waiting_for_release = 0

local function log(message)
    native.log_debug("[spare_screwdivers] " .. message)
end

local function free_the_linked_id(room)
    for index = 0, room.record_count - 1 do
        local record = room.first_record + index * RECORD_SIZE
        if ReadShort(record + RECORD_LINKED_ID, true) == LINKED_ID_OF_SPARES then
            WriteShort(record + RECORD_LINKED_ID, 0, true)
        end
    end
end

local function add_first_spare(room, aquatank_record)
    local model_number = 0
    local spare = boss_records.add_model_record(
        room,
        aquatank_record,
        SCREWDIVER,
        SPARE_SCREWDIVER,
        model_number,
        FIRST_SPARE_ID
    )
    if spare == nil then
        return nil
    end
    WriteFloat(spare + RECORD_POSITION_X, 0.0, true)
    WriteFloat(spare + RECORD_POSITION_Y, 0.0, true)
    WriteFloat(spare + RECORD_POSITION_Z, 0.0, true)
    WriteShort(spare + RECORD_WAVE, 0, true)
    WriteByte(spare + RECORD_ENCOUNTER_GROUP, 0, true)
    WriteByte(spare + RECORD_COST, 0, true)
    return spare
end

local function add_other_spares(room, first_spare)
    for spare_number = 1, SPARES_IN_A_ROOM - 1 do
        local spare = first_spare + spare_number * RECORD_SIZE
        native.copy_memory(spare, first_spare, RECORD_SIZE)
        WriteInt(spare + RECORD_ID, FIRST_SPARE_ID + spare_number, true)
        room.record_count = room.record_count + 1
    end
end

local function forget_last_room()
    group_of_aquatank = {}
    group_of_spare = {}
    counts_waiting_for_release = 0
end

local function remember_aquatanks(room, aquatank_record_indexes)
    for _, index in ipairs(aquatank_record_indexes) do
        local record = room.first_record + index * RECORD_SIZE
        local record_id = memory.read_unsigned_32(record + RECORD_ID, true)
        group_of_aquatank[record_id] = ReadByte(record + RECORD_ENCOUNTER_GROUP, true)
    end
end

local function add_spares_for(aquatank_record_indexes)
    if not installed then
        return
    end
    local room, problem = boss_records.copy_records_of_the_room(RECORD_BLOCK_KEY)
    if room == nil then
        log("the Aquatanks come without Screwdivers: " .. problem)
        return
    end
    free_the_linked_id(room)
    local aquatank_record = room.first_record + aquatank_record_indexes[1] * RECORD_SIZE
    local first_spare = add_first_spare(room, aquatank_record)
    if first_spare == nil then
        log("the Aquatanks come without Screwdivers: the room has no free species slots")
        return
    end
    add_other_spares(room, first_spare)
    boss_records.use_records(room)
    remember_aquatanks(room, aquatank_record_indexes)
end

local function is_spare(entity_id)
    return entity_id >= FIRST_SPARE_ID and entity_id < FIRST_SPARE_ID + SPARES_IN_A_ROOM
end

local function find_living_enemies()
    local aquatanks = {}
    local spares = {}
    for index = 0, ENTITY_COUNT - 1 do
        local entity = entityPoolBase + index * ENTITY_SIZE
        local state = memory.read_unsigned_32(entity + ENTITY_STATE)
        local is_alive = state & STATE_MASK == STATE_IS_ALIVE
        local is_defeated = state & STATE_IS_DEFEATED ~= 0
        if is_alive and not is_defeated then
            local entity_id = memory.read_unsigned_32(entity + ENTITY_ID)
            if group_of_aquatank[entity_id] ~= nil then
                aquatanks[entity_id] = entity
            elseif is_spare(entity_id) then
                spares[entity_id] = entity
            end
        end
    end
    return aquatanks, spares
end

local function forget_missing_spares(spares)
    for spare_id in pairs(group_of_spare) do
        if spares[spare_id] == nil then
            group_of_spare[spare_id] = nil
        end
    end
end

local function has_aquatank_in_group(aquatanks, group)
    for aquatank_id in pairs(aquatanks) do
        if group_of_aquatank[aquatank_id] == group then
            return true
        end
    end
    return false
end

local function give_new_spares_to_group(spares, group)
    for spare_id in pairs(spares) do
        if group_of_spare[spare_id] == nil then
            group_of_spare[spare_id] = group
        end
    end
end

local function is_released(spare)
    return ReadFloat(spare + ENTITY_POSITION_X) ~= 0
        or ReadFloat(spare + ENTITY_POSITION_Y) ~= 0
        or ReadFloat(spare + ENTITY_POSITION_Z) ~= 0
end

local function count_spares_of_group(spares, group)
    local released_count = 0
    local attached_count = 0
    for spare_id, spare in pairs(spares) do
        if group_of_spare[spare_id] == group then
            if is_released(spare) then
                released_count = released_count + 1
            else
                attached_count = attached_count + 1
            end
        end
    end
    return released_count, attached_count
end

local function count_leftover_spares(spares, group)
    local released_count, attached_count = count_spares_of_group(spares, group)
    if released_count > 0 or attached_count == 0 then
        return released_count
    end
    counts_waiting_for_release = counts_waiting_for_release + 1
    if counts_waiting_for_release > MOST_COUNTS_WAITING_FOR_RELEASE then
        return 0
    end
    return attached_count
end

local function count_enemies(group)
    local _, result = native.call_function(fnc_count_enemies_in_zone, group)
    local enemy_count = result & 0xFFFFFFFF
    if next(group_of_aquatank) == nil then
        return enemy_count
    end
    local aquatanks, spares = find_living_enemies()
    forget_missing_spares(spares)
    if has_aquatank_in_group(aquatanks, group) then
        give_new_spares_to_group(spares, group)
        counts_waiting_for_release = 0
    end
    if enemy_count > 0 then
        return enemy_count
    end
    return count_leftover_spares(spares, group)
end

local function free_script_buffers()
    local free_count = 0
    for index = 0, SCRIPT_BUFFER_COUNT - 1 do
        if ReadByte(enemy_script_buffers_in_use + index) == 0 then
            free_count = free_count + 1
        end
    end
    return free_count
end

local function find_record_to_spawn(linked_id)
    if linked_id == LINKED_ID_OF_SPARES and free_script_buffers() <= BUFFERS_KEPT_FREE then
        return NO_RECORD
    end
    local _, result = native.call_function(fnc_find_existing_gimmick_of_type, linked_id)
    return result & 0xFFFFFFFF
end

local function install()
    local limits_spares = call_redirect.redirect_call(
        fnc_find_existing_gimmick_of_type_spawn_call,
        fnc_find_existing_gimmick_of_type,
        "SpareScrewdiversFindRecord",
        find_record_to_spawn
    )
    if not limits_spares then
        log("something else changed the code that spawns linked enemies")
        return false
    end
    local counts_spares = call_redirect.redirect_call(
        fnc_count_enemies_in_zone_script_call,
        fnc_count_enemies_in_zone,
        "SpareScrewdiversCountEnemies",
        count_enemies
    )
    if not counts_spares then
        log("something else changed the code that counts enemies")
        return false
    end
    installed = true
    return true
end

return {
    AQUATANK = AQUATANK,
    add_spares_for = add_spares_for,
    forget_last_room = forget_last_room,
    install = install,
}
