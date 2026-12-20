; Experiment 1: can one sprite be shown twice on a raster line by moving X behind the beam?
; Sprite 0 (red):    X = 40, moved to 180 in the middle of every line. Two copies = it works.
; Sprite 1 (yellow): X = 255, moved to 220 by the same code. It must show at 220: this proves
;                    that the write comes in time.
; No bad lines: the DEN bit is 0 in line $30 and is set again before line 51.

* = $0801
    .word (+), 10
    .byte $9e
    .text "2061", 0
+   .word 0

start:
    sei
    lda #$7f
    sta $dc0d
    lda $dc0d
    lda #0
    sta $d01a
    sta $d010
    sta $d015
    sta $d017
    sta $d01b
    sta $d01c
    sta $d01d
    sta $3fff
    lda #6
    sta $d020
    sta $d021
    ldx #62
    lda #$ff
-   sta $3000,x
    dex
    bpl -
    lda #$c0
    sta $07f8
    sta $07f9
    lda #2
    sta $d027
    lda #7
    sta $d028
    lda #120
    sta $d001
    sta $d003
    lda #3
    sta $d015

frame:
    lda #40
    sta $d000
    lda #255
    sta $d002
    lda #$0b            ; DEN off over line $30
    sta $d011
    lda #$31
-   cmp $d012
    bne -
    lda #$1b
    sta $d011
    ldx #119
line:
-   cpx $d012
    bne -
    nop
    nop
    nop
    nop
    nop
    nop
    lda #180            ; the beam is right of sprite 0 and left of 180
    sta $d000
    lda #220
    sta $d002
    nop                 ; the whole loop must stay below 63 cycles with the sprite fetches
    nop
    nop
    lda #40
    sta $d000
    lda #255
    sta $d002
    inx
    cpx #142
    bne line
-   lda $d011
    bpl -
-   lda $d011
    bmi -
    jmp frame
