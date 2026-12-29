---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local call_redirect = require("helpers.call_redirect")
local instructions = require("helpers.instructions")
local memory = require("helpers.memory")
local sizes = require("modules.raised_limits.sizes")

cffi.cdef[[
    typedef void (*WideSpeciesSlotsLoadRoomSpecies)(uint64_t step);
]]

local SLOT_COUNT = 64
local HANDLE_WINDOW_SIZE = 0x2000000
local LONGEST_REACH = 0x7FFFFFFF
local SOUND_OFFSET_IN_MODEL_HEADER = 0x1C

local SLOT_RECORD_SIZE = 0x50
local SLOT_RUN_LENGTH = 1
local SLOT_LOAD_STATE = 3
local LOAD_STATE_NEVER_LOADED = 0
local LOAD_STATE_LOADED = 6
local SLOT_WITHOUT_OWNER = 0xFF
local FIRST_RUNNING_JOB = 0x10

local ENTITY_COUNT = 96
local ENTITY_SIZE = 0x4B0
local ENTITY_STATE = 0x374
local ENTITY_IS_USED = 1

local RECORD_SIZE = 0x78
local RECORD_FIRST_SLOT = 0x55
local RECORD_SLOT_COUNT = 0x56
local RECORD_MODEL_NAME = 0x60
local LONGEST_NAME = 32
local MODEL_NAME_PATTERN = "%.mdls$"
local DROP_TEXTURES_TOO = 1

local KH2_IMPORT_DLL_KEY = "kh2_enemies_dll"
local KH2_IMPORT_DLL_RUNS = 1

local function log(message)
    native.log_debug("[wide_species_slots] " .. message)
end

local function slots_of_size(size)
    local shift = 0
    while 1 << shift < size do
        shift = shift + 1
    end
    return { size = size, shift = shift }
end

local GAME_SLOTS = slots_of_size(sizes.species_slot_size.game)
local WIDE_SLOTS = { slots_of_size(sizes.species_slot_size.raised) }
for _, size in ipairs(sizes.species_slot_size.raised_when_memory_is_short) do
    table.insert(WIDE_SLOTS, slots_of_size(size))
end

local function code_uses(area_address, slots)
    for _, instruction in ipairs(species_slot_code.area_start_instructions) do
        if instructions.address_used_by(instruction) ~= area_address then
            return false
        end
    end
    local sweep_start = area_address + SOUND_OFFSET_IN_MODEL_HEADER
    if instructions.address_used_by(species_slot_code.sound_sweep_start_instruction) ~= sweep_start then
        return false
    end
    local sweep_end = sweep_start + SLOT_COUNT * slots.size
    if instructions.address_used_by(species_slot_code.sound_sweep_end_instruction) ~= sweep_end then
        return false
    end
    for _, shift_byte in ipairs(species_slot_code.shift_bytes) do
        if ReadByte(shift_byte) ~= slots.shift then
            return false
        end
    end
    for _, size_minus_one_word in ipairs(species_slot_code.size_minus_one_words) do
        if memory.read_unsigned_32(size_minus_one_word) ~= slots.size - 1 then
            return false
        end
    end
    return memory.read_unsigned_32(species_slot_code.size_word) == slots.size
end

local function make_code_use(area_address, slots)
    for _, instruction in ipairs(species_slot_code.area_start_instructions) do
        instructions.point_instruction_at(instruction, area_address)
    end
    local sweep_start = area_address + SOUND_OFFSET_IN_MODEL_HEADER
    local sweep_end = sweep_start + SLOT_COUNT * slots.size
    instructions.point_instruction_at(species_slot_code.sound_sweep_start_instruction, sweep_start)
    instructions.point_instruction_at(species_slot_code.sound_sweep_end_instruction, sweep_end)
    for _, shift_byte in ipairs(species_slot_code.shift_bytes) do
        WriteByte(shift_byte, slots.shift)
    end
    for _, size_minus_one_word in ipairs(species_slot_code.size_minus_one_words) do
        memory.write_unsigned_32(size_minus_one_word, slots.size - 1)
    end
    memory.write_unsigned_32(species_slot_code.size_word, slots.size)
end

local function area_address_in_use()
    return instructions.address_used_by(species_slot_code.area_start_instructions[1])
end

local function installed_slots()
    local area_address = area_address_in_use()
    for _, slots in ipairs(WIDE_SLOTS) do
        if code_uses(area_address, slots) then
            return slots
        end
    end
    return nil
end

local function current_slot_size()
    if species_slot_code == nil then
        return GAME_SLOTS.size
    end
    local slots = installed_slots()
    if slots == nil then
        return GAME_SLOTS.size
    end
    return slots.size
end

local function slot_record(slot)
    return species_owner_table + slot * SLOT_RECORD_SIZE
end

local function any_entity_is_used()
    for index = 0, ENTITY_COUNT - 1 do
        local entity = entityPoolBase + index * ENTITY_SIZE
        if ReadInt(entity + ENTITY_STATE) & ENTITY_IS_USED ~= 0 then
            return true
        end
    end
    return false
end

local function any_slot_is_loading()
    for slot = 0, SLOT_COUNT - 1 do
        local load_state = ReadByte(slot_record(slot) + SLOT_LOAD_STATE)
        if load_state ~= LOAD_STATE_NEVER_LOADED and load_state ~= LOAD_STATE_LOADED then
            return true
        end
    end
    return false
end

local function any_species_waits_to_load()
    return ReadLong(gimmick_job_pool + FIRST_RUNNING_JOB) ~= 0
end

local function room_is_loaded()
    return any_entity_is_used() or any_slot_is_loading() or any_species_waits_to_load()
end

local function forget_loaded_species()
    for slot = 0, SLOT_COUNT - 1 do
        WriteByte(slot_record(slot), SLOT_WITHOUT_OWNER)
    end
end

local function first_window_start_in(block)
    local bytes_past_a_window = block % HANDLE_WINDOW_SIZE
    if bytes_past_a_window == 0 then
        return block
    end
    return block + HANDLE_WINDOW_SIZE - bytes_past_a_window
end

local function area_is_in_reach(area_address, slots)
    local area_end = area_address + SLOT_COUNT * slots.size + SOUND_OFFSET_IN_MODEL_HEADER
    for _, instruction in ipairs(species_slot_code.area_start_instructions) do
        if math.abs(instructions.distance_from(instruction, area_address)) > LONGEST_REACH then
            return false
        end
        if math.abs(instructions.distance_from(instruction, area_end)) > LONGEST_REACH then
            return false
        end
    end
    return true
end

local function allocate_area(slots)
    local block = native.allocate_near(BASE_ADDR, SLOT_COUNT * slots.size + HANDLE_WINDOW_SIZE)
    if block == 0 then
        return nil
    end
    local area_address = first_window_start_in(block)
    if not area_is_in_reach(area_address, slots) then
        native.free(block)
        return nil
    end
    return area_address
end

local function allocate_biggest_area()
    for _, slots in ipairs(WIDE_SLOTS) do
        local area_address = allocate_area(slots)
        if area_address ~= nil then
            return area_address, slots
        end
    end
    return nil
end

local function read_model_name(record)
    local handle = memory.read_unsigned_32(record + RECORD_MODEL_NAME, true)
    if handle == 0 then
        return ""
    end
    local _, address = native.call_function(fnc_resolve_resource_handle, handle)
    if address == 0 then
        return ""
    end
    local characters = {}
    for position = 0, LONGEST_NAME - 1 do
        local character = ReadByte(address + position, true)
        if character == 0 then
            break
        end
        table.insert(characters, string.char(character))
    end
    return table.concat(characters)
end

local function runs_of_new_room()
    local runs = {}
    local record_count = ReadInt(placementTableCount)
    local first_record = ReadLong(placementTablePtr)
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        if string.match(read_model_name(record), MODEL_NAME_PATTERN) then
            local run = {
                first_slot = ReadByte(record + RECORD_FIRST_SLOT, true),
                slot_count = ReadByte(record + RECORD_SLOT_COUNT, true),
            }
            table.insert(runs, run)
        end
    end
    return runs
end

local function runs_overlap(run, other_run)
    local run_end = run.first_slot + run.slot_count
    local other_run_end = other_run.first_slot + other_run.slot_count
    return run.first_slot < other_run_end and other_run.first_slot < run_end
end

local function count_slots_still_owned(first_slot)
    local slot = first_slot
    while slot < SLOT_COUNT and ReadByte(slot_record(slot)) == first_slot do
        slot = slot + 1
    end
    return slot - first_slot
end

local function is_replaced(old_run, new_runs)
    local another_species_needs_the_slots = false
    for _, new_run in ipairs(new_runs) do
        if new_run.first_slot == old_run.first_slot then
            return false
        end
        if runs_overlap(new_run, old_run) then
            another_species_needs_the_slots = true
        end
    end
    return another_species_needs_the_slots
end

local function drop_species(first_slot, slot_count, slot_size)
    for slot = first_slot, first_slot + slot_count - 1 do
        WriteByte(slot_record(slot), SLOT_WITHOUT_OWNER)
    end
    local start_address = area_address_in_use() + first_slot * slot_size
    local end_address = start_address + slot_count * slot_size
    native.call_function(fnc_drop_resources_in_range, start_address, end_address, DROP_TEXTURES_TOO)
end

local function drop_replaced_species()
    local slots = installed_slots()
    if slots == nil then
        return
    end
    local new_runs = runs_of_new_room()
    for first_slot = 0, SLOT_COUNT - 1 do
        local slots_still_owned = count_slots_still_owned(first_slot)
        if slots_still_owned > 0 then
            local old_run = {
                first_slot = first_slot,
                slot_count = ReadByte(slot_record(first_slot) + SLOT_RUN_LENGTH),
            }
            if is_replaced(old_run, new_runs) then
                drop_species(first_slot, slots_still_owned, slots.size)
            end
        end
    end
end

local function on_load_room_species(step)
    local ok, problem = pcall(drop_replaced_species)
    if not ok then
        log("could not drop the species of the last room: " .. tostring(problem))
    end
    native.call_function(fnc_area_load_assets_step, step)
end

local function watch_room_loads()
    return call_redirect.redirect_call(
        fnc_area_load_assets_step_jump,
        fnc_area_load_assets_step,
        "WideSpeciesSlotsLoadRoomSpecies",
        on_load_room_species
    )
end

local function kh2_import_dll_runs()
    local shared_value = native.persistent_slot(KH2_IMPORT_DLL_KEY)
    if shared_value == 0 then
        return false
    end
    return native.read_slot(shared_value) == KH2_IMPORT_DLL_RUNS
end

local function finish(result, explanation)
    log(result .. ": " .. explanation)
    return result, explanation
end

local function describe_slots(slots)
    return string.format("each species slot has 0x%X bytes, from 0x%X", slots.size, area_address_in_use())
end

local function widen_species_slots()
    if species_slot_code == nil then
        return finish("failed", "unknown game version")
    end
    if kh2_import_dll_runs() then
        return finish("installed", "the KH2 import DLL widens the species slots itself")
    end
    local slots = installed_slots()
    if slots == nil then
        if not code_uses(BASE_ADDR + speciesResourceTable, GAME_SLOTS) then
            return finish("failed", "something else changed the species slot code")
        end
        if room_is_loaded() then
            return "waiting", "a room is loaded"
        end
    end
    if not watch_room_loads() then
        return finish("failed", "something else changed the room loading code")
    end
    if slots ~= nil then
        return finish("installed", describe_slots(slots) .. ", since an earlier start of the scripts")
    end
    local area_address, wide_slots = allocate_biggest_area()
    if area_address == nil then
        return finish("failed", "there is not enough free memory near the game")
    end
    forget_loaded_species()
    make_code_use(area_address, wide_slots)
    return finish("installed", describe_slots(wide_slots))
end

return {
    widen_species_slots = widen_species_slots,
    current_slot_size = current_slot_size,
}
