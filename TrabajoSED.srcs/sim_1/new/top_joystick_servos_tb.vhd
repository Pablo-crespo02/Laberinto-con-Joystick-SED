-- Testbench de la cadena completa: XADC -> acondicionamiento -> traduccion
-- -> adaptador -> servo_pwm -> SERVO_X / SERVO_Y   (top_joystick_servos)
--
-- Las tensiones del joystick salen del fichero joystick_servos_estimulo.txt.
-- Para que la simulacion no dure demasiado, el periodo del PWM se reduce a
-- 2 ms (en la placa son 20 ms). La anchura de los pulsos es la real (1,25..1,75 ms).
--
-- Los periodos empiezan en 0, 2, 4, 6 y 8 ms. Cada tramo de tension empieza
-- al menos 0,5 ms antes del periodo que lo mide, para que el XADC se estabilice:
--
--   Periodo | Tension X / Y      | Situacion          | Pulso X        | Pulso Y
--   0 ms    | 0,5 / 0,5 V        | arranque           | ninguno        | ninguno
--   2 ms    | 0,5 / 0,5 V        | reposo             | 1,50000 ms     | 1,50000 ms
--   4 ms    | 1,0 / 0,0 V        | extremos           | 1,75019 ms     | 1,24981 ms
--   6 ms    | 0,75 / 0,25 V      | inclinacion media  | ~1,63593 ms    | ~1,36407 ms
--   8 ms    | 0,48 / 0,52 V      | inclinacion minima | ~1,49409 ms    | ~1,50591 ms
--
-- Reposo y extremos deben ser exactos (zona muerta y saturacion). En los otros
-- se admite +-1 paso del servo (197 ciclos = 1,97 us) por el redondeo del XADC.
--
-- Se comprueba ademas que cada pulso empieza al principio de su periodo.
-- Hay que ejecutar con "run all" (unos 10 ms; tarda varios minutos por el XADC).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_joystick_servos_tb is
end entity top_joystick_servos_tb;

architecture sim of top_joystick_servos_tb is
  constant T_CLK    : time := 10 ns;
  constant PERIODO  : positive := 200_000;            -- 2 ms en simulacion
  constant T_PERIODO : time := PERIODO * T_CLK;
  constant ESTIMULO : string := "../../../../TrabajoSED.srcs/sim_1/new/joystick_servos_estimulo.txt";

  type t_valores is array (1 to 4) of integer;
  -- Anchuras esperadas (ciclos) en los periodos de 2, 4, 6 y 8 ms
  constant ESPERADO_X : t_valores := (150_000, 175_019, 163_593, 149_409);
  constant ESPERADO_Y : t_valores := (150_000, 124_981, 136_407, 150_591);
  constant TOLERANCIA : t_valores := (0, 0, 197, 197);

  signal clk : std_logic := '0';
  signal servo_x, servo_y, uart, led0, led1, led2 : std_logic;
  signal fin : boolean := false;

  -- Para la forma de onda y el resumen
  signal ancho_x_ms, ancho_y_ms : real := 0.0;
  signal errores_x, errores_y   : natural := 0;
  signal hecho_x, hecho_y       : boolean := false;

begin

  dut : entity work.top_joystick_servos
    generic map (SERVO_PERIODO => PERIODO, SIM_FILE => ESTIMULO)
    port map (
      CLK100MHZ => clk, CPU_RESETN => '1', BTNU => '0', JOY_SW => '1',
      vauxp3 => '0', vauxn3 => '0', vauxp10 => '0', vauxn10 => '0',
      UART_RXD_OUT => uart, SERVO_X => servo_x, SERVO_Y => servo_y,
      LED(0) => led0, LED(1) => led1, LED(2) => led2
    );

  clk <= not clk after T_CLK / 2 when not fin else '0';

  -- Mide los pulsos de SERVO_X
  medir_x : process
    variable t_subida : time;
    variable ciclos   : integer;
    variable errores  : natural := 0;
  begin
    -- Arranque: no debe haber ningun pulso durante el primer periodo
    wait for T_PERIODO - 1 us;
    if servo_x /= '0' or servo_x'last_event < T_PERIODO - 1 us then
      errores := errores + 1;
      report "SERVO_X: hay pulso durante el primer periodo (arranque)" severity error;
    end if;

    for k in 1 to 4 loop
      wait until rising_edge(servo_x);
      t_subida := now;
      wait until falling_edge(servo_x);
      ciclos := (now - t_subida) / T_CLK;
      ancho_x_ms <= real(ciclos) / 100_000.0;

      if abs(ciclos - ESPERADO_X(k)) > TOLERANCIA(k) then
        errores := errores + 1;
        report "SERVO_X periodo " & integer'image(2 * k) & " ms: " & integer'image(ciclos) &
               " ciclos, esperado " & integer'image(ESPERADO_X(k)) severity error;
      else
        report "SERVO_X periodo " & integer'image(2 * k) & " ms: " & integer'image(ciclos) &
               " ciclos OK" severity note;
      end if;
      if abs(t_subida - k * T_PERIODO) > 50 ns then
        errores := errores + 1;
        report "SERVO_X: el pulso no empieza al principio del periodo" severity error;
      end if;
    end loop;
    errores_x <= errores;
    hecho_x   <= true;
    wait;
  end process;

  -- Mide los pulsos de SERVO_Y (igual que X)
  medir_y : process
    variable t_subida : time;
    variable ciclos   : integer;
    variable errores  : natural := 0;
  begin
    wait for T_PERIODO - 1 us;
    if servo_y /= '0' or servo_y'last_event < T_PERIODO - 1 us then
      errores := errores + 1;
      report "SERVO_Y: hay pulso durante el primer periodo (arranque)" severity error;
    end if;

    for k in 1 to 4 loop
      wait until rising_edge(servo_y);
      t_subida := now;
      wait until falling_edge(servo_y);
      ciclos := (now - t_subida) / T_CLK;
      ancho_y_ms <= real(ciclos) / 100_000.0;

      if abs(ciclos - ESPERADO_Y(k)) > TOLERANCIA(k) then
        errores := errores + 1;
        report "SERVO_Y periodo " & integer'image(2 * k) & " ms: " & integer'image(ciclos) &
               " ciclos, esperado " & integer'image(ESPERADO_Y(k)) severity error;
      else
        report "SERVO_Y periodo " & integer'image(2 * k) & " ms: " & integer'image(ciclos) &
               " ciclos OK" severity note;
      end if;
      if abs(t_subida - k * T_PERIODO) > 50 ns then
        errores := errores + 1;
        report "SERVO_Y: el pulso no empieza al principio del periodo" severity error;
      end if;
    end loop;
    errores_y <= errores;
    hecho_y   <= true;
    wait;
  end process;

  -- Resumen y fin
  resumen : process
  begin
    wait until hecho_x and hecho_y;
    if errores_x + errores_y = 0 then
      report "top_joystick_servos_tb: TODOS LOS CASOS OK" severity note;
    else
      report "top_joystick_servos_tb: " & integer'image(errores_x + errores_y) & " ERRORES"
        severity error;
    end if;
    fin <= true;
    wait;
  end process;

end architecture sim;
