; SOF 2.8. Hall en IN0 del ADC0808 externo por JP1.
; PD de banco.
; F5 captura la altura con el iman sujeto. F6 corta el PWM.
; F7 y F5 permiten capturar de nuevo. PWM en decimas de porcentaje.
        .org 0x0800   ; Reserva la RAM a partir de 0800 hex.
        .dseg         ; Inicio del segmento de datos.
HALL    .equ 0xF004   ; Puerto de lectura del Hall.
PWMFINO .equ 0xF007   ; Puerto de escritura del PWM.
SOSTEN  .equ 85       ; Punto de partida de ensayo, 8.5 %.
MINPWM  .equ 61       ; Limite inferior del lazo activo, 6.1 %.
MAXPWM  .equ 101      ; Limite superior del lazo activo, 10.1 %.
MARGEN  .equ 24       ; Fuera de +/-24 cuentas, corta la salida.
BANDA   .equ 4        ; Tolerancia para validar la referencia.
TOPED   .equ 8        ; Derivada limitada a +/-0.8 puntos.
REFER   .rb 1         ; Referencia elegida, RAM 0800.
MUESTRA .rb 1         ; Ultima muestra Hall, RAM 0801.
MANDO   .rb 1         ; Ultimo PWM calculado, RAM 0802.
CONTAR  .rb 1         ; Contador durante la captura.
INFER   .rb 1         ; Limite inferior de captura.
SUPER   .rb 1         ; Limite superior excluido de captura.
ANTER   .rb 1         ; Muestra Hall del ciclo anterior.
ERROR   .rb 1         ; Magnitud del error en cuentas Hall.
SIGNO   .rb 1         ; 0 si Hall >= referencia, 1 si Hall es menor.
SUMA    .rb 1         ; Mando intermedio antes de saturar.
DELTA   .rb 1         ; Magnitud del cambio entre muestras.
SIGD    .rb 1         ; 0 si Hall sube, 1 si baja.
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

        sta a,ANTER   ; Siembra el Hall anterior: la D inicia en cero.
        lda a,#SOSTEN ; Arranca desde el PWM base.
        sta a,MANDO   ; Inicializa el estado del limitador.
CICLO:                ; Una iteracion por lectura de F004.
        lda a,HALL    ; Lee el Hall actual.
        sta a,MUESTRA ; Guarda la lectura para P y D.
        clr SIGNO     ; Caso inicial: el mando debe aumentar.
        sub a,REFER   ; Calcula Hall menos referencia.
        brc MODERR    ; Si no hubo prestamo, A ya es la magnitud.
        inc SIGNO     ; Un Hall menor indica que hay que reducir.
        lda a,REFER   ; Invierte los operandos para obtener magnitud.
        sub a,MUESTRA ; Calcula referencia menos Hall.
MODERR:
        cmp a,#MARGEN+1 ; Revisa si el Hall salio de la zona elegida.
        brc CORTE       ; Si el error es mayor a 24 cuentas, apaga.
        sta a,ERROR     ; Guarda la magnitud para calcular P e I.
        add a,ERROR     ; P = 2 decimas de PWM por cuenta Hall.
        sta a,DELTA     ; Guarda temporalmente la magnitud de P.
        lda a,SIGNO     ; Lee el sentido de P.
        brz PMAS        ; Si Hall >= referencia, suma la correccion.
        lda a,#SOSTEN   ; Empieza en el PWM de sosten.
        sub a,DELTA     ; Resta P cuando el disco esta mas cerca.
        bri GUARDA_P    ; Guarda el resultado proporcional.
PMAS:
        lda a,#SOSTEN   ; Empieza en el PWM de sosten.
        add a,DELTA     ; Suma P cuando el disco esta mas lejos.
GUARDA_P:
        sta a,SUMA      ; Conserva el mando sin D ni I.
        clr SIGD        ; Supone inicialmente un cambio positivo.
        lda a,MUESTRA   ; Recupera la lectura actual.
        sub a,ANTER     ; A es Hall actual menos Hall previo.
        brc TOPA_D      ; Si el cambio es positivo, conserva A.
        inc SIGD        ; Si el Hall bajo, la D debe restar.
        lda a,ANTER     ; Invierte la resta para obtener magnitud.
        sub a,MUESTRA   ; Calcula Hall previo menos Hall actual.
TOPA_D:
        cmp a,#TOPED    ; Una cuenta de cambio da 0.1 puntos de PWM.
        brc FIJA_D      ; Limita la D para contener picos del ADC.
        bri GUARDA_D    ; Usa el cambio calculado si es menor.
FIJA_D:
        lda a,#TOPED    ; Carga la magnitud maxima de D.
GUARDA_D:
        sta a,DELTA     ; Guarda la magnitud limitada.
        lda a,MUESTRA   ; Recupera la lectura actual.
        sta a,ANTER     ; Sera la anterior en la siguiente iteracion.
        lda a,SIGD      ; Decide si la derivada suma o resta.
        brz DMAS        ; Si el Hall sube, pide mas atraccion.
        lda a,SUMA      ; Lee el mando proporcional.
        sub a,DELTA     ; Si el Hall baja, amortigua la subida.
        bri FIN_D       ; Continua con el mando corregido.
DMAS:
        lda a,SUMA      ; Lee el mando proporcional.
        add a,DELTA     ; Suma la correccion derivativa.
FIN_D:
LIMITA:
        cmp a,#MINPWM   ; Compara el mando con el minimo.
        brc MIRA_MAX    ; Si esta por encima, revisa el maximo.
        lda a,#MINPWM   ; Sujeta al piso de 6.1 %.
        bri APLICA      ; Envia el mando limitado.
MIRA_MAX:
        cmp a,#MAXPWM   ; Compara el mando con el maximo.
        brc PONE_MAX    ; Si supera el techo, aplica el maximo.
        bri APLICA      ; Si esta dentro del intervalo, envia A.
PONE_MAX:
        lda a,#MAXPWM   ; Sujeta al techo de 10.1 %.
APLICA:
        sta a,MANDO     ; Conserva el ultimo mando en RAM 0802.
        sta a,PWMFINO   ; Ordena el ciclo de trabajo al VHDL.
        bri CICLO       ; Pasa a la siguiente lectura del Hall.
CORTE:
        lda a,#0        ; Prepara la orden de apagar el PWM.
        sta a,MANDO     ; Deja el mando de diagnostico en cero.
        sta a,PWMFINO   ; Apaga la salida de la FPGA.
        bri CORTE       ; Mantiene el corte hasta reiniciar.
        .fin            ; Fin del archivo fuente.
