-- Conversor de binario (0..4095) a 4 digitos decimales (miles, centenas,
-- decenas, unidades), por restas sucesivas.
--
-- Ejemplo: 2048 -> resta 1000 dos veces (miles=2), 100 cero veces (centenas=0),
--          10 cuatro veces (decenas=4), resto 8 (unidades=8).
--
-- Tarda como maximo 4 + 9 + 9 + 1 = 23 ciclos. Se hace por pasos (y no de golpe)
-- para que la logica entre cada registro sea corta y cumpla tiempos a 100 MHz.
--
-- Uso: pulso de 1 ciclo en 'empezar' con el valor en 'valor'. 'ocupado' sube en
-- el ciclo siguiente; cuando baja, los digitos son validos y se mantienen hasta
-- la siguiente conversion.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity bin2bcd is
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    empezar  : in  std_logic;
    valor    : in  unsigned(11 downto 0);
    ocupado  : out std_logic;
    miles    : out unsigned(3 downto 0);
    centenas : out unsigned(3 downto 0);
    decenas  : out unsigned(3 downto 0);
    unidades : out unsigned(3 downto 0)
  );
end entity bin2bcd;

architecture behavioral of bin2bcd is
  type t_estado is (REPOSO, MIL, CIEN, DIEZ);
  signal s_estado : t_estado := REPOSO;
  signal s_resto  : unsigned(11 downto 0) := (others => '0');
  signal s_m, s_c, s_d, s_u : unsigned(3 downto 0) := (others => '0');
begin

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        s_estado <= REPOSO;
        s_resto  <= (others => '0');
        s_m <= (others => '0'); s_c <= (others => '0');
        s_d <= (others => '0'); s_u <= (others => '0');
      else
        case s_estado is
          when REPOSO =>
            if empezar = '1' then
              s_resto  <= valor;
              s_m <= (others => '0'); s_c <= (others => '0');
              s_d <= (others => '0'); s_u <= (others => '0');
              s_estado <= MIL;
            end if;

          when MIL =>
            if s_resto >= 1000 then
              s_resto <= s_resto - 1000;
              s_m     <= s_m + 1;
            else
              s_estado <= CIEN;
            end if;

          when CIEN =>
            if s_resto >= 100 then
              s_resto <= s_resto - 100;
              s_c     <= s_c + 1;
            else
              s_estado <= DIEZ;
            end if;

          when DIEZ =>
            if s_resto >= 10 then
              s_resto <= s_resto - 10;
              s_d     <= s_d + 1;
            else
              s_u      <= s_resto(3 downto 0);  -- lo que queda (0..9) son las unidades
              s_estado <= REPOSO;
            end if;
        end case;
      end if;
    end if;
  end process;

  ocupado  <= '0' when s_estado = REPOSO else '1';
  miles    <= s_m;
  centenas <= s_c;
  decenas  <= s_d;
  unidades <= s_u;

end architecture behavioral;
