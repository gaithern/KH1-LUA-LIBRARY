---@diagnostic disable: undefined-global

local native = require("helpers.native")

local ADDRESS_OF_UNUSED_WINDOW = -1

local function resolve(handle)
    if handle == 0 then
        return 0
    end
    local _, address = native.call_function(fnc_resolve_resource_handle, handle)
    if address == ADDRESS_OF_UNUSED_WINDOW then
        return 0
    end
    return address
end

local function mint(address)
    local _, handle = native.call_function(fnc_mint_resource_handle, address)
    return handle & 0xFFFFFFFF
end

return {
    resolve = resolve,
    mint = mint,
}
