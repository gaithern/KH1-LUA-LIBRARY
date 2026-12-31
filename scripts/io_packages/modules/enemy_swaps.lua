---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local memory = require("helpers.memory")
local call_redirect = require("helpers.call_redirect")
local resource_handles = require("helpers.resource_handles")
local wide_species_slots = require("modules.raised_limits.wide_species_slots")
local boss_records = require("modules.boss_records")
local spare_enemies = require("modules.spare_enemies")

cffi.cdef[[
    typedef void (*EnemySwapsStartRoomScript)(uint64_t room_script);
]]

local RECORD_SIZE = 0x78
local RECORD_ID = 0x00
local RECORD_POSITION = 0x1C
local RECORD_MODEL_NAME = 0x60
local RECORD_MOTION_NAME = 0x64
local RECORD_OBJECT_TYPE = 0x54
local OBJECT_TYPE_ENEMY = 5
local NAME_SPACE = 0x20
local MODEL_NAME_PATTERN = "^(.*)%.mdls$"
local ORDINARY_MOTION_NAME_PATTERN = "^xa_%a%a_%d%d%d%d%.mset$"
local NAMES_KEY = "enemy_swap_names"
local MOST_NAMES = 256
local SCENE_ACTOR_KIND = 2
local BATTLESHIP = "xa_ex_2270"
local LOWEST_ORDINARY_START = 1000.0
local DECK_SIDE = 300.0
local DECK_HEIGHT = -200.0
local DECK_MIDDLE = 0.0
local SMALLEST_SLOT_SIZE = 0x400000

local swaps_by_world = {}
local installed = false
local names_block = 0
local name_addresses = {}

local function log(message)
    native.log_debug("[enemy_swaps] " .. message)
end

local function swaps_in_this_room()
    local world = tostring(ReadInt(g_WorldNumber))
    local area = tostring(ReadInt(g_AreaNumber))
    local swaps_in_world = swaps_by_world[world]
    if swaps_in_world == nil then
        return nil
    end
    return swaps_in_world[area]
end

local function read_name(address)
    if address == 0 then
        return ""
    end
    local characters = {}
    for position = 0, NAME_SPACE - 1 do
        local character = ReadByte(address + position, true)
        if character == 0 then
            break
        end
        table.insert(characters, string.char(character))
    end
    return table.concat(characters)
end

local function write_name(address, name)
    local bytes = {}
    for position = 1, NAME_SPACE do
        bytes[position] = string.byte(name, position) or 0
    end
    WriteArray(address, bytes, true)
end

local function search_or_add_name(name)
    for index = 0, MOST_NAMES - 1 do
        local address = names_block + index * NAME_SPACE
        local name_here = read_name(address)
        if name_here == "" then
            write_name(address, name)
            return address
        end
        if name_here == name then
            return address
        end
    end
    return nil
end

local function find_or_add_name(name)
    if name_addresses[name] == nil then
        name_addresses[name] = search_or_add_name(name)
    end
    return name_addresses[name]
end

local function is_already_swapped(model_address)
    return model_address >= names_block and model_address < names_block + MOST_NAMES * NAME_SPACE
end

local function name_address(record, offset)
    return resource_handles.resolve(memory.read_unsigned_32(record + offset, true))
end

local function plays_in_a_scene(record)
    local record_id = memory.read_unsigned_32(record + RECORD_ID, true)
    return record_id >> 16 == SCENE_ACTOR_KIND
end

local function belongs_to_a_boss_fight(record)
    return boss_records.belongs_to_a_boss_fight(memory.read_unsigned_32(record + RECORD_ID, true))
end

local function find_swap_for_record(record, swaps)
    if plays_in_a_scene(record) or belongs_to_a_boss_fight(record) then
        return nil
    end
    local model_address = name_address(record, RECORD_MODEL_NAME)
    if is_already_swapped(model_address) then
        return nil
    end
    local motions = read_name(name_address(record, RECORD_MOTION_NAME))
    if string.match(motions, ORDINARY_MOTION_NAME_PATTERN) == nil then
        return nil
    end
    local model = string.match(read_name(model_address), MODEL_NAME_PATTERN)
    if model == nil then
        return nil
    end
    return swaps[model], model
end

local function start_on_the_deck(record)
    local start_x = ReadFloat(record + RECORD_POSITION, true)
    local start_y = ReadFloat(record + RECORD_POSITION + 4, true)
    if start_y < LOWEST_ORDINARY_START then
        return
    end
    local deck_x = DECK_SIDE
    if start_x < 0 then
        deck_x = -DECK_SIDE
    end
    WriteFloat(record + RECORD_POSITION, deck_x, true)
    WriteFloat(record + RECORD_POSITION + 4, DECK_HEIGHT, true)
    WriteFloat(record + RECORD_POSITION + 8, DECK_MIDDLE, true)
end

local function swap_record(record, old_model, swap)
    local model_address = find_or_add_name(swap.model .. ".mdls")
    local motion_address = find_or_add_name(swap.motions .. ".mset")
    if model_address == nil or motion_address == nil then
        log("there is no space for more names")
        return
    end
    WriteInt(record + RECORD_MODEL_NAME, resource_handles.mint(model_address), true)
    WriteInt(record + RECORD_MOTION_NAME, resource_handles.mint(motion_address), true)
    if old_model == BATTLESHIP then
        start_on_the_deck(record)
    end
end

local function swap_all_records(swaps)
    local record_count = ReadInt(placementTableCount)
    local first_record = ReadLong(placementTablePtr)
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        local swap, old_model = find_swap_for_record(record, swaps)
        if swap ~= nil then
            swap_record(record, old_model, swap)
        end
    end
end

local function room_gets(model, swaps)
    for _, swap in pairs(swaps) do
        if swap.model == model then
            return true
        end
    end
    return false
end

local function find_record_indexes(wanted_model)
    local record_indexes = {}
    local record_count = ReadInt(placementTableCount)
    local first_record = ReadLong(placementTablePtr)
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        local file_name = read_name(name_address(record, RECORD_MODEL_NAME))
        local model = string.match(file_name, MODEL_NAME_PATTERN)
        local is_enemy = ReadByte(record + RECORD_OBJECT_TYPE, true) == OBJECT_TYPE_ENEMY
        if is_enemy and model == wanted_model and not belongs_to_a_boss_fight(record) then
            table.insert(record_indexes, index)
        end
    end
    return record_indexes
end

local function add_spare_enemies(swaps)
    local record_indexes_by_owner = {}
    for _, owner in ipairs(spare_enemies.OWNERS) do
        if room_gets(owner, swaps) then
            local record_indexes = find_record_indexes(owner)
            if #record_indexes > 0 then
                record_indexes_by_owner[owner] = record_indexes
            end
        end
    end
    if next(record_indexes_by_owner) ~= nil then
        spare_enemies.add_spares_for(record_indexes_by_owner)
    end
end

local function swap_enemies()
    spare_enemies.forget_last_room()
    local swaps = swaps_in_this_room()
    if swaps == nil then
        return
    end
    if wide_species_slots.current_slot_size() < SMALLEST_SLOT_SIZE then
        log("the original enemies appear: the species slots are too small")
        return
    end
    swap_all_records(swaps)
    add_spare_enemies(swaps)
end

local function before_the_room_loads(room_script)
    local ok, problem = pcall(swap_enemies)
    if not ok then
        log("could not swap the enemies: " .. tostring(problem))
    end
    native.call_function(fnc_ev_start_room_script, room_script)
end

local function install()
    if fnc_ev_start_room_script_call == nil then
        log("unknown game version")
        return false
    end
    names_block = native.persistent_block(NAMES_KEY, MOST_NAMES * NAME_SPACE)
    if names_block == 0 then
        log("there is no memory for the names")
        return false
    end
    local sees_room_loads = call_redirect.redirect_call(
        fnc_ev_start_room_script_call,
        fnc_ev_start_room_script,
        "EnemySwapsStartRoomScript",
        before_the_room_loads
    )
    if not sees_room_loads then
        log("something else changed the room loading code")
        return false
    end
    if not spare_enemies.install() then
        log("the Aquatanks come without Screwdivers and the Sheltering Zones without Sea Neons")
    end
    log("installed")
    return true
end

local function set_enemy_swaps(new_swaps)
    if not installed then
        installed = install()
        if not installed then
            return false
        end
    end
    swaps_by_world = new_swaps
    return true
end

return {
    set_enemy_swaps = set_enemy_swaps,
}
