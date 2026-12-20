; The game.
; The way of the balls is a table of sprite positions, path_x / path_y, one every 2 pixels from the
; pipe (0) to the end of the tube (LAST) and on to the middle ball (SHOT_S). Place = index.
; The stream is a ring of 16 balls; ring[front] is the lowest one, at place fs, the others stand
; PITCH apart behind it. It stops at places HIDDEN + k * PITCH. From LAST there is no further step:
; the stream has reached the line and costs a heart. Places below VISIBLE are inside the pipe.

QUICK   = HIDDEN + 4 * PITCH    ; before this the stream comes without pauses
SHOT_V  = 5             ; places a tick
LANE_X  = 172
SMALL_Y = 221           ; the colours not chosen, on the ground
SPACING = 64            ; between the colours
SLIDE_V = 8

ring:    .fill 16, 0
col_tab: .byte 2, 7, 6, 5, 4            ; red, yellow, blue (green, purple for later)
behind:  .byte range(MAXBALLS) * PITCH
    .cerror MAXBALLS > 14, "more balls than the ring can hold"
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
    ldx mode
    lda first_level,x
    sta level
    lda #3
    sta hearts
    lda #HIDDEN
    sta fs
    lda #PLAY_ROW
    sta score_row
    ldx #15
-   jsr new_ball
    sta ring,x
    dex
    bpl -
    jsr draw_map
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

play_tick:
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
    lda #SHOT_S
    sta ss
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
    inc fs
    rts
_rest:
    lda fs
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
    ldx level
    lda waits,x
    sta pause
_done:
    rts

; the whole visible stream pops, without points
lose_heart:
    lda #MAXBALLS
    sta pop_n
    sta pop_lost
    lda #0
    sta pop_t
    sta laugh
    sta glide
    dec hearts
    jsr draw_hearts
    ldx #S_LOSE
    jmp snd_play

; ---- pop_n balls burst, one every four ticks from the bottom up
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
    asl
    clc
    adc #8
    cmp pop_t
    bcs _done
    ; over: take them out of the stream
_out:
    ldx front
    jsr new_ball
    sta ring,x
    inx
    txa
    and #15
    sta front
    lda fs
    sec
    sbc #PITCH
    bcc _top
    cmp #HIDDEN
    bcs _keep
_top:
    lda #0
    sta glide
    lda #HIDDEN
_keep:
    sta fs
    dec pop_n
    bne _out
    lda pop_lost
    beq _done
    lda #0
    sta pop_lost
    lda #HIDDEN
    sta fs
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
+   jsr draw_score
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
    ; 2: bounced off, rolls back faster and faster
    lda fc
    and #3
    bne +
    inc sv
+   lda ss
    clc
    adc sv
    sta ss
    cmp #SHOT_S
    bcc _none
    lda #0
    sta shot
_none:
    rts
_up:
    lda fs              ; it touches here
    clc
    adc #PITCH-1
    sta t0
    lda ss
    sec
    sbc #SHOT_V
    sta ss
    cmp t0
    bcs _none
    lda t0
    sta ss
    lda pop_n           ; others still pop: wait below them
    bne _none
    ldx front
    lda ring,x
    cmp scol
    bne _wrong
    ; the same colour: count the run
    lda #0
    sta shot
    sta pop_t
    sta pop_lost
    lda fs
    sta t0
_count:
    inc pop_n
    lda t0
    sec
    sbc #PITCH
    bcc _hit
    cmp #VISIBLE
    bcc _hit            ; hidden balls do not count
    sta t0
    inx
    txa
    and #15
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
_stick:                 ; it becomes the lowest ball
    ldx front
    dex
    txa
    and #15
    sta front
    tax
    lda scol
    sta ring,x
    lda #0
    sta shot
    lda fs
    clc
    adc #PITCH
    sta fs
    cmp #LAST+1
    bcc +
    jmp lose_heart
+   ldx #S_STICK
    jmp snd_play

; ---- the red line blinks while a ball lies on it
draw_line:
    ldy #2
    lda fs
    cmp #LAST
    bcc +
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

; ---- the list of objects, from top to bottom
show:
    ldx #MAXBALLS-1     ; number in the stream
_ball:
    stx t3
    lda fs
    sec
    sbc behind,x
    bcc _skip
    cmp #VISIBLE
    bcs +
_skip:
    jmp _next
+   tay
    lda path_x,y
    sta t0
    lda path_y,y
    sta t1
    cpx pop_n
    bcs _normal
    txa                 ; popping: its own time, pop_t - 4 * number
    asl
    asl
    eor #$ff
    sec
    adc pop_t
    bmi _scared
    cmp #12
    bcs _next
    tay
    lda burst_frame,y
    sta t2
    jsr ball_colour
    ora #$10            ; white sparks
    bne _add
_scared:
    lda #F_OPEN
    bne _face
_normal:
    jsr blink
    cpx #0
    bne _face
    ldy laugh
    beq _face
    lda #F_OPEN
_face:
    sta t2
    jsr ball_colour
_add:
    ldx #0
    jsr add_object
_next:
    ldx t3
    dex
    bmi +
    jmp _ball
+
    ; the fired ball
    lda shot
    beq _chosen
    ldy ss
    lda path_x,y
    sta t0
    lda path_y,y
    sta t1
    lda #F_OPEN
    sta t2
    ldx scol
    lda col_tab,x
    ldx #0
    jsr add_object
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
    lda slide           ; and the one pushed off the end goes down into it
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

; colour of ball X of the stream in A
ball_colour:
    txa
    clc
    adc front
    and #15
    tay
    lda ring,y
    tay
    lda col_tab,y
    rts

burst_frame:
    .for i in range(12)
    .byte F_BURST + (i / 3) * 2
    .next
bob: .byte 200, 200, 199, 198, 197, 196, 196, 196, 196, 196, 197, 198, 199, 200, 200, 200
