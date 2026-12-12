; Demostracion de mayor ganancia. 8.5 % de partida y 6.1 a 10.1 % de salida.
; Mantener el iman sujeto durante la prueba de banco.
; F5 captura la altura donde se mantiene sujeto el disco.
; Permanece sujeto mientras aparece la lectura en RAM 0800 hex.
; F6 corta el PWM. F7 y F5 toman una referencia nueva.
; PWM en decimas de porcentaje. SOSTEN = punto de ensayo.
        .org 0x0800   ; Direccion inicial de las variables RAM.
        .dseg         ; Inicio del segmento de datos.
HALL    .equ 0xF004   ; Puerto de lectura del Hall.
PWMFINO .equ 0xF007   ; Puerto de escritura del PWM.
SOSTEN  .equ 85       ; PWM base de ensayo = 8.5 %.
ESCALA  .equ 1        ; Una cuenta Hall por paso.
MARGEN  .equ 24       ; Error maximo permitido: 24 cuentas.
TOPEMAS .equ 16       ; Aumento maximo: 1.6 puntos.
TOPEMEN .equ 24       ; Reduccion maxima: 2.4 puntos.
BANDA   .equ 4        ; Tolerancia de captura de +/-4 cuentas.
REFER   .rb 1         ; Referencia capturada, guardada en 0800.
MUESTRA .rb 1         ; Ultima muestra Hall, en 0801.
MANDO   .rb 1         ; Ultimo mando aplicado, en 0802.
PASOS   .rb 1         ; Correccion en decimas de porcentaje.
TOPE    .rb 1         ; Limite para el sentido actual.
SENTIDO .rb 1         ; 0 aumenta, 1 reduce.
RESTO   .rb 1         ; Magnitud pendiente de convertir.
CONTAR  .rb 1         ; Lecturas pendientes durante la captura.
INFER   .rb 1         ; Limite inferior incluido de captura.
SUPER   .rb 1         ; Limite superior excluido de captura.
        .org 0        ; Punto de entrada de Microsex.
        .cseg         ; Inicio del segmento ejecutable.
        clr REFER     ; Borra la referencia anterior.
        lda a,HALL    ; Lee F004 y carga el Hall en A.
        cmp a,#MARGEN ; Comprueba que Hall sea al menos 24.
        brc PREPARA   ; Si cumple, revisa el otro extremo.
        bri CORTE     ; Mantiene el corte enclavado.

; Valida el Hall antes de energizar la bobina.
PREPARA:
        cmp a,#255-MARGEN; Compara con el extremo superior.
        brc CORTE     ; Si A alcanza el umbral, corta.
        lda a,#12     ; Numero de muestras para el asentamiento.
        sta a,CONTAR  ; Prepara el contador de lecturas.

; Aplica el PWM base durante 12 lecturas.
ASIENTA:
        lda a,#SOSTEN ; Carga el PWM de partida.
        sta a,PWMFINO ; Pide este ciclo util al VHDL.
        lda a,HALL    ; Lee F004 y carga el Hall en A.
        sta a,MUESTRA ; Guarda el Hall recien leido.
        dec CONTAR    ; Resta una lectura pendiente.
        brz CAPTURA   ; Cuando termina, valida la candidata.
        bri ASIENTA   ; Continua el asentamiento.

; Toma la ultima lectura como referencia candidata.
CAPTURA:
        cmp a,#MARGEN ; Comprueba que Hall sea al menos 24.
        brc VALIDA    ; Acepta la candidata sobre el minimo.
        bri CORTE     ; Mantiene el corte enclavado.

; Calcula los limites para validar la estabilidad.
VALIDA:
        cmp a,#255-MARGEN; Compara con el extremo superior.
        brc CORTE     ; Si A alcanza el umbral, corta.
        sub a,#BANDA  ; Calcula candidata menos tolerancia.
        sta a,INFER   ; Guarda el limite inferior.
        lda a,MUESTRA ; Recupera la lectura guardada.
        add a,#BANDA+1; Calcula el limite superior excluido.
        sta a,SUPER   ; Guarda el limite superior.
        lda a,#4      ; Numero de lecturas de comprobacion.
        sta a,CONTAR  ; Prepara el contador de lecturas.

; Exige cuatro lecturas dentro de la banda.
ESTABLE:
        lda a,#SOSTEN ; Carga el PWM de partida.
        sta a,PWMFINO ; Pide este ciclo util al VHDL.
        lda a,HALL    ; Lee F004 y carga el Hall en A.
        cmp a,INFER   ; Comprueba el limite inferior.
        brc REVISA    ; Si cumple, comprueba el superior.
        bri CORTE     ; Mantiene el corte enclavado.

; Comprueba el extremo superior de la banda.
REVISA:
        cmp a,SUPER   ; Compara con el limite superior.
        brc CORTE     ; Si A alcanza el umbral, corta.
        dec CONTAR    ; Resta una lectura pendiente.
        brz GUARDA    ; Guarda tras cuatro lecturas validas.
        bri ESTABLE   ; Comprueba otra lectura.

; Publica la referencia en RAM 0800.
GUARDA:
        lda a,MUESTRA ; Recupera la lectura guardada.
        sta a,REFER   ; Fija la referencia del controlador.

; Lee el Hall y calcula el error con su sentido.
CICLO:
        lda a,HALL    ; Lee F004 y carga el Hall en A.
        sta a,MUESTRA ; Guarda el Hall recien leido.
        clr PASOS     ; Empieza la correccion desde cero.
        clr SENTIDO   ; Supone de entrada que aumentara el PWM.
        sub a,REFER   ; Calcula Hall menos referencia.
        brc RANGO     ; Si no hay prestamo, conserva la resta.
        inc SENTIDO   ; Si Hall es menor, reduce el PWM.
        lda a,REFER   ; Carga la referencia para invertir la resta.
        sub a,MUESTRA ; Obtiene el error como magnitud positiva.

; Fuera del margen, apaga. Dentro, elige el tope.
RANGO:
        cmp a,#MARGEN+1; Si el error es 25 o mas, sale del rango.
        brc CORTE     ; Si A alcanza el umbral, corta.
        sta a,RESTO   ; Guarda la magnitud del error.
        lda a,#TOPEMAS; Carga el maximo aumento.
        sta a,TOPE    ; Guarda el tope en RAM.
        lda a,SENTIDO ; Lee el sentido de correccion.
        brz RETOMA    ; Con sentido 0, conserva el tope de subida.
        lda a,#TOPEMEN; Carga el maximo de reduccion.
        sta a,TOPE    ; Guarda el tope en RAM.

; Recupera la magnitud del error.
RETOMA:
        lda a,RESTO   ; Recupera la magnitud pendiente.

; Convierte cuentas Hall en decimas de PWM.
CUENTA:
        cmp a,#ESCALA ; Comprueba si queda una cuenta por convertir.
        brc SUMARPASO ; Si queda una cuenta, conviertela.
        bri MOVER     ; Si ya no queda, aplica el resultado.

; Cada cuenta suma 0.4 puntos de correccion.
SUMARPASO:
        sub a,#ESCALA ; Consume una cuenta de error.
        sta a,RESTO   ; Guarda la magnitud del error.
        inc PASOS     ; Suma 0.1 punto a la correccion.
        inc PASOS     ; Suma 0.1 punto a la correccion.
        inc PASOS     ; Suma 0.1 punto a la correccion.
        inc PASOS     ; Suma 0.1 punto a la correccion.
        lda a,PASOS   ; Carga la correccion acumulada.
        cmp a,TOPE    ; Comprueba el tope del sentido actual.
        brc MOVER     ; Si llego al tope, aplica el mando.
        lda a,RESTO   ; Recupera la magnitud pendiente.
        bri CUENTA    ; Procesa la siguiente cuenta de error.

; Aplica la correccion segun el sentido.
MOVER:
        lda a,SENTIDO ; Lee el sentido de correccion.
        cmp a,#0      ; Comprueba si debe aumentar.
        brz MASTIRON  ; Si sentido es 0, va a la suma.
        lda a,#SOSTEN ; Carga el PWM de partida.
        sub a,PASOS   ; Mando igual al sosten menos correccion.
        bri APLICAR   ; Escribe el mando calculado.

; Si se aleja, aumenta el PWM.
MASTIRON:
        lda a,#SOSTEN ; Carga el PWM de partida.
        add a,PASOS   ; Mando igual al sosten mas correccion.

; Envia el nuevo ciclo util y repite.
APLICAR:
        sta a,MANDO   ; Guarda el mando para consultarlo en RAM.
        sta a,PWMFINO ; Pide este ciclo util al VHDL.
        bri CICLO     ; Vuelve a leer el Hall.

; Mantiene el PWM en cero hasta reiniciar.
CORTE:
        lda a,#0      ; Prepara una orden de PWM cero.
        sta a,MANDO   ; Guarda el mando para consultarlo en RAM.
        sta a,PWMFINO ; Pide este ciclo util al VHDL.
        bri CORTE     ; Mantiene el corte enclavado.
        .fin          ; Fin del archivo fuente.
