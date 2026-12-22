---@diagnostic disable: undefined-global

local native = require("helpers.native")

local ACTOR_FLAGS = 0x00
local ACTOR_KIND = 0x06
local ACTOR_POSITION = 0x10
local ACTOR_MOVE_DIRECTION = 0x20
local ACTOR_MOVE_SPEED = 0x2C
local ACTOR_STATS_HANDLE = 0x6C
local ACTOR_MOVE_STATE = 0x70
local ACTOR_PUSH = 0x120
local ACTOR_PLACEMENT_RECORD_HANDLE = 0x130
local ACTOR_MOTION_SPEED = 0x284
local ACTOR_FLOOR_FACE = 0x2DC
local ACTOR_FLOOR_POINT = 0x320
local ACTOR_TEAM_BITS = 0x374
local ACTOR_DISABLED_BODY_PARTS = 0x3A4
local ACTOR_HELD_STILL_MASK = 0x444

local ACTOR_KIND_AI = 3
local NOT_TARGETABLE = 0x200
local ALIVE_BIT = 1
local DYING_BIT = 2
local TEAM_SHIFT = 5
local TEAM_MASK = 3
local PARTY_TEAM = 1
local ENEMY_TEAM = 2
local MOVE_STATE_GROUND = 0
local NO_FLOOR = 0xFFFF
local ALL_BODY_PARTS = 0x7FFFFFFF
local HELD_STILL_BIT = 1
local NORMAL_MOTION_SPEED = 1.0
local STOPPED_MOTION_SPEED = 0.0

local RECORD_WAVE = 0x48
local RECORD_CHARACTER_ID = 0x4C
local RECORD_ENCOUNTER_GROUP = 0x58
local RECORD_NAME = 0x68
local RECORD_NAME_LENGTH = 16

local STATS_HP = 0x3C
local STATS_MAX_HP = 0x40
local STATS_TAG = 0x70
local STATS_RESISTANCES = 0x78

local NO_RESISTANCE = 1.0
local LOW_32_BITS = 0xFFFFFFFF

local ELEMENT_PHYSICAL = 1
local ELEMENT_FIRE = 2
local ELEMENT_BLIZZARD = 3
local ELEMENT_THUNDER = 4
local ELEMENT_DARK = 5
local ELEMENT_PERCENT_HP = 8
local ELEMENT_STOP = 9

local function resolve(handle)
    if handle == 0 then
        return 0
    end
    local _, address = native.call_function(fnc_resolve_resource_handle, handle)
    if address == nil then
        return 0
    end
    return address
end

local function for_each_live_actor(action)
    local _, actor = native.call_function(fnc_iterate_live_entities, 0)
    while actor ~= nil and actor ~= 0 do
        action(actor)
        local _, next_actor = native.call_function(fnc_iterate_live_entities, actor)
        actor = next_actor
    end
end

local function is_live_actor(wanted_actor)
    local found = false
    for_each_live_actor(function(actor)
        if actor == wanted_actor then
            found = true
        end
    end)
    return found
end

local function stats_of(actor)
    return resolve(ReadInt(actor + ACTOR_STATS_HANDLE, true) & LOW_32_BITS)
end

local function hp_of(actor)
    local stats = stats_of(actor)
    if stats == 0 then
        return 0
    end
    return ReadInt(stats + STATS_HP, true)
end

local function max_hp_of(actor)
    local stats = stats_of(actor)
    if stats == 0 then
        return 0
    end
    return ReadInt(stats + STATS_MAX_HP, true)
end

local function heal_actor(actor, amount)
    local stats = stats_of(actor)
    if stats == 0 then
        return
    end
    local hp = ReadInt(stats + STATS_HP, true)
    if hp <= 0 then
        return
    end
    local max_hp = ReadInt(stats + STATS_MAX_HP, true)
    local new_hp = hp + amount
    if new_hp > max_hp then
        new_hp = max_hp
    end
    if new_hp > hp then
        WriteInt(stats + STATS_HP, new_hp, true)
    end
end

local function set_max_hp(actor, new_max_hp)
    local stats = stats_of(actor)
    if stats == 0 then
        return
    end
    local max_hp = ReadInt(stats + STATS_MAX_HP, true)
    local hp = ReadInt(stats + STATS_HP, true) + (new_max_hp - max_hp)
    WriteInt(stats + STATS_MAX_HP, new_max_hp, true)
    WriteInt(stats + STATS_HP, hp, true)
end

local function multiply_max_hp(actor, multiplier)
    local stats = stats_of(actor)
    if stats == 0 then
        return
    end
    local max_hp = ReadInt(stats + STATS_MAX_HP, true)
    set_max_hp(actor, max_hp * multiplier)
end

local function actor_tag_of(actor)
    local stats = stats_of(actor)
    if stats == 0 then
        return 0
    end
    return ReadInt(stats + STATS_TAG, true)
end

local function set_actor_tag(actor, tag)
    local stats = stats_of(actor)
    if stats == 0 then
        return false
    end
    WriteInt(stats + STATS_TAG, tag, true)
    return true
end

local function actor_resistance(actor, element)
    local stats = stats_of(actor)
    if stats == 0 then
        return NO_RESISTANCE
    end
    return ReadFloat(stats + STATS_RESISTANCES + element * 4, true)
end

local function set_actor_resistance(actor, element, multiplier)
    local stats = stats_of(actor)
    if stats == 0 then
        return
    end
    WriteFloat(stats + STATS_RESISTANCES + element * 4, multiplier, true)
end

local function team_of(actor)
    local team_bits = ReadInt(actor + ACTOR_TEAM_BITS, true)
    return (team_bits >> TEAM_SHIFT) & TEAM_MASK
end

local function is_enemy(actor)
    if ReadByte(actor + ACTOR_KIND, true) ~= ACTOR_KIND_AI then
        return false
    end
    return team_of(actor) == ENEMY_TEAM
end

local function is_party_member(actor)
    if ReadInt(actor + ACTOR_FLAGS, true) & NOT_TARGETABLE ~= 0 then
        return false
    end
    local team_bits = ReadInt(actor + ACTOR_TEAM_BITS, true)
    if team_bits & ALIVE_BIT == 0 then
        return false
    end
    if team_bits & DYING_BIT ~= 0 then
        return false
    end
    return team_of(actor) == PARTY_TEAM
end

local function placement_record_of(actor)
    return resolve(ReadInt(actor + ACTOR_PLACEMENT_RECORD_HANDLE, true) & LOW_32_BITS)
end

local function character_id_of(actor)
    local record = placement_record_of(actor)
    if record == 0 then
        return nil
    end
    return ReadShort(record + RECORD_CHARACTER_ID, true)
end

local function encounter_group_of(actor)
    local record = placement_record_of(actor)
    if record == 0 then
        return nil
    end
    return ReadByte(record + RECORD_ENCOUNTER_GROUP, true)
end

local function wave_of(actor)
    local record = placement_record_of(actor)
    if record == 0 then
        return nil
    end
    return ReadShort(record + RECORD_WAVE, true)
end

local function placement_name_of(actor)
    local record = placement_record_of(actor)
    if record == 0 then
        return nil
    end
    local characters = {}
    for index = 0, RECORD_NAME_LENGTH - 1 do
        local byte = ReadByte(record + RECORD_NAME + index, true)
        if byte == 0 then
            break
        end
        characters[#characters + 1] = string.char(byte)
    end
    return table.concat(characters)
end

local function actor_position(actor)
    local x = ReadFloat(actor + ACTOR_POSITION, true)
    local y = ReadFloat(actor + ACTOR_POSITION + 4, true)
    local z = ReadFloat(actor + ACTOR_POSITION + 8, true)
    return x, y, z
end

local function distance_between(first_actor, second_actor)
    local first_x, first_y, first_z = actor_position(first_actor)
    local second_x, second_y, second_z = actor_position(second_actor)
    local distance_x = first_x - second_x
    local distance_y = first_y - second_y
    local distance_z = first_z - second_z
    return math.sqrt(distance_x * distance_x + distance_y * distance_y + distance_z * distance_z)
end

local function actor_is_on_ground(actor)
    return ReadInt(actor + ACTOR_MOVE_STATE, true) == MOVE_STATE_GROUND
end

local function ground_height_under(actor)
    local actor_height = ReadFloat(actor + ACTOR_POSITION + 4, true)
    if actor_is_on_ground(actor) then
        return actor_height
    end
    local floor_face = ReadShort(actor + ACTOR_FLOOR_FACE, true) & NO_FLOOR
    if floor_face == NO_FLOOR then
        return actor_height
    end
    return ReadFloat(actor + ACTOR_FLOOR_POINT + 4, true)
end

local function push_actor(actor, push_x, push_y, push_z)
    WriteFloat(actor + ACTOR_PUSH, push_x, true)
    WriteFloat(actor + ACTOR_PUSH + 4, push_y, true)
    WriteFloat(actor + ACTOR_PUSH + 8, push_z, true)
end

local function add_ground_speed(actor, speed_part)
    if not actor_is_on_ground(actor) then
        return
    end
    local speed = ReadFloat(actor + ACTOR_MOVE_SPEED, true)
    if speed <= 0.0 then
        return
    end
    local extra_distance = speed * speed_part * ReadFloat(textSpeed)
    local direction_x = ReadFloat(actor + ACTOR_MOVE_DIRECTION, true)
    local direction_z = ReadFloat(actor + ACTOR_MOVE_DIRECTION + 8, true)
    push_actor(actor, direction_x * extra_distance, 0.0, direction_z * extra_distance)
end

local function set_actor_motion_speed(actor, speed)
    WriteFloat(actor + ACTOR_MOTION_SPEED, speed, true)
end

local function hold_actor_still(actor)
    local mask = ReadInt(actor + ACTOR_HELD_STILL_MASK, true)
    WriteInt(actor + ACTOR_HELD_STILL_MASK, mask | HELD_STILL_BIT, true)
    set_actor_motion_speed(actor, STOPPED_MOTION_SPEED)
end

local function let_actor_go(actor)
    local mask = ReadInt(actor + ACTOR_HELD_STILL_MASK, true)
    WriteInt(actor + ACTOR_HELD_STILL_MASK, mask & ~HELD_STILL_BIT, true)
    set_actor_motion_speed(actor, NORMAL_MOTION_SPEED)
end

local function disable_actor_body_collision(actor)
    WriteInt(actor + ACTOR_DISABLED_BODY_PARTS, ALL_BODY_PARTS, true)
end

return {
    ELEMENT_PHYSICAL = ELEMENT_PHYSICAL,
    ELEMENT_FIRE = ELEMENT_FIRE,
    ELEMENT_BLIZZARD = ELEMENT_BLIZZARD,
    ELEMENT_THUNDER = ELEMENT_THUNDER,
    ELEMENT_DARK = ELEMENT_DARK,
    ELEMENT_PERCENT_HP = ELEMENT_PERCENT_HP,
    ELEMENT_STOP = ELEMENT_STOP,
    PARTY_TEAM = PARTY_TEAM,
    ENEMY_TEAM = ENEMY_TEAM,
    for_each_live_actor = for_each_live_actor,
    is_live_actor = is_live_actor,
    stats_of = stats_of,
    hp_of = hp_of,
    max_hp_of = max_hp_of,
    heal_actor = heal_actor,
    set_max_hp = set_max_hp,
    multiply_max_hp = multiply_max_hp,
    actor_tag_of = actor_tag_of,
    set_actor_tag = set_actor_tag,
    actor_resistance = actor_resistance,
    set_actor_resistance = set_actor_resistance,
    team_of = team_of,
    is_enemy = is_enemy,
    is_party_member = is_party_member,
    character_id_of = character_id_of,
    placement_record_of = placement_record_of,
    encounter_group_of = encounter_group_of,
    wave_of = wave_of,
    placement_name_of = placement_name_of,
    actor_position = actor_position,
    distance_between = distance_between,
    actor_is_on_ground = actor_is_on_ground,
    ground_height_under = ground_height_under,
    push_actor = push_actor,
    add_ground_speed = add_ground_speed,
    set_actor_motion_speed = set_actor_motion_speed,
    hold_actor_still = hold_actor_still,
    let_actor_go = let_actor_go,
    disable_actor_body_collision = disable_actor_body_collision,
}
