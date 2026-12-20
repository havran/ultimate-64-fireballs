; Sound: three voices, each plays a list of steps.
; A sound: attack/decay, sustain/release, then steps of (control, note, ticks);
; control 0 ends it, $ff starts the list again.

TRI   = $11
PULSE = $41
GAP   = $10             ; gate off

snd_init:
    ldx #$18
    lda #0
-   sta $d400,x
    dex
    bpl -
    ldx #2
-   ldy sid_at,x
    lda #8
    sta $d403,y         ; pulse width 50 %
    lda #0
    sta snd_on,x
    dex
    bpl -
    lda #15
    sta $d418
    rts

sid_at:  .byte 0, 7, 14
snd_on:  .byte 0, 0, 0
snd_t:   .byte 0, 0, 0
snd_tr:  .byte 0, 0, 0  ; transposition in half tones
snd_lo:  .byte 0, 0, 0
snd_hi:  .byte 0, 0, 0
play_tr: .byte 0

; play sound X
snd_play:
    lda #0
; play sound X, transposed by A; uses t3
snd_play_at:
    sta play_tr
    ldy snd_tab_v,x
    lda play_tr
    sta snd_tr,y
    lda snd_tab_lo,x
    sta snd_lo,y
    pha
    lda snd_tab_hi,x
    sta snd_hi,y
    sta t3
    lda #1
    sta snd_on,y
    sta snd_t,y
    ldx sid_at,y
    tya
    asl
    tay
    pla
    sta snd_p,y
    lda t3
    sta snd_p+1,y
    lda #0
    sta $d404,x
    rts

snd_tick:
    ldx #2
_voice:
    lda snd_on,x
    beq _skip
    dec snd_t,x
    beq _play
_skip:
    jmp _next
_play:
    txa
    asl
    tay
    lda snd_p,y
    sta zp_c
    lda snd_p+1,y
    sta zp_c+1
    cmp snd_hi,x        ; at the start: the envelope first
    bne _step
    lda zp_c
    cmp snd_lo,x
    bne _step
_begin:
    ldy #0
    lda (zp_c),y
    pha
    iny
    lda (zp_c),y
    ldy sid_at,x
    sta $d406,y
    pla
    sta $d405,y
    lda #2
    jsr _advance
_step:
    ldy #0
    lda (zp_c),y
    beq _end
    cmp #$ff
    bne _note
    lda snd_lo,x
    sta zp_c
    lda snd_hi,x
    sta zp_c+1
    jmp _begin
_note:
    sta t0              ; control
    iny
    lda (zp_c),y
    clc
    adc snd_tr,x
    sta t1              ; note
    iny
    lda (zp_c),y
    sta snd_t,x
    ldy t1
    lda note_lo,y
    sta t2
    lda note_hi,y
    ldy sid_at,x
    sta $d401,y
    lda t2
    sta $d400,y
    lda t0
    sta $d404,y
    lda #3
    jsr _advance
    txa
    asl
    tay
    lda zp_c
    sta snd_p,y
    lda zp_c+1
    sta snd_p+1,y
_next:
    dex
    bmi +
    jmp _voice
+   rts
_end:
    sta snd_on,x
    ldy sid_at,x
    lda #GAP
    sta $d404,y
    jmp _next
_advance:
    clc
    adc zp_c
    sta zp_c
    bcc +
    inc zp_c+1
+   rts

; ---- the sounds
S_MOVE = 0
S_SHOOT = 1
S_POP = 2
S_BOING = 3
S_STEP = 4
S_LOSE = 5
S_LEVEL = 6
S_TUNE = 7
S_END = 8
S_STICK = 9
snd_list = [d_move, d_shoot, d_pop, d_boing, d_step, d_lose, d_level, d_tune, d_end, d_stick]
snd_tab_lo: .byte <snd_list
snd_tab_hi: .byte >snd_list
snd_tab_v:  .byte 1, 1, 0, 1, 2, 2, 2, 2, 2, 1

d_move:  .byte $04, $00, TRI, 67, 2, TRI, 72, 2, 0
d_shoot: .byte $08, $a4
    .for n in range(50, 78, 4)
    .byte TRI, n, 1
    .next
    .byte 0
d_pop:   .byte $07, $00, PULSE, 60, 2, PULSE, 67, 2, PULSE, 72, 4, 0
d_boing: .byte $09, $a6, TRI, 58, 2, TRI, 46, 2, TRI, 54, 2, TRI, 43, 2
    .byte TRI, 50, 2, TRI, 40, 2, TRI, 46, 2, TRI, 38, 3, 0
d_stick: .byte $06, $00, PULSE, 36, 2, PULSE, 33, 4, 0
d_step:  .byte $04, $00, TRI, 36, 2, TRI, 31, 3, 0
d_lose:  .byte $09, $88, PULSE, 55, 8, PULSE, 51, 8, PULSE, 48, 8, PULSE, 43, 18, 0

; a list of notes of t ticks, with a short gap after each
notes .macro
    .for n in \1
    .byte TRI, n, \2 - 2, GAP, n, 2
    .next
    .endm

d_level: .byte $08, $a6
    #notes [60, 64, 67], 5
    #notes [72], 14
    .byte 0
d_end:   .byte $09, $a8
    #notes [67, 64, 67], 10
    #notes [72], 20
    #notes [71], 10
    #notes [72], 30
    .byte 0
; the title tune, our own
d_tune:  .byte $09, $a8
    #notes [60, 64, 67, 64, 65, 69, 67, 64, 62, 65, 69, 65, 67, 71, 67, 62], 12
    #notes [60, 64, 67, 72, 69, 72, 69, 65, 67, 65, 64, 62], 12
    #notes [60, 55, 48], 16
    .byte $ff
