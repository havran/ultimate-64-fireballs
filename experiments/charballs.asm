; Experiment 2: more than 8 balls on a raster line, without sprites.
; A ball is 3 x 3 multicolour characters: outline $d022, eyes $d023, its own colour in colour RAM.
; Each row of balls is moved by the hardware scroll ($d016) in its own raster split, 1 pixel a
; frame, and is drawn again only every 8 pixels, so colours never clash. Rows 1 and 3 run right,
; row 2 runs left. The bends are hidden behind pipes, the only sprites used.
; m_worst: the longest frame part, in raster lines.

screen  = $0400
colram  = $d800
charset = $2000
pipe    = $2800
row     = $02           ; row being handled
phase   = $03           ; third of the ball in the current column
column  = $04
m_start = $05
m_worst = $06
fine    = $10           ; 3 bytes: scroll of each row
third   = $13           ; 3 bytes: third of a ball shown in column 0
first   = $16           ; 3 bytes: ball shown in column 0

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
    stx m_worst
-   lda #0
    sta screen,x
    sta screen+$100,x
    sta screen+$200,x
    sta screen+$2e8,x
    lda #1              ; hires white: the rails
    sta colram,x
    sta colram+$100,x
    sta colram+$200,x
    sta colram+$2e8,x
    inx
    bne -
    ldx #39
-   lda #1              ; rail above a row
    sta screen+40*2,x
    sta screen+40*7,x
    sta screen+40*12,x
    lda #2              ; rail below a row
    sta screen+40*6,x
    sta screen+40*11,x
    sta screen+40*16,x
    dex
    bpl -

    lda #14
    sta $d020
    sta $d021
    lda #0
    sta $d022
    sta $d025
    lda #1
    sta $d023
    sta $d026
    lda #$18            ; screen $0400, characters $2000
    sta $d018
    lda #$1b
    sta $d011
    lda #$10
    sta $d016

    ldx #5
-   lda #pipe/64
    sta screen+$3f8,x
    lda #4
    sta $d027,x
    dex
    bpl -
    ldx #11
-   lda pipes,x
    sta $d000,x
    dex
    bpl -
    lda #%00100011      ; the right bend and the exit: X + 256
    sta $d010
    lda #$3f
    sta $d015
    sta $d017
    lda #0
    sta $d01b
    sta $d01c
    sta $d01d

    ldx #2
-   lda fine0,x
    sta fine,x
    lda third0,x
    sta third,x
    lda first0,x
    sta first,x
    stx row
    txa
    pha
    jsr draw_row
    pla
    tax
    dex
    bpl -

    lda #<irq
    sta $fffe
    lda #>irq
    sta $ffff
    lda #<rti_only
    sta $fffa
    lda #>rti_only
    sta $fffb
    lda #0
    sta split
    lda #200
    sta $d012
    lda #1
    sta $d01a
    sta $d019
    cli
-   jmp -

rti_only:
    rti

; four interrupts a frame: before each row its scroll, below the last row the movement
irq:
    pha
    txa
    pha
    tya
    pha
    lda #1
    sta $d019
    ldx split
    beq move
    lda fine-1,x
    ora #$10            ; multicolour, 38 columns
    sta $d016
    inx
    cpx #4
    bne +
    ldx #0
+   stx split
    lda lines,x
    sta $d012
    jmp leave

move:
    lda $d012
    sta m_start
    inc split
    lda lines+1
    sta $d012
    ldx #0
    jsr right
    ldx #2
    jsr right
    ldx #1              ; row 2: one pixel left
    dec fine,x
    bpl _time
    lda #7
    sta fine,x
    inc third,x
    lda third,x
    cmp #3
    bne +
    lda #0
    sta third,x
    inc first,x
+   jsr draw_row_x
_time:
    lda $d012
    sec
    sbc m_start
    cmp m_worst
    bcc leave
    sta m_worst
leave:
    pla
    tay
    pla
    tax
    pla
    rti
split:  .byte 0
lines:  .byte 200, 51+2*8+2, 51+7*8+2, 51+12*8+2     ; the splits fall into the rails

right:                  ; row X one pixel right
    inc fine,x
    lda fine,x
    cmp #8
    bne _done
    lda #0
    sta fine,x
    dec third,x
    bpl draw_row_x
    lda #2
    sta third,x
    inc first,x
    jmp draw_row_x
_done:
    rts

draw_row_x:
    stx row
draw_row:
    ldx row
    beq draw1
    dex
    beq draw2
    jmp draw3

; a row: characters by the third, colours by the ball. Rows 1 and 3: older balls to the right.
draw .macro top, step
    ldx row
    lda third,x
    sta phase
    ldy first,x
    ldx #0
_next:
    stx column
    ldx phase
    lda colours,y
    sty _y+1
    ldy column
    sta colram+40*\top,y
    sta colram+40*\top+40,y
    sta colram+40*\top+80,y
    lda chars,x
    sta screen+40*\top,y
    lda chars+3,x
    sta screen+40*\top+40,y
    lda chars+6,x
    sta screen+40*\top+80,y
_y: ldy #0
    inx
    cpx #3
    bne +
    ldx #0
    .if \step > 0
    iny
    .else
    dey
    .endif
+   stx phase
    ldx column
    inx
    cpx #40
    bne _next
    rts
.endmacro

draw1: .draw 3, -1
draw2: .draw 8, 1
draw3: .draw 13, -1

chars:  .byte 3, 4, 5, 6, 7, 8, 9, 10, 11
fine0:  .byte 0, 3, 5   ; different, so that the rows are drawn on different frames
third0: .byte 0, 0, 0
first0: .byte 60, 32, 30
;       X, Y of the pipes: right bend (2), left bend (2), entry, exit
pipes:  .byte 64, 70, 64, 102, 24, 110, 24, 142, 24, 66, 64, 150

        .align 256
colours:                ; multicolour characters: colour + 8
seed := 7
        .for i := 0, i < 256, i += 1
seed := (seed * 109 + 89) & $ffff
        .byte (2, 7, 6)[(seed >> 5) % 3] + 8
        .endfor

* = charset
        .fill 8, 0
        .byte 0, 0, 0, 0, 0, 0, $ff, $ff        ; 1
        .byte $ff, $ff, 0, 0, 0, 0, 0, 0        ; 2
        .binary "../build/charball.bin"         ; 3 to 11

* = pipe
        .byte $ff, $ff, $ff
        .fill 57, $ff
        .byte $ff, $ff, $ff
