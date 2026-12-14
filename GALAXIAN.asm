;==============================================================================
;  GALAXIAN.ASM - "Galaxy Raid", a Galaxian-style shooter for DOS
;                 (x86 real mode, 8086 instruction set, VGA mode 13h, PC speaker)
;
;  Built on ENGINE.ASM. Three game modes, chosen in the main menu:
;    S  CLASSIC   - waves of aliens (purple, green, yellow), 3 ships
;    A  VS AI     - 1 vs 1 duel against a computer-controlled ship
;    P  VS P2     - 1 vs 1 duel, two players on one keyboard
;  In the duels, power-ups appear at random spots in the middle of the
;  screen; the first player to SHOOT one gets it.
;
;  Same four modules as the base:
;    MODULE 1  MAIN EVENTS   EVT_* SND_* RNG_*  game loop, scenes, modes,
;                                               lives, win/lose, sound player
;    MODULE 2  INTERACTIONS  INP_* PLY_* AI_* PROJ_* PSHOT_* ESHOT_* ENM_*
;                            PU_* COL_* REACT_* keyboard, ships, CPU rival,
;                                               bullets, aliens, power-ups
;    MODULE 3  MENU          MENU_* UI_*        title, modes, end screen, texts
;    MODULE 4  PAINT         GFX_*              video mode, clearing, sprites,
;                                               text, HUD
;
;  Search tags:
;    [EDIT]  value, table or logic meant to be tuned
;    [COLOR] a VGA mode 13h palette index
;    [SFX]   a place where a sound effect is triggered
;    [HOOK]  empty spot reserved for new behaviour
;    [NOTE]  explanation of a non-obvious routine or hardware detail
;    [BASE]  what this replaced / reused from ENGINE.ASM
;
;  Build (16-bit DOS .EXE):
;    MASM 5.x : masm galaxian.asm;   link galaxian.obj;
;    MASM 6.x : ml galaxian.asm
;    TASM     : tasm galaxian.asm    tlink galaxian.obj
;==============================================================================


;==============================================================================
;  CONFIGURATION  -  [EDIT] gameplay tuning
;
;  [NOTE] TIME BASE: EVT_WAIT_TICK (kept from the base) advances one frame
;  each time the DOS clock changes, 18.2 times per second. Timers are frame
;  counts written as multiples of CFG_FPS, so "CFG_FPS" means one second.
;==============================================================================
CFG_FPS             EQU 18

;---- Fire rates (timers / thresholds) -------------------------------------------
CFG_PLAYER_FIRE_FRAMES EQU CFG_FPS      ; normal shot: 1 per second (key held)
CFG_ENEMY_FIRE_FRAMES  EQU CFG_FPS      ; green & yellow aliens: 1 per second
CFG_RAGE_FIRE_FRAMES   EQU CFG_FPS/2    ; rage: automatic, 2 per second
CFG_FIRST_SHOT_DELAY   EQU CFG_FPS/3    ; alien's first shot after diving

;---- Power-ups ---------------------------------------------------------------------
CFG_RAGE_FRAMES     EQU CFG_FPS*8       ; rage mode lasts 8 s
CFG_SHIELD_HITS     EQU 3               ; impacts absorbed by the shield (1..9)
CFG_PU_SPEED        EQU 2               ; classic: falling speed, px/frame

;---- Lives / respawn -----------------------------------------------------------------
CFG_LIVES           EQU 3               ; 1..9 (one HUD digit), every mode
CFG_RESPAWN_FRAMES  EQU CFG_FPS*2       ; wait after losing a life
CFG_INVULN_FRAMES   EQU CFG_FPS*2       ; blinking, cannot be hit, after spawn
CFG_WAVES_TO_WIN    EQU 3               ; classic: clear this many waves (1..9)

;---- Screen --------------------------------------------------------------------------
CFG_SCREEN_W        EQU 320
CFG_SCREEN_H        EQU 200
CFG_BOUNDS          EQU 6               ; side margin for the ships
CFG_HUD_HEIGHT      EQU 16              ; upward bullets vanish above this line

;---- Ships -----------------------------------------------------------------------------
CFG_PLAYER_START_X  EQU 154
CFG_PLAYER_Y        EQU 184             ; player 1 (bottom)
CFG_P2_Y            EQU 20              ; player 2 / CPU (top, below the HUD)
CFG_PLAYER_SPEED    EQU 5               ; px/frame
CFG_MUZZLE_DX       EQU 5               ; bullet spawn X relative to the ship
CFG_MUZZLE_DY       EQU 6               ; P1 fires this far above its top edge
CFG_P2_MUZZLE_DY    EQU 8               ; P2 fires from its lower edge
CFG_PSHOT_SPEED     EQU 10              ; keep < ship height + bullet height

;---- 1 vs 1 duel ------------------------------------------------------------------------
CFG_AI_SPEED        EQU 3               ; CPU ship speed, px/frame (yours: 5)
CFG_AI_DEAD_ZONE    EQU 3               ; CPU ignores offsets smaller than this
CFG_AI_AIM          EQU 6               ; CPU fires when this close to target
CFG_AI_PU_OFFSET    EQU 2               ; lines the CPU muzzle up with a power-up
CFG_DUEL_PU_FIRST   EQU CFG_FPS*4       ; first power-up after 4 s
CFG_DUEL_PU_DELAY   EQU CFG_FPS*5       ; next one after 5 s ...
CFG_DUEL_PU_DELAY_RAND EQU CFG_FPS*5    ; ... plus a random 0..5 s
CFG_DUEL_PU_LIFE    EQU CFG_FPS*6       ; vanishes after 6 s if nobody shoots it
CFG_DUEL_PU_Y_MIN   EQU 80              ; random spawn band (middle of screen)
CFG_DUEL_PU_Y_RANGE EQU 40

;---- Aliens (classic mode) ------------------------------------------------------
CFG_FORM_SPEED      EQU 1               ; formation sway, px/frame
CFG_FORM_RANGE      EQU 24              ; sway amplitude (+/- px)
CFG_DIVE_DELAY      EQU 30              ; frames between two dive launches
CFG_DIVE_DELAY_MIN  EQU 10
CFG_DIVE_DELAY_STEP EQU 6               ; each wave launches divers sooner
CFG_RETURN_SPEED    EQU 2
CFG_RETURN_START_Y  EQU -8
CFG_FIRE_MIN_GAP    EQU 30              ; divers stop firing this close to ship
CFG_ENEMY_MUZZLE_DX EQU 4
CFG_ENEMY_MUZZLE_DY EQU 8
CFG_ESHOT_SPEED     EQU 4               ; alien bullets (duel uses PSHOT speed)
CFG_EXPLODE_FRAMES  EQU 6
CFG_DIVE_BONUS_SHIFT EQU 1              ; points x2 when shot while diving

;---- [COLOR] VGA mode 13h default palette indices ------------------------------
;     00 black  05 magenta  07 grey  09 light blue  0A light green
;     0B light cyan  0C light red  0D light magenta (pink)  0E yellow
;     0F white  2A orange
CFG_COLOR_BG          EQU 00h           ; plain black background
CFG_COLOR_SHIP        EQU 0Fh           ; player 1
CFG_COLOR_SHIP2       EQU 0Ch           ; player 2 / CPU
CFG_COLOR_PSHOT       EQU 0Fh           ; white bullets (both directions)
CFG_COLOR_ESHOT       EQU 0Fh
CFG_COLOR_EXPLOSION   EQU 2Ah
CFG_COLOR_PURPLE      EQU 05h
CFG_COLOR_GREEN       EQU 0Ah
CFG_COLOR_YELLOW      EQU 0Eh
CFG_COLOR_RAGE        EQU 0Bh           ; light cyan / blue
CFG_COLOR_SHIELD      EQU 0Dh           ; light magenta / pink
CFG_COLOR_SHIELD_WEAK EQU 05h           ; shield with its last hit left

;---- Rendering -------------------------------------------------------------------
CFG_FAST_CLEAR      EQU 1               ; 1 = fill VRAM, 0 = base mode reset
CFG_WAIT_VRETRACE   EQU 1               ; 1 = clear at vertical retrace

;---- Gameplay keys: SCAN CODES (set 1), read by the INT 09h hook ---------------
;     W 11h  A 1Eh  S 1Fh  D 20h  SPACE 39h  ENTER 1Ch  LCTRL 1Dh
;     UP 48h  LEFT 4Bh  RIGHT 4Dh  DOWN 50h  ESC 01h
KEY_P1_LEFT         EQU 1Eh             ; A
KEY_P1_RIGHT        EQU 20h             ; D
KEY_P1_FIRE         EQU 39h             ; SPACE
KEY_P1_FIRE_2       EQU 11h             ; W
KEY_P1_LEFT_ALT     EQU 4Bh             ; arrows also move P1 when there is
KEY_P1_RIGHT_ALT    EQU 4Dh             ; no human player 2
KEY_P2_LEFT         EQU 4Bh             ; left arrow
KEY_P2_RIGHT        EQU 4Dh             ; right arrow
KEY_P2_FIRE         EQU 48h             ; up arrow
KEY_P2_FIRE_2       EQU 1Ch             ; ENTER
KEY_QUIT_MATCH      EQU 01h             ; ESC

;---- Menu keys: ASCII, lowercase --------------------------------------------------
KEY_MENU_START      EQU 's'             ; classic (aliens)
KEY_MENU_VS_AI      EQU 'a'
KEY_MENU_VS_P2      EQU 'p'
KEY_MENU_EXIT       EQU 'e'
KEY_RESTART         EQU 'r'             ; end screen: same mode again
KEY_BACK_TO_MENU    EQU 'e'

;---- Scenes / modes / results -----------------------------------------------------
SCENE_MENU          EQU 0
SCENE_PLAY          EQU 1
SCENE_GAMEOVER      EQU 2               ; end screen, every result
SCENE_EXIT          EQU 3

MODE_CLASSIC        EQU 0
MODE_VS_AI          EQU 1
MODE_VS_P2          EQU 2

RESULT_LOSE         EQU 0               ; index into the RESULT_* tables
RESULT_WIN          EQU 1
RESULT_P1_WINS      EQU 2
RESULT_P2_WINS      EQU 3

;---- Alien types / states / flags -------------------------------------------------
ET_NONE             EQU 0
ET_PURPLE           EQU 1
ET_GREEN            EQU 2
ET_YELLOW           EQU 3

ST_FORMATION        EQU 0
ST_DIVING           EQU 1
ST_RETURNING        EQU 2
ST_EXPLODING        EQU 3

F_DIVE              EQU 01h
F_FIRE              EQU 02h
F_DROP              EQU 04h             ; drops a power-up when destroyed

;---- Power-up kinds (index into the PU_* tables) ----------------------------------
PU_NONE             EQU 0
PU_RAGE             EQU 1
PU_SHIELD           EQU 2

;---- Entity record layouts --------------------------------------------------------
;     [NOTE] A register points at a record; fields are [BX+PL_X], [DI+PR_Y]...
EN_TYPE             EQU 0               ; alien: DB
EN_STATE            EQU 1               ; DB
EN_X                EQU 2               ; DW
EN_Y                EQU 4               ; DW
EN_HX               EQU 6               ; DW home X (formation slot)
EN_HY               EQU 8               ; DW home Y
EN_TIMER            EQU 10              ; DB fire / explosion timer
EN_SPARE            EQU 11              ; DB free
EN_SIZE             EQU 12

PR_ACTIVE           EQU 0               ; bullet: DB
PR_SPARE            EQU 1               ; DB
PR_X                EQU 2               ; DW
PR_Y                EQU 4               ; DW
PR_SIZE             EQU 6

PL_X                EQU 0               ; ship: DW
PL_Y                EQU 2               ; DW
PL_DEAD             EQU 4               ; DB  > 0 while destroyed / respawning
PL_INVULN           EQU 5               ; DB  invulnerable frames left
PL_COOLDOWN         EQU 6               ; DB  frames until the next shot
PL_SHIELD           EQU 7               ; DB  shield hits left (0 = none)
PL_RAGE             EQU 8               ; DW  rage frames left (0 = off)
PL_LIVES            EQU 10              ; DB
PL_CPU              EQU 11              ; DB  1 = driven by AI_* routines
PL_KL1              EQU 12              ; DB  scan codes: left, left (alt)
PL_KL2              EQU 13
PL_KR1              EQU 14              ;     right, right (alt)
PL_KR2              EQU 15
PL_KF1              EQU 16              ;     fire, fire (alt)
PL_KF2              EQU 17
PL_SHOTS            EQU 18              ; DW  offset of its bullet table
PL_SHOTS_END        EQU 20              ; DW  end of that table
PL_MUZZLE_DY        EQU 22              ; DW  signed bullet spawn Y offset
PL_SPRITE           EQU 24              ; DW
PL_SFX              EQU 26              ; DW  shot sound table
PL_COLOR            EQU 28              ; DB
PL_SPARE            EQU 29              ; DB
PL_SIZE             EQU 30

MAX_ENEMIES         EQU 32
MAX_PSHOTS          EQU 3
MAX_ESHOTS          EQU 8
ENEMIES_BYTES       EQU MAX_ENEMIES*EN_SIZE
PSHOTS_BYTES        EQU MAX_PSHOTS*PR_SIZE
ESHOTS_BYTES        EQU MAX_ESHOTS*PR_SIZE

;---- Sound priorities (a sound only interrupts one of equal or lower value) ---
SND_PRIO_ESHOT      EQU 1
SND_PRIO_PSHOT      EQU 2
SND_PRIO_BOOM       EQU 3
SND_PRIO_DEATH      EQU 4
SND_PRIO_END        EQU 5               ; win and lose jingles
SND_REST            EQU 1               ; divisor 1 in a table = one silent frame

;---- Hardware ------------------------------------------------------------------------
VGA_SEGMENT         EQU 0A000h
PIT_CTRL            EQU 43h
PIT_CH2             EQU 42h
SPK_PORT            EQU 61h
VGA_STATUS          EQU 3DAh

;---- Digit positions inside texts (see TEXTS) -------------------------------------
HUD_SCORE_DIGITS    EQU 6
HUD_HI_DIGITS       EQU 3
HUD_WAVE_DIGIT      EQU 5
HUD_WAVE_TOTAL      EQU 7
HUD_LIVES_DIGITS    EQU 6
HUD_SHIELD_DIGIT    EQU 7
HUD_P1_DIGIT        EQU 9
HUD_P2_DIGIT        EQU 9
HUD_CPU_DIGIT       EQU 10

ENEMY_SLOT MACRO et, px, py
	DB et
	DW px, py
ENDM


;==============================================================================
;  STACK
;==============================================================================
STACK SEGMENT PARA STACK
	DB 256 DUP (0)
STACK ENDS


;==============================================================================
;  DATA
;==============================================================================
DATA SEGMENT PARA 'DATA'

;---- [BASE] playfield and main-event state --------------------------------------
	WINDOW_WIDTH    DW CFG_SCREEN_W
	WINDOW_HEIGHT   DW CFG_SCREEN_H
	WINDOW_BOUNDS   DW CFG_BOUNDS

	TIME_AUX        DB 0
	CURRENT_SCENE   DB SCENE_MENU
	GAME_MODE       DB MODE_CLASSIC
	FRAME_COUNT     DW 0
	RNG_SEED        DW 1234h

;---- Score / progress (classic) ----------------------------------------------------
	SCORE           DW 0
	HI_SCORE        DW 0
	WAVE            DW 0
	GAME_RESULT     DB RESULT_LOSE

;---- SHIP RECORDS (layout PL_*)  [BASE] replace PADDLE_LEFT / PADDLE_RIGHT -----
;     [NOTE] Every PLY_* routine works on the record pointed to by BX, so the
;     same code drives both ships. Player 1's fields also keep their own
;     names (PLAYER_X, LIVES...) because the alien code reads them directly.
;     The order of the fields MUST match the PL_* offsets.
	PLAYER1             LABEL BYTE
	PLAYER_X            DW CFG_PLAYER_START_X        ; PL_X
	PLAYER_Y            DW CFG_PLAYER_Y              ; PL_Y
	PLAYER_DEAD_TIMER   DB 0                         ; PL_DEAD
	INVULN_TIMER        DB 0                         ; PL_INVULN
	SHOT_COOLDOWN       DB 0                         ; PL_COOLDOWN
	SHIELD_HITS         DB 0                         ; PL_SHIELD
	RAGE_TIMER          DW 0                         ; PL_RAGE
	LIVES               DB 0                         ; PL_LIVES
	                    DB 0                         ; PL_CPU
	                    DB 6 DUP (0)                 ; PL_KL1 .. PL_KF2
	                    DW OFFSET PSHOTS             ; PL_SHOTS (bullets go up)
	                    DW OFFSET PSHOTS_END         ; PL_SHOTS_END
	                    DW -CFG_MUZZLE_DY            ; PL_MUZZLE_DY
	                    DW OFFSET SPR_SHIP           ; PL_SPRITE
	                    DW OFFSET SFX_PLAYER_SHOT    ; PL_SFX
	                    DB CFG_COLOR_SHIP            ; PL_COLOR
	                    DB 0                         ; PL_SPARE

	PLAYER2             LABEL BYTE                   ; player 2 or CPU (duels)
	                    DW CFG_PLAYER_START_X        ; PL_X
	                    DW CFG_P2_Y                  ; PL_Y
	                    DB 0, 0, 0, 0                ; DEAD INVULN COOLDOWN SHIELD
	                    DW 0                         ; PL_RAGE
	                    DB 0                         ; PL_LIVES
	                    DB 0                         ; PL_CPU
	                    DB 6 DUP (0)                 ; keys
	                    DW OFFSET ESHOTS             ; PL_SHOTS (bullets go down)
	                    DW OFFSET ESHOTS_END
	                    DW CFG_P2_MUZZLE_DY
	                    DW OFFSET SPR_SHIP2
	                    DW OFFSET SFX_ENEMY_SHOT
	                    DB CFG_COLOR_SHIP2
	                    DB 0

;---- Power-up (one on screen at a time) -------------------------------------------
	PU_ACTIVE       DB 0
	PU_X            DW 0
	PU_Y            DW 0
	PU_KIND         DB PU_NONE
	PU_TIMER        DW 0            ; duel: frames until the next one appears
	PU_LIFE         DW 0            ; duel: frames until the current one vanishes

;---- Formation, dive scheduler, bullet speed --------------------------------------
	FORM_OFFSET     DW 0
	FORM_DIR        DW CFG_FORM_SPEED
	DIVE_TIMER      DW CFG_DIVE_DELAY
	DIVE_DELAY      DW CFG_DIVE_DELAY
	ESHOT_SPEED     DW CFG_ESHOT_SPEED  ; downward bullets, set per mode

;---- Entity tables (runtime) -------------------------------------------------------
;     PSHOTS: bullets moving UP   (player 1)
;     ESHOTS: bullets moving DOWN (aliens in classic, player 2 / CPU in duels)
	PSHOTS          DB PSHOTS_BYTES DUP (0)
	PSHOTS_END      LABEL BYTE
	ESHOTS          DB ESHOTS_BYTES DUP (0)
	ESHOTS_END      LABEL BYTE
	ENEMIES         DB ENEMIES_BYTES DUP (0)
	ENEMIES_END     LABEL BYTE

;---- [EDIT] ALIEN TYPE TABLE: one column per type ---------------------------------
;     Byte tables are read with [SI], word tables with [SI*2].
;                   unused  PURPLE              GREEN                  YELLOW
	TYPE_SPRITE     DW 0,   OFFSET SPR_PURPLE,  OFFSET SPR_GREEN,      OFFSET SPR_YELLOW
	TYPE_COLOR      DB 0,   CFG_COLOR_PURPLE,   CFG_COLOR_GREEN,       CFG_COLOR_YELLOW
	TYPE_POINTS     DW 0,   30,                 50,                    80
	TYPE_FLAGS      DB 0,   0,                  F_DIVE+F_FIRE,         F_DIVE+F_FIRE+F_DROP
	TYPE_DIVE_SPEED DW 0,   0,                  4,                     3
	TYPE_DIVE_DRIFT DB 0,   0,                  0,                     1   ; px/frame toward ship
	TYPE_FIRE_DELAY DB 0,   0,                  CFG_ENEMY_FIRE_FRAMES, CFG_ENEMY_FIRE_FRAMES

;---- [EDIT] POWER-UP KIND TABLE ----------------------------------------------------
;                   none    RAGE                   SHIELD
	PU_SPRITE       DW 0,   OFFSET SPR_PU_RAGE,    OFFSET SPR_PU_SHIELD
	PU_COLOR        DB 0,   CFG_COLOR_RAGE,        CFG_COLOR_SHIELD

;---- [EDIT] SHIELD COLOUR by hits left (index 0 unused) ----------------------------
	SHIELD_COLOR    DB 0, CFG_COLOR_SHIELD_WEAK, CFG_COLOR_SHIELD, CFG_COLOR_SHIELD
	                DB 6 DUP (CFG_COLOR_SHIELD)   ; room up to 9 hits

;---- [EDIT] FORMATION TABLE (classic): type, home X, home Y. Ends with 0FFh --
	FORMATION_TABLE LABEL BYTE
	ENEMY_SLOT ET_YELLOW, 112, 24
	ENEMY_SLOT ET_YELLOW, 136, 24
	ENEMY_SLOT ET_YELLOW, 160, 24
	ENEMY_SLOT ET_YELLOW, 184, 24

	ENEMY_SLOT ET_GREEN,   88, 38
	ENEMY_SLOT ET_GREEN,  112, 38
	ENEMY_SLOT ET_GREEN,  136, 38
	ENEMY_SLOT ET_GREEN,  160, 38
	ENEMY_SLOT ET_GREEN,  184, 38
	ENEMY_SLOT ET_GREEN,  208, 38

	ENEMY_SLOT ET_PURPLE,  64, 52
	ENEMY_SLOT ET_PURPLE,  88, 52
	ENEMY_SLOT ET_PURPLE, 112, 52
	ENEMY_SLOT ET_PURPLE, 136, 52
	ENEMY_SLOT ET_PURPLE, 160, 52
	ENEMY_SLOT ET_PURPLE, 184, 52
	ENEMY_SLOT ET_PURPLE, 208, 52
	ENEMY_SLOT ET_PURPLE, 232, 52

	ENEMY_SLOT ET_PURPLE,  64, 66
	ENEMY_SLOT ET_PURPLE,  88, 66
	ENEMY_SLOT ET_PURPLE, 112, 66
	ENEMY_SLOT ET_PURPLE, 136, 66
	ENEMY_SLOT ET_PURPLE, 160, 66
	ENEMY_SLOT ET_PURPLE, 184, 66
	ENEMY_SLOT ET_PURPLE, 208, 66
	ENEMY_SLOT ET_PURPLE, 232, 66
	DB 0FFh

;---- [EDIT] SPRITES -------------------------------------------------------------------
;     DB width (1..16), DB height, then one DW per row; bit 15 = leftmost
;     pixel, 1 = drawn in the colour given to GFX_DRAW_SPRITE, 0 = transparent.
;     Hitboxes are taken from width/height.
	SPR_SHIP        DB 11, 8            ; player 1, nose up
	                DW 0000010000000000b
	                DW 0000010000000000b
	                DW 0000111000000000b
	                DW 0000111000000000b
	                DW 1001111100100000b
	                DW 1011111110100000b
	                DW 1111111111100000b
	                DW 1101101101100000b

	SPR_SHIP2       DB 11, 8            ; player 2 / CPU, nose down
	                DW 1101101101100000b
	                DW 1111111111100000b
	                DW 1011111110100000b
	                DW 1001111100100000b
	                DW 0000111000000000b
	                DW 0000111000000000b
	                DW 0000010000000000b
	                DW 0000010000000000b

	SPR_SHIELD      DB 15, 12           ; drawn at ship X-2, Y-2
	                DW 0000111111100000b
	                DW 0011000000011000b
	                DW 0100000000000100b
	                DW 1000000000000010b
	                DW 1000000000000010b
	                DW 1000000000000010b
	                DW 1000000000000010b
	                DW 1000000000000010b
	                DW 1000000000000010b
	                DW 0100000000000100b
	                DW 0011000000011000b
	                DW 0000111111100000b

	SPR_PURPLE      DB 11, 8
	                DW 1000000000100000b
	                DW 1100010001100000b
	                DW 0110111011000000b
	                DW 0011111110000000b
	                DW 0011101110000000b
	                DW 0110111011000000b
	                DW 1100010001100000b
	                DW 1000000000100000b

	SPR_GREEN       DB 11, 8
	                DW 0011111110000000b
	                DW 0111111111000000b
	                DW 1101111101100000b
	                DW 1111111111100000b
	                DW 0111111111000000b
	                DW 0011010110000000b
	                DW 0001000100000000b
	                DW 0000101000000000b

	SPR_YELLOW      DB 11, 8
	                DW 0000111000000000b
	                DW 0001111100000000b
	                DW 1011111110100000b
	                DW 1111010111100000b
	                DW 1111111111100000b
	                DW 1010111010100000b
	                DW 1000010000100000b
	                DW 0000101000000000b

	SPR_EXPLOSION   DB 11, 8
	                DW 0100010001000000b
	                DW 0010010010000000b
	                DW 0001000100000000b
	                DW 1110000011100000b
	                DW 0001000100000000b
	                DW 0010010010000000b
	                DW 0100010001000000b
	                DW 0000000000000000b

	SPR_PU_RAGE     DB 7, 7             ; double arrow
	                DW 0001000000000000b
	                DW 0011100000000000b
	                DW 0111110000000000b
	                DW 0001000000000000b
	                DW 0011100000000000b
	                DW 0111110000000000b
	                DW 0001000000000000b

	SPR_PU_SHIELD   DB 7, 7             ; badge
	                DW 0111110000000000b
	                DW 1100011000000000b
	                DW 1000001000000000b
	                DW 1001001000000000b
	                DW 1000001000000000b
	                DW 0100010000000000b
	                DW 0011100000000000b

	SPR_PSHOT       DB 1, 6             ; upward bullet: thin line
	                DW 6 DUP (1000000000000000b)

	SPR_ESHOT       DB 2, 4             ; downward bullet: short block
	                DW 4 DUP (1100000000000000b)

;---- Runtime colours (copies of CFG) ---------------------------------------------
	COLOR_BG        DB CFG_COLOR_BG
	COLOR_PSHOT     DB CFG_COLOR_PSHOT
	COLOR_ESHOT     DB CFG_COLOR_ESHOT
	COLOR_EXPLOSION DB CFG_COLOR_EXPLOSION
	FAST_CLEAR      DB CFG_FAST_CLEAR
	WAIT_VRETRACE   DB CFG_WAIT_VRETRACE

;---- [EDIT] SOUND EFFECTS ----------------------------------------------------------
;     One PIT divisor per frame (~55 ms), 0 ends the table, SND_REST = silence.
;     divisor = 1193182 / Hz
	SFX_PLAYER_SHOT  DW 994, 1326, 1836, 2652, 0                 ; 1200>450 Hz zap
	SFX_ENEMY_SHOT   DW 5423, 3977, 0                            ; 220>300 Hz blip
	SFX_ENEMY_DOWN   DW 7955, 13258, 9178, 17045, 10847, 21694, 0 ; low rumble
	SFX_PLAYER_DEATH DW 1491, 1705, 1989, 2386, 2983, 3977       ; 800>100 Hz fall
	                 DW 5966, 7955, 11932, 11932, 0
	SFX_WIN          DW 2281, 2281, SND_REST, 1810, 1810, SND_REST ; C5 E5
	                 DW 1522, 1522, SND_REST, 1140, 1140, 1140, 1140, 0 ; G5 C6
	SFX_LOSE         DW 3044, 3044, 3044, SND_REST, 3620, 3620, 3620, SND_REST ; G4 E4
	                 DW 4561, 4561, 4561, SND_REST, 6088, 6088, 6088, 6088, 6088, 0 ; C4 G3

	SND_PTR         DW 0
	SND_PRIO        DB 0

;---- Collision parameter block ------------------------------------------------------
	COL_A_X         DW 0
	COL_A_Y         DW 0
	COL_A_W         DW 0
	COL_A_H         DW 0
	COL_B_X         DW 0
	COL_B_Y         DW 0
	COL_B_W         DW 0
	COL_B_H         DW 0

;---- Keyboard state, written by KBD_ISR: 1 = held, indexed by scan code -----------
	KEY_STATE       DB 128 DUP (0)

	GDS_Y           DW 0            ; scratch for GFX_DRAW_SPRITE

;---- [EDIT] TEXTS ('$'-terminated). '0' digits are filled in at run time ---------
	TEXT_TITLE          DB 'G A L A X Y   R A I D','$'
	TEXT_CONTROLS_P1    DB 'P1  A/D MOVE     SPACE FIRE','$'
	TEXT_CONTROLS_P2    DB 'P2  ARROWS MOVE  UP FIRE','$'
	TEXT_CONTROLS_ESC   DB 'ESC BACK TO MENU','$'
	TEXT_MENU_START     DB 'S - START GAME (VS ALIENS)','$'
	TEXT_MENU_VS_AI     DB 'A - VS AI       (1 VS 1)','$'
	TEXT_MENU_VS_P2     DB 'P - VS PLAYER 2 (1 VS 1)','$'
	TEXT_MENU_EXIT      DB 'E - EXIT TO DOS','$'
	TEXT_HUD_SCORE      DB 'SCORE 00000','$'
	TEXT_HUD_HI         DB 'HI 00000','$'
	TEXT_HUD_WAVE       DB 'WAVE 0/0','$'
	TEXT_HUD_LIVES      DB 'SHIPS 0','$'
	TEXT_HUD_P1         DB 'P1 SHIPS 0','$'
	TEXT_HUD_P2         DB 'P2 SHIPS 0','$'
	TEXT_HUD_CPU        DB 'CPU SHIPS 0','$'
	TEXT_HUD_RAGE       DB 'RAGE','$'
	TEXT_HUD_SHIELD     DB 'SHIELD 0','$'
	TEXT_RESULT_LOSE    DB 'GAME OVER','$'
	TEXT_RESULT_WIN     DB 'YOU WIN!','$'
	TEXT_RESULT_P1      DB 'PLAYER 1 WINS!','$'
	TEXT_RESULT_P2      DB 'PLAYER 2 WINS!','$'
	TEXT_END_PLAY_AGAIN DB 'R - PLAY AGAIN','$'
	TEXT_END_MAIN_MENU  DB 'E - MAIN MENU','$'

;---- [EDIT] END SCREEN TITLE per result (RESULT_* index) ----------------------
;                   LOSE                     WIN                     P1 WINS                P2 WINS
	RESULT_TEXT     DW OFFSET TEXT_RESULT_LOSE, OFFSET TEXT_RESULT_WIN, OFFSET TEXT_RESULT_P1, OFFSET TEXT_RESULT_P2
	RESULT_COLOR    DB 0Ch,                     0Eh,                    CFG_COLOR_SHIP,        CFG_COLOR_SHIP2
	RESULT_COLUMN   DB 15,                      16,                     13,                    13

;---- [EDIT] SCREEN LAYOUTS: DB row, DB column, DB colour, DW string; 0FFh ends --
;     Text grid in mode 13h = 40 x 25. [COLOR] third byte of every entry.
	MAIN_MENU_LAYOUT    DB 02,10,0Eh
	                    DW OFFSET TEXT_TITLE
	                    DB 06,6,CFG_COLOR_SHIP
	                    DW OFFSET TEXT_CONTROLS_P1
	                    DB 07,6,CFG_COLOR_SHIP2
	                    DW OFFSET TEXT_CONTROLS_P2
	                    DB 08,6,07h
	                    DW OFFSET TEXT_CONTROLS_ESC
	                    DB 12,7,0Fh
	                    DW OFFSET TEXT_MENU_START
	                    DB 14,7,0Bh
	                    DW OFFSET TEXT_MENU_VS_AI
	                    DB 16,7,0Bh
	                    DW OFFSET TEXT_MENU_VS_P2
	                    DB 18,7,0Fh
	                    DW OFFSET TEXT_MENU_EXIT
	                    DB 22,16,0Eh
	                    DW OFFSET TEXT_HUD_HI
	                    DB 0FFh

	END_SCREEN_LAYOUT   DB 09,14,0Fh       ; classic; the title is printed apart
	                    DW OFFSET TEXT_HUD_SCORE
	                    DB 11,16,0Fh
	                    DW OFFSET TEXT_HUD_WAVE
	                    DB 12,16,0Eh
	                    DW OFFSET TEXT_HUD_HI
	                    DB 16,13,0Fh
	                    DW OFFSET TEXT_END_PLAY_AGAIN
	                    DB 18,13,0Fh
	                    DW OFFSET TEXT_END_MAIN_MENU
	                    DB 0FFh

	END_DUEL_LAYOUT     DB 11,13,0Fh       ; duels
	                    DW OFFSET TEXT_END_PLAY_AGAIN
	                    DB 13,13,0Fh
	                    DW OFFSET TEXT_END_MAIN_MENU
	                    DB 0FFh

	HUD_LAYOUT          DB 00,0,0Fh        ; classic HUD, row 0
	                    DW OFFSET TEXT_HUD_SCORE
	                    DB 00,13,0Eh
	                    DW OFFSET TEXT_HUD_HI
	                    DB 00,23,0Fh
	                    DW OFFSET TEXT_HUD_WAVE
	                    DB 00,32,0Fh
	                    DW OFFSET TEXT_HUD_LIVES
	                    DB 0FFh

DATA ENDS


CODE SEGMENT PARA 'CODE'
	ASSUME CS:CODE,DS:DATA,SS:STACK

; [NOTE] In CODE so KBD_ISR can reach it through CS after restoring DS.
	OLD_INT9        DD 0

;##############################################################################
;##   MODULE 1 - MAIN EVENTS                                                 ##
;##############################################################################

;------------------------------------------------------------------------------
; MAIN - entry point and scene dispatcher  [BASE]
;   MENU --S/A/P--> PLAY --end--> END SCREEN --R--> PLAY (same mode)
;                        --ESC--> MENU              --E--> MENU
;   MENU --E--> EXIT
;------------------------------------------------------------------------------
MAIN PROC FAR
	MOV  AX,DATA
	MOV  DS,AX

	CALL INP_INSTALL_KEYBOARD
	CALL GFX_INIT_VIDEO

EVT_SCENE_LOOP:
	MOV  AL,CURRENT_SCENE
	CMP  AL,SCENE_EXIT
	JE   EVT_RUN_EXIT
	CMP  AL,SCENE_MENU
	JE   EVT_RUN_MENU
	CMP  AL,SCENE_GAMEOVER
	JE   EVT_RUN_GAMEOVER

	CALL EVT_WAIT_TICK               ; [BASE] unchanged timing
	CALL EVT_GAME_FRAME
	JMP  EVT_SCENE_LOOP

EVT_RUN_MENU:
	CALL MENU_MAIN
	JMP  EVT_SCENE_LOOP
EVT_RUN_GAMEOVER:
	CALL MENU_GAME_OVER
	JMP  EVT_SCENE_LOOP
EVT_RUN_EXIT:
	CALL EVT_EXIT_TO_DOS
MAIN ENDP

;------------------------------------------------------------------------------
; EVT_WAIT_TICK - [BASE] unchanged. One frame per change of the 1/100 s field
; of INT 21h/2Ch, which moves 18.2 times per second (see CFG_FPS).
; Clobbers AX, CX, DX.
;------------------------------------------------------------------------------
EVT_WAIT_TICK PROC NEAR
EWT_POLL:
	MOV  AH,2Ch
	INT  21h
	CMP  DL,TIME_AUX
	JE   EWT_POLL
	MOV  TIME_AUX,DL
	RET
EVT_WAIT_TICK ENDP

;------------------------------------------------------------------------------
; EVT_GAME_FRAME - one frame: clear, update the systems of the mode, draw
;------------------------------------------------------------------------------
EVT_GAME_FRAME PROC NEAR
	PUSH BX
	CALL GFX_CLEAR_FRAME
	INC  FRAME_COUNT

	CALL INP_POLL_GAME_KEYS          ; ESC -> menu
	CMP  CURRENT_SCENE,SCENE_PLAY
	JNE  EGF_EXIT
	MOV  BX,OFFSET PLAYER1
	CALL PLY_UPDATE                  ; move, fire, timers, respawn / out
	CMP  CURRENT_SCENE,SCENE_PLAY
	JNE  EGF_EXIT
	CMP  GAME_MODE,MODE_CLASSIC
	JE   EGF_CLASSIC

	; ---- 1 vs 1 duel (VS AI / VS P2) ----
	MOV  BX,OFFSET PLAYER2
	CALL PLY_UPDATE                  ; keys or AI_* drive it
	CMP  CURRENT_SCENE,SCENE_PLAY
	JNE  EGF_EXIT
	CALL PSHOT_UPDATE                ; P1 bullets vs P2 and power-up
	CALL ESHOT_UPDATE                ; P2 bullets vs P1 and power-up
	CALL PU_UPDATE_DUEL              ; random power-ups
	JMP  EGF_COMMON

	; ---- classic: aliens ----
EGF_CLASSIC:
	CALL PSHOT_UPDATE                ; P1 bullets vs aliens
	CALL ENM_UPDATE_FORMATION        ; side-to-side sway
	CALL ENM_UPDATE_ALL              ; per-alien state machine (+ fire)
	CALL ENM_LAUNCH_DIVER            ; dive scheduler
	CALL ESHOT_UPDATE                ; alien bullets vs P1
	CALL COL_DIVERS_VS_PLAYER        ; ramming
	CALL PU_UPDATE                   ; falling power-up + pickup
	CALL EVT_CHECK_WAVE              ; next wave / win

EGF_COMMON:
	CALL SND_UPDATE                  ; one step of the current sound
	; [HOOK] update new systems here

	CALL GFX_DRAW_ENEMIES            ; table is empty in duels
	MOV  BX,OFFSET PLAYER1
	CALL GFX_DRAW_PLAYER
	CMP  GAME_MODE,MODE_CLASSIC
	JE   EGF_DRAW_REST
	MOV  BX,OFFSET PLAYER2
	CALL GFX_DRAW_PLAYER
EGF_DRAW_REST:
	CALL GFX_DRAW_SHOTS
	CALL GFX_DRAW_POWERUP
	CALL GFX_DRAW_HUD
EGF_EXIT:
	POP  BX
	RET
EVT_GAME_FRAME ENDP

;------------------------------------------------------------------------------
; EVT_START_MATCH - new game in GAME_MODE (menu S/A/P and end screen R)
;------------------------------------------------------------------------------
EVT_START_MATCH PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DX
	PUSH DI
	CALL SND_STOP
	MOV  AH,2Ch                      ; seed the RNG with the clock
	INT  21h
	MOV  RNG_SEED,DX

	MOV  SCORE,0
	MOV  WAVE,1
	MOV  GAME_RESULT,RESULT_LOSE
	MOV  AX,CFG_DIVE_DELAY
	MOV  DIVE_DELAY,AX

	MOV  DI,OFFSET KEY_STATE
	MOV  CX,128
	CALL MEM_CLEAR

	CALL EVT_SETUP_PLAYERS
	CMP  GAME_MODE,MODE_CLASSIC
	JNE  ESM_DUEL
	MOV  ESHOT_SPEED,CFG_ESHOT_SPEED
	CALL EVT_LOAD_WAVE
	JMP  ESM_GO
ESM_DUEL:
	MOV  ESHOT_SPEED,CFG_PSHOT_SPEED ; both sides shoot at the same speed
	CALL EVT_LOAD_DUEL
ESM_GO:
	CALL INP_FLUSH_BUFFER
	MOV  CURRENT_SCENE,SCENE_PLAY
	POP  DI
	POP  DX
	POP  CX
	POP  AX
	RET
EVT_START_MATCH ENDP

;------------------------------------------------------------------------------
; EVT_SETUP_PLAYERS - lives, keys and controller of both ships for GAME_MODE
; [EDIT] key assignment per mode
;------------------------------------------------------------------------------
EVT_SETUP_PLAYERS PROC NEAR
	PUSH BX
	MOV  BX,OFFSET PLAYER1
	CALL PLY_NEW_GAME
	MOV  BYTE PTR [BX+PL_CPU],0
	MOV  BYTE PTR [BX+PL_KL1],KEY_P1_LEFT
	MOV  BYTE PTR [BX+PL_KR1],KEY_P1_RIGHT
	MOV  BYTE PTR [BX+PL_KF1],KEY_P1_FIRE
	MOV  BYTE PTR [BX+PL_KF2],KEY_P1_FIRE_2
	MOV  BYTE PTR [BX+PL_KL2],KEY_P1_LEFT_ALT
	MOV  BYTE PTR [BX+PL_KR2],KEY_P1_RIGHT_ALT
	CMP  GAME_MODE,MODE_VS_P2
	JNE  ESP_SECOND
	MOV  BYTE PTR [BX+PL_KL2],KEY_P1_LEFT    ; arrows belong to player 2
	MOV  BYTE PTR [BX+PL_KR2],KEY_P1_RIGHT
ESP_SECOND:
	MOV  BX,OFFSET PLAYER2
	CALL PLY_NEW_GAME
	MOV  BYTE PTR [BX+PL_KL1],KEY_P2_LEFT
	MOV  BYTE PTR [BX+PL_KL2],KEY_P2_LEFT
	MOV  BYTE PTR [BX+PL_KR1],KEY_P2_RIGHT
	MOV  BYTE PTR [BX+PL_KR2],KEY_P2_RIGHT
	MOV  BYTE PTR [BX+PL_KF1],KEY_P2_FIRE
	MOV  BYTE PTR [BX+PL_KF2],KEY_P2_FIRE_2
	MOV  BYTE PTR [BX+PL_CPU],0
	CMP  GAME_MODE,MODE_VS_AI
	JNE  ESP_DONE
	MOV  BYTE PTR [BX+PL_CPU],1              ; the computer drives it
ESP_DONE:
	POP  BX
	RET
EVT_SETUP_PLAYERS ENDP

; EVT_LOAD_WAVE - classic: clear bullets and power-up, fill the formation
EVT_LOAD_WAVE PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DI
	MOV  DI,OFFSET PSHOTS
	MOV  CX,PSHOTS_BYTES
	CALL MEM_CLEAR
	MOV  DI,OFFSET ESHOTS
	MOV  CX,ESHOTS_BYTES
	CALL MEM_CLEAR
	MOV  PU_ACTIVE,0
	MOV  FORM_OFFSET,0
	MOV  FORM_DIR,CFG_FORM_SPEED
	CALL ENM_LOAD_FORMATION
	MOV  AX,DIVE_DELAY
	MOV  DIVE_TIMER,AX
	POP  DI
	POP  CX
	POP  AX
	RET
EVT_LOAD_WAVE ENDP

; EVT_LOAD_DUEL - duels: no aliens, empty bullets, first power-up timer
EVT_LOAD_DUEL PROC NEAR
	PUSH CX
	PUSH DI
	MOV  DI,OFFSET PSHOTS
	MOV  CX,PSHOTS_BYTES
	CALL MEM_CLEAR
	MOV  DI,OFFSET ESHOTS
	MOV  CX,ESHOTS_BYTES
	CALL MEM_CLEAR
	MOV  DI,OFFSET ENEMIES
	MOV  CX,ENEMIES_BYTES
	CALL MEM_CLEAR
	MOV  PU_ACTIVE,0
	MOV  PU_TIMER,CFG_DUEL_PU_FIRST
	POP  DI
	POP  CX
	RET
EVT_LOAD_DUEL ENDP

;------------------------------------------------------------------------------
; EVT_CHECK_WAVE - classic win trigger. When every alien slot is free:
;   last wave  -> EVT_END_MATCH(RESULT_WIN)
;   otherwise  -> stage-clear sound, harder next wave
;------------------------------------------------------------------------------
EVT_CHECK_WAVE PROC NEAR
	PUSH AX
	PUSH BX
	PUSH SI
	MOV  BX,OFFSET ENEMIES
ECV_LOOP:
	CMP  BYTE PTR [BX+EN_TYPE],ET_NONE
	JNE  ECV_DONE                    ; someone is alive or exploding
	ADD  BX,EN_SIZE
	CMP  BX,OFFSET ENEMIES_END
	JB   ECV_LOOP

	CMP  WAVE,CFG_WAVES_TO_WIN
	JB   ECV_NEXT_WAVE
	MOV  AL,RESULT_WIN
	CALL EVT_END_MATCH
	JMP  ECV_DONE

ECV_NEXT_WAVE:
	INC  WAVE
	MOV  AX,DIVE_DELAY               ; [EDIT] difficulty curve
	SUB  AX,CFG_DIVE_DELAY_STEP
	CMP  AX,CFG_DIVE_DELAY_MIN
	JGE  ECV_SET
	MOV  AX,CFG_DIVE_DELAY_MIN
ECV_SET:
	MOV  DIVE_DELAY,AX
	CALL EVT_LOAD_WAVE
	MOV  SI,OFFSET SFX_WIN           ; [SFX] 5 - stage cleared
	MOV  AL,SND_PRIO_END
	CALL SND_PLAY
ECV_DONE:
	POP  SI
	POP  BX
	POP  AX
	RET
EVT_CHECK_WAVE ENDP

;------------------------------------------------------------------------------
; EVT_PLAYER_OUT - IN: BX = ship with no lives left. Decides the result:
;   classic        -> GAME OVER
;   VS AI          -> P1 out: GAME OVER        CPU out: YOU WIN!
;   VS P2          -> P1 out: PLAYER 2 WINS!   P2 out:  PLAYER 1 WINS!
;------------------------------------------------------------------------------
EVT_PLAYER_OUT PROC NEAR
	PUSH AX
	MOV  AL,RESULT_LOSE
	CMP  GAME_MODE,MODE_CLASSIC
	JE   EPO_END
	CMP  BX,OFFSET PLAYER1
	JE   EPO_P1_OUT
	MOV  AL,RESULT_WIN               ; player 2 / CPU is out
	CMP  GAME_MODE,MODE_VS_AI
	JE   EPO_END
	MOV  AL,RESULT_P1_WINS
	JMP  EPO_END
EPO_P1_OUT:
	CMP  GAME_MODE,MODE_VS_AI        ; AL is already RESULT_LOSE
	JE   EPO_END
	MOV  AL,RESULT_P2_WINS
EPO_END:
	CALL EVT_END_MATCH
	POP  AX
	RET
EVT_PLAYER_OUT ENDP

;------------------------------------------------------------------------------
; EVT_END_MATCH - IN: AL = RESULT_*
; Stores the result, keeps the high score, plays the jingle, shows end screen.
;------------------------------------------------------------------------------
EVT_END_MATCH PROC NEAR
	PUSH AX
	PUSH SI
	MOV  GAME_RESULT,AL
	MOV  SI,OFFSET SFX_WIN           ; [SFX] 5 - victory (any winner)
	CMP  AL,RESULT_LOSE
	JNE  EEM_SOUND
	MOV  SI,OFFSET SFX_LOSE          ; [SFX] 6 - game over
EEM_SOUND:
	MOV  AL,SND_PRIO_END
	CALL SND_PLAY
	MOV  AX,SCORE
	CMP  AX,HI_SCORE
	JBE  EEM_SCENE
	MOV  HI_SCORE,AX
EEM_SCENE:
	MOV  CURRENT_SCENE,SCENE_GAMEOVER
	POP  SI
	POP  AX
	RET
EVT_END_MATCH ENDP

; EVT_ADD_SCORE - IN: AX = points. Saturates at 65535.
EVT_ADD_SCORE PROC NEAR
	ADD  SCORE,AX
	JNC  EAS_DONE
	MOV  SCORE,0FFFFh
EAS_DONE:
	RET
EVT_ADD_SCORE ENDP

;------------------------------------------------------------------------------
; EVT_LOSE_LIFE - IN: BX = ship destroyed without shield
; The lives counter drops now; PLY_UPDATE respawns the ship after
; CFG_RESPAWN_FRAMES, or calls EVT_PLAYER_OUT if no lives are left.
;------------------------------------------------------------------------------
EVT_LOSE_LIFE PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DI
	PUSH SI
	CMP  BYTE PTR [BX+PL_LIVES],0
	JE   ELL_NO_DEC
	DEC  BYTE PTR [BX+PL_LIVES]
ELL_NO_DEC:
	MOV  BYTE PTR [BX+PL_DEAD],CFG_RESPAWN_FRAMES
	MOV  WORD PTR [BX+PL_RAGE],0
	MOV  DI,OFFSET ESHOTS            ; fair respawn: remove all bullets
	MOV  CX,ESHOTS_BYTES
	CALL MEM_CLEAR
	MOV  DI,OFFSET PSHOTS
	MOV  CX,PSHOTS_BYTES
	CALL MEM_CLEAR
	MOV  SI,OFFSET SFX_PLAYER_DEATH  ; [SFX] 4 - ship destroyed / life lost
	MOV  AL,SND_PRIO_DEATH
	CALL SND_PLAY
	POP  SI
	POP  DI
	POP  CX
	POP  AX
	RET
EVT_LOSE_LIFE ENDP

; EVT_EXIT_TO_DOS - silence, unhook keyboard, text mode, terminate
EVT_EXIT_TO_DOS PROC NEAR
	CALL SND_STOP
	CALL INP_REMOVE_KEYBOARD
	CALL GFX_RESTORE_TEXT_MODE
	MOV  AX,4C00h
	INT  21h
EVT_EXIT_TO_DOS ENDP

;------------------------------------------------------------------------------
; SOUND PLAYER (PC speaker through PIT channel 2)
; [NOTE] The PIT runs at 1.193182 MHz; channel 2 in square-wave mode divides
; it by a 16-bit divisor, and bits 0-1 of port 61h connect it to the speaker.
; SND_PLAY only selects a table; SND_UPDATE (once per frame) plays one entry,
; so sounds never stop the game.
;------------------------------------------------------------------------------
; SND_PLAY - IN: SI = sound table, AL = priority
SND_PLAY PROC NEAR
	CMP  SND_PTR,0
	JE   SP_START
	CMP  AL,SND_PRIO
	JB   SP_DONE
SP_START:
	MOV  SND_PTR,SI
	MOV  SND_PRIO,AL
SP_DONE:
	RET
SND_PLAY ENDP

SND_UPDATE PROC NEAR
	PUSH AX
	PUSH SI
	MOV  SI,SND_PTR
	OR   SI,SI
	JZ   SU_DONE
	MOV  AX,[SI]
	OR   AX,AX
	JZ   SU_END
	CMP  AX,SND_REST
	JNE  SU_TONE
	CALL SND_SPEAKER_OFF             ; silent step (gap between notes)
	JMP  SU_ADVANCE
SU_TONE:
	CALL SND_TONE
SU_ADVANCE:
	ADD  SND_PTR,2
	JMP  SU_DONE
SU_END:
	CALL SND_STOP
SU_DONE:
	POP  SI
	POP  AX
	RET
SND_UPDATE ENDP

; SND_TONE - IN: AX = PIT divisor. Speaker on.
SND_TONE PROC NEAR
	PUSH AX
	PUSH BX
	MOV  BX,AX
	MOV  AL,0B6h                     ; ch 2, low+high byte, mode 3, binary
	OUT  PIT_CTRL,AL
	MOV  AL,BL
	OUT  PIT_CH2,AL
	MOV  AL,BH
	OUT  PIT_CH2,AL
	IN   AL,SPK_PORT
	OR   AL,03h
	OUT  SPK_PORT,AL
	POP  BX
	POP  AX
	RET
SND_TONE ENDP

SND_SPEAKER_OFF PROC NEAR
	PUSH AX
	IN   AL,SPK_PORT
	AND  AL,0FCh
	OUT  SPK_PORT,AL
	POP  AX
	RET
SND_SPEAKER_OFF ENDP

SND_STOP PROC NEAR
	CALL SND_SPEAKER_OFF
	MOV  SND_PTR,0
	MOV  SND_PRIO,0
	RET
SND_STOP ENDP

; RNG_NEXT - OUT: AX = seed * 25173 + 13849 (16-bit LCG)
RNG_NEXT PROC NEAR
	PUSH DX
	MOV  AX,RNG_SEED
	MOV  DX,25173
	MUL  DX
	ADD  AX,13849
	MOV  RNG_SEED,AX
	POP  DX
	RET
RNG_NEXT ENDP

;------------------------------------------------------------------------------
; RNG_RANGE - IN: CX = n (> 0). OUT: AX = random number 0 .. n-1
; [NOTE] MUL leaves (random * n) / 65536 in DX: that uses the high bits of
; the generator, which are more random than the low ones of an LCG.
;------------------------------------------------------------------------------
RNG_RANGE PROC NEAR
	PUSH DX
	CALL RNG_NEXT
	MUL  CX
	MOV  AX,DX
	POP  DX
	RET
RNG_RANGE ENDP

; MEM_CLEAR - zero CX bytes at DS:DI
MEM_CLEAR PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DI
	PUSH ES
	PUSH DS
	POP  ES
	XOR  AL,AL
	CLD
	REP  STOSB
	POP  ES
	POP  DI
	POP  CX
	POP  AX
	RET
MEM_CLEAR ENDP


;##############################################################################
;##   MODULE 2 - INTERACTIONS                                                ##
;##############################################################################

;------------------------------------------------------------------------------
; KEYBOARD HOOK (INT 09h)
; [NOTE] The BIOS buffer only repeats the LAST key held, so two players (or
; moving while firing) are impossible with INT 16h alone. KBD_ISR stores every
; make/break code from port 60h (bit 7 = released) in KEY_STATE, then jumps
; to the original BIOS handler, so INT 16h and the menus keep working. The
; vector is restored on exit; INT 23h (Ctrl-C) is pointed at an IRET so DOS
; cannot end the program while the hook is installed.
;------------------------------------------------------------------------------
KBD_ISR PROC FAR
	PUSH AX
	PUSH BX
	PUSH DS
	MOV  AX,DATA
	MOV  DS,AX
	IN   AL,60h
	MOV  BL,AL
	AND  BX,007Fh
	TEST AL,80h
	JNZ  KI_RELEASE
	MOV  KEY_STATE[BX],1
	JMP  KI_CHAIN
KI_RELEASE:
	MOV  KEY_STATE[BX],0
KI_CHAIN:
	POP  DS
	POP  BX
	POP  AX
	JMP  DWORD PTR CS:[OLD_INT9]
KBD_ISR ENDP

CTRL_C_ISR PROC FAR
	IRET
CTRL_C_ISR ENDP

INP_INSTALL_KEYBOARD PROC NEAR
	PUSH AX
	PUSH BX
	PUSH DX
	PUSH DS
	PUSH ES
	MOV  AX,3509h
	INT  21h
	MOV  WORD PTR CS:[OLD_INT9],BX
	MOV  WORD PTR CS:[OLD_INT9+2],ES
	PUSH CS
	POP  DS
	MOV  DX,OFFSET KBD_ISR
	MOV  AX,2509h
	INT  21h
	MOV  DX,OFFSET CTRL_C_ISR
	MOV  AX,2523h
	INT  21h
	POP  ES
	POP  DS
	POP  DX
	POP  BX
	POP  AX
	RET
INP_INSTALL_KEYBOARD ENDP

INP_REMOVE_KEYBOARD PROC NEAR
	PUSH AX
	PUSH DX
	PUSH DS
	LDS  DX,CS:[OLD_INT9]
	MOV  AX,2509h
	INT  21h
	POP  DS
	POP  DX
	POP  AX
	RET
INP_REMOVE_KEYBOARD ENDP

; INP_POLL_GAME_KEYS - [BASE] empties the BIOS buffer, checks ESC
INP_POLL_GAME_KEYS PROC NEAR
	CALL INP_FLUSH_BUFFER
	CMP  KEY_STATE[KEY_QUIT_MATCH],0
	JE   IPG_DONE
	MOV  CURRENT_SCENE,SCENE_MENU
IPG_DONE:
	RET
INP_POLL_GAME_KEYS ENDP

INP_FLUSH_BUFFER PROC NEAR
	PUSH AX
IFB_NEXT:
	MOV  AH,01h
	INT  16h
	JZ   IFB_DONE
	MOV  AH,00h
	INT  16h
	JMP  IFB_NEXT
IFB_DONE:
	POP  AX
	RET
INP_FLUSH_BUFFER ENDP

;------------------------------------------------------------------------------
; INP_KEY_PAIR - IN: AL, AH = two scan codes.
; OUT: AL <> 0 and ZF = 0 if either key is held, ZF = 1 if neither.
;------------------------------------------------------------------------------
INP_KEY_PAIR PROC NEAR
	PUSH BX
	XOR  BH,BH
	MOV  BL,AH
	MOV  AH,KEY_STATE[BX]
	MOV  BL,AL
	MOV  AL,KEY_STATE[BX]
	OR   AL,AH
	POP  BX
	RET
INP_KEY_PAIR ENDP

; INP_WAIT_KEY_LOWER - wait for a menu key (keeps the sound playing).
; OUT: AL lowercase ASCII.
INP_WAIT_KEY_LOWER PROC NEAR
	PUSH CX
	PUSH DX
IWK_LOOP:
	CALL EVT_WAIT_TICK
	CALL SND_UPDATE
	MOV  AH,01h
	INT  16h
	JZ   IWK_LOOP
	MOV  AH,00h
	INT  16h
	CALL INP_TO_LOWER
	POP  DX
	POP  CX
	RET
INP_WAIT_KEY_LOWER ENDP

INP_TO_LOWER PROC NEAR
	CMP  AL,'A'
	JB   ITL_DONE
	CMP  AL,'Z'
	JA   ITL_DONE
	ADD  AL,20h
ITL_DONE:
	RET
INP_TO_LOWER ENDP

;------------------------------------------------------------------------------
; SHIPS - every routine takes BX = ship record (PLAYER1 or PLAYER2)
;------------------------------------------------------------------------------
; PLY_NEW_GAME - full lives, no power-ups, placed at the start position
PLY_NEW_GAME PROC NEAR
	MOV  BYTE PTR [BX+PL_LIVES],CFG_LIVES
	MOV  BYTE PTR [BX+PL_SHIELD],0
	MOV  WORD PTR [BX+PL_RAGE],0
	CALL PLY_RESET
	RET
PLY_NEW_GAME ENDP

; PLY_RESET - (re)spawn at the start position with invulnerability frames
PLY_RESET PROC NEAR
	MOV  WORD PTR [BX+PL_X],CFG_PLAYER_START_X
	MOV  BYTE PTR [BX+PL_DEAD],0
	MOV  BYTE PTR [BX+PL_INVULN],CFG_INVULN_FRAMES
	MOV  BYTE PTR [BX+PL_COOLDOWN],0
	RET
PLY_RESET ENDP

PLY_UPDATE PROC NEAR
	PUSH AX
	CMP  BYTE PTR [BX+PL_DEAD],0
	JE   PLU_ALIVE
	DEC  BYTE PTR [BX+PL_DEAD]       ; destroyed: wait, then respawn or out
	JNZ  PLU_DONE
	CMP  BYTE PTR [BX+PL_LIVES],0
	JNE  PLU_RESPAWN
	CALL EVT_PLAYER_OUT
	JMP  PLU_DONE
PLU_RESPAWN:
	CALL PLY_RESET
	JMP  PLU_DONE
PLU_ALIVE:
	CMP  BYTE PTR [BX+PL_INVULN],0
	JE   PLU_ACT
	DEC  BYTE PTR [BX+PL_INVULN]
PLU_ACT:
	CALL PLY_HANDLE_MOVEMENT
	CALL PLY_HANDLE_FIRE
	CMP  WORD PTR [BX+PL_RAGE],0     ; rage countdown
	JE   PLU_DONE
	DEC  WORD PTR [BX+PL_RAGE]
PLU_DONE:
	POP  AX
	RET
PLY_UPDATE ENDP

; PLY_HANDLE_MOVEMENT - keys of the record, or the CPU (AI_MOVE)
PLY_HANDLE_MOVEMENT PROC NEAR
	PUSH AX
	CMP  BYTE PTR [BX+PL_CPU],0
	JE   PHM_KEYS
	CALL AI_MOVE
	JMP  PHM_DONE
PHM_KEYS:
	MOV  AL,[BX+PL_KL1]
	MOV  AH,[BX+PL_KL2]
	CALL INP_KEY_PAIR
	JZ   PHM_RIGHT
	MOV  AX,CFG_PLAYER_SPEED
	NEG  AX
	CALL ACT_MOVE_PLAYER
PHM_RIGHT:
	MOV  AL,[BX+PL_KR1]
	MOV  AH,[BX+PL_KR2]
	CALL INP_KEY_PAIR
	JZ   PHM_DONE
	MOV  AX,CFG_PLAYER_SPEED
	CALL ACT_MOVE_PLAYER
PHM_DONE:
	POP  AX
	RET
PLY_HANDLE_MOVEMENT ENDP

; ACT_MOVE_PLAYER - IN: BX = ship, AX = signed X step. [BASE] ACT_MOVE_PADDLE
ACT_MOVE_PLAYER PROC NEAR
	PUSH AX
	PUSH DX
	PUSH SI
	ADD  [BX+PL_X],AX
	MOV  AX,WINDOW_BOUNDS
	CMP  [BX+PL_X],AX
	JGE  AMP_RIGHT
	MOV  [BX+PL_X],AX
	JMP  AMP_DONE
AMP_RIGHT:
	MOV  AX,WINDOW_WIDTH
	SUB  AX,WINDOW_BOUNDS
	MOV  SI,[BX+PL_SPRITE]
	MOV  DL,[SI]                     ; sprite width
	XOR  DH,DH
	SUB  AX,DX
	CMP  [BX+PL_X],AX
	JLE  AMP_DONE
	MOV  [BX+PL_X],AX
AMP_DONE:
	POP  SI
	POP  DX
	POP  AX
	RET
ACT_MOVE_PLAYER ENDP

;------------------------------------------------------------------------------
; PLY_HANDLE_FIRE - fire rate control (both ships)
;   normal : fires while a fire key is held (or the CPU decides), 1 per second
;   rage   : fires automatically, 2 per second
; [NOTE] The cooldown counts down to 0; setting it to N-1 after a shot gives
; exactly one shot every N frames. Bullets go into the ship's own table
; (PL_SHOTS), which decides their direction.
;------------------------------------------------------------------------------
PLY_HANDLE_FIRE PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	CMP  BYTE PTR [BX+PL_COOLDOWN],0
	JE   PHF_READY
	DEC  BYTE PTR [BX+PL_COOLDOWN]
	JMP  PHF_DONE
PHF_READY:
	CMP  WORD PTR [BX+PL_RAGE],0
	JNE  PHF_SHOOT                   ; rage: automatic fire
	CMP  BYTE PTR [BX+PL_CPU],0
	JE   PHF_KEYS
	CALL AI_WANTS_FIRE
	JNC  PHF_DONE
	JMP  PHF_SHOOT
PHF_KEYS:
	MOV  AL,[BX+PL_KF1]
	MOV  AH,[BX+PL_KF2]
	CALL INP_KEY_PAIR
	JZ   PHF_DONE
PHF_SHOOT:
	MOV  CX,[BX+PL_X]
	ADD  CX,CFG_MUZZLE_DX
	MOV  DX,[BX+PL_Y]
	ADD  DX,[BX+PL_MUZZLE_DY]
	MOV  SI,[BX+PL_SHOTS]
	MOV  DI,[BX+PL_SHOTS_END]
	CALL PROJ_SPAWN
	JNC  PHF_DONE                    ; all bullet slots busy

	MOV  AL,CFG_PLAYER_FIRE_FRAMES-1
	CMP  WORD PTR [BX+PL_RAGE],0
	JE   PHF_SET_CD
	MOV  AL,CFG_RAGE_FIRE_FRAMES-1
PHF_SET_CD:
	MOV  [BX+PL_COOLDOWN],AL

	MOV  SI,[BX+PL_SFX]              ; [SFX] 1 - shoot (P2/CPU: enemy blip)
	MOV  AL,SND_PRIO_PSHOT
	CALL SND_PLAY
PHF_DONE:
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  AX
	RET
PLY_HANDLE_FIRE ENDP

; PLY_IS_VULNERABLE - IN: BX = ship. OUT: CF = 1 if it can be hit now
PLY_IS_VULNERABLE PROC NEAR
	CMP  BYTE PTR [BX+PL_DEAD],0
	JNE  PIV_NO
	CMP  BYTE PTR [BX+PL_INVULN],0
	JNE  PIV_NO
	STC
	RET
PIV_NO:
	CLC
	RET
PLY_IS_VULNERABLE ENDP

;------------------------------------------------------------------------------
; CPU RIVAL (mode VS AI) - IN: BX = the CPU ship
; [EDIT] Target: the power-up if there is one, otherwise player 1.
; The CPU slides toward the target and fires when lined up with it. It is
; slower than you (CFG_AI_SPEED) and never dodges, so it can be beaten.
;------------------------------------------------------------------------------
; AI_TARGET_DELTA - OUT: AX = target X - CPU X
AI_TARGET_DELTA PROC NEAR
	MOV  AX,PLAYER_X
	CMP  PU_ACTIVE,0
	JE   ATD_HAVE
	MOV  AX,PU_X
	SUB  AX,CFG_AI_PU_OFFSET
ATD_HAVE:
	SUB  AX,[BX+PL_X]
	RET
AI_TARGET_DELTA ENDP

AI_MOVE PROC NEAR
	PUSH AX
	CALL AI_TARGET_DELTA
	CMP  AX,CFG_AI_DEAD_ZONE
	JG   AIM_RIGHT
	CMP  AX,-CFG_AI_DEAD_ZONE
	JL   AIM_LEFT
	JMP  AIM_DONE
AIM_RIGHT:
	MOV  AX,CFG_AI_SPEED
	JMP  AIM_GO
AIM_LEFT:
	MOV  AX,-CFG_AI_SPEED
AIM_GO:
	CALL ACT_MOVE_PLAYER
AIM_DONE:
	POP  AX
	RET
AI_MOVE ENDP

; AI_WANTS_FIRE - OUT: CF = 1 if the CPU pulls the trigger
AI_WANTS_FIRE PROC NEAR
	PUSH AX
	CMP  PU_ACTIVE,0
	JNE  AWF_AIM
	CMP  PLAYER_DEAD_TIMER,0         ; do not waste shots on a wreck
	JNE  AWF_NO
AWF_AIM:
	CALL AI_TARGET_DELTA
	CMP  AX,CFG_AI_AIM
	JG   AWF_NO
	CMP  AX,-CFG_AI_AIM
	JL   AWF_NO
	POP  AX
	STC
	RET
AWF_NO:
	POP  AX
	CLC
	RET
AI_WANTS_FIRE ENDP

;------------------------------------------------------------------------------
; BULLET TABLE HELPERS - IN: SI = table, DI = table end
;------------------------------------------------------------------------------
; PROJ_SPAWN - IN also CX = x, DX = y. OUT: CF = 1 if a free slot was used
PROJ_SPAWN PROC NEAR
	PUSH BX
	MOV  BX,SI
PS_FIND:
	CMP  BYTE PTR [BX+PR_ACTIVE],0
	JE   PS_FOUND
	ADD  BX,PR_SIZE
	CMP  BX,DI
	JB   PS_FIND
	POP  BX
	CLC
	RET
PS_FOUND:
	MOV  BYTE PTR [BX+PR_ACTIVE],1
	MOV  [BX+PR_X],CX
	MOV  [BX+PR_Y],DX
	POP  BX
	STC
	RET
PROJ_SPAWN ENDP

;------------------------------------------------------------------------------
; PSHOT_UPDATE - upward bullets (player 1)
;   classic: test the aliens      duel: test player 2, then the power-up
;------------------------------------------------------------------------------
PSHOT_UPDATE PROC NEAR
	PUSH BX
	PUSH SI
	PUSH DI
	MOV  BX,OFFSET PSHOTS
PSU_LOOP:
	CMP  BYTE PTR [BX+PR_ACTIVE],0
	JE   PSU_NEXT
	SUB  WORD PTR [BX+PR_Y],CFG_PSHOT_SPEED
	CMP  WORD PTR [BX+PR_Y],CFG_HUD_HEIGHT
	JGE  PSU_TEST
	MOV  BYTE PTR [BX+PR_ACTIVE],0
	JMP  PSU_NEXT
PSU_TEST:
	CMP  GAME_MODE,MODE_CLASSIC
	JNE  PSU_DUEL
	CALL COL_PSHOT_VS_ENEMIES
	JMP  PSU_NEXT
PSU_DUEL:
	PUSH BX
	MOV  DI,BX                       ; DI = bullet
	MOV  SI,OFFSET SPR_PSHOT
	MOV  BX,OFFSET PLAYER2           ; target
	CALL COL_SHOT_VS_PLAYER
	JC   PSU_DUEL_DONE
	MOV  BX,OFFSET PLAYER1           ; shooter gets the power-up
	CALL COL_SHOT_VS_PU
PSU_DUEL_DONE:
	POP  BX
PSU_NEXT:
	ADD  BX,PR_SIZE
	CMP  BX,OFFSET PSHOTS_END
	JB   PSU_LOOP
	POP  DI
	POP  SI
	POP  BX
	RET
PSHOT_UPDATE ENDP

;------------------------------------------------------------------------------
; ESHOT_UPDATE - downward bullets (aliens or player 2 / CPU)
;   always test player 1; duel also tests the power-up (shooter: player 2)
;------------------------------------------------------------------------------
ESHOT_UPDATE PROC NEAR
	PUSH AX
	PUSH BX
	PUSH SI
	PUSH DI
	MOV  DI,OFFSET ESHOTS
ESU_LOOP:
	CMP  BYTE PTR [DI+PR_ACTIVE],0
	JE   ESU_NEXT
	MOV  AX,ESHOT_SPEED
	ADD  [DI+PR_Y],AX
	CMP  WORD PTR [DI+PR_Y],CFG_SCREEN_H
	JL   ESU_TEST
	MOV  BYTE PTR [DI+PR_ACTIVE],0
	JMP  ESU_NEXT
ESU_TEST:
	MOV  SI,OFFSET SPR_ESHOT
	MOV  BX,OFFSET PLAYER1
	CALL COL_SHOT_VS_PLAYER
	JC   ESU_NEXT
	CMP  GAME_MODE,MODE_CLASSIC
	JE   ESU_NEXT
	MOV  BX,OFFSET PLAYER2
	CALL COL_SHOT_VS_PU
ESU_NEXT:
	ADD  DI,PR_SIZE
	CMP  DI,OFFSET ESHOTS_END
	JB   ESU_LOOP
	POP  DI
	POP  SI
	POP  BX
	POP  AX
	RET
ESHOT_UPDATE ENDP

;------------------------------------------------------------------------------
; ALIENS (classic mode)
;------------------------------------------------------------------------------
; ENM_LOAD_FORMATION - copy FORMATION_TABLE into ENEMIES
ENM_LOAD_FORMATION PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH SI
	PUSH DI
	MOV  DI,OFFSET ENEMIES
	MOV  CX,ENEMIES_BYTES
	CALL MEM_CLEAR
	MOV  SI,OFFSET FORMATION_TABLE
	MOV  BX,OFFSET ENEMIES
	MOV  CX,MAX_ENEMIES
ELF_LOOP:
	MOV  AL,[SI]
	CMP  AL,0FFh
	JE   ELF_DONE
	MOV  [BX+EN_TYPE],AL
	MOV  BYTE PTR [BX+EN_STATE],ST_FORMATION
	MOV  AX,[SI+1]
	MOV  [BX+EN_HX],AX
	MOV  [BX+EN_X],AX
	MOV  AX,[SI+3]
	MOV  [BX+EN_HY],AX
	MOV  [BX+EN_Y],AX
	ADD  SI,5                        ; ENEMY_SLOT = 1 + 2 + 2 bytes
	ADD  BX,EN_SIZE
	LOOP ELF_LOOP
ELF_DONE:
	POP  DI
	POP  SI
	POP  CX
	POP  BX
	POP  AX
	RET
ENM_LOAD_FORMATION ENDP

; ENM_UPDATE_FORMATION - purple behaviour: sway side to side
ENM_UPDATE_FORMATION PROC NEAR
	PUSH AX
	MOV  AX,FORM_DIR
	ADD  FORM_OFFSET,AX
	CMP  FORM_OFFSET,CFG_FORM_RANGE
	JL   EUF_LEFT
	MOV  FORM_DIR,-CFG_FORM_SPEED
	JMP  EUF_DONE
EUF_LEFT:
	CMP  FORM_OFFSET,-CFG_FORM_RANGE
	JG   EUF_DONE
	MOV  FORM_DIR,CFG_FORM_SPEED
EUF_DONE:
	POP  AX
	RET
ENM_UPDATE_FORMATION ENDP

ENM_UPDATE_ALL PROC NEAR
	PUSH BX
	MOV  BX,OFFSET ENEMIES
EUA_LOOP:
	CALL ENM_UPDATE_ONE
	ADD  BX,EN_SIZE
	CMP  BX,OFFSET ENEMIES_END
	JB   EUA_LOOP
	POP  BX
	RET
ENM_UPDATE_ALL ENDP

;------------------------------------------------------------------------------
; ENM_UPDATE_ONE - IN: BX = alien record. State machine:
;   FORMATION -> (ENM_LAUNCH_DIVER) -> DIVING -> off screen -> RETURNING
;   -> FORMATION ;  any state -> (hit) -> EXPLODING -> slot freed
;------------------------------------------------------------------------------
ENM_UPDATE_ONE PROC NEAR
	PUSH AX
	CMP  BYTE PTR [BX+EN_TYPE],ET_NONE
	JE   EUO_DONE
	MOV  AL,[BX+EN_STATE]
	CMP  AL,ST_FORMATION
	JE   EUO_FORMATION
	CMP  AL,ST_DIVING
	JE   EUO_DIVING
	CMP  AL,ST_RETURNING
	JE   EUO_RETURNING
	DEC  BYTE PTR [BX+EN_TIMER]      ; ST_EXPLODING
	JNZ  EUO_DONE
	MOV  BYTE PTR [BX+EN_TYPE],ET_NONE
	JMP  EUO_DONE
EUO_FORMATION:
	MOV  AX,[BX+EN_HX]
	ADD  AX,FORM_OFFSET
	MOV  [BX+EN_X],AX
	MOV  AX,[BX+EN_HY]
	MOV  [BX+EN_Y],AX
	JMP  EUO_DONE
EUO_DIVING:
	CALL ENM_DIVE_STEP
	JMP  EUO_DONE
EUO_RETURNING:
	CALL ENM_RETURN_STEP
EUO_DONE:
	POP  AX
	RET
ENM_UPDATE_ONE ENDP

; ENM_DIVE_STEP - IN: BX = diver. Green: straight down. Yellow: steers.
ENM_DIVE_STEP PROC NEAR
	PUSH AX
	PUSH DX
	PUSH SI
	MOV  AL,[BX+EN_TYPE]
	XOR  AH,AH
	MOV  SI,AX
	SHL  SI,1
	MOV  AX,TYPE_DIVE_SPEED[SI]
	ADD  [BX+EN_Y],AX
	SHR  SI,1
	MOV  AL,TYPE_DIVE_DRIFT[SI]
	XOR  AH,AH
	OR   AX,AX
	JZ   EDS_FIRE
	MOV  DX,PLAYER_X
	CMP  [BX+EN_X],DX
	JE   EDS_FIRE
	JL   EDS_RIGHT
	SUB  [BX+EN_X],AX
	JMP  EDS_FIRE
EDS_RIGHT:
	ADD  [BX+EN_X],AX
EDS_FIRE:
	CALL ENM_TRY_FIRE
	CMP  WORD PTR [BX+EN_Y],CFG_SCREEN_H
	JL   EDS_DONE
	MOV  BYTE PTR [BX+EN_STATE],ST_RETURNING
	MOV  WORD PTR [BX+EN_Y],CFG_RETURN_START_Y
EDS_DONE:
	POP  SI
	POP  DX
	POP  AX
	RET
ENM_DIVE_STEP ENDP

ENM_RETURN_STEP PROC NEAR
	PUSH AX
	MOV  AX,[BX+EN_HX]
	ADD  AX,FORM_OFFSET
	MOV  [BX+EN_X],AX
	ADD  WORD PTR [BX+EN_Y],CFG_RETURN_SPEED
	MOV  AX,[BX+EN_HY]
	CMP  [BX+EN_Y],AX
	JL   ERS_DONE
	MOV  [BX+EN_Y],AX
	MOV  BYTE PTR [BX+EN_STATE],ST_FORMATION
ERS_DONE:
	POP  AX
	RET
ENM_RETURN_STEP ENDP

;------------------------------------------------------------------------------
; ENM_TRY_FIRE - IN: BX = diver. Fires every TYPE_FIRE_DELAY frames (1/s)
; if the type has F_FIRE and the diver is still above the ship.
;------------------------------------------------------------------------------
ENM_TRY_FIRE PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	MOV  AL,[BX+EN_TYPE]
	XOR  AH,AH
	MOV  SI,AX
	TEST TYPE_FLAGS[SI],F_FIRE
	JZ   ETF_DONE
	DEC  BYTE PTR [BX+EN_TIMER]
	JNZ  ETF_DONE
	MOV  AL,TYPE_FIRE_DELAY[SI]      ; reload: next shot in 1 s
	MOV  [BX+EN_TIMER],AL

	MOV  AX,PLAYER_Y
	SUB  AX,CFG_FIRE_MIN_GAP
	CMP  [BX+EN_Y],AX
	JGE  ETF_DONE

	MOV  CX,[BX+EN_X]
	ADD  CX,CFG_ENEMY_MUZZLE_DX
	MOV  DX,[BX+EN_Y]
	ADD  DX,CFG_ENEMY_MUZZLE_DY
	MOV  SI,OFFSET ESHOTS
	MOV  DI,OFFSET ESHOTS_END
	CALL PROJ_SPAWN
	JNC  ETF_DONE

	MOV  SI,OFFSET SFX_ENEMY_SHOT    ; [SFX] 2 - enemy shoot
	MOV  AL,SND_PRIO_ESHOT
	CALL SND_PLAY
ETF_DONE:
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  AX
	RET
ENM_TRY_FIRE ENDP

;------------------------------------------------------------------------------
; ENM_LAUNCH_DIVER - every DIVE_DELAY frames, pick a random slot and scan
; forward for an alien in formation whose type has F_DIVE (never purple).
;------------------------------------------------------------------------------
ENM_LAUNCH_DIVER PROC NEAR
	DEC  DIVE_TIMER
	JNZ  ELD_RET
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	MOV  AX,DIVE_DELAY
	MOV  DIVE_TIMER,AX
	CALL RNG_NEXT
	XOR  DX,DX
	MOV  CX,MAX_ENEMIES
	DIV  CX                          ; DX = random slot
	MOV  AX,DX
	MOV  CX,EN_SIZE
	MUL  CX
	MOV  BX,OFFSET ENEMIES
	ADD  BX,AX
	MOV  CX,MAX_ENEMIES
ELD_SCAN:
	MOV  AL,[BX+EN_TYPE]
	OR   AL,AL
	JZ   ELD_NEXT
	CMP  BYTE PTR [BX+EN_STATE],ST_FORMATION
	JNE  ELD_NEXT
	XOR  AH,AH
	MOV  SI,AX
	TEST TYPE_FLAGS[SI],F_DIVE
	JZ   ELD_NEXT
	MOV  BYTE PTR [BX+EN_STATE],ST_DIVING
	MOV  BYTE PTR [BX+EN_TIMER],CFG_FIRST_SHOT_DELAY
	JMP  ELD_DONE
ELD_NEXT:
	ADD  BX,EN_SIZE
	CMP  BX,OFFSET ENEMIES_END
	JB   ELD_NOWRAP
	MOV  BX,OFFSET ENEMIES
ELD_NOWRAP:
	LOOP ELD_SCAN
ELD_DONE:
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
ELD_RET:
	RET
ENM_LAUNCH_DIVER ENDP

; ENM_GET_SPRITE - IN: AL = type. OUT: SI = sprite
ENM_GET_SPRITE PROC NEAR
	PUSH AX
	XOR  AH,AH
	MOV  SI,AX
	SHL  SI,1
	MOV  SI,TYPE_SPRITE[SI]
	POP  AX
	RET
ENM_GET_SPRITE ENDP

;------------------------------------------------------------------------------
; POWER-UPS
;   classic: a destroyed yellow alien drops one; it falls, touch to collect
;   duels  : one appears at a random spot after a random delay; it stays
;            still for CFG_DUEL_PU_LIFE frames; SHOOT it to collect it
;------------------------------------------------------------------------------
; PU_SPAWN - classic. IN: BX = destroyed alien. RAGE or SHIELD at random.
PU_SPAWN PROC NEAR
	PUSH AX
	MOV  PU_ACTIVE,1
	MOV  AX,[BX+EN_X]
	ADD  AX,2
	MOV  PU_X,AX
	MOV  AX,[BX+EN_Y]
	MOV  PU_Y,AX
	CALL RNG_NEXT
	MOV  PU_KIND,PU_RAGE
	TEST AH,01h                      ; [EDIT] 50 / 50 odds (high byte bit)
	JZ   PUS_DONE
	MOV  PU_KIND,PU_SHIELD
PUS_DONE:
	POP  AX
	RET
PU_SPAWN ENDP

; PU_SPAWN_RANDOM - duel: random position, random kind, next random delay
PU_SPAWN_RANDOM PROC NEAR
	PUSH AX
	PUSH CX
	MOV  CX,CFG_SCREEN_W-(2*CFG_BOUNDS)-7      ; 7 = power-up width
	CALL RNG_RANGE
	ADD  AX,CFG_BOUNDS
	MOV  PU_X,AX
	MOV  CX,CFG_DUEL_PU_Y_RANGE
	CALL RNG_RANGE
	ADD  AX,CFG_DUEL_PU_Y_MIN
	MOV  PU_Y,AX
	MOV  CX,2                        ; [EDIT] 0 -> RAGE, 1 -> SHIELD
	CALL RNG_RANGE
	INC  AL
	MOV  PU_KIND,AL
	MOV  PU_LIFE,CFG_DUEL_PU_LIFE
	MOV  PU_ACTIVE,1
	MOV  CX,CFG_DUEL_PU_DELAY_RAND   ; wait before the next one
	CALL RNG_RANGE
	ADD  AX,CFG_DUEL_PU_DELAY
	MOV  PU_TIMER,AX
	POP  CX
	POP  AX
	RET
PU_SPAWN_RANDOM ENDP

; PU_UPDATE_DUEL - count the current one down, or wait for the next one
PU_UPDATE_DUEL PROC NEAR
	CMP  PU_ACTIVE,0
	JE   PUD_WAIT
	DEC  PU_LIFE
	JNZ  PUD_RET
	MOV  PU_ACTIVE,0                 ; nobody shot it in time
	RET
PUD_WAIT:
	DEC  PU_TIMER
	JNZ  PUD_RET
	CALL PU_SPAWN_RANDOM
PUD_RET:
	RET
PU_UPDATE_DUEL ENDP

; PU_GET_SPRITE - OUT: SI = sprite of the current PU_KIND
PU_GET_SPRITE PROC NEAR
	PUSH AX
	MOV  AL,PU_KIND
	XOR  AH,AH
	MOV  SI,AX
	SHL  SI,1
	MOV  SI,PU_SPRITE[SI]
	POP  AX
	RET
PU_GET_SPRITE ENDP

; PU_UPDATE - classic: fall, disappear at the bottom, pickup by player 1
PU_UPDATE PROC NEAR
	CMP  PU_ACTIVE,0
	JE   PUU_RET
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	ADD  PU_Y,CFG_PU_SPEED
	CMP  PU_Y,CFG_SCREEN_H
	JL   PUU_TEST
	MOV  PU_ACTIVE,0
	JMP  PUU_DONE
PUU_TEST:
	MOV  BX,OFFSET PLAYER1
	CMP  BYTE PTR [BX+PL_DEAD],0     ; a destroyed ship cannot collect
	JNE  PUU_DONE
	CALL COL_LOAD_PLAYER_AS_A
	MOV  CX,PU_X
	MOV  DX,PU_Y
	CALL PU_GET_SPRITE
	CALL COL_SET_B_FROM_SPRITE
	CALL COL_AABB
	JNC  PUU_DONE
	MOV  PU_ACTIVE,0
	CALL REACT_POWERUP_COLLECTED
PUU_DONE:
	POP  SI
	POP  DX
	POP  CX
	POP  BX
PUU_RET:
	RET
PU_UPDATE ENDP

;------------------------------------------------------------------------------
; COLLISIONS  [BASE] COL_AABB and its parameter block unchanged
;------------------------------------------------------------------------------
COL_AABB PROC NEAR
	PUSH AX
	MOV  AX,COL_A_X
	ADD  AX,COL_A_W
	CMP  AX,COL_B_X
	JLE  AABB_NO
	MOV  AX,COL_B_X
	ADD  AX,COL_B_W
	CMP  COL_A_X,AX
	JGE  AABB_NO
	MOV  AX,COL_A_Y
	ADD  AX,COL_A_H
	CMP  AX,COL_B_Y
	JLE  AABB_NO
	MOV  AX,COL_B_Y
	ADD  AX,COL_B_H
	CMP  COL_A_Y,AX
	JGE  AABB_NO
	POP  AX
	STC
	RET
AABB_NO:
	POP  AX
	CLC
	RET
COL_AABB ENDP

; COL_SET_A/B_FROM_SPRITE - IN: CX = x, DX = y, SI = sprite
COL_SET_A_FROM_SPRITE PROC NEAR
	PUSH AX
	MOV  COL_A_X,CX
	MOV  COL_A_Y,DX
	MOV  AL,[SI]
	XOR  AH,AH
	MOV  COL_A_W,AX
	MOV  AL,[SI+1]
	MOV  COL_A_H,AX
	POP  AX
	RET
COL_SET_A_FROM_SPRITE ENDP

COL_SET_B_FROM_SPRITE PROC NEAR
	PUSH AX
	MOV  COL_B_X,CX
	MOV  COL_B_Y,DX
	MOV  AL,[SI]
	XOR  AH,AH
	MOV  COL_B_W,AX
	MOV  AL,[SI+1]
	MOV  COL_B_H,AX
	POP  AX
	RET
COL_SET_B_FROM_SPRITE ENDP

; COL_LOAD_PLAYER_AS_A - IN: BX = ship. Its box goes into rectangle A.
COL_LOAD_PLAYER_AS_A PROC NEAR
	PUSH CX
	PUSH DX
	PUSH SI
	MOV  CX,[BX+PL_X]
	MOV  DX,[BX+PL_Y]
	MOV  SI,[BX+PL_SPRITE]
	CALL COL_SET_A_FROM_SPRITE
	POP  SI
	POP  DX
	POP  CX
	RET
COL_LOAD_PLAYER_AS_A ENDP

; COL_LOAD_ENEMY_AS_B - IN: DI = alien. OUT: CF = 1 if hittable (box in B)
COL_LOAD_ENEMY_AS_B PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DX
	PUSH SI
	MOV  AL,[DI+EN_TYPE]
	OR   AL,AL
	JZ   CLE_NO
	CMP  BYTE PTR [DI+EN_STATE],ST_EXPLODING
	JE   CLE_NO
	CALL ENM_GET_SPRITE
	MOV  CX,[DI+EN_X]
	MOV  DX,[DI+EN_Y]
	CALL COL_SET_B_FROM_SPRITE
	POP  SI
	POP  DX
	POP  CX
	POP  AX
	STC
	RET
CLE_NO:
	POP  SI
	POP  DX
	POP  CX
	POP  AX
	CLC
	RET
COL_LOAD_ENEMY_AS_B ENDP

;------------------------------------------------------------------------------
; COL_SHOT_VS_PLAYER - IN: DI = bullet, SI = bullet sprite, BX = target ship
; OUT: CF = 1 if it hit (bullet removed, REACT_PLAYER_HIT done)
;------------------------------------------------------------------------------
COL_SHOT_VS_PLAYER PROC NEAR
	PUSH CX
	PUSH DX
	CALL PLY_IS_VULNERABLE
	JNC  CSP_NO
	CALL COL_LOAD_PLAYER_AS_A
	MOV  CX,[DI+PR_X]
	MOV  DX,[DI+PR_Y]
	CALL COL_SET_B_FROM_SPRITE
	CALL COL_AABB
	JNC  CSP_NO
	MOV  BYTE PTR [DI+PR_ACTIVE],0
	CALL REACT_PLAYER_HIT
	POP  DX
	POP  CX
	STC
	RET
CSP_NO:
	POP  DX
	POP  CX
	CLC
	RET
COL_SHOT_VS_PLAYER ENDP

;------------------------------------------------------------------------------
; COL_SHOT_VS_PU - duel. IN: DI = bullet, SI = bullet sprite, BX = shooter
; A bullet that hits the power-up is spent and the shooter gets the power.
;------------------------------------------------------------------------------
COL_SHOT_VS_PU PROC NEAR
	CMP  PU_ACTIVE,0
	JE   CSU_RET
	PUSH CX
	PUSH DX
	PUSH SI
	MOV  CX,[DI+PR_X]
	MOV  DX,[DI+PR_Y]
	CALL COL_SET_A_FROM_SPRITE
	MOV  CX,PU_X
	MOV  DX,PU_Y
	CALL PU_GET_SPRITE
	CALL COL_SET_B_FROM_SPRITE
	CALL COL_AABB
	JNC  CSU_DONE
	MOV  BYTE PTR [DI+PR_ACTIVE],0
	MOV  PU_ACTIVE,0
	CALL REACT_POWERUP_COLLECTED
CSU_DONE:
	POP  SI
	POP  DX
	POP  CX
CSU_RET:
	RET
COL_SHOT_VS_PU ENDP

; COL_PSHOT_VS_ENEMIES - classic. IN: BX = active player bullet
COL_PSHOT_VS_ENEMIES PROC NEAR
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	MOV  CX,[BX+PR_X]
	MOV  DX,[BX+PR_Y]
	MOV  SI,OFFSET SPR_PSHOT
	CALL COL_SET_A_FROM_SPRITE
	MOV  DI,OFFSET ENEMIES
CPE_LOOP:
	CALL COL_LOAD_ENEMY_AS_B
	JNC  CPE_NEXT
	CALL COL_AABB
	JNC  CPE_NEXT
	MOV  BYTE PTR [BX+PR_ACTIVE],0   ; one bullet, one kill
	PUSH BX
	MOV  BX,DI
	CALL REACT_ENEMY_DESTROYED
	POP  BX
	JMP  CPE_DONE
CPE_NEXT:
	ADD  DI,EN_SIZE
	CMP  DI,OFFSET ENEMIES_END
	JB   CPE_LOOP
CPE_DONE:
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	RET
COL_PSHOT_VS_ENEMIES ENDP

; COL_DIVERS_VS_PLAYER - classic: a diver touching player 1 hits it
COL_DIVERS_VS_PLAYER PROC NEAR
	PUSH BX
	PUSH DI
	MOV  BX,OFFSET PLAYER1
	CALL PLY_IS_VULNERABLE
	JNC  CDP_DONE
	CALL COL_LOAD_PLAYER_AS_A
	MOV  DI,OFFSET ENEMIES
CDP_LOOP:
	CMP  BYTE PTR [DI+EN_STATE],ST_DIVING
	JNE  CDP_NEXT
	CALL COL_LOAD_ENEMY_AS_B
	JNC  CDP_NEXT
	CALL COL_AABB
	JNC  CDP_NEXT
	PUSH BX
	MOV  BX,DI
	CALL REACT_ENEMY_DESTROYED
	POP  BX
	CALL REACT_PLAYER_HIT
	JMP  CDP_DONE
CDP_NEXT:
	ADD  DI,EN_SIZE
	CMP  DI,OFFSET ENEMIES_END
	JB   CDP_LOOP
CDP_DONE:
	POP  DI
	POP  BX
	RET
COL_DIVERS_VS_PLAYER ENDP

;------------------------------------------------------------------------------
; REACTIONS - what happens after a hit
;------------------------------------------------------------------------------
; REACT_ENEMY_DESTROYED - IN: BX = alien record
REACT_ENEMY_DESTROYED PROC NEAR
	PUSH AX
	PUSH CX
	PUSH SI
	MOV  AL,[BX+EN_TYPE]
	XOR  AH,AH
	MOV  SI,AX
	SHL  SI,1
	MOV  AX,TYPE_POINTS[SI]
	SHR  SI,1
	CMP  BYTE PTR [BX+EN_STATE],ST_DIVING
	JNE  RED_ADD
	MOV  CL,CFG_DIVE_BONUS_SHIFT
	SHL  AX,CL
RED_ADD:
	CALL EVT_ADD_SCORE

	TEST TYPE_FLAGS[SI],F_DROP       ; yellow: drop a power-up
	JZ   RED_BOOM
	CMP  PU_ACTIVE,0
	JNE  RED_BOOM
	CALL PU_SPAWN
RED_BOOM:
	MOV  BYTE PTR [BX+EN_STATE],ST_EXPLODING
	MOV  BYTE PTR [BX+EN_TIMER],CFG_EXPLODE_FRAMES
	MOV  SI,OFFSET SFX_ENEMY_DOWN    ; [SFX] 3 - enemy destroyed
	MOV  AL,SND_PRIO_BOOM
	CALL SND_PLAY
	POP  SI
	POP  CX
	POP  AX
	RET
REACT_ENEMY_DESTROYED ENDP

;------------------------------------------------------------------------------
; REACT_PLAYER_HIT - IN: BX = ship hit by a bullet or a diver
;   shield up -> it absorbs the impact (one hit less)
;   no shield -> EVT_LOSE_LIFE
;------------------------------------------------------------------------------
REACT_PLAYER_HIT PROC NEAR
	CALL PLY_IS_VULNERABLE
	JNC  RPH_DONE
	CMP  BYTE PTR [BX+PL_SHIELD],0
	JE   RPH_LOSE
	DEC  BYTE PTR [BX+PL_SHIELD]
	; [HOOK] shield impact sound
	RET
RPH_LOSE:
	CALL EVT_LOSE_LIFE
RPH_DONE:
	RET
REACT_PLAYER_HIT ENDP

; REACT_POWERUP_COLLECTED - IN: BX = ship that gets it. [EDIT] the boosts
REACT_POWERUP_COLLECTED PROC NEAR
	CMP  PU_KIND,PU_RAGE
	JNE  RPC_SHIELD
	MOV  WORD PTR [BX+PL_RAGE],CFG_RAGE_FRAMES  ; auto-fire 2/s
	MOV  BYTE PTR [BX+PL_COOLDOWN],0
	JMP  RPC_DONE
RPC_SHIELD:
	MOV  BYTE PTR [BX+PL_SHIELD],CFG_SHIELD_HITS ; refilled to full
RPC_DONE:
	; [HOOK] pickup sound
	RET
REACT_POWERUP_COLLECTED ENDP


;##############################################################################
;##   MODULE 3 - MENU                                                        ##
;##############################################################################

;------------------------------------------------------------------------------
; MENU_MAIN - title, controls, mode choice, high score
;   S classic (aliens)   A vs AI   P vs player 2   E exit
;------------------------------------------------------------------------------
MENU_MAIN PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	CALL SND_STOP
	CALL GFX_INIT_VIDEO
	CALL UI_REFRESH_NUMBERS
	MOV  BX,OFFSET MAIN_MENU_LAYOUT
	CALL UI_DRAW_TEXT_LIST
	MOV  CX,80                       ; [EDIT] title underline
	MOV  DX,27
	MOV  SI,168
	MOV  DI,2
	MOV  BL,CFG_COLOR_PURPLE
	CALL GFX_FILL_RECT
	CALL INP_FLUSH_BUFFER
MM_WAIT_KEY:
	CALL INP_WAIT_KEY_LOWER
	CMP  AL,KEY_MENU_START
	JNE  MM_TRY_AI
	MOV  GAME_MODE,MODE_CLASSIC
	JMP  MM_START
MM_TRY_AI:
	CMP  AL,KEY_MENU_VS_AI
	JNE  MM_TRY_P2
	MOV  GAME_MODE,MODE_VS_AI
	JMP  MM_START
MM_TRY_P2:
	CMP  AL,KEY_MENU_VS_P2
	JNE  MM_TRY_EXIT
	MOV  GAME_MODE,MODE_VS_P2
	JMP  MM_START
MM_TRY_EXIT:
	CMP  AL,KEY_MENU_EXIT
	JNE  MM_WAIT_KEY
	MOV  CURRENT_SCENE,SCENE_EXIT
	JMP  MM_DONE
MM_START:
	CALL EVT_START_MATCH
MM_DONE:
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
	RET
MENU_MAIN ENDP

;------------------------------------------------------------------------------
; MENU_GAME_OVER - end screen; R replays the same mode, E goes to the menu.
; The jingle started by EVT_END_MATCH keeps playing here.
;------------------------------------------------------------------------------
MENU_GAME_OVER PROC NEAR
	PUSH AX
	PUSH BX
	PUSH DX
	PUSH SI
	CALL GFX_INIT_VIDEO
	CALL UI_REFRESH_NUMBERS
	MOV  AL,GAME_RESULT              ; title from the RESULT_* tables
	XOR  AH,AH
	MOV  SI,AX
	MOV  DL,RESULT_COLUMN[SI]
	MOV  BL,RESULT_COLOR[SI]
	SHL  SI,1
	MOV  SI,RESULT_TEXT[SI]
	MOV  DH,6
	CALL GFX_PRINT_AT
	MOV  BX,OFFSET END_SCREEN_LAYOUT
	CMP  GAME_MODE,MODE_CLASSIC
	JE   MGO_LAYOUT
	MOV  BX,OFFSET END_DUEL_LAYOUT
MGO_LAYOUT:
	CALL UI_DRAW_TEXT_LIST
	CALL INP_FLUSH_BUFFER
MGO_WAIT_KEY:
	CALL INP_WAIT_KEY_LOWER
	CMP  AL,KEY_RESTART
	JNE  MGO_TRY_MENU
	CALL EVT_START_MATCH
	JMP  MGO_DONE
MGO_TRY_MENU:
	CMP  AL,KEY_BACK_TO_MENU
	JNE  MGO_WAIT_KEY
	MOV  CURRENT_SCENE,SCENE_MENU
MGO_DONE:
	POP  SI
	POP  DX
	POP  BX
	POP  AX
	RET
MENU_GAME_OVER ENDP

;------------------------------------------------------------------------------
; UI_REFRESH_NUMBERS - write every number into its text (HUD, menu, end)
;------------------------------------------------------------------------------
UI_REFRESH_NUMBERS PROC NEAR
	PUSH AX
	PUSH CX
	PUSH DI
	MOV  AX,SCORE
	MOV  DI,OFFSET TEXT_HUD_SCORE+HUD_SCORE_DIGITS
	MOV  CX,5
	CALL UI_NUM_TO_TEXT
	MOV  AX,HI_SCORE
	MOV  DI,OFFSET TEXT_HUD_HI+HUD_HI_DIGITS
	CALL UI_NUM_TO_TEXT
	MOV  CX,1                        ; the rest are single digits
	MOV  AX,WAVE
	MOV  DI,OFFSET TEXT_HUD_WAVE+HUD_WAVE_DIGIT
	CALL UI_NUM_TO_TEXT
	MOV  AX,CFG_WAVES_TO_WIN
	MOV  DI,OFFSET TEXT_HUD_WAVE+HUD_WAVE_TOTAL
	CALL UI_NUM_TO_TEXT
	MOV  AL,LIVES                    ; player 1
	XOR  AH,AH
	MOV  DI,OFFSET TEXT_HUD_LIVES+HUD_LIVES_DIGITS
	CALL UI_NUM_TO_TEXT
	MOV  DI,OFFSET TEXT_HUD_P1+HUD_P1_DIGIT
	CALL UI_NUM_TO_TEXT
	MOV  AL,PLAYER2[PL_LIVES]        ; player 2 / CPU
	XOR  AH,AH
	MOV  DI,OFFSET TEXT_HUD_P2+HUD_P2_DIGIT
	CALL UI_NUM_TO_TEXT
	MOV  DI,OFFSET TEXT_HUD_CPU+HUD_CPU_DIGIT
	CALL UI_NUM_TO_TEXT
	POP  DI
	POP  CX
	POP  AX
	RET
UI_REFRESH_NUMBERS ENDP

;------------------------------------------------------------------------------
; UI_NUM_TO_TEXT - unsigned AX -> CX decimal digits at DS:DI (zero padded)
; [NOTE] DIV by 10 leaves the lowest digit in DX; digits are written from
; the last position backwards. Generalises the base's "+ 30h" trick.
;------------------------------------------------------------------------------
UI_NUM_TO_TEXT PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH DI
	ADD  DI,CX
	DEC  DI
	MOV  BX,10
UNT_LOOP:
	XOR  DX,DX
	DIV  BX
	ADD  DL,'0'
	MOV  [DI],DL
	DEC  DI
	LOOP UNT_LOOP
	POP  DI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
	RET
UI_NUM_TO_TEXT ENDP

; UI_DRAW_TEXT_LIST - IN: BX = layout {DB row, col, colour; DW string}, 0FFh
UI_DRAW_TEXT_LIST PROC NEAR
	PUSH BX
	PUSH DX
	PUSH SI
UDTL_NEXT:
	MOV  DH,[BX]
	CMP  DH,0FFh
	JE   UDTL_DONE
	MOV  DL,[BX+1]
	PUSH BX
	MOV  SI,[BX+3]                   ; read the pointer before BL changes
	MOV  BL,[BX+2]
	CALL GFX_PRINT_AT
	POP  BX
	ADD  BX,5
	JMP  UDTL_NEXT
UDTL_DONE:
	POP  SI
	POP  DX
	POP  BX
	RET
UI_DRAW_TEXT_LIST ENDP

;------------------------------------------------------------------------------
; UI_PRINT_STATUS - IN: BX = ship, DH = row, DL = column
; Prints "RAGE" and/or "SHIELD n" when that ship has them.
;------------------------------------------------------------------------------
UI_PRINT_STATUS PROC NEAR
	PUSH AX
	PUSH BX
	PUSH DX
	PUSH SI
	PUSH DI
	MOV  DI,BX
	CMP  WORD PTR [DI+PL_RAGE],0
	JE   UPS_SHIELD
	MOV  SI,OFFSET TEXT_HUD_RAGE
	MOV  BL,CFG_COLOR_RAGE
	CALL GFX_PRINT_AT
	ADD  DL,5
UPS_SHIELD:
	MOV  AL,[DI+PL_SHIELD]
	OR   AL,AL
	JZ   UPS_DONE
	ADD  AL,'0'
	MOV  TEXT_HUD_SHIELD+HUD_SHIELD_DIGIT,AL
	MOV  SI,OFFSET TEXT_HUD_SHIELD
	MOV  BL,CFG_COLOR_SHIELD
	CALL GFX_PRINT_AT
UPS_DONE:
	POP  DI
	POP  SI
	POP  DX
	POP  BX
	POP  AX
	RET
UI_PRINT_STATUS ENDP


;##############################################################################
;##   MODULE 4 - PAINT                                                       ##
;##############################################################################

; GFX_INIT_VIDEO - [BASE] mode 13h (clears the screen) + border colour
GFX_INIT_VIDEO PROC NEAR
	PUSH AX
	PUSH BX
	MOV  AH,00h
	MOV  AL,13h
	INT  10h
	MOV  AH,0Bh
	MOV  BH,00h
	MOV  BL,COLOR_BG
	INT  10h
	POP  BX
	POP  AX
	RET
GFX_INIT_VIDEO ENDP

; GFX_WAIT_VRETRACE - wait for the start of the vertical retrace (3DAh bit 3)
GFX_WAIT_VRETRACE PROC NEAR
	PUSH AX
	PUSH DX
	MOV  DX,VGA_STATUS
GWV_IN_RETRACE:
	IN   AL,DX
	TEST AL,08h
	JNZ  GWV_IN_RETRACE
GWV_WAIT_START:
	IN   AL,DX
	TEST AL,08h
	JZ   GWV_WAIT_START
	POP  DX
	POP  AX
	RET
GFX_WAIT_VRETRACE ENDP

;------------------------------------------------------------------------------
; GFX_CLEAR_FRAME - plain black background, no decoration.
; [NOTE] REP STOSW writes AX (two pixels) CX times to ES:DI = A000:0000.
;------------------------------------------------------------------------------
GFX_CLEAR_FRAME PROC NEAR
	CMP  FAST_CLEAR,0
	JNE  GCF_FAST
	CALL GFX_INIT_VIDEO
	RET
GCF_FAST:
	CMP  WAIT_VRETRACE,0
	JE   GCF_FILL
	CALL GFX_WAIT_VRETRACE
GCF_FILL:
	PUSH AX
	PUSH CX
	PUSH DI
	PUSH ES
	MOV  AX,VGA_SEGMENT
	MOV  ES,AX
	XOR  DI,DI
	MOV  AL,COLOR_BG
	MOV  AH,AL
	MOV  CX,(CFG_SCREEN_W*CFG_SCREEN_H)/2
	CLD
	REP  STOSW
	POP  ES
	POP  DI
	POP  CX
	POP  AX
	RET
GFX_CLEAR_FRAME ENDP

;------------------------------------------------------------------------------
; GFX_DRAW_SPRITE - 1-bit sprite straight into video memory
; IN: CX = x, DX = y (may be off the top/bottom), SI = sprite, BL = colour
; [NOTE] Pixel (x,y) is byte y*320+x at A000h. The first row's address is
; computed once with MUL, then +320 per row. Each row word is shifted left;
; the bit that drops into CF decides if the pixel is drawn. Rows outside
; 0..199 are skipped; X limits are kept by the game logic.
;------------------------------------------------------------------------------
GFX_DRAW_SPRITE PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	PUSH BP
	PUSH ES
	MOV  GDS_Y,DX
	MOV  AX,VGA_SEGMENT
	MOV  ES,AX
	MOV  AX,DX
	MOV  BP,CFG_SCREEN_W
	MUL  BP
	ADD  AX,CX
	MOV  DI,AX
	MOV  AL,[SI]
	XOR  AH,AH
	MOV  BP,AX                       ; BP = width
	MOV  BH,[SI+1]                   ; BH = rows left, BL = colour
	ADD  SI,2
	MOV  DX,GDS_Y
GDS_ROW:
	OR   BH,BH
	JZ   GDS_DONE
	CMP  DX,CFG_SCREEN_H
	JGE  GDS_DONE
	CMP  DX,0
	JL   GDS_NEXT_ROW
	MOV  AX,[SI]
	PUSH DI
	MOV  CX,BP
GDS_PIXEL:
	SHL  AX,1
	JNC  GDS_SKIP
	MOV  ES:[DI],BL
GDS_SKIP:
	INC  DI
	LOOP GDS_PIXEL
	POP  DI
GDS_NEXT_ROW:
	ADD  SI,2
	ADD  DI,CFG_SCREEN_W
	INC  DX
	DEC  BH
	JMP  GDS_ROW
GDS_DONE:
	POP  ES
	POP  BP
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
	RET
GFX_DRAW_SPRITE ENDP

; GFX_FILL_RECT - [BASE] unchanged BIOS rectangle (menu underline)
; IN: CX = x, DX = y, SI = width, DI = height, BL = colour
GFX_FILL_RECT PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	PUSH BP
	CMP  SI,0
	JLE  GFR_DONE
	CMP  DI,0
	JLE  GFR_DONE
	MOV  BP,CX
	ADD  SI,CX
	ADD  DI,DX
	MOV  BH,00h
GFR_ROW:
	MOV  CX,BP
GFR_COL:
	MOV  AH,0Ch
	MOV  AL,BL
	INT  10h
	INC  CX
	CMP  CX,SI
	JL   GFR_COL
	INC  DX
	CMP  DX,DI
	JL   GFR_ROW
GFR_DONE:
	POP  BP
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
	RET
GFX_FILL_RECT ENDP

;------------------------------------------------------------------------------
; ENTITY RENDERERS
;------------------------------------------------------------------------------
GFX_DRAW_ENEMIES PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	MOV  DI,OFFSET ENEMIES
GDE_LOOP:
	MOV  AL,[DI+EN_TYPE]
	OR   AL,AL
	JZ   GDE_NEXT
	MOV  CX,[DI+EN_X]
	MOV  DX,[DI+EN_Y]
	CMP  BYTE PTR [DI+EN_STATE],ST_EXPLODING
	JNE  GDE_NORMAL
	MOV  SI,OFFSET SPR_EXPLOSION
	MOV  BL,COLOR_EXPLOSION
	JMP  GDE_DRAW
GDE_NORMAL:
	CALL ENM_GET_SPRITE
	XOR  AH,AH
	MOV  BX,AX
	MOV  BL,TYPE_COLOR[BX]
GDE_DRAW:
	CALL GFX_DRAW_SPRITE
GDE_NEXT:
	ADD  DI,EN_SIZE
	CMP  DI,OFFSET ENEMIES_END
	JB   GDE_LOOP
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
	RET
GFX_DRAW_ENEMIES ENDP

;------------------------------------------------------------------------------
; GFX_DRAW_PLAYER - IN: BX = ship. Draws the ship in its own sprite/colour,
; an explosion after a hit, a blink while invulnerable, and the shield
; bubble (colour from SHIELD_COLOR by hits left).
;------------------------------------------------------------------------------
GFX_DRAW_PLAYER PROC NEAR
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	PUSH DI
	MOV  DI,BX                       ; DI = ship, BL is needed for colours
	MOV  CX,[DI+PL_X]
	MOV  DX,[DI+PL_Y]
	CMP  BYTE PTR [DI+PL_DEAD],0
	JE   GDP_ALIVE
	CMP  BYTE PTR [DI+PL_DEAD],CFG_RESPAWN_FRAMES-(CFG_EXPLODE_FRAMES*2)
	JBE  GDP_DONE                    ; explosion only during the first frames
	MOV  SI,OFFSET SPR_EXPLOSION
	MOV  BL,COLOR_EXPLOSION
	CALL GFX_DRAW_SPRITE
	JMP  GDP_DONE
GDP_ALIVE:
	CMP  BYTE PTR [DI+PL_INVULN],0
	JE   GDP_SHIP
	TEST BYTE PTR FRAME_COUNT,02h    ; blink: hidden every other 2 frames
	JZ   GDP_DONE
GDP_SHIP:
	MOV  SI,[DI+PL_SPRITE]
	MOV  BL,[DI+PL_COLOR]
	CALL GFX_DRAW_SPRITE
	MOV  AL,[DI+PL_SHIELD]
	OR   AL,AL
	JZ   GDP_DONE
	XOR  AH,AH
	MOV  BX,AX
	MOV  BL,SHIELD_COLOR[BX]
	SUB  CX,2                        ; bubble is 2 px larger on each side
	SUB  DX,2
	MOV  SI,OFFSET SPR_SHIELD
	CALL GFX_DRAW_SPRITE
GDP_DONE:
	POP  DI
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
	RET
GFX_DRAW_PLAYER ENDP

GFX_DRAW_SHOTS PROC NEAR
	PUSH BX
	PUSH SI
	PUSH DI
	PUSH BP
	MOV  DI,OFFSET PSHOTS
	MOV  BP,OFFSET PSHOTS_END
	MOV  SI,OFFSET SPR_PSHOT
	MOV  BL,COLOR_PSHOT
	CALL GFX_DRAW_PROJ_TABLE
	MOV  DI,OFFSET ESHOTS
	MOV  BP,OFFSET ESHOTS_END
	MOV  SI,OFFSET SPR_ESHOT
	MOV  BL,COLOR_ESHOT
	CALL GFX_DRAW_PROJ_TABLE
	POP  BP
	POP  DI
	POP  SI
	POP  BX
	RET
GFX_DRAW_SHOTS ENDP

; GFX_DRAW_PROJ_TABLE - IN: DI = table, BP = end, SI = sprite, BL = colour
GFX_DRAW_PROJ_TABLE PROC NEAR
	PUSH CX
	PUSH DX
	PUSH DI
GDPT_LOOP:
	CMP  BYTE PTR [DI+PR_ACTIVE],0
	JE   GDPT_NEXT
	MOV  CX,[DI+PR_X]
	MOV  DX,[DI+PR_Y]
	CALL GFX_DRAW_SPRITE
GDPT_NEXT:
	ADD  DI,PR_SIZE
	CMP  DI,BP
	JB   GDPT_LOOP
	POP  DI
	POP  DX
	POP  CX
	RET
GFX_DRAW_PROJ_TABLE ENDP

GFX_DRAW_POWERUP PROC NEAR
	CMP  PU_ACTIVE,0
	JE   GDPU_RET
	PUSH AX
	PUSH BX
	PUSH CX
	PUSH DX
	PUSH SI
	CALL PU_GET_SPRITE
	MOV  AL,PU_KIND
	XOR  AH,AH
	MOV  BX,AX
	MOV  BL,PU_COLOR[BX]
	MOV  CX,PU_X
	MOV  DX,PU_Y
	CALL GFX_DRAW_SPRITE
	POP  SI
	POP  DX
	POP  CX
	POP  BX
	POP  AX
GDPU_RET:
	RET
GFX_DRAW_POWERUP ENDP

;------------------------------------------------------------------------------
; GFX_DRAW_HUD
;   classic: row 0 score, hi, wave, ships  - row 1 P1 status
;   duels  : row 0 "P1 SHIPS n" left, "P2/CPU SHIPS n" right
;            row 1 P1 status left, P2 status right
;------------------------------------------------------------------------------
GFX_DRAW_HUD PROC NEAR
	PUSH BX
	PUSH DX
	PUSH SI
	CALL UI_REFRESH_NUMBERS
	CMP  GAME_MODE,MODE_CLASSIC
	JNE  GDH_DUEL
	MOV  BX,OFFSET HUD_LAYOUT
	CALL UI_DRAW_TEXT_LIST
	JMP  GDH_STATUS
GDH_DUEL:
	MOV  DH,0
	MOV  DL,0
	MOV  SI,OFFSET TEXT_HUD_P1
	MOV  BL,CFG_COLOR_SHIP
	CALL GFX_PRINT_AT
	MOV  DL,30
	MOV  SI,OFFSET TEXT_HUD_P2
	CMP  GAME_MODE,MODE_VS_AI
	JNE  GDH_RIGHT
	MOV  DL,29
	MOV  SI,OFFSET TEXT_HUD_CPU
GDH_RIGHT:
	MOV  BL,CFG_COLOR_SHIP2
	CALL GFX_PRINT_AT
	MOV  BX,OFFSET PLAYER2
	MOV  DH,1
	MOV  DL,25
	CALL UI_PRINT_STATUS
GDH_STATUS:
	MOV  BX,OFFSET PLAYER1
	MOV  DH,1
	MOV  DL,0
	CALL UI_PRINT_STATUS
	POP  SI
	POP  DX
	POP  BX
	RET
GFX_DRAW_HUD ENDP

; GFX_PRINT_AT - IN: DH = row, DL = column, SI = '$' string, BL = colour
GFX_PRINT_AT PROC NEAR
	PUSH AX
	PUSH BX
	PUSH DX
	PUSH SI
	PUSH BX
	MOV  AH,02h
	MOV  BH,00h
	INT  10h
	POP  BX
GPA_NEXT:
	MOV  AL,[SI]
	CMP  AL,'$'
	JE   GPA_DONE
	MOV  AH,0Eh
	MOV  BH,00h
	INT  10h
	INC  SI
	JMP  GPA_NEXT
GPA_DONE:
	POP  SI
	POP  DX
	POP  BX
	POP  AX
	RET
GFX_PRINT_AT ENDP

; GFX_RESTORE_TEXT_MODE - [BASE] unchanged
GFX_RESTORE_TEXT_MODE PROC NEAR
	PUSH AX
	MOV  AH,00h
	MOV  AL,02h
	INT  10h
	POP  AX
	RET
GFX_RESTORE_TEXT_MODE ENDP

CODE ENDS
END MAIN