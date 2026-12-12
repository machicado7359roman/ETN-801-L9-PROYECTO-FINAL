; Mando de banco desde el teclado. Requiere MicroAstra 2.3.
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
