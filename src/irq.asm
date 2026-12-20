; Raster interrupt: the sprite multiplexer and the 50 Hz logic tick.
; Frame part at line 250 (below the last sprite line that matters): turns to the list the main
; loop has built and sets up its first four objects. Then one interrupt per further object n, on
; the line below object n-4. In the tube ball n is only about 8 lines below ball n-1, so this has
; to be quick. The border is grass below the picture and sky from TOP_LINE.

FRAME_LINE = 250
TOP_PAL = 6             ; TOP_LINE: above the visible picture, but after the frame part
TOP_NTSC = 26
TOP_PART = $80          ; value of mux_n

; two lists of objects, at 0 and LIST; the main loop builds the one that is not shown
LIST = 32
obj_x:  .fill 2*LIST, 0
obj_y:  .fill 2*LIST, 0
obj_p:  .fill 2*LIST, 0 ; frame
obj_c:  .fill 2*LIST, 0 ; fill colour (low nibble)
obj_o:  .fill 2*LIST, 0 ; outline colour
obj_f:  .fill 2*LIST, 0 ; flags
obj_l:  .fill 2*LIST, 0 ; first line below the object

; sprites of a pair
pair_on:  .byte $03, $0c, $30, $c0
pair_off: .byte $fc, $f3, $cf, $3f

nmi:
    rti

irq:
    pha
    txa
    pha
    tya
    pha
    asl $d019
    ldx mux_n
    beq irq_frame
    bmi irq_top
irq_object:
    jsr set_object
    inx                 ; the next object
    cpx act_n
    bcs irq_last
    lda $d012
    clc
    adc #1
    cmp obj_l-4,x
    bcs irq_object      ; already there
    lda obj_l-4,x
    sta $d012
    stx mux_n
    jmp irq_exit
irq_last:
    lda #FRAME_LINE
    sta $d012
    lda #0
    sta mux_n
irq_exit:
    pla
    tay
    pla
    tax
    pla
    rti

irq_top:
    lda #14
    sta $d020
    lda act_base
    ora #4
    tax
    cpx act_n
    bcs irq_last
    lda obj_l-4,x       ; far below this line
    sta $d012
    stx mux_n
    jmp irq_exit

irq_frame:
    lda #5
    sta $d020
    lda nxt_ok
    beq _same
    lda #0
    sta nxt_ok
    lda nxt_base
    sta act_base
    lda nxt_n
    sta act_n
_same:
    lda act_base
    ora #3
    tax
_first:
    cpx act_n
    bcs _hide
    jsr set_object
    jmp _next
_hide:
    txa
    and #3
    asl
    asl
    tay
    lda #0              ; line 0 is never visible
    sta $d001,y
    sta $d003,y
_next:
    dex
    txa
    and #3
    cmp #3
    bne _first
    ; the logic tick
    lda ntsc
    beq _tick
    dec ntsc_n
    bne _tick
    lda #6              ; NTSC: every 6th frame without a tick
    sta ntsc_n
    bne _ticked
_tick:
    inc ticks
_ticked:
    lda #TOP_PAL
    ldx ntsc
    beq +
    lda #TOP_NTSC
+   sta $d012
    lda #TOP_PART
    sta mux_n
    jmp irq_exit

; set up the sprites of object X; keeps X. One copy of the code for every pair.
set_object:
    txa
    and #3
    asl
    ora #<pair_code
    sta _jump+1
_jump:
    jmp (pair_code)
    .align 8
pair_code:
    .word pair_0, pair_1, pair_2, pair_3

set_pair .macro pair
    lda obj_y,x
    sta $d001 + 4*\pair
    sta $d003 + 4*\pair
    lda obj_x,x
    sta $d000 + 4*\pair
    sta $d002 + 4*\pair
    lda obj_p,x
    sta SCREEN + $3f8 + 2*\pair
    ora #1
    sta SCREEN + $3f9 + 2*\pair
    lda obj_c,x
    sta $d028 + 2*\pair
    lda obj_o,x
    sta $d027 + 2*\pair
    ldy #\pair
    lda obj_f,x
    ora v_special
    beq +
    jmp set_flags
+   rts
    .endm

pair_0: #set_pair 0
pair_1: #set_pair 1
; size and priority of pair Y; v_special = 0 while all pairs are small and behind
set_flags:
    lda obj_f,x
    bmi _big
    lda v_exp
    and pair_off,y
    jmp _size
_big:
    lda v_exp
    ora pair_on,y
_size:
    sta v_exp
    sta $d017
    sta $d01d
    lda obj_f,x
    and #O_FRONT
    beq _behind
    lda v_pri
    and pair_off,y
    jmp _priority
_behind:
    lda v_pri
    ora pair_on,y
_priority:
    sta v_pri
    sta $d01b
    eor #$ff
    ora v_exp
    sta v_special
    rts
pair_2: #set_pair 2
pair_3: #set_pair 3

; start the next list, in the half that is not shown
new_list:
    lda #0
    sta nxt_ok          ; from here the interrupt does not change act_base
    lda act_base
    eor #LIST
    sta nxt_base
    sta nxt_n
    rts

; append an object to the list: t0 = x, t1 = y, t2 = frame, A = colours, X = flags
add_object:
    ldy nxt_n
    sta obj_c,y
    lsr
    lsr
    lsr
    lsr
    sta obj_o,y
    txa
    sta obj_f,y
    asl                 ; C = O_BIG
    lda #22
    bcc +
    lda #42             ; with C: 43
+   adc t1
    sta obj_l,y
    lda t0
    sta obj_x,y
    lda t1
    sta obj_y,y
    lda t2
    sta obj_p,y
    inc nxt_n
    rts
