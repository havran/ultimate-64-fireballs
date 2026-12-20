; The game.
; The stream rests at places 0 to LAST, PITCH units of 2 pixels apart: in the first row 1 to 7, in the
; second 11 to 17, in the third 20 to 26; 9 and 19 are behind the glass of the bends, the others hidden.
; The stream is a ring of 32 balls; ring[front] is the first one, at place fn or "glide" units before it,
; the others stand behind it without gaps. From LAST there is no further step: the stream has
; reached the line and costs a heart.
; The fired ball runs the other way through path_x / path_y, one entry a unit, from SHOT_S down.

QUICK   = 16            ; before this place the stream comes without pauses
SHOT_V  = 6             ; units a tick
LANE_X  = 172
SMALL_Y = 223           ; the colours not chosen, on the ground
SPACING = 64            ; between the colours
SLIDE_V = 8

ring:    .fill 32, 0
col_tab: .byte 2, 7, 6, 5, 4            ; red, yellow, blue (green, purple for later)
waits:   .byte 100, 88, 77, 67, 58, 50, 43, 37, 32, 27, 23, 20      ; ticks between steps
NWAITS = * - waits
        .byte 212                       ; EASY: half the speed of the first one above
EASY = 0                ; never faster; a wrong ball rolls back
MEDIUM = 1              ; a little faster every 10 balls; a wrong ball rolls back
HARD = 2                ; starts faster, more so every 25 balls; a wrong ball stays
first_level: .byte NWAITS, 0, 4
faster_at:   .byte 0, 10, 25            ; balls to the next speed-up, 0 = never
faster_by:   .byte 0, 1, 2              ; places in "waits"; HARD stays ahead of MEDIUM
tones:   .byte 0, 2, 4, 7, 9, 12, 14, 16

play_init:
    lda #1
    sta state
    sta sel
    sta pause
    lda #0
    sta score
    sta score+1
    sta score+2
    sta want
    sta reload
    sta slide
    sta glide
    sta popped
    sta pop_n
    sta laugh
    sta shot
    sta last_col
    sta run_len
    sta front
    sta fn
    sta pop_lost
    sta refill
    ldx mode
    lda first_level,x
    sta level
    lda #3
    sta hearts
    sta force
    .if MEASURE
    lda #2
    sta m_skip
    .endif
    lda #17
    sta score_row
    lda #26
    sta score_col
    lda #5              ; between two rows of balls
    sta heart_row
    ldx #31
-   jsr new_ball
    sta ring,x
    dex
    bpl -
    jsr draw_game
    jsr draw_score
    jsr draw_hearts
    lda #0              ; drawing took some frames: do not catch up
    sta ticks
    ldx #S_LEVEL
    jmp snd_play

; colour of the next ball in A; keeps X. Often the same as before, at most three in a row.
new_ball:
    jsr rnd
    cmp #80
    bcs _any
    lda run_len
    cmp #3
    bcs _any
    inc run_len
    lda last_col
    rts
_any:
    jsr rnd
    and #7
    cmp #NCOL
    bcs _any
    cmp last_col
    bne _new
    ldy run_len
    cpy #3
    bcs _any
    inc run_len
    rts
_new:
    sta last_col
    ldy #1
    sty run_len
    rts

; new balls at the end of the ring for those that popped: three a tick, for many would take too long.
; They are far behind the part of the stream that can be seen.
fill_ring:
    lda refill
    beq _done
    lda #3
    sta t5
-   lda front
    sec
    sbc refill
    and #31
    tax
    jsr new_ball
    sta ring,x
    dec refill
    beq _done
    dec t5
    bne -
_done:
    rts

play_tick:
    jsr fill_ring
    jsr choose
    lda pop_n
    beq +
    jsr popping
    jmp _moved
+   jsr stream
_moved:
    jsr fly
    lda state           ; the game may have ended
    cmp #1
    beq +
    rts
+   jsr draw_line
    jsr score_step
    jmp show

; ---- joystick: the row of colours goes the way the stick is pushed
choose:
    lda joy_new
    and #J_RIGHT
    beq _left
    lda #0              ; to the right: the colour on the left comes to the middle
    sta slide_l
    ldx sel
    dex
    bpl _chosen
    ldx #NCOL-1
    bpl _chosen
_left:
    lda joy_new
    and #J_LEFT
    beq _slide
    lda #1
    sta slide_l
    ldx sel
    inx
    cpx #NCOL
    bcc _chosen
    ldx #0
_chosen:
    stx sel
    lda #SPACING
    sta slide
    ldx #S_MOVE
    jsr snd_play
_slide:
    lda slide
    beq _fire
    sec
    sbc #SLIDE_V
    sta slide
_fire:
    lda joy_new
    and #J_FIRE
    beq +
    sta want
+   lda reload
    beq +
    dec reload
    rts
+   lda want
    beq _done
    lda shot            ; one ball at a time, and only from the middle
    ora slide
    bne _done
    sta want
    lda sel
    sta scol
    lda #<SHOT_S
    sta ss
    lda #>SHOT_S
    sta ss+1
    lda #1
    sta shot
    lda #8
    sta reload
    ldx #S_SHOOT
    jmp snd_play
_done:
    rts

; ---- the stream comes down
stream:
    lda laugh
    beq +
    dec laugh
+   lda glide
    beq _rest
    dec glide
    rts
_rest:
    lda fn
    cmp #QUICK
    bcc _step
    dec pause
    bne _done
    cmp #LAST
    bcc _sound
    lda shot            ; a ball on its way may still save it
    beq lose_heart
    cmp #2
    beq lose_heart
    inc pause
    rts
_sound:
    ldx #S_STEP
    jsr snd_play
_step:
    lda #PITCH
    sta glide
    inc fn
    ldx level
    lda waits,x
    sta pause
_done:
    rts

; the whole stream pops, quickly and without points
lose_heart:
    ldx fn
    inx
    stx pop_n
    stx pop_lost
    lda #0
    sta pop_t
    sta laugh
    sta glide
    dec hearts
    jsr draw_hearts
    ldx #S_LOSE
    jmp snd_play

; ---- pop_n balls burst from the first one on, one every four ticks, or two if a heart is lost
popping:
    lda pop_lost
    bne _wait
    lda pop_t
    and #3
    bne _wait
    lda pop_t
    lsr
    lsr
    cmp pop_n
    bcs _wait
    cmp #8
    bcc +
    lda #7
+   tax
    lda tones,x
    ldx #S_POP
    jsr snd_play_at
    jsr add_point
_wait:
    inc pop_t
    lda pop_n
    asl
    ldx pop_lost
    bne +
    asl
+   clc
    adc #8
    cmp pop_t
    bcs _done
    ; over: take them out of the stream
_out:
    inc refill
    ldx front
    inx
    txa
    and #31
    sta front
    dec fn
    bpl _keep
    lda #0
    sta glide
    sta fn
_keep:
    dec pop_n
    bne _out
    lda pop_lost
    beq _done
    lda #0
    sta pop_lost
    sta fn
    sta glide
    lda hearts
    bne _done
    jmp over_init
_done:
    rts

add_point:
    lda score           ; stops at 999
    and score+1
    and score+2
    cmp #9
    beq _level
    ldx #2
-   inc score,x
    lda score,x
    cmp #10
    bcc +
    lda #0
    sta score,x
    dex
    bpl -
+
_level:
    ldx mode
    lda faster_at,x
    beq _done
    inc popped
    cmp popped
    bne _done
    lda #0
    sta popped
    lda level
    cmp #NWAITS-1
    bcs _done
    adc faster_by,x     ; C = 0
    cmp #NWAITS
    bcc +
    lda #NWAITS-1
+   sta level
    ldx #S_LEVEL
    jmp snd_play
_done:
    rts

; ---- the ball that was fired
fly:
    ldx shot
    beq _none
    dex
    beq _up
    ; 2: rolls back, faster and faster
    lda fc
    and #3
    bne +
    inc sv
+   lda ss
    clc
    adc sv
    sta ss
    bcc +
    inc ss+1
+   cmp #<SHOT_S
    lda ss+1
    sbc #>SHOT_S
    bcc _none
    lda #0
    sta shot
_none:
    rts
_up:
    ldx fn              ; it touches the first ball here
    lda touch_lo,x
    sec
    sbc glide
    sta t0
    lda touch_hi,x
    sbc #0
    sta t1
    lda ss
    sec
    sbc #SHOT_V
    sta ss
    bcs +
    dec ss+1
+   cmp t0
    lda ss+1
    sbc t1
    bcs _none
    lda t0
    sta ss
    lda t1
    sta ss+1
    lda pop_n           ; others still pop: wait behind them
    bne _none
    ldx front
    lda ring,x
    cmp scol
    bne _wrong
    ; the same colour: count the run, also through the bends
    lda #0
    sta shot
    sta pop_t
    sta pop_lost
_count:
    inc pop_n
    lda pop_n
    cmp fn              ; place 0 is in the pipe: it does not count
    bcs _hit
    inx
    txa
    and #31
    tax
    lda ring,x
    cmp scol
    beq _count
_hit:
    rts
_wrong:
    lda mode
    cmp #HARD
    beq _stick
    lda #2
    sta shot
    lda #25
    sta laugh
    lda #1
    sta sv
    ldx #S_BOING
    jmp snd_play
_stick:                 ; it becomes the first ball
    ldx front
    dex
    txa
    and #31
    sta front
    tax
    lda scol
    sta ring,x
    lda #0
    sta shot
    inc fn
    lda fn
    cmp #LAST+1
    bcc +
    jmp lose_heart
+   ldx #S_STICK
    jmp snd_play

touch_lo: .byte <(range(LAST+2) * PITCH + PITCH-1)
touch_hi: .byte >(range(LAST+2) * PITCH + PITCH-1)

; ---- the red line blinks while a ball lies on it
draw_line:
    ldy #2
    lda fn
    cmp #LAST
    bcc +
    lda glide
    bne +
    lda fc
    and #8
    beq +
    dey
+   tya
    ldx #5
-   sta COLOUR+18*40+17,x
    dex
    bpl -
    rts

; ---- the tables of the next picture: three rows, then the objects at the bottom
show:
    ldx nxt_base
    lda #1
    sta z_play,x

    ; where is the fired ball?
    lda #$ff
    sta sh_row
    sta sh_bend
    lda shot
    beq _rows
    ldy ss
    lda ss+1
    bne _high
    lda path_x,y
    sta sh_x
    lda path_y,y
    sta sh_y
    ldx #0
    cpy #96
    bcc _found
    inx
    cpy #SECOND
    bcc _bend
    cpy #SECOND+96
    bcc _found
    inx
    cpy #THIRD
    bcs _found
_bend:                  ; X = 1, 2: the bend above that row
    dex
    stx sh_bend
    tya
    sec
    sbc bend_at,x
    sta sh_n
    jmp _rows
_high:
    lda path_x+256,y
    sta sh_x
    lda path_y+256,y
    sta sh_y
    ldx #2
_found:
    stx sh_row

_rows:
    ; the first row: place p of the ball in front, then + 12 for every ball to the right
    lda #$ff
    sta b_step
    ldx fn
    lda glide
    beq +
    dex
    lda #PITCH
    sec
    sbc glide
+   stx b_k
    stx bend_k
    sta bend_p
    ldx #0
    jsr build_row
    ; the second runs left, older balls to the left
    lda fn
    sec
    sbc #18
    tax
    lda glide
    cmp #PITCH
    bcc +
    dex
    lda #0
+   stx b_k
    ldx #1
    stx b_step
    jsr build_row
    ; the third
    lda #$ff
    sta b_step
    lda fn
    sec
    sbc #21
    tax
    lda #10
    sec
    sbc glide
    bcs +
    dex
    adc #PITCH          ; C = 0
+   stx b_k
    ldx #2
    jsr build_row
    lda #0
    sta force
    jsr build_bends

    ; the fired ball in the third row or below it: sprites 6 and 7
    lda sh_row
    cmp #2
    bne _chosen
    ldy nxt_base
    lda sh_y
    sta z_y,y
    lda o_on,y
    ora #$c0
    sta o_on,y
    lda o_pri,y
    ora #$c0
    sta o_pri,y
_chosen:                ; the colour in the middle: big, but small while it moves or after a shot
    lda slide
    ora reload
    bne _moving
    lda #LANE_X-12
    sta t0
    lda fc
    lsr
    and #15
    tay
    lda bob,y
    sta t1
    ldx sel
    jsr blink
    sta t2
    lda col_tab,x
    ldx #O_BIG | O_FRONT
    jsr add_object
    jmp _others
_moving:
    lda #0
    sta t3
    lda slide
    ldx #1
    ldy #0
    jsr put_colour
_others:                ; its neighbour on the side the row moves to
    lda #0
    sta t3
    lda #SPACING
    sec
    sbc slide
    ldx #0
    ldy #1
    jsr put_colour
    lda slide           ; the neighbour on the other side comes up from the ground
    ldx #1
    ldy #1
    jsr put_outer
    lda sh_row          ; and the one pushed off the end goes down into it
    cmp #2              ; (its sprites may be busy with the fired ball)
    beq +
    lda slide
    beq +
    lda #SPACING
    sec
    sbc slide
    ldx #0
    ldy #2
    jsr put_outer
+   rts

; a colour at the end of the row, A = how far beyond its place (0-64); X, Y as put_colour
put_outer:
    lsr
    lsr
    sta t0
    lsr
    clc
    adc t0              ; 3/8: 24 lines down at the end, behind the grass
    sta t3
    lda t0
    clc
    adc #SPACING
    ; fall through

; a small ball of the row: A = distance from the lane, X = 0 on the side the row moves to, 1 on the
; other side, Y = places from the middle, t3 = lines down into the ground
put_colour:
    sta t0
    sty t1
    txa
    eor slide_l
    lsr
    bcs _left
    lda #LANE_X
    adc t0
    sta t0
    lda sel
    adc t1              ; C is 0: x stays below 256
    jmp _colour
_left:
    lda #LANE_X
    sbc t0
    sta t0
    lda sel
    clc
    adc #NCOL
    sec
    sbc t1
_colour:
    cmp #NCOL
    bcc +
    sbc #NCOL
    bcs _colour
+   tax
    lda #SMALL_Y
    clc
    adc t3
    sta t1
    jsr blink
    sta t2
    lda col_tab,x
    ldx #O_FRONT
    ldy t3
    beq +
    ldx #0              ; behind the grass
+   jmp add_object

; frame of a calm ball X in A: each one blinks at its own time; keeps X
blink:
    lda blink_at,x
    clc
    adc fc
    and #127
    cmp #6
    lda #F_NORMAL
    bcs +
    lda #F_BLINK
+   rts
blink_at: .byte 0, 37, 90, 61, 14, 110, 75, 45, 22, 100, 68, 6, 83, 54

; ---- row X: A = units the balls have moved, b_k = number of the ball at its left end, b_step = 1
; or $ff: the next one's number
build_row:
    stx b_row
    sta b_place
    txa
    asl
    asl
    asl
    ora nxt_base
    tay
    lda b_place
    asl
    clc
    adc #LEFT           ; the left one starts hidden, 24 pixels left of the window
    .for i in range(8)
    sta z_x+i,y
    adc #24
    .next
    lda #8
    sta b_j
_ball:
    lda b_k
    bmi _none
    cmp fn
    beq +
    bcs _none           ; not yet there
+   clc
    adc front
    and #31
    sta b_r
    lda b_k
    cmp pop_n
    bcc _popping
    ldx b_r             ; calm: looks aside now and then
    lda look_at,x
    adc fc              ; C = 1
    and #127
    cmp #14
    bcs _calm
    ldx b_j             ; not at the ends: the fill has holes there
    dex
    beq _calm
    cpx #7
    beq _calm
    lda #F_LOOK
    bne +
_calm:
    lda #F_NORMAL
+   ldx b_k
    bne _put
    ldx laugh
    beq _put
_scared:
    lda #F_OPEN
_put:
    sta z_p,y
    ldx b_r
    lda ring,x
    tax
    lda col_tab,x
    ora #8              ; multicolour
    sta z_ball,y
    lda #0
    sta z_c,y
    clc
    ror b_mc
    sec
_bit:
    ror b_on
    iny
    lda b_k
    clc
    adc b_step
    sta b_k
    dec b_j
    bne _ball
    jmp _whole
_none:
    lda #0
    sta z_ball,y
    clc
    ror b_mc
    clc
    bcc _bit
_popping:               ; its own time: pop_t - 4 * number, or 2 * if a heart is lost
    lda b_k
    asl
    ldx pop_lost
    bne +
    asl
+   eor #$ff
    sec
    adc pop_t
    bmi _scared
    cmp #12
    bcs _none
    tax
    lda burst_frame,x
    sta z_p,y
    ldx b_r
    lda ring,x
    tax
    lda col_tab,x
    sta z_c,y
    lda #0
    sta z_ball,y
    sec
    ror b_mc
    sec
    bcs _bit

_whole:                 ; Y = index of the row + 8
    ; what has changed since the row was drawn last?
    tya
    eor #LIST
    tax
    lda force
    bne _full_far
    sta b_r             ; number of the ball that has changed + 1, $ff: more than one
    .for i in range(8)
    lda z_ball-8+i,y
    cmp z_ball-8+i,x
    beq +
    lda #i+1
    jsr _differs
+
    .next
    lda b_r
    bpl +
_full_far:
    jmp _full
_differs:
    sta t1
    lda b_r
    beq _one_ball
    lda #$ff
    sta t1
_one_ball:
    lda t1
    sta b_r
    rts
+
    lda b_row
    ora act_base
    tax
    lda z_place,x
    eor b_place
    beq +
    and #$fc            ; a new column?
    bne _full
    lda #1              ; only the ends
+   sta t0
    lda b_r
    beq _same
    asl                 ; first column of the ball: 1 + 3 * number + place / 4
    adc b_r
    sta t1
    lda b_place
    lsr
    lsr
    clc
    adc t1
    sec
    sbc #2
    sta t1
    lda #4
_same:
    ora t0
    jmp _known
_full:
    lda #2
_known:
    pha
    lda b_row
    ora nxt_base
    tax
    pla
    sta z_upd,x
    lda t1
    sta z_from,x
    lda b_place
    sta z_place,x
    asl
    and #7
    ora #$18
    sta z_fine,x
    lda #%10000001      ; the balls at both ends are cut by the pipes,
    ldy b_place
    bne +
    lda #%00000001      ; at rest the right one is free
+   sta b_pri
    txa                 ; Y = index of the row + 8 again
    and #LIST
    sta b_r
    lda b_row
    adc #1              ; C = 0
    asl
    asl
    asl
    ora b_r
    tay
    ; the fired ball, if it is here
    lda sh_row
    cmp b_row
    bne _store
    ldx scol
    lda col_tab,x
    ldx b_row
    beq _first
    dex
    beq _second
    sta z_c-8+7,y       ; the third row has only six balls
    jsr put_shot_67
    jmp _store
_first:                 ; comes from the right; next to the last ball there is room for the fill only
    bit b_on
    bmi _store
    sta z_c-8+7,y
    bvc +
    jsr put_shot_7
    jmp _store
+   jsr put_shot_67
    jmp _store
_second:                ; comes from the left
    pha
    lda b_on
    lsr
    bcs _no_room
    lsr
    pla
    bcs _one
    sta z_c-8+1,y
    lda #0
    sta z_c-8,y
    lda #F_OPEN
    sta z_p-8,y
    lda #F_OPEN+1
    sta z_p-8+1,y
    lda sh_x
    sta z_x-8,y
    sta z_x-8+1,y
    lda b_on
    ora #%00000011
    sta b_on
    lda b_mc
    ora #%00000010
    sta b_mc
    lda #%10000011
    sta b_pri
    bne _store
_one:
    sta z_c-8,y
    lda #F_OPEN+1
    sta z_p-8,y
    lda sh_x
    sta z_x-8,y
    inc b_on
    inc b_mc
    bne _store
_no_room:
    pla
_store:
    lda b_row
    ora nxt_base
    tax
    lda b_on
    sta z_on,x
    lda b_mc
    sta z_mc,x
    lda b_pri
    sta z_pri,x
    rts

; ---- the two bends: up to two balls each behind the glass, A at place 0 to 11 and the next one, B, 12
; places on. Balls of the same stream, so the places are the same in both bends.
bend_at: .byte BEND_1, BEND_2
bend_ball: .byte 8, 18          ; from the ball at the left end of the first row to ball A

; frames of ball b_k at place X into index Y; nothing if it is not there
behind .macro line, fill, colour, bits, fill_bit
    lda b_k
    bmi _none
    cmp pop_n
    bcc _popping
_calm:
    lda glass_line,x
    beq _none
    sta \line,y
    lda glass_fill,x
    sta \fill,y
    lda #\bits
    bne _on
_popping:               ; the same time as in a row
    asl
    sta t1
    lda pop_lost
    bne +
    asl t1
+   lda t1
    eor #$ff
    sec
    adc pop_t
    bmi _calm
    cmp #12
    bcs _none
    stx t1
    tax
    lda glass_step,x
    clc
    adc t1
    tax
    lda glass_burst,x
    beq _none
    sta \fill,y
    lda #\fill_bit
_on:
    ora g_on,y
    sta g_on,y
    lda b_k
    clc
    adc front
    and #31
    tax
    lda ring,x
    tax
    lda col_tab,x
    sta \colour,y
_none:
    .endm

build_bends:
    ldx #0
    jsr build_bend
    ldx #1
build_bend:
    stx b_row
    txa
    ora nxt_base
    tay
    lda #0
    sta g_on,y
    lda bend_k
    sec
    sbc bend_ball,x
    sta b_k
    ldx bend_p
    #behind g_la, g_fa, g_ca, $30, $20
    dec b_k
    bmi _shot
    lda bend_p
    clc
    adc #PITCH
    tax
    #behind g_lb, g_fb, g_cb, $c0, $80
    rts
_shot:                  ; no ball B: there is room for the fired one
    lda sh_bend
    cmp b_row
    bne _out
    ldx sh_n
    cpx #GLASS
    bcs _out
    lda glass_line,x
    beq _out
    sta g_lb,y
    lda glass_fill,x
    sta g_fb,y
    ldx scol
    lda col_tab,x
    sta g_cb,y
    lda g_on,y
    ora #$c0
    sta g_on,y
_out:
    rts
glass_step: .byte 0, 0, 0, GLASS, GLASS, GLASS, 2*GLASS, 2*GLASS, 2*GLASS, 3*GLASS, 3*GLASS, 3*GLASS

; the fired ball in sprites 6 (outline) and 7 (fill), or the fill alone
put_shot_67:
    lda #0
    sta z_c-8+6,y
    lda #F_OPEN
    sta z_p-8+6,y
    lda sh_x
    sta z_x-8+6,y
    lda b_on
    ora #%01000000
    sta b_on
    lda #%11000001
    sta b_pri
put_shot_7:
    lda #F_OPEN+1
    sta z_p-8+7,y
    lda sh_x
    sta z_x-8+7,y
    lda b_on
    ora #%10000000
    sta b_on
    lda b_mc
    ora #%10000000
    sta b_mc
    rts

; when the balls of the ring look aside
look_at: .byte (range(32) * 37) & 127

burst_frame:
    .for i in range(12)
    .byte F_BURST + i / 3
    .next
bob: .byte 200, 200, 199, 198, 197, 196, 196, 196, 196, 196, 197, 198, 199, 200, 200, 200
