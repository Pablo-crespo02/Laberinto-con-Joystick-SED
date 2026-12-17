-- Top: JOYSTICK -> TRADUCCION -> PWM -> SERVOS (un servo por eje) + CONTROL META.
--
--   JXADC --> joystick --> pos_x --> traduccion --> adaptador --> servo_pwm --> SERVO_X
--             (XADC +      pos_y --> traduccion --> adaptador --> servo_pwm --> SERVO_Y
--              acond.)
--
--   SENSOR_IR --> control_meta --> s_flag_pelota --> LED(3) (enclavado hasta reset)
--                              --> s_timer_en    (listo para el temporizador)
--
-- Reutiliza joystick, traduccion, servo_pwm, monitor_joystick, control_meta,
-- sincronizador, antirrebote, detector_flanco y prescaler.
--
-- ADAPTADOR (traduccion -> servo_pwm):
--   'traduccion' da la anchura del pulso en ciclos (125 000..175 000 por defecto),
--   pero 'servo_pwm' recibe un indice de 8 bits y calcula
--       anchura = PULSO_MIN + indice * PASO
--   Aqui se configura servo_pwm para que el indice 127 sea exactamente el centro:
--       PASO      = ceil(DESVIO_MAX / 127)          (197 ciclos con DESVIO_MAX = 25 000)
--       PULSO_MIN = CENTRO_PULSO - 127 * PASO       (124 981 ciclos)
--   y el adaptador calcula  indice = 127 + round((anchura - CENTRO_PULSO) / PASO),
--   limitado a 0..254. Resolucion: 197 ciclos = 1,97 us por paso, por debajo de
--   lo que un servo normal es capaz de distinguir.
--
-- ARRANQUE: servo_pwm empieza con su anchura minima durante el primer periodo.
-- Para que el servo no de un tiron al encender, las salidas se mantienen a '0'
-- durante el primer periodo (20 ms): el servo no recibe pulso y no se mueve.
--
-- Igual que en top_test_joystick:
--   - Calibrar: boton del joystick o BTNU (con la palanca en reposo).
--   - UART a 115200 baudios con los valores del joystick (10 lineas/s).
--   - LED(0) parpadea a 1 Hz, LED(1) boton pulsado, LED(2) cambia al calibrar,
--     LED(3) se enciende y queda enclavado cuando el sensor IR detecta la bola.
--   - CPU_RESETN reinicia el envio por UART y el control de meta. Joystick,
--     traduccion y servos no tienen reset.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_joystick_servos is
  generic (
    -- Joystick
    ZONA_MUERTA   : natural  := 40;
    LIMITE        : positive := 1800;
    -- Servos (ciclos de 10 ns)
    CENTRO_PULSO  : positive := 150_000;     -- 1,5 ms: servo centrado
    DESVIO_MAX    : positive := 25_000;      -- +-0,25 ms: inclinacion maxima
    INVERTIR_X    : boolean  := false;       -- true si el servo X gira al reves
    INVERTIR_Y    : boolean  := false;       -- true si el servo Y gira al reves
    SERVO_PERIODO : positive := 2_000_000;   -- 20 ms
    -- Control de meta (sensor IR)
    IR_FILTRO_MS  : positive := 4;           -- filtro antirrebote IR (ms)
    -- Varios
    DIV_1KHZ      : positive := 100_000;
    DIV_1HZ       : positive := 100_000_000;
    ESTABLE_MS    : positive := 20;
    PERIODO_ENVIO : positive := 10_000_000;
    SIM_FILE      : string   := "joystick_xadc_estimulo.txt"   -- solo simulacion
  );
  port (
    CLK100MHZ    : in  std_logic;
    CPU_RESETN   : in  std_logic;
    BTNU         : in  std_logic;
    JOY_SW       : in  std_logic;   -- activo a nivel bajo (pull-up)
    SENSOR_IR    : in  std_logic;   -- Pmod JA pin 2, activo a nivel bajo
    vauxp3       : in  std_logic;
    vauxn3       : in  std_logic;
    vauxp10      : in  std_logic;
    vauxn10      : in  std_logic;
    UART_RXD_OUT : out std_logic;
    SERVO_X      : out std_logic;   -- Pmod JB pin 1
    SERVO_Y      : out std_logic;   -- Pmod JB pin 2
    LED          : out std_logic_vector(3 downto 0)
  );
end entity top_joystick_servos;

architecture estructural of top_joystick_servos is

  -- Configuracion de servo_pwm para que el indice 127 sea el centro exacto
  constant PASO_SERVO      : positive := (DESVIO_MAX + 126) / 127;            -- redondeo hacia arriba
  constant PULSO_MIN_SERVO : positive := CENTRO_PULSO - 127 * PASO_SERVO;
  -- Dividir entre PASO_SERVO = multiplicar por M y desplazar 20 bits
  constant BITS_DIV        : natural  := 20;
  constant M_DIV           : positive := (2**BITS_DIV + PASO_SERVO / 2) / PASO_SERVO;

  -- Reset (monitor UART y control de meta)
  signal s_reset_n_sync, s_reset : std_logic;

  -- Tiempos y boton de calibrar
  signal s_tick_1khz, s_tick_1hz : std_logic;
  signal s_joy_n, s_joy_sync, s_joy_filt, s_joy_p    : std_logic;
  signal s_btnu_sync, s_btnu_filt, s_btnu_p          : std_logic;
  signal s_calibrar : std_logic;

  -- Joystick
  signal s_x_raw, s_y_raw   : unsigned(11 downto 0);
  signal s_pos_x, s_pos_y   : signed(12 downto 0);
  signal s_x_valido, s_y_valido : std_logic;

  -- Por eje: 0 = X, 1 = Y
  type t_ancho  is array (0 to 1) of unsigned(17 downto 0);
  type t_indice is array (0 to 1) of unsigned(7 downto 0);
  signal s_ancho   : t_ancho;
  signal s_ancho_v : std_logic_vector(0 to 1);
  signal s_indice  : t_indice := (others => to_unsigned(127, 8));   -- centro
  signal s_pwm     : std_logic_vector(0 to 1);

  -- Arranque: salidas a '0' durante el primer periodo
  signal s_cuenta_arranque : natural range 0 to SERVO_PERIODO - 1 := 0;
  signal s_habilitado      : std_logic := '0';

  -- Control de meta (sensor IR)
  signal s_flag_pelota : std_logic;
  signal s_timer_en    : std_logic;  -- se conectara al enable del temporizador

  -- LEDs
  signal s_led_1hz : std_logic := '0';
  signal s_led_cal : std_logic := '0';
  
  
begin

  assert PULSO_MIN_SERVO > 0 and 127 * PASO_SERVO >= DESVIO_MAX
    report "top_joystick_servos: configuracion de servos incorrecta" severity failure;


  -- Reset, bases de tiempo y boton de calibrar (igual que top_test_joystick)
  u_sync_reset : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => CPU_RESETN, sync_out => s_reset_n_sync);
  s_reset <= not s_reset_n_sync;

  u_presc_1khz : entity work.prescaler
    generic map (DIVISOR => DIV_1KHZ)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz);
  u_presc_1hz : entity work.prescaler
    generic map (DIVISOR => DIV_1HZ)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1hz);

  s_joy_n <= not JOY_SW;
  u_sync_joy : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => s_joy_n, sync_out => s_joy_sync);
  u_debo_joy : entity work.antirrebote
    generic map (ESTABLE_MS => ESTABLE_MS)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz, entrada => s_joy_sync, salida => s_joy_filt);
  u_flanco_joy : entity work.detector_flanco
    port map (clk => CLK100MHZ, reset => '0', entrada => s_joy_filt, pulso => s_joy_p);

  u_sync_btnu : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => BTNU, sync_out => s_btnu_sync);
  u_debo_btnu : entity work.antirrebote
    generic map (ESTABLE_MS => ESTABLE_MS)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz, entrada => s_btnu_sync, salida => s_btnu_filt);
  u_flanco_btnu : entity work.detector_flanco
    port map (clk => CLK100MHZ, reset => '0', entrada => s_btnu_filt, pulso => s_btnu_p);

  s_calibrar <= s_joy_p or s_btnu_p;


  -- Conversion (XADC) + acondicionamiento
  u_joystick : entity work.joystick
    generic map (CENTRO_INI => 2048, ZONA_MUERTA => ZONA_MUERTA, LIMITE => LIMITE,
                 SIM_FILE => SIM_FILE)
    port map (
      clk => CLK100MHZ, calibrar => s_calibrar,
      vauxp3 => vauxp3, vauxn3 => vauxn3, vauxp10 => vauxp10, vauxn10 => vauxn10,
      x_raw => s_x_raw, y_raw => s_y_raw,
      pos_x => s_pos_x, pos_y => s_pos_y,
      x_valido => s_x_valido, y_valido => s_y_valido
    );


  -- Traduccion: posicion -> anchura de pulso (ciclos)
  u_trad_x : entity work.traduccion
    generic map (LIMITE => LIMITE, CENTRO_PULSO => CENTRO_PULSO,
                 DESVIO_MAX => DESVIO_MAX, INVERTIR => INVERTIR_X)
    port map (clk => CLK100MHZ, pos_valido => s_x_valido, pos => s_pos_x,
              ancho => s_ancho(0), ancho_valido => s_ancho_v(0));

  u_trad_y : entity work.traduccion
    generic map (LIMITE => LIMITE, CENTRO_PULSO => CENTRO_PULSO,
                 DESVIO_MAX => DESVIO_MAX, INVERTIR => INVERTIR_Y)
    port map (clk => CLK100MHZ, pos_valido => s_y_valido, pos => s_pos_y,
              ancho => s_ancho(1), ancho_valido => s_ancho_v(1));

  ---------------------------------------------------------------------------
  -- Adaptador: anchura (ciclos) -> indice de 8 bits para servo_pwm
  --   indice = 127 + round((anchura - CENTRO_PULSO) / PASO_SERVO), en 0..254
  ---------------------------------------------------------------------------
  gen_adaptador : for i in 0 to 1 generate
    process (CLK100MHZ)
      variable v_desv : signed(18 downto 0);   -- anchura - centro
      variable v_prod : signed(41 downto 0);   -- v_desv * M_DIV
      variable v_idx  : integer;
    begin
      if rising_edge(CLK100MHZ) then
        if s_ancho_v(i) = '1' then
          v_desv := signed('0' & std_logic_vector(s_ancho(i))) - to_signed(CENTRO_PULSO, 19);
          v_prod := v_desv * to_signed(M_DIV, 23);
          v_idx  := 127 + to_integer(resize(shift_right(v_prod + 2**(BITS_DIV - 1), BITS_DIV), 20));
          if v_idx < 0 then
            v_idx := 0;
          elsif v_idx > 254 then
            v_idx := 254;
          end if;
          s_indice(i) <= to_unsigned(v_idx, 8);
        end if;
      end if;
    end process;
  end generate;

  -- Generador PWM 
  gen_pwm : for i in 0 to 1 generate
    u_servo : entity work.servo_pwm
      generic map (PERIODO => SERVO_PERIODO, PULSO_MIN => PULSO_MIN_SERVO, PASO => PASO_SERVO)
      port map (clk => CLK100MHZ, reset => '0', pos => s_indice(i), pwm_out => s_pwm(i));
  end generate;

  -- Arranque: no se envian pulsos durante el primer periodo de 20 ms
  process (CLK100MHZ)
  begin
    if rising_edge(CLK100MHZ) then
      if s_habilitado = '0' then
        if s_cuenta_arranque = SERVO_PERIODO - 1 then
          s_habilitado <= '1';
        else
          s_cuenta_arranque <= s_cuenta_arranque + 1;
        end if;
      end if;
    end if;
  end process;

  SERVO_X <= s_pwm(0) and s_habilitado;
  SERVO_Y <= s_pwm(1) and s_habilitado;


  --Control de meta (deteccion de paso de bola y enclavamiento de flags)
  u_control_meta : entity work.control_meta
    generic map (
      IR_FILTRO_MS => IR_FILTRO_MS
    )
    port map (
      clk         => CLK100MHZ,
      reset       => s_reset,
      tick_1khz   => s_tick_1khz,
      sensor_ir   => SENSOR_IR,
      flag_pelota => s_flag_pelota,
      timer_en    => s_timer_en
    );


  -- Monitor por UART
  u_monitor : entity work.monitor_joystick
    generic map (PERIODO_ENVIO => PERIODO_ENVIO)
    port map (
      clk => CLK100MHZ, reset => s_reset,
      x_raw => s_x_raw, y_raw => s_y_raw, pos_x => s_pos_x, pos_y => s_pos_y,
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
  LED(3) <= s_flag_pelota;

end architecture estructural;
