-- Testbench de monitor_joystick (+ uart_tx + bin2bcd).
--
-- Hace de "PC": escucha la linea serie 'tx', reconstruye los caracteres y
-- compara cada linea recibida con la esperada. Ademas imprime cada linea en la
-- consola de Vivado, asi se ve exactamente lo que saldra en el terminal.
--
-- Para que la simulacion sea rapida se usa BAUD = 1 000 000 (100 ciclos por bit)
-- y una linea cada 2000 ciclos. En la placa se usa 115200 y 100 ms.
--
-- Lineas que se prueban:
--   1. Reposo     : X raw=2048 pos=+0000 | Y raw=2048 pos=+0000
--   2. Extremos   : X raw=4095 pos=+1800 | Y raw=0000 pos=-1800
--   3. Poco       : X raw=1966 pos=-0042 | Y raw=2129 pos=+0041
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity monitor_joystick_tb is
end entity monitor_joystick_tb;

architecture sim of monitor_joystick_tb is
  constant T_CLK   : time     := 10 ns;
  constant BAUD    : positive := 1_000_000;
  constant T_BIT   : time     := 1 sec / BAUD;   -- 1 us
  constant N_LINEAS : positive := 3;

  type t_lineas is array (1 to N_LINEAS) of string(1 to 43);
  constant ESPERADAS : t_lineas := (
    "X raw=2048 pos=+0000 | Y raw=2048 pos=+0000",
    "X raw=4095 pos=+1800 | Y raw=0000 pos=-1800",
    "X raw=1966 pos=-0042 | Y raw=2129 pos=+0041"
  );

  signal clk   : std_logic := '0';
  signal reset : std_logic := '1';
  signal x_raw, y_raw : unsigned(11 downto 0) := (others => '0');
  signal pos_x, pos_y : signed(12 downto 0)   := (others => '0');
  signal tx    : std_logic;

  signal n_lineas : natural := 0;   -- lineas recibidas
  signal fin      : boolean := false;
begin

  dut : entity work.monitor_joystick
    generic map (CLK_FREQ => 100_000_000, BAUD => BAUD, PERIODO_ENVIO => 2000)
    port map (
      clk => clk, reset => reset,
      x_raw => x_raw, y_raw => y_raw, pos_x => pos_x, pos_y => pos_y,
      tx => tx
    );

  clk <= not clk after T_CLK / 2 when not fin else '0';

  -- Valores del "joystick": se cambian cada vez que llega una linea completa
  estimulos : process
  begin
    reset <= '1';
    wait for 10 * T_CLK;
    reset <= '0';

    x_raw <= to_unsigned(2048, 12); pos_x <= to_signed(0, 13);
    y_raw <= to_unsigned(2048, 12); pos_y <= to_signed(0, 13);
    wait until n_lineas = 1;

    x_raw <= to_unsigned(4095, 12); pos_x <= to_signed(1800, 13);
    y_raw <= to_unsigned(0, 12);    pos_y <= to_signed(-1800, 13);
    wait until n_lineas = 2;

    x_raw <= to_unsigned(1966, 12); pos_x <= to_signed(-42, 13);
    y_raw <= to_unsigned(2129, 12); pos_y <= to_signed(41, 13);
    wait until n_lineas = 3;
    wait;
  end process;

  -- Receptor UART: hace lo mismo que el terminal del PC
  receptor : process
    variable bits    : std_logic_vector(7 downto 0);
    variable c       : character;
    variable linea   : string(1 to 43);
    variable n       : natural := 0;     -- caracteres en la linea actual
    variable errores : natural := 0;
  begin
    for k in 1 to N_LINEAS loop
      n := 0;
      loop
        wait until tx = '0';             -- bit de start
        wait for T_BIT / 2;              -- centro del bit de start
        for i in 0 to 7 loop
          wait for T_BIT;                -- centro de cada bit de datos
          bits(i) := tx;
        end loop;
        wait for T_BIT;                  -- centro del bit de stop
        if tx /= '1' then
          errores := errores + 1;
          report "Bit de stop incorrecto" severity error;
        end if;

        c := character'val(to_integer(unsigned(bits)));
        exit when c = LF;                -- fin de linea
        if c /= CR then
          n := n + 1;
          if n <= linea'length then
            linea(n) := c;
          end if;
        end if;
      end loop;

      if n > linea'length then
        n := linea'length;               -- linea demasiado larga: se recorta para mostrarla
        errores := errores + 1;
      end if;
      report "Linea " & integer'image(k) & ": " & linea(1 to n) severity note;
      if n /= 43 or linea /= ESPERADAS(k) then
        errores := errores + 1;
        report "Linea " & integer'image(k) & " INCORRECTA. Esperada: " & ESPERADAS(k)
          severity error;
      end if;
      n_lineas <= k;
    end loop;

    if errores = 0 then
      report "monitor_joystick_tb: TODOS LOS CASOS OK" severity note;
    else
      report "monitor_joystick_tb: " & integer'image(errores) & " ERRORES" severity error;
    end if;
    fin <= true;
    wait;
  end process;

end architecture sim;
