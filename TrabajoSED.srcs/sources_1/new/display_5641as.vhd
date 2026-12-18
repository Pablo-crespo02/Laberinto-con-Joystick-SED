-- Controlador del display externo 5641AS (4 digitos, CATODO COMUN).
--
-- Diferencias con el display de la placa:
--   - Segmentos (A..G, DP) activos a nivel ALTO: '1' = encendido.
--   - Digitos (D1..D4, catodos comunes) activos a nivel BAJO: '0' = digito encendido.
--   - 4 digitos: D1 es el de la izquierda.
--
-- Multiplexado: cada digito esta encendido 2^15 ciclos (328 us); los 4 se
-- recorren cada 1,3 ms (~760 Hz), asi que se ven todos encendidos a la vez.
-- Segmentos y digito cambian en el mismo flanco (los dos salen de registros).
--
-- Entradas:
--   d1..d4  : cifras 0..9 (otro valor muestra un guion)
--   puntos  : puntos(0) = punto de D1 ... puntos(3) = punto de D4 ('1' = encendido)
-- Salidas (conectadas como en el esquema):
--   seg(0)=A seg(1)=B seg(2)=C seg(3)=D seg(4)=E seg(5)=F seg(6)=G, dp
--   dig(0)=D1 ... dig(3)=D4
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity display_5641as is
  port (
    clk    : in  std_logic;
    d1     : in  unsigned(3 downto 0);
    d2     : in  unsigned(3 downto 0);
    d3     : in  unsigned(3 downto 0);
    d4     : in  unsigned(3 downto 0);
    puntos : in  std_logic_vector(3 downto 0);
    seg    : out std_logic_vector(6 downto 0);   -- G..A, activo alto
    dp     : out std_logic;                      -- activo alto
    dig    : out std_logic_vector(3 downto 0)    -- D4..D1, activo bajo
  );
end entity display_5641as;

architecture behavioral of display_5641as is
  signal s_refresco : unsigned(16 downto 0) := (others => '0');
  signal s_seg      : std_logic_vector(6 downto 0) := (others => '0');
  signal s_dp       : std_logic := '0';
  signal s_dig      : std_logic_vector(3 downto 0) := (others => '1');

  -- Cifra 0..9 -> segmentos "gfedcba" activos a nivel ALTO
  function a_segmentos (c : unsigned(3 downto 0)) return std_logic_vector is
  begin
    case to_integer(c) is
      when 0 => return "0111111";
      when 1 => return "0000110";
      when 2 => return "1011011";
      when 3 => return "1001111";
      when 4 => return "1100110";
      when 5 => return "1101101";
      when 6 => return "1111101";
      when 7 => return "0000111";
      when 8 => return "1111111";
      when 9 => return "1101111";
      when others => return "1000000";   -- guion
    end case;
  end function;

begin

  process (clk)
    variable k : natural range 0 to 3;
  begin
    if rising_edge(clk) then
      s_refresco <= s_refresco + 1;
      k := to_integer(s_refresco(16 downto 15));   -- digito que toca (0 = D1)

      s_dig    <= (others => '1');   -- todos apagados...
      s_dig(k) <= '0';               -- ...menos el que toca
      case k is
        when 0      => s_seg <= a_segmentos(d1);
        when 1      => s_seg <= a_segmentos(d2);
        when 2      => s_seg <= a_segmentos(d3);
        when others => s_seg <= a_segmentos(d4);
      end case;
      s_dp <= puntos(k);
    end if;
  end process;

  seg <= s_seg;
  dp  <= s_dp;
  dig <= s_dig;

end architecture behavioral;
