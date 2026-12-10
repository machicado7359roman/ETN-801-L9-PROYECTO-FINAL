; MICROASTRA 2.0 - lectura del Hall en IN1
        .org 0x0800
        .dseg
HALL    .equ 0xF004
MUESTRA .rb 1
        .org 0
        .cseg
CICLO:
        lda a,HALL      ; El bus espera y lee el ADC.
        sta a,MUESTRA   ; Copia en RAM 0800 para inspeccion.
        bri CICLO
        .fin
