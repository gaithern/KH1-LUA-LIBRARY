---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local resource_handles = require("helpers.resource_handles")
local unflinching = require("modules.unflinching")

local ACTOR_POSITION = 0x10
local ACTOR_SCALE = 0x40
local ACTOR_STATS = 0x6C
local ACTOR_SCRIPT = 0x144
local ACTOR_STATE = 0x374
local ACTOR_BODY_PARTS_OFF = 0x3A4
local ACTOR_FALL_SPEED = 0x3C4
local TEAM_MASK = 0x60
local TEAM_OF_SORA = 0x20
local ALL_PARTS_OFF = 0xFFFFFFFF
local STATS_HP = 0x3C
local STATS_MAX_HP = 0x40
local SCRIPT_VARIABLES = 0x30
local HIT_RECORD_ATTACKER = 0x04

local CAULDRON_SIZE = 3.0
local CAULDRON_DEPTH = 200
local CAULDRON_HP = 100

local URSULA_FIRST_SPELL = 132
local URSULA_SECOND_SPELL = 136
local LAST_PART_OF_A_SPELL = 3

local POINTS_FOR_DAMAGE_TYPE = {
    [2] = 1,
    [3] = 2,
    [4] = 3,
    [8] = 4,
    [9] = 4,
    [11] = 2,
}
local POINTS_WHEN_A_SPELL_BEGINS = 4
local POINTS_WHEN_A_SPELL_GROWS = 6
local POINTS_TO_BUBBLE = 5
local POINTS_TO_BOIL = 20
local POINTS_TO_ERUPT = 40

local CALM = 0
local BUBBLING = 1
local BOILING = 2

local MESSAGE_CAULDRON_BUBBLES = 0x1BBC
local MESSAGE_CAULDRON_BOILS = 0x1C20
local MESSAGE_SMALL_SPLASH = 0x1C84
local MESSAGE_BIG_SPLASH = 0x1C8E
local MESSAGE_EEL_HELPS = 0x1CE8
local MESSAGE_CAULDRON_ERUPTS = 0x1DB0
local MESSAGE_ERUPTION_ENDS = 0x1E14

local TIME_CLOSED_AFTER_FIRST_SPELL = 300
local TIME_CLOSED_AFTER_SECOND_SPELL = 240
local TIME_CLOSED_AFTER_ERUPTION = 300
local TIME_OF_ERUPTION = 100
local CHANCE_OF_EACH_EEL = 0.3

local function log(message)
    native.log_debug("[boss_cauldron] " .. message)
end

local function new_cauldron()
    return {
        points = 0,
        points_of_last_hit = 0,
        heat = CALM,
        time_closed = 0,
        time_until_eruption_ends = 0,
        first_spell = 0,
        second_spell = 0,
    }
end

local function hold_cauldron(actor, arena_center)
    WriteFloat(actor + ACTOR_POSITION, arena_center.x)
    WriteFloat(actor + ACTOR_POSITION + 4, arena_center.y + CAULDRON_DEPTH)
    WriteFloat(actor + ACTOR_POSITION + 8, arena_center.z)
    WriteFloat(actor + ACTOR_SCALE, CAULDRON_SIZE)
    WriteFloat(actor + ACTOR_SCALE + 4, CAULDRON_SIZE)
    WriteFloat(actor + ACTOR_SCALE + 8, CAULDRON_SIZE)
    WriteFloat(actor + ACTOR_FALL_SPEED, 0)
    memory.write_unsigned_32(actor + ACTOR_BODY_PARTS_OFF, ALL_PARTS_OFF)
    local stats = resource_handles.resolve(memory.read_unsigned_32(actor + ACTOR_STATS))
    if stats ~= 0 then
        WriteInt(stats + STATS_HP, CAULDRON_HP, true)
        WriteInt(stats + STATS_MAX_HP, CAULDRON_HP, true)
    end
end

local function was_hit_by_soras_side(hit_record)
    local attacker_handle = memory.read_unsigned_32(hit_record + HIT_RECORD_ATTACKER, true)
    local attacker = resource_handles.resolve(attacker_handle)
    if attacker == 0 then
        return false
    end
    local state = memory.read_unsigned_32(attacker + ACTOR_STATE, true)
    return state & TEAM_MASK == TEAM_OF_SORA
end

local function remember_hit(cauldron, hit_record)
    if cauldron.time_closed > 0 then
        return
    end
    local points = POINTS_FOR_DAMAGE_TYPE[unflinching.damage_type_of(hit_record)]
    if points == nil then
        return
    end
    if was_hit_by_soras_side(hit_record) then
        cauldron.points_of_last_hit = points
    end
end

local function send_message(cauldron_actor, receiver, message)
    if receiver == nil then
        return
    end
    native.call_function(fnc_send_actor_message, BASE_ADDR + receiver, BASE_ADDR + cauldron_actor, message)
end

local function send_message_to_all(fighters, message)
    send_message(fighters.cauldron, fighters.ursula, message)
    send_message(fighters.cauldron, fighters.first_eel, message)
    send_message(fighters.cauldron, fighters.second_eel, message)
end

local function read_spells(ursula)
    local script = resource_handles.resolve(memory.read_unsigned_32(ursula + ACTOR_SCRIPT))
    if script == 0 then
        return 0, 0
    end
    local variables = ReadLong(script + SCRIPT_VARIABLES, true)
    if variables == 0 then
        return 0, 0
    end
    local first_spell = ReadInt(variables + URSULA_FIRST_SPELL, true)
    local second_spell = ReadInt(variables + URSULA_SECOND_SPELL, true)
    return first_spell, second_spell
end

local function close_cauldron(cauldron, time_closed)
    cauldron.time_closed = time_closed
    cauldron.heat = CALM
end

local function follow_spells(cauldron, ursula)
    local first_spell, second_spell = read_spells(ursula)
    if cauldron.first_spell >= LAST_PART_OF_A_SPELL and first_spell == 0 then
        close_cauldron(cauldron, TIME_CLOSED_AFTER_FIRST_SPELL)
    end
    if cauldron.second_spell >= LAST_PART_OF_A_SPELL and second_spell == 0 then
        close_cauldron(cauldron, TIME_CLOSED_AFTER_SECOND_SPELL)
    end
    cauldron.first_spell = first_spell
    cauldron.second_spell = second_spell
end

local function count_points_for_spells(cauldron)
    if cauldron.first_spell == 1 or cauldron.second_spell == 1 then
        return POINTS_WHEN_A_SPELL_BEGINS
    end
    if cauldron.first_spell > 1 or cauldron.second_spell > 1 then
        return POINTS_WHEN_A_SPELL_GROWS
    end
    return 0
end

local function erupt(cauldron, fighters)
    cauldron.points = 0
    cauldron.first_spell = 0
    cauldron.second_spell = 0
    close_cauldron(cauldron, TIME_CLOSED_AFTER_ERUPTION)
    cauldron.time_until_eruption_ends = TIME_OF_ERUPTION
    send_message_to_all(fighters, MESSAGE_CAULDRON_ERUPTS)
    log("the cauldron erupts")
end

local function call_an_eel(fighters)
    local chance = math.random()
    if chance < CHANCE_OF_EACH_EEL then
        send_message(fighters.cauldron, fighters.first_eel, MESSAGE_EEL_HELPS)
    elseif chance > 1 - CHANCE_OF_EACH_EEL then
        send_message(fighters.cauldron, fighters.second_eel, MESSAGE_EEL_HELPS)
    end
end

local function heat_up(cauldron, fighters)
    if cauldron.points >= POINTS_TO_BOIL then
        send_message(fighters.cauldron, fighters.ursula, MESSAGE_BIG_SPLASH)
    else
        send_message(fighters.cauldron, fighters.ursula, MESSAGE_SMALL_SPLASH)
    end
    call_an_eel(fighters)
    if cauldron.points >= POINTS_TO_BOIL and cauldron.heat ~= BOILING then
        cauldron.heat = BOILING
        send_message(fighters.cauldron, fighters.ursula, MESSAGE_CAULDRON_BOILS)
    elseif cauldron.points >= POINTS_TO_BUBBLE and cauldron.heat == CALM then
        cauldron.heat = BUBBLING
        send_message(fighters.cauldron, fighters.ursula, MESSAGE_CAULDRON_BUBBLES)
    end
end

local function count_last_hit(cauldron, fighters)
    if cauldron.points_of_last_hit == 0 then
        return
    end
    cauldron.points = cauldron.points + cauldron.points_of_last_hit + count_points_for_spells(cauldron)
    cauldron.points_of_last_hit = 0
    log("the cauldron has " .. cauldron.points .. " points")
    if cauldron.points >= POINTS_TO_ERUPT then
        erupt(cauldron, fighters)
    else
        heat_up(cauldron, fighters)
    end
end

local function pass_time(cauldron, fighters)
    local time_passed = ReadFloat(textSpeed)
    cauldron.time_closed = math.max(cauldron.time_closed - time_passed, 0)
    if cauldron.time_until_eruption_ends == 0 then
        return
    end
    cauldron.time_until_eruption_ends = math.max(cauldron.time_until_eruption_ends - time_passed, 0)
    if cauldron.time_until_eruption_ends == 0 then
        send_message_to_all(fighters, MESSAGE_ERUPTION_ENDS)
        log("the eruption ends")
    end
end

local function update_cauldron(cauldron, fighters)
    pass_time(cauldron, fighters)
    follow_spells(cauldron, fighters.ursula)
    count_last_hit(cauldron, fighters)
end

return {
    new_cauldron = new_cauldron,
    hold_cauldron = hold_cauldron,
    remember_hit = remember_hit,
    update_cauldron = update_cauldron,
}
