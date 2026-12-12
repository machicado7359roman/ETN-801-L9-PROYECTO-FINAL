; Diagnostico del ADC0808 por JP1. PWM en cero.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
PWMFINO .equ 0xF007
MUESTRA .rb 1
        .org 0
        .cseg
        lda a,#0
        sta a,PWMFINO
CICLO:
        lda a,HALL
        sta a,MUESTRA
        bri CICLO
        .fin
