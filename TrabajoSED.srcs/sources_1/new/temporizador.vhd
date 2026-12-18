-- Temporizador (cronometro) MM:SS.cc, contado directamente en decimal (BCD).
--
--   iniciar      : pulso de 1 ciclo -> vuelve a 00:00.00 y EMPIEZA a contar
--                  (sirve para iniciar y para reiniciar, este parado o contando)
--   poner_a_cero : pulso de 1 ciclo -> vuelve a 00:00.00 y se PARA
--                  (si llegan los dos a la vez, gana poner_a_cero)
--   tick         : pulso de 1 ciclo cada centesima de segundo (100 Hz)
--
-- Cuenta hasta MINUTOS_MAX:59.99 y ahi se queda parado
-- (59 por defecto; 9 si el display solo tiene un digito para los minutos).
-- Sin reset global: al programar la FPGA empieza en 00:00.00 y parado.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity temporizador is
  generic (
    MINUTOS_MAX : natural range 0 to 59 := 59
  );
  port (
    clk          : in  std_logic;
    tick         : in  std_logic;              -- 100 Hz
    iniciar      : in  std_logic;
    poner_a_cero : in  std_logic;
    min_dec      : out unsigned(3 downto 0);   -- decenas de minuto  (0..5)
    min_uni      : out unsigned(3 downto 0);   -- unidades de minuto (0..9)
    seg_dec      : out unsigned(3 downto 0);   -- decenas de segundo (0..5)
    seg_uni      : out unsigned(3 downto 0);   -- unidades de segundo(0..9)
    cen_dec      : out unsigned(3 downto 0);   -- decimas            (0..9)
    cen_uni      : out unsigned(3 downto 0);   -- centesimas         (0..9)
    en_marcha    : out std_logic               -- '1' mientras cuenta
  );
end entity temporizador;

architecture behavioral of temporizador is
  signal s_md, s_mu, s_sd, s_su, s_cd, s_cu : unsigned(3 downto 0) := (others => '0');
  signal s_marcha : std_logic := '0';
begin

  process (clk)
  begin
    if rising_edge(clk) then
      if poner_a_cero = '1' then
        s_md <= (others => '0'); s_mu <= (others => '0');
        s_sd <= (others => '0'); s_su <= (others => '0');
        s_cd <= (others => '0'); s_cu <= (others => '0');
        s_marcha <= '0';

      elsif iniciar = '1' then
        -- iniciar / reiniciar: desde cero y en marcha
        s_md <= (others => '0'); s_mu <= (others => '0');
        s_sd <= (others => '0'); s_su <= (others => '0');
        s_cd <= (others => '0'); s_cu <= (others => '0');
        s_marcha <= '1';

      elsif s_marcha = '1' and tick = '1' then
        -- Al llegar a MINUTOS_MAX:59.99 se para
        if to_integer(s_md) * 10 + to_integer(s_mu) = MINUTOS_MAX and
           s_sd = 5 and s_su = 9 and s_cd = 9 and s_cu = 9 then
          s_marcha <= '0';
        -- Suma de una centesima con acarreo en cascada
        elsif s_cu /= 9 then
          s_cu <= s_cu + 1;
        else
          s_cu <= (others => '0');
          if s_cd /= 9 then
            s_cd <= s_cd + 1;
          else
            s_cd <= (others => '0');
            if s_su /= 9 then
              s_su <= s_su + 1;
            else
              s_su <= (others => '0');
              if s_sd /= 5 then
                s_sd <= s_sd + 1;
              else
                s_sd <= (others => '0');
                if s_mu /= 9 then
                  s_mu <= s_mu + 1;
                else
                  s_mu <= (others => '0');
                  s_md <= s_md + 1;   -- nunca pasa de MINUTOS_MAX (se para antes)
                end if;
              end if;
            end if;
          end if;
        end if;
      end if;
    end if;
  end process;

  min_dec   <= s_md;
  min_uni   <= s_mu;
  seg_dec   <= s_sd;
  seg_uni   <= s_su;
  cen_dec   <= s_cd;
  cen_uni   <= s_cu;
  en_marcha <= s_marcha;

end architecture behavioral;
