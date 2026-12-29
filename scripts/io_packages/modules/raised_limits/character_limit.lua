---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local instructions = require("helpers.instructions")
local sizes = require("modules.raised_limits.sizes")

local BUFFER_COUNT = 2

local MODEL_RECORD_SIZE = 0x68
local GAME_MODEL_PLACES = sizes.models_drawn.game
local MORE_MODEL_PLACES = sizes.models_drawn.raised

local MATRIX_HANDLES_SIZE = 8
local GAME_MATRIX_HANDLE_PLACES = sizes.model_matrices.game
local MORE_MATRIX_HANDLE_PLACES = sizes.model_matrices.raised
local MATRIX_HANDLE_PLACES_IN_A_STEP = 8
local MORE_BUFFER_STEP = MORE_MATRIX_HANDLE_PLACES // MATRIX_HANDLE_PLACES_IN_A_STEP

local MODEL_ORDER_SIZE = 0x10

local GAME_STEP_IN_RCX = { 0x48, 0x8D, 0x0C, 0xC0 }
local MORE_STEP_IN_RCX = { 0x6B, 0xC8, MORE_BUFFER_STEP, 0x90 }
local GAME_STEP_IN_RBX = { 0x48, 0x8D, 0x1C, 0xC0 }
local MORE_STEP_IN_RBX = { 0x6B, 0xD8, MORE_BUFFER_STEP, 0x90 }

local function log(message)
    native.log_debug("[character_limit] " .. message)
end

local function has_bytes(address, expected_bytes)
    for position, expected_byte in ipairs(expected_bytes) do
        if ReadByte(address + position - 1) ~= expected_byte then
            return false
        end
    end
    return true
end

local function code_uses_model_records(address, model_places)
    for _, instruction in ipairs(character_limit_code.model_record_instructions) do
        if instructions.address_used_by(instruction) ~= address then
            return false
        end
    end
    for _, places_byte in ipairs(character_limit_code.model_places_bytes) do
        if ReadByte(places_byte) ~= model_places then
            return false
        end
    end
    local buffer_size = memory.read_unsigned_32(character_limit_code.model_buffer_size_word)
    return buffer_size == model_places * MODEL_RECORD_SIZE
end

local function make_code_use_model_records(address, model_places)
    for _, instruction in ipairs(character_limit_code.model_record_instructions) do
        instructions.point_instruction_at(instruction, address)
    end
    for _, places_byte in ipairs(character_limit_code.model_places_bytes) do
        WriteByte(places_byte, model_places)
    end
    memory.write_unsigned_32(character_limit_code.model_buffer_size_word, model_places * MODEL_RECORD_SIZE)
end

local function code_uses_matrix_handles(address, step_in_rcx, step_in_rbx)
    for _, instruction in ipairs(character_limit_code.matrix_handle_instructions) do
        if instructions.address_used_by(instruction) ~= address then
            return false
        end
    end
    for _, step_code in ipairs(character_limit_code.buffer_step_in_rcx) do
        if not has_bytes(step_code, step_in_rcx) then
            return false
        end
    end
    local offset = memory.to_signed_32(memory.read_unsigned_32(character_limit_code.matrix_handles_offset_word))
    return BASE_ADDR + offset == address
        and has_bytes(character_limit_code.buffer_step_in_rbx, step_in_rbx)
end

local function make_code_use_matrix_handles(address, step_in_rcx, step_in_rbx)
    for _, instruction in ipairs(character_limit_code.matrix_handle_instructions) do
        instructions.point_instruction_at(instruction, address)
    end
    for _, step_code in ipairs(character_limit_code.buffer_step_in_rcx) do
        WriteArray(step_code, step_in_rcx)
    end
    memory.write_unsigned_32(character_limit_code.matrix_handles_offset_word, address - BASE_ADDR)
    WriteArray(character_limit_code.buffer_step_in_rbx, step_in_rbx)
end

local function character_limit_is_raised()
    if character_limit_code == nil then
        return false
    end
    local model_records = instructions.address_used_by(character_limit_code.model_record_instructions[1])
    local matrix_handles = instructions.address_used_by(character_limit_code.matrix_handle_instructions[1])
    return code_uses_model_records(model_records, MORE_MODEL_PLACES)
        and code_uses_matrix_handles(matrix_handles, MORE_STEP_IN_RCX, MORE_STEP_IN_RBX)
end

local function game_code_is_known()
    local model_order = instructions.address_used_by(character_limit_code.model_order_instruction)
    return code_uses_model_records(BASE_ADDR + game_model_records, GAME_MODEL_PLACES)
        and code_uses_matrix_handles(BASE_ADDR + game_matrix_handles, GAME_STEP_IN_RCX, GAME_STEP_IN_RBX)
        and model_order == BASE_ADDR + game_model_order
end

local function copy_both_buffers(new_list, old_list, item_size, more_places, game_places)
    for buffer = 0, BUFFER_COUNT - 1 do
        local source = old_list + buffer * game_places * item_size
        local destination = new_list + buffer * more_places * item_size
        native.copy_memory(destination, source, game_places * item_size)
    end
end

local function raise_character_limit()
    if character_limit_code == nil then
        log("unknown game version")
        return false
    end
    if character_limit_is_raised() then
        log("raised, since an earlier start of the scripts")
        return true
    end
    if not game_code_is_known() then
        log("something else changed the drawing code")
        return false
    end
    local model_records_size = BUFFER_COUNT * MORE_MODEL_PLACES * MODEL_RECORD_SIZE
    local matrix_handles_size = BUFFER_COUNT * MORE_MATRIX_HANDLE_PLACES * MATRIX_HANDLES_SIZE
    local model_order_size = MORE_MODEL_PLACES * MODEL_ORDER_SIZE
    local matrix_handles = native.allocate_near(BASE_ADDR, matrix_handles_size + model_order_size + model_records_size)
    if matrix_handles == 0 then
        log("there is not enough free memory near the game")
        return false
    end
    local model_order = matrix_handles + matrix_handles_size
    local model_records = model_order + model_order_size
    copy_both_buffers(matrix_handles, BASE_ADDR + game_matrix_handles, MATRIX_HANDLES_SIZE, MORE_MATRIX_HANDLE_PLACES, GAME_MATRIX_HANDLE_PLACES)
    copy_both_buffers(model_records, BASE_ADDR + game_model_records, MODEL_RECORD_SIZE, MORE_MODEL_PLACES, GAME_MODEL_PLACES)
    make_code_use_matrix_handles(matrix_handles, MORE_STEP_IN_RCX, MORE_STEP_IN_RBX)
    make_code_use_model_records(model_records, MORE_MODEL_PLACES)
    instructions.point_instruction_at(character_limit_code.model_order_instruction, model_order)
    log(string.format("raised to %d models, the new lists are at 0x%X", MORE_MODEL_PLACES, matrix_handles))
    return true
end

return {
    raise_character_limit = raise_character_limit,
    character_limit_is_raised = character_limit_is_raised,
}
