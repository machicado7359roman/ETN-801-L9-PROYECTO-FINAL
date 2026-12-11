# ETN 801 L9 PROYECTO FINAL

Proyecto de **levitación magnética con Microsex en FPGA Cyclone V**. Universidad Mayor de San Andrés, Facultad de Ingeniería, Ingeniería Electrónica.

![Bobina, disco de neodimio y sensor Hall de la maqueta](01-informe/imagenes/final_maqueta_foto.png)

| Carpeta | Contenido |
|---|---|
| [01 · Informe](01-informe) | Informe en PDF y LaTeX, con sus figuras |
| [02 · Fritzing](02-fritzing) | Montaje editable, vistas de protoboard y esquema, y mapa de redes |
| [03 · Simulación](03-simulacion) | Banco de potencia en Proteus y resultados del modelo PID |
| [04 · Evidencias](04-evidencias) | Capturas VGA, gráficas y reportes de ModelSim y Quartus |
| [05 · FPGA y Microsex](05-fpga-microsex) | Fuentes VHDL, banco de pruebas, código ASM y archivo de banco |
| [06 · Presentación](06-presentacion) | Diapositivas de feria |
| [07 · Video técnico](07-video-tecnico) | Guion y preparación de las tomas de la demostración |

## Estado de la demostración

- **Verificado en laboratorio.** Lectura Hall por el ADC integrado J15 de la DE10-Standard, PWM de JP1-19, parada F6 y ajuste de sostén con el disco sujeto.
- **Verificado en simulación HDL.** Panel de historial Hall, referencia y PWM, accesible con Shift+F12. La variante gráfica pasó ModelSim y el análisis y elaboración de Quartus.
- **Pendiente en la maqueta.** Validación del ADC0808 externo, calibración repetible, ejecución en lazo cerrado y grabación del pitch técnico con ambos integrantes.

El archivo `banco_j15_pwm.sof` corresponde al banco físico de lectura y PWM manual. La carpeta VHDL documenta la variante gráfica y su simulación. El modelo PID numérico se incluye como estudio reproducible.

Para continuar el proyecto, agregá mediciones en `04-evidencias` y actualizá el informe y la ficha de estado cuando se cierre cada prueba.

## Reproducir las capturas del panel

Abrí ModelSim en la carpeta `05-fpga-microsex/vhdl` y ejecutá `do pruebas/hall.do`. El banco verifica las señales y genera tres cuadros en hexadecimal. Desde esa misma carpeta se pueden reconstruir las imágenes y repetir el modelo PID con `python ../../03-simulacion/graficas_panel.py ../../04-evidencias`. El parámetro del banco acelera el muestreo gráfico durante la simulación. La ventana de 1,92 s es la especificación del panel a 50 MHz.
