---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local instructions = require("helpers.instructions")
local sizes = require("modules.raised_limits.sizes")

local BUFFER_COUNT = 2

local MESH_RECORD_SIZE = 200
local GAME_MESH_PLACES = sizes.meshes_drawn.game
local MORE_MESH_PLACES = sizes.meshes_drawn.raised

local TASK_SIZE = 0x30
local TASK_LIST_HEADER_SIZE = 0x20
local TASK_LIST_PLACE_COUNT = 2
local TASK_LIST_FIRST_PLACE = 8
local GAME_TASK_PLACES = sizes.mesh_drawing_tasks.game
local MORE_TASK_PLACES = sizes.mesh_drawing_tasks.raised

local function log(message)
    native.log_debug("[mesh_limit] " .. message)
end

local function mesh_buffer_size(mesh_places)
    return mesh_places * MESH_RECORD_SIZE
end

local function task_list_size(task_places)
    return TASK_LIST_HEADER_SIZE + task_places * TASK_SIZE
end

local function code_uses_mesh_records(address, mesh_places)
    for _, instruction in ipairs(mesh_limit_code.mesh_record_instructions) do
        if instructions.address_used_by(instruction) ~= address then
            return false
        end
    end
    for _, word in ipairs(mesh_limit_code.mesh_places_words) do
        if memory.read_unsigned_32(word) ~= mesh_places then
            return false
        end
    end
    return memory.read_unsigned_32(mesh_limit_code.mesh_buffer_size_word) == mesh_buffer_size(mesh_places)
end

local function make_code_use_mesh_records(address, mesh_places)
    for _, instruction in ipairs(mesh_limit_code.mesh_record_instructions) do
        instructions.point_instruction_at(instruction, address)
    end
    for _, word in ipairs(mesh_limit_code.mesh_places_words) do
        memory.write_unsigned_32(word, mesh_places)
    end
    memory.write_unsigned_32(mesh_limit_code.mesh_buffer_size_word, mesh_buffer_size(mesh_places))
end

local function code_uses_task_lists(address, task_places)
    if instructions.address_used_by(mesh_limit_code.task_list_instruction) ~= address then
        return false
    end
    return memory.read_unsigned_32(mesh_limit_code.task_list_size_word) == task_list_size(task_places)
end

local function make_code_use_task_lists(address, task_places)
    instructions.point_instruction_at(mesh_limit_code.task_list_instruction, address)
    memory.write_unsigned_32(mesh_limit_code.task_list_size_word, task_list_size(task_places))
end

local function limit_is_raised()
    if mesh_limit_code == nil then
        return false
    end
    local mesh_records = instructions.address_used_by(mesh_limit_code.mesh_record_instructions[1])
    local task_lists = instructions.address_used_by(mesh_limit_code.task_list_instruction)
    return code_uses_mesh_records(mesh_records, MORE_MESH_PLACES)
        and code_uses_task_lists(task_lists, MORE_TASK_PLACES)
end

local function game_code_is_known()
    return code_uses_mesh_records(BASE_ADDR + game_mesh_records, GAME_MESH_PLACES)
        and code_uses_task_lists(BASE_ADDR + game_task_lists, GAME_TASK_PLACES)
end

local function copy_queued_meshes(new_mesh_records)
    local game_buffer_size = mesh_buffer_size(GAME_MESH_PLACES)
    local new_buffer_size = mesh_buffer_size(MORE_MESH_PLACES)
    for buffer = 0, BUFFER_COUNT - 1 do
        local source = BASE_ADDR + game_mesh_records + buffer * game_buffer_size
        local destination = new_mesh_records + buffer * new_buffer_size
        native.copy_memory(destination, source, game_buffer_size)
    end
end

local function prepare_empty_task_lists(new_task_lists)
    for buffer = 0, BUFFER_COUNT - 1 do
        local list = new_task_lists + buffer * task_list_size(MORE_TASK_PLACES)
        WriteShort(list, TASK_SIZE, true)
        WriteShort(list + TASK_LIST_PLACE_COUNT, MORE_TASK_PLACES, true)
        WriteLong(list + TASK_LIST_FIRST_PLACE, list + TASK_LIST_HEADER_SIZE, true)
    end
end

local function raise_mesh_limit()
    if mesh_limit_code == nil then
        log("unknown game version")
        return false
    end
    if limit_is_raised() then
        log("raised, since an earlier start of the scripts")
        return true
    end
    if not game_code_is_known() then
        log("something else changed the drawing code")
        return false
    end
    local all_mesh_records_size = BUFFER_COUNT * mesh_buffer_size(MORE_MESH_PLACES)
    local all_task_lists_size = BUFFER_COUNT * task_list_size(MORE_TASK_PLACES)
    local new_mesh_records = native.allocate_near(BASE_ADDR, all_mesh_records_size + all_task_lists_size)
    if new_mesh_records == 0 then
        log("there is not enough free memory near the game")
        return false
    end
    local new_task_lists = new_mesh_records + all_mesh_records_size
    copy_queued_meshes(new_mesh_records)
    prepare_empty_task_lists(new_task_lists)
    make_code_use_mesh_records(new_mesh_records, MORE_MESH_PLACES)
    make_code_use_task_lists(new_task_lists, MORE_TASK_PLACES)
    log(string.format("raised to %d meshes, the new lists are at 0x%X", MORE_MESH_PLACES, new_mesh_records))
    return true
end

return {
    raise_mesh_limit = raise_mesh_limit,
    limit_is_raised = limit_is_raised,
}
