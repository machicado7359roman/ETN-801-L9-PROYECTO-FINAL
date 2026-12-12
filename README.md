# ETN 801 L9 · Proyecto final de levitación magnética

Prototipo de levitación magnética con Microsex en una FPGA Cyclone V DE10-Standard. Universidad Mayor de San Andrés, Facultad de Ingeniería, Ingeniería Electrónica.

**Integrantes del equipo**

- Roman Abner Machicado Arequipa
- Joel Angel Vargas Paz

El montaje, la electrónica y las pruebas de levitación forman parte del trabajo grupal de ETN 801. Ambos integrantes figuran en la portada del informe.

[**Ver la demostración técnica en YouTube**](https://www.youtube.com/watch?v=SDbvnxEHOBo)

| Entregable | Material |
|---|---|
| **10.1 · Informe académico** | [PDF](01-informe/informe_final_levitacion.pdf) y [fuente LaTeX](01-informe/informe_final_levitacion.tex) |
| **10.2 · Fritzing** | [Proyecto editable, protoboard, esquema y mapa JP1](02-fritzing) |
| **10.3 · Simulación** | [Proyectos editables de potencia y ADC0808, con instrucciones para abrirlos](03-simulacion) |
| **10.4 · Evidencia técnica** | [Capturas VGA, osciloscopio y reportes de Quartus y ModelSim](04-evidencias) |
| **10.5 · Pitch técnico** | [Video publicado](https://www.youtube.com/watch?v=SDbvnxEHOBo) |
| **Código y firmware** | [Versiones Quartus y programas Microsex](05-fpga-microsex) |

## Versión de entrega · ADC0808 externo por JP1

El Hall va a **IN0 (pin 26)** del ADC0808. Los adaptadores enlazan el dominio de 5 V de la interfaz de laboratorio y los GPIO de 3,3 V. Microsex lee el Hall por `F004` y escribe el mando automático por `F007`.

| Archivo de la versión 2.8 | Uso |
|---|---|
| [SOF 2.8](05-fpga-microsex/2.8/MicroAstra%202.8%20-%20ADC0808%20Hall%20unico.sof) | Programa la Cyclone V para el ADC0808 por JP1. |
| [Lectura del Hall](05-fpga-microsex/2.8/vhdl/00_lectura_adc0808.asm) | Verifica la lectura en VGA con PWM en cero. |
| [PWM manual de banco](05-fpga-microsex/2.8/vhdl/05_pwm_teclado_banco.asm) | Ajusta de 0 a 12 % por teclado. |
| [PWM manual de rango completo](05-fpga-microsex/2.8/vhdl/04_pwm_teclado.asm) | Ajusta de 0 a 100 % para comprobar JP1-19 con la etapa de potencia desconectada. |
| [P](05-fpga-microsex/2.8/vhdl/07_p_captura_adc0808.asm), [PD](05-fpga-microsex/2.8/vhdl/09_pd_captura_adc0808.asm) y [PID](05-fpga-microsex/2.8/vhdl/10_pid_captura_adc0808.asm) | Control automático con captura de referencia al pulsar F5. |

Para el mando manual, cargá el SOF y el ASM elegido, pulsá F3 y F5, y ajustá desde el oscilograma. Re Pág y Av Pág cambian 1 punto porcentual. Las flechas cambian 0,1. F6 corta la salida. Para el automático, sujetá el imán en la altura objetivo al pulsar F5 y comprobá el sentido de la corrección.

## Alcance de la evidencia

- **Banco físico.** Caracterización del Hall, PWM en JP1-19, comprobación de compuerta, parada con F6 y ensayo de sostén con el disco sujeto.
- **Simulación.** Adquisición con bus ADC0808 emulado, respuesta de P, PD y PID, oscilograma de cuatro pulsos y mando manual de rango completo. Desde `05-fpga-microsex/2.8/vhdl`, ejecutá `do pruebas/control_adc0808.do` para reproducir las pruebas de control.
- **Montaje de entrega.** El [mapa de cableado](02-fritzing/Mapa%20de%20cableado.md) indica los dominios de tensión y los pines. Las versiones [2.6](05-fpga-microsex/2.6) y [2.7](05-fpga-microsex/2.7) y el archivo `banco_j15_pwm.sof` se conservan como respaldo de ensayo.
