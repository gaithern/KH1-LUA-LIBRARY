---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local call_redirect = require("helpers.call_redirect")
local sizes = require("modules.raised_limits.sizes")

local BLOCK_KEY = "extra_handle_windows"
local EXTRA_WINDOWS = sizes.handle_windows.raised - sizes.handle_windows.game
local WINDOW_TABLE_SIZE = EXTRA_WINDOWS * 8
local TAKE_CODE_OFFSET = WINDOW_TABLE_SIZE
local CHOOSE_CODE_OFFSET = WINDOW_TABLE_SIZE + 0x40
local BLOCK_SIZE = WINDOW_TABLE_SIZE + 0x80
local UNUSED_BYTE = 0xFF

local JUMP_OPCODE = 0xE9
local JUMP_SIZE = 5

local TABLE_IS_FULL_CODE = { 0xC1, 0xE0, 0x19, 0x41, 0x0B, 0xC1, 0x0F, 0xBA, 0xE8, 0x1F, 0xC3 }
local CHOOSE_TABLE_CODE = { 0x0F, 0xBA, 0xF3, 0x1F, 0x48, 0x8D, 0x15 }
local CHOOSE_TABLE_CODE_SIZE = 11
local READ_WINDOW_CODE = { 0x8B, 0xCB, 0x8B, 0xC3, 0x48, 0xC1, 0xE8, 0x19 }

local function log(message)
    native.log_debug("[handle_windows] " .. message)
end

local function has_bytes(address, expected_bytes)
    for position, expected_byte in ipairs(expected_bytes) do
        if ReadByte(address + position - 1) ~= expected_byte then
            return false
        end
    end
    return true
end

local function game_code_is_known()
    return has_bytes(handle_table_is_full_code, TABLE_IS_FULL_CODE)
        and has_bytes(handle_choose_table_code, CHOOSE_TABLE_CODE)
        and has_bytes(handle_choose_table_code + CHOOSE_TABLE_CODE_SIZE, READ_WINDOW_CODE)
end

local function jumps_to(code_address, destination)
    if ReadByte(code_address) ~= JUMP_OPCODE then
        return false
    end
    return call_redirect.call_target(code_address) == destination
end

local function windows_are_added()
    if handle_table_is_full_code == nil then
        return false
    end
    local slot = native.persistent_slot(BLOCK_KEY)
    if slot == 0 then
        return false
    end
    local block = native.read_slot(slot)
    if block == 0 then
        return false
    end
    return jumps_to(handle_table_is_full_code, block + TAKE_CODE_OFFSET)
        and jumps_to(handle_choose_table_code, block + CHOOSE_CODE_OFFSET)
end

local function append_bytes(code, bytes)
    for _, byte in ipairs(bytes) do
        table.insert(code, byte)
    end
end

local function append_distance(code, code_address, destination)
    local address_after_distance = code_address + #code + 4
    append_bytes(code, memory.to_bytes_32(destination - address_after_distance))
end

local function write_take_code(code_address, extra_table)
    local load_table_address = { 0x4C, 0x8D, 0x15 }
    local start_with_last_window = { 0xB8, EXTRA_WINDOWS - 1, 0x00, 0x00, 0x00 }
    local read_window = { 0x49, 0x8B, 0x14, 0xC2 }
    local compare_with_unused = { 0x48, 0x83, 0xFA, 0xFF }
    local go_to_store_if_equal = { 0x74, 0x0A }
    local compare_with_wanted_window = { 0x4C, 0x39, 0xC2 }
    local go_to_make_handle_if_equal = { 0x74, 0x09 }
    local go_to_next_window = { 0xFF, 0xC8 }
    local repeat_until_window_0 = { 0x75, 0xED }
    local return_no_handle = { 0xC3 }
    local store_window = { 0x4D, 0x89, 0x04, 0xC2 }
    local make_handle = { 0xC1, 0xE0, 0x19, 0x44, 0x09, 0xC8, 0xC3 }

    local code = {}
    append_bytes(code, load_table_address)
    append_distance(code, code_address, extra_table)
    append_bytes(code, start_with_last_window)
    append_bytes(code, read_window)
    append_bytes(code, compare_with_unused)
    append_bytes(code, go_to_store_if_equal)
    append_bytes(code, compare_with_wanted_window)
    append_bytes(code, go_to_make_handle_if_equal)
    append_bytes(code, go_to_next_window)
    append_bytes(code, repeat_until_window_0)
    append_bytes(code, return_no_handle)
    append_bytes(code, store_window)
    append_bytes(code, make_handle)
    WriteArray(code_address, code, true)
end

local function write_choose_code(code_address, extra_table)
    local load_table_address = { 0x48, 0x8D, 0x15 }
    local clear_top_bit = { 0x0F, 0xBA, 0xF3, 0x1F }
    local go_to_game_table_if_it_was_set = { 0x72, 0x0C }
    local get_window_number = { 0x89, 0xD8, 0xC1, 0xE8, 0x19 }
    local compare_with_unused = { 0x48, 0x83, 0x3C, 0xC2, 0xFF }
    local go_to_end_if_used = { 0x75, 0x07 }
    local jump = { JUMP_OPCODE }

    local code = {}
    append_bytes(code, load_table_address)
    append_distance(code, code_address, extra_table)
    append_bytes(code, clear_top_bit)
    append_bytes(code, go_to_game_table_if_it_was_set)
    append_bytes(code, get_window_number)
    append_bytes(code, compare_with_unused)
    append_bytes(code, go_to_end_if_used)
    append_bytes(code, load_table_address)
    append_distance(code, code_address, BASE_ADDR + resource_handle_bucket_table)
    append_bytes(code, jump)
    append_distance(code, code_address, BASE_ADDR + handle_choose_table_code + CHOOSE_TABLE_CODE_SIZE)
    WriteArray(code_address, code, true)
end

local function mark_all_windows_unused(extra_table)
    local unused_bytes = {}
    for position = 1, WINDOW_TABLE_SIZE do
        unused_bytes[position] = UNUSED_BYTE
    end
    WriteArray(extra_table, unused_bytes, true)
end

local function replace_with_jump(code_address, destination)
    local distance = destination - (BASE_ADDR + code_address + JUMP_SIZE)
    local jump = { JUMP_OPCODE }
    append_bytes(jump, memory.to_bytes_32(distance))
    WriteArray(code_address, jump)
end

local function add_handle_windows()
    if handle_table_is_full_code == nil then
        log("unknown game version")
        return false
    end
    if windows_are_added() then
        log("installed, since an earlier start of the scripts")
        return true
    end
    if not game_code_is_known() then
        log("something else changed the handle code")
        return false
    end
    local slot = native.persistent_slot(BLOCK_KEY)
    if slot == 0 then
        log("could not remember the extra windows")
        return false
    end
    local block = native.allocate_near(BASE_ADDR, BLOCK_SIZE)
    if block == 0 then
        log("there is not enough free memory near the game")
        return false
    end
    mark_all_windows_unused(block)
    write_take_code(block + TAKE_CODE_OFFSET, block)
    write_choose_code(block + CHOOSE_CODE_OFFSET, block)
    native.write_slot(slot, block)
    replace_with_jump(handle_choose_table_code, block + CHOOSE_CODE_OFFSET)
    replace_with_jump(handle_table_is_full_code, block + TAKE_CODE_OFFSET)
    log(string.format("installed, the extra windows are at 0x%X", block))
    return true
end

return {
    add_handle_windows = add_handle_windows,
    windows_are_added = windows_are_added,
}
