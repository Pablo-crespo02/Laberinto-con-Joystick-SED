-- Testbench de integracion: XADC + acondicionamiento de los dos ejes.
--
-- El modelo de simulacion del XADC no lee los pines: lee las tensiones de un
-- fichero de estimulo (SIM_MONITOR_FILE). Ese fichero es
-- joystick_xadc_estimulo.txt y define esta secuencia (X = VAUX3, Y = VAUX10):
--
--      0 us .. 400 us : X = 0,500 V  Y = 0,500 V   (reposo)   -> se calibra a 300 us
--    400 us .. 800 us : X = 1,000 V  Y = 0,000 V   (extremos)  -> +1800 / -1800
--    800 us ..1200 us : X = 0,505 V  Y = 0,495 V   (ruido)     -> 0 / 0
--   1200 us ..1600 us : X = 0,750 V  Y = 0,250 V   (medio)     -> ~ +984 / -984
--   1600 us ..2000 us : X = 0,480 V  Y = 0,520 V   (poco)      -> ~ -42 / +42
--
-- Cuentas: codigo = V * 4096 (1 V satura en 4095). Con centro 2048 y ZM = 40:
--   0,75 V -> 3072 - 2048 - 40 = 984 ;  0,48 V -> 1966 - 2048 + 40 = -42
--
-- Hay que ejecutar con "run all" (dura 2 ms de simulacion).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity joystick_tb is
end entity joystick_tb;

architecture sim of joystick_tb is
  constant T_CLK : time := 10 ns;
  -- Ruta relativa a la carpeta donde corre xsim (TrabajoSED.sim/sim_1/behav/xsim).
  -- Si el XADC no encuentra el fichero, poned aqui la ruta absoluta con '/'.
  constant ESTIMULO : string := "../../../../TrabajoSED.srcs/sim_1/new/joystick_xadc_estimulo.txt";
  constant TOL      : integer := 8;  -- cuentas de tolerancia del ADC

  signal clk      : std_logic := '0';
  signal calibrar : std_logic := '0';
  signal x_raw, y_raw       : unsigned(11 downto 0);
  signal pos_x, pos_y       : signed(12 downto 0);
  signal x_valido, y_valido : std_logic;
  signal fin : boolean := false;
begin

  dut : entity work.joystick
    generic map (CENTRO_INI => 2048, ZONA_MUERTA => 40, LIMITE => 1800, SIM_FILE => ESTIMULO)
    port map (
      clk => clk, calibrar => calibrar,
      vauxp3 => '0', vauxn3 => '0', vauxp10 => '0', vauxn10 => '0',  -- el modelo usa el fichero
      x_raw => x_raw, y_raw => y_raw,
      pos_x => pos_x, pos_y => pos_y,
      x_valido => x_valido, y_valido => y_valido
    );

  clk <= not clk after T_CLK / 2 when not fin else '0';

  estimulos : process
    variable errores : natural := 0;

    procedure comprueba (nombre : in string; valor, esperado, tol : in integer) is
    begin
      if abs(valor - esperado) > tol then
        errores := errores + 1;
        report nombre & ": " & integer'image(valor) &
               " (esperado " & integer'image(esperado) &
               " +- " & integer'image(tol) & ")" severity error;
      else
        report nombre & ": " & integer'image(valor) & " OK" severity note;
      end if;
    end procedure;

  begin
    -- Reposo: el XADC deberia dar ~2048 en los dos ejes
    wait for 300 us;
    comprueba("Reposo x_raw", to_integer(x_raw), 2048, TOL);
    comprueba("Reposo y_raw", to_integer(y_raw), 2048, TOL);
    assert x_valido'last_event < 100 us
      report "No llegan muestras nuevas de X (revisar EOC/DRP)" severity error;

    -- Calibrar en reposo
    wait until rising_edge(clk);
    calibrar <= '1';
    wait until rising_edge(clk);
    calibrar <= '0';

    -- Extremos (saturacion exacta, sin tolerancia)
    wait for 750 us - now;
    comprueba("Extremo pos_x", to_integer(pos_x),  1800, 0);
    comprueba("Extremo pos_y", to_integer(pos_y), -1800, 0);

    -- Ruido dentro de la zona muerta
    wait for 1150 us - now;
    comprueba("Ruido pos_x", to_integer(pos_x), 0, 0);
    comprueba("Ruido pos_y", to_integer(pos_y), 0, 0);

    -- Posicion intermedia
    wait for 1550 us - now;
    comprueba("Medio pos_x", to_integer(pos_x),  984, TOL);
    comprueba("Medio pos_y", to_integer(pos_y), -984, TOL);

    -- Poco desplazamiento (justo fuera de la zona muerta)
    wait for 1950 us - now;
    comprueba("Poco pos_x", to_integer(pos_x), -42, TOL);
    comprueba("Poco pos_y", to_integer(pos_y),  42, TOL);

    if errores = 0 then
      report "joystick_tb: TODOS LOS CASOS OK" severity note;
    else
      report "joystick_tb: " & integer'image(errores) & " ERRORES" severity error;
    end if;
    fin <= true;
    wait;
  end process;

end architecture sim;
