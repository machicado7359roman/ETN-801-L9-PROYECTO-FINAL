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

## Versiones para banco

| Versión | Adquisición y modo de uso |
|---|---|
| [**2.6 · J15 y cuatro pulsos**](05-fpga-microsex/2.6) | ADC integrado. Mando manual de 0 a 12 % y control automático con captura de referencia. Incluye P, PD y PID comentados. |
| [**2.7 · Mando manual completo**](05-fpga-microsex/2.7) | ADC integrado. Mando por teclado de 0 a 100 % para comprobar JP1-19 con la etapa de potencia desconectada. |
| [**2.8 · ADC0808 externo**](05-fpga-microsex/2.8) | Hall único en IN0, pin 26. Los ocho bits llegan por JP1. El ASM de diagnóstico deja el PWM apagado. |

Para el manual, cargá el SOF y el `04_pwm_teclado.asm` de la misma versión, pulsá F3 y F5 y ajustá desde el oscilograma. Re Pág y Av Pág cambian 1 punto porcentual. Las flechas cambian 0,1. F6 corta la salida.

Para el control automático, usá el [SOF 2.6 con J15](05-fpga-microsex/2.6) y la variante [P](05-fpga-microsex/2.6/vhdl/07_p_captura_mas_correccion.asm), [PD](05-fpga-microsex/2.6/vhdl/09_pd_captura_j15.asm) o [PID](05-fpga-microsex/2.6/vhdl/10_pid_captura_j15.asm). Sujetá el imán en la altura objetivo al pulsar F5 y verificá el sentido de corrección en VGA antes de liberarlo.

## Alcance de la evidencia

- **Banco físico.** Lectura Hall por J15, PWM en JP1-19, comprobación de compuerta, parada con F6 y ensayo de sostén con el disco sujeto.
- **Simulación.** Oscilograma de cuatro pulsos, mando hasta 100 %, programas P, PD y PID en Microsex y lectura del ADC0808 con el bus emulado. Desde `05-fpga-microsex/2.6/vhdl`, `do pruebas/pid_j15.do` verifica el PD y el PID.
- **Comprobaciones pendientes en los archivos.** Captura física simultánea de los dos lados de los adaptadores, recuperación medida con el disco libre y validación física del ADC0808. Los reportes de Quartus documentan las advertencias de temporización de VGA.

Las versiones anteriores están conservadas en `05-fpga-microsex/asm`, `05-fpga-microsex/vhdl` y `banco_j15_pwm.sof`.
