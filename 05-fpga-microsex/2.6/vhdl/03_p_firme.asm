; Control proporcional de banco. Primero con el disco sujeto.
; REFER en cuentas Hall. SOSTEN en decimas de porcentaje.
; 8.5 % es un punto de partida. El sosten fisico se mide en la maqueta.
; La lectura baja al acercar el disco a la bobina.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
PWMFINO .equ 0xF007
REFER   .equ 148
SOSTEN  .equ 85
ESCALA  .equ 1
MARGEN  .equ 16
LIMITE  .equ 4
MUESTRA .rb 1
MANDO   .rb 1
PASOS   .rb 1
SENTIDO .rb 1
RESTO   .rb 1
        .org 0
        .cseg
        lda a,#0
        sta a,PWMFINO
CICLO:
        lda a,HALL
        sta a,MUESTRA
        cmp a,#REFER-MARGEN
        brc UMBRAL
        bri CORTE
UMBRAL:
        cmp a,#REFER+MARGEN+1
        brc CORTE
        clr PASOS
        clr SENTIDO
        sub a,#REFER
        brc CUENTA
        inc SENTIDO
        lda a,#REFER
        sub a,MUESTRA
CUENTA:
        cmp a,#ESCALA
        brc SUMARPASO
        bri MOVER
SUMARPASO:
        sub a,#ESCALA
        sta a,RESTO
        inc PASOS
        lda a,PASOS
        cmp a,#LIMITE
        brc MOVER
        lda a,RESTO
        bri CUENTA
MOVER:
        lda a,SENTIDO
        cmp a,#0
        brz MASTIRON
        lda a,#SOSTEN
        sub a,PASOS
        bri APLICAR
MASTIRON:
        lda a,#SOSTEN
        add a,PASOS
APLICAR:
        sta a,MANDO
        sta a,PWMFINO
        bri CICLO
CORTE:
        lda a,#0
        sta a,MANDO
        sta a,PWMFINO
        bri CORTE
        .fin
