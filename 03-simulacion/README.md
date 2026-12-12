# Simulaciones de MicroAstra

## Etapa de potencia

Abrí [Potencia - dos NPN e IRFZ44N.pdsprj](Potencia%20-%20dos%20NPN%20e%20IRFZ44N.pdsprj) en Proteus y seleccioná la **segunda hoja, CCT001**, en la lista de hojas del esquema. La primera hoja contiene la interfaz de laboratorio y puede ser la que abra por defecto.

En CCT001 están Q3 y Q2, dos 2N2222A, el MOSFET Q1, la resistencia de compuerta R2 de 22 Ω, D1 1N4007 y el modelo de bobina con L1 de 1 mH y R1 de 26 Ω. En esta copia, Q1 muestra IRFZ44N y usa el modelo SPICE `irfz44n` de IRPOWER. El identificador interno del símbolo compatible sigue siendo IRLZ44N. También está disponible el [banco de dos NPN original](Levitacion%20-%20Banco%20dos%20NPN.pdsprj).

## Etapa del ADC0808

Abrí [Levitación - Desde Laboratorio 12.pdsprj](Levitacion%20-%20Desde%20Laboratorio%2012.pdsprj) y buscá **U8, ADC0808**, en CCT000. Es un esquema editable con lógica de habilitación, registros y sondas sobre los ocho bits. El cursor de **RV1** suministra el voltaje variable a **IN1, pin 27**, e IN0 va a tierra en este banco. El proyecto conserva componentes de la interfaz original de Laboratorio 12.

Para el montaje con **un solo Hall SS49E en IN0, pin 26**, usá el [Fritzing editable](../02-fritzing/MicroAstra%20-%20Montaje%20integrado.fzz), el [esquema](../02-fritzing/MicroAstra%20-%20Esquema.png) y el [mapa de adaptadores y JP1](../02-fritzing/Jumpers%20JP1%20ADC0808.png). El banco Proteus permite examinar la conversión y el bus con la entrada analógica equivalente. La lectura de la FPGA por JP1 se comprueba aparte en [ModelSim](../04-evidencias/ModelSim%20-%20ADC0808.log) con el bus emulado.

## Qué se verificó

Proteus exportó las redes de ambos esquemas y PROSPICE aceptó los dos listados de conexiones en una comprobación sin interfaz gráfica. Esta ejecución verifica la carga de los listados. Las formas de onda y la levitación física se documentan mediante pruebas separadas.
