---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local resource_handles = require("helpers.resource_handles")
local wide_species_slots = require("modules.raised_limits.wide_species_slots")
local BOSS_REPLACEMENTS = require("modules.boss_replacements")

local RECORD_SIZE = 0x78
local RECORD_ID = 0x00
local RECORD_FLAGS = 0x04
local RECORD_LOADED_MODEL = 0x08
local RECORD_RADIUS = 0x18
local RECORD_CHARACTER_ID = 0x4C
local RECORD_WAVE = 0x48
local RECORD_LINKED_ID = 0x4E
local RECORD_TYPE = 0x54
local RECORD_FIRST_SLOT = 0x55
local RECORD_SLOT_COUNT = 0x56
local RECORD_ENCOUNTER_GROUP = 0x58
local RECORD_COST = 0x59
local RECORD_PLACEMENT_MODE = 0x5A
local RECORD_MODEL_NAME = 0x60
local RECORD_MOTION_NAME = 0x64
local RECORD_FLAG_LOADED_BY_SCRIPT = 0x1
local RECORD_FLAG_BUILT_BY_SCRIPT = 0x2
local FIRST_REPLACEMENT_ID = 0x30F00
local IDS_FOR_EACH_FIGHT = 0x10
local SPACE_FOR_THE_BIGGEST_MODEL = 0x800000
local FIRST_SLOT_TO_USE = 24
local FIRST_SLOT_OF_EVENT_FILES = 52
local LONGEST_NAME = 32
local MODEL_NAME_PATTERN = "%.mdls$"
local MOST_RECORDS = 512
local NAME_SPACE = 0x20
local NAMES_FOR_EACH_MODEL = 2
local MOST_MODELS_IN_A_FIGHT = 3
local MOST_FIGHTS_IN_A_ROOM = 4
local MOST_REPLACEMENT_BODIES = 3
local NAME_SPACE_FOR_EACH_FIGHT = NAME_SPACE * NAMES_FOR_EACH_MODEL * MOST_MODELS_IN_A_FIGHT
local TABLE_START = NAME_SPACE_FOR_EACH_FIGHT * MOST_FIGHTS_IN_A_ROOM
local FIRST_COMPANY_NUMBER = 4
local MOST_COMPANY_MEMBERS = IDS_FOR_EACH_FIGHT - FIRST_COMPANY_NUMBER
local MOST_SPARE_ENEMIES = 38
local MOST_RECORDS_OF_A_FIGHT = MOST_REPLACEMENT_BODIES + MOST_COMPANY_MEMBERS
local MOST_NEW_RECORDS = MOST_FIGHTS_IN_A_ROOM * MOST_RECORDS_OF_A_FIGHT + MOST_SPARE_ENEMIES
local RECORD_BLOCK_SIZE = TABLE_START + (MOST_RECORDS + MOST_NEW_RECORDS) * RECORD_SIZE

local function find_record_index(first_record, record_count, record_id)
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        if memory.read_unsigned_32(record + RECORD_ID, true) == record_id then
            return index
        end
    end
    return nil
end

local function write_name(address, name)
    for position = 1, #name do
        WriteByte(address + position - 1, string.byte(name, position), true)
    end
    WriteByte(address + #name, 0, true)
end

local function read_name(handle)
    local address = resource_handles.resolve(handle)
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

local function find_used_slots(first_record, record_count)
    local used_slots = {}
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        local model_name = read_name(memory.read_unsigned_32(record + RECORD_MODEL_NAME, true))
        if string.match(model_name, MODEL_NAME_PATTERN) then
            local first_slot = ReadByte(record + RECORD_FIRST_SLOT, true)
            local slot_count = ReadByte(record + RECORD_SLOT_COUNT, true)
            for slot = first_slot, first_slot + slot_count - 1 do
                used_slots[slot] = true
            end
        end
    end
    return used_slots
end

local function slots_for_one_model()
    return SPACE_FOR_THE_BIGGEST_MODEL // wide_species_slots.current_slot_size()
end

local function are_slots_free(used_slots, first_slot, slot_count)
    for slot = first_slot, first_slot + slot_count - 1 do
        if used_slots[slot] then
            return false
        end
    end
    return true
end

local function find_free_slots(first_record, record_count)
    local used_slots = find_used_slots(first_record, record_count)
    local slots_needed = slots_for_one_model()
    local last_start = FIRST_SLOT_OF_EVENT_FILES - slots_needed
    for slot = FIRST_SLOT_TO_USE, last_start do
        if are_slots_free(used_slots, slot, slots_needed) then
            return slot
        end
    end
    return nil
end

local function take_slots_of_original(original_record)
    local flags = memory.read_unsigned_32(original_record + RECORD_FLAGS, true)
    if flags & RECORD_FLAG_LOADED_BY_SCRIPT ~= 0 then
        return nil
    end
    local slot_count = ReadByte(original_record + RECORD_SLOT_COUNT, true)
    local slots_needed = slots_for_one_model()
    if slot_count < slots_needed * 2 then
        return nil
    end
    WriteByte(original_record + RECORD_SLOT_COUNT, slot_count - slots_needed, true)
    local first_slot = ReadByte(original_record + RECORD_FIRST_SLOT, true)
    return first_slot + slot_count - slots_needed
end

local function shorten_all_records(first_record, record_count)
    local slots_needed = slots_for_one_model()
    for index = 0, record_count - 1 do
        local record = first_record + index * RECORD_SIZE
        local model_name = read_name(memory.read_unsigned_32(record + RECORD_MODEL_NAME, true))
        local first_slot = ReadByte(record + RECORD_FIRST_SLOT, true)
        local slot_count = ReadByte(record + RECORD_SLOT_COUNT, true)
        local is_a_model = string.match(model_name, MODEL_NAME_PATTERN) ~= nil
        if is_a_model and first_slot >= FIRST_SLOT_TO_USE and slot_count > slots_needed then
            WriteByte(record + RECORD_SLOT_COUNT, slots_needed, true)
        end
    end
end

local function choose_slots(first_record, record_count, original_record)
    local first_slot = find_free_slots(first_record, record_count)
    if first_slot == nil then
        first_slot = take_slots_of_original(original_record)
    end
    if first_slot == nil then
        shorten_all_records(first_record, record_count)
        first_slot = find_free_slots(first_record, record_count)
    end
    return first_slot
end

local function copy_records_of_the_room(block_key)
    local record_count = ReadInt(placementTableCount)
    if record_count > MOST_RECORDS then
        return nil, "the room has too many records"
    end
    local block = native.persistent_block(block_key, RECORD_BLOCK_SIZE)
    if block == 0 then
        return nil, "there is no memory for the records"
    end
    local first_record = block + TABLE_START
    native.copy_memory(first_record, ReadLong(placementTablePtr), record_count * RECORD_SIZE)
    return {
        block = block,
        first_record = first_record,
        record_count = record_count,
        fight_count = 0,
    }
end

local function write_short(address, value)
    WriteByte(address, value & 0xFF, true)
    WriteByte(address + 1, value >> 8, true)
end

local function write_known_values(record, known_replacement)
    WriteFloat(record + RECORD_RADIUS, known_replacement.record_radius, true)
    WriteByte(record + RECORD_PLACEMENT_MODE, known_replacement.placement_mode, true)
    write_short(record + RECORD_LINKED_ID, known_replacement.linked_id)
    if known_replacement.character_id ~= nil then
        write_short(record + RECORD_CHARACTER_ID, known_replacement.character_id)
    end
end

local function add_other_bodies(room, records, known_replacement)
    local main_record = records[1]
    for _, body in ipairs(known_replacement.other_bodies or {}) do
        local body_number = #records
        local record = main_record + body_number * RECORD_SIZE
        native.copy_memory(record, main_record, RECORD_SIZE)
        WriteInt(record + RECORD_ID, memory.read_unsigned_32(main_record + RECORD_ID, true) + body_number, true)
        write_short(record + RECORD_LINKED_ID, body.linked_id)
        WriteByte(record + RECORD_PLACEMENT_MODE, body.placement_mode, true)
        if body.record_type ~= nil then
            WriteByte(record + RECORD_TYPE, body.record_type, true)
        end
        if body.record_flags ~= nil then
            WriteInt(record + RECORD_FLAGS, body.record_flags | RECORD_FLAG_BUILT_BY_SCRIPT, true)
        end
        room.record_count = room.record_count + 1
        table.insert(records, record)
    end
end

local function add_model_record(room, original_record, model, known_replacement, model_number, record_id)
    local first_slot = choose_slots(room.first_record, room.record_count, original_record)
    if first_slot == nil then
        return nil
    end
    local record = room.first_record + room.record_count * RECORD_SIZE
    native.copy_memory(record, original_record, RECORD_SIZE)

    local names_of_fight = room.block + room.fight_count * NAME_SPACE_FOR_EACH_FIGHT
    local model_name_address = names_of_fight + model_number * NAMES_FOR_EACH_MODEL * NAME_SPACE
    local motion_name_address = model_name_address + NAME_SPACE
    write_name(model_name_address, model .. ".mdls")
    local motions = model
    if known_replacement ~= nil and known_replacement.motions ~= nil then
        motions = known_replacement.motions
    end
    write_name(motion_name_address, motions .. ".mset")

    local flags = memory.read_unsigned_32(original_record + RECORD_FLAGS, true)
    if known_replacement ~= nil then
        flags = known_replacement.record_flags
        write_known_values(record, known_replacement)
    end
    flags = flags & ~RECORD_FLAG_LOADED_BY_SCRIPT
    flags = flags | RECORD_FLAG_BUILT_BY_SCRIPT
    WriteInt(record + RECORD_ID, record_id, true)
    WriteInt(record + RECORD_FLAGS, flags, true)
    WriteInt(record + RECORD_LOADED_MODEL, 0, true)
    WriteByte(record + RECORD_FIRST_SLOT, first_slot, true)
    WriteByte(record + RECORD_SLOT_COUNT, slots_for_one_model(), true)
    WriteInt(record + RECORD_MODEL_NAME, resource_handles.mint(model_name_address), true)
    WriteInt(record + RECORD_MOTION_NAME, resource_handles.mint(motion_name_address), true)
    room.record_count = room.record_count + 1
    return record
end

local function add_helpers(room, original_record, records, known_replacement, replacement_id)
    for helper_number, helper in ipairs(known_replacement.helpers or {}) do
        local record_id = replacement_id + #records
        local record = add_model_record(room, original_record, helper.model, helper, helper_number, record_id)
        if record == nil then
            return false
        end
        table.insert(records, record)
    end
    return true
end

local function free_linked_ids(room, members)
    local is_needed = {}
    for _, member in ipairs(members) do
        if member.linked_id ~= 0 then
            is_needed[member.linked_id] = true
        end
    end
    for index = 0, room.record_count - 1 do
        local record = room.first_record + index * RECORD_SIZE
        if is_needed[ReadShort(record + RECORD_LINKED_ID, true)] then
            write_short(record + RECORD_LINKED_ID, 0)
        end
    end
end

local function write_company_member(record, record_id, member)
    WriteInt(record + RECORD_ID, record_id, true)
    write_short(record + RECORD_WAVE, 0)
    write_short(record + RECORD_LINKED_ID, member.linked_id)
    WriteByte(record + RECORD_ENCOUNTER_GROUP, 0, true)
    WriteByte(record + RECORD_COST, 0, true)
    WriteByte(record + RECORD_PLACEMENT_MODE, member.placement_mode, true)
end

local function add_company(room, original_record, known_replacement, replacement_id)
    local company = known_replacement.company
    if company == nil then
        return {}
    end
    local helpers = known_replacement.helpers or {}
    local model_number = #helpers + 1
    local first_id = replacement_id + FIRST_COMPANY_NUMBER
    free_linked_ids(room, company.members)
    local record_values = {
        motions = company.motions,
        record_flags = company.record_flags,
        record_radius = company.record_radius,
        character_id = company.character_id,
        placement_mode = company.members[1].placement_mode,
        linked_id = company.members[1].linked_id,
    }
    local first_record = add_model_record(
        room,
        original_record,
        company.model,
        record_values,
        model_number,
        first_id
    )
    if first_record == nil then
        return {}
    end
    local records = {}
    for member_number, member in ipairs(company.members) do
        local record = first_record + (member_number - 1) * RECORD_SIZE
        if member_number > 1 then
            native.copy_memory(record, first_record, RECORD_SIZE)
            room.record_count = room.record_count + 1
        end
        write_company_member(record, first_id + member_number - 1, member)
        table.insert(records, record)
    end
    return records
end

local function add_replacement_records(room, place, replacement_name)
    if room.fight_count >= MOST_FIGHTS_IN_A_ROOM then
        return nil, "the room has too many boss fights"
    end
    local known_replacement = BOSS_REPLACEMENTS[replacement_name]
    local model = replacement_name
    if known_replacement ~= nil and known_replacement.model ~= nil then
        model = known_replacement.model
    end
    local original_index = find_record_index(room.first_record, room.record_count, place.record_id)
    if original_index == nil then
        return nil, "the room has no record of the original boss"
    end
    local original_record = room.first_record + original_index * RECORD_SIZE
    local record_count_before = room.record_count
    local replacement_id = FIRST_REPLACEMENT_ID + room.fight_count * IDS_FOR_EACH_FIGHT
    local main_record = add_model_record(room, original_record, model, known_replacement, 0, replacement_id)
    if main_record == nil then
        return nil, "the room has no free species slots"
    end
    local records = { main_record }
    add_other_bodies(room, records, known_replacement or {})
    if not add_helpers(room, original_record, records, known_replacement or {}, replacement_id) then
        room.record_count = record_count_before
        return nil, "the room has no free species slots for the helpers"
    end
    local company_records = add_company(room, original_record, known_replacement or {}, replacement_id)
    room.fight_count = room.fight_count + 1
    return {
        bodies = records,
        company = company_records,
    }
end

local function belongs_to_a_boss_fight(record_id)
    local last_id = FIRST_REPLACEMENT_ID + MOST_FIGHTS_IN_A_ROOM * IDS_FOR_EACH_FIGHT - 1
    return record_id >= FIRST_REPLACEMENT_ID and record_id <= last_id
end

local function use_records(room)
    WriteLong(placementTablePtr, room.first_record)
    WriteInt(placementTableCount, room.record_count)
end

return {
    copy_records_of_the_room = copy_records_of_the_room,
    add_model_record = add_model_record,
    add_replacement_records = add_replacement_records,
    belongs_to_a_boss_fight = belongs_to_a_boss_fight,
    use_records = use_records,
}
