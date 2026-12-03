-- Conversion de las dos tensiones del joystick con el XADC del Artix-7.
--
-- Usa la primitiva XADC directamente (sin IP Wizard), en modo secuenciador
-- continuo, leyendo dos entradas auxiliares del conector JXADC de la Nexys 4 DDR:
--   Eje X -> VAUX3  (JXADC pin 1 = A13 (+), pin 7 = A14 (-))
--   Eje Y -> VAUX10 (JXADC pin 2 = A15 (+), pin 8 = A16 (-))
--
-- OJO: el XADC en modo unipolar mide de 0 a 1,0 V (1 V -> 4095). La salida del
-- joystick (0..3,3 V) tiene que pasar por un divisor antes de entrar al JXADC.
--
-- Filtrado: promediado de 16 muestras hecho por el propio XADC (INIT_40/INIT_4B).
--
-- Cada vez que el XADC termina una conversion (EOC) se lee el resultado por el
-- DRP: la direccion del registro de estado coincide con el numero de canal.
-- El dato util son los 12 bits altos de DO.
--
-- SIN RESET: el joystick es independiente del reset del sistema. El XADC
-- arranca solo al programar la FPGA y los registros usan su valor inicial.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library unisim;
use unisim.vcomponents.all;

entity xadc_joystick is
  generic (
    SIM_FILE : string := "joystick_xadc_estimulo.txt"  -- solo para simulacion
  );
  port (
    clk      : in  std_logic;              -- 100 MHz (DCLK del XADC)
    vauxp3   : in  std_logic;              -- eje X (+)
    vauxn3   : in  std_logic;              -- eje X (-) -> GND
    vauxp10  : in  std_logic;              -- eje Y (+)
    vauxn10  : in  std_logic;              -- eje Y (-) -> GND
    x_raw    : out unsigned(11 downto 0);  -- 0..4095
    x_valido : out std_logic;              -- pulso de 1 ciclo con muestra nueva de X
    y_raw    : out unsigned(11 downto 0);
    y_valido : out std_logic
  );
end entity xadc_joystick;

architecture estructural of xadc_joystick is
  -- Numero de canal del XADC = 16 + n para VAUXn
  constant CANAL_X : std_logic_vector(4 downto 0) := "10011";  -- 16 + 3  = 0x13
  constant CANAL_Y : std_logic_vector(4 downto 0) := "11010";  -- 16 + 10 = 0x1A

  signal s_vauxp, s_vauxn : std_logic_vector(15 downto 0);
  signal s_canal     : std_logic_vector(4 downto 0);
  signal s_canal_reg : std_logic_vector(4 downto 0) := (others => '0');
  signal s_eoc       : std_logic;
  signal s_drdy      : std_logic;
  signal s_do        : std_logic_vector(15 downto 0);
  signal s_daddr     : std_logic_vector(6 downto 0);

  signal s_x, s_y    : unsigned(11 downto 0) := to_unsigned(2048, 12);
  signal s_xv, s_yv  : std_logic := '0';
begin

  -- Solo se usan VAUX3 y VAUX10, el resto a '0'
  process (vauxp3, vauxn3, vauxp10, vauxn10)
  begin
    s_vauxp     <= (others => '0');
    s_vauxn     <= (others => '0');
    s_vauxp(3)  <= vauxp3;
    s_vauxn(3)  <= vauxn3;
    s_vauxp(10) <= vauxp10;
    s_vauxn(10) <= vauxn10;
  end process;

  -- Lectura del resultado: la direccion DRP es el propio numero de canal
  s_daddr <= "00" & s_canal;

  u_xadc : XADC
    generic map (
      -- Reg. config 0: promediado de 16 muestras (AVG = 01), unipolar, continuo
      INIT_40 => X"1000",
      -- Reg. config 1: secuenciador continuo (SEQ = 0010), alarmas desactivadas,
      -- calibracion de offset y ganancia activada
      INIT_41 => X"21AF",
      -- Reg. config 2: ADCCLK = DCLK / 4 = 25 MHz (maximo 26 MHz)
      INIT_42 => X"0400",
      -- Secuencia: canal de calibracion + VAUX3 + VAUX10
      INIT_48 => X"0001",
      INIT_49 => X"0408",  -- bits 3 y 10 -> VAUX3 y VAUX10
      -- Promediado activado para VAUX3 y VAUX10
      INIT_4A => X"0000",
      INIT_4B => X"0408",
      -- Todos unipolares
      INIT_4C => X"0000",
      INIT_4D => X"0000",
      -- Tiempo de adquisicion extendido para las auxiliares (fuente de alta impedancia)
      INIT_4E => X"0000",
      INIT_4F => X"0408",
      SIM_DEVICE       => "7SERIES",
      SIM_MONITOR_FILE => SIM_FILE
    )
    port map (
      -- DRP
      DCLK      => clk,
      DEN       => s_eoc,              -- leer en cuanto acaba cada conversion
      DWE       => '0',
      DADDR     => s_daddr,
      DI        => (others => '0'),
      DO        => s_do,
      DRDY      => s_drdy,
      -- Control
      RESET     => '0',              -- el XADC no se resetea nunca
      CONVST    => '0',
      CONVSTCLK => '0',
      -- Entradas analogicas
      VP        => '0',
      VN        => '0',
      VAUXP     => s_vauxp,
      VAUXN     => s_vauxn,
      -- Estado
      CHANNEL   => s_canal,
      EOC       => s_eoc,
      EOS       => open,
      BUSY      => open,
      ALM       => open,
      OT        => open,
      MUXADDR   => open,
      JTAGBUSY     => open,
      JTAGLOCKED   => open,
      JTAGMODIFIED => open
    );

  -- Se guarda el canal en el EOC porque DRDY llega unos ciclos despues
  process (clk)
  begin
    if rising_edge(clk) then
      s_xv <= '0';
      s_yv <= '0';
      if s_eoc = '1' then
        s_canal_reg <= s_canal;
      end if;
      if s_drdy = '1' then
        if s_canal_reg = CANAL_X then
          s_x  <= unsigned(s_do(15 downto 4));
          s_xv <= '1';
        elsif s_canal_reg = CANAL_Y then
          s_y  <= unsigned(s_do(15 downto 4));
          s_yv <= '1';
        end if;
      end if;
    end if;
  end process;

  x_raw    <= s_x;
  x_valido <= s_xv;
  y_raw    <= s_y;
  y_valido <= s_yv;

end architecture estructural;
