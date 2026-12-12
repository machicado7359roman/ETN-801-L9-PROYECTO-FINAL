; SOF 2.8. Hall en IN0 del ADC0808 externo por JP1.
; Mando de banco desde el teclado. Banco de hasta 12 % en la version 2.8.
; Inicia en cero. Usar con el disco sujeto. F6 corta y vuelve a cero.
        .org 0x0800
        .dseg
HALL    .equ 0xF004
PWMFINO .equ 0xF007
AJUSTE  .equ 0xF008
MUESTRA .rb 1
MANDO   .rb 1
        .org 0
        .cseg
CICLO:
        lda a,AJUSTE
        sta a,MANDO
        sta a,PWMFINO
        lda a,HALL
        sta a,MUESTRA
        bri CICLO
        .fin
