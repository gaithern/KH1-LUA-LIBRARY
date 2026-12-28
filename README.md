# KH1 Lua Library

A shared Lua library of helper functions for reading, writing, and manipulating
Kingdom Hearts 1 Final Mix (PC) memory, for use in [randomizer](https://github.com/gaithern/KH1-RANDOMIZER)
and other [LuaBackend](https://github.com/Sirius902/LuaBackend) mods. Supports both the
Steam and EGS builds.

## Repository Layout
Below you'll find key components of the repository and their descriptions.

- `dll/*`

  | File | Description |
  | :--- | :---------- |
  | `lua54.dll` | Bundled lua module |

- `scripts/kh1_text_box_driver.lua`
  - Runs every frame to drive the notification text box queue and clear custom text/text boxes.

- `scripts/io_packages/*`

  | File | Description |
  | :--- | :---------- |
  | `helpers/native.lua` | Calls game functions and EVDL syscalls, and allocates native memory, through cffi. See [Calling game code](#calling-game-code). |
  | `helpers/call_redirect.lua` | Points one `call` instruction in the game at a Lua function. |
  | `helpers/*` | Other generic helper lua modules. |
  | `modules/*` | Containers for complex lua function(s) pertaining to one subject area. |
  | `cffi.dll` | [cffi-lua](https://github.com/q66/cffi-lua), a C FFI for Lua, built against `dll/lua54.dll` by `build_cffi.py`. MIT, see `cffi_LICENSE.txt`. |
  | `EGSGlobal_1_0_0_10.lua` | Mapped RVAs for KH1 Epic Game Store v1.0.0.10. |
  | `json.lua` | Generic lua helper.  From [RXI's json.lua](https://github.com/rxi/json.lua). |
  | `kh1_lua_library.lua` | Main script to be used for outside mods.  Contains callers for all functionality. |
  | `memory_locations.lua` | Named save-block addresses (`saveData1`/`saveData2` + offset), loaded by `VersionCheck` after the version file. Names match `save_data_labels.json` in KH1-EVDL-TOOLS. |
  | `SteamGlobal_1_0_0_2.lua` | Mapped RVAs for KH1 Steam v1.0.0.2. |
  | `VersionCheck.lua` | [KHPCSpeedrunTools](https://github.com/Denhonator/KHPCSpeedrunTools/blob/main/1FMMods/scripts/io_packages/VersionCheck.lua)'s methodology of determining active game version. |
- `build.py`
  - Creates relevant `mod.yml` by calling `generate_mod_yml.py`. With `--cffi`, rebuilds `cffi.dll` first.
- `build_cffi.py`
  - Rebuilds `cffi.dll` from a pinned cffi-lua commit with MSYS2's UCRT64 toolchain. Only needed when changing the cffi-lua version, since the built dll is committed.
- `generate_mod_yml.py`
  - Generates `mod.yml` by iterating through `scripts/io_packages/`.
- `icon.png`
  - Icon for the mod manager.
- `LICENSE`
  - License for the project
- `mod.yml`
  - OpenKH configuration file for what relevant files are here to compile the mod for end users.
- `README.md`
  - This doc.

## Building mod/making changes
After changing scripts, run `python build.py` to regenerate `mod.yml`.

## Calling game code
Everything that runs game code is Lua, using [cffi-lua](https://github.com/q66/cffi-lua) (`require("cffi")`).

- **Calling a game function**: `helpers/native.lua`'s `call_function(rva, ...)` casts `BASE_ADDR + rva` to a
  function taking that many `uint64_t` arguments and calls it. It returns `true, result`. `call_evdl_syscall(rva, stack)`
  does the same for EVDL syscalls, with a dummy script context holding `stack`.
- **Letting the game call Lua**: `cffi.cast("<function type>", lua_function)` makes a native function pointer that
  runs the Lua function. It can be written into a function-pointer table (`modules/show_skipped_rewards.lua` swaps
  two `g_EVSyscallTable` entries this way), passed to the game as a callback (`spawn_enemy`'s file-load callback),
  or targeted by a redirected `call` or tail-call `jmp` (`helpers/call_redirect.lua`, used by `prize_popup`,
  `spawn_enemy`, `one_time_drops` and `enemy_stats`).
  Event scripts and LuaBackend's `_OnFrame` run on the same thread, so these callbacks never run at the same time as other Lua.
- **Memory that outlives a script**: `persistent_block(key, size)` returns the same zeroed block to every script and
  after every F1 reload, for the life of the game process. The 8-byte slot holding its address is a named file
  mapping view.

## Currently shipped features for modders using this project
All functions below are available on the table returned by `require("kh1_lua_library")`.

### Name tables
Named ids, so scripts don't need bare numbers. Each file returns a plain table.

| File | Example | Value |
| :--- | :------ | :---- |
| `modules.world_ids` | `WORLDS.TRAVERSE_TOWN` | World id, as returned by `get_world`. |
| `modules.room_ids` | `ROOMS.TRAVERSE_TOWN.SECOND_DISTRICT` | Room number in that world, as returned by `get_room`. It counts from 0, so it is one less than the number in the room's file name (`tw02.ard` is 1). Rooms sharing a name are numbered (`SHIP_HOLD_1`), and rooms with no known name are `ROOM_` and their number. |
| `modules.enemy_files` | `ENEMIES.DARKBALL` | Name of the enemy's AI script (`"ex_2280.bd"`), as passed to the `set_enemy_stats_handler` handler. Recolours share one script. |
| `modules.character_ids` | `CHARACTERS.DARKBALL` | Character id of a regular Heartless, as stored in its room file and passed to the `set_enemy_stats_handler` handler. |

```lua
local WORLDS = require("modules.world_ids")
```

### Helpers
| Function | Arguments | Returns | Description |
| :------- | :-------- | :------ | :---------- |
| `byte_to_bits` | `byte` | array of 8 bits | Converts a byte to an array of 8 bits (LSB first). |
| `bits_to_byte` | `bits` | byte | Converts an array of 8 bits (LSB first) back to a byte. |
| `ReadBits` | `address, absolute` | array of 8 bits | Reads the byte at `address` and returns it as a bit array. |
| `ReadBit` | `address, bit_num, absolute` | `0` or `1` | Reads a single bit from the byte at `address`. |
| `WriteBit` | `address, bit_num, value, absolute` | none | Writes a single bit into the byte at `address`. |
| `contains` | `tbl, val` | boolean | Returns true if `val` exists in table `tbl`. |
| `get_index` | `tbl, val` | index or `nil` | Returns the index of `val` in `tbl`, if present. |
| `merge_tables` | `t1, t2` | table | Appends the values of `t2` onto `t1` and returns it. |
| `GetKHSCII` | `string` | byte array | Converts a string to its KHSCII byte encoding (null-terminated). |

### Getters
| Function | Arguments | Returns | Description |
| :------- | :-------- | :------ | :---------- |
| `get_world` | none | byte | Current world ID. |
| `get_room` | none | byte | Current room ID. |
| `get_set_number` | none | byte | Set number of the current room (which version of the room is loaded). |
| `get_gummi_select` | none | byte | Current gummi menu selection. |
| `get_animation_speed` | none | float | Sora's current animation speed. |
| `get_current_animation` | none | byte | Sora's current animation ID. |
| `get_animation_time` | none | float | How long Sora has been in his current animation. |
| `get_ground_combo_length_limit` | none | byte | Sora's current ground combo length limit. |
| `get_air_combo_length_limit` | none | byte | Sora's current air combo length limit. |
| `get_stock` | none | array of 255 bytes | The full item inventory. |
| `get_stock_at_index` | `index` | byte | Item quantity at inventory index (1-based). |
| `get_sora_abilities` | none | array | All ability IDs Sora has acquired. |
| `get_shared_abilities` | none | array | All shared ability IDs the party has acquired. |
| `get_equipped_sora_abilities` | none | array | Only the Sora abilities currently equipped. |
| `get_equipped_shared_abilities` | none | array | Only the shared abilities currently equipped. |
| `get_soras_accessory_slots` | none | byte | Sora's max accessory slot count. |
| `get_soras_equipped_accessories` | none | array | Sora's currently equipped accessories. |
| `get_inputs` | none | array of 4 bytes | Raw input device state. |
| `get_spell_effectiveness` | `spell` | byte | Effectiveness of a spell by name (e.g. `"Fire"`, `"Curaga"`). |
| `get_current_hits` | none | byte | Sora's current combo hit count. |
| `get_sora_pos` | none | table `{X, Y, Z}` | Sora's current position. |
| `get_gummi_qty_at_index` | `index` | byte | Gummi item quantity at inventory index (1-based). |
| `get_btltbl_address` | none | address | Where `btltbl.bin` is loaded in memory. |
| `is_btltbl_loaded` | none | boolean | Whether `btltbl.bin` has been loaded yet. Check this before calling the btltbl setters. |

### Setters
| Function | Arguments | Returns | Description |
| :------- | :-------- | :------ | :---------- |
| `set_animation_speed` | `animation_speed` | none | Overwrites Sora's current animation speed. |
| `set_ground_combo_length_limit` | `limit` | none | Overwrites Sora's ground combo length limit. |
| `set_air_combo_length_limit` | `limit` | none | Overwrites Sora's air combo length limit. |
| `set_stock_at_index` | `index, qty` | none | Sets item quantity at inventory index (capped at 99). |
| `set_sora_walk_speed` | `walk_speed` | none | Sets Sora's walk speed. |
| `set_sora_run_speed` | `run_speed` | none | Sets Sora's run speed. |
| `set_spell_effectiveness` | `spell, value` | none | Sets a spell's effectiveness by name. |
| `set_spell_cost` | `spell, value` | none | Sets a spell's cost. Valid values: 15 = 1/2 CP, 30 = 1 CP, 100/200/300 = 1/2/3 MP. |
| `set_weapon_stats` | `character, weapon_number, stats` | none | Sets a weapon's stats in `btltbl.bin`. `character` is `"Sora"`, `"Donald"`, or `"Goofy"`; `weapon_number` is the weapon's position in that character's list (1-based, game order). `stats` is a table with any of `STR`, `CRR` (crit rate), `CRB` (crit bonus), `REC` (recoil), `MP`. |
| `set_party_level_up_table` | `party_member, stats, abilities` | none | Overwrites a party member's level-up tables in `btltbl.bin` (1 Donald, 2 Goofy, 3-8 world party members). `stats` and `abilities` are arrays of reward codes, the first entry being LV 2: 1 HP, 2 MP, 3 AP, 4 STR, 5 DEF, 6 item slot, 7 accessory slot, `0x80 + id` an ability. |
| `set_attack_animation_data` | `index, animation_data` | none | Overwrites an attack animation data entry (byte array). |
| `set_command_data` | `index, command_data` | none | Overwrites a command menu data entry (byte array). |
| `set_gummi_qty_at_index` | `index, qty` | none | Sets gummi item quantity at inventory index (capped at 99). |

### Advanced
| Function | Arguments | Returns | Description |
| :------- | :-------- | :------ | :---------- |
| `make_sora_actionable` | none | none | Clears the flag on Sora's object that locks him out of acting. |
| `calculate_ground_combo_limit` | none | integer | What Sora's ground combo limit should be, based on equipped Combo Plus abilities. |
| `calculate_air_combo_limit` | none | integer | What Sora's air combo limit should be, based on equipped Air Combo Plus abilities. |
| `enable_ability` | `ability` | none | Force-enables an ability by name (e.g. `"Dodge Roll"`, `"Guard"`) even if unowned/unequipped. |
| `give_sora_ability` | `ability_value` | none | Grants Sora an ability by ID (unequipped). |
| `give_party_member_ability` | `party_member`, `ability_value` | none | Grants a party member (1 Donald, 2 Goofy, 3+ world party members) an ability by ID (unequipped). |
| `give_shared_ability` | `shared_ability_value` | none | Grants the party a shared ability by ID (unequipped). |
| `force_scan` | `on` | none | ASM patch that forces Scan on/off. Credits to KSX. |
| `force_combo_master` | `on` | none | ASM patch that forces Combo Master on/off. Credits to KSX. |
| `allow_summon_anywhere` | `on` | none | ASM patch that allows summons outside of combat. Credits to KSX. |
| `allow_midair_dodge_roll_guard` | `on` | none | ASM patch that allows dodging/guarding in mid air. Credits to KSX. |
| `allow_air_items` | `on` | none | ASM patch that allows item use in mid air (currently affects mid-air spells too). Credits to KSX. |
| `multiply_summon_time` | `mult` | none | Multiplies the summon duration factor. Credits to KSX. |
| `is_pressed` | `button_array, only` | boolean | True if all buttons in `button_array` (e.g. `{"L1", "Triangle"}`) are pressed. With `only`, no other buttons may be held. |
| `is_in_gummi` | none | boolean | True while in a Gummi mission. |
| `sora_koed` | none | boolean | True if Sora's current HP is 0. |
| `ko_sora` | none | none | Triggers the in-game event script that KOs Sora. |
| `heartless_angel_sora` | none | none | Sets Sora's HP to 1 and MP to 0. |
| `set_damage_cap` | `enabled` | none | `true`: normal per-enemy damage caps. `false`: never cap. |
| `spawn_prize` | `item_id` | boolean | Calls the in-game function to spawn a map prize at Sora's position. |
| `spawn_enemy` | `model_path, x, y, z` | `boolean, reason` | Spawns an enemy by model path.|
| `play_se2` | `se_id, param_2` | boolean | Plays a sound effect using the in-game function. |
| `apply_world_set_row` | `world_id, set_index` | none | Applies one row of `allset.set` (the game's pre-authored per-room map states) to a world. |
| `show_prompt` | `input_title, input_party, duration, colour` | boolean | Shows level-up-style prompts over party members. `input_title` and `input_party` are tables indexed 1-3 (Sora/ally 1/ally 2); each party entry is 1-2 lines of text. |
| `show_custom_item_popup` | `text` | boolean | Forces a map-prize pickup popup with custom text. |
| `update_prize_popup` | none | none | Clears the custom popup text once the popup closes. The library's driver script already calls this every frame. |
| `set_show_skipped_rewards` | `turn_on` | boolean | Ends a cutscene skip right before a gift popup opens, so the reward is shown. |
| `set_skip_summon_animations` | `turn_on` | boolean | Shortens the summon opener (camera swing, fades and the first three step durations). The entrance itself needs edited `xs_*.dat` event scripts, which the calling mod ships. Returns false if the call sites don't look as expected. |
| `set_one_time_drops` | `locations` | boolean | Makes enemy drop tables into one-time drops. Each location is `{tables = {{bd_name = "ex_2440.bd", offset = 0x4F8}, ...}, flag_address, flag_bit, item}`: while the save bit `flag_bit` (1-8) at game-relative `flag_address` is clear and no copy is on the ground, a kill that rolls any listed table drops `item` guaranteed (written into an empty item slot of the table for that roll only). Picking it up sets the bit. Calling it again replaces the list. Returns false if the hooks can't be installed. |
| `update_one_time_drops` | none | none | Sets a location's flag bit once its drop is picked up. The library's `kh1_one_time_drops_driver.lua` script already calls this every frame. |
| `set_enemy_stats_handler` | `handler` | boolean | Lets a script change an enemy's stats when it loads them. The game calls `handler(bd_name, page, read_page, character_id)` each time an enemy's AI script picks a stat page: `bd_name` is like `"ex_2010.bd"`, `page` is the page number it picked (for an enemy file whose stat pages are not at the start of its script, such as a converted enemy, `bd_name` is nil, `page` is 0 and only page 0, the one it picked, can be read), and `read_page(number)` returns any of its pages as a table (`hp`, `atk_level`, `def_level`, `min_damage_taken`, `max_damage_taken`, `mp_recovery_on_hit`, `knockback_weight`, `exp`, `hit_sound`, `outgoing_damage`, `party_avoid_flags`, `resistances[0-15]`). `character_id` is the id the room file gives that spot, which stays the same when another enemy's model is loaded there (nil if the enemy has no spot). Return a table with only the fields to change, or nil to change nothing. Enemies already in the room keep their stats. `nil` turns it off. Returns false if the hook can't be installed. |
| `queue_text_box` | `{text, duration, sound, style, x, y, width, height, tail, auto_width}` | boolean | Queues a notification text box on the shared notification window. Only `text` is required. |
| `close_text_box` | none | boolean | Closes the notification window. |
| `update_text_boxes` | none | none | Feeds held messages, plays their sounds and repairs the window after an event script load. The library's driver script already calls this every frame; outside consumers shouldn't need to use this. |
| `is_text_box_busy` | none | boolean | True while the notification window is open. |
| `text_box_pending` | none | integer | Number of messages still held or waiting on the window's queue. |
