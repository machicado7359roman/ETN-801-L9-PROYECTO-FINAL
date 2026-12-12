# Montaje para documentar en Fritzing

Usar la DE10-Standard en un bloque JP1 y dos dominios digitales unidos por adaptación de nivel. El Hall se alimenta a 5 V y el driver de potencia usa una fuente externa de 12 V con tierra común. La adquisición final contempla **un Hall en IN0**. IN1 queda para un potenciómetro de prueba. La vista de protoboard debe mostrar dónde termina cada mazo.

| Origen | Adaptación y destino |
|---|---|
| Hall OUT | ADC0808 IN0, pin 26 |
| Cursor del potenciómetro de prueba | ADC0808 IN1, pin 27. Extremos a 5 V y GND |
| JP1-13, A15 | De 3,3 V a 5 V. En el dominio de 5 V llega a ADD A 25 y al selector |
| JP1-14 RD y JP1-16 P | De 3,3 V a 5 V. Entradas de la lógica de OE |
| JP1-9 A13 y JP1-10 A14 | Usar si se añade decodificación del bus compartido |
| JP1-17 CLOCK | De 3,3 V a 5 V y a pin 10 |
| JP1-18 START/ALE | De 3,3 V a 5 V y a pines 6 y 22, unidos después de adaptar |
| ADC0808 pines 17, 14, 15, 8, 18, 19, 20, 21 | D0 a D7, respectivamente. Adaptar de 5 V a 3,3 V antes de JP1-1 a JP1-8 |
| ADC0808 OE, pin 9 | Salida de la lógica con alto compatible con el ADC. Comprueba al menos 3,5 V con VCC de 5 V |
| ADC0808 EOC, pin 7 | Punto de prueba para medir fin de conversión |
| ADC0808 alimentación y referencias | Pin 11 VCC y 12 REF+ a 5 V. Pin 13 GND y 16 REF− a tierra. Desacoplo junto al integrado |
| Canales no usados y selección superior | Pines 28, 1, 2, 3, 4, 5, 24 y 23 a GND |
| JP1-19 PWM | Entrada de 4,7 kΩ de Q3. Q2 lleva 1 kΩ a 12 V en colector y 22 Ω en serie hacia G del IRFZ44N |
| IRFZ44N D | Retorno de bobina y ánodo del diodo. Otro terminal de la bobina y banda del diodo a +12 V |
| IRFZ44N S, JP1-12 | Tierra común |

## Comprobaciones antes de cerrar el plano

- **Bus dedicado.** La lógica de las capturas simplifica a OE = RD × P. A15 sigue seleccionando IN0 o IN1.
- **Bus compartido.** Añadir A13 × no A14 a OE. Verificar direcciones 2000 y A000 con las demás salidas en alta impedancia. Habilitar el traductor de datos de acuerdo con la dirección del bus si se conservan escrituras.
- **Niveles.** La familia 74LS puede quedar por debajo del alto mínimo del ADC. Una salida 74HCT32 de 5 V después de las AND LS permite conservar la lógica y entregar un alto CMOS a OE. CLOCK, START/ALE y A15 también requieren comprobar el nivel real.
- **Firmware.** Las versiones 2.6 y 2.7 leen el ADC integrado por J15. La versión 2.8 lee el ADC0808 por JP1 mediante F004 y START/ALE. JP1-19 conserva el PWM. El banco Proteus de Laboratorio 12 usa IN1 como entrada de ensayo. El montaje de este mapa usa IN0.
- **Alimentación.** Si los adaptadores existentes alimentan 16 canales, esta asignación usa 8 de entrada y 5 de salida para el ADC dedicado. Con decodificación adicional A13/A14 usa 15 en total, sin contar EOC. Confirmar el módulo y su dirección antes de cablear.
