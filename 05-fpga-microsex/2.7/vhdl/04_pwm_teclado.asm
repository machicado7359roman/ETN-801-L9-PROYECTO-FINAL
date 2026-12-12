; Mando manual de 0.0 a 100.0 % para MicroAstra 2.7.
; F6 apaga la salida. El ajuste vuelve a cero al detener.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
APLICA  .equ 0xF009
MUESTRA .rb 1
        .org 0
        .cseg
CICLO:
        lda a,#1
        sta a,APLICA
        lda a,HALL
        sta a,MUESTRA
        bri CICLO
        .fin
