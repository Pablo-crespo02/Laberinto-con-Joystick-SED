# ============================================================================
# Graficas del testbench top_joystick_servos_tb
#
# Uso (con la simulacion de top_joystick_servos_tb abierta), en la consola Tcl:
#   source [get_property DIRECTORY [current_project]]/TrabajoSED.srcs/sim_1/new/top_joystick_servos_tb_ondas.tcl
# ============================================================================
set tb /top_joystick_servos_tb
set d  $tb/dut

catch {create_wave_config "top_joystick_servos_tb"}

proc como_curva {w} {
  catch {set_property DISPLAY_STYLE analog  $w}
  catch {set_property DISPLAY_HEIGHT 120    $w}
}

add_wave_divider "1. XADC (0..4095)"
como_curva [add_wave -radix unsigned $d/s_x_raw]
como_curva [add_wave -radix unsigned $d/s_y_raw]

add_wave_divider "2. ACONDICIONAMIENTO (-1800..+1800)"
como_curva [add_wave -radix dec $d/s_pos_x]
como_curva [add_wave -radix dec $d/s_pos_y]

add_wave_divider "3. TRADUCCION (ciclos) y ADAPTADOR (indice 0..254)"
add_wave -radix unsigned $d/s_ancho
add_wave -radix unsigned $d/s_indice

add_wave_divider "4. PWM -> SERVOS"
add_wave $d/s_habilitado
add_wave $tb/servo_x
add_wave $tb/servo_y
add_wave $tb/ancho_x_ms
add_wave $tb/ancho_y_ms

restart
run all
puts "Listo: pulsa 'Zoom Fit'."
