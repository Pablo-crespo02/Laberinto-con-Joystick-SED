# ============================================================================
# Graficas del testbench acond_eje_tb
#
# Uso (con la simulacion de acond_eje_tb ya abierta en Vivado), en la consola Tcl:
#   source [get_property DIRECTORY [current_project]]/TrabajoSED.srcs/sim_1/new/acond_eje_tb_ondas.tcl
#
# Crea una ventana de ondas ordenada, pone los numeros en decimal, dibuja
# dato / pos / esperado como curvas (analog) y relanza la simulacion entera.
# ============================================================================
set tb /acond_eje_tb

# Ventana de ondas nueva
catch {create_wave_config "acond_eje_tb"}

# Dibuja una senal como curva (si la version de Vivado no lo admite, se ignora)
proc como_curva {w} {
  catch {set_property DISPLAY_STYLE analog  $w}
  catch {set_property DISPLAY_HEIGHT 150    $w}
}

add_wave_divider "CONTROL DEL TEST"
add_wave -radix dec $tb/caso
add_wave -radix dec $tb/n_errores

add_wave_divider "ENTRADA (lo que manda el 'XADC falso')"
add_wave $tb/dato_valido
add_wave $tb/calibrar
como_curva [add_wave -radix unsigned $tb/dato]

add_wave_divider "INTERNOS DEL MODULO"
add_wave -radix unsigned $tb/dut/s_centro
add_wave -radix dec      $tb/dut/s_dif

add_wave_divider "SALIDA"
add_wave $tb/pos_valido
como_curva [add_wave -radix dec $tb/pos]
como_curva [add_wave -radix dec $tb/esperado]

# Las senales solo se graban desde que se anaden: relanzar desde 0
restart
run all
puts "Listo: pulsa 'Zoom Fit' para ver los 170 us completos."
