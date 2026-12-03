# ============================================================================
# Graficas del testbench joystick_tb (XADC + acondicionamiento, dos ejes)
#
# Uso (con la simulacion de joystick_tb ya abierta en Vivado), en la consola Tcl:
#   source [get_property DIRECTORY [current_project]]/TrabajoSED.srcs/sim_1/new/joystick_tb_ondas.tcl
#
# Tramos: 0-400 us reposo (calibra a 300 us) | 400-800 extremos | 800-1200 ruido
#         1200-1600 medio | 1600-2000 poco
# ============================================================================
set tb /joystick_tb

catch {create_wave_config "joystick_tb"}

proc como_curva {w} {
  catch {set_property DISPLAY_STYLE analog  $w}
  catch {set_property DISPLAY_HEIGHT 150    $w}
}

add_wave_divider "CONTROL"
add_wave $tb/calibrar

add_wave_divider "XADC (lecturas 0..4095)"
add_wave $tb/x_valido
add_wave $tb/y_valido
como_curva [add_wave -radix unsigned $tb/x_raw]
como_curva [add_wave -radix unsigned $tb/y_raw]

add_wave_divider "SALIDA ACONDICIONADA (-1800..+1800)"
como_curva [add_wave -radix dec $tb/pos_x]
como_curva [add_wave -radix dec $tb/pos_y]

add_wave_divider "INTERNOS DEL XADC (para depurar)"
add_wave             $tb/dut/u_xadc/s_eoc
add_wave -radix hex  $tb/dut/u_xadc/s_canal
add_wave             $tb/dut/u_xadc/s_drdy
add_wave -radix unsigned $tb/dut/u_acond_x/s_centro
add_wave -radix unsigned $tb/dut/u_acond_y/s_centro

restart
run all
puts "Listo: pulsa 'Zoom Fit' para ver los 2 ms completos."
