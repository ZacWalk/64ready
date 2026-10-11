; ===========================================================================
; THE GAME: one frame at a time
; ===========================================================================
main:
        JSR title_start
main_loop:
        JSR wait_frame
        JSR screen_work
        JSR read_joystick
        INC state_t
        BNE ml_t
        INC state_t+1
ml_t:
        JSR run_state
        JSR build_display
        JSR update_hud
        JMP main_loop

run_state:
        LDX state
        LDA state_hi,X
        PHA
        LDA state_lo,X
        PHA
        RTS

state_lo:
        BYTE <(do_title-1),<(do_ready-1),<(do_play-1),<(do_warning-1),<(do_boss-1)
        BYTE <(do_clear-1),<(do_over-1),<(do_initials-1),<(do_scores-1)
state_hi:
        BYTE >(do_title-1),>(do_ready-1),>(do_play-1),>(do_warning-1),>(do_boss-1)
        BYTE >(do_clear-1),>(do_over-1),>(do_initials-1),>(do_scores-1)

; A = the state to go to
enter_state:
        STA state
        LDA #0
        STA state_t
        STA state_t+1
        LDA #1
        STA card_dirty      ; its card
        RTS

read_joystick:
        LDA joy
        STA joy_was
        LDA JOYSTICK
        EOR #$FF
        AND #%00011111
        STA joy
        EOR joy_was
        AND joy
        STA joy_new         ; just pressed this frame
        RTS

; ---------------------------------------------------------------------------
; The title: the first stage's world going by, the name, and the best pilots
; ---------------------------------------------------------------------------
title_start:
        LDA #TUNE_STOP
        STA tune_req
        LDA #0
        STA stage_index
        STA score
        STA score+1
        STA score+2
        STA score+3
        JSR setup_stage
        LDA #0
        STA p_alive
        STA scrolling       ; the title is still
        LDA #22             ; no scroll pending: skip redundant copy_step/card redraws
        STA copy_row
        LDA #$1B            ; display back on after setup_stage
        STA VIC+$11
        ; the high score: the table's best
        LDA hs_score0
        STA hi_score
        LDA hs_score1
        STA hi_score+1
        LDA hs_score2
        STA hi_score+2
        LDA hs_score3
        STA hi_score+3
        LDA #ST_TITLE
        JMP enter_state

do_title:
        LDA state_t+1
        CMP #3              ; about 15 seconds: the title afresh
        BCC tt_go
        JMP title_start
tt_go:
        LDA state_t+1       ; deaf to fire for the first 30 frames
        BNE tt_ready
        LDA state_t
        CMP #30
        BCC tt_wait
tt_ready:
        LDA joy_new
        AND #JOY_FIRE
        BEQ tt_wait
        JMP new_game
tt_wait:
        RTS

; ---------------------------------------------------------------------------
; A new game, and each stage
; ---------------------------------------------------------------------------
new_game:
        LDA #0
        STA score
        STA score+1
        STA score+2
        STA score+3
        STA p_speed
        STA p_pods
        STA new_entry
        LDA #FIRST_STAGE
        STA stage_index
        LDA #1
        STA p_weapon
        LDA #START_LIVES
        STA lives
        LDA #$00            ; the first extra ship at 20000
        STA next_life
        LDA #$02
        STA next_life+1
        LDA #0
        STA next_life+2
        LDA #SFX_SELECT
        JSR sfx_play
        JMP start_stage

start_stage:
        JSR setup_stage
        JSR draw_stage_intro
        LDA #22             ; keep copy_step idle during GET READY (no 41k-cycle card redraws!)
        STA copy_row
        LDA #$1B            ; display back on now that screen & intro are ready
        STA VIC+$11
        ; the ship flies in
        LDA #12
        STA p_x
        LDA #110
        STA p_y
        LDA #0
        STA p_xf
        STA p_yf
        STA p_charge
        STA p_held
        STA p_cool
        STA respawn_in
        LDA #1
        STA p_alive
        STA p_flyin
        STA no_miss
        LDA #120
        STA p_invuln
        LDA #0              ; the world waits while GET READY shows
        STA scrolling
        LDA stage5
        STA tune_req        ; its tune, which begins with the ramp in
        LDA #ST_READY
        JMP enter_state

; The stage's world, looks and difficulty, from stage_index (0, 1, ...)
setup_stage:
        LDA #0
        STA VIC+$15
        STA scrolling
        LDA #$0B            ; blank screen while rebuilding the 40x21 playfield cleanly
        STA VIC+$11
        LDA stage_index
        LDX #0
ss_mod:
        CMP #5
        BCC ss_got
        SBC #5
        INX
        BNE ss_mod
ss_got:
        STA stage5
        STX loop
        ; its colours
        TAX
        LDA look_sky,X
        STA top_d021
        STA VIC+$21
        LDA look_dark,X
        STA top_d022
        LDA look_mid,X
        STA top_d023
        LDA look_light,X
        ORA #MULTI
        STA play_cram
        LDA look_flesh,X
        STA col_flesh
        LDA look_armour,X
        STA col_armour
        LDA #LIGHT_GREY
        STA col_metal
        LDA look_eye,X
        STA col_eye
        LDA #$10            ; multicolour, 38 columns
        STA mode_d016
        ; its data
        LDA stage_runs_lo,X
        STA run_ptr
        LDA stage_runs_hi,X
        STA run_ptr+1
        LDA stage_props_lo,X
        STA props_ptr
        LDA stage_props_hi,X
        STA props_ptr+1
        LDA stage_waves_lo,X
        STA wave_ptr
        LDA stage_waves_hi,X
        STA wave_ptr+1
        LDA stage_spots_lo,X
        STA spots_ptr
        LDA stage_spots_hi,X
        STA spots_ptr+1
        LDA stage_length_lo,X
        STA stage_len
        LDA stage_length_hi,X
        STA stage_len+1
        LDA stage_arena_lo,X
        STA arena_col
        LDA stage_arena_hi,X
        STA arena_col+1
        JSR difficulty
        JSR restore_terrain
        JSR clear_objects
        JSR next_prop
        JSR first_wave
        ; the screens, from the stage's first 40 columns
        LDA #0
        STA world_col
        STA world_col+1
        STA run_left
        STA prop_on
        STA band_rows
        STA boss_draw
        STA scroll_x
        STA scroll_x+1
        STA scroll_sub
        STA flip_now
        LDX #MAX_STARS-1
ss_stars:
        LDA star_init_lo,X
        STA star_x,X
        LDA star_init_hi,X
        STA star_xh,X
        DEX
        BPL ss_stars
        LDA #$FF
        STA star_last_xs
        LDA #7
        STA show_xscroll
        STA disp_xscroll
        LDA #>SCREEN_A
        STA front
        LDA #>SCREEN_B
        STA back
        JSR fill_screen
        LDA #0
        STA copy_row
        ; colour RAM: the playfield in the rock's light colour
        LDX #0
        LDA play_cram
ss_cram:
        STA COLORS,X
        STA COLORS+$100,X
        STA COLORS+$200,X
        INX
        BNE ss_cram
        LDX #(21*40-$300)-1
ss_cram2:
        STA COLORS+$300,X
        DEX
        BPL ss_cram2
        JSR draw_hud
        LDA #1
        STA scrolling
        RTS

; How hard stage_index is, as in the web game: bullet speed 1.25+0.14i
; pixels a frame, fire rate 1+0.22i, toughness i/2, boss 110+45i.
difficulty:
        LDA stage_index
        CMP #15
        BCC df_i
        LDA #15
df_i:
        TAX
        STX fire_rate       ; reloads shorten by tables indexed by this
        LDA bspeed_tab,X    ; bullet speed, 64ths of a pixel a frame
        STA b_speed
        LDA chance_tab,X    ; formation flyers' potshots
        STA fire_chance
        TXA
        LSR
        STA toughness
        LDA boss_hp_lo,X
        STA boss_hp_max
        LDA boss_hp_hi,X
        STA boss_hp_max+1
        JMP make_velocities

; Puts back the terrain's characters after a boss has borrowed them.
restore_terrain:
        LDX #0
rt_loop:
        LDA terrain_chars,X
        STA CHARSET+$80*8,X
        LDA terrain_chars+$100,X
        STA CHARSET+$80*8+$100,X
        INX
        BNE rt_loop
        ; and which of their rows are solid ($80-$FF, 128 bytes)
        LDX #127
rt_solid:
        LDA solid_lo_init,X
        STA solid_lo+$80,X
        LDA solid_hi_init,X
        STA solid_hi+$80,X
        DEX
        BPL rt_solid
        RTS

; ---------------------------------------------------------------------------
; The states of a stage
; ---------------------------------------------------------------------------
do_ready:
        JSR update_world
        LDA state_t
        CMP #READY_TIME
        BCC sr_wait
        LDA #0
        STA copy_row        ; start building back buffer from SCREEN_A (with intro) now!
        LDA #1
        STA scrolling
        LDA #ST_PLAY
        JMP enter_state
sr_wait:
        RTS

do_play:
        JSR update_world
        LDA scrolling       ; stopped: that was the last ship
        BEQ sp_on
        ; the end of the stage: the arena
        LDA scroll_x+1
        CMP stage_len+1
        BCC sp_on
        BNE sp_end
        LDA scroll_x
        CMP stage_len
        BCC sp_on
sp_end:
        LDA #0
        STA scrolling
        LDA #TUNE_STOP
        STA tune_req
        LDA #SFX_WARN
        JSR sfx_play
        JSR load_boss       ; the arena is all there is on screen now
        LDA #ST_WARNING
        JMP enter_state
sp_on:
        RTS

do_warning:
        JSR update_world
        JSR slide_stripes
        LDA state_t
        CMP #WARNING_TIME
        BCC sw_wait
        LDA #TUNE_BOSS
        STA tune_req
        JSR boss_enter
        LDA #ST_BOSS
        JMP enter_state
sw_wait:
        RTS

do_boss:
        JSR update_world
        LDA boss_phase
        CMP #BP_GONE
        BNE sb_on
        JMP clear_stage
sb_on:
        RTS

clear_stage:
        LDA #0
        STA bonus
        STA respawn_in
        LDA no_miss
        BEQ cs_nobonus
        LDA #$50            ; no miss: 5000
        STA bonus
        LDA #0
        LDX #$50
        LDY #0
        JSR add_score
cs_nobonus:
        JSR kill_all_enemies
        LDA #TUNE_STOP
        STA tune_req
        LDA #SFX_ONEUP
        JSR sfx_play
        LDA #ST_CLEAR
        JMP enter_state

do_clear:
        JSR update_world
        ; more of the card at 40, 80 and 130 frames
        LDA state_t+1
        BNE sc_card
        LDA state_t
        CMP #40
        BEQ sc_more
        CMP #80
        BEQ sc_more
        CMP #130
        BNE sc_card
sc_more:
        LDA #1
        STA card_dirty
sc_card:
        LDA stage5
        CMP #4
        BEQ sc_long
        LDA #<CLEAR_TIME
        LDX #>CLEAR_TIME
        JMP sc_cmp
sc_long:
        LDA #<CLEAR_TIME_LAST
        LDX #>CLEAR_TIME_LAST
sc_cmp:
        CPX state_t+1
        BCC sc_next
        BNE sc_wait
        CMP state_t
        BCC sc_next
        BEQ sc_next
sc_wait:
        RTS
sc_next:
        INC stage_index
        JMP start_stage

game_over:
        LDA #TUNE_STOP
        STA tune_req
        LDA #0
        STA scrolling
        LDA #ST_OVER
        JMP enter_state

do_over:
        JSR update_world
        LDA state_t+1
        BNE so_next
        LDA state_t
        CMP #250
        BCS so_next
        CMP #60
        BCC so_wait
        LDA joy_new
        AND #JOY_FIRE
        BEQ so_wait
so_next:
        JMP after_game
so_wait:
        RTS

; ---------------------------------------------------------------------------
; The world: everything that happens while a stage is on
; ---------------------------------------------------------------------------
update_world:
        JSR scroll_world
        JSR update_ship
        JSR update_shots
        JSR update_beams
        JSR update_enemies
        JSR update_boss
        JSR update_bullets
        JSR update_pickups
        JSR update_effects
        JSR collide
        JSR ship_sprites
        RTS

; Half a pixel a frame; a new screen every 16 frames.
scroll_world:
        LDA scrolling
        BEQ sc_still
        LDA scroll_sub
        EOR #1
        STA scroll_sub
        BNE sc_still
        INC scroll_x
        BNE sc_lo
        INC scroll_x+1
sc_lo:
        LDA scroll_x
        AND #7
        EOR #7
        STA show_xscroll
        CMP #7
        BNE sc_par
        LDA #1
        STA flip_now
sc_par:
        JSR move_stars
sc_waves:
        JMP spawn_waves
sc_still:
        RTS

; Stars cross character and screen boundaries in screen space. Moving individual
; pixels, rather than rotating a tile, avoids its six-pixel wraparound jump.
move_stars:
        LDA scroll_x
        AND #1
        BNE mst_done
        LDA #$FF
        STA star_last_xs
        LDX #MAX_STARS-1
mst_loop:
        CPX #MAX_STARS/2
        BCS mst_move
        LDA scroll_x
        AND #3
        BNE mst_next
mst_move:
        LDA star_x,X
        BNE mst_dec
        LDA star_xh,X
        BNE mst_borrow
        LDA #>320
        STA star_xh,X
        LDA #<320
        STA star_x,X
mst_dec:
        DEC star_x,X
        JMP mst_next
mst_borrow:
        DEC star_xh,X
        DEC star_x,X
mst_next:
        DEX
        BPL mst_loop
mst_done:
        RTS
