; Variante de rango ampliado. 8.5 % de partida y 6.9 a 10.1 % de salida.
; Mantener el iman sujeto durante la prueba de banco.
; F5 captura la altura donde se mantiene sujeto el disco.
; Permanece sujeto mientras aparece la lectura en RAM 0800 hex.
; F6 corta el PWM. F7 y F5 toman una referencia nueva.
; PWM en decimas de porcentaje. SOSTEN = punto de ensayo.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
PWMFINO .equ 0xF007
SOSTEN  .equ 85
ESCALA  .equ 1
MARGEN  .equ 16
LIMITE  .equ 16
BANDA   .equ 4
REFER   .rb 1
MUESTRA .rb 1
MANDO   .rb 1
PASOS   .rb 1
SENTIDO .rb 1
RESTO   .rb 1
CONTAR  .rb 1
INFER   .rb 1
SUPER   .rb 1
        .org 0
        .cseg
        clr REFER
        lda a,HALL
        cmp a,#MARGEN
        brc PREPARA
        bri CORTE
PREPARA:
        cmp a,#255-MARGEN
        brc CORTE
        lda a,#12
        sta a,CONTAR
ASIENTA:
        lda a,#SOSTEN
        sta a,PWMFINO
        lda a,HALL
        sta a,MUESTRA
        dec CONTAR
        brz CAPTURA
        bri ASIENTA
CAPTURA:
        cmp a,#MARGEN
        brc VALIDA
        bri CORTE
VALIDA:
        cmp a,#255-MARGEN
        brc CORTE
        sub a,#BANDA
        sta a,INFER
        lda a,MUESTRA
        add a,#BANDA+1
        sta a,SUPER
        lda a,#4
        sta a,CONTAR
ESTABLE:
        lda a,#SOSTEN
        sta a,PWMFINO
        lda a,HALL
        cmp a,INFER
        brc REVISA
        bri CORTE
REVISA:
        cmp a,SUPER
        brc CORTE
        dec CONTAR
        brz GUARDA
        bri ESTABLE
GUARDA:
        lda a,MUESTRA
        sta a,REFER
CICLO:
        lda a,HALL
        sta a,MUESTRA
        clr PASOS
        clr SENTIDO
        sub a,REFER
        brc RANGO
        inc SENTIDO
        lda a,REFER
        sub a,MUESTRA
RANGO:
        cmp a,#MARGEN+1
        brc CORTE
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
