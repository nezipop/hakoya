; =============================================================
;  HAKOYA (ハコヤ) - box pushing puzzle for SHARP MZ-80K
;  Z80 machine language / monitor SP-1002
;  assemble: pasmo hakoya.asm hakoya.bin   (build.py makes .mzt)
; =============================================================

        ORG     1200H

; ---- monitor SP-1002 entries ----
MONIT   EQU     0000H           ; cold start (return to monitor)
GETKY   EQU     001BH           ; key code (ASCII) -> A, 0 = no key
MELDY   EQU     0030H           ; play music string at DE (end 0DH)

VRAM    EQU     0D000H          ; 40 x 25 text VRAM
COLS    EQU     40

; ---- display codes (change here if your font differs) ----
C_SP    EQU     00H             ; floor / space
; parts of the 3x3 characters
D_FB    EQU     43H             ; full block
D_UH    EQU     7AH             ; upper half block
D_LH    EQU     3AH             ; lower half block
D_RH    EQU     3BH             ; right half block
D_X     EQU     6DH             ; diagonal cross
D_DOT   EQU     47H             ; black circle
D_CIR   EQU     48H             ; white circle
D_SL    EQU     76H             ; diagonal /
D_BS    EQU     77H             ; diagonal \
D_TL    EQU     5CH             ; corner (top-left)
D_TR    EQU     5DH             ; corner (top-right)
D_BL    EQU     1CH             ; corner (bottom-left)
D_BR    EQU     1DH             ; corner (bottom-right)
MW      EQU     16              ; map row stride
MAPSZ   EQU     MW*8

; ---- map cell flags ----
F_WALL  EQU     1
F_GOAL  EQU     2
F_BOX   EQU     4

; =============================================================
START:  LD      SP,STACK
TITLE:  CALL    CLS
        LD      HL,TTLMSG
        CALL    PRTLST
        LD      HL,TTLSPR
        CALL    SPRLST
TSEL:   LD      HL,VRAM+10*COLS+5       ; title character waves
        CALL    WAITA
        LD      C,0                     ; course select 1/2/3 (space = 1)
        CP      ' '
        JR      Z,TSET
        CP      '1'
        JR      Z,TSET
        LD      C,10
        CP      '2'
        JR      Z,TSET
        LD      C,20
        CP      '3'
        JR      NZ,TSEL
TSET:   LD      A,C
        LD      (STAGE),A

NEWSTG: CALL    LOADLV
MAIN:   CALL    STATUS
        LD      A,(REMAIN)
        OR      A
        JP      Z,CLEAR
        CALL    WAITI           ; wait key, hero idles
        ; look up key in table
        LD      HL,KEYTBL
KLOOP:  LD      C,A
        LD      A,(HL)
        OR      A
        JR      Z,MAIN          ; unknown key
        CP      C
        INC     HL
        LD      A,(HL)          ; action
        INC     HL
        JR      Z,KHIT
        LD      A,C
        JR      KLOOP
KHIT:   CP      4
        JR      C,KMOVE
        CP      4
        JR      Z,KUNDO
        CP      5
        JR      Z,NEWSTG        ; retry
        CP      6
        JR      Z,KNEXT
        CP      7
        JR      Z,KPREV
        JP      TITLE           ; 8 = quit to title
KMOVE:  CALL    MOVE
        JR      MAIN
KUNDO:  CALL    UNDO
        JR      MAIN
KNEXT:  LD      A,(STAGE)
        INC     A
        CP      NUMLV
        JR      C,KSET
        XOR     A
KSET:   LD      (STAGE),A
        JR      NEWSTG
KPREV:  LD      A,(STAGE)
        SUB     1
        JR      NC,KSET
        LD      A,NUMLV-1
        JR      KSET

; ---- stage clear ----
CLEAR:  CALL    CELEB           ; boxes sparkle, hero cheers
        CALL    BANNER          ; window opens
        LD      HL,CLRMSG
        CALL    PRTLST
        LD      HL,(MOVES)
        LD      DE,VRAM+13*COLS+21
        LD      B,4
        CALL    PRTNUM
        LD      DE,TUNE
        CALL    MELDY
        LD      HL,KEYMSG
        CALL    PRTLST
        CALL    WAITK
        LD      A,(STAGE)
        INC     A
        CP      NUMLV
        JR      NC,ALLCLR
        LD      (STAGE),A
        CP      10                      ; end of a course?
        JR      Z,CRSCLR
        CP      20
        JP      NZ,NEWSTG
CRSCLR: CALL    CLS
        LD      HL,CRSMSG
        CALL    PRTLST
        CALL    COURSE                  ; HL = name of next course
        LD      DE,VRAM+18*COLS+15
        LD      BC,6
        LDIR
        DEC     A                       ; name of finished course
        CALL    CRSNAM
        LD      DE,VRAM+8*COLS+10
        LD      BC,6
        LDIR
        LD      HL,ENDSPR
        CALL    SPRLST
        LD      DE,TUNE
        CALL    MELDY
        LD      HL,VRAM+13*COLS+10
        CALL    WAITA
        JP      NEWSTG
ALLCLR: CALL    CLS
        LD      HL,ENDMSG
        CALL    PRTLST
        LD      HL,ENDSPR
        CALL    SPRLST
        LD      DE,TUNE2
        CALL    MELDY
        LD      HL,VRAM+13*COLS+10
        CALL    WAITA
        JP      TITLE

; =============================================================
; MOVE : A = direction (0 up,1 down,2 left,3 right)
MOVE:   LD      (DIR),A
        LD      (FACE),A
        CALL    GETDLT          ; DE = delta
        LD      (DELTA),DE
        LD      HL,(PPOS)
        ADD     HL,DE           ; HL = next position
        PUSH    HL
        CALL    CELLAD          ; BC = MAP+HL
        LD      A,(BC)
        POP     HL
        BIT     0,A             ; wall?
        JR      NZ,MVBLK
        BIT     2,A             ; box?
        LD      A,0
        JR      Z,MVGO
        ; push the box from HL to HL+DE
        PUSH    HL
        ADD     HL,DE
        PUSH    HL
        CALL    CELLAD
        LD      A,(BC)
        AND     F_WALL+F_BOX
        POP     HL              ; HL = box destination
        JR      Z,MVPUSH
        POP     HL
MVBLK:  XOR     A               ; blocked: just turn to face it
        LD      (POSE),A
        CALL    SETREST
        LD      HL,(PPOS)
        JP      DRAWC
MVPUSH: CALL    BOXON
        POP     HL              ; HL = old box position
        CALL    BOXOFF
        LD      A,80H
MVGO:   ; HL = new player position, A = push flag
        LD      (PUSHF),A
        PUSH    HL
        LD      C,A
        LD      A,(DIR)
        OR      C
        CALL    RECUND
        LD      HL,(PPOS)
        LD      (OLDP),HL
        POP     DE
        LD      (PPOS),DE
        CALL    ANIM            ; slide animation
        LD      HL,(MOVES)
        INC     HL
        LD      (MOVES),HL
        RET

; ---- UNDO ----
UNDO:   LD      A,(UNDON)
        OR      A
        RET     Z
        PUSH    AF
        XOR     A
        LD      (POSE),A
        CALL    SETREST
        POP     AF
        DEC     A
        LD      (UNDON),A
        LD      A,(UNDOI)
        DEC     A
        LD      (UNDOI),A
        LD      L,A
        LD      H,0
        LD      DE,UNDBUF
        ADD     HL,DE
        LD      A,(HL)
        LD      (DIR),A
        AND     3
        CALL    GETDLT          ; DE = delta
        LD      A,(DIR)
        BIT     7,A
        JR      Z,UNMAN
        LD      HL,(PPOS)
        PUSH    HL
        ADD     HL,DE
        CALL    BOXOFF          ; remove box at P+d
        CALL    DRAWC
        POP     HL
        CALL    BOXON           ; put box at P
UNMAN:  LD      HL,(PPOS)
        PUSH    HL
        OR      A
        SBC     HL,DE
        LD      (PPOS),HL
        POP     HL
        CALL    DRAWC           ; old player cell
        LD      HL,(PPOS)
        CALL    DRAWC
        LD      HL,(MOVES)
        DEC     HL
        LD      (MOVES),HL
        RET

; record undo byte in A (ring buffer of 256)
RECUND: PUSH    AF
        LD      A,(UNDOI)
        LD      L,A
        INC     A
        LD      (UNDOI),A
        LD      H,0
        LD      DE,UNDBUF
        ADD     HL,DE
        POP     AF
        LD      (HL),A
        LD      A,(UNDON)
        CP      255
        RET     Z
        INC     A
        LD      (UNDON),A
        RET

; A = dir -> DE = delta
GETDLT: ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,DLTTBL
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)
        RET

; HL = offset -> BC = MAP + HL (HL kept)
CELLAD: PUSH    HL
        LD      BC,MAP
        ADD     HL,BC
        LD      B,H
        LD      C,L
        POP     HL
        RET

; put box at HL (keeps HL, DE)
BOXON:  CALL    CELLAD
        LD      A,(BC)
        OR      F_BOX
        LD      (BC),A
        BIT     1,A
        RET     NZ              ; on goal: remain unchanged
        LD      A,(REMAIN)
        INC     A
        LD      (REMAIN),A
        RET
; remove box at HL (keeps HL, DE)
BOXOFF: CALL    CELLAD
        LD      A,(BC)
        AND     0FFH-F_BOX
        LD      (BC),A
        BIT     1,A
        RET     NZ
        LD      A,(REMAIN)
        DEC     A
        LD      (REMAIN),A
        RET

; draw cell at offset HL as a 3x3 sprite (keeps HL, DE, BC)
DRAWC:  PUSH    HL
        PUSH    DE
        PUSH    BC
        CALL    CELLAD
        LD      A,(BC)
        AND     7
        LD      E,A
        PUSH    HL
        LD      BC,(PPOS)
        OR      A
        SBC     HL,BC
        POP     HL
        JR      NZ,DC1
        SET     3,E             ; player is here
DC1:    LD      D,0
        PUSH    HL
        LD      HL,SPRTBL
        ADD     HL,DE
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)          ; DE = sprite data
        POP     HL
        CALL    SCRAD
DC3:    CALL    SPRPUT
        POP     BC
        POP     DE
        POP     HL
        RET

; HL = map offset -> HL = VRAM address (VBASE + y*120 + x*3)
SCRAD:  LD      A,L
        AND     0FH
        LD      C,A
        ADD     A,A
        ADD     A,C
        LD      C,A
        LD      B,0
        LD      A,L
        RRCA
        RRCA
        RRCA
        RRCA
        AND     0FH
        LD      HL,(VBASE)
        ADD     HL,BC
        LD      BC,COLS*3
        OR      A
SC1:    RET     Z
        ADD     HL,BC
        DEC     A
        JR      SC1

; put 3x3 sprite DE at VRAM address HL
SPRPUT: LD      A,3
SP1:    EX      DE,HL
        LD      BC,3
        LDIR
        EX      DE,HL
        LD      BC,COLS-3
        ADD     HL,BC
        DEC     A
        JR      NZ,SP1
        RET

; sprite list: {DW vram addr, DW sprite} ... DW 0
SPRLST: LD      E,(HL)
        INC     HL
        LD      D,(HL)
        INC     HL
        LD      A,D
        OR      E
        RET     Z
        PUSH    DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)
        INC     HL
        EX      (SP),HL         ; HL = vram, stack = list ptr
        CALL    SPRPUT
        POP     HL
        JR      SPRLST

; =============================================================
; LOADLV : build map of stage (STAGE) and draw it
LOADLV: LD      HL,MAP          ; clear map
        LD      DE,MAP+1
        LD      BC,MAPSZ-1
        LD      (HL),0
        LDIR
        XOR     A
        LD      (REMAIN),A
        LD      (UNDON),A
        LD      (UNDOI),A
        LD      H,A
        LD      L,A
        LD      (MOVES),HL
        LD      A,(STAGE)       ; HL = level data
        ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,LVTBL
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)
        EX      DE,HL
        LD      A,(HL)          ; width
        LD      (LW),A
        INC     HL
        LD      A,(HL)          ; height
        LD      (LH),A
        INC     HL
        PUSH    HL
        ; screen origin: row 2+(21-3h)/2, column (40-3w)/2
        LD      B,A
        ADD     A,A
        ADD     A,B
        LD      B,A
        LD      A,21
        SUB     B
        SRL     A
        ADD     A,2
        LD      B,A
        LD      HL,VRAM
        LD      DE,COLS
        INC     B
LV1:    DEC     B
        JR      Z,LV2
        ADD     HL,DE
        JR      LV1
LV2:    LD      A,(LW)
        LD      B,A
        ADD     A,A
        ADD     A,B
        LD      B,A
        LD      A,COLS
        SUB     B
        SRL     A
        LD      E,A
        LD      D,0
        ADD     HL,DE
        LD      (VBASE),HL
        LD      HL,0
        LD      (ROWOFF),HL
        POP     DE              ; DE = level chars
        LD      A,(LH)
        LD      B,A
LVROW:  PUSH    BC
        LD      HL,(ROWOFF)
        PUSH    HL
        LD      A,(LW)
        LD      B,A
LVCOL:  LD      A,(DE)
        INC     DE
        CALL    PUTCH
        INC     HL
        DJNZ    LVCOL
        POP     HL
        LD      BC,MW
        ADD     HL,BC
        LD      (ROWOFF),HL
        POP     BC
        DJNZ    LVROW
        ; default sprites
        LD      HL,S_BOXG
        LD      (SPRTBL+12),HL
        LD      A,1             ; face front, standing
        LD      (FACE),A
        XOR     A
        LD      (POSE),A
        CALL    SETREST
        ; draw the stage
        CALL    CLS
        CALL    DRAWAL
        LD      HL,GAMMSG
        JP      PRTLST

; draw every cell of the stage
DRAWAL: LD      A,(LH)
        LD      B,A
        LD      HL,0
DA1:    PUSH    BC
        PUSH    HL
        LD      A,(LW)
        LD      B,A
DA2:    CALL    DRAWC
        INC     HL
        DJNZ    DA2
        POP     HL
        LD      DE,MW
        ADD     HL,DE
        POP     BC
        DJNZ    DA1
        RET

; A = level char, HL = offset (keeps HL, DE, B)
PUTCH:  PUSH    BC
        CALL    CELLAD
        CP      '#'
        JR      NZ,PC1
        LD      A,F_WALL
        JR      PCSET
PC1:    CP      '.'
        JR      NZ,PC2
        LD      A,F_GOAL
        JR      PCSET
PC2:    CP      '$'
        JR      NZ,PC3
        LD      A,(REMAIN)
        INC     A
        LD      (REMAIN),A
        LD      A,F_BOX
        JR      PCSET
PC3:    CP      '*'
        JR      NZ,PC4
        LD      A,F_BOX+F_GOAL
        JR      PCSET
PC4:    CP      '@'
        JR      NZ,PC5
        LD      (PPOS),HL
        XOR     A
        JR      PCSET
PC5:    CP      '+'
        JR      NZ,PCEND
        LD      (PPOS),HL
        LD      A,F_GOAL
PCSET:  LD      (BC),A
PCEND:  POP     BC
        RET

; ---- status line: stage & moves ----
STATUS: CALL    COURSE
        LD      DE,VRAM
        LD      BC,6
        LDIR
        LD      A,(STAGE)
        INC     A
        LD      L,A
        LD      H,0
        LD      DE,VRAM+13
        LD      B,2
        CALL    PRTNUM
        LD      HL,(MOVES)
        LD      DE,VRAM+24
        LD      B,4
        CALL    PRTNUM
        LD      A,(REMAIN)
        LD      L,A
        LD      H,0
        LD      DE,VRAM+36
        LD      B,2
        JP      PRTNUM

; A = course of STAGE (0 easy,1 normal,2 hard), HL = its name
COURSE: LD      A,(STAGE)
        LD      C,0
CO1:    SUB     10
        JR      C,CO2
        INC     C
        JR      CO1
CO2:    LD      A,C
; A = course -> HL = 6-char name (A kept)
CRSNAM: LD      C,A
        ADD     A,A
        ADD     A,C
        ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,CRSTBL
        ADD     HL,DE
        LD      A,C
        RET

; print HL as B-digit decimal at DE (VRAM)
PRTNUM: PUSH    DE
        LD      DE,NUMBUF+4
        LD      C,5
PN1:    PUSH    BC
        CALL    DIV10           ; HL /= 10, A = remainder
        POP     BC
        ADD     A,20H           ; display code of '0'
        LD      (DE),A
        DEC     DE
        DEC     C
        JR      NZ,PN1
        LD      A,5
        SUB     B
        LD      E,A
        LD      D,0
        LD      HL,NUMBUF
        ADD     HL,DE
        POP     DE
        LD      C,B
        LD      B,0
        LDIR
        RET

; HL = HL / 10, A = HL mod 10
DIV10:  LD      B,16
        XOR     A
DV1:    ADD     HL,HL
        RLA
        CP      10
        JR      C,DV2
        SUB     10
        INC     L
DV2:    DJNZ    DV1
        RET

; =============================================================
CLS:    LD      HL,VRAM
        LD      DE,VRAM+1
        LD      BC,999
        LD      (HL),C_SP
        LDIR
        RET

; print list: {DW vram addr ; DB codes... ; DB 0FFH} ... DW 0
PRTLST: LD      E,(HL)
        INC     HL
        LD      D,(HL)
        INC     HL
        LD      A,D
        OR      E
        RET     Z
PL1:    LD      A,(HL)
        INC     HL
        CP      0FFH
        JR      Z,PRTLST
        LD      (DE),A
        INC     DE
        JR      PL1

; wait for release, then wait for a key. A = key code
WAITK:  PUSH    BC
        PUSH    DE
        PUSH    HL
WK1:    CALL    GETKY
        OR      A
        JR      NZ,WK1
        CALL    DELAY
        CALL    GETKY
        OR      A
        JR      NZ,WK1
WK2:    CALL    GETKY
        OR      A
        JR      Z,WK2
        PUSH    AF
        CALL    DELAY
        POP     AF
        POP     HL
        POP     DE
        POP     BC
        RET

; =============================================================
; ANIM : slide player (and pushed box) from OLDP to PPOS in 3 steps
ANIM:   LD      HL,(PPOS)
        LD      (SAVP),HL
        LD      HL,0FFFFH       ; hide player while redrawing
        LD      (PPOS),HL
        CALL    BOXMSK          ; hide pushed box
        LD      A,(DIR)
        AND     3
        ADD     A,A
        LD      E,A
        LD      D,0
        LD      HL,STPTBL
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)
        LD      (VSTEP),DE
        LD      A,1
ANLP:   LD      (ANK),A
        ; background of the cells involved
        LD      HL,(OLDP)
        CALL    DRAWC
        LD      HL,(SAVP)
        CALL    DRAWC
        LD      A,(PUSHF)
        OR      A
        JR      Z,AN1
        LD      HL,(SAVP)
        LD      DE,(DELTA)
        ADD     HL,DE
        CALL    DRAWC
        LD      HL,(SAVP)       ; box slides too
        CALL    SCRAD
        CALL    ADDK
        LD      DE,S_BOX
        CALL    SPRPUT
AN1:    LD      A,(PUSHF)       ; pose: walk 1/2 or push 3/4
        OR      A
        LD      A,(ANK)
        JR      Z,AN2
        ADD     A,2
AN2:    CALL    GETMAN
        EX      DE,HL
        LD      HL,(OLDP)
        PUSH    DE
        CALL    SCRAD
        CALL    ADDK
        POP     DE
        CALL    SPRPUT
        CALL    FDELAY
        LD      A,(ANK)
        INC     A
        CP      3
        JR      NZ,ANLP
        ; final position: stand, or keep pushing pose
        LD      A,(PUSHF)
        OR      A
        JR      Z,AN3
        LD      A,3
AN3:    LD      (POSE),A
        CALL    SETREST
        LD      HL,(SAVP)
        LD      (PPOS),HL
        CALL    BOXMSK          ; put box flag back
        LD      HL,(OLDP)
        CALL    DRAWC
        LD      HL,(PPOS)
        CALL    DRAWC
        LD      A,(PUSHF)
        OR      A
        RET     Z
        LD      DE,(DELTA)
        ADD     HL,DE
        JP      DRAWC

; toggle box flag at SAVP+DELTA when pushing
BOXMSK: LD      A,(PUSHF)
        OR      A
        RET     Z
        LD      HL,(SAVP)
        LD      DE,(DELTA)
        ADD     HL,DE
        CALL    CELLAD
        LD      A,(BC)
        XOR     F_BOX
        LD      (BC),A
        RET

; HL += ANK * VSTEP
ADDK:   LD      A,(ANK)
        LD      DE,(VSTEP)
AK1:    ADD     HL,DE
        DEC     A
        JR      NZ,AK1
        RET

; HL = hero sprite for pose A (0 stand,1-2 walk,3-4 push,5 idle) facing FACE
GETMAN: LD      B,A
        LD      A,(FACE)
        AND     3
        LD      C,A
        ADD     A,A
        ADD     A,C
        ADD     A,A             ; FACE*6
        ADD     A,B
        LD      B,A
        ADD     A,A
        ADD     A,A
        ADD     A,A
        ADD     A,B             ; *9
        LD      E,A
        LD      D,0
        LD      HL,MANSPR
        ADD     HL,DE
        RET

; hero cell shows the resting pose (POSE) facing FACE
SETREST:LD      A,(POSE)
SETPOS: CALL    GETMAN
        LD      (SPRTBL+16),HL
        LD      (SPRTBL+20),HL
        RET

; wait for a key while the hero idles (breathes / blinks / strains)
WAITI:  PUSH    BC
        PUSH    DE
        PUSH    HL
WI0:    CALL    GETKY
        OR      A
        JR      NZ,WI0
        CALL    DELAY
        CALL    GETKY
        OR      A
        JR      NZ,WI0
        LD      C,1
WI1:    LD      A,C
        XOR     1
        LD      C,A
        PUSH    BC
        LD      A,(POSE)
        JR      Z,WI2           ; even phase: resting pose
        CP      3
        LD      A,4             ; pushing: alternate push frames
        JR      Z,WI2
        LD      A,5             ; standing: idle pose
WI2:    CALL    SETPOS
        LD      HL,(PPOS)
        CALL    DRAWC
        POP     BC
        LD      B,30            ; about 0.45 s
WI3:    PUSH    BC
        CALL    GETKY
        OR      A
        JR      NZ,WI4
        CALL    DELAY
        POP     BC
        DJNZ    WI3
        JR      WI1
WI4:    POP     BC
        PUSH    AF
        CALL    DELAY
        CALL    SETREST
        LD      HL,(PPOS)
        CALL    DRAWC
        POP     AF
        POP     HL
        POP     DE
        POP     BC
        RET

; ---- stage clear: sparkle boxes, hero cheers ----
CELEB:  LD      B,8
CB1:    PUSH    BC
        LD      HL,S_BOXG
        LD      DE,S_MAN
        BIT     0,B
        JR      Z,CB2
        LD      HL,S_SPRK
        LD      DE,S_CHER
CB2:    LD      (SPRTBL+12),HL
        LD      (SPRTBL+16),DE
        LD      (SPRTBL+20),DE
        CALL    DRAWAL
        CALL    FDELAY
        CALL    FDELAY
        CALL    FDELAY
        POP     BC
        DJNZ    CB1
        LD      HL,S_CHER       ; keep cheering
        LD      (SPRTBL+16),HL
        LD      (SPRTBL+20),HL
        JP      DRAWAL

; ---- window opening from the centre (rows 9-15) ----
BANNER: LD      C,2
BN1:    PUSH    BC
        LD      A,C
        ADD     A,A
        LD      (BNW),A
        LD      A,20
        SUB     C
        LD      E,A
        LD      D,0
        LD      HL,VRAM+9*COLS
        ADD     HL,DE
        LD      DE,D_LH*256+D_LH
        CALL    BNROW
        LD      B,5
BN2:    PUSH    BC
        LD      DE,D_FB*256+C_SP
        CALL    BNROW
        POP     BC
        DJNZ    BN2
        LD      DE,D_UH*256+D_UH
        CALL    BNROW
        CALL    FDELAY
        POP     BC
        INC     C
        LD      A,C
        CP      14
        JR      NZ,BN1
        RET

; one window row at HL: D = edge, E = fill ; HL moves down a line
BNROW:  PUSH    HL
        LD      (HL),D
        INC     HL
        LD      A,(BNW)
        SUB     2
        LD      B,A
BR1:    LD      (HL),E
        INC     HL
        DJNZ    BR1
        LD      (HL),D
        POP     HL
        LD      BC,COLS
        ADD     HL,BC
        RET

; wait for a key while the sprite at VRAM HL waves its arms
WAITA:  PUSH    HL
WA0:    CALL    GETKY
        OR      A
        JR      NZ,WA0
        POP     HL
        LD      C,0
WA1:    LD      A,C
        XOR     1
        LD      C,A
        LD      DE,S_MAN
        JR      Z,WA2
        LD      DE,S_CHER
WA2:    PUSH    BC
        PUSH    HL
        CALL    SPRPUT
        POP     HL
        POP     BC
        LD      B,16
WA3:    PUSH    BC
        PUSH    HL
        CALL    GETKY
        OR      A
        JR      NZ,WA4
        CALL    DELAY
        POP     HL
        POP     BC
        DJNZ    WA3
        JR      WA1
WA4:    PUSH    AF
        CALL    DELAY
        POP     AF
        POP     HL
        POP     BC
        RET

; one animation frame (about 50 ms at 2 MHz)
FDELAY: PUSH    BC
        LD      BC,3800
FD1:    DEC     BC
        LD      A,B
        OR      C
        JR      NZ,FD1
        POP     BC
        RET

DELAY:  LD      BC,1200         ; about 10 ms at 2 MHz
DL1:    DEC     BC
        LD      A,B
        OR      C
        JR      NZ,DL1
        RET

; =============================================================
; tables
DLTTBL: DW      -MW,MW,-1,1

; sprite for (cell flags | 8 if player)
SPRTBL: DW      S_FLR,S_WALL,S_GOAL,S_FLR,S_BOX,S_FLR,S_BOXG,S_FLR
        DW      S_MAN,S_MAN,S_MANG,S_MAN,S_MAN,S_MAN,S_MAN,S_MAN

; ---- 3x3 character designs (display codes, 3 rows of 3) ----
S_FLR:  DB      C_SP,C_SP,C_SP,   C_SP,C_SP,C_SP,   C_SP,C_SP,C_SP
S_WALL: DB      D_RH,D_FB,D_FB,   D_RH,D_FB,D_FB,   C_SP,D_UH,D_UH
S_GOAL: DB      D_TL,C_SP,D_TR,   C_SP,D_DOT,C_SP,  D_BL,C_SP,D_BR
S_BOX:  DB      D_FB,D_UH,D_FB,   D_FB,D_X,D_FB,    D_FB,D_LH,D_FB
S_BOXG: DB      D_FB,D_FB,D_FB,   D_FB,D_CIR,D_FB,  D_FB,D_FB,D_FB
S_MAN:  DB      C_SP,D_DOT,C_SP,  D_UH,D_FB,D_UH,   D_SL,C_SP,D_BS
S_CHER: DB      D_BS,D_DOT,D_SL,  C_SP,D_FB,C_SP,   D_SL,C_SP,D_BS
S_SPRK: DB      D_BS,C_SP,D_SL,   C_SP,D_CIR,C_SP,  D_SL,C_SP,D_BS
; ---- hero sprites: 4 directions x 6 poses ----
;  pose 0 stand / 1 walk A / 2 walk B / 3 push A / 4 push B / 5 idle
D_LL    EQU     3DH             ; thin leg (right edge)
D_RL    EQU     71H             ; thin leg (left edge)
MANSPR:
; up (back view)
        DB      0,D_CIR,0,     D_UH,D_FB,D_UH,  D_SL,0,D_BS
        DB      0,D_CIR,0,     D_UH,D_FB,D_LH,  D_LL,0,D_BS
        DB      0,D_CIR,0,     D_LH,D_FB,D_UH,  D_SL,0,D_RL
        DB      0,D_CIR,0,     D_LH,D_FB,D_LH,  D_LL,0,D_BS
        DB      0,D_CIR,0,     D_LH,D_FB,D_LH,  D_SL,0,D_RL
        DB      D_LH,D_CIR,0,  D_LH,D_FB,D_LH,  D_LL,0,D_RL
; down (front view)
        DB      0,D_DOT,0,     D_UH,D_FB,D_UH,  D_SL,0,D_BS
        DB      0,D_DOT,0,     D_UH,D_FB,D_LH,  D_LL,0,D_BS
        DB      0,D_DOT,0,     D_LH,D_FB,D_UH,  D_SL,0,D_RL
        DB      0,D_DOT,0,     D_LH,D_FB,D_LH,  D_LL,0,D_BS
        DB      0,D_DOT,0,     D_LH,D_FB,D_LH,  D_SL,0,D_RL
        DB      0,D_CIR,0,     D_LH,D_FB,D_LH,  D_LL,0,D_RL
; left (cap visor points left)
        DB      D_LH,D_DOT,0,  D_UH,D_FB,D_UH,  D_SL,0,D_BS
        DB      D_LH,D_DOT,0,  D_UH,D_FB,0,     D_SL,0,D_BS
        DB      D_LH,D_DOT,0,  0,D_FB,D_LH,     0,D_X,0
        DB      D_DOT,0,0,     D_UH,D_FB,0,     0,D_SL,D_BS
        DB      D_DOT,0,0,     D_UH,D_FB,0,     0,D_X,D_BS
        DB      D_LH,D_CIR,0,  D_LH,D_FB,D_LH,  D_LL,0,D_RL
; right (cap visor points right)
        DB      0,D_DOT,D_LH,  D_UH,D_FB,D_UH,  D_SL,0,D_BS
        DB      0,D_DOT,D_LH,  0,D_FB,D_UH,     D_SL,0,D_BS
        DB      0,D_DOT,D_LH,  D_LH,D_FB,0,     0,D_X,0
        DB      0,0,D_DOT,     0,D_FB,D_UH,     D_SL,D_BS,0
        DB      0,0,D_DOT,     0,D_FB,D_UH,     D_SL,D_X,0
        DB      0,D_CIR,D_LH,  D_LH,D_FB,D_LH,  D_LL,0,D_RL
STPTBL: DW      -COLS,COLS,-1,1         ; VRAM step per frame
S_MANG: DB      D_TL,D_DOT,D_TR,  D_UH,D_FB,D_UH,   D_SL,C_SP,D_BS

; key code, action  (0-3 move, 4 undo, 5 retry, 6 next, 7 prev, 8 title)
KEYTBL: DB      12H,0,  11H,1,  14H,2,  13H,3    ; cursor keys
        DB      '8',0,  '2',1,  '4',2,  '6',3    ; ten keys
        DB      'W',0,  'S',1,  'A',2,  'D',3
        DB      'I',0,  'K',1,  'J',2,  'L',3
        DB      'U',4,  'Z',4,  'R',5,  'N',6,  'P',7,  'Q',8
        DB      0

TUNE:   DB      'C3E3G3+C5',0DH
TUNE2:  DB      'C3E3G3+C3R3G3+C7',0DH

        INCLUDE "data.inc"

; =============================================================
; work area
STAGE:  DB      0
REMAIN: DB      0
DIR:    DB      0
UNDON:  DB      0
UNDOI:  DB      0
LW:     DB      0
LH:     DB      0
PPOS:   DW      0
MOVES:  DW      0
ROWOFF: DW      0
NUMBUF: DS      5
DELTA:  DW      0
OLDP:   DW      0
SAVP:   DW      0
VSTEP:  DW      0
PUSHF:  DB      0
ANK:    DB      0
BNW:    DB      0
FACE:   DB      1
POSE:   DB      0
VBASE:  DW      0
PEND:
MAP     EQU     PEND            ; MAPSZ bytes (not saved)
UNDBUF  EQU     MAP+MAPSZ       ; 256 bytes
STACK   EQU     UNDBUF+256+128
