; Mando fino manual y Hall. Requiere el SOF Afinacion J15 + VGA.
; NIVEL 100 = 10.0%. Mantener el disco sujeto.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
PWMFINO .equ 0xF007
NIVEL   .equ 100
MUESTRA .rb 1
MANDO   .rb 1
        .org 0
        .cseg
CICLO:
        lda a,HALL
        sta a,MUESTRA
        lda a,#NIVEL
        sta a,MANDO
        sta a,PWMFINO
        bri CICLO
        .fin
