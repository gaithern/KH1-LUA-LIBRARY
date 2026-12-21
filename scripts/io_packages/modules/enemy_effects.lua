---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")

cffi.cdef[[
    typedef void (*EnemyEffectSetLoadComplete)(uint32_t size, uint64_t unused, uint64_t destination);
]]

local MODEL_EFFECT_SECTION_START = 0x08
local MODEL_SOUND_BANK_START = 0x1C
local ROOM_OBJECT_TABLE_START = 0x04
local ROOM_OBJECT_FIRST_PART = 0x04
local EFFECT_SECTION_MAGIC = 0x82
local CREATURE_SOUND_BANK_ID = -6
local SOUND_LOAD_COUNTER_SIZE = 8
local EFFECT_PRIORITY = 20000
local INSTANCE_SLOT_HANDLE = 0x00
local INSTANCE_STOP_HANDLE = 0x10
local INSTANCE_STATE = 0x14
local INSTANCE_STATE_BITS = 3
local EFFECT_SLOT_POSITION = 0x00
local EFFECT_SLOT_SCALE = 0x20
local EFFECT_SLOT_COLOR = 0x30
local EFFECT_SLOT_STOP = 0x91
local EFFECT_SLOT_STATE = 0x92
local EFFECT_SLOT_STATE_IN_USE = 3
local EFFECT_SLOT_PACKAGE = 0x98
local EFFECT_SLOT_SIZE = 0xE0
local EFFECT_SLOT_COUNT = 256
local INSTANCE_ALIVE = 1
local STOP_NOW = 1
local LOW_32_BITS = 0xFFFFFFFF

local FOLLOW_MODE = 0x04
local FOLLOW_MODE_ATTACH_POINT = 1
local FOLLOW_POINT = 0x08
local FOLLOW_T = 0x0C
local FOLLOW_OFFSET = 0x10

local LOAD_STATE_SIZE = 4
local NOT_LOADED = 0
local READY = 1
local LOADING = 2
local BROKEN = 3

local FIELD_MODE = 5

local effect_sets_by_file = {}

local function new_effect_set(key, file_name, buffer_size)
    local existing = effect_sets_by_file[key]
    if existing ~= nil then
        return existing
    end
    local new_set = {}
    new_set.key = key
    new_set.file_name = file_name
    new_set.room_object_index = nil
    new_set.buffer_size = buffer_size
    new_set.buffer = nil
    new_set.load_state = nil
    new_set.sound_load_counter = nil
    new_set.loading_here = false
    new_set.loaded_size = nil
    new_set.load_complete_callback = nil
    effect_sets_by_file[key] = new_set
    return new_set
end

local function effect_set(file_name, buffer_size)
    return new_effect_set(file_name, file_name, buffer_size)
end

local function named_room_object_effect_set(name, room_file_name, object_index, buffer_size)
    local set = new_effect_set(name, room_file_name, buffer_size)
    set.room_object_index = object_index
    return set
end

local function room_object_effect_set(room_file_name, object_index, buffer_size)
    local name = room_file_name .. "_object_" .. object_index
    return named_room_object_effect_set(name, room_file_name, object_index, buffer_size)
end

local function open_blocks(set)
    if set.load_state == nil then
        local block = native.persistent_block("kh1_effect_set_ready_" .. set.key, LOAD_STATE_SIZE)
        if block ~= 0 then
            set.load_state = block
        end
    end
    if set.buffer == nil then
        local buffer = native.persistent_block("kh1_effect_set_model_" .. set.key, set.buffer_size)
        if buffer ~= 0 then
            set.buffer = buffer
        end
    end
    if set.sound_load_counter == nil then
        local counter = native.persistent_block("kh1_effect_set_sounds_" .. set.key, SOUND_LOAD_COUNTER_SIZE)
        if counter ~= 0 then
            set.sound_load_counter = counter
        end
    end
    return set.load_state ~= nil and set.buffer ~= nil and set.sound_load_counter ~= nil
end

local function load_state_of(set)
    return ReadByte(set.load_state, true)
end

local function effect_set_is_ready(set)
    if not open_blocks(set) then
        return false
    end
    return load_state_of(set) == READY
end

local function room_object_effect_section(set)
    local object_table = set.buffer + ReadInt(set.buffer + ROOM_OBJECT_TABLE_START, true)
    local object_count = ReadInt(object_table, true)
    if set.room_object_index < 0 or set.room_object_index >= object_count then
        return 0
    end
    local object_entry = object_table + ReadInt(object_table + 4 + set.room_object_index * 4, true)
    return object_entry + ReadInt(object_entry + ROOM_OBJECT_FIRST_PART, true)
end

local function effect_set_section(set)
    if set.room_object_index ~= nil then
        return room_object_effect_section(set)
    end
    return set.buffer + ReadInt(set.buffer + MODEL_EFFECT_SECTION_START, true)
end

local function start_loading(set)
    if ReadInt(g_nAppMode) ~= FIELD_MODE then
        return
    end
    local file_name = native.allocate(#set.file_name + 1)
    if file_name == 0 then
        return
    end
    WriteArray(file_name, { (set.file_name .. "\0"):byte(1, -1) }, true)
    local function on_loaded(size, unused, destination)
        set.loaded_size = size
    end
    set.load_complete_callback = cffi.cast("EnemyEffectSetLoadComplete", on_loaded)
    local callback_address = cffi.tonumber(cffi.cast("uintptr_t", set.load_complete_callback))
    WriteByte(set.load_state, LOADING, true)
    set.loading_here = true
    native.call_function(fnc_queue_file_load_to_address, file_name, set.buffer, callback_address, 0)
end

local function finish_loading(set)
    if not set.loading_here or set.loaded_size == nil then
        return
    end
    set.loading_here = false
    if set.loaded_size > set.buffer_size then
        native.log_debug("[enemy_effects] " .. set.file_name .. " is bigger than its buffer")
        WriteByte(set.load_state, BROKEN, true)
        return
    end
    local section = effect_set_section(set)
    if set.room_object_index ~= nil then
        if section == 0 or ReadInt(section, true) ~= EFFECT_SECTION_MAGIC then
            native.log_debug("[enemy_effects] " .. set.file_name .. " has no effect section there")
            WriteByte(set.load_state, BROKEN, true)
            return
        end
    end
    native.call_function(fnc_blob_fixup_a, section)
    WriteByte(set.load_state, READY, true)
end

local function register_sounds(set)
    local sound_bank = set.buffer + ReadInt(set.buffer + MODEL_SOUND_BANK_START, true)
    local bank_id = CREATURE_SOUND_BANK_ID & LOW_32_BITS
    local bank_loaded_callback = BASE_ADDR + fnc_species_se_bank_loaded
    native.call_function(fnc_queue_se_bank_load, sound_bank, bank_id, bank_loaded_callback, set.sound_load_counter)
end

local function load_effect_set(set)
    if not open_blocks(set) then
        return
    end
    finish_loading(set)
    local load_state = load_state_of(set)
    if load_state == READY then
        if set.room_object_index == nil then
            register_sounds(set)
        end
    elseif load_state == NOT_LOADED then
        start_loading(set)
    end
end

local function effect_slot_handle(instance)
    return ReadInt(instance + INSTANCE_SLOT_HANDLE, true) & LOW_32_BITS
end

local function effect_is_alive(instance, slot_handle)
    if instance == 0 then
        return false
    end
    local instance_state = ReadByte(instance + INSTANCE_STATE, true)
    if instance_state & INSTANCE_STATE_BITS ~= INSTANCE_ALIVE then
        return false
    end
    return effect_slot_handle(instance) == slot_handle
end

local function stop_effect(instance, slot_handle)
    if not effect_is_alive(instance, slot_handle) then
        return
    end
    local stop_handle = ReadInt(instance + INSTANCE_STOP_HANDLE, true) & LOW_32_BITS
    local _, stop_byte = native.call_function(fnc_resolve_resource_handle, stop_handle)
    if stop_byte ~= nil and stop_byte ~= 0 then
        WriteByte(stop_byte, STOP_NOW, true)
    end
end

local function spawn_effect(set, effect_id)
    if not effect_set_is_ready(set) then
        return 0
    end
    local _, instance = native.call_function(fnc_spawn_effect_from_set, effect_set_section(set), effect_id, EFFECT_PRIORITY)
    return instance
end

local function spawn_effect_on_actor(set, effect_id, actor, attach_point)
    if not effect_set_is_ready(set) then
        return 0
    end
    local _, instance = native.call_function(fnc_spawn_effect_at_attach_point, effect_set_section(set), effect_id, actor, attach_point, 0)
    return instance
end

local function spawn_effect_at_position(set, effect_id, x, y, z)
    local instance = spawn_effect(set, effect_id)
    if instance == 0 then
        return 0
    end
    local _, effect_slot = native.call_function(fnc_resolve_resource_handle, effect_slot_handle(instance))
    if effect_slot == nil or effect_slot == 0 then
        return instance
    end
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION, x, true)
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION + 4, y, true)
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION + 8, z, true)
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION + 12, 1.0, true)
    return instance
end

local function effect_slot_of(instance)
    if instance == 0 then
        return 0
    end
    local _, effect_slot = native.call_function(fnc_resolve_resource_handle, effect_slot_handle(instance))
    if effect_slot == nil then
        return 0
    end
    return effect_slot
end

local function set_effect_scale(instance, scale_x, scale_y, scale_z)
    local effect_slot = effect_slot_of(instance)
    if effect_slot == 0 then
        return
    end
    WriteFloat(effect_slot + EFFECT_SLOT_SCALE, scale_x, true)
    WriteFloat(effect_slot + EFFECT_SLOT_SCALE + 4, scale_y, true)
    WriteFloat(effect_slot + EFFECT_SLOT_SCALE + 8, scale_z, true)
end

local function set_effect_color(instance, red, green, blue)
    local effect_slot = effect_slot_of(instance)
    if effect_slot == 0 then
        return
    end
    WriteFloat(effect_slot + EFFECT_SLOT_COLOR, red, true)
    WriteFloat(effect_slot + EFFECT_SLOT_COLOR + 4, green, true)
    WriteFloat(effect_slot + EFFECT_SLOT_COLOR + 8, blue, true)
end

local function set_effect_position(instance, x, y, z)
    local effect_slot = effect_slot_of(instance)
    if effect_slot == 0 then
        return
    end
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION, x, true)
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION + 4, y, true)
    WriteFloat(effect_slot + EFFECT_SLOT_POSITION + 8, z, true)
end

local function effect_slot_uses_set(effect_slot, set)
    local state = ReadByte(effect_slot + EFFECT_SLOT_STATE, true)
    if state & EFFECT_SLOT_STATE_IN_USE == 0 then
        return false
    end
    local package = ReadLong(effect_slot + EFFECT_SLOT_PACKAGE, true)
    return package >= set.buffer and package < set.buffer + set.buffer_size
end

local function stop_all_effects_of_set(set)
    if not effect_set_is_ready(set) then
        return
    end
    local first_slot = BASE_ADDR + text_slot_table_base
    for slot_index = 0, EFFECT_SLOT_COUNT - 1 do
        local effect_slot = first_slot + slot_index * EFFECT_SLOT_SIZE
        if effect_slot_uses_set(effect_slot, set) then
            WriteByte(effect_slot + EFFECT_SLOT_STOP, STOP_NOW, true)
        end
    end
end

local function spawn_effect_following(set, effect_id, actor, attach_point, offset_x, offset_y, offset_z)
    local instance = spawn_effect(set, effect_id)
    if instance == 0 then
        return 0
    end
    local _, follow = native.call_function(fnc_effect_start_follow_job, instance, actor)
    if follow ~= 0 then
        WriteByte(follow + FOLLOW_MODE, FOLLOW_MODE_ATTACH_POINT, true)
        WriteInt(follow + FOLLOW_POINT, attach_point, true)
        WriteFloat(follow + FOLLOW_T, 0.0, true)
        WriteFloat(follow + FOLLOW_OFFSET, offset_x, true)
        WriteFloat(follow + FOLLOW_OFFSET + 4, offset_y, true)
        WriteFloat(follow + FOLLOW_OFFSET + 8, offset_z, true)
        WriteFloat(follow + FOLLOW_OFFSET + 12, 0.0, true)
    end
    return instance
end

return {
    effect_set = effect_set,
    room_object_effect_set = room_object_effect_set,
    named_room_object_effect_set = named_room_object_effect_set,
    effect_set_section = effect_set_section,
    load_effect_set = load_effect_set,
    effect_set_is_ready = effect_set_is_ready,
    effect_slot_handle = effect_slot_handle,
    effect_is_alive = effect_is_alive,
    stop_effect = stop_effect,
    stop_all_effects_of_set = stop_all_effects_of_set,
    spawn_effect = spawn_effect,
    spawn_effect_on_actor = spawn_effect_on_actor,
    spawn_effect_at_position = spawn_effect_at_position,
    spawn_effect_following = spawn_effect_following,
    set_effect_scale = set_effect_scale,
    set_effect_color = set_effect_color,
    set_effect_position = set_effect_position,
}
