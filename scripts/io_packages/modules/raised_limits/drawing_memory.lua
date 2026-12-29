---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local instructions = require("helpers.instructions")
local resource_handles = require("helpers.resource_handles")
local sizes = require("modules.raised_limits.sizes")

local GAME_MEMORY_SIZE = sizes.drawing_memory_size.game
local MORE_MEMORY_SIZE = sizes.drawing_memory_size.raised
local GAME_DISTANCE_TO_END = 0x480000

local PIECE_SIZE = 0x28
local PIECE_ADDRESS = 0x08
local PIECE_OWNER = 0x18
local PIECE_NEXT = 0x20
local GAME_PIECE_COUNT = sizes.drawing_memory_pieces.game
local MORE_PIECE_COUNT = sizes.drawing_memory_pieces.raised

local function log(message)
    native.log_debug("[drawing_memory] " .. message)
end

local function piece_table_size(piece_count)
    return piece_count * PIECE_SIZE
end

local function code_uses_memory(memory_start, memory_end)
    return instructions.address_used_by(drawing_memory_code.memory_start_instruction) == memory_start
        and instructions.address_used_by(drawing_memory_code.memory_end_instruction) == memory_end
end

local function make_code_use_memory(memory_start, memory_end)
    instructions.point_instruction_at(drawing_memory_code.memory_start_instruction, memory_start)
    instructions.point_instruction_at(drawing_memory_code.memory_end_instruction, memory_end)
end

local function code_uses_pieces(piece_table, piece_count)
    local first_piece = piece_table + PIECE_SIZE
    local pieces_end = piece_table + piece_table_size(piece_count)
    for _, instruction in ipairs(drawing_memory_code.first_piece_instructions) do
        if instructions.address_used_by(instruction) ~= first_piece then
            return false
        end
    end
    local first_address = instructions.address_used_by(drawing_memory_code.first_piece_address_instruction)
    local last_address = instructions.address_used_by(drawing_memory_code.last_piece_address_instruction)
    return first_address == first_piece + PIECE_ADDRESS
        and last_address == pieces_end + PIECE_ADDRESS
        and instructions.address_used_by(drawing_memory_code.pieces_end_instruction) == pieces_end
        and memory.read_unsigned_32(drawing_memory_code.piece_count_word) == piece_count
end

local function make_code_use_pieces(piece_table, piece_count)
    local first_piece = piece_table + PIECE_SIZE
    local pieces_end = piece_table + piece_table_size(piece_count)
    for _, instruction in ipairs(drawing_memory_code.first_piece_instructions) do
        instructions.point_instruction_at(instruction, first_piece)
    end
    instructions.point_instruction_at(drawing_memory_code.first_piece_address_instruction, first_piece + PIECE_ADDRESS)
    instructions.point_instruction_at(drawing_memory_code.last_piece_address_instruction, pieces_end + PIECE_ADDRESS)
    instructions.point_instruction_at(drawing_memory_code.pieces_end_instruction, pieces_end)
    memory.write_unsigned_32(drawing_memory_code.piece_count_word, piece_count)
end

local function drawing_memory_is_raised()
    if drawing_memory_code == nil then
        return false
    end
    local memory_start = instructions.address_used_by(drawing_memory_code.memory_start_instruction)
    local memory_end = memory_start + MORE_MEMORY_SIZE
    return code_uses_memory(memory_start, memory_end)
        and code_uses_pieces(memory_end, MORE_PIECE_COUNT)
end

local function game_code_is_known()
    local memory_start = BASE_ADDR + game_drawing_memory
    return code_uses_memory(memory_start, memory_start + GAME_DISTANCE_TO_END)
        and code_uses_pieces(BASE_ADDR + drawing_piece_list, GAME_PIECE_COUNT)
end

local function move_pieces_in_use(new_memory)
    local old_memory = BASE_ADDR + game_drawing_memory
    native.copy_memory(new_memory, old_memory, GAME_MEMORY_SIZE)
    local piece = ReadLong(drawing_piece_list + PIECE_NEXT)
    while piece ~= 0 do
        local old_address = ReadLong(piece + PIECE_ADDRESS, true)
        local new_address = old_address - old_memory + new_memory
        WriteLong(piece + PIECE_ADDRESS, new_address, true)
        local owner = ReadLong(piece + PIECE_OWNER, true)
        if owner ~= 0 then
            memory.write_unsigned_32(owner, resource_handles.mint(new_address), true)
        end
        piece = ReadLong(piece + PIECE_NEXT, true)
    end
    WriteLong(drawing_piece_list + PIECE_ADDRESS, new_memory)
end

local function raise_drawing_memory()
    if drawing_memory_code == nil then
        log("unknown game version")
        return false
    end
    if drawing_memory_is_raised() then
        log("raised, since an earlier start of the scripts")
        return true
    end
    if not game_code_is_known() then
        log("something else changed the drawing memory code")
        return false
    end
    local new_memory = native.allocate_near(BASE_ADDR, MORE_MEMORY_SIZE + piece_table_size(MORE_PIECE_COUNT))
    if new_memory == 0 then
        log("there is not enough free memory near the game")
        return false
    end
    local new_memory_end = new_memory + MORE_MEMORY_SIZE
    local new_piece_table = new_memory_end
    move_pieces_in_use(new_memory)
    make_code_use_memory(new_memory, new_memory_end)
    make_code_use_pieces(new_piece_table, MORE_PIECE_COUNT)
    WriteLong(drawing_piece_cursor, new_piece_table + PIECE_SIZE)
    log(string.format("raised to %d MB, the new memory is at 0x%X", MORE_MEMORY_SIZE // 0x100000, new_memory))
    return true
end

return {
    raise_drawing_memory = raise_drawing_memory,
    drawing_memory_is_raised = drawing_memory_is_raised,
}
