; ===========================================================================
; THE ENEMIES
; Each enemy has a kind, a position (x in units of two pixels, y in pixels,
; both plus 32, with fractions), and what its kind needs: a speed, a timer,
; a wave's centre line and phase, a group. Things that stand on the terrain
; (robots, turrets) keep a world x in pixels instead and move with it.
; ===========================================================================

; ---------------------------------------------------------------------------
; Waves: the stage's list of when, what, where and how many
; ---------------------------------------------------------------------------
first_wave:
        LDY #0
        LDA (wave_ptr),Y
        STA wave_at
        INY
        LDA (wave_ptr),Y
        STA wave_at+1
        RTS

spawn_waves:
        LDA wave_at+1
        CMP #$FF
        BEQ sw_none
        CMP scroll_x+1
        BCC sw_now
        BNE sw_none
        LDA scroll_x
        CMP wave_at
        BCC sw_none
sw_now:
        LDY #2
        LDA (wave_ptr),Y
        STA w_kind
        INY
        LDA (wave_ptr),Y
        CLC
        ADC #32
        STA w_y
        INY
        LDA (wave_ptr),Y
        STA w_count
        INY
        LDA (wave_ptr),Y
        STA w_aux
        LDA wave_ptr
        CLC
        ADC #6
        STA wave_ptr
        BCC sw_p
        INC wave_ptr+1
sw_p:
        JSR first_wave
        JSR spawn_wave
        JMP spawn_waves
sw_none:
        RTS

spawn_wave:
        LDX w_kind
        LDA wave_lo,X
        STA t0
        LDA wave_hi,X
        STA t1
        JMP (t0)

wave_lo:
        BYTE <wv_swarm,<wv_darters,<wv_spores,<wv_snake,<wv_robots
        BYTE <wv_turrets,<wv_cruiser,<wv_carrier,<wv_rear
wave_hi:
        BYTE >wv_swarm,>wv_darters,>wv_spores,>wv_snake,>wv_robots
        BYTE >wv_turrets,>wv_cruiser,>wv_carrier,>wv_rear

; X = a free enemy slot for kind A, set up with its toughness; carry set if
; there was none.
new_enemy:
        STA t9
        LDX #0              ; the lowest free place (loops go up to E_TOP)
ne_find:
        LDA e_kind,X
        BEQ ne_free
        INX
        CPX #MAX_ENEMIES
        BCC ne_find
        SEC
        RTS
ne_free:
        CPX e_top
        BCC ne_in
        INX
        STX e_top
        DEX
ne_in:
        LDA t9
        STA e_kind,X
        TAY
        LDA kind_hp-1,Y
        CMP #2
        BCC ne_hp
        ; tougher as the stages go by: big ones eight times as much
        LDA kind_big-1,Y
        BEQ ne_small
        LDA toughness
        ASL
        ASL
        ASL
        CLC
        ADC kind_hp-1,Y
        BNE ne_hp
ne_small:
        LDA kind_hp-1,Y
        CLC
        ADC toughness
ne_hp:
        STA e_hp,X
        LDA #0
        STA e_xf,X
        STA e_yf,X
        STA e_vx,X
        STA e_vxf,X
        STA e_vy,X
        STA e_vyf,X
        STA e_t,X
        STA e_st,X
        STA e_tm,X
        STA e_flash,X
        STA e_beam,X
        STA e_ang,X
        STA e_angf,X
        STA e_dying,X
        STA e_aux,X
        STA e_wxh,X
        LDA #$FF
        STA e_grp,X
        CLC
        RTS

wv_swarm:
        ; a group, for the bonus
        LDX #MAX_GROUPS-1
wsw_grp:
        LDA grp_size,X
        BEQ wsw_g
        DEX
        BPL wsw_grp
        LDX #0
wsw_g:
        LDA w_count
        STA grp_size,X
        LDA #0
        STA grp_killed,X
        STX t5
        JSR rnd
        AND #15
        ADC #14
        STA t6              ; amplitude 14-30
        LDA #0
        STA t7
wsw_one:
        LDA #K_DRIFTER
        JSR new_enemy
        BCS wsw_done
        LDA t7
        ASL
        ASL
        ASL
        ADC #192+7          ; 14 pixels off the right, then 16 apart
        STA e_x,X
        LDA w_y
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -1.15 pixels a frame
        STA e_vx,X
        LDA #$6D
        STA e_vxf,X
        LDA t6
        STA e_amp,X
        LDA t7
        ASL
        ASL
        ASL
        ASL
        ASL
        SEC
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7
        SBC t7              ; i * 22: a phase of 0.55 each
        STA e_ang,X
        LDA t5
        STA e_grp,X
        INC t7
        LDA t7
        CMP w_count
        BNE wsw_one
wsw_done:
        RTS

wv_darters:
        LDA #0
        STA t7
        ; centred on the wave's line, 20 pixels apart
        LDA w_count
        SEC
        SBC #1
        STA t0
        ASL
        ASL
        ADC t0
        ASL                 ; (n-1)*10
        STA t6
        LDA w_y
        SEC
        SBC t6
        STA t6              ; the first one's y
wdt_one:
        LDA #K_DARTER
        JSR new_enemy
        BCS wdt_done
        LDA t7
        ASL
        ASL
        ADC t7
        ASL
        ADC t7              ; i * 11 units = 22 pixels
        ADC #192+8
        STA e_x,X
        LDA t6
        JSR clamp_y12
        STA e_y,X
        LDA #$FC            ; -3.4 pixels a frame = -1.7 units
        STA e_vx,X
        LDA #$4D
        STA e_vxf,X
        ; it brakes somewhere between 170 and 250 pixels across
        JSR rnd
        AND #31
        CLC
        ADC #85+32
        ADC #8
        STA e_aux,X         ; where it stops, in units
        LDA t6
        CLC
        ADC #20
        STA t6
        INC t7
        LDA t7
        CMP w_count
        BNE wdt_one
wdt_done:
        RTS

; A = y; back between 12 and 156 pixels (44..188)
clamp_y12:
        CMP #44
        BCS cy_lo
        LDA #44
cy_lo:
        CMP #188
        BCC cy_hi
        LDA #188
cy_hi:
        RTS

wv_spores:
        LDA #0
        STA t7
wsp_one:
        LDA #K_SPORE
        JSR new_enemy
        BCS wsp_done
        LDA t7
        ASL
        ASL
        STA t0
        ASL
        ADC t0
        ADC t7              ; i * 13 units = 26 pixels (34 on the web)
        ADC #192+6
        STA e_x,X
        JSR rnd
        AND #63
        SEC
        SBC #24
        CLC
        ADC w_y
        CMP #46
        BCS wsp_y
        LDA #46
wsp_y:
        CMP #186
        BCC wsp_y2
        LDA #186
wsp_y2:
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -0.55 pixels a frame
        STA e_vx,X
        LDA #$B9
        STA e_vxf,X
        JSR rnd
        STA e_ang,X
        INC t7
        LDA t7
        CMP w_count
        BCC wsp_one
        BEQ wsp_one         ; one more than the count
wsp_done:
        RTS

wv_snake:
        LDA snake_on
        BEQ wsn_go
        JMP wv_darters      ; one snake at a time
wsn_go:
        LDA #K_HEAD
        JSR new_enemy
        BCC wsn_done_j317
        JMP wsn_done
wsn_done_j317:
        STX snake_head
        LDA #1
        STA snake_on
        LDA #192+7
        STA e_x,X
        LDA w_y
        STA e_y,X
        STA e_y0,X
        LDA #$FF            ; -0.95 pixels a frame
        STA e_vx,X
        LDA #$0D
        STA e_vxf,X
        LDA #70
        STA e_tm,X
        ; the trail, as if it had been swimming in from off the screen
        LDY #0
        STY trail_pos
        LDA #192+7
        STA t0
        LDA #0
        STA t1
wsn_trail:
        TYA                 ; k frames ago is at -k
        EOR #$FF
        CLC
        ADC #1
        AND #127
        TAX
        LDA t0
        STA trail_x,X
        LDA w_y
        STA trail_y,X
        LDA t1
        CLC
        ADC #$7A            ; 0.95 pixels apart = 0.475 units
        STA t1
        BCC wsn_t
        INC t0
wsn_t:
        INY
        BPL wsn_trail
        LDA #0
        STA trail_pos
        ; its body: 8 links, and more on later stages
        LDA stage_index
        CMP #4
        BCC wsn_n
        LDA #4
wsn_n:
        CLC
        ADC #8
        STA t6
        LDA #1
        STA t7
wsn_link:
        LDA #K_SEGMENT
        JSR new_enemy
        BCS wsn_done
        LDA t7
        STA e_aux,X         ; which link
        ASL
        ASL
        ADC #192+7
        STA e_x,X
        LDA w_y
        STA e_y,X
        INC t7
        DEC t6
        BNE wsn_link
wsn_done:
        RTS

; Robots, at the places the stage keeps for them.
wv_robots:
        LDA #0
        STA t7
wrb_one:
        LDA t7
        CMP w_count
        BCS wrb_done
        JSR spot_t7         ; t0/t1 = world x, t2 = floor height
        LDA #K_ROBOT
        JSR new_enemy
        BCS wrb_done
        LDA t0
        STA e_wx,X
        LDA t1
        STA e_wxh,X
        LDA #168+32
        SEC
        SBC t2
        STA e_y0,X          ; the floor under its feet
        LDA #$FF
        STA e_aux,X         ; facing left
        JSR rnd
        AND #31
        ADC #40
        STA e_tm,X          ; its first reload
        JSR ground_x
        INC t7
        BNE wrb_one
wrb_done:
        RTS

wv_turrets:
        LDA #0
        STA t7
wtr_one:
        LDA t7
        CMP w_count
        BCS wtr_done
        JSR spot_t7
        LDA #K_TURRET
        JSR new_enemy
        BCS wtr_done
        LDA t0
        STA e_wx,X
        LDA t1
        STA e_wxh,X
        LDA t2
        CLC
        ADC #32+5           ; hanging just under the ceiling
        STA e_y,X
        LDA #105-8          ; aiming down and back (pi/2 + 0.8)
        STA e_aux,X
        JSR rnd
        AND #63
        ADC #40
        STA e_tm,X
        JSR ground_x
        INC t7
        BNE wtr_one
wtr_done:
        RTS

; t0/t1 = world x, t2 = height of spot w_aux + t7
spot_t7:
        LDA w_aux
        CLC
        ADC t7
        STA t0
        ASL
        ADC t0
        TAY
        LDA (spots_ptr),Y
        STA t0
        INY
        LDA (spots_ptr),Y
        STA t1
        INY
        LDA (spots_ptr),Y
        STA t2
        RTS

wv_cruiser:
        LDA #K_CRUISER
        JSR new_enemy
        BCS wcr_done
        LDA #192+17
        STA e_x,X
        LDA w_y
        CMP #26+32
        BCS wcr_y
        LDA #26+32
wcr_y:
        CMP #168-26+32
        BCC wcr_y2
        LDA #168-26+32
wcr_y2:
        STA e_y,X
        LDA #$FF            ; -0.7 pixels a frame
        STA e_vx,X
        LDA #$A6
        STA e_vxf,X
        LDA #60
        STA e_tm,X
        LDA e_hp,X
        LSR
        STA e_amp,X         ; it smokes below half
wcr_done:
        RTS

wv_carrier:
        LDA #K_CARRIER
        JSR new_enemy
        BCS wca_done
        LDA #192+8
        STA e_x,X
        LDA w_y
        STA e_y,X
        STA e_y0,X
        LDA #$FF
        STA e_vx,X
        LDA #$A6
        STA e_vxf,X
wca_done:
        RTS

wv_rear:
        ; the warning at the left edge
        LDA w_y
        STA warn_y
        LDA #80
        STA warn_t
        LDA #0
        STA t7
wre_one:
        LDA #K_REAR
        JSR new_enemy
        BCS wre_done
        LDA t7
        ASL
        ASL
        ASL                 ; i * 8 units = 16 pixels apart
        STA t0
        LDA #32-10
        SEC
        SBC t0
        STA e_x,X
        LDA t7
        ASL
        ASL
        ASL
        ADC t7
        ASL                 ; i * 18
        CLC
        ADC w_y
        SEC
        SBC #18
        JSR clamp_y12
        STA e_y,X
        LDA #1              ; 2.4 pixels a frame = 1.2 units
        STA e_vx,X
        LDA #$33
        STA e_vxf,X
        LDA #70
        STA e_tm,X          ; waits for the warning
        INC t7
        LDA t7
        CMP #3
        BNE wre_one
wre_done:
        RTS

; ---------------------------------------------------------------------------
; Each frame
; ---------------------------------------------------------------------------
update_enemies:
        LDA warn_t
        BEQ ue_go
        DEC warn_t
ue_go:
        LDA snake_on
        BEQ ue_loop0
        ; the snake's head leaves a trail
        LDX snake_head
        LDA e_kind,X
        CMP #K_HEAD
        BNE ue_nosnake
        INC trail_pos
        LDA trail_pos
        AND #127
        STA trail_pos
        TAY
        LDA e_x,X
        STA trail_x,Y
        LDA e_y,X
        STA trail_y,Y
        JMP ue_loop0
ue_nosnake:
        LDA #0
        STA snake_on
ue_loop0:
        LDX e_top
        JMP ue_next
ue_loop:
        LDA e_kind,X
        BEQ ue_one_j596
        JMP ue_one
ue_one_j596:
ue_next:
        DEX
        BPL ue_loop
        ; the ones there now, for the collisions: where, and how near counts;
        ; and the box the ones shots can hit are in
        LDA #255
        STA box_x
        STA box_y0
        LDA #0
        STA box_x1
        STA box_y1
        LDY #0
        STY t4              ; the new E_TOP: past the highest there
        LDX e_top
        JMP ue_ln
ue_list:
        LDA e_kind,X
        BNE ue_ln_j611
        JMP ue_ln
ue_ln_j611:
        STX t1
        STA t0
        LDA t4
        BNE ue_lt
        INX
        STX t4
        DEX
ue_lt:
        TXA
        STA act_list,Y
        LDA e_x,X
        STA act_x,Y
        LDA e_y,X
        STA act_y,Y
        LDA e_dying,X
        STA t2
        LDA e_tm,X
        STA t3
        LDX t0
        LDA kind_hw3-1,X
        STA act_hw,Y
        LDA kind_hh2-1,X
        STA act_hh,Y
        STA act_rh,Y
        CPX #K_REAR
        BNE ue_lseen
        LDA t3              ; a rear one, still to come: not there at all
        BEQ ue_lseen
        LDA #0
        STA act_rh,Y
        STA act_hh,Y
ue_lseen:
        LDA t2              ; dying: shots go through, but it can still ram
        BEQ ue_lbox
        LDA #0
        STA act_hh,Y
ue_lbox:
        LDA act_hh,Y
        BEQ ue_lok
        LDA act_x,Y
        SEC
        SBC act_hw,Y
        BCS ue_bx
        LDA #0
ue_bx:
        CMP box_x
        BCS ue_bx1
        STA box_x
ue_bx1:
        LDA act_x,Y
        CLC
        ADC act_hw,Y
        BCC ue_bx2
        LDA #255
ue_bx2:
        CMP box_x1
        BCC ue_by0
        STA box_x1
ue_by0:
        LDA act_y,Y
        SEC
        SBC act_hh,Y
        BCS ue_by1
        LDA #0
ue_by1:
        CMP box_y0
        BCS ue_by2
        STA box_y0
ue_by2:
        LDA act_y,Y
        CLC
        ADC act_hh,Y
        BCC ue_by3
        LDA #255
ue_by3:
        CMP box_y1
        BCC ue_lok
        STA box_y1
ue_lok:
        LDX t1
        INY
ue_ln:
        DEX
        BMI ue_list_j679
        JMP ue_list
ue_list_j679:
        STY act_n
        LDA t4
        STA e_top
        RTS
ue_one:
        STX ex
        INC e_t,X
        LDA e_flash,X
        BEQ ue_f
        DEC e_flash,X
ue_f:
        LDA e_dying,X
        BEQ ue_move
        DEC e_dying,X
        BNE ue_move
        JSR kill_enemy
        LDX ex
        JMP ue_next
ue_move:
        LDY e_kind,X
        LDA move_lo-1,Y
        STA t0
        LDA move_hi-1,Y
        STA t1
        JSR ue_call
        LDX ex
        LDA e_kind,X
        BNE ue_next_j667
        JMP ue_next
ue_next_j667:
        ; gone off the screen?
        LDA e_x,X
        CMP #2
        BCC ue_gone
        CMP #252
        BCS ue_gone
        LDA e_y,X
        CMP #8
        BCC ue_gone
        CMP #224
        BCS ue_gone
        JSR enemy_sprite
        LDX ex
        JMP ue_next
ue_gone:
        LDA #0
        STA e_kind,X
        JMP ue_next
ue_call:
        JMP (t0)

move_lo:
        BYTE <mv_sine,<mv_darter,<mv_drift,<mv_snake,<mv_follow
        BYTE <mv_turret,<mv_robot,<mv_cruiser,<mv_drift,<mv_rear
move_hi:
        BYTE >mv_sine,>mv_darter,>mv_drift,>mv_snake,>mv_follow
        BYTE >mv_turret,>mv_robot,>mv_cruiser,>mv_drift,>mv_rear

; x += vx (8.8, units)
move_x:
        LDA e_xf,X
        CLC
        ADC e_vxf,X
        STA e_xf,X
        LDA e_x,X
        ADC e_vx,X
        STA e_x,X
        RTS
move_y:
        LDA e_yf,X
        CLC
        ADC e_vyf,X
        STA e_yf,X
        LDA e_y,X
        ADC e_vy,X
        STA e_y,X
        RTS

; Formation flyers: a sine wave, taking the odd potshot.
mv_sine:
        JSR move_x
        LDA e_angf,X
        CLC
        ADC #$D5            ; 0.045 radians a frame
        STA e_angf,X
        LDA e_ang,X
        ADC #1
        STA e_ang,X
        TAY
        LDA sin_tab,Y
        LDY e_amp,X
        JSR smul
        CLC
        ADC e_y0,X
        STA e_y,X
        JSR rnd
        BNE ms_done
        JSR rnd
        CMP fire_chance
        BCS ms_done
        LDA #0
        STA aim_off
        LDA #8
        JMP aim             ; at 1x speed (8 eighths)
ms_done:
        RTS

; Darts in fast, brakes, takes aim, fires, then peels away.
mv_darter:
        LDA e_st,X
        BEQ md_in
        CMP #1
        BNE md_wait_j705
        JMP md_wait
md_wait_j705:
        ; away: faster and faster
        LDA e_vxf,X
        SEC
        SBC #9              ; -0.07 pixels a frame each frame
        STA e_vxf,X
        LDA e_vx,X
        SBC #0
        STA e_vx,X
        CMP #$FE            ; no faster than -3.2 pixels a frame (-1.6 units = $FE.$66)
        BCC md_cap          ; $FD or lower: clamp both bytes
        BNE md_go           ; $FF: still below cap
        LDA e_vxf,X
        CMP #$66
        BCS md_go
md_cap:
        LDA #$FE
        STA e_vx,X
        LDA #$66
        STA e_vxf,X
md_go:
        JSR move_x
        JMP move_y
md_in:
        JSR move_x
        LDA e_aux,X
        CLC
        ADC #20             ; 40 pixels before its stop
        CMP e_x,X
        BCC md_fast
        ; brake: vx = min(-0.3 pixels, vx * 0.94)
        LDA e_vx,X
        STA t0
        LDA e_vxf,X
        STA t1
        LDY #4
md_sh:
        LDA t0
        CMP #$80
        ROR t0
        ROR t1
        DEY
        BNE md_sh
        LDA e_vxf,X
        SEC
        SBC t1
        STA e_vxf,X
        LDA e_vx,X
        SBC t0
        STA e_vx,X
        CMP #$FF
        BNE md_fast
        LDA e_vxf,X
        CMP #$D9            ; -0.15 units
        BCC md_fast
        LDA #$D9
        STA e_vxf,X
md_fast:
        LDA e_x,X
        CMP e_aux,X
        BCS md_done
        LDA #1
        STA e_st,X
        LDA #50
        STA e_tm,X
md_done:
        RTS
md_wait:
        LDA e_xf,X          ; drifting back at 0.3 pixels a frame
        SEC
        SBC #$26
        STA e_xf,X
        BCS md_w
        DEC e_x,X
md_w:
        DEC e_tm,X
        LDA e_tm,X
        CMP #25
        BNE md_w2
        LDA #0
        STA aim_off
        LDA #9              ; 1.15 x speed
        JSR aim
        LDX ex
md_w2:
        LDA e_tm,X
        BNE md_done
        LDA #2
        STA e_st,X
        LDA #$FF            ; -0.5 pixels a frame
        STA e_vx,X
        LDA #$80
        STA e_vxf,X
        LDA e_y,X
        CMP #84+32
        LDA #1              ; 1.1 pixels a frame, towards the middle and on
        LDY #$1A
        BCC md_down
        LDA #$FE
        LDY #$E6
md_down:
        STA e_vy,X
        TYA
        STA e_vyf,X
        RTS

; Spores and carriers: a slow bob across the screen.
mv_drift:
        JSR move_x
        LDA e_angf,X
        CLC
        ADC #$0A            ; 0.05 radians a frame
        STA e_angf,X
        LDA e_ang,X
        ADC #2
        STA e_ang,X
        TAY
        LDA sin_tab,Y
        LDY #6
        JSR smul
        CLC
        ADC e_y0,X
        STA e_y,X
        RTS

; A snake's head weaves; its body follows the trail.
mv_snake:
        JSR move_x
        LDA e_angf,X
        CLC
        ADC #$6E            ; 0.035 radians a frame
        STA e_angf,X
        LDA e_ang,X
        ADC #1
        STA e_ang,X
        TAY
        LDA sin_tab,Y
        LDY #28
        JSR smul
        CLC
        ADC e_y0,X
        STA e_y,X
        DEC e_tm,X
        BNE mn_done
        LDY fire_rate
        LDA reload120,Y     ; 120 frames over the fire rate
        STA e_tm,X
        LDA #0
        STA aim_off
        LDA #8
        JMP aim
mn_done:
        RTS

mv_follow:
        LDA snake_on
        BEQ mf_swim
        LDA e_aux,X
        BMI mf_swim         ; left over from an earlier snake
        ASL
        ASL
        ASL                 ; 8 frames a link behind
        STA t0
        LDA trail_pos
        SEC
        SBC t0
        AND #127
        TAY
        LDA trail_x,Y
        STA e_x,X
        LDA trail_y,Y
        STA e_y,X
        RTS
mf_swim:
        LDA #$80            ; the head has gone: never join another snake,
        STA e_aux,X
        LDA #$FF            ; but swim on after it
        STA e_vx,X
        LDA #$0D
        STA e_vxf,X
        JMP move_x

; Things on the terrain: their screen x from their world x. Far off to the
; right they wait at the edge of the range; off to the left they are gone.
ground_x:
        ; x units = (wx - scroll_x + 7 + 64) / 2
        LDA e_wx,X
        SEC
        SBC scroll_x
        STA t8
        LDA e_wxh,X
        SBC scroll_x+1
        STA t9
        LDA t8
        CLC
        ADC #71
        STA t8
        LDA t9
        ADC #0
        BMI gx_off
        CMP #2
        BCS gx_far
        LSR
        LDA t8
        ROR
        CMP #251
        BCS gx_far
        STA e_x,X
        LDA #0
        ROR
        STA e_xf,X
        RTS
gx_far:
        LDA #251
        STA e_x,X
        RTS
gx_off:
        LDA #0              ; gone off the left
        STA e_x,X
        RTS

; Hangs from the ceiling, turns towards the ship a little at a time, fires.
mv_turret:
        JSR ground_x
        LDX ex
        JSR angle_to_ship
        ; turn 2 units a frame towards it, between 6 and 122
        SEC
        SBC e_aux,X
        BMI mt_left
        CMP #2
        BCC mt_aim
        LDA e_aux,X
        CLC
        ADC #2
        BNE mt_set
mt_left:
        CMP #$FE
        BCS mt_aim
        LDA e_aux,X
        SEC
        SBC #2
mt_set:
        CMP #6
        BCS mt_s1
        LDA #6
mt_s1:
        CMP #123
        BCC mt_s2
        LDA #122
mt_s2:
        STA e_aux,X
mt_aim:
        DEC e_tm,X
        BNE mt_done
        JSR rnd
        AND #31
        ADC #90
        LDY fire_rate
        JSR scale_reload
        STA e_tm,X
        LDA e_x,X
        CMP #36
        BCC mt_done
        CMP #188
        BCS mt_done
        ; from the end of its barrel
        LDA e_aux,X
        STA b_ang
        LDA #8
        STA b_mul
        LDA #0
        STA b_kind
        JSR shoot_from_e
        LDA #SFX_ENEMY
        JMP sfx_play
mt_done:
        RTS

; Marches along the floor towards the ship, turns at walls and drops, and
; halts to fire.
mv_robot:
        LDA e_st,X          ; firing
        BEQ mr_walk
        DEC e_st,X
        LDA e_st,X
        CMP #20
        BEQ mr_place_j978
        JMP mr_place
mr_place_j978:
        ; the shot: plasma, at the ship
        LDA #SFX_ZAP
        JSR sfx_play
        LDX ex
        LDA #0
        STA aim_off
        LDA #BK_PLASMA
        STA b_kind
        LDA #9
        JSR aim_kind
        LDX ex
        JMP mr_place
mr_walk:
        LDA e_tm,X
        BEQ mr_reloaded
        DEC e_tm,X
mr_reloaded:
        ; face the ship while it is on screen
        LDA p_alive
        BEQ mr_step
        LDA e_x,X
        CMP #38
        BCC mr_step
        CMP #186
        BCS mr_step
        LDA p_x
        CLC
        ADC #8
        SEC
        SBC e_x,X
        BEQ mr_step
        LDY #1
        BCS mr_face
        LDY #$FF
mr_face:
        TYA
        CMP e_aux,X
        BEQ mr_fire
        LDA e_angf,X        ; (a turn waits 40 frames)
        BNE mr_fire
        TYA
        STA e_aux,X
        LDA #40
        STA e_angf,X
mr_fire:
        ; in sight in front of it: stop and fire
        LDA e_tm,X
        BNE mr_step
        LDA p_x
        CLC
        ADC #8
        CMP e_x,X
        BEQ mr_step
        BCC mr_fleft
        LDA e_aux,X
        BMI mr_step         ; behind it
        BPL mr_fok
mr_fleft:
        LDA e_aux,X
        BPL mr_step         ; behind it
mr_fok:
        LDA p_y
        CMP e_y,X
        BCS mr_step         ; below its chest
        LDA #40
        STA e_st,X
        JSR rnd
        AND #63
        ADC #150
        LDY fire_rate
        JSR scale_reload
        STA e_tm,X
        JMP mr_place
mr_step:
        ; stay at guard post until scrolled onto screen so off-screen robots
        ; never wander blindly onto a retro computer before col_floor exists!
        LDA e_x,X
        CMP #188
        BCS mr_place
        LDA e_angf,X
        BEQ mr_go
        DEC e_angf,X
mr_go:
        ; walk 0.3 pixels a frame, unless the way is blocked
        JSR robot_blocked
        BCC mr_walking
        LDA e_angf,X
        BNE mr_place
        LDA e_aux,X
        EOR #$FE            ; turn round
        STA e_aux,X
        LDA #40
        STA e_angf,X
        BNE mr_place
mr_walking:
        LDA e_aux,X
        BMI mr_left
        LDA e_vxf,X         ; (walked: in e_vxf, 256ths of a pixel)
        CLC
        ADC #77
        STA e_vxf,X
        LDA e_wx,X
        ADC #0
        STA e_wx,X
        BCC mr_wr
        INC e_wxh,X
mr_wr:
        JMP mr_place
mr_left:
        LDA e_vxf,X
        SEC
        SBC #77
        STA e_vxf,X
        LDA e_wx,X
        SBC #0
        STA e_wx,X
        BCS mr_place
        DEC e_wxh,X
mr_place:
        JSR ground_x
        LDX ex
        ; standing on the floor under it
        JSR e_column
        CMP #40
        BCS mr_keep
        TAY
        LDA col_floor,Y
        STA e_y0,X
mr_keep:
        LDA e_y0,X
        SEC
        SBC #15
        STA e_y,X
        RTS

; X = robot: carry set if it cannot step on: a wall or drop ahead, or
; another robot in the way.
robot_blocked:
        JSR e_column
        CMP #40
        BCS rb_open
        TAY
        LDA e_aux,X
        BMI rb_l
        INY
        CPY #40
        BCS rb_open
        BCC rb_cmp
rb_l:
        DEY
        BMI rb_open
rb_cmp:
        LDA col_floor,Y
        SEC
        SBC e_y0,X
        BCS rb_abs
        EOR #$FF
        ADC #1
rb_abs:
        CMP #7
        BCS rb_blocked
        ; another robot just ahead? (of last frame's list of those there)
        LDA act_n
        STA rb_k
rb_other:
        DEC rb_k
        BMI rb_open
        LDY rb_k
        LDA act_list,Y
        TAY
        CPY ex
        BEQ rb_on
        LDA e_kind,Y
        CMP #K_ROBOT
        BNE rb_on
        LDA e_x,Y
        SEC
        SBC e_x,X
        EOR e_aux,X
        BMI rb_on           ; behind
        EOR e_aux,X
        BPL rb_pos
        EOR #$FF
        ADC #1
rb_pos:
        CMP #8
        BCC rb_blocked
rb_on:
        JMP rb_other
rb_open:
        CLC
        RTS
rb_blocked:
        SEC
        RTS

; A = the screen column under enemy X ($FF if off the screen)
e_column:
        LDA e_x,X
        SEC
        SBC #32
        BCC ec_off
        ASL
        STA t8
        LDA #0
        ROL
        STA t9
        LDA t8
        SEC
        SBC disp_xscroll
        STA t8
        LDA t9
        SBC #0
        BCC ec_off
        LSR
        LDA t8
        ROR
        LSR
        LSR
        RTS
ec_off:
        LDA #$FF
        RTS

; A gunship: comes in, slows to a crawl, fires spreads, smokes once hurt.
mv_cruiser:
        JSR move_x
        LDA e_x,X
        CMP #32+130         ; 60 pixels from the right edge
        BCS mc_on
        LDA #$FF            ; -0.2 pixels a frame
        STA e_vx,X
        LDA #$E6
        STA e_vxf,X
mc_on:
        DEC e_tm,X
        BNE mc_smoke
        LDY fire_rate
        LDA reload80,Y
        STA e_tm,X
        LDA e_x,X
        CMP #187
        BCS mc_smoke
        LDA #$F6            ; three shots, 0.25 radians apart
        STA aim_off
        LDA #8
        JSR aim
        LDX ex
        LDA #0
        STA aim_off
        LDA #8
        JSR aim
        LDX ex
        LDA #10
        STA aim_off
        LDA #8
        JSR aim
        LDX ex
mc_smoke:
        LDA e_hp,X
        CMP e_amp,X
        BCS mc_done
        LDA e_t,X
        AND #7
        BNE mc_done
        JSR rnd
        AND #15
        SEC
        SBC #8
        CLC
        ADC e_x,X
        TAX
        LDY ex
        LDA e_y,Y
        TAY
        LDA #0
        JMP smoke
mc_done:
        RTS

; Comes from behind, after a warning, and fires once it has passed.
mv_rear:
        LDA e_tm,X
        BEQ mre_go
        DEC e_tm,X
        RTS
mre_go:
        JSR move_x
        ; a gentle wave: half a pixel a frame at most
        LDA e_t,X
        ASL
        ASL
        TAY
        LDA sin_tab,Y
        STA t0
        LDA e_yf,X
        CLC
        ADC t0
        STA e_yf,X
        LDA t0
        AND #$80
        BEQ mre_y
        LDA #$FF
mre_y:
        ADC e_y,X
        STA e_y,X
        LDA e_st,X
        BNE mre_done
        LDA e_x,X
        CMP #32+96          ; past 0.6 of the screen
        BCC mre_done
        LDA #1
        STA e_st,X
        LDA #0
        STA aim_off
        LDA #8
        JMP aim
mre_done:
        RTS

; ---------------------------------------------------------------------------
; Enemy sprites
; ---------------------------------------------------------------------------
enemy_sprite:
        LDA e_kind,X
        CMP #K_REAR
        BNE es_shown
        LDA e_tm,X
        BNE es_done         ; still waiting
es_shown:
        LDY e_kind,X
        LDA kind_col-1,Y
        TAY
        LDA col_flesh,Y     ; flesh, armour or metal (col_metal follows)
        STA spr_col
        LDA e_flash,X
        BEQ es_col
        LDA #WHITE
        STA spr_col
es_col:
        LDA #0
        STA spr_flags
        LDY e_kind,X
        CPY #K_ROBOT
        BEQ es_robot
        CPY #K_CRUISER
        BNE es_cruiser_j1309
        JMP es_cruiser
es_cruiser_j1309:
        CPY #K_TURRET
        BEQ es_turret
        ; animated kinds: two pictures
        LDA kind_ptr-1,Y
        STA t3
        LDA kind_anim-1,Y
        BEQ es_still
        AND e_t,X
        BEQ es_still
        INC t3
es_still:
        LDA e_x,X
        LDY e_y,X
        JSR centred_xy
        LDA t3
        JMP add_sprite
es_done:
        RTS
es_turret:
        LDA e_aux,X
        SEC
        SBC #6
        LSR
        LSR
        LSR
        LSR
        LSR                 ; 0-3, of five pictures
        CLC
        ADC #P_TURRET0
        STA t3
        LDA e_aux,X
        CMP #104
        BCC es_still
        LDA #P_TURRET4
        STA t3
        BNE es_still
es_robot:
        LDA #F_HIRES+F_YE
        STA spr_flags
        LDA #LIGHT_GREY
        LDY e_flash,X
        BEQ es_r
        LDA #WHITE
es_r:
        STA spr_col
        ; walking: a picture every 3.3 pixels; firing: standing, aiming up
        LDA e_st,X
        BEQ es_rwalk
        LDA #3
        LDY e_y,X
        CPY p_y
        BCC es_rpose
        LDA #4
        BNE es_rpose
es_rwalk:
        LDA e_wx,X
        LSR
        LSR
        AND #3
        CMP #3
        BNE es_rpose
        LDA #1
es_rpose:
        LDY e_aux,X
        BMI es_rleft
        CLC
        ADC #5
es_rleft:
        CLC
        ADC #P_ROBOTL0
        STA t3
        ; feet on the floor: the picture's bottom 42 lines down
        LDA e_y0,X
        CLC
        ADC #18-42
        PHA
        LDA e_x,X
        LDY #0
        JSR centred_xy
        PLA
        TAY
        LDA t3
        JMP add_sprite
es_cruiser:
        ; three sprites side by side
        LDA e_x,X
        SEC
        SBC #18             ; 36 pixels left of its middle
        STA t4
        LDA #0
        STA t5
es_cr:
        LDA t4
        LDY e_y,X
        JSR centred_xy
        LDA t5
        CLC
        ADC #P_CRUISER0
        JSR add_sprite
        LDX ex
        LDA t4
        CLC
        ADC #12
        STA t4
        INC t5
        LDA t5
        CMP #3
        BNE es_cr
        RTS

; ---------------------------------------------------------------------------
; Shooting at the ship
; ---------------------------------------------------------------------------
; A = the angle (0-255, 0 right, 64 down) from enemy X to the ship's middle;
; t0 = dx in units, t1 = dy in pixels (clipped to bytes), for the range test.
angle_to_ship:
        LDA p_x
        CLC
        ADC #8
        SEC
        SBC e_x,X
        STA atan_dx         ; dx in units: doubled below to pixels
        LDA #0
        SBC #0
        STA atan_dx+1
        ASL atan_dx
        ROL atan_dx+1
        LDA p_y
        CLC
        ADC #7
        SEC
        SBC e_y,X
        STA atan_dy
        LDA #0
        SBC #0
        STA atan_dy+1
        JSR atan2
        PHA
        ; the distance, roughly, for "not point blank"
        LDA atan_dx+1
        ASL
        LDA atan_dx
        ROR                 ; dx/2: units again, clipped
        STA t0
        LDA atan_dy
        STA t1
        PLA
        RTS

; Fires at the ship from enemy X if it is on screen and not point blank, at
; A eighths of the bullet speed, aim_off added to the angle.
aim:
        LDY #BK_ORB
        STY b_kind
aim_kind:
        STA b_mul
        LDA p_alive
        BEQ ai_no
        LDA e_x,X
        CMP #32+3
        BCC ai_no
        CMP #32+157
        BCS ai_no
        JSR angle_to_ship
        CLC
        ADC aim_off
        STA b_ang
        ; not point blank: 40 pixels
        LDA t0
        BPL ai_dx
        EOR #$FF
        ADC #1
ai_dx:
        CMP #20
        BCS ai_far
        LDA t1
        BPL ai_dy
        EOR #$FF
        ADC #1
ai_dy:
        CMP #40
        BCC ai_no
ai_far:
        JSR shoot_from_e
        LDA #SFX_ENEMY
        JSR sfx_play
        LDX ex
        RTS
ai_no:
        RTS

shoot_from_e:
        LDA e_x,X
        STA b_x0
        LDA e_y,X
        STA b_y0
        JMP shoot

; A bullet from (b_x0 units, b_y0) at angle b_ang, b_mul eighths of the
; stage's bullet speed, kind b_kind. Keeps X.
shoot:
        STX sh_x
        LDY bl_n            ; the next one after those there (if room)
        CPY #MAX_BULLETS
        BCC sh_free
        LDX sh_x
        RTS
sh_free:
        INC bl_n
        LDA b_kind
        BNE sh_k
        LDA #BK_ORB
sh_k:
        STA bl_kind,Y
        LDA b_x0
        STA bl_x,Y
        LDA b_y0
        STA bl_y,Y
        LDA #$80
        STA bl_xf,Y
        STA bl_yf,Y
        ; velocity from precomputed 64-angle tables (1.0x, 0.75x, 1.125x):
        ; zero runtime scaling loops and never clobbers caller temporaries (t6/t7)!
        LDA b_ang
        LSR
        LSR
        TAX
        LDA b_mul
        CMP #8
        BNE sh_scaled
        LDA vel_x,X
        STA bl_vxf,Y
        LDA vel_xh,X
        STA bl_vx,Y
        LDA vel_y,X
        STA bl_vyf,Y
        LDA vel_yh,X
        STA bl_vy,Y
        LDX sh_x
        RTS
sh_scaled:
        BCC sh_mul6
        LDA vel9_x,X
        STA bl_vxf,Y
        LDA vel9_xh,X
        STA bl_vx,Y
        LDA vel9_y,X
        STA bl_vyf,Y
        LDA vel9_yh,X
        STA bl_vy,Y
        LDX sh_x
        RTS
sh_mul6:
        LDA vel6_x,X
        STA bl_vxf,Y
        LDA vel6_xh,X
        STA bl_vx,Y
        LDA vel6_y,X
        STA bl_vyf,Y
        LDA vel6_yh,X
        STA bl_vy,Y
        LDX sh_x
        RTS

update_bullets:
        JSR pod_spots
        LDX bl_n
ub_bnext:
        DEX
        BPL ub_move
        RTS
ub_move:
        LDA bl_xf,X
        CLC
        ADC bl_vxf,X
        STA bl_xf,X
        LDA bl_x,X
        ADC bl_vx,X
        STA bl_x,X
        CMP #28
        BCS ub_kill_j1665
        JMP ub_kill
ub_kill_j1665:
        CMP #196
        BCC ub_kill_j1667
        JMP ub_kill
ub_kill_j1667:
        LDA bl_yf,X
        CLC
        ADC bl_vyf,X
        STA bl_yf,X
        LDA bl_y,X
        ADC bl_vy,X
        STA bl_y,X
        CMP #24
        BCC ub_kill
        CMP #208
        BCS ub_kill
        ; the pods soak bullets up
        LDY p_pods
        BEQ ub_terrain
        LDA p_alive
        BEQ ub_terrain
ub_pod:
        DEY
        BMI ub_terrain
        LDA pod_x,Y
        SEC
        SBC bl_x,X
        BCS ub_p1
        EOR #$FF
        ADC #1
ub_p1:
        CMP #3
        BCS ub_pod
        LDA pod_y,Y
        SEC
        SBC bl_y,X
        BCS ub_p2
        EOR #$FF
        ADC #1
ub_p2:
        CMP #6
        BCS ub_pod
        BCC ub_kill
ub_terrain:
        ; (into the terrain: see DRAW_BULLETS)
        JMP ub_bnext
ub_kill:
        JSR bl_remove
        JMP ub_bnext

; Bullet X goes: the last one takes its place (bullets are kept together at
; the start of the tables, BL_N of them). Keeps X.
bl_remove:
        DEC bl_n
        LDY bl_n
        LDA bl_kind,Y
        STA bl_kind,X
        LDA bl_x,Y
        STA bl_x,X
        LDA bl_xf,Y
        STA bl_xf,X
        LDA bl_y,Y
        STA bl_y,X
        LDA bl_yf,Y
        STA bl_yf,X
        LDA bl_vx,Y
        STA bl_vx,X
        LDA bl_vxf,Y
        STA bl_vxf,X
        LDA bl_vy,Y
        STA bl_vy,X
        LDA bl_vyf,Y
        STA bl_vyf,X
        LDA #0
        STA bl_kind,Y
        RTS

clear_bullets:
        LDA #0
        STA bl_n
        LDX #MAX_BULLETS-1
cb_loop:
        STA bl_kind,X
        DEX
        BPL cb_loop
        RTS

; ---------------------------------------------------------------------------
; Hits
; ---------------------------------------------------------------------------
; Enemy X takes A damage.
damage_enemy:
        STA t9
        LDA e_dying,X
        BNE de_done
        LDA #3
        STA e_flash,X
        LDA e_hp,X
        SEC
        SBC t9
        STA e_hp,X
        BEQ de_kill
        BCC de_kill
        LDA #SFX_HIT
        JMP sfx_play
de_kill:
        JMP kill_enemy
de_done:
        RTS

kill_enemy:
        STX ex
        LDY e_kind,X
        BNE ke_go
        RTS
ke_go:
        ; points, shown when worth 300 or more
        LDA e_x,X
        STA t0
        LDA e_y,X
        STA t1
        LDA kind_score0-1,Y
        LDX kind_score1-1,Y
        CPY #K_CRUISER
        BEQ ke_show
        CPY #K_TURRET
        BEQ ke_show
        CPY #K_ROBOT
        BEQ ke_show
        CPY #K_HEAD
        BEQ ke_show
        CPY #K_CARRIER
        BEQ ke_show
        LDY #0
        JSR add_score
        JMP ke_boom
ke_show:
        LDY #0
        JSR add_score_pop
ke_boom:
        LDX ex
        LDY e_kind,X
        LDA kind_big-1,Y
        BEQ ke_small
        LDA #SFX_BOOM
        JSR sfx_play
        LDX ex
        LDA #2
        BNE ke_ex
ke_small:
        LDA #SFX_POP
        JSR sfx_play
        LDX ex
        LDA #0
ke_ex:
        PHA
        LDA e_y,X
        TAY
        LDA e_x,X
        TAX
        PLA
        JSR explode
        LDX ex
        ; what else happens, by kind
        LDA e_kind,X
        CMP #K_SPORE
        BNE ke_nospore
        JSR burst
        LDX ex
ke_nospore:
        LDA e_kind,X
        CMP #K_HEAD
        BNE ke_nohead
        ; its body dies a link at a time
        LDY #MAX_ENEMIES-1
ke_links:
        LDA e_kind,Y
        CMP #K_SEGMENT
        BNE ke_l
        LDA e_aux,Y
        BMI ke_l            ; an earlier snake's
        ASL
        ASL
        ADC e_aux,Y
        ADC #6
        STA e_dying,Y
ke_l:
        DEY
        BPL ke_links
        LDA #0
        STA snake_on
ke_nohead:
        LDA e_kind,X
        CMP #K_ROBOT
        BNE ke_norobot
        JSR wreck
        LDX ex
ke_norobot:
        LDA e_kind,X
        CMP #K_CARRIER
        BEQ ke_drop
        CMP #K_CRUISER
        BNE ke_nodrop
ke_drop:
        LDY e_y,X
        LDA e_x,X
        TAX
        JSR drop_pickup
        LDX ex
ke_nodrop:
        ; the whole group: a power-up or 1000
        LDY e_grp,X
        BMI ke_done
        LDA grp_killed,Y
        CLC
        ADC #1
        STA grp_killed,Y
        CMP grp_size,Y
        BNE ke_done
        LDA #0
        STA grp_size,Y
        JSR rnd
        BMI ke_bonus
        LDY e_y,X
        LDA e_x,X
        TAX
        JSR drop_pickup
        LDX ex
        JMP ke_done
ke_bonus:
        LDA e_x,X
        STA t0
        LDA e_y,X
        SEC
        SBC #8
        STA t1
        LDA #0
        LDX #$10
        LDY #0
        JSR add_score_pop
        LDX ex
ke_done:
        LDA #0
        STA e_kind,X
        RTS

; A spore bursts into a ring of bullets.
burst:
        LDA stage_index
        CMP #4
        BCC bu_n
        LDA #4
bu_n:
        CLC
        ADC #6
        STA t6              ; 6-10 bullets
        LDA e_x,X
        STA b_x0
        LDA e_y,X
        STA b_y0
        LDA e_t,X
        ASL
        ASL
        STA b_ang           ; turned by its age
        LDA #BK_ORB
        STA b_kind
        LDA #6              ; 0.7 of the bullet speed
        STA b_mul
        LDY t6
        LDA ring_step,Y
        STA t8
bu_one:
        JSR shoot
        LDA b_ang
        CLC
        ADC t8
        STA b_ang
        DEC t6
        BNE bu_one
        RTS

; A robot comes apart: a second blast, and its skull thrown clear.
wreck:
        LDY #MAX_SKULLS-1
wk_find:
        LDA sk_t,Y
        BEQ wk_free
        DEY
        BPL wk_find
        RTS
wk_free:
        LDA #170
        STA sk_t,Y
        LDA e_x,X
        STA sk_x,Y
        LDA e_y,X
        SEC
        SBC #11
        STA sk_y,Y
        LDA #0
        STA sk_xf,Y
        STA sk_yf,Y
        STA sk_still,Y
        LDA #$FD            ; up at 2.2 pixels a frame
        STA sk_vy,Y
        LDA #$CD
        STA sk_vyf,Y
        LDA e_aux,X         ; thrown back, away from the way it faced:
        ASL                 ; +0.5 or -0.5 units a frame
        LDA #0
        BCS wk_vx
        LDA #$FF
wk_vx:
        STA sk_vx,Y
        LDA #$80
        STA sk_vxf,Y
        RTS

kill_all_enemies:
        LDX #MAX_ENEMIES-1
ka_loop:
        LDA e_kind,X
        BEQ ka_next
        STX ex
        LDA e_y,X
        TAY
        LDA e_x,X
        TAX
        LDA #0
        JSR explode
        LDX ex
        LDA #0
        STA e_kind,X
ka_next:
        DEX
        BPL ka_loop
        LDA #0
        STA snake_on
        JMP clear_bullets

clear_objects:
        LDA #0
        STA e_top
        STA s_top
        LDX #MAX_ENEMIES-1
co_e:
        STA e_kind,X
        DEX
        BPL co_e
        LDX #MAX_SHOTS-1
co_s:
        STA s_kind,X
        DEX
        BPL co_s
        LDX #MAX_PICKUPS-1
co_k:
        STA k_type,X
        DEX
        BPL co_k
        LDX #MAX_BOOMS-1
co_x:
        STA x_t,X
        DEX
        BPL co_x
        LDX #MAX_POPUPS-1
co_u:
        STA u_t,X
        DEX
        BPL co_u
        LDX #MAX_SKULLS-1
co_sk:
        STA sk_t,X
        DEX
        BPL co_sk
        LDX #MAX_GROUPS-1
co_g:
        STA grp_size,X
        DEX
        BPL co_g
        STA bm_on
        STA bm_on+1
        STA snake_on
        STA warn_t
        STA boss_phase
        STA boss_step_dx
        STA boss_step_dy
        STA obj_n
        STA card_n
        STA card_on
        JMP clear_bullets

; ---------------------------------------------------------------------------
; Everything that can hit everything else
; ---------------------------------------------------------------------------
collide:
        LDA boss_phase      ; the boss's eye, for BOSS_SHOT
        BEQ cl_go
        JSR boss_core
        LDA b_x0
        STA eye_x
        LDA b_y0
        STA eye_y
cl_go:
        ; fast skip: if no shots, or neither enemies nor boss exist, skip shot loop
        LDA s_top
        BEQ cl_skip_shots
        LDA act_n
        ORA boss_phase
        BNE cl_has_shots
cl_skip_shots:
        JMP cl_shots_done
cl_has_shots:
        ; shots against enemies: those in the list UPDATE_ENEMIES made
        LDX s_top
cl_to_snext:
        JMP cl_snext
cl_to_boss:
        JMP cl_boss
cl_shot:
        LDA s_kind,X
        BEQ cl_to_snext
        STX cl_s
        LDA act_n
        BEQ cl_to_boss
        LDA s_x,X           ; outside the box they are all in: none hit
        CMP box_x
        BCC cl_to_boss
        BEQ cl_to_boss
        CMP box_x1
        BCS cl_to_boss
        STA t7
        LDA s_y,X
        CMP box_y0
        BCC cl_boss
        BEQ cl_boss
        CMP box_y1
        BCS cl_boss
        STA t6
        ; check horizontal distance FIRST (rejects ~90% of pairs immediately in a horizontal shooter!)
        LDY act_n
cl_en:
        DEY
        BMI cl_boss
        LDA t7
        SEC
        SBC act_x,Y
        BCS cl_dx
        EOR #$FF
        ADC #1
cl_dx:
        CMP act_hw,Y        ; (half width + 3) in units
        BCS cl_en
        LDA t6
        SEC
        SBC act_y,Y
        BCS cl_dy
        EOR #$FF
        ADC #1
cl_dy:
        CMP act_hh,Y        ; half height + 2 (0: can't be hit)
        BCS cl_en
        ; a hit, if this frame's other shots have left it there
        LDA act_list,Y
        TAX
        LDA e_kind,X
        BEQ cl_gone
        LDA e_dying,X
        BNE cl_gone
        LDY cl_s
        LDA #0
        STA s_kind,Y
        LDA #1
        JSR damage_enemy
        LDX cl_s
        JMP cl_snext
cl_gone:
        LDA #0
        STA act_hh,Y
        LDX cl_s
        JMP cl_en
cl_boss:
        LDA boss_phase
        BEQ cl_snext
        JSR boss_shot
        LDX cl_s
cl_snext:
        DEX
        BMI cl_shots_done
        JMP cl_shot
cl_shots_done:
        ; beams against enemies, once each
        LDX #1
cl_beam:
        LDA bm_on,X
        BNE cl_b1
        JMP cl_bnext
cl_b1:
        STX cl_s
        LDA bm_len,X
        LSR
        STA cl_tail
        LDA bm_x,X
        SEC
        SBC cl_tail
        STA cl_tail         ; its tail, in units
        LDA bm_h,X
        LSR
        ADC #2
        STA cl_half         ; half its height, plus 2
        LDY act_n
cl_ben:
        DEY
        BMI cl_bboss
        LDA act_hh,Y        ; dying or not there yet: missed
        BEQ cl_ben
        ; x: the enemy's span against [tail, head]
        LDA act_x,Y
        CLC
        ADC act_hw,Y
        CMP cl_tail
        BCC cl_ben
        LDA act_x,Y
        SEC
        SBC act_hw,Y
        CMP bm_x,X
        BCS cl_ben
        LDA act_y,Y
        SEC
        SBC bm_y,X
        BCS cl_by
        EOR #$FF
        ADC #1
cl_by:
        STA t3
        LDA act_hh,Y
        CLC
        ADC cl_half
        CMP t3
        BCC cl_ben
        BEQ cl_ben
        STY cl_k
        LDA act_list,Y
        TAY
        LDA e_kind,Y
        BEQ cl_bskip
        LDA e_beam,Y
        AND sprite_bit,X
        BNE cl_bskip
        LDA e_beam,Y
        ORA sprite_bit,X
        STA e_beam,Y
        LDA bm_dmg,X
        PHA
        TYA
        TAX
        PLA
        JSR damage_enemy
        LDX cl_s
cl_bskip:
        LDY cl_k
        JMP cl_ben
cl_bboss:
        LDA boss_phase
        BEQ cl_bnext
        JSR boss_beam_hit
        LDX cl_s
cl_bnext:
        DEX
        BMI cl_ship
        JMP cl_beam
cl_ship:
        LDA p_alive
        BEQ cl_out
        LDA p_invuln
        BNE cl_out
        LDA state
        CMP #ST_CLEAR
        BNE cl_rams
cl_out:
        RTS
cl_rams:
        ; rammed (the dying too, but not those still to come)
        LDA p_x
        CLC
        ADC #8
        STA t7
        LDA p_y
        CLC
        ADC #7
        STA t6
        LDY act_n
cl_ram:
        DEY
        BMI cl_shots
        LDA act_rh,Y
        BEQ cl_ram
        LDA t7
        SEC
        SBC act_x,Y
        BCS cl_rx
        EOR #$FF
        ADC #1
cl_rx:
        STA t0
        LDA act_hw,Y
        CLC
        ADC #3              ; + 10 pixels - 3 already in
        CMP t0
        BCC cl_ram
        BEQ cl_ram
        LDA t6
        SEC
        SBC act_y,Y
        BCS cl_ry
        EOR #$FF
        ADC #1
cl_ry:
        STA t0
        LDA act_rh,Y
        CLC
        ADC #1
        CMP t0
        BCC cl_ram
        BEQ cl_ram
        LDA act_list,Y
        TAX
        LDA e_kind,X
        BEQ cl_ram
        JMP kill_player
cl_shots:
        ; shot (t7/t6: the ship's middle, from the rams above)
        LDX bl_n
        JMP cl_bunext
cl_bul:
        LDA t7
        SEC
        SBC bl_x,X
        BCS cl_bx
        EOR #$FF
        ADC #1
cl_bx:
        CMP #3
        BCS cl_bunext
        LDA t6
        SEC
        SBC bl_y,X
        BCS cl_bby
        EOR #$FF
        ADC #1
cl_bby:
        CMP #4
        BCS cl_bunext
        JMP kill_player
cl_bunext:
        DEX
        BPL cl_bul
cl_done:
        RTS

; ---------------------------------------------------------------------------
; Explosions, smoke, skulls and popups
; ---------------------------------------------------------------------------
; A = size (0 small, 2 big), X = x units, Y = y.
explode:
        STA t9
        STX t8
        LDX #MAX_BOOMS-1
ex_find:
        LDA x_t,X
        BEQ ex_free
        DEX
        BPL ex_find
        RTS
ex_free:
        LDA #20
        STA x_t,X
        LDA t8
        STA x_x,X
        TYA
        STA x_y,X
        LDA t9
        STA x_size,X
        LDA #YELLOW
        STA x_col,X
        RTS

; Smoke: the end of an explosion, in grey.
smoke:
        STX t8
        LDX #MAX_BOOMS-1
sm_find:
        LDA x_t,X
        BEQ sm_free
        DEX
        BPL sm_find
        RTS
sm_free:
        LDA #8
        STA x_t,X
        LDA t8
        STA x_x,X
        TYA
        STA x_y,X
        LDA #0
        STA x_size,X
        LDA #GREY
        STA x_col,X
        RTS

update_effects:
        LDX #MAX_BOOMS-1
uf_boom:
        LDA x_t,X
        BEQ uf_bnext
        DEC x_t,X
        BEQ uf_bnext
        STX t7
        LDA x_col,X
        STA spr_col
        LDA x_t,X
        LSR
        LSR                 ; 4 frames a picture, backwards
        EOR #$FF
        CLC
        ADC #P_BOOM4+1
        CMP #P_BOOM0
        BCS uf_p
        LDA #P_BOOM0
uf_p:
        STA t3
        LDA x_size,X
        BEQ uf_small
        LDA #F_XE+F_YE
        STA spr_flags
        LDA x_x,X
        SEC
        SBC #6
        LDY x_y,X
        JSR centred_xy
        TYA
        SEC
        SBC #10
        TAY
        LDA t3
        JSR add_sprite
        JMP uf_b
uf_small:
        LDA #0
        STA spr_flags
        LDA x_x,X
        LDY x_y,X
        JSR centred_xy
        LDA t3
        JSR add_sprite
uf_b:
        LDX t7
uf_bnext:
        DEX
        BPL uf_boom
        ; skulls: fall, bounce off the floor with a tink, lie still
        LDX #MAX_SKULLS-1
uf_skull:
        LDA sk_t,X
        BNE uf_sk
        JMP uf_sknext
uf_sk:
        DEC sk_t,X
        STX t7
        ; moving with the world
        LDA scrolling
        BEQ uf_skw
        LDA scroll_sub
        BNE uf_skw
        LDA sk_xf,X
        SEC
        SBC #$80
        STA sk_xf,X
        BCS uf_skw
        DEC sk_x,X
uf_skw:
        LDA sk_still,X
        BEQ uf_skdraw_j2369
        JMP uf_skdraw
uf_skdraw_j2369:
        LDA sk_xf,X
        CLC
        ADC sk_vxf,X
        STA sk_xf,X
        LDA sk_x,X
        ADC sk_vx,X
        STA sk_x,X
        CMP #240            ; off either side: gone, before x wraps round
        BCC uf_skin
        LDA #0
        STA sk_t,X
uf_skin:
        LDA sk_vyf,X        ; gravity 0.15
        CLC
        ADC #$26
        STA sk_vyf,X
        BCC uf_g
        INC sk_vy,X
uf_g:
        LDA sk_yf,X
        CLC
        ADC sk_vyf,X
        STA sk_yf,X
        LDA sk_y,X
        ADC sk_vy,X
        STA sk_y,X
        ; the floor under it (keep bit 8 for pixel X >= 256, columns 32-39)
        LDA sk_x,X
        SEC
        SBC #32
        BCC uf_skdraw
        ASL
        STA t8
        LDA #0
        ROL                 ; bit 8 of pixel X
        STA t9
        LDA t8
        SEC
        SBC disp_xscroll
        STA t8
        LDA t9
        SBC #0
        BCC uf_skdraw
        LSR
        LDA t8
        ROR
        LSR
        LSR
        CMP #40
        BCS uf_skdraw
        TAY
        LDA col_floor,Y
        SEC
        SBC #4
        CMP sk_y,X
        BCS uf_skdraw
        ; landed: bounce straight up, 0.75 pixels a frame
        STA sk_y,X
        LDA sk_vy,X
        BMI uf_skdraw
        CMP #1
        BCS uf_bounce
        LDA sk_vyf,X
        CMP #$C0
        BCS uf_bounce
        LDA #1
        STA sk_still,X
        BNE uf_skdraw
uf_bounce:
        LDA #$FF
        STA sk_vy,X
        LDA #$40
        STA sk_vyf,X
        LDA #0
        STA sk_vx,X
        STA sk_vxf,X
        LDA #SFX_TINK
        JSR sfx_play
        LDX t7
uf_skdraw:
        LDA sk_t,X
        CMP #24
        BCS uf_skshow
        AND #2
        BEQ uf_sknext0
uf_skshow:
        LDA #LIGHT_GREY
        STA spr_col
        LDA #F_HIRES
        STA spr_flags
        LDA sk_x,X
        LDY sk_y,X
        JSR centred_xy
        LDA #P_SKULL
        JSR add_sprite
uf_sknext0:
        LDX t7
uf_sknext:
        DEX
        BMI uf_pops
        JMP uf_skull
uf_pops:
        ; popups rise and blink out
        LDX #MAX_POPUPS-1
uf_pop:
        LDA u_t,X
        BEQ uf_pnext
        DEC u_t,X
        LDA u_t,X
        AND #15
        BNE uf_pnext
        LDA u_row,X
        BEQ uf_pnext        ; stay at row 0 instead of underflowing to 255
        DEC u_row,X         ; up a row now and then
uf_pnext:
        DEX
        BPL uf_pop
        RTS

; A popup of text A/X (low/high) at (t0 units, t1 pixels+32).
popup_text:
        STA t2
        STX t3
        LDX #MAX_POPUPS-1
pt_find:
        LDA u_t,X
        BEQ pt_free
        DEX
        BPL pt_find
        LDX #0
pt_free:
        LDA #50
        STA u_t,X
        LDA t2
        STA u_lo,X
        LDA t3
        STA u_hi,X
        ; its row and column (centred)
        LDA t1
        SEC
        SBC #32+3
        BCS pt_r
        LDA #0
pt_r:
        LSR
        LSR
        LSR
        CMP #20
        BCC pt_r2
        LDA #20
pt_r2:
        STA u_row,X
        LDA t0
        SEC
        SBC #32
        BCS pt_c
        LDA #0
pt_c:
        LSR
        LSR                 ; units of 2 pixels to columns
        STA u_col,X
        RTS

; A popup of the points in t2-t4 (BCD), at (t0, t1).
popup_score:
        ; the digits, without leading zeros, into the popup's own buffer
        LDX #MAX_POPUPS-1
ps2_find:
        LDA u_t,X
        BEQ ps2_free
        DEX
        BPL ps2_find
        LDX #0
ps2_free:
        STX t5
        TXA
        ASL
        ASL
        ASL
        TAY                 ; 8 bytes of text each
        LDA #0
        STA t6              ; a digit has been written
        LDA t4
        JSR ps2_byte
        LDA t3
        JSR ps2_byte
        LDA t2
        JSR ps2_byte
        LDA #0
        STA pop_text,Y
        LDX t5
        TXA
        ASL
        ASL
        ASL
        CLC
        ADC #<pop_text
        STA t2
        LDA #>pop_text
        ADC #0
        TAX
        LDA t2
        JMP popup_text
ps2_byte:
        PHA
        LSR
        LSR
        LSR
        LSR
        JSR ps2_digit
        PLA
        AND #$0F
ps2_digit:
        BNE ps2_put
        LDX t6
        BEQ ps2_skip
ps2_put:
        ORA #'0'
        STA pop_text,Y
        INY
        LDA #1
        STA t6
ps2_skip:
        RTS