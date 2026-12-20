; Raster interrupts: the sprites and the scroll of the three rows, the big objects, the 50 Hz tick.
;
; A frame in the game, by raster line:
;   245        the border is grass from here, level with the ground on the screen
;   250        frame part: the logic tick
;   TOP_LINE   the border is sky
;   per row    its 8 sprites (45), the scroll of the row (58), the scroll back to 0 (82)
;   per bend   between two rows sprites 4 to 7 are two balls behind the glass (84 to 104). They can
;              only stand at this one line: a sprite needs 21 lines before it can start again
;   180        the objects at the bottom: up to four pairs of sprites
; Without rows (title, end of the game) the objects are set up at TOP_LINE and that is all.
;
; The main loop fills the half of the tables that is not shown and "commit" turns to it.

FRAME_LINE = 250
TOP_PAL = 6             ; TOP_LINE: above the visible picture, but after the frame part
TOP_NTSC = 26
ROW_1 = 59              ; raster line of the top of the rows, also their sprites' line
ROW_2 = 107
ROW_3 = 155
LIST = 32               ; distance of the two halves
G_LINE = 24             ; line of the sprites in a bend, from the row above

; rows: index = half + 8 * row + sprite
    .align 256          ; indexing must not cross a page: ev_on and ev_off count cycles
z_x:    .fill 2*LIST, 0
z_p:    .fill 2*LIST, 0 ; frame
z_c:    .fill 2*LIST, 0 ; colour
z_ball: .fill 2*LIST, 0 ; colour RAM of the ball at this place, 0 = none
; bends: index = half + bend, two balls A and B: frames of the outline and the fill, fill colour
g_la:   .fill LIST+2, 0
g_fa:   .fill LIST+2, 0
g_lb:   .fill LIST+2, 0
g_fb:   .fill LIST+2, 0
g_ca:   .fill LIST+2, 0
g_cb:   .fill LIST+2, 0
g_on:   .fill LIST+2, 0 ; $d015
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
EVENTS = 13
LATEST = 24             ; cycles that ev_ground can make up for, even
GROUND = 245            ; raster line of the ground at the edges of the screen (gen_art.py: hills)
ev_line:
    .byte GROUND-3, FRAME_LINE, TOP_PAL
    .byte ROW_1-14, ROW_1-3, ROW_1+19
    .byte ROW_2-14, ROW_2-3, ROW_2+19
    .byte ROW_3-14, ROW_3-3, ROW_3+20
    .byte 180
ev_list = [ev_ground, ev_frame, ev_top, ev_row, ev_on, ev_off_1, ev_row_2, ev_on_2, ev_off_2, ev_row_3, ev_on_3, ev_off, ev_objects]
ev_lo:  .byte <ev_list
ev_hi:  .byte >ev_list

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

; The colour changes between two lines, where the border is not visible: these are only some 12 cycles.
; The loop that waits for a line ends up to 23 cycles late (its own 7, sprites); timer A, which counts
; the cycles of a line, tells how many, and the slide makes up for them.
ev_ground:
    lda #GROUND-2
    ldy #5
    .page
-   cmp $d012
    bcs -
    .endp
    lda $dc04           ; counts down
    sbc line_late       ; C = 0
    bcs +
    lda #0
+   cmp #LATEST
    bcc +
    lda #LATEST-1
+   eor #$ff
    adc #LATEST          ; C = 0
    sta _slide+1
    .page
_slide:                 ; C = 1
    bcs *+2             ; + 0 to LATEST-1: each step a cycle less
    .fill LATEST-2, $c9       ; cmp #$c9, or from an odd place the same
    .byte $c5, $ea      ; cmp $ea or nop
    .endp
    bit t0              ; three cycles: now the beam is behind the right border
    sty $d020
    jmp ev_next

ev_frame:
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
sprite .macro num               ; Y = half + 8 * row
    lda z_x+\num,y
    sta $d000+2*\num
    lda z_p+\num,y
    sta SCREEN+$3f8+\num
    lda z_c+\num,y
    sta $d027+\num
    .endm

ev_row:
    ldy act_base
    .for i in range(8)
    #sprite i
    .next
    lda #0
    sta $d017
    sta $d01d
    lda #ROW_1
    .for i in range(8)
    sta $d001+2*i
    .next
    lda z_on,y
    sta $d015
    lda z_mc,y
    sta $d01c
    lda z_pri,y
    sta $d01b
    jmp ev_next

; rows below a bend: sprites 4 to 7 are still on there. Their line may be set, the rest has to wait
row_after .macro row, line
    lda act_base
    ora #8*\row
    tay
    .for i in range(4)
    #sprite i
    .next
    lda #\line
    .for i in range(8)
    sta $d001+2*i
    .next
    ldy act_base
    .if \row == 2
    lda z_y,y
    sta $d00d
    sta $d00f
    .endif
    lda z_on+\row,y
    sta $d015
    lda z_mc+\row,y     ; sprites 0 to 3 now, the others still as in the bend
    and #$0f
    ora #$a0
    sta $d01c
    lda z_pri+\row,y
    and #$0f
    ora #$f0
    sta $d01b
    jmp ev_next
    .endm
ev_row_2: #row_after 1, ROW_2
ev_row_3: #row_after 2, ROW_3

; the scroll of the first row, changed in the right border of the line above it
ev_on:
    ldx act_base
    lda #ROW_1-2
    ldy z_fine,x
    jmp set_scroll
; back to 0 in the last line of the last row
ev_off:
    lda #ROW_3+22
    ldy #$18
; Y to $d016 at the end of line A + 1
set_scroll:
    .page               ; a branch to another page would take a cycle more
    cmp $d012
    bcs set_scroll
    ldx #9
-   dex
    bne -
    .endp
    nop
    sty $d016
    jmp ev_next

; The other rows: in the two lines between the balls of the bend and the row the rest of sprites 4 to
; 7 changes. The last two take the 48 cycles that set_scroll waits. $d01c and $d01b come last, in the
; first line of the balls but left of sprites 4 and 5; for the fired ball, 6 and 7, they are the same.
on_after .macro row, line
    lda act_base
    ora #8*\row
    tay
    ldx act_base
    lda z_fine+\row,x
    tax
-   lda $d012
    cmp #\line-2
    bcc -
    #sprite 4
    #sprite 5
    lda #\line-2
    .page
-   cmp $d012
    bcs -
    .endp
    #sprite 6
    #sprite 7
    stx $d016
    ldx act_base
    lda z_mc+\row,x
    sta $d01c
    lda z_pri+\row,x
    sta $d01b
    jmp ev_next
    .endm
ev_on_2: #on_after 1, ROW_2
ev_on_3: #on_after 2, ROW_3

; the end of a row with a bend below it: the scroll back to 0, sprites 4 to 7 for the bend. Their
; lines may be set while the row's balls are still drawn, the rest after their last line
off_bend .macro bend, line, place
    ldx act_base
    lda #\line+G_LINE
    .for i in range(4, 8)
    sta $d001+2*i
    .next
    lda g_on+\bend,x
    sta $d015
    ldy #$18
-   lda $d012
    cmp #\line+22
    bcc -
    lda #\place
    .for i in range(4, 8)
    sta $d000+2*i
    .next
    lda #$f0            ; behind the rims of the glass
    sta $d01b
    lda #$a0
    sta $d01c
    lda #0
    sta $d02b
    sta $d02d
    lda #\line+22
    .page
-   cmp $d012
    bcs -
    .endp
    lda g_la+\bend,x
    sta SCREEN+$3f8+4
    lda g_fa+\bend,x
    sta SCREEN+$3f8+5
    lda g_lb+\bend,x
    sta SCREEN+$3f8+6
    lda g_fb+\bend,x
    sta SCREEN+$3f8+7
    lda g_ca+\bend,x
    sta $d02c
    lda g_cb+\bend,x
    sta $d02e
    sty $d016
    jmp ev_next
    .endm
ev_off_1: #off_bend 0, ROW_1, GLASS_R
ev_off_2: #off_bend 1, ROW_2, GLASS_L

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

; Show the half that is ready. Runs right after the frame part, when the beam is below the rows. Their
; characters are drawn from the first row on, each before the beam comes to it.
commit:
    lda nxt_ok
    bne +
    rts
+   lda #0
    sta nxt_ok
    ldx nxt_base
    stx act_base
    lda z_play,x
    bne +
    rts
+   jsr draw_1
    .if MEASURE
    jsr m_line
    sta m_now
    .endif
    jsr draw_2
    jmp draw_3

; the pictures of a row at its 12 places, 5 * COLS bytes each: three lines of characters, whose
; ball is in the column, the characters without a ball
LAY = 5 * COLS
lo_1:   .byte <(look_1 + range(12) * LAY)
hi_1:   .byte >(look_1 + range(12) * LAY)
lo_2:   .byte <(look_2 + range(12) * LAY)
hi_2:   .byte >(look_2 + range(12) * LAY)
lo_3:   .byte <(look_3 + range(12) * LAY)
hi_3:   .byte >(look_3 + range(12) * LAY)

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

draw_1: #draw_row 0, 1, lo_1, hi_1, 13, 12, 24
draw_2: #draw_row 1, 7, lo_2, hi_2, 12, 12, 24
draw_3: #draw_row 2, 13, lo_3, hi_3, 12, 12, 21

; At the start, screen and interrupts off: timer A runs in step with the lines. Finds the value it has
; after the wait for a line at best, less LATEST: line_late.
line_timer:
    ldx #62
    lda ntsc
    beq +
    ldx #64
+   stx $dc04
    lda #0
    sta $dc05
    sta line_late
    lda $d012
-   cmp $d012
    beq -
    ldx #5              ; not near 0 where the next lines begin
-   dex
    bne -
    lda #$11
    sta $dc0e
    ldx #0              ; 256 lines, the wait ends at all possible cycles
_line:
    lda $d012
    .page
-   cmp $d012
    beq -
    .endp
    lda $dc04
    cmp line_late
    bcc +
    sta line_late
+   txa
    and #7
    tay
-   dey
    bpl -
    inx
    bne _line
    lda line_late
    sec
    sbc #LATEST
    sta line_late
    rts

; RESTORE: with RUN/STOP held the main loop goes back to the title
nmi:
    pha
    lda #$80            ; select the row of RUN/STOP, the joystick's lines stay inputs
    sta $dc02
    lda #$7f
    sta $dc00
    lda $dc01
    bmi +               ; not pressed
    sta restart
+   lda #0
    sta $dc02
    pla
    rti
