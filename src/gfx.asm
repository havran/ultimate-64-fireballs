; Screen: video set-up, the map, big letters, hearts.

; ntsc = 0 PAL, 1 NTSC: the low byte of the last raster line is $37 or $05 / $06
detect_video:
_line:
    lda $d012
_same:
    cmp $d012
    beq _same
    bmi _line
    ldx #0
    cmp #$20
    bcs +
    inx
+   stx ntsc
    lda #6
    sta ntsc_n
    rts

video_init:
    lda $dd02
    ora #3
    sta $dd02
    lda $dd00
    ora #3              ; VIC bank 0
    sta $dd00
    lda #$18            ; screen $0400, characters $2000
    sta $d018
    lda #$18            ; multicolour characters, 40 columns
    sta $d016
    lda #14             ; the sky
    sta $d020
    sta $d021
    lda #10             ; multicolour 1: pink
    sta $d022
    lda #1              ; multicolour 2: white
    sta $d023
    lda #1              ; sprites: white and pink
    sta $d025
    lda #10
    sta $d026
    lda #0
    sta $d010
    sta $d017
    sta $d01d
    ldx #15
-   sta $d000,x
    dex
    bpl -
    rts

copy_map .macro codes, colours
    ldx #0
_loop:
    .for i in range(4)
    lda \codes + i * 250,x
    sta SCREEN + i * 250,x
    lda \colours + i * 250,x
    sta COLOUR + i * 250,x
    .next
    inx
    cpx #250
    bne _loop
    rts
    .endm
draw_game:  #copy_map game_screen, game_colour
draw_title: #copy_map title_screen, title_colour

; empty the first X rows
clear_top:
    dex
_row:
    jsr row_ptr
    ldy #39
    lda #32
-   sta (zp_a),y
    dey
    bpl -
    dex
    bpl _row
    rts

; zp_a = screen row X, zp_b = its colours
row_ptr:
    lda row_lo,x
    sta zp_a
    sta zp_b
    lda row_hi,x
    sta zp_a+1
    clc
    adc #>(COLOUR-SCREEN)
    sta zp_b+1
    rts

row_lo: .byte <(SCREEN + range(25) * 40)
row_hi: .byte >(SCREEN + range(25) * 40)

; A letter of 4 x 4 characters: t0 = character, t1 = colour, X = row, Y = column.
; Every pixel of the 8 x 8 letter is a quarter of a character (codes 128-143).
big_char:
    sty t2
    jsr row_ptr
    lda t2
    clc
    adc zp_a
    sta zp_a
    sta zp_b
    bcc +
    inc zp_a+1
    inc zp_b+1
+   lda #0
    sta zp_c+1
    lda t0
    asl
    asl
    rol zp_c+1
    asl
    rol zp_c+1
    sta zp_c
    lda zp_c+1
    clc
    adc #>CHARSET
    sta zp_c+1
    ldx #0              ; line of the letter
_row:
    txa
    tay
    lda (zp_c),y
    sta t2
    iny
    lda (zp_c),y
    sta t3
    txa
    pha
    ldx #4
    ldy #0
_cell:
    lda #8              ; becomes 128 + the four pixels
    asl t2
    rol
    asl t2
    rol
    asl t3
    rol
    asl t3
    rol
    sta (zp_a),y
    lda t1
    sta (zp_b),y
    iny
    dex
    bne _cell
    pla
    tax
    lda zp_a
    clc
    adc #40
    sta zp_a
    sta zp_b
    bcc +
    inc zp_a+1
    inc zp_b+1
+   inx
    inx
    cpx #8
    bne _row
    rts

; big text: A / Y = text (ends with $ff), X = row; big_col = column, big_tint = colour, or $ff:
; a new colour for every letter
big_text:
    sta _read+1
    sty _read+2
    stx big_row
    lda #0
    sta big_i
_loop:
    ldx big_i
_read:
    lda $ffff,x
    bmi _done
    sta t0
    lda big_tint
    bpl +
    txa
    and #3
    tax
    lda rainbow,x
+   sta t1
    ldx big_row
    ldy big_col
    jsr big_char
    lda big_col
    clc
    adc #4
    sta big_col
    inc big_i
    bne _loop
_done:
    rts

rainbow:  .byte 2, 7, 6, 1
big_i:    .byte 0
big_row:  .byte 0
big_col:  .byte 0
big_tint: .byte 0

; small text: A / Y = text (ends with $ff), zp_a / zp_b = place, t1 = colour
small_text:
    sta zp_c
    sty zp_c+1
    ldy #0
-   lda (zp_c),y
    bmi +
    sta (zp_a),y
    lda t1
    sta (zp_b),y
    iny
    bne -
+   rts

; three hearts in row heart_row and the next, "hearts" of them full
draw_hearts:
    ldx heart_row
    jsr row_ptr
    lda #2
    sta t0
_heart:
    ldx t0
    ldy heart_at,x
    cpx hearts
    ldx #0              ; heart_full
    bcc _part
    ldx #4              ; heart_empty
_part:
    lda heart_full,x
    sta (zp_a),y
    lda #2
    sta (zp_b),y
    inx
    iny
    txa
    and #3
    beq _next
    cmp #2
    bne _part
    tya                 ; its lower half
    clc
    adc #38
    tay
    bne _part
_next:
    dec t0
    bpl _heart
    rts
heart_at:  .byte 29, 32, 35
heart_row: .byte 0

; the score, big, from row score_row and column score_col + 1
draw_score:
    lda #$ff
    sta score_on
    sta score_on+1
    sta score_on+2
    jsr score_step
    jsr score_step
    ; fall through

; draws one digit that has changed: all three at once would take too long for a tick of the game
score_step:
    ldx #2
_digit:
    lda score,x
    ora #48
    cpx #2              ; no zeros in front
    beq _known
    ldy score
    bne _known
    cpx #1
    bne _blank
    ldy score+1
    bne _known
_blank:
    lda #32
_known:
    cmp score_on,x
    bne _draw
    dex
    bpl _digit
    rts
_draw:
    sta score_on,x
    sta t0
    lda #1
    sta t1
    lda score_at,x
    clc
    adc score_col
    tay
    ldx score_row
    jmp big_char
score_on: .byte 0, 0, 0
score_at: .byte 1, 5, 9
score_row: .byte 0
score_col: .byte 0
score:    .byte 0, 0, 0
best:     .byte 0, 0, 0
