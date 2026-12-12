; SOF 2.8. Hall en IN0 del ADC0808 externo por JP1.
; PID completo de banco.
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
NEUTRO  .equ 128      ; El acumulador vale cero cuando contiene 128.
MINI    .equ 48       ; Limite I negativo, 80 unidades fraccionarias.
MAXI    .equ 208      ; Limite I positivo, 80 unidades fraccionarias.
DIVI    .equ 8        ; 8 unidades acumuladas producen 0.1 puntos.
INTEG   .rb 1         ; Acumulador integral con sesgo 128.
MAGI    .rb 1         ; Magnitud de I en decimas de porcentaje.
SIGI    .rb 1         ; 0 suma I, 1 resta I.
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
        lda a,#NEUTRO ; I arranca en cero con sesgo 128.
        sta a,INTEG   ; Guarda el estado inicial de la integral.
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
        sta a,SUMA      ; Conserva el mando P+D antes de sumar I.
        lda a,ERROR     ; Si no hay error, conserva la integral.
        brz LEE_I       ; Salta la acumulacion si Hall = referencia.
        lda a,SIGNO     ; Lee el sentido en que cambiaria la integral.
        brz ACUM_M      ; Error positivo: I tenderia a subir.
        lda a,MANDO     ; Lee el mando ya limitado del ciclo anterior.
        cmp a,#MINPWM   ; Comprueba si ya estaba en el minimo.
        brz LEE_I       ; En el minimo, pausa I si empujaria hacia abajo.
        lda a,INTEG     ; Lee la integral con sesgo de 128.
        sub a,ERROR     ; Resta la magnitud del error negativo.
        cmp a,#MINI     ; Comprueba que I quede en el rango permitido.
        brc GUARDA_I    ; Si cumple, guarda el valor calculado.
        lda a,#MINI     ; Si se paso, fija el minimo de la integral.
        bri GUARDA_I    ; Guarda el valor limitado.
ACUM_M:
        lda a,MANDO     ; Lee el mando ya limitado del ciclo anterior.
        cmp a,#MAXPWM   ; Comprueba si ya estaba en el maximo.
        brz LEE_I       ; En el maximo, pausa I si empujaria hacia arriba.
        lda a,INTEG     ; Lee la integral con sesgo de 128.
        add a,ERROR     ; Suma la magnitud del error positivo.
        cmp a,#MAXI     ; Comprueba el limite de la integral positiva.
        brc FIJA_I      ; Si se paso, usa el maximo.
        bri GUARDA_I    ; Si cumple, guarda el valor calculado.
FIJA_I:
        lda a,#MAXI     ; Carga el maximo de la integral.
GUARDA_I:
        sta a,INTEG     ; Conserva I entre lecturas.
LEE_I:
        clr SIGI        ; Supone inicialmente una integral positiva.
        clr MAGI        ; Empieza con cero decimas de correccion.
        lda a,INTEG     ; Lee el acumulador con sesgo.
        sub a,#NEUTRO   ; Quita el sesgo para el caso positivo.
        brc CUENTA_I    ; Si I es positiva, A ya es la magnitud.
        inc SIGI        ; Marca que la integral debe restar.
        lda a,#NEUTRO   ; Invierte la resta para hallar la magnitud.
        sub a,INTEG     ; Calcula la magnitud del valor negativo.
CUENTA_I:
        cmp a,#DIVI     ; Cada 8 unidades acumuladas dan 0.1 puntos.
        brc PASO_I      ; Si quedan 8 o mas, suma una decima.
        bri APLICA_I    ; Si quedan menos, aplica la parte entera.
PASO_I:
        sub a,#DIVI     ; Consume 8 unidades de la magnitud.
        inc MAGI        ; Suma una decima de PWM a la magnitud de I.
        bri CUENTA_I    ; Continua hasta dividir toda la magnitud.
APLICA_I:
        lda a,SIGI      ; Consulta si I debe sumar o restar.
        brz IMAS        ; Integral positiva: suma.
        lda a,SUMA      ; Carga el mando P+D.
        sub a,MAGI      ; Resta la integral negativa.
        bri LIMITA      ; Limita la suma final.
IMAS:
        lda a,SUMA      ; Carga el mando P+D.
        add a,MAGI      ; Suma la integral positiva.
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
