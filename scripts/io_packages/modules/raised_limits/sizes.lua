local KILOBYTE = 1024
local MEGABYTE = 1024 * KILOBYTE

return {
    species_slot_size = {
        game = 256 * KILOBYTE,
        raised = 8 * MEGABYTE,
        raised_when_memory_is_short = { 4 * MEGABYTE, 2 * MEGABYTE },
    },
    handle_windows = {
        game = 64,
        raised = 128,
    },
    meshes_drawn = {
        game = 480,
        raised = 2048,
    },
    mesh_drawing_tasks = {
        game = 512,
        raised = 2560,
    },
    models_drawn = {
        game = 78,
        raised = 127,
    },
    model_matrices = {
        game = 72,
        raised = 128,
    },
    drawing_memory_size = {
        game = 2 * MEGABYTE,
        raised = 8 * MEGABYTE,
    },
    drawing_memory_pieces = {
        game = 512,
        raised = 2048,
    },
}
