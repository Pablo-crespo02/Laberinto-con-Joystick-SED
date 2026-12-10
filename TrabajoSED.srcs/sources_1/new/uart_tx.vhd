-- Transmisor UART (8 bits de datos, sin paridad, 1 bit de stop: "8N1").
--
-- Trama de un caracter (LSB primero):
--   reposo='1' | start='0' | d0 d1 d2 d3 d4 d5 d6 d7 | stop='1'
--
-- Uso: cuando ocupado = '0', poner el caracter en 'dato' y dar un pulso de
-- 1 ciclo en 'enviar'. 'ocupado' sube en el ciclo siguiente y baja al
-- terminar el bit de stop.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tx is
  generic (
    CLK_FREQ : positive := 100_000_000;  -- Hz
    BAUD     : positive := 115_200       -- bits por segundo
  );
  port (
    clk     : in  std_logic;
    reset   : in  std_logic;
    dato    : in  std_logic_vector(7 downto 0);
    enviar  : in  std_logic;
    ocupado : out std_logic;
    tx      : out std_logic                 -- linea serie hacia el PC
  );
end entity uart_tx;

architecture behavioral of uart_tx is
  constant CICLOS_BIT : positive := CLK_FREQ / BAUD;  -- 868 a 100 MHz / 115200

  signal s_ocupado : std_logic := '0';
  signal s_trama   : std_logic_vector(9 downto 0) := (others => '1');  -- stop & dato & start
  signal s_bits    : natural range 0 to 10 := 0;                      -- bits que quedan
  signal s_cuenta  : natural range 0 to CICLOS_BIT - 1 := 0;
begin

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        s_ocupado <= '0';
        s_trama   <= (others => '1');
        s_bits    <= 0;
        s_cuenta  <= 0;
      elsif s_ocupado = '0' then
        if enviar = '1' then
          s_trama   <= '1' & dato & '0';   -- stop, datos, start (el bit 0 sale primero)
          s_bits    <= 10;
          s_cuenta  <= 0;
          s_ocupado <= '1';
        end if;
      else
        -- Cada bit dura CICLOS_BIT ciclos de reloj
        if s_cuenta = CICLOS_BIT - 1 then
          s_cuenta <= 0;
          s_trama  <= '1' & s_trama(9 downto 1);  -- siguiente bit
          if s_bits = 1 then
            s_ocupado <= '0';                     -- acabado el stop
          end if;
          s_bits <= s_bits - 1;
        else
          s_cuenta <= s_cuenta + 1;
        end if;
      end if;
    end if;
  end process;

  -- Mientras esta en reposo la linea esta a '1'
  tx      <= s_trama(0) when s_ocupado = '1' else '1';
  ocupado <= s_ocupado;

end architecture behavioral;
