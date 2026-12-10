-- Acondicionamiento de UN eje del joystick (se instancia dos veces: X e Y).
--
--   dato (0..4095, unsigned 12 bits, del XADC)
--     -> 1. restar centro          -> dif  (signed 13 bits, -4095..+4095)
--     -> 2. zona muerta            -> |dif| <= ZONA_MUERTA da 0; fuera se resta
--                                     ZONA_MUERTA para que no salte de 0 a ZM+1
--     -> 3. saturacion             -> recorte a +-LIMITE (salidas maximas iguales)
--   pos (signed 13 bits, -LIMITE..+LIMITE)
--
-- El filtrado se hace en el propio XADC (promediado), no aqui.
--
-- SIN RESET: el joystick es independiente del reset del sistema. Los registros
-- toman su valor inicial al programar/encender la FPGA y despues solo cambian
-- con las muestras del XADC y con la calibracion.
--
-- Calibracion: un pulso de 1 ciclo en 'calibrar' copia la ultima muestra
-- recibida al registro de centro. Al programar la FPGA el centro vale CENTRO_INI.
--
-- Condicion para que la saturacion funcione en ambos sentidos:
--   LIMITE < centro - ZONA_MUERTA   y   LIMITE < (4095 - centro) - ZONA_MUERTA
-- (si no, uno de los dos lados nunca llega a +-LIMITE).
--
-- Latencia: 2 ciclos de clk desde dato_valido hasta pos_valido.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity acond_eje is
  generic (
    CENTRO_INI  : natural  := 2048;  -- centro por defecto (0,5 V en el XADC)
    ZONA_MUERTA : natural  := 40;    -- cuentas que se ignoran alrededor del centro
    LIMITE      : positive := 1800   -- salida maxima en valor absoluto
  );
  port (
    clk         : in  std_logic;
    calibrar    : in  std_logic;               -- pulso: centro <= ultima muestra
    dato_valido : in  std_logic;               -- pulso: hay muestra nueva en 'dato'
    dato        : in  unsigned(11 downto 0);   -- 0..4095
    pos         : out signed(12 downto 0);     -- -LIMITE..+LIMITE
    pos_valido  : out std_logic                -- pulso: 'pos' se acaba de actualizar
  );
end entity acond_eje;

architecture behavioral of acond_eje is
  -- Valores iniciales: los que toman los registros al programar la FPGA
  signal s_centro : unsigned(11 downto 0) := to_unsigned(CENTRO_INI, 12);
  signal s_ultimo : unsigned(11 downto 0) := to_unsigned(CENTRO_INI, 12);
  signal s_dif    : signed(12 downto 0)   := (others => '0');
  signal s_v1     : std_logic := '0';
  signal s_pos    : signed(12 downto 0)   := (others => '0');
  signal s_v2     : std_logic := '0';
begin

  process (clk)
    variable v_dif : integer range -4096 to 4095;
    variable v_t   : integer range -4096 to 4095;
  begin
    if rising_edge(clk) then
      -- Calibracion: el centro pasa a ser la ultima muestra recibida
      if calibrar = '1' then
        s_centro <= s_ultimo;
      end if;

      -- Etapa 1: guardar muestra y restar el centro (12 bits unsigned -> 13 bits signed)
      s_v1 <= dato_valido;
      if dato_valido = '1' then
        s_ultimo <= dato;
        s_dif    <= signed('0' & dato) - signed('0' & s_centro);
      end if;

      -- Etapa 2: zona muerta + saturacion
      s_v2 <= s_v1;
      if s_v1 = '1' then
        v_dif := to_integer(s_dif);
        if v_dif > ZONA_MUERTA then
          v_t := v_dif - ZONA_MUERTA;        -- empieza en 1 justo al salir de la zona
        elsif v_dif < -ZONA_MUERTA then
          v_t := v_dif + ZONA_MUERTA;
        else
          v_t := 0;                          -- dentro de la zona muerta
        end if;

        if v_t > LIMITE then
          v_t := LIMITE;
        elsif v_t < -LIMITE then
          v_t := -LIMITE;
        end if;

        s_pos <= to_signed(v_t, 13);
      end if;
    end if;
  end process;

  pos        <= s_pos;
  pos_valido <= s_v2;

end architecture behavioral;
