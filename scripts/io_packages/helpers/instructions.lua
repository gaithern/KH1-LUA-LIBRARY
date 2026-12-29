---@diagnostic disable: undefined-global

local memory = require("helpers.memory")

local ADDRESS_FIELD_IN_INSTRUCTION = 3
local ADDRESS_INSTRUCTION_SIZE = 7

local function address_used_by(instruction)
    local distance = memory.to_signed_32(memory.read_unsigned_32(instruction + ADDRESS_FIELD_IN_INSTRUCTION))
    return BASE_ADDR + instruction + ADDRESS_INSTRUCTION_SIZE + distance
end

local function distance_from(instruction, address)
    return address - (BASE_ADDR + instruction + ADDRESS_INSTRUCTION_SIZE)
end

local function point_instruction_at(instruction, address)
    memory.write_unsigned_32(instruction + ADDRESS_FIELD_IN_INSTRUCTION, distance_from(instruction, address))
end

return {
    address_used_by = address_used_by,
    distance_from = distance_from,
    point_instruction_at = point_instruction_at,
}
