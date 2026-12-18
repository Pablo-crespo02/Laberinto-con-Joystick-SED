-- Top: sistema joystick + servos (top_joystick_servos, sin modificar)
--      + CRONOMETRO en dos displays:
--
--   Display externo 5641AS (Pmod JC = segmentos, JD = digitos):  M.SS.d
--     D1 = unidad de minuto, D2 = decenas de segundo, D3 = unidades de segundo,
--     D4 = decimas de segundo. Cuenta hasta 9.59.9 y se para.
--   Display de la placa (6 digitos de la derecha):  0M.SS.cc  (mismo crono)
--
-- Botones:
--   Boton del joystick (JOY_SW) -> pone el crono a cero y lo ARRANCA
--                                  (inicia o reinicia, este parado o contando)
--   BTNC (N17)                  -> pone el crono a cero y lo PARA
--   BTNU                        -> calibra el joystick (con la palanca en reposo)
--
-- El boton del joystick ya NO calibra: a top_joystick_servos se le pasa
-- JOY_SW = '1' (sin pulsar), asi que su calibracion solo responde a BTNU.
--
-- LEDs:
--   LED(0) 1 Hz (vivo) | LED(1) BTNU pulsado | LED(2) cambia al calibrar
--   LED(3) encendido mientras el temporizador cuenta
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top_laberinto_temporizador is
  generic (
    INVERTIR_X : boolean  := false;
    INVERTIR_Y : boolean  := false;
    DESVIO_MAX : positive := 25_000
  );
  port (
    CLK100MHZ    : in  std_logic;
    CPU_RESETN   : in  std_logic;
    BTNU         : in  std_logic;   -- calibrar
    BTNC         : in  std_logic;   -- temporizador a cero (N17)
    JOY_SW       : in  std_logic;   -- iniciar temporizador (activo bajo)
    vauxp3       : in  std_logic;
    vauxn3       : in  std_logic;
    vauxp10      : in  std_logic;
    vauxn10      : in  std_logic;
    UART_RXD_OUT : out std_logic;
    SERVO_X      : out std_logic;
    SERVO_Y      : out std_logic;
    SEG          : out std_logic_vector(6 downto 0);   -- display placa: CG..CA
    DP           : out std_logic;
    AN           : out std_logic_vector(7 downto 0);
    EXT_SEG      : out std_logic_vector(6 downto 0);   -- 5641AS: G..A (Pmod JC)
    EXT_DP       : out std_logic;                      -- 5641AS: DP   (Pmod JC10)
    EXT_DIG      : out std_logic_vector(3 downto 0);   -- 5641AS: D4..D1 (Pmod JD)
    LED          : out std_logic_vector(3 downto 0)
  );
end entity top_laberinto_temporizador;

architecture estructural of top_laberinto_temporizador is
  signal s_tick_1khz, s_tick_100hz : std_logic;

  signal s_joy_n, s_joy_sync, s_joy_filt, s_iniciar     : std_logic;
  signal s_btnc_sync, s_btnc_filt, s_poner_a_cero       : std_logic;

  signal s_md, s_mu, s_sd, s_su, s_cd, s_cu : unsigned(3 downto 0);
  signal s_en_marcha : std_logic;
  signal s_digitos   : std_logic_vector(31 downto 0);
begin

  ---------------------------------------------------------------------------
  -- Joystick + servos + UART (sin modificar). Su boton de calibrar = BTNU.
  ---------------------------------------------------------------------------
  u_base : entity work.top_joystick_servos
    generic map (INVERTIR_X => INVERTIR_X, INVERTIR_Y => INVERTIR_Y, DESVIO_MAX => DESVIO_MAX)
    port map (
      CLK100MHZ => CLK100MHZ, CPU_RESETN => CPU_RESETN,
      BTNU => BTNU, JOY_SW => '1',        -- el boton del joystick ya no calibra
      vauxp3 => vauxp3, vauxn3 => vauxn3, vauxp10 => vauxp10, vauxn10 => vauxn10,
      UART_RXD_OUT => UART_RXD_OUT, SERVO_X => SERVO_X, SERVO_Y => SERVO_Y,
      LED => LED(2 downto 0)
    );

  ---------------------------------------------------------------------------
  -- Bases de tiempo: 1 kHz (antirrebote) y 100 Hz (centesimas)
  ---------------------------------------------------------------------------
  u_presc_1khz : entity work.prescaler
    generic map (DIVISOR => 100_000)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz);

  u_presc_100hz : entity work.prescaler
    generic map (DIVISOR => 1_000_000)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_100hz);

  ---------------------------------------------------------------------------
  -- Boton del joystick -> iniciar (activo bajo: se invierte)
  ---------------------------------------------------------------------------
  s_joy_n <= not JOY_SW;
  u_sync_joy : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => s_joy_n, sync_out => s_joy_sync);
  u_debo_joy : entity work.antirrebote
    generic map (ESTABLE_MS => 20)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz, entrada => s_joy_sync, salida => s_joy_filt);
  u_flanco_joy : entity work.detector_flanco
    port map (clk => CLK100MHZ, reset => '0', entrada => s_joy_filt, pulso => s_iniciar);

  ---------------------------------------------------------------------------
  -- BTNC -> poner a cero
  ---------------------------------------------------------------------------
  u_sync_btnc : entity work.sincronizador
    port map (clk => CLK100MHZ, reset => '0', async_in => BTNC, sync_out => s_btnc_sync);
  u_debo_btnc : entity work.antirrebote
    generic map (ESTABLE_MS => 20)
    port map (clk => CLK100MHZ, reset => '0', tick => s_tick_1khz, entrada => s_btnc_sync, salida => s_btnc_filt);
  u_flanco_btnc : entity work.detector_flanco
    port map (clk => CLK100MHZ, reset => '0', entrada => s_btnc_filt, pulso => s_poner_a_cero);

  ---------------------------------------------------------------------------
  -- Temporizador y display
  ---------------------------------------------------------------------------
  u_temp : entity work.temporizador
    generic map (MINUTOS_MAX => 9)       -- el 5641AS solo tiene un digito de minutos
    port map (
      clk => CLK100MHZ, tick => s_tick_100hz,
      iniciar => s_iniciar, poner_a_cero => s_poner_a_cero,
      min_dec => s_md, min_uni => s_mu, seg_dec => s_sd, seg_uni => s_su,
      cen_dec => s_cd, cen_uni => s_cu, en_marcha => s_en_marcha
    );

  -- Digitos (k = 0 el de la derecha):  7 6 | 5 4 . 3 2 . 1 0
  --                                     - - | M M . S S . c c
  s_digitos <= "0000" & "0000" &
               std_logic_vector(s_md) & std_logic_vector(s_mu) &
               std_logic_vector(s_sd) & std_logic_vector(s_su) &
               std_logic_vector(s_cd) & std_logic_vector(s_cu);

  u_display : entity work.display_7seg
    port map (
      clk     => CLK100MHZ,
      digitos => s_digitos,
      apagado => "11000000",     -- los dos de la izquierda apagados
      puntos  => "00010100",     -- punto tras los minutos (4) y tras los segundos (2)
      seg     => SEG, dp => DP, an => AN
    );

  -- Display externo 5641AS:  D1 . D2 D3 . D4  =  M . S S . d
  u_display_ext : entity work.display_5641as
    port map (
      clk    => CLK100MHZ,
      d1     => s_mu,      -- unidad de minuto
      d2     => s_sd,      -- decenas de segundo
      d3     => s_su,      -- unidades de segundo
      d4     => s_cd,      -- decimas de segundo
      puntos => "0101",    -- punto tras D1 (minutos) y tras D3 (segundos)
      seg    => EXT_SEG, dp => EXT_DP, dig => EXT_DIG
    );

  LED(3) <= s_en_marcha;

end architecture estructural;
