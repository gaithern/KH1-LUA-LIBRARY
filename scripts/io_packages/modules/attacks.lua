---@diagnostic disable: undefined-global

local native = require("helpers.native")
local actors = require("modules.actors")

local RECORD_SIZE = 0x70
local INTEGER = "integer"
local FLOAT = "float"

local RECORD_FIELDS = {
    stat_source = { offset = 0x00, kind = INTEGER },
    element = { offset = 0x04, kind = INTEGER },
    reaction_vs_party = { offset = 0x08, kind = INTEGER },
    reaction_vs_enemies = { offset = 0x0C, kind = INTEGER },
    bone = { offset = 0x10, kind = INTEGER },
    power_vs_party = { offset = 0x14, kind = INTEGER },
    crit_chance = { offset = 0x18, kind = INTEGER },
    crit_bonus = { offset = 0x1C, kind = INTEGER },
    min_damage_vs_party = { offset = 0x20, kind = INTEGER },
    max_damage_vs_party = { offset = 0x24, kind = INTEGER },
    hit_effect = { offset = 0x28, kind = INTEGER },
    mp_cost = { offset = 0x30, kind = INTEGER },
    flags = { offset = 0x34, kind = INTEGER },
    clash = { offset = 0x38, kind = INTEGER },
    priority = { offset = 0x3C, kind = INTEGER },
    clash_motion = { offset = 0x40, kind = INTEGER },
    power_vs_enemies = { offset = 0x48, kind = INTEGER },
    min_damage_vs_enemies = { offset = 0x4C, kind = INTEGER },
    max_damage_vs_enemies = { offset = 0x50, kind = INTEGER },
    bone_segment_start = { offset = 0x54, kind = FLOAT },
    bone_segment_end = { offset = 0x58, kind = FLOAT },
    unknown_0x64 = { offset = 0x64, kind = FLOAT },
    attack_id = { offset = 0x6C, kind = INTEGER },
}

local STAT_SOURCE_OWNER_STRENGTH = 0
local STAT_SOURCE_NO_DAMAGE = 2
local REACTION_NONE = 1
local REACTION_PUSH = 2
local REACTION_FLINCH = 3
local REACTION_KNOCK_DOWN = 4
local REACTION_BLOW_AWAY = 5
local FREE_STANDING_BONE = -1
local NO_HIT_EFFECT = -1

local ATTACK_FLAGS = 0x00
local ATTACK_POSITION = 0x10
local ATTACK_OWNER_HANDLE = 0x34
local ATTACK_TEAM_BITS = 0x3000
local ATTACK_TEAM_SHIFT = 12
local AIM_AT_POSITION = 0x40
local NO_HIT_BIT = 0
local NO_OWNER_HANDLE = 0

local HIT_RECORD_DAMAGE = 0x08

local SHAPE_KEY = "kh1_attack_shape"
local SHAPE_SIZE = 0x20
local SHAPE_TYPE = 0x00
local SHAPE_RADIUS = 0x04
local SHAPE_HEIGHT = 0x08
local SHAPE_POSITION = 0x10
local CYLINDER = 2

local LOW_32_BITS = 0xFFFFFFFF

local shape = nil

local function write_record_field(record, field_name, value)
    local field = RECORD_FIELDS[field_name]
    if field == nil then
        return false
    end
    if field.kind == FLOAT then
        WriteFloat(record + field.offset, value, true)
    else
        WriteInt(record + field.offset, value, true)
    end
    return true
end

local function attack_record(name, fields)
    local record = native.persistent_block("kh1_attack_record_" .. name, RECORD_SIZE)
    if record == 0 then
        return 0, "could not open the attack record"
    end
    for offset = 0, RECORD_SIZE - 4, 4 do
        WriteInt(record + offset, 0, true)
    end
    for field_name, value in pairs(fields) do
        if not write_record_field(record, field_name, value) then
            return 0, "unknown attack record field " .. tostring(field_name)
        end
    end
    return record, nil
end

local function build_attack(owner, record)
    local _, attack = native.call_function(fnc_build_hit_context, owner, NO_HIT_BIT, record)
    if attack == nil then
        return 0
    end
    return attack
end

local function place_attack(attack, x, y, z)
    local flags = ReadInt(attack + ATTACK_FLAGS, true)
    WriteInt(attack + ATTACK_FLAGS, flags | AIM_AT_POSITION, true)
    WriteFloat(attack + ATTACK_POSITION, x, true)
    WriteFloat(attack + ATTACK_POSITION + 4, y, true)
    WriteFloat(attack + ATTACK_POSITION + 8, z, true)
    WriteFloat(attack + ATTACK_POSITION + 12, 1.0, true)
end

local function remove_owner(attack)
    WriteInt(attack + ATTACK_OWNER_HANDLE, NO_OWNER_HANDLE, true)
end

local function set_attack_team(attack, team)
    local flags = ReadInt(attack + ATTACK_FLAGS, true)
    flags = flags & ~ATTACK_TEAM_BITS
    flags = flags | (team << ATTACK_TEAM_SHIFT)
    WriteInt(attack + ATTACK_FLAGS, flags, true)
end

local function hit_actor(attack, actor)
    local _, hit_record = native.call_function(fnc_apply_attack_to_actor, attack, actor)
    if hit_record == nil then
        return 0
    end
    return hit_record
end

local function hit_damage(hit_record)
    return ReadInt(hit_record + HIT_RECORD_DAMAGE, true)
end

local function set_hit_damage(hit_record, damage)
    WriteInt(hit_record + HIT_RECORD_DAMAGE, damage, true)
end

local function open_shape()
    if shape == nil then
        local block = native.persistent_block(SHAPE_KEY, SHAPE_SIZE)
        if block ~= 0 then
            shape = block
        end
    end
    return shape ~= nil
end

local function write_cylinder(center_x, center_y, center_z, radius, height)
    WriteInt(shape + SHAPE_TYPE, CYLINDER, true)
    WriteFloat(shape + SHAPE_RADIUS, radius, true)
    WriteFloat(shape + SHAPE_HEIGHT, height, true)
    WriteFloat(shape + SHAPE_HEIGHT + 4, 0.0, true)
    WriteFloat(shape + SHAPE_POSITION, center_x, true)
    WriteFloat(shape + SHAPE_POSITION + 4, center_y, true)
    WriteFloat(shape + SHAPE_POSITION + 8, center_z, true)
    WriteFloat(shape + SHAPE_POSITION + 12, 1.0, true)
end

local function cylinder_touches(actor)
    local _, overlapping = native.call_function(fnc_shape_overlaps_actor_body, shape, actor, 0)
    return overlapping & LOW_32_BITS ~= 0
end

local function party_members_in_cylinder(center_x, center_y, center_z, radius, height)
    local found = {}
    if not open_shape() then
        return found
    end
    write_cylinder(center_x, center_y, center_z, radius, height)
    actors.for_each_live_actor(function(actor)
        if actors.is_party_member(actor) and cylinder_touches(actor) then
            table.insert(found, actor)
        end
    end)
    return found
end

return {
    STAT_SOURCE_OWNER_STRENGTH = STAT_SOURCE_OWNER_STRENGTH,
    STAT_SOURCE_NO_DAMAGE = STAT_SOURCE_NO_DAMAGE,
    REACTION_NONE = REACTION_NONE,
    REACTION_PUSH = REACTION_PUSH,
    REACTION_FLINCH = REACTION_FLINCH,
    REACTION_KNOCK_DOWN = REACTION_KNOCK_DOWN,
    REACTION_BLOW_AWAY = REACTION_BLOW_AWAY,
    FREE_STANDING_BONE = FREE_STANDING_BONE,
    NO_HIT_EFFECT = NO_HIT_EFFECT,
    attack_record = attack_record,
    build_attack = build_attack,
    place_attack = place_attack,
    remove_owner = remove_owner,
    set_attack_team = set_attack_team,
    hit_actor = hit_actor,
    hit_damage = hit_damage,
    set_hit_damage = set_hit_damage,
    party_members_in_cylinder = party_members_in_cylinder,
}
