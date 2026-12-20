; Title screen and the end of a game.

txt_logo:  .text "FIREBALLS", $ff
txt_mode:  .text "< EASY >", $ff      ; 9 bytes each
           .text "<MEDIUM>", $ff
           .text "< HARD >", $ff
txt_best:  .text "BEST ", $ff
txt_done:  .text "WELL DONE", $ff

title_init:
    lda #0
    sta state
    sta timer
    jsr draw_title
    ldx #6
    jsr clear_top
    lda #2
    sta big_col
    lda #$ff
    sta big_tint
    ldx #2
    lda #<txt_logo
    ldy #>txt_logo
    jsr big_text
    ldx #0              ; the best score, top right
    jsr row_ptr
    lda #30
    sta zp_a
    sta zp_b
    lda #1
    sta t1
    lda #<txt_best
    ldy #>txt_best
    jsr small_text
    ldx #2
-   lda best,x
    ora #48
    sta SCREEN+35,x
    lda #1
    sta COLOUR+35,x
    dex
    bpl -
    ldx #S_TUNE
    jsr snd_play
    ; fall through

; the chosen mode between two arrows, each in its own colour
draw_choice:
    lda #4
    sta big_col
    ldx mode
    lda mode_tint,x
    sta big_tint
    lda mode_at,x
    clc
    adc #<txt_mode
    pha
    lda #>txt_mode
    adc #0
    tay
    pla
    ldx #15
    jmp big_text
mode_at:   .byte 0, 9, 18
mode_tint: .byte 1, 7, 2                ; white, yellow, red

title_tick:
    inc seed            ; the moment of the start decides the stream
    lda timer
    cmp #15
    bcs +
    inc timer
    jmp _balls
+   lda joy_new
    and #J_FIRE
    beq +
    jmp play_init
+   ldx mode
    lda joy_new
    and #J_RIGHT
    beq +
    inx
    cpx #3
    bcc _set
    ldx #0
    beq _set
+   lda joy_new
    and #J_LEFT
    beq _balls
    dex
    bpl _set
    ldx #2
_set:
    stx mode
    jsr draw_choice
    ldx #S_MOVE
    jsr snd_play
_balls:
    lda #116
    sta t1
    lda #F_NORMAL
    ldx #O_BIG | O_FRONT
    ; fall through

; three big balls jump from line t1; A = frame, X = flags
jumping:
    sta _frame+1
    stx _flags+1
    lda t1
    sta _line+1
    ldx #2
_ball:
    stx t3
    lda title_x,x
    sta t0
    txa
    asl
    asl
    asl
    adc fc
    and #31
    tay
_line:
    lda #0
    sec
    sbc jump,y
    sta t1
_frame:
    lda #0
    cpy #4              ; eyes closed on the ground
    bcs +
    lda #F_BLINK
+   sta t2
    lda col_tab,x
_flags:
    ldx #0
    jsr add_object
    ldx t3
    dex
    bpl _ball
    rts
title_x: .byte 76, 148, 220
jump:
    .for i in range(32)
    .byte i * (31 - i) / 15
    .next

; ---- the end of a game: the last score stays on the screen
over_init:
    lda #2
    sta state
    lda #0
    sta timer
    ldx #0              ; a new best score?
-   lda score,x
    cmp best,x
    bcc _no
    bne _yes
    inx
    cpx #3
    bne -
    beq _no
_yes:
    ldx #2
-   lda score,x
    sta best,x
    dex
    bpl -
_no:
    jsr draw_title
    lda #1
    sta heart_row
    sta score_row
    lda #0
    sta score_col
    jsr draw_hearts
    jsr draw_score
    lda #2
    sta big_col
    lda #$ff
    sta big_tint
    ldx #6
    lda #<txt_done
    ldy #>txt_done
    jsr big_text
    ldx #S_END
    jmp snd_play

over_tick:
    lda timer
    cmp #60
    bcs +
    inc timer
    jmp _balls
+   lda joy_new
    and #J_FIRE
    beq _balls
    jmp title_init
_balls:                 ; the three colours jump below
    lda #200
    sta t1
    lda #F_OPEN
    ldx #O_BIG | O_FRONT
    jmp jumping
