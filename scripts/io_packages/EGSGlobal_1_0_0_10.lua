-- Current Versions are 1.0.0.2 (Steam) and 1.0.0.10 Epic Games Store
-- shared
animSpeed = 0x23405CC
beepHack = 0x26C09C
blackFade = 0x4DD3F8
buttonTypes = 0x2E20F20
closeMenu = 0x2E94BA0
cutscene = 0x233F1F4
cutsceneFlagBase = 0x2DEB265
damageCapBranch = 0x2BDAA8
deathPointer = 0x2398838
dest = 0x508280
dialog = 0x299C508
fadeBase = 0x23407D0
gummiSelect = 0x507D7C
gummiStart = 0x507C90
hookship = 0xED751E
inCutscene = 0x237CEE0
inGummi = 0x50832D
inputAddress = 0x23413B4
maxHP = 0x2DE9D66
menu = 0x232E980
menuButtonCount = 0x2E20F1C
menuFunction = 0x2E20FA8
menuItemSlotCount = 0x2E937D2
menuMaxButtonCount = 0x2E937D0
minitimer = 0x232EA04
minigameTimerState = 0x232EA14
reports = 0x2DEB720
room = 0x2340EC4
saveOpenAddress = 0x232E984
skippable = 0x2398864
soraHP = 0x2D5D64C
soraHUD = 0x2812E9C
stateFlag = 0x2867CD8
summoning = 0x2D619AC
textProg = 0x232E974
warpTrigger = 0x22ECA8C
warpType1 = 0x23405C0
warpType2 = 0x22ECA90
white = 0x234081C
world = 0x2340ECC

-- rando shared
ardOff = 0x2398F30
khamaActive = 0x2D38AB0
OCseed = 0x238D800
roomWarp = 0x2340EF4
soraPointer = 0x2538A10
soraStats = 0x2DE9D96
theonActive = 0x2D3A220
worldFlagBase = 0x2DEBEB0
worldWarp = 0x2340EF0

-- 4:3
height = 0x3B45A4

-- achievements
ach = 0x21AB928

-- auto attack
attackCommand = 0x52960C
attInp = 0x23413B5
fireState1 = 0x23D4980
fireState2 = 0x232E7C4
swapped = 0x22DB02E

-- rando chaos
anims = 0x2D2E130
attackElement = 0x2D282B8
commandMenuPointer = 0x2D37750
donaldPointer = 0x2D37C88
goofyPointer = 0x2D37C90
moveSpeed = 0x2D5D518
musicBaseSpeed = 0
musicPointer = 0x232E910
musicSpeedHack = 0xA778B
soraResist = 0x2D5D588
weaponSize = 0xD2EFA0

-- consistent finishers
gravBreak = 0x3ED3E8
zantHack = 0x2A4E48
zantValue = 0

-- early skip
skipArray1 = 0x1786FC
skipArray2 = 0x17871C
skipArray3 = 0x17D543
skipFlag1 = 0x2340938
skipFlag2 = 0x2340E20

-- rando enemy
bossAdjustAddresses = {
	0x6DC674, 0x70E304, 0x2340F14, 0x2D37CA0, 0x2D38150,
	0x2D38600, 0x2D38F74, 0x2D398C0, 0x2D398D4, 0x2D3B030,
	0x2D3B4E0, 0x2D3B990, 0x2D3BE40, 0x2D3D100, 0x2D3DA60,
	0x2D3E3C0, 0x2D42EC0, 0x2D46BB0, 0x2D5D74C, 0x2D5D94C,
	0x2D5DA4C, 0x2D5DE4C
}
enemyAddresses = {
	0x7E53C0, 0x839AC0, 0x8561C0, 0x8A9140, 0x8A9180,
	0x8A91C0, 0x8CB400, 0x8D3CC0, 0x8D5400, 0x8E5140,
	0x918E40, 0x91EEC0, 0x927080, 0x952000, 0x954940,
	0x957C40, 0x95DD40, 0x95DF40, 0x9605C0, 0x9610C0,
	0x961180, 0x971140, 0x976F40, 0x97FEC0, 0x97FF00,
	0x9843C0, 0x98CC80, 0x98CCC0, 0x98CD00, 0x997200,
	0x997240, 0x997280, 0x997E00, 0x9A06C0, 0x9A8E20,
	0x9A9500, 0x9A9580, 0x9AC740, 0x9B0F40, 0x9B75C0,
	0x9BCDC0, 0x9C4C00, 0x9C86C0, 0x9C8740, 0x9C8780,
	0x9C87C0, 0x9CEB40, 0x9CEE80, 0x9CFA00, 0x9D3600,
	0x9D3740, 0x9D5880, 0x9D5BE0, 0x9D6EC0, 0x9DBBC0,
	0x9E29A0, 0x9E4480, 0x9E4540, 0x9E7B20, 0x9F76C0,
	0x9F8900, 0x9FC400, 0x9FEA00, 0xA062C0, 0xA0B340,
	0xA24700, 0xA24780, 0xA26800, 0xA2EDC0, 0xA4CA40,
	0xA58840, 0xA66EC0, 0xA869C0, 0xA91280, 0xA913C0,
	0xA9BB00, 0xA9BB40, 0xAC4B00, 0xAC4B40, 0xAC4C00,
	0xAC4C40, 0xAC4C80, 0xAD4840, 0xAD4880, 0xAD48C0,
	0xAD4900, 0xAD4940, 0xAD4980, 0xAD49C0, 0xAD4B00,
	0xAD4BA0, 0xAE9F80, 0xB0EEC0, 0xB0EF00, 0xB0EFA0,
	0xB1B080, 0xB1B540, 0xB1D8C0, 0xB5EDC0, 0xB60540,
	0xB60800, 0xBB4EC0
}
bittestRender = 0x232E7F0
combo = 0x2DE6834
cutsceneFlags = 0x2DEB260
floorStatus = 0x52997C
glideBarrier = 0x5079D8
inTournament = 0x238D7F8
wall = 0x6DC694

-- fast camera
cameraCenter = 0x2538AB4
cameraInputH = 0x23413E0
cameraInputV = 0x23413E4
curSpeedH = 0x2538854
curSpeedV = 0x2538850
speed = 0x507AAC

-- faster dialogue
textSpeed = 0x23405DC
textTrans = 0x22ECB74

-- hook ship
debug1Value = 1
neverland = 0x2DEBC57
posDebug1 = 0x232E720
posDebug2 = 0x25389E4
posDebugString = 0x3EB1C8

-- instant gummi
monstro = 0x2DEBC5A
normalDrive = 0x268A26C
worldWarpBase = 0x50F9FA
worldWarpBase2 = 0x50FA6A

-- rando some logic
animHalfPointersAddress = 0x286A818
ardoffsetClock = 0x2399290
battleLevel = 0x2DEB724
characters = 0x2DEB444
chestTable = 0x529A60
chestsOpened = 0x2DEA378
chronicles = 0x2DEB6FB
collectedFruits = 0x232EA08
currentTerminus = 0x2396CE4
donaldAbilityTable = 0x2D27660
donaldStatTable = 0x2D275F8
emblemCount = 0x2DEBC0D
emblemDoor = 0x2DEBC1C
enableRC = 0x2DEA5D4
evidence = 0x2DEAB68
evidenceActiveBizarre = 0x2D3D5B0
evidenceActiveForest = 0x2D3DF10
experienceMult = 0x2D5D500
goofyAbilityTable = 0x2D277F8
goofyStatTable = 0x2D27790
gummiFlagBase = 0x2DEBC50
halfPointersAddress = 0x2EE4730
infoBoxNotVisible = 0x23D4C10
instantGummiFix = 0x25389C8
inventory = 0x2DEA1FA
itemDropID = 0x284E348
itemTable = 0x2D25198
jumpHeights = 0x2D237EC
language = 0x2E1BF2B
libraryFlag = 0x2DEBE83
lockMenu = 0x232E98C
magicFlags = 0x2DEB97E
magicLevels = 0x2DEA1F2
menuCheck = 0x2E93218
mermaidKickSpeed = 0x3F088C
OCCupDialog = 0x239AA30
OCCupUnlock = 0x2DEBB60
oppositeState = 0x2DEBA18
oppositeTrigger = 0x2DEAA7D
party2 = 0x2E20F65
poohProgress = 0x2DEBAA8
poohProgress2 = 0x2DEB180
randoInitCheck = 0x7AD1E8
RCName = 0x2867710
report1 = 0x1D07884
rewardTable = 0x2D2FDE8
roomWarpRead = 0x232E908
saveData1 = 0x2DEA960
saveData2 = 0x2DEB960
savedFruits = 0x2DEBA9E
sharedAbilities = 0x2DEA2F9
shopTableBase = 0x4FF3C4
shopTableGummiBase = 0x4FFA60
shortcuts = 0x2DEA5A4
slideActive = 0x2D40490
sliderProgress = 0x2DEBA99
soraAbilityTable = 0x2D27338
soraAbilityTable2 = 0x2D27268
soraAbilityTable3 = 0x2D272D0
soraStatTable = 0x2D27200
summons = 0x2DEA530
summonsReturned = 0x2DEAA8C
superglideBaseSpeed = 0
superglideSpeedHack = 0x2B08F4
superglideSpeedTable = 0x4308B4
synthItems = 0x548580
synthRequirements = 0x5483A0
terminusTeleUsable = 0x2396C24 -- On: 4378 Off: 4294957296
terminusTeleVisible = 0x2678E48 -- On: 1166594048 Off: 3323740160
textBox = 0x23D4D64
textPointerBase = 0x2B9CC80
trinityUnlock = 0x2DEB97B
unequipBlacklist = 0x546020
unlockedWarps = 0x2DEBC5F
warpCount = 0x50FACC
warpDefinitions = 0x232E900
waterwayCutsceneFlag = 0x2DEAA72
waterwayGate = 0x2DEB9CD
waterwayTrinity = 0x2DEBA11
weaponTable = 0x2D2CC68
worldMapLines = 0x2DEBC72
worldWarps = 0x50F9E8

-- ASL shared
gummiInventory = 0x2DF5BDC
magicUnlock = 0x2DE9DD4
party1 = 0x2DEA1EF
soraCurAbilities = 0x2DE9DA4

-- save anywhere
cam = 0x507AA8
config = 0x2E00160
continue = 0x2E00960
cutSceneAspect = 0x4DE242
deathCheck = 0x299F20
saveAnywhere = 0x2355254
settingsMenuAllowed = 0x21AB9F8
title = 0x2340E38
titlescreenamvtimer = 0x2EE9954
titlescreenpicture = 0x2EE9968

-- unlock 0 volume
volumeZero = 0x3D9B94

-- write synthesis item names
synthItemSelected = 0x2E9A918

-- atlantica clams in battle and locking
evdlPointer = 0x234F188

-- bambi rewards
bambi = 0x1AFD304

-- summon anywhere
summonanywhere1 = 0x286E1A
summonanywhere2 = 0x286E2C
summonanywhere3 = 0x292689

-- air items
airitems1 = 0x29224F
airitems2 = 0x2A15DD

-- current hits
currentHits = 0x296BC21

-- summon time
summonTime = 0x287131

-- interaction
chests_interaction = 0x2B3904
examine_interaction = 0x2929F9
talk_interaction = 0x292A39
trinity_interaction = 0x1A2DAF

-- show prompt
boxMemory = 0x283BD90
textMemory = 0x2DC3068
colorBox = 0x528710
colorText = 0x528750

fnc_enqueue_levelup_prompt = 0x2703D0

-- giftTableScale fix
giftTableScale = 0x1B5D0C

-- battleModeCheck
battleModeCheck = 0x1AB266

-- synthesisItemNames
UK_Word = 0x2E1B660

fnc_spawn_prize = 0x2BDD50
fnc_spawn_prize_call_enemy_drops = 0x2A9CDF
fnc_spawn_enemy_drops = 0x2A9AB0
fnc_spawn_enemy_drops_jump_bd_7a = 0x2BA4CD
fnc_spawn_enemy_drops_jump_bd_d7 = 0x2BA535
world_map_battle_levels = 0x268A120
fnc_apply_bd_battle_params = 0x2A3750
fnc_apply_bd_battle_params_jump = 0x2B9C6F
g_prize_pool = 0x2DE9820
g_prize_serial = 0x2DE9810
fnc_update_widget_queue = 0x2A9750
fnc_spawn_world_gimmick_entity = 0x28EBD0
placementTablePtr = 0x296C030
placementTableCount = 0x296C028
fnc_resolve_resource_handle = 0x38B0B0
handle_table_is_full_code = 0x38B209
handle_choose_table_code = 0x38B23D
speciesResourceTable = 0xD2B880
fnc_load_gimmick_assets = 0x283D60
loadedSpeciesPtrTable = 0x286A818
fnc_mint_resource_handle = 0x38B080
fnc_reverse_blob_to_slot_ptr = 0x283C30
fnc_reverse_blob_to_slot_ptr_call_1 = 0x28585A
fnc_reverse_blob_to_slot_ptr_call_2 = 0x28652E
fnc_queue_file_load_to_address = 0x289A80
fnc_blob_reloc = 0x1D5AD0
fnc_blob_fixup_a = 0x1DDF20
fnc_blob_fixup_b = 0x2B4C60
fnc_motion_fixup = 0x283F90
fnc_async_load_job_callback = 0x2842A0
fnc_velocity_blend_util = 0x2B3CB0
fnc_party_ability_index_resolve_call = 0x1D4192
fnc_iterate_live_entities = 0x28F990
resource_handle_bucket_table = 0x2EE4730
fnc_show_item_message = 0x2712A0
fnc_item_popup_text_hook = 0x27141C
fnc_item_popup_text_resume = 0x271424
fnc_item_popup_text_call_target = 0x27C2C0
fnc_item_popup_tick = 0x271860
fnc_item_popup_tick_resume = 0x271866
g_item_popup_state = 0x284E340
fnc_item_popup_name_call = 0x27140D
fnc_resolve_item_name_ptr = 0x28D820
fnc_000_open_window = 0x1B72A0
fnc_001_display_message = 0x1B6C80
fnc_002_close_window = 0x1B5FB0
fnc_0B1_open_window_no_close = 0x1B7020
g_EVSyscallTable = 0x4FB550
fnc_end_event_skip = 0x19FFE0
fnc_005_set_window_type = 0x1B77A0
fnc_003_set_window_position = 0x1B7620
fnc_004_set_window_size = 0x1B7680
fnc_16D_set_window_width_auto = 0x1B5B30
fnc_050_set_window_tail_type = 0x1B7760
fnc_116_game_over = 0x1AA940
fnc_trigger_ko_event_script = 0x1C2280
fnc_display_message_text_hook = 0x1B6D1C
fnc_display_message_text_resume = 0x1B6D24
g_pEVStringDataPtr = 0x23927C0
g_EVScriptLoaded = 0x238D7F8
g_EVWindowState = 0x23957C4
g_EVWindowMsgCount = 0x23967D0
g_EVWindowMsgQueue = 0x23957D0
g_EVWindowMsgPosition = 0x23D4C10
g_EVWindowActivity = 0x23957C0
g_EVWindowStateArray = 0x23967F0
g_EVWindowTemplates = 0x23D4F60
g_EVScreenBoxes = 0x23D4C20
g_EVWindowWidthPad = 0x22ECBA4
g_EVCutsceneCheck = 0x2340E3C
fnc_display_message_anim_hook = 0x1B6FE3
fnc_play_se2 = 0x1766F0
fnc_display_message_anim_resume = 0x1B6FEC
fnc_display_message_anim_call_target = 0x174400
g_GameSpeed = 0x23405CC
g_BossDefeatEffect = 0x23405E8
g_BossDefeatEffectStart = 0x23407FC
fnc_apply_actor_status_effect = 0x2ABFD0
fnc_release_species_slot_run  = 0x283760
fnc_claim_species_slot_run    = 0x284010
syscall_battle_check = 0x1AB26E
g_WorldNumber = 0x2340E5C
g_AreaNumber  = 0x2340EC4
g_SetNumber   = 0x2340EC8
g_SoraObjPtr            = 0x2D37C80
g_dwCommandFlags = 0x2D54438
g_PartyMember1ObjectPtr = 0x2D37C88
g_PartyMember2ObjPtr    = 0x2D37C90
entityPoolBase          = 0x2D37CA0
text_slot_table_base = 0x2678C80
fnc_apply_allset_row = 0x17AB90
g_SummonStepTable = 0x528F30
fnc_summon_camera_swing_call = 0x287BAF
fnc_summon_fade_out_call = 0x287B9E
fnc_summon_fade_in_call = 0x2876E9
fnc_config_menu_update = 0x2F7DD0
fnc_config_help_update = 0x2F7D60
g_ConfigMenuDescriptor = 0x547090
g_ConfigHelpDescriptor = 0x546E50
g_ConfigHelpMsgTable = 0x5470C0
g_ConfigValueColors = 0x547130
g_ConfigMenuRow = 0x2E998F8
g_MenuPadState = 0x2E96320
g_MenuRowHeight = 0x546050
g_MenuRowGap = 0x546058
fnc_menu_window_is_active = 0x2E2E40
fnc_menu_draw_text = 0x2D5590
fnc_menu_draw_selection_bar = 0x2F0740
fnc_menu_play_sound = 0x177F60
g_ConfigLabelMsgTable = 0x547100
g_ConfigDifficultyMsgTable = 0x547120
g_MenuSpriteInfo = 0x2E91FF0
fnc_menu_render_sprite = 0x2ECAA0
fnc_menu_create_window = 0x2E3660
fnc_menu_last_child = 0x2E3130
fnc_menu_close_window = 0x2E1930
fnc_menu_set_child = 0x2E0A00
fnc_menu_set_parent = 0x2E0A60
fnc_menu_bring_to_front = 0x2E3A60
fnc_menu_list_cursor_update = 0x2ED230
fnc_menu_list_cursor_row = 0x2ED030
fnc_menu_move_cursor_sprite = 0x2D75A0
fnc_menu_draw_string = 0x2E9890
g_MenuTextStyles = 0x52B8F0
g_MenuTextSize = 0x546054
g_MenuConfirmMask = 0x546390
g_MenuCancelMask = 0x546394
g_HelpTextY = 0x2E96188
g_HelpTextSizeObject = 0x2E96180
fnc_pad_write_buttons = 0x2892A0
fnc_pad_write_buttons_call = 0x28900F
fnc_main_menu_update = 0x2D1690
g_MainMenuDescriptor = 0x52BC10
g_MainMenuItems = 0x2E1FF10
g_MainMenuItemCount = 0x2E1FF30
g_MainMenuItemDescriptors = 0x52B780
g_MainMenuItemOpeners = 0x52B7C0
g_ConfigHeaderDescriptor = 0x546E80
fnc_menu_draw_pill_text = 0x2F1510
fnc_main_menu_help_update = 0x2D1620
g_MainMenuHelpDescriptor = 0x52B730
g_MainMenuItemHelpMsgTable = 0x52BCA8
g_MainMenuCursorRow = 0x2E1FF34
g_MenuWindowPool = 0x2E93160
g_pTextListHead = 0x2B9CC80
g_apResourceHandleBuckets = 0x2EE4730
g_nAppMode = 0x23405C0
g_nTitleState = 0x2EE9968
g_nMenuActive = 0x2E1FF3C
g_nTitleIdleTimer = 0x2EE9954
g_dwScreenClearColor = 0x23407C0
fnc_add_menu_job = 0x282500
fnc_menu_reset_windows = 0x2E3490
fnc_menu_set_active = 0x2D2F50
fnc_menu_update_windows = 0x2E19B0
fnc_menu_open_window_count = 0x2E2ED0
fnc_menu_pad_replay = 0x2F4300
fnc_menu_cursor_init_colors = 0x2D7050
fnc_menu_cursor_reset = 0x2D7C30
fnc_menu_cursor_set_position = 0x2D76E0
fnc_menu_cursor_fade_in = 0x2D7B60
fnc_menu_cursor_hide = 0x2D7BF0
fnc_menu_cursor_draw = 0x2D77C0
g_nPauseState = 0x232E9B4
g_nPauseReason = 0x232E984
g_dwPauseReasonLocked = 0x232E9A4
g_dwPauseDisabled = 0x232E9B8
g_dwPauseBlocked = 0x2341170
fnc_set_objects_paused = 0x1DEB10
g_dwWorldFadeAlpha = 0x233F1F0
g_dwWorldFadeWhite = 0x233F1F8
fnc_draw_3d_fade = 0x182180
species_owner_table = 0x286A7D0
gimmick_job_pool = 0x28695B0
fnc_drop_resources_in_range = 0xE38C0
game_mesh_records = 0x24025B8
game_task_lists = 0x23E2330
mesh_limit_code = {
    mesh_record_instructions = { 0x1D27C4, 0x1D29A1, 0x1D2C89, 0x1D2E24, 0x1D3132, 0x1D3D53 },
    mesh_places_words = { 0x1D27A7, 0x1D2993, 0x1D2C7B, 0x1D2E16, 0x1D3D4F },
    mesh_buffer_size_word = 0x1D312E,
    task_list_instruction = 0x1C9692,
    task_list_size_word = 0x1C968E,
}
game_model_records = 0x23FE658
game_matrix_handles = 0x23FE1D4
game_model_order = 0x24317E0
game_drawing_memory = 0x299CC60
drawing_piece_list = 0x2B9CC60
drawing_piece_cursor = 0x2BA1C60
character_limit_code = {
    model_record_instructions = { 0x1D2239, 0x1D2B2F, 0x1D302A },
    model_places_bytes = { 0x1D2231, 0x1D2B23 },
    model_buffer_size_word = 0x1D3026,
    matrix_handle_instructions = { 0x1D2FAD, 0x1D3DD4 },
    matrix_handles_offset_word = 0x1D2097,
    buffer_step_in_rcx = { 0x1D2072, 0x1D3DC5 },
    buffer_step_in_rbx = 0x1D2FA5,
    model_order_instruction = 0x1D3050,
}
drawing_memory_code = {
    memory_start_instruction = 0x28B840,
    memory_end_instruction = 0x28B92B,
    first_piece_instructions = { 0x28B85B, 0x28B8BC },
    first_piece_address_instruction = 0x28B824,
    pieces_end_instruction = 0x28B8B2,
    last_piece_address_instruction = 0x28B82D,
    piece_count_word = 0x28B8EC,
}
fnc_area_load_assets_step = 0x286A50
fnc_area_load_assets_step_jump = 0x285C31
species_slot_code = {
    area_start_instructions = { 0x2837C9, 0x2839FD, 0x283C30, 0x283D2C, 0x283DA7, 0x284157, 0x28435D, 0x28F089 },
    sound_sweep_start_instruction = 0x283E21,
    sound_sweep_end_instruction = 0x283E28,
    shift_bytes = { 0x2837C8, 0x2837DC, 0x283BE6, 0x283C3D, 0x283D28, 0x283D94, 0x28416E, 0x284352, 0x28437D, 0x28F085 },
    size_minus_one_words = { 0x284369, 0x284371 },
    size_word = 0x283E8B,
}
fnc_ev_send_comm = 0x1A29B0
fnc_ev_send_comm_call = 0x2BA54E
fnc_bgm_set_volume_fade = 0xD2B60
fnc_bgm_set_volume_fade_field_call = 0x2BA16D
fnc_bgm_set_volume_fade_battle_call = 0x2BA17F
fnc_release_se_banks_by_id = 0x2934D0
fnc_release_se_banks_before_room_load_call = 0x285C03
fnc_ev_start_room_script = 0x190690
fnc_ev_start_room_script_call = 0x285B11
fnc_count_enemies_in_zone = 0x2A8AC0
fnc_count_enemies_in_zone_script_call = 0x1AD441
fnc_find_existing_gimmick_of_type = 0x2856D0
fnc_find_existing_gimmick_of_type_spawn_call = 0x28EC01
enemy_script_buffers_in_use = 0x2DE5BE0
fnc_hit_dispatch_to_victim = 0x2B59F0
fnc_hit_dispatch_to_victim_call_process_reactions = 0x2B6CD0
g_dwRoomScriptVars = 0x2DB855C
fnc_send_actor_message = 0x295B10
