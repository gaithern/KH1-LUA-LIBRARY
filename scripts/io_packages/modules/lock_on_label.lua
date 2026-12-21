---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local khscii = require("helpers.khscii")
local call_redirect = require("helpers.call_redirect")

cffi.cdef[[
    typedef void (*LockOnLabelDrawCursor)(void);
]]

local CORNER_SIZE = 0x10
local TOP_LEFT_X = 0
local TOP_LEFT_Y = 4
local BOTTOM_RIGHT_X = 3 * CORNER_SIZE
local BOTTOM_RIGHT_Y = 3 * CORNER_SIZE + 4
local UNITS_PER_PIXEL = 16
local SCREEN_LEFT = 0x700
local SCREEN_TOP = 0x740
local NOT_DRAWN = 0

local TEXT_SIZE_CODE = 0x0C
local TEXT_HEIGHT = 14
local TEXT_GAP = 4
local SHADOW_OFFSET = 1
local SHADOW_COLOR = 0x80000000
local MAXIMUM_TEXT_LENGTH = 32
local DRAW_TEXT_MODE = 1

local LOW_32_BITS = 0xFFFFFFFF
local LOGGED_ERROR_LIMIT = 3

local label_of_actor = nil
local original_draw_cursor = nil
local text_buffer = nil
local error_count = 0

local function log(message)
    native.log_debug("[lock_on_label] " .. message)
end

local function encode_text(text)
    if text_buffer == nil then
        text_buffer = cffi.new("uint8_t[?]", MAXIMUM_TEXT_LENGTH + 3)
    end
    local characters = khscii.GetKHSCII(string.sub(text, 1, MAXIMUM_TEXT_LENGTH))
    text_buffer[0] = TEXT_SIZE_CODE
    text_buffer[1] = TEXT_HEIGHT
    for i = 1, #characters do
        text_buffer[i + 1] = characters[i]
    end
    return cffi.tonumber(cffi.cast("uintptr_t", text_buffer))
end

local function draw_text(encoded_text, x, y, color)
    local packet = ReadLong(g_pHudPacket)
    local screen_x = x & LOW_32_BITS
    local screen_y = y & LOW_32_BITS
    local _, packet_end = native.call_function(fnc_queue_hud_text, packet, DRAW_TEXT_MODE, color, screen_x, screen_y, encoded_text)
    WriteLong(g_pHudPacket, packet_end)
    native.call_function(fnc_run_hud_text_packet, packet)
end

local function cursor_right_edge()
    local corner = ReadInt(g_LockCursorCorners + BOTTOM_RIGHT_X)
    return corner // UNITS_PER_PIXEL - SCREEN_LEFT
end

local function cursor_middle_height()
    local top = ReadInt(g_LockCursorCorners + TOP_LEFT_Y)
    local bottom = ReadInt(g_LockCursorCorners + BOTTOM_RIGHT_Y)
    local middle = (top + bottom) // 2
    return middle // UNITS_PER_PIXEL - SCREEN_TOP
end

local function locked_actor()
    local handle = ReadInt(g_dwLockTargetHandle) & LOW_32_BITS
    if handle == 0 then
        return 0
    end
    local _, actor = native.call_function(fnc_resolve_resource_handle, handle)
    return actor
end

local function draw_label()
    if ReadInt(g_LockCursorCorners + TOP_LEFT_X) == NOT_DRAWN then
        return
    end
    if ReadFloat(g_fHudSpriteAlpha) == 0 then
        return
    end
    local actor = locked_actor()
    if actor == 0 then
        return
    end
    local text, color = label_of_actor(actor)
    if text == nil then
        return
    end
    local encoded_text = encode_text(text)
    local x = cursor_right_edge() + TEXT_GAP
    local y = cursor_middle_height() - TEXT_HEIGHT // 2
    draw_text(encoded_text, x + SHADOW_OFFSET, y + SHADOW_OFFSET, SHADOW_COLOR)
    draw_text(encoded_text, x, y, color)
end

local function draw_cursor_and_label()
    WriteInt(g_LockCursorCorners + TOP_LEFT_X, NOT_DRAWN)
    original_draw_cursor()
    local ok, problem = pcall(draw_label)
    if not ok then
        error_count = error_count + 1
        if error_count <= LOGGED_ERROR_LIMIT then
            log("could not draw the label: " .. tostring(problem))
        end
    end
end

local function start_lock_on_labels(get_label)
    if fnc_draw_lock_cursor == nil then
        return false, "this game version is missing the lock-on cursor addresses"
    end
    label_of_actor = get_label
    original_draw_cursor = cffi.cast("LockOnLabelDrawCursor", BASE_ADDR + fnc_draw_lock_cursor)
    if not call_redirect.redirect_call(fnc_task_hud_lockon_cursor_call_draw, fnc_draw_lock_cursor, "LockOnLabelDrawCursor", draw_cursor_and_label) then
        return false, "could not redirect the lock-on cursor call"
    end
    return true, nil
end

return {
    start_lock_on_labels = start_lock_on_labels,
}
