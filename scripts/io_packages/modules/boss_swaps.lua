---@diagnostic disable: undefined-global

local cffi = require("cffi")
local native = require("helpers.native")
local memory = require("helpers.memory")
local call_redirect = require("helpers.call_redirect")
local resource_handles = require("helpers.resource_handles")
local boss_cauldron = require("modules.boss_cauldron")
local boss_records = require("modules.boss_records")
local enemy_stats = require("modules.enemy_stats")
local unflinching = require("modules.unflinching")
local wide_species_slots = require("modules.raised_limits.wide_species_slots")
local BOSS_PLACES = require("modules.boss_places")
local BOSS_REPLACEMENTS = require("modules.boss_replacements")

cffi.cdef[[
    typedef uint32_t (*BossSwapsSendEventMessage)(uint32_t message_id, uint32_t message_number);
    typedef uint64_t (*BossSwapsFadeMusic)(int, int, int);
    typedef void (*BossSwapsReleaseSoundBanks)(uint32_t bank_id);
]]

local RECORD_ID = 0x00
local RECORD_LOADED_MODEL = 0x08
local RECORD_POSITION = 0x1C
local RECORD_YAW = 0x28
local SMALLEST_SLOT_SIZE = 0x400000
local RECORD_BLOCK_KEY = "boss_swap_records_and_model_names"

local ENTITY_COUNT = 96
local ENTITY_SIZE = 0x4B0
local ENTITY_FLAGS = 0x0
local ENTITY_ID = 0x4
local ENTITY_POSITION = 0x10
local ENTITY_YAW = 0x3C
local ENTITY_FADE_ALPHA = 0x60
local ENTITY_FADE_SPEED = 0x64
local ENTITY_SCALE = 0x40
local ENTITY_MOTION = 0x164
local ENTITY_MOTION_TIME = 0x16C
local HIT_RECORD_BODY_PART = 0x20
local ENTITY_STATS = 0x6C
local ENTITY_MOVE_STATE = 0x70
local ENTITY_FALL_SPEED = 0x3C4
local MOVES_ON_THE_GROUND = 0
local MOVES_FALLING = 3
local ENTITY_STATE = 0x374
local ENTITY_BODY_PARTS_OFF = 0x3A4
local ENTITY_HIT_PARTS_OFF = 0x3A8
local ENTITY_LOCK_POINTS_OFF = 0x3AC
local ENTITY_HELD_BY_THE_ROOM = 0x444
local STATE_MASK = 0x3
local STATE_IS_ALIVE = 0x1
local STATE_IS_DEFEATED = 0x80000
local FLAG_MODEL_DRAWN = 0x1
local FLAG_SHADOW_DRAWN = 0x2
local FLAG_REMOVED_AFTER_FADE = 0x8
local FLAG_AWAKE = 0x8000
local FLAG_SCRIPT_HOLDS = 0x1000000
local HELD_STILL = 0x1
local ALL_PARTS_OFF = 0xFFFFFFFF
local FADE_SPEED = -1 / 20

local STATS_HP = 0x3C
local STATS_MAX_HP = 0x40

local FRAMES_BEFORE_THE_FIGHT = 5
local FASTEST_HEIGHT_CHANGE = 12
local DEFEAT_FRAMES_WITHOUT_MESSAGE = 210
local DEFEAT_FRAMES_WITH_MESSAGE = 900
local DISTANCE_BESIDE_SORA = 400
local FRAMES_BETWEEN_COMPANY_COUNTS = 30
local COUNTS_BEFORE_NEW_COMPANY = 20
local DEEPEST_FALL = 2000
local LONGEST_DISTANCE_FROM_SORA = 8000
local LONGEST_FRAMES_FAR_AWAY = 120
local NORMAL_GAME_SPEED = 1.0
local SLOW_MOTION_LIMIT = 0.9
local LONGEST_FADE_FRAMES = 120
local LONGEST_WAIT_FOR_MIDDLE_SCENE = 600

local DEFEAT_MESSAGE_ID = 100
local DEFEAT_MESSAGE_NUMBERS = {
    [1] = true,
    [2] = true,
}
local CUP_MESSAGE_NUMBER = 0x190
local OTHER_FIGHT_MESSAGE_IDS = {
    [101] = true,
    [102] = true,
    [103] = true,
}
local COLISEUM_WORLD_NUMBER = 11
local NO_ZONE = 0
local SCENE_BITS_WITHOUT_MINIGAME = 0x7
local COMMAND_FLAG_NOBODY_TAKES_DAMAGE = 0x2
local PARTY_FLAGS_AFTER_A_DEFEAT = 0x1000080
local PARTY_SIZE = 3
local POINTER_SIZE = 8

local replacements = {}
local fight = nil
local waiting_fights = {}
local side_by_side_fights = {}
local a_fight_has_started = false
local installed = false
local changed_constants = {}

local function log(message)
    native.log_debug("[boss_swaps] " .. message)
end

local function comes_earlier(first_place_name, second_place_name)
    local first_order = BOSS_PLACES[first_place_name].order_in_room or 0
    local second_order = BOSS_PLACES[second_place_name].order_in_room or 0
    return first_order < second_order
end

local function swapped_places_in_this_room()
    local world = ReadInt(g_WorldNumber)
    local area = ReadInt(g_AreaNumber)
    local set = ReadInt(g_SetNumber)
    local place_names = {}
    for place_name, place in pairs(BOSS_PLACES) do
        local is_here = place.world == world and place.area == area and place.set == set
        if is_here and replacements[place.boss] ~= nil then
            table.insert(place_names, place_name)
        end
    end
    table.sort(place_names, comes_earlier)
    return place_names
end

local function find_longest_defeat_frames(replacement_name)
    local known_replacement = BOSS_REPLACEMENTS[replacement_name]
    if known_replacement ~= nil and known_replacement.sends_message then
        return DEFEAT_FRAMES_WITH_MESSAGE
    end
    return DEFEAT_FRAMES_WITHOUT_MESSAGE
end

local function new_fight(place, replacement_name, records)
    return {
        stage = "waiting",
        place = place,
        replacement_name = replacement_name,
        records = records,
        replacement_records = records.bodies,
        replacement_record = records.bodies[1],
        replacement_id = memory.read_unsigned_32(records.bodies[1] + RECORD_ID, true),
        known_replacement = BOSS_REPLACEMENTS[replacement_name] or {},
        longest_defeat_frames = find_longest_defeat_frames(replacement_name),
        frames_ready = 0,
        frames_of_fight = 0,
        frames_far_away = 0,
        counts_with_little_company = 0,
        saved_bodies = {},
        held_heights = {},
        arena_center = nil,
        cauldron = nil,
        last_hp = nil,
        scene_is_running = false,
        frames_since_defeat = 0,
        game_steps_since_defeat = 0,
        frames_of_fading = 0,
        frames_without_scene = 0,
        message_was_caught = false,
        slow_motion_was_seen = false,
    }
end

local function prepare_place(room, place_name)
    local place = BOSS_PLACES[place_name]
    local replacement_name = replacements[place.boss]
    local records, problem = boss_records.add_replacement_records(room, place, replacement_name)
    if records == nil then
        log(place_name .. " keeps its own boss: " .. problem)
        return
    end
    local fights = waiting_fights
    if place.is_in_a_cup or place.can_be_fought_again then
        fights = side_by_side_fights
    end
    table.insert(fights, new_fight(place, replacement_name, records))
    log(place_name .. " gets " .. replacement_name)
end

local function prepare_room()
    fight = nil
    waiting_fights = {}
    side_by_side_fights = {}
    a_fight_has_started = false
    local place_names = swapped_places_in_this_room()
    if #place_names == 0 then
        return
    end
    if wide_species_slots.current_slot_size() < SMALLEST_SLOT_SIZE then
        log("the original bosses fight: the species slots are too small")
        return
    end
    local room, problem = boss_records.copy_records_of_the_room(RECORD_BLOCK_KEY)
    if room == nil then
        log("the original bosses fight: " .. problem)
        return
    end
    for _, place_name in ipairs(place_names) do
        prepare_place(room, place_name)
    end
    if room.fight_count > 0 then
        boss_records.use_records(room)
    end
end

local function find_entity(entity_id)
    for index = 0, ENTITY_COUNT - 1 do
        local entity = entityPoolBase + index * ENTITY_SIZE
        local state = memory.read_unsigned_32(entity + ENTITY_STATE)
        if state & STATE_MASK == STATE_IS_ALIVE and memory.read_unsigned_32(entity + ENTITY_ID) == entity_id then
            return entity
        end
    end
    return nil
end

local function find_original()
    return find_entity(fight.place.record_id)
end

local function is_body_of_original(entity_id)
    if entity_id == fight.place.record_id then
        return true
    end
    for _, body_id in ipairs(fight.place.other_body_ids) do
        if entity_id == body_id then
            return true
        end
    end
    return false
end

local function find_bodies_of_original()
    local bodies = {}
    for index = 0, ENTITY_COUNT - 1 do
        local entity = entityPoolBase + index * ENTITY_SIZE
        local state = memory.read_unsigned_32(entity + ENTITY_STATE)
        if state & STATE_MASK == STATE_IS_ALIVE and is_body_of_original(memory.read_unsigned_32(entity + ENTITY_ID)) then
            table.insert(bodies, entity)
        end
    end
    return bodies
end

local function find_replacement()
    return find_entity(fight.replacement_id)
end

local function find_bodies_of_replacement()
    local bodies = {}
    for body_number = 0, #fight.replacement_records - 1 do
        local body = find_entity(fight.replacement_id + body_number)
        if body ~= nil then
            table.insert(bodies, body)
        end
    end
    return bodies
end

local function find_company()
    local company = {}
    if #fight.records.company == 0 then
        return company
    end
    local first_id = memory.read_unsigned_32(fight.records.company[1] + RECORD_ID, true)
    local last_id = first_id + #fight.records.company - 1
    for index = 0, ENTITY_COUNT - 1 do
        local entity = entityPoolBase + index * ENTITY_SIZE
        local entity_id = memory.read_unsigned_32(entity + ENTITY_ID)
        if entity_id >= first_id and entity_id <= last_id then
            local state = memory.read_unsigned_32(entity + ENTITY_STATE)
            if state & STATE_MASK == STATE_IS_ALIVE then
                table.insert(company, entity)
            end
        end
    end
    return company
end

local function find_replacement_and_company()
    local entities = find_bodies_of_replacement()
    for _, member in ipairs(find_company()) do
        table.insert(entities, member)
    end
    return entities
end

local function scene_runs()
    local scene_bits = ReadInt(inCutscene)
    if fight.place.is_in_a_cup or fight.place.can_be_fought_again then
        scene_bits = scene_bits & SCENE_BITS_WITHOUT_MINIGAME
    end
    return scene_bits ~= 0
end

local function ends_without_scene(place)
    return place.is_in_a_cup or place.ends_without_scene
end

local function no_scene_needs_the_original()
    return ends_without_scene(fight.place)
end

local function scene_needs_the_original()
    if no_scene_needs_the_original() then
        return false
    end
    return scene_runs()
end

local function sora_is_beaten()
    local sora = ReadLong(g_SoraObjPtr)
    if sora == 0 then
        return false
    end
    local stats = resource_handles.resolve(memory.read_unsigned_32(sora + ENTITY_STATS, true))
    if stats == 0 then
        return false
    end
    return ReadInt(stats + STATS_HP, true) <= 0
end

local function is_ready_to_fight(entity)
    local flags = memory.read_unsigned_32(entity + ENTITY_FLAGS)
    if flags & FLAG_MODEL_DRAWN == 0 then
        return false
    end
    if flags & FLAG_AWAKE == 0 then
        return false
    end
    if flags & FLAG_SCRIPT_HOLDS ~= 0 then
        return false
    end
    return memory.read_unsigned_32(entity + ENTITY_HELD_BY_THE_ROOM) & HELD_STILL == 0
end

local function save_body(entity)
    return {
        drawn_flags = memory.read_unsigned_32(entity + ENTITY_FLAGS) & (FLAG_MODEL_DRAWN | FLAG_SHADOW_DRAWN),
        body_parts_off = memory.read_unsigned_32(entity + ENTITY_BODY_PARTS_OFF),
        hit_parts_off = memory.read_unsigned_32(entity + ENTITY_HIT_PARTS_OFF),
        lock_points_off = memory.read_unsigned_32(entity + ENTITY_LOCK_POINTS_OFF),
    }
end

local function put_to_sleep(entity)
    local flags = memory.read_unsigned_32(entity + ENTITY_FLAGS)
    local flags_to_clear = FLAG_MODEL_DRAWN | FLAG_SHADOW_DRAWN | FLAG_AWAKE
    memory.write_unsigned_32(entity + ENTITY_FLAGS, flags & ~flags_to_clear)
    memory.write_unsigned_32(entity + ENTITY_BODY_PARTS_OFF, ALL_PARTS_OFF)
    memory.write_unsigned_32(entity + ENTITY_HIT_PARTS_OFF, ALL_PARTS_OFF)
    memory.write_unsigned_32(entity + ENTITY_LOCK_POINTS_OFF, ALL_PARTS_OFF)
end

local function wake_up(entity, body)
    local flags = memory.read_unsigned_32(entity + ENTITY_FLAGS)
    memory.write_unsigned_32(entity + ENTITY_FLAGS, flags | body.drawn_flags | FLAG_AWAKE)
    memory.write_unsigned_32(entity + ENTITY_BODY_PARTS_OFF, body.body_parts_off)
    memory.write_unsigned_32(entity + ENTITY_HIT_PARTS_OFF, body.hit_parts_off)
    memory.write_unsigned_32(entity + ENTITY_LOCK_POINTS_OFF, body.lock_points_off)
end

local function keep_original_asleep()
    for _, entity in ipairs(find_bodies_of_original()) do
        if fight.saved_bodies[entity] == nil then
            fight.saved_bodies[entity] = save_body(entity)
        end
        put_to_sleep(entity)
    end
end

local function wake_original(only_main_body)
    for _, entity in ipairs(find_bodies_of_original()) do
        local is_main_body = memory.read_unsigned_32(entity + ENTITY_ID) == fight.place.record_id
        local saved_body = fight.saved_bodies[entity]
        if saved_body ~= nil and (is_main_body or not only_main_body) then
            wake_up(entity, saved_body)
            fight.saved_bodies[entity] = nil
        end
    end
end

local function fade_replacement_away()
    for _, entity in ipairs(find_replacement_and_company()) do
        local flags = memory.read_unsigned_32(entity + ENTITY_FLAGS)
        memory.write_unsigned_32(entity + ENTITY_FLAGS, flags | FLAG_REMOVED_AFTER_FADE | FLAG_AWAKE)
        WriteFloat(entity + ENTITY_FADE_ALPHA, 1.0)
        WriteFloat(entity + ENTITY_FADE_SPEED, FADE_SPEED)
    end
end

local function count_bodies_without_helpers()
    local helpers = fight.known_replacement.helpers or {}
    return #fight.replacement_records - #helpers
end

local function has_hp(entity)
    local stats = resource_handles.resolve(memory.read_unsigned_32(entity + ENTITY_STATS))
    return stats ~= 0 and ReadInt(stats + STATS_MAX_HP, true) > 0
end

local function remember_the_replaced_boss(original)
    local replaced_boss = enemy_stats.find_enemy(BASE_ADDR + original)
    for _, record in ipairs(fight.records.bodies) do
        enemy_stats.set_replaced_enemy(memory.read_unsigned_32(record + RECORD_ID, true), replaced_boss)
    end
    for _, record in ipairs(fight.records.company) do
        enemy_stats.set_replaced_enemy(memory.read_unsigned_32(record + RECORD_ID, true), replaced_boss)
    end
end

local function set_actor_size(actor, size)
    WriteFloat(actor + ENTITY_SCALE, size)
    WriteFloat(actor + ENTITY_SCALE + 4, size)
    WriteFloat(actor + ENTITY_SCALE + 8, size)
end

local function set_size_of_replacement(replacement)
    local size = fight.known_replacement.size
    if size ~= nil then
        set_actor_size(replacement, size)
    end
end

local function write_position(record, position)
    WriteFloat(record + RECORD_POSITION, position.x, true)
    WriteFloat(record + RECORD_POSITION + 4, position.y, true)
    WriteFloat(record + RECORD_POSITION + 8, position.z, true)
end

local function write_same_place_for_all_bodies(original)
    local x = ReadFloat(original + ENTITY_POSITION)
    local y = ReadFloat(original + ENTITY_POSITION + 4)
    local z = ReadFloat(original + ENTITY_POSITION + 8)
    local sora = ReadLong(g_SoraObjPtr)
    if fight.place.starts_beside_sora and sora ~= 0 then
        local sora_x = ReadFloat(sora + ENTITY_POSITION, true)
        local sora_z = ReadFloat(sora + ENTITY_POSITION + 8, true)
        local distance = math.sqrt((x - sora_x) ^ 2 + (z - sora_z) ^ 2)
        if distance > DISTANCE_BESIDE_SORA then
            x = sora_x + (x - sora_x) * DISTANCE_BESIDE_SORA / distance
            z = sora_z + (z - sora_z) * DISTANCE_BESIDE_SORA / distance
        end
        y = ReadFloat(sora + ENTITY_POSITION + 4, true)
    end
    y = y + (fight.known_replacement.starts_below_floor or 0)
    for _, record in ipairs(fight.replacement_records) do
        write_position(record, { x = x, y = y, z = z })
        WriteFloat(record + RECORD_YAW, ReadFloat(original + ENTITY_YAW), true)
    end
end

local function to_float_bits(value)
    local bits = string.unpack("<I4", string.pack("<f", value))
    return bits
end

local function read_floor_height(record)
    local sora = ReadLong(g_SoraObjPtr)
    if sora == 0 then
        return ReadFloat(record + RECORD_POSITION + 4, true)
    end
    return ReadFloat(sora + ENTITY_POSITION + 4, true)
end

local function find_new_center()
    local record = fight.replacement_record
    if fight.known_replacement.needs_open_middle and fight.place.open_middle ~= nil then
        return {
            x = fight.place.open_middle.x,
            y = read_floor_height(record),
            z = fight.place.open_middle.z,
        }
    end
    return {
        x = ReadFloat(record + RECORD_POSITION, true),
        y = read_floor_height(record),
        z = ReadFloat(record + RECORD_POSITION + 8, true),
    }
end

local function move_coordinate(value, axis, body, new_center)
    local scale = 1.0
    if body.arena_scale ~= nil then
        scale = body.arena_scale[axis]
    end
    return new_center[axis] + (value - body.arena_center[axis]) * scale
end

local function move_arena_point(point, body, new_center)
    if point.above_floor ~= nil then
        return new_center.y - point.above_floor
    end
    return move_coordinate(point.value, point.axis, body, new_center)
end

local function find_body(body_number)
    if body_number == 1 then
        return fight.known_replacement
    end
    return fight.known_replacement.helpers[body_number - 1]
end

local function write_places_around_the_middle(original)
    for body_number, record in ipairs(fight.replacement_records) do
        local body = find_body(body_number)
        write_position(record, {
            x = move_coordinate(body.start_point.x, "x", body, fight.arena_center),
            y = move_coordinate(body.start_point.y, "y", body, fight.arena_center),
            z = move_coordinate(body.start_point.z, "z", body, fight.arena_center),
        })
        WriteFloat(record + RECORD_YAW, ReadFloat(original + ENTITY_YAW), true)
    end
end

local function write_place_of_replacement(original)
    write_same_place_for_all_bodies(original)
    fight.arena_center = find_new_center()
    if fight.known_replacement.needs_open_middle then
        write_places_around_the_middle(original)
    end
end

local function list_arena_changes(body)
    local changes = {}
    for _, point in ipairs(body.arena_points or {}) do
        table.insert(changes, {
            offset = point.offset,
            old_bits = to_float_bits(point.value),
            new_bits = to_float_bits(move_arena_point(point, body, fight.arena_center)),
        })
    end
    return changes
end

local function list_zone_changes(body)
    local changes = {}
    for _, ignored_zone in ipairs(body.zones_to_ignore or {}) do
        for _, offset in ipairs(ignored_zone.offsets) do
            table.insert(changes, {
                offset = offset,
                old_bits = ignored_zone.zone,
                new_bits = NO_ZONE,
            })
        end
    end
    return changes
end

local function list_constant_changes(body)
    local changes = list_arena_changes(body)
    for _, change in ipairs(list_zone_changes(body)) do
        table.insert(changes, change)
    end
    for _, offset in ipairs(body.coliseum_checks or {}) do
        table.insert(changes, {
            offset = offset,
            old_bits = COLISEUM_WORLD_NUMBER,
            new_bits = ReadInt(g_WorldNumber),
        })
    end
    for _, offset in ipairs(body.set_number_checks or {}) do
        table.insert(changes, {
            offset = offset,
            old_bits = 0,
            new_bits = ReadInt(g_SetNumber),
        })
    end
    for _, change in ipairs(body.number_changes or {}) do
        table.insert(changes, {
            offset = change.offset,
            old_bits = change.value,
            new_bits = change.new_value,
        })
    end
    for _, change in ipairs(body.decimal_changes or {}) do
        table.insert(changes, {
            offset = change.offset,
            old_bits = to_float_bits(change.value),
            new_bits = to_float_bits(change.new_value),
        })
    end
    return changes
end

local function list_changes_in_memory(record, body)
    local changes = list_constant_changes(body)
    if #changes == 0 then
        return changes
    end
    local model = resource_handles.resolve(memory.read_unsigned_32(record + RECORD_LOADED_MODEL, true))
    if model == 0 then
        return nil
    end
    for _, change in ipairs(changes) do
        change.address = model + change.offset
        local bits = memory.read_unsigned_32(change.address, true)
        if bits ~= change.old_bits and bits ~= changed_constants[change.address] then
            return nil
        end
    end
    return changes
end

local function list_changes_of_all_models()
    local all_changes = list_changes_in_memory(fight.replacement_record, fight.known_replacement)
    if all_changes == nil then
        return nil
    end
    for helper_number, helper in ipairs(fight.known_replacement.helpers or {}) do
        local record = fight.replacement_records[count_bodies_without_helpers() + helper_number]
        local changes = list_changes_in_memory(record, helper)
        if changes == nil then
            return nil
        end
        for _, change in ipairs(changes) do
            table.insert(all_changes, change)
        end
    end
    return all_changes
end

local function fit_script_to_this_room()
    local changes = list_changes_of_all_models()
    if changes == nil then
        return false
    end
    for _, change in ipairs(changes) do
        memory.write_unsigned_32(change.address, change.new_bits, true)
        changed_constants[change.address] = change.new_bits
    end
    log("fitted " .. #changes .. " constants of the replacement to this room")
    return true
end

local function build_replacement()
    for body_number = 0, #fight.replacement_records - 1 do
        local _, body = native.call_function(fnc_spawn_world_gimmick_entity, fight.replacement_id + body_number)
        if body == 0 then
            fade_replacement_away()
            return false
        end
    end
    return true
end

local function list_company_records(field_name)
    local records = {}
    local company = fight.known_replacement.company or { members = {} }
    for member_number, record in ipairs(fight.records.company) do
        if company.members[member_number][field_name] then
            table.insert(records, record)
        end
    end
    return records
end

local function call_company_member(record, replacement)
    write_position(record, {
        x = ReadFloat(replacement + ENTITY_POSITION),
        y = ReadFloat(replacement + ENTITY_POSITION + 4),
        z = ReadFloat(replacement + ENTITY_POSITION + 8),
    })
    WriteFloat(record + RECORD_YAW, ReadFloat(replacement + ENTITY_YAW), true)
    local member_id = memory.read_unsigned_32(record + RECORD_ID, true)
    native.call_function(fnc_spawn_world_gimmick_entity, member_id)
end

local function call_first_company()
    local replacement = find_replacement()
    if replacement == nil then
        return
    end
    for _, record in ipairs(list_company_records("comes_at_the_start")) do
        call_company_member(record, replacement)
    end
end

local function call_missing_company(replacement)
    if fight.frames_of_fight % FRAMES_BETWEEN_COMPANY_COUNTS ~= 0 then
        return
    end
    local later_records = list_company_records("comes_later")
    if #later_records == 0 then
        return
    end
    if #find_company() >= fight.known_replacement.company.smallest_group then
        fight.counts_with_little_company = 0
        return
    end
    fight.counts_with_little_company = fight.counts_with_little_company + 1
    if fight.counts_with_little_company < COUNTS_BEFORE_NEW_COMPANY then
        return
    end
    fight.counts_with_little_company = 0
    for _, record in ipairs(later_records) do
        if find_entity(memory.read_unsigned_32(record + RECORD_ID, true)) == nil then
            call_company_member(record, replacement)
            return
        end
    end
end

local function wait_for_the_fight()
    local original = find_original()
    if original == nil or scene_runs() or not is_ready_to_fight(original) then
        fight.frames_ready = 0
        return
    end
    fight.frames_ready = fight.frames_ready + 1
    if fight.frames_ready < FRAMES_BEFORE_THE_FIGHT then
        return
    end
    if not has_hp(original) then
        return
    end
    write_place_of_replacement(original)
    if not fit_script_to_this_room() then
        fight = nil
        log("the script of the replacement is not as expected: the original boss fights")
        return
    end
    remember_the_replaced_boss(original)
    if not build_replacement() then
        fight = nil
        log("the replacement could not be built: the original boss fights")
        return
    end
    call_first_company()
    keep_original_asleep()
    fight.stage = "fighting"
    log("the replacement fights")
end

local function find_cauldron()
    local cauldron_bodies = fight.known_replacement.cauldron
    if cauldron_bodies == nil then
        return nil
    end
    return find_entity(fight.replacement_id + cauldron_bodies.body_number)
end

local function hold_cauldron_in_place()
    local cauldron = find_cauldron()
    if cauldron ~= nil then
        boss_cauldron.hold_cauldron(cauldron, fight.arena_center)
    end
end

local function update_cauldron(replacement)
    local cauldron = find_cauldron()
    if cauldron == nil then
        return
    end
    if fight.cauldron == nil then
        fight.cauldron = boss_cauldron.new_cauldron()
    end
    local cauldron_bodies = fight.known_replacement.cauldron
    boss_cauldron.update_cauldron(fight.cauldron, {
        cauldron = cauldron,
        ursula = replacement,
        first_eel = find_entity(fight.replacement_id + cauldron_bodies.first_eel_number),
        second_eel = find_entity(fight.replacement_id + cauldron_bodies.second_eel_number),
    })
end

local function show_original_in_scene()
    if fight.scene_is_running then
        return
    end
    fight.scene_is_running = true
    fight.hidden_bodies = {}
    for _, body in ipairs(find_replacement_and_company()) do
        fight.hidden_bodies[body] = save_body(body)
        put_to_sleep(body)
    end
    wake_original(false)
    log("a scene runs during the fight: it gets the original boss")
end

local function go_on_after_scene()
    fight.scene_is_running = false
    for _, body in ipairs(find_replacement_and_company()) do
        if fight.hidden_bodies[body] ~= nil then
            wake_up(body, fight.hidden_bodies[body])
        end
    end
    log("the scene is over: the replacement fights on")
end

local function step_towards(value, wanted_value, longest_step)
    if wanted_value > value + longest_step then
        return value + longest_step
    end
    if wanted_value < value - longest_step then
        return value - longest_step
    end
    return wanted_value
end

local function hold_body_level_with_sora(body, sora)
    local move_state = ReadInt(body + ENTITY_MOVE_STATE)
    if move_state == MOVES_FALLING then
        WriteInt(body + ENTITY_MOVE_STATE, MOVES_ON_THE_GROUND)
        move_state = MOVES_ON_THE_GROUND
    end
    local height = ReadFloat(body + ENTITY_POSITION + 4)
    if move_state == MOVES_ON_THE_GROUND then
        local held_height = fight.held_heights[body] or height
        local sora_height = ReadFloat(sora + ENTITY_POSITION + 4, true)
        height = step_towards(held_height, sora_height, FASTEST_HEIGHT_CHANGE)
        WriteFloat(body + ENTITY_POSITION + 4, height)
        WriteFloat(body + ENTITY_FALL_SPEED, 0)
    end
    fight.held_heights[body] = height
end

local function hold_replacement_level_with_sora()
    local sora = ReadLong(g_SoraObjPtr)
    if sora == 0 or not fight.place.stays_level_with_sora then
        return
    end
    for _, body in ipairs(find_bodies_of_replacement()) do
        hold_body_level_with_sora(body, sora)
    end
end

local function measure_distance(sora, replacement)
    local x = ReadFloat(replacement + ENTITY_POSITION) - ReadFloat(sora + ENTITY_POSITION, true)
    local z = ReadFloat(replacement + ENTITY_POSITION + 8) - ReadFloat(sora + ENTITY_POSITION + 8, true)
    return math.sqrt(x * x + z * z)
end

local function is_lost(sora, replacement)
    local sora_height = ReadFloat(sora + ENTITY_POSITION + 4, true)
    local replacement_height = ReadFloat(replacement + ENTITY_POSITION + 4)
    if replacement_height - sora_height >= DEEPEST_FALL then
        return true
    end
    if measure_distance(sora, replacement) < LONGEST_DISTANCE_FROM_SORA then
        fight.frames_far_away = 0
        return false
    end
    fight.frames_far_away = fight.frames_far_away + 1
    return fight.frames_far_away >= LONGEST_FRAMES_FAR_AWAY
end

local function bring_back_when_lost(replacement)
    local sora = ReadLong(g_SoraObjPtr)
    if sora == 0 or not is_lost(sora, replacement) then
        return
    end
    for axis = 0, 2 do
        local coordinate = ReadFloat(sora + ENTITY_POSITION + axis * 4, true)
        WriteFloat(replacement + ENTITY_POSITION + axis * 4, coordinate)
    end
    fight.frames_far_away = 0
    log("the replacement left the room and is back beside Sora")
end

local function read_hp(entity)
    local stats = resource_handles.resolve(memory.read_unsigned_32(entity + ENTITY_STATS))
    if stats == 0 then
        return nil
    end
    return ReadInt(stats + STATS_HP, true)
end

local function go_on_without_replacement()
    if fight.last_hp ~= nil and fight.last_hp <= 0 then
        fight.stage = "fading"
        log("the replacement is beaten and gone")
        return
    end
    fade_replacement_away()
    wake_original(false)
    fight = nil
    log("the replacement left without being beaten: the original boss fights")
end

local function go_on_with_the_fight()
    if sora_is_beaten() then
        fight.stage = "waiting_for_scene"
        if no_scene_needs_the_original() then
            fight.stage = "fight_is_over"
        end
        log("Sora lost: no message")
        return
    end
    local replacement = find_replacement()
    if replacement == nil then
        keep_original_asleep()
        go_on_without_replacement()
        return
    end
    if scene_needs_the_original() then
        show_original_in_scene()
        return
    end
    if fight.scene_is_running then
        go_on_after_scene()
    end
    keep_original_asleep()
    hold_replacement_level_with_sora()
    hold_cauldron_in_place()
    set_size_of_replacement(replacement)
    fight.frames_of_fight = fight.frames_of_fight + 1
    fight.last_hp = read_hp(replacement)
    if memory.read_unsigned_32(replacement + ENTITY_STATE) & STATE_IS_DEFEATED ~= 0 then
        fight.stage = "beaten"
        log("the replacement is beaten")
        return
    end
    bring_back_when_lost(replacement)
    call_missing_company(replacement)
    update_cauldron(replacement)
end

local function give_the_scene_its_boss()
    if not scene_runs() then
        keep_original_asleep()
        return
    end
    fade_replacement_away()
    wake_original(fight.place.only_main_body_wakes)
    fight = nil
    log("the scene has the original boss back")
end

local function end_slow_motion()
    if ReadFloat(g_GameSpeed) < NORMAL_GAME_SPEED then
        WriteFloat(g_GameSpeed, NORMAL_GAME_SPEED)
    end
end

local function slow_motion_is_over()
    if ReadFloat(g_GameSpeed) < SLOW_MOTION_LIMIT then
        fight.slow_motion_was_seen = true
        return false
    end
    return fight.slow_motion_was_seen
end

local function defeat_has_played_fully()
    local steps_of_the_defeat = fight.known_replacement.defeat_steps
    if steps_of_the_defeat == nil then
        return false
    end
    fight.game_steps_since_defeat = fight.game_steps_since_defeat + ReadFloat(textSpeed)
    return fight.game_steps_since_defeat >= steps_of_the_defeat
end

local function defeat_is_over()
    if fight.message_was_caught then
        return true
    end
    if defeat_has_played_fully() then
        return true
    end
    return slow_motion_is_over()
end

local function wait_for_the_defeat_to_end()
    if scene_needs_the_original() then
        give_the_scene_its_boss()
        return
    end
    keep_original_asleep()
    hold_replacement_level_with_sora()
    hold_cauldron_in_place()
    fight.frames_since_defeat = fight.frames_since_defeat + 1
    local replacement = find_replacement()
    local still_plays = replacement ~= nil and not defeat_is_over()
    if still_plays and fight.frames_since_defeat < fight.longest_defeat_frames then
        return
    end
    fade_replacement_away()
    fight.stage = "fading"
end

local function send_to_room(message_id, message_number)
    native.call_function(fnc_ev_send_comm, message_id, message_number)
    log("the room gets message " .. message_id .. ", " .. message_number)
end

local function move_motion_of_original_forward()
    local motion_time = fight.place.motion_time_the_room_waits_for
    if motion_time ~= nil then
        WriteFloat(find_original() + ENTITY_MOTION_TIME, motion_time)
    end
end

local function count_original_as_beaten()
    for _, entity in ipairs(find_bodies_of_original()) do
        local state = memory.read_unsigned_32(entity + ENTITY_STATE)
        memory.write_unsigned_32(entity + ENTITY_STATE, state | STATE_IS_DEFEATED)
    end
    log("the original counts as beaten")
end

local function make_party_vulnerable()
    for member = 0, PARTY_SIZE - 1 do
        local actor = ReadLong(g_SoraObjPtr + member * POINTER_SIZE)
        if actor ~= 0 then
            local flags = memory.read_unsigned_32(actor + ENTITY_FLAGS, true)
            memory.write_unsigned_32(actor + ENTITY_FLAGS, flags & ~PARTY_FLAGS_AFTER_A_DEFEAT, true)
        end
    end
end

local function allow_damage_again()
    local command_flags = memory.read_unsigned_32(g_dwCommandFlags)
    if command_flags & COMMAND_FLAG_NOBODY_TAKES_DAMAGE == 0 then
        return
    end
    memory.write_unsigned_32(g_dwCommandFlags, command_flags & ~COMMAND_FLAG_NOBODY_TAKES_DAMAGE)
    make_party_vulnerable()
    log("everybody takes damage again")
end

local function send_message_when_replacement_is_gone()
    if scene_needs_the_original() then
        give_the_scene_its_boss()
        return
    end
    keep_original_asleep()
    fight.frames_of_fading = fight.frames_of_fading + 1
    if #find_bodies_of_replacement() > 0 and fight.frames_of_fading < LONGEST_FADE_FRAMES then
        return
    end
    if find_original() == nil then
        fight = nil
        log("the room was left before the message")
        return
    end
    end_slow_motion()
    local place = fight.place
    if no_scene_needs_the_original() then
        count_original_as_beaten()
        fight.stage = "fight_is_over"
        if place.ends_without_scene then
            allow_damage_again()
        end
        if place.message_id ~= nil then
            send_to_room(place.message_id, place.message_number)
        end
        return
    end
    if place.first_message_id ~= nil then
        fight.stage = "waiting_for_middle_scene"
        send_to_room(place.first_message_id, place.first_message_number)
        return
    end
    fight.stage = "waiting_for_scene"
    move_motion_of_original_forward()
    send_to_room(place.message_id, place.message_number)
end

local function send_message_after_middle_scene()
    if scene_runs() then
        if not fight.scene_is_running then
            fight.scene_is_running = true
            wake_original(false)
            log("the scene in the middle has the original boss")
        end
        return
    end
    keep_original_asleep()
    fight.frames_without_scene = fight.frames_without_scene + 1
    if not fight.scene_is_running and fight.frames_without_scene < LONGEST_WAIT_FOR_MIDDLE_SCENE then
        return
    end
    fight.stage = "waiting_for_scene"
    send_to_room(fight.place.message_id, fight.place.message_number)
end

local STAGES = {
    fighting = go_on_with_the_fight,
    beaten = wait_for_the_defeat_to_end,
    fading = send_message_when_replacement_is_gone,
    waiting_for_middle_scene = send_message_after_middle_scene,
    waiting_for_scene = give_the_scene_its_boss,
    fight_is_over = keep_original_asleep,
}

local function list_has(list, wanted)
    for _, value in ipairs(list or {}) do
        if value == wanted then
            return true
        end
    end
    return false
end

local function list_running_fights()
    if fight ~= nil then
        return { fight }
    end
    local running_fights = {}
    for _, side_by_side_fight in ipairs(side_by_side_fights) do
        if side_by_side_fight.stage ~= "waiting" then
            table.insert(running_fights, side_by_side_fight)
        end
    end
    return running_fights
end

local function is_own_message_of_a_replacement(message_id)
    for _, running_fight in ipairs(list_running_fights()) do
        if list_has(running_fight.known_replacement.own_message_ids, message_id) then
            return true
        end
    end
    return false
end

local function is_message_of_a_fighter(message_id, message_number)
    if is_own_message_of_a_replacement(message_id) then
        return true
    end
    if message_number == CUP_MESSAGE_NUMBER then
        return true
    end
    if OTHER_FIGHT_MESSAGE_IDS[message_id] and message_number ~= 0 then
        return true
    end
    return message_id == DEFEAT_MESSAGE_ID and DEFEAT_MESSAGE_NUMBERS[message_number] == true
end

local function remember_defeat_message(running_fights)
    for _, running_fight in ipairs(running_fights) do
        if running_fight.stage == "beaten" and not running_fight.message_was_caught then
            running_fight.message_was_caught = true
            return
        end
    end
end

local function on_boss_message(message_id, message_number)
    local running_fights = list_running_fights()
    if #running_fights > 0 and is_message_of_a_fighter(message_id, message_number) then
        if message_id == DEFEAT_MESSAGE_ID then
            remember_defeat_message(running_fights)
        end
        log("caught message " .. message_id .. ", " .. message_number)
        return 0
    end
    local _, answer = native.call_function(fnc_ev_send_comm, message_id, message_number)
    return answer & 0xFFFFFFFF
end

local function music_must_go_on()
    for _, running_fight in ipairs(list_running_fights()) do
        local place = running_fight.place
        if ends_without_scene(place) or place.can_be_fought_again then
            return true
        end
    end
    return false
end

local function on_boss_fades_music(music_slot, volume, duration)
    if music_must_go_on() then
        return 0
    end
    native.call_function(fnc_bgm_set_volume_fade, music_slot, volume, duration)
    return 0
end

local function before_the_room_loads(bank_id)
    local ok, problem = pcall(prepare_room)
    if not ok then
        fight = nil
        waiting_fights = {}
        side_by_side_fights = {}
        log("could not prepare the room: " .. tostring(problem))
    end
    native.call_function(fnc_release_se_banks_by_id, bank_id)
end

local function find_fight_of_replacement(victim)
    local entity_id = memory.read_unsigned_32(victim + ENTITY_ID, true)
    for _, running_fight in ipairs(list_running_fights()) do
        if running_fight.replacement_id == entity_id then
            return running_fight
        end
    end
    return nil
end

local function replacement_never_staggers(victim)
    local fight_of_victim = find_fight_of_replacement(victim)
    if fight_of_victim == nil then
        return false
    end
    return fight_of_victim.known_replacement.never_staggers == true
end

local function script_must_see_hit(victim, hit_record)
    local fight_of_victim = find_fight_of_replacement(victim)
    if fight_of_victim == nil then
        return false
    end
    local rules = fight_of_victim.known_replacement.hits_for_the_script
    if rules == nil then
        return false
    end
    local damage_type = unflinching.damage_type_of(hit_record)
    if list_has(rules.damage_types, damage_type) then
        return true
    end
    if list_has(rules.motions, ReadInt(victim + ENTITY_MOTION, true)) then
        return true
    end
    local body_part = ReadInt(hit_record + HIT_RECORD_BODY_PART, true)
    return body_part == rules.shield_part and list_has(rules.shield_damage_types, damage_type)
end

local function watch_hit(victim, hit_record)
    local entity_id = memory.read_unsigned_32(victim + ENTITY_ID, true)
    for _, running_fight in ipairs(list_running_fights()) do
        if running_fight.cauldron ~= nil then
            local cauldron_id = running_fight.replacement_id + running_fight.known_replacement.cauldron.body_number
            if entity_id == cauldron_id then
                boss_cauldron.remember_hit(running_fight.cauldron, hit_record)
            end
        end
    end
end

local function keep_music_in_fights_without_scene()
    local music_calls = {
        fnc_bgm_set_volume_fade_field_call,
        fnc_bgm_set_volume_fade_battle_call,
    }
    for _, music_call in ipairs(music_calls) do
        local is_redirected = call_redirect.redirect_call(
            music_call,
            fnc_bgm_set_volume_fade,
            "BossSwapsFadeMusic",
            on_boss_fades_music
        )
        if not is_redirected then
            log("the music may fade out in cup fights: something else changed the music code")
            return
        end
    end
end

local function install()
    if fnc_ev_send_comm_call == nil then
        log("unknown game version")
        return false
    end
    local catches_messages = call_redirect.redirect_call(
        fnc_ev_send_comm_call,
        fnc_ev_send_comm,
        "BossSwapsSendEventMessage",
        on_boss_message
    )
    if not catches_messages then
        log("something else changed the boss message code")
        return false
    end
    local sees_room_loads = call_redirect.redirect_call(
        fnc_release_se_banks_before_room_load_call,
        fnc_release_se_banks_by_id,
        "BossSwapsReleaseSoundBanks",
        before_the_room_loads
    )
    if not sees_room_loads then
        log("something else changed the room loading code")
        return false
    end
    local prevents_staggers, problem = unflinching.start_unflinching(replacement_never_staggers, script_must_see_hit)
    if not prevents_staggers then
        log("replacements can stagger: " .. problem)
    end
    unflinching.set_hit_watcher(watch_hit)
    keep_music_in_fights_without_scene()
    log("installed")
    return true
end

local function has_a_place(boss)
    for _, place in pairs(BOSS_PLACES) do
        if place.boss == boss then
            return true
        end
    end
    return false
end

local function set_boss_swaps(new_replacements)
    for boss in pairs(new_replacements) do
        if not has_a_place(boss) then
            log("unknown boss " .. tostring(boss))
            return false
        end
    end
    if not installed then
        installed = install()
        if not installed then
            return false
        end
    end
    replacements = new_replacements
    return true
end

local function forget_fights_up_to(position)
    for _ = 1, position do
        table.remove(waiting_fights, 1)
    end
    a_fight_has_started = true
end

local function look_for_the_next_fight()
    local fights_to_check = #waiting_fights
    if a_fight_has_started then
        fights_to_check = math.min(fights_to_check, 1)
    end
    for position = 1, fights_to_check do
        fight = waiting_fights[position]
        wait_for_the_fight()
        if fight == nil or fight.stage ~= "waiting" then
            forget_fights_up_to(position)
            return
        end
    end
    fight = nil
end

local function another_fighter_still_fights()
    for _, side_by_side_fight in ipairs(side_by_side_fights) do
        if side_by_side_fight.stage == "fighting" then
            return true
        end
    end
    return false
end

local function allow_damage_for_the_next_fighter()
    if another_fighter_still_fights() then
        allow_damage_again()
    end
end

local function wait_for_a_rematch()
    fade_replacement_away()
    end_slow_motion()
    fight = new_fight(fight.place, fight.replacement_name, fight.records)
    log("the original left: the next fight gets the replacement again")
end

local function update_fight_with_rematches()
    if find_original() == nil then
        wait_for_a_rematch()
        return
    end
    if scene_runs() then
        show_original_in_scene()
        return
    end
    if fight.scene_is_running then
        go_on_after_scene()
    end
    STAGES[fight.stage]()
end

local function update_side_by_side_fights()
    local fights_to_keep = {}
    for _, side_by_side_fight in ipairs(side_by_side_fights) do
        fight = side_by_side_fight
        if fight.stage == "waiting" then
            wait_for_the_fight()
        elseif fight.place.can_be_fought_again then
            update_fight_with_rematches()
        else
            STAGES[fight.stage]()
        end
        if fight ~= nil then
            table.insert(fights_to_keep, fight)
        end
    end
    fight = nil
    side_by_side_fights = fights_to_keep
    allow_damage_for_the_next_fighter()
end

local function update_boss_swaps()
    if #side_by_side_fights > 0 then
        update_side_by_side_fights()
        return
    end
    if fight == nil then
        look_for_the_next_fight()
        return
    end
    STAGES[fight.stage]()
end

return {
    set_boss_swaps = set_boss_swaps,
    update_boss_swaps = update_boss_swaps,
}
