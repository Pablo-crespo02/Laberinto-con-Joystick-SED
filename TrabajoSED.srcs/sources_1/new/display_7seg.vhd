-- Controlador del display de 7 segmentos de 8 digitos de la Nexys A7.
--
-- Los 8 digitos comparten los segmentos (CA..CG, DP): se enciende un digito
-- cada vez (anodo a '0') y se van alternando muy rapido. Cada digito esta
-- encendido 2^14 ciclos (164 us); los 8 se recorren cada 1,3 ms (~760 Hz),
-- asi que el ojo los ve todos encendidos a la vez.
--
-- Segmentos y anodos son activos a nivel BAJO.
--   seg(0) = CA (a) ... seg(6) = CG (g)
--
--        a
--      f   b
--        g
--      e   c
--        d   dp
--
-- Entradas:
--   digitos : 8 cifras de 4 bits; digito k = digitos(4k+3 downto 4k), k=0 el de la derecha
--   apagado : bit k = '1' -> digito k apagado
--   puntos  : bit k = '1' -> punto decimal del digito k encendido
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity display_7seg is
  port (
    clk     : in  std_logic;
    digitos : in  std_logic_vector(31 downto 0);
    apagado : in  std_logic_vector(7 downto 0);
    puntos  : in  std_logic_vector(7 downto 0);
    seg     : out std_logic_vector(6 downto 0);   -- CG..CA, activo bajo
    dp      : out std_logic;                      -- activo bajo
    an      : out std_logic_vector(7 downto 0)    -- activo bajo
  );
end entity display_7seg;

architecture behavioral of display_7seg is
  signal s_refresco : unsigned(16 downto 0) := (others => '0');
  signal s_seg      : std_logic_vector(6 downto 0) := (others => '1');
  signal s_dp       : std_logic := '1';
  signal s_an       : std_logic_vector(7 downto 0) := (others => '1');

  -- Cifra 0..9 -> segmentos "gfedcba" activos a nivel bajo
  function a_segmentos (c : unsigned(3 downto 0)) return std_logic_vector is
  begin
    case to_integer(c) is
      when 0 => return "1000000";
      when 1 => return "1111001";
      when 2 => return "0100100";
      when 3 => return "0110000";
      when 4 => return "0011001";
      when 5 => return "0010010";
      when 6 => return "0000010";
      when 7 => return "1111000";
      when 8 => return "0000000";
      when 9 => return "0010000";
      when others => return "0111111";   -- un guion: valor no valido
    end case;
  end function;

begin

  process (clk)
    variable k : natural range 0 to 7;
  begin
    if rising_edge(clk) then
      s_refresco <= s_refresco + 1;
      k := to_integer(s_refresco(16 downto 14));   -- digito que toca

      s_an    <= (others => '1');
      s_an(k) <= '0';
      if apagado(k) = '1' then
        s_seg <= (others => '1');
        s_dp  <= '1';
      else
        s_seg <= a_segmentos(unsigned(digitos(4 * k + 3 downto 4 * k)));
        s_dp  <= not puntos(k);
      end if;
    end if;
  end process;

  seg <= s_seg;
  dp  <= s_dp;
  an  <= s_an;

end architecture behavioral;
