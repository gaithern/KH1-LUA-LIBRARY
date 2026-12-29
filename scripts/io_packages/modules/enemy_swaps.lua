---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local memory = require("helpers.memory")
local call_redirect = require("helpers.call_redirect")
local resource_handles = require("helpers.resource_handles")
local wide_species_slots = require("modules.raised_limits.wide_species_slots")
local spare_screwdivers = require("modules.spare_screwdivers")

cffi.cdef[[
    typedef void (*EnemySwapsStartRoomScript)(uint64_t room_script);
]]

local RECORD_SIZE = 0x78
local RECORD_MODEL_NAME = 0x60
local RECORD_MOTION_NAME = 0x64
local RECORD_OBJECT_TYPE = 0x54
local OBJECT_TYPE_ENEMY = 5
local NAME_SPACE = 0x20
local MODEL_NAME_PATTERN = "^(.*)%.mdls$"
local MOTION_NAME_PATTERN = "%.mset$"
local SMALLEST_SLOT_SIZE = 0x400000

local swaps_by_world = {}
local installed = false
local current_room = nil
local new_names_by_address = {}

local function log(message)
    native.log_debug("[enemy_swaps] " .. message)
end

local function swaps_in_this_room()
    local world = tostring(ReadInt(g_WorldNumber))
    local area = tostring(ReadInt(g_AreaNumber))
    local room = world .. "-" .. area
    if room ~= current_room then
        current_room = room
        new_names_by_address = {}
    end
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
    new_names_by_address[address] = name
end

local function is_already_swapped(address)
    return new_names_by_address[address] ~= nil and new_names_by_address[address] == read_name(address)
end

local function name_address(record, offset)
    return resource_handles.resolve(memory.read_unsigned_32(record + offset, true))
end

local function find_name_changes(swaps)
    local new_names = {}
    local record_count = ReadInt(placementTableCount)
    local first_record = ReadLong(placementTablePtr)
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        local model_address = name_address(record, RECORD_MODEL_NAME)
        local motion_address = name_address(record, RECORD_MOTION_NAME)
        local model = string.match(read_name(model_address), MODEL_NAME_PATTERN)
        local has_motions = string.match(read_name(motion_address), MOTION_NAME_PATTERN) ~= nil
        if model ~= nil and has_motions and not is_already_swapped(model_address) then
            local swap = swaps[model]
            if swap ~= nil then
                new_names[model_address] = swap.model .. ".mdls"
                new_names[motion_address] = swap.motions .. ".mset"
            end
        end
    end
    return new_names
end

local function room_gets_aquatanks(swaps)
    for _, swap in pairs(swaps) do
        if swap.model == spare_screwdivers.AQUATANK then
            return true
        end
    end
    return false
end

local function find_aquatank_record_indexes()
    local record_indexes = {}
    local record_count = ReadInt(placementTableCount)
    local first_record = ReadLong(placementTablePtr)
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        local file_name = read_name(name_address(record, RECORD_MODEL_NAME))
        local model = string.match(file_name, MODEL_NAME_PATTERN)
        local is_enemy = ReadByte(record + RECORD_OBJECT_TYPE, true) == OBJECT_TYPE_ENEMY
        if is_enemy and model == spare_screwdivers.AQUATANK then
            table.insert(record_indexes, index)
        end
    end
    return record_indexes
end

local function add_spare_screwdivers(swaps)
    if not room_gets_aquatanks(swaps) then
        return
    end
    local aquatank_record_indexes = find_aquatank_record_indexes()
    if #aquatank_record_indexes > 0 then
        spare_screwdivers.add_spares_for(aquatank_record_indexes)
    end
end

local function swap_enemies()
    spare_screwdivers.forget_last_room()
    local swaps = swaps_in_this_room()
    if swaps == nil then
        return
    end
    if wide_species_slots.current_slot_size() < SMALLEST_SLOT_SIZE then
        log("the original enemies appear: the species slots are too small")
        return
    end
    for address, new_name in pairs(find_name_changes(swaps)) do
        write_name(address, new_name)
    end
    add_spare_screwdivers(swaps)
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
    if not spare_screwdivers.install() then
        log("the Aquatanks come without Screwdivers")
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
