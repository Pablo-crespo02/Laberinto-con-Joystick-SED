# Laberinto inclinable controlado por joystick (FPGA)

> 🚧 **Proyecto en desarrollo.** La arquitectura, el diseño y la documentación pueden cambiar a medida que avance el trabajo.

Sistema digital en VHDL sobre una FPGA Artix-7 (placa **Digilent Nexys 4 DDR**). El usuario mueve un joystick analógico y la FPGA controla dos servomotores que inclinan un laberinto en los ejes X e Y para guiar una bola hasta la salida.

Proyecto académico de la asignatura **Sistemas Electrónicos Digitales (SED)**, Universidad Politécnica de Madrid (ETSIDI).

## Objetivo

Diseñar, verificar e implementar en hardware un sistema de control en tiempo real que integre:

- **Adquisición de señales analógicas**: lectura de la posición del joystick con el convertidor analógico-digital integrado en la FPGA.
- **Procesado digital**: acondicionamiento de la señal (calibración, filtrado de ruido y limitación de rango) para obtener un control suave y estable.
- **Actuación**: generación de señales PWM para posicionar los dos servomotores.
- **Interfaz de usuario y depuración**: tratamiento de pulsadores y envío de datos al PC por puerto serie para supervisar el sistema en tiempo real.

## Enfoque de diseño

- Diseño **modular y jerárquico** en VHDL, con bloques parametrizables y reutilizables.
- **Verificación por simulación** de cada bloque con *testbenches* antes de pasar a la placa.
- Pruebas **incrementales en hardware**: cada parte del sistema se valida por separado antes de integrarla.
- Diseño síncrono a **100 MHz**, con atención a la sincronización de entradas externas y al cumplimiento de *timing*.

## Herramientas y hardware

- **Lenguaje:** VHDL
- **Entorno:** Xilinx Vivado
- **Placa:** Digilent Nexys 4 DDR (Artix-7)
- **Periféricos:** joystick analógico de dos ejes, dos servomotores y comunicación serie con PC

## Equipo

- Javier Monrió
- Gonzalo Castro
- Pablo Crespo

---

*Este README se actualizará con diagramas, instrucciones de uso e imágenes del montaje cuando el proyecto esté terminado.*
