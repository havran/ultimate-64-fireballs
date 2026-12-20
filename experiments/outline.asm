; Experiment 3 (the user's idea): the fill of a ball is 3 x 3 multicolour characters, its fine
; black outline, pupils and mouth are one hires sprite on top. 8 sprites a line = 8 balls a line.
; Each row is moved by $d016, its sprites with it, 2 pixels at a time; one row is drawn a frame.
; The balls at both ends are cut by the pipes: those two sprites are behind the characters.
; m_worst: the longest drawing, in raster lines. Data: make_outline.py

screen  = $0400
colram  = $d800
XLEFT   = 72            ; as LEFT in make_outline.py
COL0    = 5
COLS    = 28

lay0    = $02           ; pointers into the picture of a row
lay1    = $04
lay2    = $06
lay3    = $08
m_start = $0a
m_worst = $0b
event   = $0c
turn    = $0d           ; the row that moves on this frame
place   = $10           ; 3 bytes: 0 to 22, pixels the balls have moved
first   = $13           ; 3 bytes: the ball at the left end
col     = $16           ; 9 bytes: colours of the row being drawn, the last is the pipe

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
    lda #$35
    sta $01
    ldx #0
-   lda map,x
    sta screen,x
    lda map+$100,x
    sta screen+$100,x
    lda map+$200,x
    sta screen+$200,x
    lda map+$2e8,x
    sta screen+$2e8,x
    lda map_colour,x
    sta colram,x
    sta colram+$100,x
    sta colram+$200,x
    sta colram+$2e8,x
    inx
    bne -
    stx m_worst
    stx event
    stx turn
    stx $d015
    stx $d017
    stx $d01c
    stx $d01d
    lda #14
    sta $d020
    sta $d021
    lda #10
    sta $d022
    lda #1
    sta $d023
    lda #12
    sta col+8
    lda #$18
    sta $d018
    sta $d016
    lda #$1b
    sta $d011
    lda #%10000001
    sta $d01b
    ldx #7
-   lda #outline/64
    sta screen+$3f8,x
    lda #0
    sta $d027,x
    dex
    bpl -
    ldx #2
-   lda place0,x
    sta place,x
    lda first0,x
    sta first,x
    dex
    bpl -
    jsr draw1
    jsr draw2
    jsr draw3
    lda #$ff
    sta $d015
    lda #<irq
    sta $fffe
    lda #>irq
    sta $ffff
    lda #<quit
    sta $fffa
    lda #>quit
    sta $fffb
    lda lines
    sta $d012
    lda #1
    sta $d01a
    sta $d019
    cli
-   jmp -

place0: .byte 0, 8, 16
first0: .byte 60, 45, 44
lines:  .byte 75-9, 75+22, 115-9, 115+22, 155-9, 155+22, 185
splits: .byte 75-1, 75+23, 115-1, 115+23, 155-1, 155+23

irq:
    pha
    txa
    pha
    tya
    pha
    lda #1
    sta $d019
    ldx event
    cpx #6
    bne +
    jsr move
    ldx #$ff
    stx event
    jmp _leave
+   txa
    lsr
    tay                 ; the row
    lda #$18
    bcs _scroll         ; below a row: back to 0
    lda splits,x        ; above a row: its sprites, then its scroll
    adc #1
    sta $d001
    sta $d003
    sta $d005
    sta $d007
    sta $d009
    sta $d00b
    sta $d00d
    sta $d00f
    lda place,y
    adc #XLEFT
    sta $d000
    .for i := 1, i < 8, i += 1
    adc #24
    sta $d000 + 2*i
    .endfor
    lda #0              ; only the last one can be past 255
    ror
    sta $d010
    lda place,y
    and #7
    ora #$18
_scroll:
    tay
    lda splits,x
-   cmp $d012
    bne -
    ldx #7              ; to the right border
-   dex
    bne -
    nop
    nop
    nop
    nop
    sty $d016
_leave:
    inc event
    ldx event
    lda lines,x
    sta $d012
    pla
    tay
    pla
    tax
    pla
quit:
    rti

move:
    lda $d012
    sta m_start
    ldx turn
    cpx #1
    beq _left
    lda place,x
    clc
    adc #2
    cmp #24
    bcc +
    inc first,x
    lda #0
+   sta place,x
    jmp _draw
_left:
    dec place,x
    dec place,x
    bpl _draw
    lda #22
    sta place,x
    inc first,x
_draw:
    cpx #0
    bne +
    jsr draw1
    jmp _done
+   dex
    bne +
    jsr draw2
    jmp _done
+   jsr draw3
_done:
    ldx turn
    inx
    cpx #3
    bcc +
    ldx #0
+   stx turn
    lda $d012
    sec
    sbc m_start
    cmp m_worst
    bcc +
    sta m_worst
+   rts

; the balls of rows 1 and 3 are older to the right, those of row 2 to the left
draw .macro row, top, step
    lda place + \row    ; the picture: layout + place / 2 * 128
    lsr
    lsr
    sta lay0+1
    lda #0
    ror
    sta lay0
    clc
    adc #COLS
    sta lay1
    adc #COLS
    sta lay2
    adc #COLS
    sta lay3
    lda lay0+1
    adc #>layout
    sta lay0+1
    sta lay1+1
    sta lay2+1
    sta lay3+1
    ldy first + \row
    ldx #0
-   lda colours,y
    sta col,x
    .if \step > 0
    iny
    .else
    dey
    .endif
    inx
    cpx #8
    bne -
    ldy #COLS-1
-   lda (lay0),y
    sta screen + 40*\top + COL0,y
    lda (lay1),y
    sta screen + 40*\top + 40 + COL0,y
    lda (lay2),y
    sta screen + 40*\top + 80 + COL0,y
    lda (lay3),y
    tax
    lda col,x
    sta colram + 40*\top + COL0,y
    sta colram + 40*\top + 40 + COL0,y
    sta colram + 40*\top + 80 + COL0,y
    dey
    bpl -
    rts
.endmacro

draw1: .draw 0, 3, -1
draw2: .draw 1, 8, 1
draw3: .draw 2, 13, -1

        .align 256
colours:                ; multicolour characters: colour + 8
seed := 7
        .for i := 0, i < 256, i += 1
seed := (seed * 109 + 89) & $ffff
        .byte (2, 7, 6)[(seed >> 5) % 3] + 8
        .endfor

* = $2000
        .binary "../build/outline_chars.bin"
* = $2800
outline:
        .binary "../build/outline_sprite.bin"
* = $3000
layout: .binary "../build/outline_layout.bin"
* = $3800
map:    .binary "../build/outline_screen.bin"
* = $3c00
map_colour:
        .binary "../build/outline_colour.bin"
