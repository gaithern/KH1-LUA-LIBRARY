---@diagnostic disable: undefined-global

local native = require("helpers.native")
local memory = require("helpers.memory")
local call_redirect = require("helpers.call_redirect")

local MESHES_BEFORE_A_SHADOW_IS_LEFT_OUT = 100
local MESHES_BEFORE_A_MODEL_IS_LEFT_OUT = 400

local GUARD_CODE_SIZE = 20
local COMPARE_INSTRUCTION_SIZE = 10

local function append_bytes(code, bytes)
    for _, byte in ipairs(bytes) do
        table.insert(code, byte)
    end
end

local function write_guard_code(guard_address, target, most_meshes)
    local distance_to_count = BASE_ADDR + queued_mesh_count - (guard_address + COMPARE_INSTRUCTION_SIZE)
    local distance_to_target = BASE_ADDR + target - (guard_address + GUARD_CODE_SIZE)
    local compare_with_number = { 0x81, 0x3D }
    local skip_return_if_below = { 0x72, 0x03 }
    local return_zero = { 0x31, 0xC0, 0xC3 }
    local jump = { 0xE9 }

    local code = {}
    append_bytes(code, compare_with_number)
    append_bytes(code, memory.to_bytes_32(distance_to_count))
    append_bytes(code, memory.to_bytes_32(most_meshes))
    append_bytes(code, skip_return_if_below)
    append_bytes(code, return_zero)
    append_bytes(code, jump)
    append_bytes(code, memory.to_bytes_32(distance_to_target))
    WriteArray(guard_address, code, true)
end

local function guard_call(call_site, target, most_meshes)
    local slot = native.persistent_slot(string.format("mesh_queue_guard_%X", call_site))
    if slot == 0 then
        return false
    end
    local current_target = call_redirect.call_target(call_site)
    local guard_address = native.read_slot(slot)
    if guard_address ~= 0 and current_target == guard_address then
        return true
    end
    if current_target ~= BASE_ADDR + target then
        return false
    end
    if guard_address == 0 then
        guard_address = native.allocate_near(BASE_ADDR + call_site, GUARD_CODE_SIZE)
        if guard_address == 0 then
            return false
        end
        write_guard_code(guard_address, target, most_meshes)
        native.write_slot(slot, guard_address)
    end
    call_redirect.point_call_at(call_site, guard_address)
    return true
end

local function guard_mesh_queue()
    if queued_mesh_count == nil then
        native.log_debug("[mesh_queue_guard] unknown game version")
        return false
    end
    local shadows_are_guarded = guard_call(
        fnc_model_queue_shadow_call,
        fnc_model_queue_draw_jump,
        MESHES_BEFORE_A_SHADOW_IS_LEFT_OUT
    )
    local models_are_guarded = guard_call(
        fnc_model_queue_draw_jump,
        fnc_model_queue_draw,
        MESHES_BEFORE_A_MODEL_IS_LEFT_OUT
    )
    if not shadows_are_guarded or not models_are_guarded then
        native.log_debug("[mesh_queue_guard] something else changed the drawing code")
        return false
    end
    native.log_debug("[mesh_queue_guard] installed")
    return true
end

return {
    guard_mesh_queue = guard_mesh_queue,
}
