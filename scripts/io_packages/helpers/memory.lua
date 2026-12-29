---@diagnostic disable: undefined-global

local function to_signed_32(value)
    if value >= 0x80000000 then
        return value - 0x100000000
    end
    return value
end

local function to_bytes_32(value)
    local bytes = {}
    for position = 0, 3 do
        bytes[position + 1] = (value >> (8 * position)) & 0xFF
    end
    return bytes
end

local function read_unsigned_32(address, absolute)
    return ReadInt(address, absolute) & 0xFFFFFFFF
end

local function write_unsigned_32(address, value, absolute)
    WriteArray(address, to_bytes_32(value), absolute)
end

return {
    to_signed_32 = to_signed_32,
    to_bytes_32 = to_bytes_32,
    read_unsigned_32 = read_unsigned_32,
    write_unsigned_32 = write_unsigned_32,
}
