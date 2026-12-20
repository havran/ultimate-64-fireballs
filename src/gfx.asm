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
    lda #1              ; multicolour 1: white
    sta $d022
    lda #0              ; multicolour 2: black
    sta $d023
    lda #1              ; sprites: white and pink
    sta $d025
    lda #10
    sta $d026
    lda #$aa            ; the second sprite of each pair is multicolour
    sta $d01c
    lda #0
    sta $d010
    sta $d017
    sta $d01d
    ldx #15
-   sta $d000,x
    dex
    bpl -
    lda #$ff
    sta v_pri
    sta $d01b
    sta $d015
    rts

draw_map:
    ldx #0
_loop:
    .for i in range(4)
    lda map_screen + i * 250,x
    sta SCREEN + i * 250,x
    lda map_colour + i * 250,x
    sta COLOUR + i * 250,x
    .next
    inx
    cpx #250
    bne _loop
    rts

; take the tube off the screen (title, end): its characters are TUBE_FIRST and up
clear_tube:
    ldx #18
_row:
    jsr row_ptr
    ldy #39
_cell:
    lda (zp_a),y
    cmp #TUBE_FIRST
    bcc +
    lda #32
    sta (zp_a),y
+   dey
    bpl _cell
    dex
    bpl _row
    rts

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

; three hearts in rows 1-2, "hearts" of them full
HEART_COL = 29
draw_hearts:
    ldx #2
_heart:
    ldy heart_at,x
    txa
    pha
    cpx hearts
    ldx #0              ; heart_full
    bcc +
    ldx #4              ; heart_empty
+   lda heart_full,x
    sta SCREEN+1*40,y
    lda heart_full+1,x
    sta SCREEN+1*40+1,y
    lda heart_full+2,x
    sta SCREEN+2*40,y
    lda heart_full+3,x
    sta SCREEN+2*40+1,y
    lda #2
    sta COLOUR+1*40,y
    sta COLOUR+1*40+1,y
    sta COLOUR+2*40,y
    sta COLOUR+2*40+1,y
    pla
    tax
    dex
    bpl _heart
    rts
heart_at: .byte HEART_COL, HEART_COL+3, HEART_COL+6

; the score, big, on the left from row score_row
PLAY_ROW = 11
OVER_ROW = 1
draw_score:
    ldx #2
_digit:
    stx big_i
    lda score,x
    ora #48
    cpx #2              ; no zeros in front
    beq _draw
    ldy score
    bne _draw
    cpx #1
    bne _blank
    ldy score+1
    bne _draw
_blank:
    lda #32
_draw:
    sta t0
    lda #1
    sta t1
    ldy score_at,x
    ldx score_row
    jsr big_char
    ldx big_i
    dex
    bpl _digit
    rts
score_at: .byte 1, 5, 9
score_row: .byte 0
score:    .byte 0, 0, 0
best:     .byte 0, 0, 0
