-- Testbench autocomprobado del bloque de traduccion (posicion -> anchura de pulso).
--
-- Se prueban DOS instancias a la vez con la misma entrada:
--   dut     : sentido normal    (+1800 -> 1,75 ms)
--   dut_inv : sentido invertido (+1800 -> 1,25 ms)
--
-- Parametros: LIMITE = 1800, centro = 150 000 ciclos (1,5 ms),
--             desvio maximo = 25 000 ciclos (0,25 ms). Reloj 100 MHz.
--
-- Casos:
--   1. Estado inicial: sin muestras, la salida es el centro (1,5 ms)
--   2. Puntos clave: 0, +-1, +-900, +-1800
--   3. Entrada fuera de rango (+2500, -4096): se limita a +-1800
--   4. Barrido completo -1800..+1800 comparado con el valor ideal (error <= 1 ciclo),
--      comprobando que la salida siempre crece (o decrece, la invertida) y que
--      nunca sale de 1,25..1,75 ms
--   5. La salida se mantiene si no llegan posiciones nuevas
--
-- Senales para la forma de onda: caso, ancho_ms, ancho_inv_ms, n_errores.
-- Graficas: traduccion_tb_ondas.tcl
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity traduccion_tb is
end entity traduccion_tb;

architecture sim of traduccion_tb is
  constant T_CLK        : time     := 10 ns;
  constant LIMITE       : positive := 1800;
  constant CENTRO_PULSO : positive := 150_000;
  constant DESVIO_MAX   : natural  := 25_000;

  signal clk          : std_logic := '0';
  signal pos_valido   : std_logic := '0';
  signal pos          : signed(12 downto 0) := (others => '0');
  signal ancho        : unsigned(17 downto 0);
  signal ancho_valido : std_logic;
  signal ancho_inv    : unsigned(17 downto 0);
  signal ancho_inv_v  : std_logic;
  signal fin          : boolean := false;

  -- Solo para la forma de onda
  signal caso         : integer := 0;
  signal ancho_ms     : real := 0.0;
  signal ancho_inv_ms : real := 0.0;
  signal n_errores    : integer := 0;

  -- Valor ideal (con decimales) de la anchura en ciclos
  function ideal (p : integer; invertir : boolean) return real is
    variable q : integer := p;
  begin
    if q > LIMITE then q := LIMITE; elsif q < -LIMITE then q := -LIMITE; end if;
    if invertir then q := -q; end if;
    return real(CENTRO_PULSO) + real(q) * real(DESVIO_MAX) / real(LIMITE);
  end function;

begin

  dut : entity work.traduccion
    generic map (LIMITE => LIMITE, CENTRO_PULSO => CENTRO_PULSO,
                 DESVIO_MAX => DESVIO_MAX, INVERTIR => false)
    port map (clk => clk, pos_valido => pos_valido, pos => pos,
              ancho => ancho, ancho_valido => ancho_valido);

  dut_inv : entity work.traduccion
    generic map (LIMITE => LIMITE, CENTRO_PULSO => CENTRO_PULSO,
                 DESVIO_MAX => DESVIO_MAX, INVERTIR => true)
    port map (clk => clk, pos_valido => pos_valido, pos => pos,
              ancho => ancho_inv, ancho_valido => ancho_inv_v);

  clk <= not clk after T_CLK / 2 when not fin else '0';

  -- Anchuras en milisegundos (100 000 ciclos = 1 ms), para verlas en la onda
  ancho_ms     <= real(to_integer(ancho))     / 100_000.0;
  ancho_inv_ms <= real(to_integer(ancho_inv)) / 100_000.0;

  estimulos : process
    variable errores  : natural := 0;
    variable anterior : integer;
    variable anterior_inv : integer;

    procedure fallo (msg : in string) is
    begin
      errores   := errores + 1;
      n_errores <= errores;
      report msg severity error;
    end procedure;

    -- Comprueba que 'valor' esta a 1 ciclo o menos del ideal
    procedure compara (nombre : in string; valor : in integer; esperado : in real) is
    begin
      if abs(real(valor) - esperado) > 1.0 then
        fallo(nombre & ": ancho=" & integer'image(valor) &
              " esperado~" & integer'image(integer(esperado)));
      end if;
    end procedure;

    -- Manda una posicion y comprueba las dos salidas
    procedure muestra (p : in integer; nombre : in string) is
    begin
      wait until rising_edge(clk);
      pos        <= to_signed(p, 13);
      pos_valido <= '1';
      wait until rising_edge(clk);
      pos_valido <= '0';
      wait until rising_edge(clk) and ancho_valido = '1';
      wait for 1 ns;
      compara(nombre & " (normal) pos=" & integer'image(p),    to_integer(ancho),     ideal(p, false));
      compara(nombre & " (invertido) pos=" & integer'image(p), to_integer(ancho_inv), ideal(p, true));
    end procedure;

  begin
    -- 1. Estado inicial
    caso <= 1;
    wait for 5 * T_CLK;
    if to_integer(ancho) /= CENTRO_PULSO or to_integer(ancho_inv) /= CENTRO_PULSO then
      fallo("Caso 1: al arrancar la salida deberia ser el centro (150000)");
    end if;

    -- 2. Puntos clave (ideal normal entre parentesis)
    caso <= 2;
    muestra(0,     "Caso 2 centro");          -- 150000 (1,5 ms)
    muestra(1,     "Caso 2 +1");              -- 150013,9
    muestra(-1,    "Caso 2 -1");              -- 149986,1
    muestra(900,   "Caso 2 +900");            -- 162500 (1,625 ms)
    muestra(-900,  "Caso 2 -900");            -- 137500 (1,375 ms)
    muestra(1800,  "Caso 2 +1800");           -- 175000 (1,75 ms)
    muestra(-1800, "Caso 2 -1800");           -- 125000 (1,25 ms)

    -- 3. Fuera de rango: se limita
    caso <= 3;
    muestra(2500,  "Caso 3 +2500");           -- como +1800
    muestra(-4096, "Caso 3 -4096");           -- como -1800

    -- 4. Barrido completo
    caso <= 4;
    anterior     := 0;
    anterior_inv := 2**18;
    for p in -LIMITE to LIMITE loop
      muestra(p, "Caso 4 barrido");
      if to_integer(ancho) < anterior then
        fallo("Caso 4: salida normal no crece en pos=" & integer'image(p));
      end if;
      if to_integer(ancho_inv) > anterior_inv then
        fallo("Caso 4: salida invertida no decrece en pos=" & integer'image(p));
      end if;
      if to_integer(ancho) < CENTRO_PULSO - DESVIO_MAX or
         to_integer(ancho) > CENTRO_PULSO + DESVIO_MAX then
        fallo("Caso 4: salida fuera de 1,25..1,75 ms en pos=" & integer'image(p));
      end if;
      anterior     := to_integer(ancho);
      anterior_inv := to_integer(ancho_inv);
    end loop;

    -- 5. Mantenimiento
    caso <= 5;
    muestra(600, "Caso 5 valor");
    wait for 50 * T_CLK;
    compara("Caso 5: la salida ha cambiado sin posicion nueva", to_integer(ancho), ideal(600, false));

    if errores = 0 then
      report "traduccion_tb: TODOS LOS CASOS OK" severity note;
    else
      report "traduccion_tb: " & integer'image(errores) & " ERRORES" severity error;
    end if;
    fin <= true;
    wait;
  end process;

end architecture sim;
