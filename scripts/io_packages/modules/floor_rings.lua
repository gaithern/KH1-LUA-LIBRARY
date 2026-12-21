---@diagnostic disable: undefined-global

local enemy_effects = require("modules.enemy_effects")

local SAVE_POINT_ROOM_FILE = "po11.ard"
local SAVE_POINT_OBJECT = 0
local ROOM_BUFFER_SIZE = 0x20000

local STEP_ONTO_SAVE_POINT_EFFECT = 1
local STEP_ONTO_SAVE_POINT_DEFINITION = 0xA20
local DEFINITION_SOUND = 0xFC
local NO_SOUND = 0

local ELEMENT_START_FRAME = 0x10
local NEVER_STARTS = 0x7FFFFFFF
local GLOW_ELEMENT = 0xB40
local TWINKLE_ELEMENT = 0xEA4
local STARBURST_ELEMENT = 0x13A8
local SPIRAL_ELEMENT = 0x1B64

local BAND_COLOR_KEYS = 0x1A00
local BAND_COLOR_MOVE_KEYS = 0x1958
local BAND_COLOR_ACCELERATION_KEYS = 0x18EC
local COLOR_KEY_SIZE = 12
local COLOR_KEY_COUNT = 4
local COLOR_MOVE_KEY_COUNT = 3
local COLOR_ACCELERATION_KEY_COUNT = 3
local KEY_RED = 4
local KEY_GREEN = 6
local KEY_BLUE = 8
local FIXED_POINT_ONE = 256

local RING_MODEL_RADIUS = 49.4
local FLOOR_BAND_WIDTH_SCALE = 0.9
local SAVE_POINT_EFFECT_SCALE = 1.5

local ring_colors_by_name = {}

local function floor_ring_color(red, green, blue)
    local name = "floor_ring_" .. red .. "_" .. green .. "_" .. blue
    local existing = ring_colors_by_name[name]
    if existing ~= nil then
        return existing
    end
    local new_color = {}
    new_color.red = red
    new_color.green = green
    new_color.blue = blue
    new_color.effect_set = enemy_effects.named_room_object_effect_set(name, SAVE_POINT_ROOM_FILE, SAVE_POINT_OBJECT, ROOM_BUFFER_SIZE)
    new_color.prepared = false
    ring_colors_by_name[name] = new_color
    return new_color
end

local function hide_element(section, element)
    WriteInt(section + element + ELEMENT_START_FRAME, NEVER_STARTS, true)
end

local function clear_color_drift(section, keys, key_count)
    for key = 0, key_count - 1 do
        local key_start = section + keys + key * COLOR_KEY_SIZE
        WriteShort(key_start + KEY_RED, 0, true)
        WriteShort(key_start + KEY_GREEN, 0, true)
        WriteShort(key_start + KEY_BLUE, 0, true)
    end
end

local function set_band_color(section, color)
    clear_color_drift(section, BAND_COLOR_KEYS, COLOR_KEY_COUNT)
    clear_color_drift(section, BAND_COLOR_MOVE_KEYS, COLOR_MOVE_KEY_COUNT)
    clear_color_drift(section, BAND_COLOR_ACCELERATION_KEYS, COLOR_ACCELERATION_KEY_COUNT)
    local first_key = section + BAND_COLOR_KEYS
    WriteShort(first_key + KEY_RED, color.red * FIXED_POINT_ONE, true)
    WriteShort(first_key + KEY_GREEN, color.green * FIXED_POINT_ONE, true)
    WriteShort(first_key + KEY_BLUE, color.blue * FIXED_POINT_ONE, true)
end

local function keep_only_the_floor_band(color)
    local section = enemy_effects.effect_set_section(color.effect_set)
    hide_element(section, GLOW_ELEMENT)
    hide_element(section, TWINKLE_ELEMENT)
    hide_element(section, STARBURST_ELEMENT)
    hide_element(section, SPIRAL_ELEMENT)
    WriteShort(section + STEP_ONTO_SAVE_POINT_DEFINITION + DEFINITION_SOUND, NO_SOUND, true)
    set_band_color(section, color)
end

local function floor_ring_color_is_ready(color)
    enemy_effects.load_effect_set(color.effect_set)
    if not enemy_effects.effect_set_is_ready(color.effect_set) then
        return false
    end
    if not color.prepared then
        enemy_effects.stop_all_effects_of_set(color.effect_set)
        keep_only_the_floor_band(color)
        color.prepared = true
    end
    return true
end

local function set_ring_scale(ring, radius)
    local drawn_radius = RING_MODEL_RADIUS * FLOOR_BAND_WIDTH_SCALE * SAVE_POINT_EFFECT_SCALE
    local scale = radius / drawn_radius
    enemy_effects.set_effect_scale(ring.instance, scale, ring.height, scale)
end

local function start_floor_ring(color, x, y, z, radius, height)
    if not floor_ring_color_is_ready(color) then
        return nil
    end
    local instance = enemy_effects.spawn_effect_at_position(color.effect_set, STEP_ONTO_SAVE_POINT_EFFECT, x, y, z)
    if instance == 0 then
        return nil
    end
    local ring = {}
    ring.instance = instance
    ring.slot_handle = enemy_effects.effect_slot_handle(instance)
    ring.height = height
    set_ring_scale(ring, radius)
    return ring
end

local function floor_ring_is_alive(ring)
    return enemy_effects.effect_is_alive(ring.instance, ring.slot_handle)
end

local function move_floor_ring(ring, x, y, z)
    if not floor_ring_is_alive(ring) then
        return
    end
    enemy_effects.set_effect_position(ring.instance, x, y, z)
end

local function set_floor_ring_radius(ring, radius)
    if not floor_ring_is_alive(ring) then
        return
    end
    set_ring_scale(ring, radius)
end

local function stop_floor_ring(ring)
    enemy_effects.stop_effect(ring.instance, ring.slot_handle)
end

return {
    floor_ring_color = floor_ring_color,
    start_floor_ring = start_floor_ring,
    floor_ring_is_alive = floor_ring_is_alive,
    move_floor_ring = move_floor_ring,
    set_floor_ring_radius = set_floor_ring_radius,
    stop_floor_ring = stop_floor_ring,
}
