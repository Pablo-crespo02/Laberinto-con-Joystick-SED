# ============================================================================
# Graficas del testbench traduccion_tb
#
# Uso (con la simulacion de traduccion_tb abierta), en la consola Tcl:
#   source [get_property DIRECTORY [current_project]]/TrabajoSED.srcs/sim_1/new/traduccion_tb_ondas.tcl
# ============================================================================
set tb /traduccion_tb

catch {create_wave_config "traduccion_tb"}

proc como_curva {w} {
  catch {set_property DISPLAY_STYLE analog  $w}
  catch {set_property DISPLAY_HEIGHT 150    $w}
}

add_wave_divider "CONTROL DEL TEST"
add_wave -radix dec $tb/caso
add_wave -radix dec $tb/n_errores

add_wave_divider "ENTRADA: posicion (-1800..+1800)"
add_wave $tb/pos_valido
como_curva [add_wave -radix dec $tb/pos]

add_wave_divider "SALIDA: anchura del pulso"
add_wave $tb/ancho_valido
add_wave -radix unsigned $tb/ancho
como_curva [add_wave $tb/ancho_ms]
como_curva [add_wave $tb/ancho_inv_ms]

restart
run all
puts "Listo: pulsa 'Zoom Fit'."
