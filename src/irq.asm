; Raster interrupts: the sprites and the scroll of the three rows, the big objects, the 50 Hz tick.
;
; A frame in the game, by raster line:
;   250        frame part: the logic tick; the border is grass from here
;   TOP_LINE   the border is sky
;   per row    its 8 sprites (61), the scroll of the row (74), the scroll back to 0 (98)
;   180        the objects at the bottom: up to four pairs of sprites
; Without rows (title, end of the game) the objects are set up at TOP_LINE and that is all.
;
; The main loop fills the half of the tables that is not shown and "commit" turns to it.

FRAME_LINE = 250
TOP_PAL = 6             ; TOP_LINE: above the visible picture, but after the frame part
TOP_NTSC = 26
ROW_1 = 75              ; raster line of the top of the rows, also their sprites' line
ROW_2 = 115
ROW_3 = 155
LIST = 32               ; distance of the two halves

; rows: index = half + 8 * row + sprite
z_x:    .fill 2*LIST, 0
z_p:    .fill 2*LIST, 0 ; frame
z_c:    .fill 2*LIST, 0 ; colour
z_ball: .fill 2*LIST, 0 ; colour RAM of the ball at this place, 0 = none
; rows: index = half + row
z_on:   .fill LIST+4, 0 ; $d015
z_mc:   .fill LIST+4, 0 ; $d01c
z_pri:  .fill LIST+4, 0 ; $d01b
z_fine: .fill LIST+4, 0 ; $d016
z_place: .fill LIST+4, 0 ; 0 to 11, how far the balls have moved
z_upd:  .fill LIST+4, 0 ; what commit has to draw: 0 nothing, 2 all, or 1 the ends + 4 one ball
z_from: .fill LIST+4, 0 ; first column of that ball
; index = half
z_play: .fill LIST+1, 0 ; 1: there are rows
z_y:    .fill LIST+1, 0 ; line of sprites 6 and 7 of the last row: the fired ball
; objects: index = half + number, four pairs of sprites
o_x:    .fill LIST+4, 0
o_y:    .fill LIST+4, 0
o_p:    .fill LIST+4, 0 ; frame of the outline, + 1 the fill
o_c:    .fill LIST+4, 0 ; fill colour (low nibble)
o_o:    .fill LIST+4, 0 ; outline colour
; index = half
o_n:    .fill LIST+1, 0
o_on:   .fill LIST+1, 0 ; $d015
o_size:  .fill LIST+1, 0 ; $d017, $d01d
o_pri:  .fill LIST+1, 0 ; $d01b

pair_on: .byte $03, $0c, $30, $c0

; the interrupts of a frame
EVENTS = 12
ev_line:
    .byte FRAME_LINE, TOP_PAL
    .byte ROW_1-14, ROW_1-3, ROW_1+20
    .byte ROW_2-14, ROW_2-3, ROW_2+20
    .byte ROW_3-14, ROW_3-3, ROW_3+20
    .byte 180
ev_list = [ev_frame, ev_top, ev_row, ev_on, ev_off, ev_row, ev_on, ev_off, ev_row, ev_on, ev_off, ev_objects]
ev_lo:  .byte <ev_list
ev_hi:  .byte >ev_list
ev_row_n: .byte 0, 0, 0, 0, 0, 1, 1, 1, 2, 2, 2
row_line: .byte ROW_1, ROW_2, ROW_3

nmi:
    rti

irq:
    pha
    txa
    pha
    tya
    pha
    asl $d019
    ldx event
    lda ev_lo,x
    sta irq_vec
    lda ev_hi,x
    sta irq_vec+1
    jmp (irq_vec)
ev_next:
    ldx event
    inx
    cpx #EVENTS
    bcc ev_set
ev_first:
    ldx #0
ev_set:
    stx event
    lda ev_line,x
    sta $d012
    pla
    tay
    pla
    tax
    pla
    rti

ev_frame:
    lda #5
    sta $d020
    lda ntsc
    beq _tick
    dec ntsc_n
    bne _tick
    lda #6              ; NTSC: every 6th frame without a tick
    sta ntsc_n
    bne ev_next
_tick:
    inc ticks
    jmp ev_next

ev_top:
    lda #14
    sta $d020
    ldy act_base
    lda z_play,y
    bne ev_next
    jsr set_objects
    jmp ev_first

; the sprites of a row: the outlines of its balls, the bursts, the fired ball
ev_row:
    lda ev_row_n,x
    tax
    asl
    asl
    asl
    ora act_base
    tay
    .for i in range(8)
    lda z_x+i,y
    sta $d000+2*i
    lda z_p+i,y
    sta SCREEN+$3f8+i
    lda z_c+i,y
    sta $d027+i
    .next
    lda #0
    sta $d017
    sta $d01d
    lda row_line,x
    .for i in range(8)
    sta $d001+2*i
    .next
    ldy act_base
    cpx #2
    bne +
    lda z_y,y
    sta $d00d
    sta $d00f
+   txa
    ora act_base
    tax
    lda z_on,x
    sta $d015
    lda z_mc,x
    sta $d01c
    lda z_pri,x
    sta $d01b
    jmp ev_next

; the scroll of a row, changed in the right border of the line above it
ev_on:
    ldy ev_row_n,x
    tya
    ora act_base
    tax
    lda row_line,y
    sec
    sbc #2
    ldy z_fine,x
    jmp set_scroll
; back to 0 in the last line of the row
ev_off:
    ldy ev_row_n,x
    lda row_line,y
    clc
    adc #22
    ldy #$18
; Y to $d016 at the end of line A + 1
set_scroll:
    cmp $d012
    bcs set_scroll
    ldx #9
-   dex
    bne -
    nop
    sty $d016
    jmp ev_next

ev_objects:
    ldy act_base
    jsr set_objects
    jmp ev_next

; the objects of half Y. A pair that is not used is left alone: it may be the fired ball
set_objects:
    .for i in range(4)
    lda o_n,y
    cmp #i+1
    bcs +
    jmp _done
+   lda o_x+i,y
    sta $d000+4*i
    sta $d002+4*i
    lda o_y+i,y
    sta $d001+4*i
    sta $d003+4*i
    lda o_p+i,y
    sta SCREEN+$3f8+2*i
    ora #1
    sta SCREEN+$3f9+2*i
    lda o_c+i,y
    sta $d028+2*i
    lda o_o+i,y
    sta $d027+2*i
    .next
_done:
    lda o_size,y
    sta $d017
    sta $d01d
    lda o_pri,y
    sta $d01b
    lda #$aa
    sta $d01c
    lda o_on,y
    sta $d015
    rts

; ---- the main program's side

; start the next half
new_list:
    lda act_base
    eor #LIST
    sta nxt_base
    tay
    lda #0
    sta z_play,y
    sta o_n,y
    sta o_on,y
    sta o_size,y
    sta o_pri,y
    rts

; append an object: t0 = x, t1 = y, t2 = frame, A = colours, X = flags
add_object:
    sta t4
    ldy nxt_base
    stx t5
    ldx o_n,y
    lda pair_on,x
    ora o_on,y
    sta o_on,y
    bit t5
    bpl +               ; O_BIG
    lda pair_on,x
    ora o_size,y
    sta o_size,y
+   bvs +               ; O_FRONT
    lda pair_on,x
    ora o_pri,y
    sta o_pri,y
+   txa
    clc
    adc #1
    sta o_n,y
    txa
    ora nxt_base
    tay
    lda t4
    sta o_c,y
    lsr
    lsr
    lsr
    lsr
    sta o_o,y
    lda t0
    sta o_x,y
    lda t1
    sta o_y,y
    lda t2
    sta o_p,y
    rts

; Show the half that is ready. Runs right after the frame part: the rows' characters have to be
; drawn before the beam is at the first row, some 80 lines later on NTSC.
commit:
    lda nxt_ok
    bne +
    rts
+   ldx nxt_base
    lda z_play,x
    beq _turn
    jsr draw_1
    jsr draw_2
    jsr draw_3
_turn:
    lda nxt_base
    sta act_base
    lda #0
    sta nxt_ok
    rts

; the pictures of a row at its 12 places, 5 * COLS bytes each: three lines of characters, whose
; ball is in the column, the characters without a ball
LAY = 5 * COLS
lay_lo: .byte <(row_window + range(12) * LAY)
lay_hi: .byte >(row_window + range(12) * LAY)
end_lo: .byte <(row_end + range(12) * LAY)
end_hi: .byte >(row_end + range(12) * LAY)

; zp_l0 to zp_l4 = the five parts of the picture that begins at A (low), X (high)
set_lay:
    sta zp_l0
    stx zp_l0+1
    .for i in range(4)
    clc
    adc #COLS
    sta zp_l0+2*i+2
    bcc +
    inx
+   stx zp_l0+2*i+3
    .next
    rts

; row: number, first character row, its table, colours of the pipes, first column at the right end
draw_row .macro row, top, lo, hi, pipe_l, pipe_r, edge
    ldx nxt_base
    ldy z_upd+\row,x
    bne +
    rts
+   sty t1
    lda z_from+\row,x
    sta t0
    ldy z_place+\row,x
    lda \hi,y
    tax
    lda \lo,y
    jsr set_lay
    lda #\pipe_l
    sta col+8
    lda #\pipe_r
    sta col+9
    ldy nxt_base
    .for i in range(8)
    lda z_ball+8*\row+i,y
    sta col+i
    .next
    ldy #COLS-1
    lsr t1
    lda t1
    and #1
    bne _all
    php                 ; C = 1: the ends
    lda t1
    beq +
    ldy t0              ; one ball
    iny
    iny
    jsr _draw
+   plp
    bcs +
    rts
+   lda #\edge
    sta t0
    ldy #\edge+3
    jsr _draw
    ldy #4
_all:
    lda #0
    sta t0
_draw:
    lda (zp_l3),y       ; whose column is it?
    tax
    lda col,x
    beq _empty
    sta COLOUR+40*\top,y
    sta COLOUR+40*\top+40,y
    sta COLOUR+40*\top+80,y
    lda (zp_l0),y
    sta SCREEN+40*\top,y
    lda (zp_l1),y
    sta SCREEN+40*\top+40,y
    lda (zp_l2),y
    sta SCREEN+40*\top+80,y
    dey
    bmi _done
    cpy t0
    bcs _draw
_done:
    rts
_empty:
    lda #9              ; a rim alone: multicolour
    sta COLOUR+40*\top,y
    sta COLOUR+40*\top+40,y
    sta COLOUR+40*\top+80,y
    lda (zp_l4),y
    sta SCREEN+40*\top,y
    sta SCREEN+40*\top+40,y
    sta SCREEN+40*\top+80,y
    dey
    bmi _done
    cpy t0
    bcs _draw
    rts
    .endm

draw_1: #draw_row 0, 3, lay_lo, lay_hi, 13, 12, 24
draw_2: #draw_row 1, 8, lay_lo, lay_hi, 12, 12, 24
draw_3: #draw_row 2, 13, end_lo, end_hi, 12, 12, 21
