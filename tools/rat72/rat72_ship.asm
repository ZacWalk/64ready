; ===========================================================================
; THE SHIP
; Positions: x in units of two pixels, plus 32 (so a byte covers the screen
; and a margin), y in pixels plus 32; each with a fraction byte. The ship's
; position is its top left corner, as in the web game.
; ===========================================================================
update_ship:
        LDA p_alive
        BNE us_alive
        LDA respawn_in
        BEQ us_out
        DEC respawn_in
        BNE us_out
        JMP respawn
us_out:
        RTS
us_alive:
        LDA p_flyin
        BEQ us_noflyin
        ; flying in at 1.5 pixels a frame
        LDA p_xf
        CLC
        ADC #$C0
        STA p_xf
        BCC us_fi
        INC p_x
us_fi:
        LDA p_x
        CMP #50             ; 36 pixels in
        BCS us_moved_j30
        JMP us_moved
us_moved_j30:
        LDA #0
        STA p_flyin
        BNE us_moved_j33
        JMP us_moved
us_moved_j33:
us_noflyin:
        LDA state
        CMP #ST_CLEAR
        BNE us_steer
        ; leaving: faster and faster, up to 5 pixels a frame (0.5 + t/40)
        LDA state_t
        CMP #85
        BCC us_lv
        LDA #85
us_lv:
        STA t0
        ASL
        ADC t0
        ASL
        STA t0
        LDA #0
        ROL
        STA t1
        LDA t0
        CLC
        ADC #128
        STA t0
        LDA t1
        ADC #0
        STA t1
        LDA p_xf
        CLC
        ADC t0
        STA p_xf
        LDA p_x
        ADC t1
        BCS us_lv3
        CMP #220
        BCC us_lv4
us_lv3:
        LDA #220
us_lv4:
        STA p_x
        JMP us_moved
us_steer:
        LDA state
        CMP #ST_OVER
        BNE us_moved_j76
        JMP us_moved
us_moved_j76:
        LDX p_speed
        LDA ship_spd_lo,X   ; units of two pixels a frame, 8.8
        STA t0
        LDA ship_spd_hi,X
        STA t1
        LDA ship_vspd_lo,X  ; and the same in pixels, for up and down
        STA t2
        LDA ship_vspd_hi,X
        STA t3
        LDA joy
        AND #JOY_LEFT
        BEQ us_noleft
        LDA p_xf
        SEC
        SBC t0
        STA p_xf
        LDA p_x
        SBC t1
        CMP #32
        BCS us_l
        LDA #32
        LDX #0
        STX p_xf
us_l:
        STA p_x
us_noleft:
        LDA joy
        AND #JOY_RIGHT
        BEQ us_noright
        LDA p_xf
        CLC
        ADC t0
        STA p_xf
        LDA p_x
        ADC t1
        CMP #176
        BCC us_r
        LDA #176
        LDX #0
        STX p_xf
us_r:
        STA p_x
us_noright:
        LDA joy
        AND #JOY_UP
        BEQ us_noup
        LDA p_yf
        SEC
        SBC t2
        STA p_yf
        LDA p_y
        SBC t3
        CMP #33
        BCS us_u
        LDA #33
        LDX #0
        STX p_yf
us_u:
        STA p_y
us_noup:
        LDA joy
        AND #JOY_DOWN
        BEQ us_moved
        LDA p_yf
        CLC
        ADC t2
        STA p_yf
        LDA p_y
        ADC t3
        CMP #188
        BCC us_d
        LDA #187
        LDX #0
        STX p_yf
us_d:
        STA p_y
us_moved:
        LDA p_invuln
        BEQ us_inv
        DEC p_invuln
us_inv:
        INC p_orbit
        INC p_orbit
        ; holding fire shoots and charges the beam; letting go fires the beam
        LDA joy
        AND #JOY_FIRE
        BEQ us_release
        LDA p_flyin
        BNE us_release
        LDA state
        CMP #ST_CLEAR
        BEQ us_release
        CMP #ST_OVER
        BEQ us_release
        LDA p_cool
        BNE us_cooling
        JSR volley
        LDA #6
        LDX p_weapon
        CPX #4
        BCS us_cool
        LDA #7
us_cool:
        STA p_cool
us_cooling:
        LDA p_held
        CMP #13
        BCS us_charging
        INC p_held
        BNE us_fired
us_charging:
        LDA p_charge
        CMP #70
        BCS us_fired
        INC p_charge
        BNE us_fired
us_release:
        LDA p_charge
        CMP #21             ; 0.3 of a full charge
        BCC us_nobeam
        JSR fire_beam
us_nobeam:
        LDA #0
        STA p_charge
        STA p_held
us_fired:
        LDA p_cool
        BEQ us_c
        DEC p_cool
us_c:
        LDA p_flyin
        BNE us_done
        LDA state
        CMP #ST_CLEAR
        BEQ us_done
        JMP check_terrain
us_done:
        RTS

; The ship's screen position: ship_sx (9 bits: ship_sx, ship_sxh) and
; ship_sy, in pixels.
ship_screen:
        LDA p_x
        ASL
        STA ship_sx
        LDA #0
        ROL
        STA ship_sxh
        LDA p_xf
        ASL
        LDA ship_sx
        ADC #0
        SEC
        SBC #64
        STA ship_sx
        LDA ship_sxh
        SBC #0
        STA ship_sxh
        LDA p_y
        SEC
        SBC #32
        STA ship_sy
        RTS

; Into the terrain: the ship is lost, unless a respawn still shields it, when
; it is nudged back into the open.
check_terrain:
        JSR ship_screen
        LDX #3
ct_point:
        ; the hull point's character on the shown screen (open sky, the
        ; usual, is quick to tell)
        LDA ship_sy
        CLC
        ADC hull_y,X
        CMP #168
        BCS ct_next
        STA t9
        LSR
        LSR
        LSR
        TAY
        LDA scr_lo,Y
        STA ptr
        LDA frow_hi,Y
        STA ptr+1
        LDA ship_sx
        CLC
        ADC hull_x,X
        STA t8
        LDA ship_sxh
        ADC #0
        STA t6
        LDA t8
        SEC
        SBC disp_xscroll
        STA t8
        LDA t6
        SBC #0
        BCC ct_next
        LSR
        LDA t8
        ROR
        LSR
        LSR
        CMP #40
        BCS ct_next
        TAY
        LDA (ptr),Y
        TAY
        LDA air,Y
        BNE ct_next
        ; an already-defeated boss no longer kills the ship
        CPY #C_BOSS_FIRST
        BCC ct_solid
        LDA boss_phase
        CMP #BP_DYING
        BCS ct_next
ct_solid:
        LDA t9              ; something there: solid at this row of it?
        AND #7
        STA t9
        CMP solid_lo,Y
        BCC ct_next
        LDA solid_hi,Y
        CMP t9
        BCS ct_hit
ct_next:
        DEX
        BPL ct_point
        RTS
ct_hit:
        LDA p_invuln
        BEQ ct_die
        ; nudge two pixels towards the middle of the gap
        JSR ship_column
        LDA col_ceil,X
        CLC
        ADC col_floor,X
        ROR
        SEC
        SBC #6
        CMP p_y
        BCC ct_up
        INC p_y
        INC p_y
        RTS
ct_up:
        DEC p_y
        DEC p_y
        RTS
ct_die:
        JMP kill_player

; X = the screen column under the middle of the ship
ship_column:
        LDA ship_sx
        CLC
        ADC #16
        STA t8
        LDA ship_sxh
        ADC #0
        LSR
        LDA t8
        ROR
        LSR
        LSR
        CMP #39
        BCC sc_col
        LDA #39
sc_col:
        TAX
        RTS

kill_player:
        LDA p_alive
        BEQ kp_done
        LDA p_invuln
        BNE kp_done
        LDA #0
        STA p_alive
        STA no_miss
        STA p_charge
        STA p_held
        JSR ship_screen
        LDA p_x
        CLC
        ADC #8
        TAX
        LDA p_y
        CLC
        ADC #7
        TAY
        LDA #2
        JSR explode
        LDA #SFX_DIE
        JSR sfx_play
        LDA #150
        STA respawn_in
        ; losing a ship costs a little of everything, but not all of it
        LDA p_weapon
        CMP #2
        BCC kp_w
        DEC p_weapon
kp_w:
        LDA p_speed
        BEQ kp_s
        DEC p_speed
kp_s:
        LDA p_pods
        BEQ kp_done
        DEC p_pods
kp_done:
        RTS

respawn:
        LDA lives
        BNE rs_go
        JMP game_over
rs_go:
        DEC lives
        LDA #14             ; 36 pixels left of the screen
        STA p_x
        LDA #0
        STA p_xf
        STA p_yf
        ; in the middle of the gap
        LDX #5
        LDA col_ceil,X
        CLC
        ADC col_floor,X
        ROR
        SEC
        SBC #6
        CMP #33
        BCS rs_y
        LDA #33
rs_y:
        CMP #188
        BCC rs_y2
        LDA #187
rs_y2:
        STA p_y
        LDA #1
        STA p_alive
        STA p_flyin
        LDA #150
        STA p_invuln
        JMP clear_bullets

; ---------------------------------------------------------------------------
; Shots
; ---------------------------------------------------------------------------
volley:
        ; always play on the first shot; while holding fire, alternate volleys so
        ; voice 2 stays free for the soundtrack's brass, pads and doubles
        LDA p_held
        BNE vo_held
        LDA #0
        STA shot_sfx
vo_held:
        INC shot_sfx
        LDA shot_sfx
        AND #1
        BEQ vo_nosfx
        LDA #SFX_SHOT
        JSR sfx_play
vo_nosfx:
        LDY p_weapon
        LDA volley_n-1,Y
        STA t6
        LDA volley_first-1,Y
        TAX
vo_shot:
        STX t7
        LDA volley_dx,X
        STA t0
        LDA volley_dy,X
        STA t1
        LDA volley_vx,X
        STA t2
        LDA volley_vxf,X
        STA t3
        LDA volley_vy,X
        STA t4
        LDA volley_vyf,X
        STA t5
        LDA #1
        JSR add_shot
        LDX t7
        INX
        DEC t6
        BNE vo_shot
        ; and one from each pod
        LDA p_pods
        BEQ vo_done
        JSR pod_spots
        LDX #0
vo_pod:
        CPX p_pods
        BCS vo_done
        STX t7
        LDA pod_x,X
        SEC
        SBC p_x
        STA t0              ; from the ship, in units
        LDA pod_y,X
        SEC
        SBC p_y
        STA t1
        LDA #2
        STA t2
        LDA #$80
        STA t3
        LDA #0
        STA t4
        STA t5
        LDA #2
        JSR add_shot_rel
        LDX t7
        INX
        BNE vo_pod
vo_done:
        RTS

; A shot of kind A at the ship's gun plus (t0 pixels, t1 pixels), moving
; (t2.t3 units, t4.t5 pixels) a frame.
add_shot:
        PHA
        LDA t0
        CLC
        ADC #30
        LSR                 ; pixels to units
        CLC
        ADC p_x
        STA t0
        LDA t1
        CLC
        ADC #7
        CLC
        ADC p_y
        STA t1
        PLA
        JMP as_place
; the same, with t0 and t1 already relative to p_x/p_y in units/pixels
add_shot_rel:
        PHA
        LDA t0
        CLC
        ADC p_x
        CLC
        ADC #2
        STA t0
        LDA t1
        CLC
        ADC p_y
        STA t1
        PLA
as_place:
        LDY #0              ; the lowest free place (loops go up to S_TOP)
as_find:
        LDX s_kind,Y
        BEQ as_free
        INY
        CPY #MAX_SHOTS
        BCC as_find
        ; pool full: let a down shot reclaim the furthest-right level shot
        ; so down shots are never dropped
        LDX t4
        BEQ as_drop
        BMI as_drop
        PHA
        LDA #0
        STA t8
        LDA #$FF
        STA t9
        LDY #MAX_SHOTS-1
as_evict:
        LDA s_vy,Y
        BNE as_ev_next
        LDA s_x,Y
        CMP t8
        BCC as_ev_next
        STA t8
        STY t9
as_ev_next:
        DEY
        BPL as_evict
        PLA
        LDY t9
        BPL as_free
as_drop:
        RTS
as_free:
        CPY s_top
        BCC as_in
        INY
        STY s_top
        DEY
as_in:
        STA s_kind,Y
        LDA t0
        STA s_x,Y
        LDA t1
        STA s_y,Y
        LDA #0
        STA s_xf,Y
        STA s_yf,Y
        LDA t2
        STA s_vx,Y
        LDA t3
        STA s_vxf,Y
        LDA t4
        STA s_vy,Y
        LDA t5
        STA s_vyf,Y
        RTS

update_shots:
        LDA #0
        STA t9              ; the new S_TOP: past the highest left
        LDX s_top
        JMP ush_next
ush_loop:
        LDA s_kind,X
        BEQ ush_next
        LDA s_xf,X
        CLC
        ADC s_vxf,X
        STA s_xf,X
        LDA s_x,X
        ADC s_vx,X
        STA s_x,X
        BCS ush_kill
        CMP #196            ; off the right
        BCS ush_kill
        LDA s_vy,X          ; level, the most of them: no more to do
        ORA s_vyf,X
        BEQ ush_live
        LDA s_yf,X
        CLC
        ADC s_vyf,X
        STA s_yf,X
        LDA s_y,X
        ADC s_vy,X
        STA s_y,X
        CMP #24
        BCC ush_kill
        CMP #208
        BCC ush_live        ; (into the terrain: see DRAW_SHOTS)
ush_kill:
        LDA #0
        STA s_kind,X
        BEQ ush_next
ush_live:
        LDA t9
        BNE ush_next
        INX
        STX t9
        DEX
ush_next:
        DEX
        BPL ush_loop
        LDA t9
        STA s_top
        RTS

; ---------------------------------------------------------------------------
; The beam
; ---------------------------------------------------------------------------
fire_beam:
        LDX #0
        LDA bm_on
        BEQ fb_slot
        INX
        LDA bm_on+1
        BEQ fb_slot
        RTS
fb_slot:
        LDA #1
        STA bm_on,X
        LDA p_x
        CLC
        ADC #14             ; nose: +28 pixels
        STA bm_x,X
        LDA #0
        STA bm_xf,X
        STA bm_len,X
        LDA p_y
        CLC
        ADC #7
        STA bm_y,X
        ; height 4..16 and damage 3..17 grow with the charge
        LDY p_charge
        LDA beam_h_of,Y
        STA bm_h,X
        LDA beam_dmg_of,Y
        STA bm_dmg,X
        ; no enemy has been hit by this beam yet
        LDA not_bit,X
        STA t0
        LDY #MAX_ENEMIES-1
fb_clear:
        LDA e_beam,Y
        AND t0
        STA e_beam,Y
        DEY
        BPL fb_clear
        LDA #0
        STA boss_beam,X
        LDA #SFX_BEAM
        JMP sfx_play

update_beams:
        LDX #1
ub_loop:
        LDA bm_on,X
        BEQ ub_next
        LDA bm_xf,X
        CLC
        ADC #$80            ; 7 pixels a frame
        STA bm_xf,X
        LDA bm_x,X
        ADC #3
        STA bm_x,X
        BCS ub_off
        LDA bm_len,X
        CLC
        ADC #7
        CMP #52
        BCC ub_len
        LDA #52
ub_len:
        STA bm_len,X
        ; off the right when its tail is
        LSR
        STA t0
        LDA bm_x,X
        SEC
        SBC t0
        CMP #195
        BCC ub_draw
ub_off:
        LDA #0
        STA bm_on,X
        BEQ ub_next
ub_draw:
        ; one stretched sprite, its right end at the beam's head
        LDA bm_x,X
        ASL
        STA t0
        LDA #0
        ROL
        STA t1
        LDA t0
        SEC
        SBC #64+48-24       ; 48 pixels wide, sprite x 24 at the left edge
        STA t0
        LDA t1
        SBC #0
        STA spr_xhi
        BMI ub_next
        LDA #LIGHT_BLUE
        STA spr_col
        LDA #F_XE
        STA spr_flags
        LDY bm_h,X
        LDA beam_ptr_of,Y
        STX t7
        PHA
        LDA bm_y,X
        CLC
        ADC #18-10
        TAY
        PLA
        LDX t0
        JSR add_sprite
        LDX t7
ub_next:
        DEX
        BPL ub_loop
        RTS

; ---------------------------------------------------------------------------
; The ship's sprites and its pods
; ---------------------------------------------------------------------------
pod_spots:
        LDX #0
ps_loop:
        CPX p_pods
        BCS ps_done
        LDA p_orbit
        CPX #0
        BEQ ps_a
        EOR #$80            ; the other pod, half way round
ps_a:
        STA t0
        CLC
        ADC #64             ; cos
        TAY
        LDA sin_tab,Y
        LDY #3              ; 6 pixels = 3 units
        JSR smul
        CLC
        ADC p_x
        CLC
        ADC #7              ; +14 pixels
        STA pod_x,X
        LDY t0
        LDA sin_tab,Y
        LDY #17
        JSR smul
        CLC
        ADC p_y
        CLC
        ADC #6
        STA pod_y,X
        INX
        BNE ps_loop
ps_done:
        RTS

ship_sprites:
        LDA p_alive
        BNE ssp_done_j742
        JMP ssp_done
ssp_done_j742:
        ; it blinks while a respawn shields it
        LDA p_invuln
        BEQ ssp_show
        LDA p_flyin
        BNE ssp_show
        LDA p_invuln
        AND #4
        BEQ ssp_done_j750
        JMP ssp_done
ssp_done_j750:
ssp_show:
        LDA p_pods
        BEQ ssp_body
        JSR pod_spots
        LDX #0
ssp_pod:
        CPX p_pods
        BCS ssp_body
        STX t7
        LDA #LIGHT_BLUE
        STA spr_col
        LDA #0
        STA spr_flags
        LDA pod_x,X
        LDY pod_y,X
        JSR centred_xy
        LDA frame
        AND #8
        BEQ ssp_p0
        LDA #P_POD1
        BNE ssp_p
ssp_p0:
        LDA #P_POD0
ssp_p:
        JSR add_sprite
        LDX t7
        INX
        BNE ssp_pod
ssp_body:
        JSR ship_screen
        LDA #LIGHT_GREY
        STA spr_col
        LDA #0
        STA spr_flags
        LDA ship_sx
        CLC
        ADC #24
        TAX
        LDA ship_sxh
        ADC #0
        STA spr_xhi
        LDA ship_sy
        CLC
        ADC #50-4
        TAY
        STY t6
        LDA #P_SHIP_L
        STX t5
        JSR add_sprite
        ; the nose, glowing as the beam charges
        LDA t5
        CLC
        ADC #24
        TAX
        LDA spr_xhi
        ADC #0
        STA spr_xhi
        LDY p_charge
        LDA nose_of,Y       ; the nose glows as the beam charges
        CPY #70
        BCC ssp_n
        LDA frame           ; full: it flashes
        AND #4
        BEQ ssp_n0
        LDA #P_SHIP_C4
        BNE ssp_n
ssp_n0:
        LDA #P_SHIP_C3
ssp_n:
        LDY t6
        JSR add_sprite
ssp_done:
        RTS

; A, Y = x units, y pixels+32 of a centre: X, spr_xhi, Y = the position of a
; 24x21 sprite drawn round it.
centred_xy:
        ASL
        STA t8
        LDA #0
        ROL
        STA spr_xhi
        LDA t8
        SEC
        SBC #64+12-24
        TAX
        LDA spr_xhi
        SBC #0
        STA spr_xhi
        TYA
        CLC
        ADC #18-10
        TAY
        RTS

; ---------------------------------------------------------------------------
; Power-ups
; ---------------------------------------------------------------------------
; Drops one at (X = x units, Y = y pixels+32), chosen from what the ship lacks.
drop_pickup:
        STX t0
        STY t1
        LDY #MAX_PICKUPS-1
dp_find:
        LDA k_type,Y
        BEQ dp_free
        DEY
        BPL dp_find
        RTS
dp_free:
        STY t2
        ; the wants: W twice while the weapon can grow, B, S; otherwise *
        LDX #0
        LDA p_weapon
        CMP #4
        BCS dp_w
        LDA #PK_W
        STA wants,X
        INX
        STA wants,X
        INX
dp_w:
        LDA p_pods
        CMP #2
        BCS dp_b
        LDA #PK_B
        STA wants,X
        INX
dp_b:
        LDA p_speed
        CMP #3
        BCS dp_s
        LDA #PK_S
        STA wants,X
        INX
dp_s:
        LDA #PK_STAR
        CPX #0
        BEQ dp_take
        STX t3
        JSR rnd
dp_mod:
        CMP t3
        BCC dp_pick
        SBC t3
        BCS dp_mod
dp_pick:
        TAX
        LDA wants,X
dp_take:
        LDY t2
        STA k_type,Y
        LDA t0
        STA k_x,Y
        LDA t1
        STA k_y0,Y
        LDA #0
        STA k_xf,Y
        STA k_t,Y
        RTS

update_pickups:
        LDX #MAX_PICKUPS-1
up_loop:
        LDA k_type,X
        BNE up_next_j916
        JMP up_next
up_next_j916:
        INC k_t,X
        LDA k_xf,X
        SEC
        SBC #$4D            ; 0.6 pixels a frame
        STA k_xf,X
        LDA k_x,X
        SBC #0
        STA k_x,X
        CMP #26
        BCC up_kill
        ; bobbing 4 pixels
        LDA k_t,X
        ASL
        ADC k_t,X           ; t * 3.26 ~ t * 3
        TAY
        LDA sin_tab,Y
        LDY #4
        JSR smul            ; 4 pixels up and down
        CLC
        ADC k_y0,X
        STA k_y,X
        ; collected?
        LDA p_alive
        BEQ up_draw
        LDA p_x
        CLC
        ADC #8              ; the ship's middle, +16 pixels
        SEC
        SBC k_x,X
        BCS up_dx
        EOR #$FF
        ADC #1
up_dx:
        CMP #8
        BCS up_draw
        LDA p_y
        CLC
        ADC #7
        SEC
        SBC k_y,X
        BCS up_dy
        EOR #$FF
        ADC #1
up_dy:
        CMP #10
        BCS up_draw
        STX t7
        JSR collect
        LDX t7
up_kill:
        LDA #0
        STA k_type,X
        BEQ up_next
up_draw:
        LDA k_t,X
        AND #31
        CMP #26
        BCS up_next         ; it blinks
        STX t7
        LDY k_type,X
        LDA pickup_col-1,Y
        STA spr_col
        LDA #F_HIRES
        STA spr_flags
        LDA pickup_ptr-1,Y
        PHA
        LDA k_x,X
        LDY k_y,X
        JSR centred_xy
        PLA
        JSR add_sprite
        LDX t7
up_next:
        DEX
        BMI up_loop_j991
        JMP up_loop
up_loop_j991:
        RTS

; The ship picks up power-up X.
collect:
        LDA #SFX_POWER
        JSR sfx_play
        LDA k_x,X
        STA t0
        LDA k_y,X
        STA t1
        LDY k_type,X
        CPY #PK_STAR
        BEQ cl_points
        LDA p_speed-1,Y     ; p_speed, p_weapon, p_pods follow S, W, B
        CMP pickup_max-1,Y
        BCS cl_points
        CLC
        ADC #1
        STA p_speed-1,Y
        LDA pickup_text_lo-1,Y
        LDX pickup_text_hi-1,Y
        JMP popup_text
cl_points:
        LDA #0
        LDX #$05            ; 500, or 1000 for a star
        CPY #PK_STAR
        BNE cl_500
        LDX #$10
cl_500:
        LDY #0
        JMP add_score_pop

; ---------------------------------------------------------------------------
; The score, in BCD: score+0 tens and units ... score+3 millions
; ---------------------------------------------------------------------------
; Adds (Y X A) BCD to the score, and shows it as a popup at (t0 units, t1).
add_score_pop:
        STA t2
        STX t3
        STY t4
        JSR add_score
        JMP popup_score
; Adds BCD (Y X A): A tens/units, X thousands/hundreds, Y 100k/10k.
add_score:
        STA t2
        STX t3
        STY t4
        SED
        CLC
        LDA score
        ADC t2
        STA score
        LDA score+1
        ADC t3
        STA score+1
        LDA score+2
        ADC t4
        STA score+2
        LDA score+3
        ADC #0
        STA score+3
        CLD
        LDA #1
        STA hud_dirty
        ; an extra ship at 20000, then 60000, then every 60000
        LDA score+3
        CMP next_life+2
        BCC asc_done
        BNE asc_life
        LDA score+2
        CMP next_life+1
        BCC asc_done
        BNE asc_life
        LDA score+1
        CMP next_life
        BCC asc_done
asc_life:
        INC lives
        LDY #$06            ; +40000 once (20000->60000), then +60000
        LDA next_life+2
        BNE asc_40
        LDA next_life+1
        CMP #$06
        BCS asc_40
        LDY #$04
asc_40:
        STY t5
        SED
        CLC
        LDA next_life+1
        ADC t5
        STA next_life+1
        LDA next_life+2
        ADC #0
        STA next_life+2
        CLD
        LDA #SFX_ONEUP
        JSR sfx_play
        ; keep t0-t3 intact so add_score_pop can still show its score popup
        LDA t0
        PHA
        LDA t1
        PHA
        LDA t2
        PHA
        LDA t3
        PHA
        LDA p_x
        CLC
        ADC #8
        STA t0
        LDA p_y
        STA t1
        LDA #<txt_1up
        LDX #>txt_1up
        JSR popup_text
        PLA
        STA t3
        PLA
        STA t2
        PLA
        STA t1
        PLA
        STA t0
asc_done:
        RTS

; ---------------------------------------------------------------------------
; The HUD, rows 21-24 of screen A (row 21 kept blank black, no blue divider)
; ---------------------------------------------------------------------------
draw_hud:
        LDX #39
dh_clear:
        LDA #C_SKY
        STA SCREEN_A+21*40,X
        STA SCREEN_B+21*40,X
        STA SCREEN_A+22*40,X
        STA SCREEN_A+23*40,X
        STA SCREEN_A+24*40,X
        STA SCREEN_B+22*40,X
        STA SCREEN_B+23*40,X
        STA SCREEN_B+24*40,X
        LDA #BLACK
        STA COLORS+21*40,X
        LDA #WHITE
        STA COLORS+22*40,X
        STA COLORS+23*40,X
        STA COLORS+24*40,X
        DEX
        BPL dh_clear
        LDA #<hud_text
        LDX #>hud_text
        JSR print_list_a
        ; the stage's name, on the right
        LDX stage5
        LDA stage_name_lo,X
        STA src
        LDA stage_name_hi,X
        STA src+1
        JSR strlen
        STA t0
        LDA #39
        SEC
        SBC t0
        TAY
        LDX #0
dh_name:
        STY t1
        LDY #0
        LDA (src),Y
        BEQ dh_named
        AND #$3F
        LDY t1
        STA SCREEN_A+23*40,Y
        LDA #GREY
        STA COLORS+23*40,Y
        INC src
        BNE dh_n
        INC src+1
dh_n:
        INY
        BNE dh_name
dh_named:
        LDA #1
        STA hud_dirty
        LDA #$FF
        STA hud_charge
        RTS

update_hud:
        LDA hud_dirty
        BEQ uh_gauge
        LDA #0
        STA hud_dirty
        ; score
        LDX #5
        LDY #3
        JSR print_score
        ; the high score: the best of this and the table's top
        LDA score+3
        CMP hi_score+3
        BCC uh_hi
        BNE uh_ours
        LDA score+2
        CMP hi_score+2
        BCC uh_hi
        BNE uh_ours
        LDA score+1
        CMP hi_score+1
        BCC uh_hi
        BNE uh_ours
        LDA score
        CMP hi_score
        BCC uh_hi
uh_ours:
        LDX #3
uh_copy:
        LDA score,X
        STA hi_score,X
        DEX
        BPL uh_copy
uh_hi:
        LDX #28
        LDY #3+4
        JSR print_score
        ; ships in reserve
        LDX #0
uh_lives:
        LDA #C_SKY
        CPX lives
        BCS uh_l
        LDA #C_LIFE
uh_l:
        STA SCREEN_A+22*40+13,X
        LDA #LIGHT_GREY
        STA COLORS+22*40+13,X
        INX
        CPX #4
        BNE uh_lives
        ; the stage
        LDA stage5
        CLC
        ADC #'1'
        STA SCREEN_A+22*40+38
uh_gauge:
        LDA p_charge
        CMP #70
        BCC uh_part
        LDA frame           ; full: it flashes, so redrawn as the flash changes
        AND #8
        ORA #$80
        CMP hud_charge
        BEQ uh_done
        STA hud_charge
        AND #8
        BEQ uh_fb
        LDA #WHITE
        BNE uh_fall
uh_fb:
        LDA #LIGHT_BLUE
uh_fall:
        LDX #15
uh_fcell:
        STA COLORS+23*40+6,X
        DEX
        BPL uh_fcell
        RTS
uh_part:
        TAY                 ; redrawn as the lit part changes
        LDA gauge_lit,Y
        CMP hud_charge
        BEQ uh_done
        STA hud_charge
        STA t0
        LDX #0
uh_cell:
        LDA #BLUE
        CPX t0
        BCS uh_set
        LDA gauge_col,X
uh_set:
        STA COLORS+23*40+6,X
        INX
        CPX #16
        BNE uh_cell
uh_done:
        RTS

; Seven digits of the BCD number at score+Y-3..score+Y (Y = 3 the score,
; 7 the high score) at column X of row 22.
print_score:
        STX t0
        LDA score,Y         ; the top byte: only its low digit shows
        AND #$0F
        ORA #'0'
        STA SCREEN_A+22*40,X
        INX
        DEY
        LDA #3
        STA t1
psc_byte:
        LDA score,Y
        LSR
        LSR
        LSR
        LSR
        ORA #'0'
        STA SCREEN_A+22*40,X
        INX
        LDA score,Y
        AND #$0F
        ORA #'0'
        STA SCREEN_A+22*40,X
        INX
        DEY
        DEC t1
        BNE psc_byte
        RTS