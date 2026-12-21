---@diagnostic disable: undefined-global

local ACTOR_SCALE = 0x40
local ACTOR_COLOR = 0xA0
local ACTOR_ALPHA = 0xAC
local ACTOR_ROOM_LIGHT_COLOR = 0x370

local RED = 0
local GREEN = 1
local BLUE = 2
local NORMAL_LIGHT = 128
local BRIGHTEST_COLOR = 255
local NORMAL_TINT = 1.0

local function set_tint_channel(actor, channel, strength)
    local room_light = ReadByte(actor + ACTOR_ROOM_LIGHT_COLOR + channel, true)
    if room_light < NORMAL_LIGHT then
        room_light = NORMAL_LIGHT
    end
    local strongest = BRIGHTEST_COLOR / room_light
    if strength > strongest then
        strength = strongest
    end
    WriteFloat(actor + ACTOR_COLOR + channel * 4, strength, true)
end

local function set_actor_tint(actor, red, green, blue)
    set_tint_channel(actor, RED, red)
    set_tint_channel(actor, GREEN, green)
    set_tint_channel(actor, BLUE, blue)
end

local function clear_actor_tint(actor)
    set_actor_tint(actor, NORMAL_TINT, NORMAL_TINT, NORMAL_TINT)
end

local function pulse_strength(normal, target, depth)
    return normal + (target - normal) * depth
end

local function pulse_actor_tint(actor, frames_passed, pulse_frames, red, green, blue)
    local angle = 2.0 * math.pi * frames_passed / pulse_frames
    local depth = (1.0 - math.cos(angle)) / 2.0
    local pulse_red = pulse_strength(NORMAL_TINT, red, depth)
    local pulse_green = pulse_strength(NORMAL_TINT, green, depth)
    local pulse_blue = pulse_strength(NORMAL_TINT, blue, depth)
    set_actor_tint(actor, pulse_red, pulse_green, pulse_blue)
end

local function set_actor_size(actor, size)
    WriteFloat(actor + ACTOR_SCALE, size, true)
    WriteFloat(actor + ACTOR_SCALE + 4, size, true)
    WriteFloat(actor + ACTOR_SCALE + 8, size, true)
end

local function set_actor_alpha(actor, alpha)
    WriteFloat(actor + ACTOR_ALPHA, alpha, true)
end

return {
    set_actor_tint = set_actor_tint,
    clear_actor_tint = clear_actor_tint,
    pulse_actor_tint = pulse_actor_tint,
    set_actor_size = set_actor_size,
    set_actor_alpha = set_actor_alpha,
}
