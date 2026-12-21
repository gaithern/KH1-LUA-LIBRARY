---@diagnostic disable: undefined-global

local cffi = require("cffi")
local call_redirect = require("helpers.call_redirect")

cffi.cdef[[
    typedef void (*CommandMenuFillTop)(void);
]]

local TOP_MENU_GREYED_BITS = 0x04
local TOP_MENU_BLOCKED_BITS = 0x08

local ATTACK_ENTRY = 0
local MAGIC_ENTRY = 1
local ITEMS_ENTRY = 2

local blocked_entries = {}
local original_fill_top = nil
local installed = false

local function entry_bit(entry)
    return 1 << entry
end

local function block_entry(entry)
    local greyed_bits = ReadInt(g_CommandMenus + TOP_MENU_GREYED_BITS)
    local blocked_bits = ReadInt(g_CommandMenus + TOP_MENU_BLOCKED_BITS)
    WriteInt(g_CommandMenus + TOP_MENU_GREYED_BITS, greyed_bits | entry_bit(entry))
    WriteInt(g_CommandMenus + TOP_MENU_BLOCKED_BITS, blocked_bits | entry_bit(entry))
end

local function fill_top_then_block()
    original_fill_top()
    for entry, blocked in pairs(blocked_entries) do
        if blocked then
            block_entry(entry)
        end
    end
end

local function install()
    if installed then
        return true, nil
    end
    if fnc_cmdmenu_fill_top == nil or fnc_command_menu_input_tick_call_fill == nil or g_CommandMenus == nil then
        return false, "this game version is missing the command menu addresses"
    end
    original_fill_top = cffi.cast("CommandMenuFillTop", BASE_ADDR + fnc_cmdmenu_fill_top)
    if not call_redirect.redirect_call(fnc_command_menu_input_tick_call_fill, fnc_cmdmenu_fill_top, "CommandMenuFillTop", fill_top_then_block) then
        return false, "could not redirect the command menu fill call"
    end
    installed = true
    return true, nil
end

local function set_command_blocked(entry, blocked)
    local ok, problem = install()
    if not ok then
        return false, problem
    end
    blocked_entries[entry] = blocked
    return true, nil
end

local function command_is_blocked(entry)
    return blocked_entries[entry] == true
end

return {
    ATTACK_ENTRY = ATTACK_ENTRY,
    MAGIC_ENTRY = MAGIC_ENTRY,
    ITEMS_ENTRY = ITEMS_ENTRY,
    set_command_blocked = set_command_blocked,
    command_is_blocked = command_is_blocked,
}
