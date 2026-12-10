; DE10-Standard / variante Banco J15 y PWM. Prueba manual, iman sujeto.
; Cambiar NIVEL (0 a 25), ensamblar con F3 y ejecutar con F5.
; F6 detiene. F004 devuelve CH0 del ADC de la placa en 8 bits.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
PWM     .equ 0xF006
NIVEL   .equ 10
MUESTRA .rb 1
        .org 0
        .cseg
CICLO:
        lda a,HALL
        sta a,MUESTRA
        lda a,#NIVEL
        sta a,PWM
        bri CICLO
        .fin
