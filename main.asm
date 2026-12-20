; ultimate-64-fireballs: a colour matching game for a small child.
; Stock C64, PAL or NTSC, joystick in port 2. Assembler: 64tass.
;
; A stream of balls runs through three rows, joined by pipes, one place (24 pixels) at a time. Left /
; right slides the row of colours, fire sends the middle one up. Balls of the same colour at the
; end of the stream pop.
;
; Memory map (VIC bank 0):
;   $0400  screen, $07f8 sprite pointers
;   $0801  BASIC stub, code, variables (must end below $2000)
;   $2000  character set: our own and the letters and digits in use (copied from the ROM at start)
;   $2800  sprites: 3 pairs (hires outline, multicolour fill), then single ones, then the balls
;          behind the glass of the bends
;   then   two screens, notes, the way of the balls, the pictures of the rows, play.asm, title.asm
;   $01 = $35: KERNAL and BASIC out, own vectors at $fffa-$ffff
;
; A ball in a row has only one sprite, its fine black outline; its fill is 3 x 3 multicolour
; characters. So 8 balls stand side by side. A row is moved by $d016 and its sprites (src/irq.asm).
; The balls at the bottom and the fired one are pairs of sprites.
; The main loop runs once per logic tick (50 Hz on PAL and NTSC): it shows what the last tick has
; prepared, then plays the next one.
;
; Names are case-insensitive: a constant and a label may not share one.

    .cpu "6502"
    .enc "game"
    .cdef " ?", 32
    .cdef "AZ", 1

SCREEN = $0400
COLOUR = $d800
CHARSET = $2000
SPRITES = $2800
SPRPTR = SPRITES / 64

    .weak
MEASURE = 0             ; -D MEASURE=1: time the ticks (tools/playtest.py --measure)
    .endweak

NCOL = 3                ; colours in play, up to 5 (src/play.asm: col_tab)

; frames of a ball: pairs (outline, + 1 the fill), then single sprites
F_NORMAL = SPRPTR
F_BLINK  = SPRPTR + 2
F_OPEN   = SPRPTR + 4
F_LOOK   = SPRPTR + 6   ; outline, looks aside
F_BURST  = SPRPTR + 7   ; four steps, fill only

; flags of an object
O_BIG   = $80           ; doubled in x and y
O_FRONT = $40           ; in front of the characters

    .include "build/const.inc"    ; the rows, see tools/gen_art.py

; joystick bits after read_joy (1 = pressed)
J_LEFT = 4
J_RIGHT = 8
J_FIRE = 16

; ---- zero page
    .virtual $02
zp_a     .word ?        ; pointers and scratch of the main program
zp_b     .word ?
zp_c     .word ?
t0       .byte ?
t1       .byte ?
t2       .byte ?
t3       .byte ?
t4       .byte ?
t5       .byte ?
zp_l0    .word ?        ; the picture of a row, see draw_row
zp_l1    .word ?
zp_l2    .word ?
zp_l3    .word ?
zp_l4    .word ?
col      .fill 10       ; colours of its balls, 8 and 9: of the pipes
snd_p    .fill 6        ; three sound pointers
ticks    .byte ?        ; logic ticks to run
fc       .byte ?        ; tick counter
ntsc     .byte ?
ntsc_n   .byte ?
seed     .word ?
joy      .byte ?
joy_new  .byte ?        ; newly pressed
state    .byte ?        ; 0 title, 1 play, 2 end of the game
restart  .byte ?        ; not 0: RUN/STOP + RESTORE was pressed
timer    .byte ?

; play
mode     .byte ?        ; EASY, MEDIUM, HARD: see src/play.asm
sel      .byte ?        ; chosen colour, the one in the middle
slide    .byte ?        ; how far the row of colours still has to move
slide_l  .byte ?        ; it moves 0: right, 1: left
want     .byte ?        ; fire pressed, not yet served
reload   .byte ?
front    .byte ?        ; index of the first ball in "ring"
refill   .byte ?        ; places at its end that need a new ball
fn       .byte ?        ; the place it is at or runs to, 0 to LAST
glide    .byte ?        ; units of 2 pixels left to there
pause    .byte ?        ; ticks to the next step
level    .byte ?        ; speed, index in "waits"
popped   .byte ?        ; balls popped since the last speed-up
hearts   .byte ?
pop_n    .byte ?        ; balls popping
pop_t    .byte ?
pop_lost .byte ?        ; they pop because a heart was lost
laugh    .byte ?
shot     .byte ?        ; 0 none, 1 up, 2 rolls back
ss       .word ?        ; its place on the path, in units
sh_row   .byte ?        ; its row, $ff: hidden in a bend
sh_x     .byte ?
sh_y     .byte ?
sh_bend  .byte ?        ; the bend it is in, $ff: none
sh_n     .byte ?        ; its place there
scol     .byte ?
sv       .byte ?        ; speed of a ball that rolls back
last_col .byte ?        ; stream generator
run_len  .byte ?

; a row being built (show)
b_row    .byte ?
b_place  .byte ?        ; units the balls have moved, 0 to 11
b_k      .byte ?        ; number of the ball in the stream
b_step   .byte ?
b_j      .byte ?
b_r      .byte ?
b_on     .byte ?
b_mc     .byte ?
b_pri    .byte ?
force    .byte ?        ; draw the rows in full
bend_p   .byte ?        ; place of the first ball in a bend, 0 to 11
bend_k   .byte ?        ; number of the ball at the left end of the first row

; interrupt
event    .byte ?        ; what the next interrupt does
irq_vec  .word ?
line_late .byte ?       ; see ev_ground
act_base .byte ?        ; the half of the tables on the screen
nxt_base .byte ?
nxt_ok   .byte ?
    .cerror * > $100, "zero page full"
    .endv

; ---- BASIC stub: 10 SYS2061
    * = $0801
    .word stub_end, 10
    .byte $9e
    .text "2061"
    .byte 0
stub_end:
    .word 0
    .cerror * != $080d, "start moved"

start:
    sei
    cld
    ldx #$ff
    txs
    lda #$7f            ; no CIA interrupts
    sta $dc0d
    sta $dd0d
    lda $dc0d
    lda $dd0d
    lda #0
    sta $d011           ; screen off
    sta $dc02           ; port A is input: joystick only
    tax
-   sta $02,x           ; clear zero page
    inx
    cpx #$fe
    bne -
    lda #$33            ; copy letters and digits from the character ROM
    sta $01
    ldx #rom_count-1
_letter:
    lda rom_codes,x
    asl                 ; 8 bytes each, codes below 64
    asl
    asl
    sta zp_a
    sta zp_b
    lda #0
    rol
    ora #$d0
    sta zp_a+1
    eor #$d0 ^ (CHARSET >> 8)
    sta zp_b+1
    ldy #7
-   lda (zp_a),y
    sta (zp_b),y
    dey
    bpl -
    dex
    bpl _letter
    ldx #7              ; a zero without the stroke: the letter O
-   lda CHARSET+15*8,x
    sta CHARSET+48*8,x
    dex
    bpl -
    lda #$35
    sta $01
    lda #<irq
    sta $fffe
    lda #>irq
    sta $ffff
    lda #<nmi
    sta $fffa
    lda #>nmi
    sta $fffb
    jsr detect_video
    jsr line_timer
    lda ntsc
    beq +
    lda #TOP_NTSC
    sta ev_line+2
+   jsr video_init
    jsr snd_init
    lda #$a7
    sta seed
    lda #$3c
    sta seed+1
    jsr title_init
    lda #FRAME_LINE
    sta $d012
    lda #$1b
    sta $d011
    lda #1
    sta $d01a
    asl $d019
    cli

main_loop:
    lda ticks
    beq main_loop
    dec ticks
tick_start:
    jsr commit          ; first: the beam is below the picture now
    .if MEASURE
    jsr m_shown
    .endif
    inc fc
    jsr read_joy
    jsr snd_tick
    jsr new_list        ; build the next list of objects
    lda restart
    beq +
    lda #0
    sta restart
    jsr title_init
    jmp tick_done
+   lda state
    beq _title
    cmp #1
    beq _play
    jsr over_tick
    jmp tick_done
_title:
    jsr title_tick
    jmp tick_done
_play:
    jsr play_tick
    .if MEASURE
    jsr m_take
    .endif
tick_done:
    inc nxt_ok
    jmp main_loop

    .if MEASURE
; worst play tick: raster lines / 2 from the frame interrupt to here; the same for the drawing of
; the rows; ticks that came late
m_worst: .byte 0
m_draw:  .byte 0
m_late:  .byte 0
m_skip:  .byte 0
m_row1:  .byte 0        ; the same for the first row alone
m_now:   .byte 0
m_take:
    lda state           ; not the tick that ends the game
    cmp #1
    bne +
    jsr m_line
    cmp m_worst
    bcc _in_time
    sta m_worst
_in_time:
    lda ticks
    beq +
    inc m_late
+   rts
m_shown:
    lda state
    cmp #1
    beq _playing
    rts
_playing:
    lda m_skip          ; not the first drawing of a game, nothing moves yet
    beq _count
    dec m_skip
    rts
_count:
    jsr m_line
    cmp m_draw
    bcc +
    sta m_draw
+   lda m_now
    cmp m_row1
    bcc +
    sta m_row1
+   rts
m_line:
    lda $d011
    and #$80
    asl                 ; C = line bit 8
    lda $d012
    ror
    sec
    sbc #FRAME_LINE / 2
    bcs +
    ldx ntsc
    beq _pal
    adc #131
    rts
_pal:
    adc #156
+   rts
    .endif

read_joy:
    lda joy
    eor #$ff
    sta t0
    lda $dc00
    eor #$ff
    and #$1f
    sta joy
    and t0
    sta joy_new
    rts

; next random byte in A (16 bit shift register); keeps X and Y
rnd:
    asl seed
    rol seed+1
    bcc +
    lda seed
    eor #$2d
    sta seed
+   lda seed
    eor seed+1
    rts

    .include "src/irq.asm"
    .include "src/gfx.asm"
    .include "src/sound.asm"
code_end:
    .cerror * > CHARSET, "code too long"

    * = CHARSET
    .include "build/chars.inc"
    * = SPRITES
    .include "build/sprites.inc"
    .cerror * > $4000, "the VIC does not see the last sprites"
    .include "build/map.inc"
    .include "build/notes.inc"
    .include "build/path.inc"
    .include "build/rows.inc"
    .include "src/play.asm"       ; no room for these two below the characters
    .include "src/title.asm"
