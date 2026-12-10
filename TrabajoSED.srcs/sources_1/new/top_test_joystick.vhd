-- Top de PRUEBA del joystick real (no sustituye a top_laberinto).
--
-- Lee el joystick KY-023 por el JXADC, acondiciona los dos ejes y envia los
-- valores al PC por el USB (UART, 115200 baudios, 8N1) 10 veces por segundo:
--
--   X raw=2048 pos=+0000 | Y raw=1966 pos=-0042
--
-- Calibracion: pulsar el boton del propio joystick (o BTNU) con la palanca
-- en reposo. El boton pasa por sincronizador + antirrebote + detector_flanco.
--
-- LEDs:
--   LED(0): parpadea a 1 Hz -> la FPGA esta funcionando
--   LED(1): boton de calibrar pulsado (joystick o BTNU), ya filtrado
--   LED(2): cambia de estado en cada calibracion
--
-- CPU_RESETN solo reinicia el envio por UART: el joystick no tiene reset.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_test_joystick is
  generic (
    DIV_1KHZ      : positive := 100_000;      -- tick de 1 ms para el antirrebote
    DIV_1HZ       : positive := 100_000_000;  -- LED de "vivo"
    ESTABLE_MS    : positive := 20;
    PERIODO_ENVIO : positive := 10_000_000    -- 100 ms entre lineas
  );
  port (
    CLK100MHZ    : in  std_logic;
    CPU_RESETN   : in  std_logic;  -- activo a nivel bajo
    BTNU         : in  std_logic;  -- calibrar (alternativa al boton del joystick)
    JOY_SW       : in  std_logic;  -- boton del KY-023, activo a nivel BAJO (pull-up)
    vauxp3       : in  std_logic;  -- eje X (JXADC 1)
    vauxn3       : in  std_logic;  -- JXADC 7 -> GND
    vauxp10      : in  std_logic;  -- eje Y (JXADC 2)
    vauxn10      : in  std_logic;  -- JXADC 8 -> GND
    UART_RXD_OUT : out std_logic;  -- FPGA -> PC
    LED          : out std_logic_vector(2 downto 0)
  );
end entity top_test_joystick;

architecture estructural of top_test_joystick is
  signal s_reset_n_sync : std_logic;
  signal s_reset        : std_logic;
  signal s_tick_1khz    : std_logic;
  signal s_tick_1hz     : std_logic;

  signal s_joy_n : std_logic;  -- boton del joystick invertido (1 = pulsado)
  signal s_joy_sync, s_joy_filt, s_joy_p : std_logic;
  signal s_btnu_sync, s_btnu_filt, s_btnu_p : std_logic;
  signal s_calibrar : std_logic;

  signal s_x_raw, s_y_raw : unsigned(11 downto 0);
  signal s_pos_x, s_pos_y : signed(12 downto 0);

  signal s_led_1hz : std_logic := '0';
  signal s_led_cal : std_logic := '0';
begin

  -- Reset (solo para el monitor UART)
  u_sync_reset : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => CPU_RESETN, sync_out => s_reset_n_sync);
  s_reset <= not s_reset_n_sync;

  -- Bases de tiempo (libres, sin reset)
  u_presc_1khz : entity work.prescaler
    generic map (DIVISOR => DIV_1KHZ)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz);

  u_presc_1hz : entity work.prescaler
    generic map (DIVISOR => DIV_1HZ)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1hz);

  -- Boton del joystick: activo a nivel bajo -> se invierte (1 = pulsado)
  s_joy_n <= not JOY_SW;
  u_sync_joy : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => s_joy_n, sync_out => s_joy_sync);
  u_debo_joy : entity work.antirrebote
    generic map (ESTABLE_MS => ESTABLE_MS)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz, entrada => s_joy_sync, salida => s_joy_filt);
  u_flanco_joy : entity work.detector_flanco
    port map (clk => CLK100MHZ, reset => '0', entrada => s_joy_filt, pulso => s_joy_p);

  -- BTNU: misma cadena (activo a nivel alto)
  u_sync_btnu : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => BTNU, sync_out => s_btnu_sync);
  u_debo_btnu : entity work.antirrebote
    generic map (ESTABLE_MS => ESTABLE_MS)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz, entrada => s_btnu_sync, salida => s_btnu_filt);
  u_flanco_btnu : entity work.detector_flanco
    port map (clk => CLK100MHZ, reset => '0', entrada => s_btnu_filt, pulso => s_btnu_p);

  s_calibrar <= s_joy_p or s_btnu_p;

  -- Joystick: XADC + acondicionamiento
  u_joystick : entity work.joystick
    generic map (CENTRO_INI => 2048, ZONA_MUERTA => 40, LIMITE => 1800)
    port map (
      clk => CLK100MHZ, calibrar => s_calibrar,
      vauxp3 => vauxp3, vauxn3 => vauxn3, vauxp10 => vauxp10, vauxn10 => vauxn10,
      x_raw => s_x_raw, y_raw => s_y_raw,
      pos_x => s_pos_x, pos_y => s_pos_y,
      x_valido => open, y_valido => open
    );

  -- Envio de los valores al PC
  u_monitor : entity work.monitor_joystick
    generic map (PERIODO_ENVIO => PERIODO_ENVIO)
    port map (
      clk => CLK100MHZ, reset => s_reset,
      x_raw => s_x_raw, y_raw => s_y_raw,
      pos_x => s_pos_x, pos_y => s_pos_y,
      tx => UART_RXD_OUT
    );

  -- LEDs
  process (CLK100MHZ)
  begin
    if rising_edge(CLK100MHZ) then
      if s_tick_1hz = '1' then
        s_led_1hz <= not s_led_1hz;
      end if;
      if s_calibrar = '1' then
        s_led_cal <= not s_led_cal;
      end if;
    end if;
  end process;

  LED(0) <= s_led_1hz;
  LED(1) <= s_joy_filt or s_btnu_filt;
  LED(2) <= s_led_cal;

end architecture estructural;
