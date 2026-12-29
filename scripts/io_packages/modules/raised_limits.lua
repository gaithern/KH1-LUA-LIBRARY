local wide_species_slots = require("modules.raised_limits.wide_species_slots")
local handle_windows = require("modules.raised_limits.handle_windows")
local mesh_limit = require("modules.raised_limits.mesh_limit")
local drawing_memory = require("modules.raised_limits.drawing_memory")
local character_limit = require("modules.raised_limits.character_limit")

local other_limits_are_done = false

local function raise_other_limits()
    handle_windows.add_handle_windows()
    mesh_limit.raise_mesh_limit()
    if drawing_memory.raise_drawing_memory() then
        character_limit.raise_character_limit()
    end
end

local function raise_limits()
    local result, explanation = wide_species_slots.widen_species_slots()
    if not other_limits_are_done then
        raise_other_limits()
        other_limits_are_done = true
    end
    return result, explanation
end

return {
    raise_limits = raise_limits,
}
