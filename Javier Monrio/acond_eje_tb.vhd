-- Testbench autocomprobado de acond_eje (no necesita el XADC).
-- Se le dan muestras "a mano" como si vinieran del XADC y se comprueba la salida
-- con 'assert'. Al final imprime cuantos errores ha habido.
--
-- Casos:
--   1. Estado inicial (al programar la FPGA): salida 0 y centro 2048
--   2. Zona muerta: borde exacto (|dif| = ZM -> 0) y primer valor fuera (-> +-1)
--   3. Saturacion: extremos 0 y 4095 -> -LIMITE / +LIMITE (simetrico)
--   4. Ruido alrededor del centro -> siempre 0
--   5. Calibracion con centro desplazado (2000) y vuelta a comprobar todo
--   6. Barrido completo 0..4095 comparado con un modelo de referencia,
--      comprobando ademas que la salida es monotona y nunca pasa de +-LIMITE
--   7. La salida se mantiene entre muestras
--
-- El modulo no tiene reset (el joystick es independiente del reset del sistema).
--
-- Senales extra solo para ver en la forma de onda (no afectan al DUT):
--   caso      : numero del caso que se esta ejecutando (1..7)
--   esperado  : salida que DEBERIA dar el modulo -> se superpone a 'pos'
--   n_errores : errores acumulados (debe quedarse en 0 todo el rato)
-- Para cargar las graficas: acond_eje_tb_ondas.tcl
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity acond_eje_tb is
end entity acond_eje_tb;

architecture sim of acond_eje_tb is
  constant T_CLK       : time     := 10 ns;
  constant CENTRO_INI  : natural  := 2048;
  constant ZONA_MUERTA : natural  := 40;
  constant LIMITE      : positive := 1800;

  signal clk         : std_logic := '0';
  signal calibrar    : std_logic := '0';
  signal dato_valido : std_logic := '0';
  signal dato        : unsigned(11 downto 0) := (others => '0');
  signal pos         : signed(12 downto 0);
  signal pos_valido  : std_logic;

  signal fin : boolean := false;

  -- Solo para la forma de onda
  signal caso      : integer := 0;
  signal esperado  : signed(12 downto 0) := (others => '0');
  signal n_errores : integer := 0;

  -- Modelo de referencia (lo que DEBERIA salir)
  function referencia (d, c : integer) return integer is
    variable dif, t : integer;
  begin
    dif := d - c;
    if dif > ZONA_MUERTA then
      t := dif - ZONA_MUERTA;
    elsif dif < -integer(ZONA_MUERTA) then
      t := dif + ZONA_MUERTA;
    else
      t := 0;
    end if;
    if t > LIMITE then
      t := LIMITE;
    elsif t < -LIMITE then
      t := -LIMITE;
    end if;
    return t;
  end function;

begin

  dut : entity work.acond_eje
    generic map (CENTRO_INI => CENTRO_INI, ZONA_MUERTA => ZONA_MUERTA, LIMITE => LIMITE)
    port map (
      clk => clk, calibrar => calibrar,
      dato_valido => dato_valido, dato => dato,
      pos => pos, pos_valido => pos_valido
    );

  clk <= not clk after T_CLK / 2 when not fin else '0';

  estimulos : process
    variable errores  : natural := 0;
    variable centro   : integer := CENTRO_INI;
    variable anterior : integer;
    variable ruido    : integer;

    -- Manda una muestra, espera a pos_valido y compara con 'esperado'
    procedure muestra (valor : in natural; esp : in integer; nombre : in string) is
    begin
      wait until rising_edge(clk);
      dato        <= to_unsigned(valor, 12);
      dato_valido <= '1';
      wait until rising_edge(clk);
      dato_valido <= '0';
      wait until rising_edge(clk) and pos_valido = '1';
      wait for 1 ns;  -- dejar que se actualice 'pos'
      esperado <= to_signed(esp, 13);
      if to_integer(pos) /= esp then
        errores := errores + 1;
        n_errores <= errores;
        report nombre & ": dato=" & integer'image(valor) &
               " pos=" & integer'image(to_integer(pos)) &
               " esperado=" & integer'image(esp)
          severity error;
      end if;
    end procedure;

    -- Apunta un error (cuenta + mensaje + senal n_errores para la forma de onda)
    procedure fallo (msg : in string) is
    begin
      errores   := errores + 1;
      n_errores <= errores;
      report msg severity error;
    end procedure;

    procedure pulso_calibrar is
    begin
      wait until rising_edge(clk);
      calibrar <= '1';
      wait until rising_edge(clk);
      calibrar <= '0';
    end procedure;

  begin
    -- 1. Estado inicial: sin muestras, la salida debe valer 0 (valor inicial de los registros)
    caso <= 1;
    wait for 5 * T_CLK;
    if pos /= 0 or pos_valido /= '0' then
      fallo("Caso 1: al arrancar pos deberia ser 0");
    end if;
    muestra(2048, 0, "Caso 1 centro");

    -- 2. Zona muerta (centro = 2048)
    caso <= 2;
    muestra(2048 + ZONA_MUERTA,     0,  "Caso 2 borde +ZM");
    muestra(2048 - ZONA_MUERTA,     0,  "Caso 2 borde -ZM");
    muestra(2048 + ZONA_MUERTA + 1, 1,  "Caso 2 primer valor +");
    muestra(2048 - ZONA_MUERTA - 1, -1, "Caso 2 primer valor -");
    muestra(2048 + 500, 500 - ZONA_MUERTA,    "Caso 2 intermedio +");
    muestra(2048 - 500, -(500 - ZONA_MUERTA), "Caso 2 intermedio -");

    -- 3. Saturacion
    caso <= 3;
    muestra(4095, LIMITE,  "Caso 3 extremo +");
    muestra(0,    -LIMITE, "Caso 3 extremo -");
    -- justo en el limite: dif - ZM = LIMITE
    muestra(2048 + ZONA_MUERTA + LIMITE,     LIMITE,     "Caso 3 justo +LIMITE");
    muestra(2048 + ZONA_MUERTA + LIMITE - 1, LIMITE - 1, "Caso 3 LIMITE-1");

    -- 4. Ruido alrededor del centro (todo dentro de la zona muerta)
    caso <= 4;
    for i in 0 to 30 loop
      ruido := ((i * 37) mod (2 * ZONA_MUERTA + 1)) - ZONA_MUERTA;  -- -ZM..+ZM
      muestra(2048 + ruido, 0, "Caso 4 ruido");
    end loop;

    -- 5. Calibracion: el joystick en reposo da 2000 en vez de 2048
    caso <= 5;
    muestra(2000, referencia(2000, 2048), "Caso 5 antes de calibrar");
    pulso_calibrar;
    centro := 2000;
    muestra(2000, 0,  "Caso 5 centro nuevo");
    muestra(2000 + ZONA_MUERTA + 1, 1,  "Caso 5 primer valor +");
    muestra(2000 - ZONA_MUERTA - 1, -1, "Caso 5 primer valor -");
    muestra(4095, LIMITE,  "Caso 5 extremo +");
    muestra(0,    -LIMITE, "Caso 5 extremo -");

    -- 6. Barrido completo con el centro calibrado
    caso <= 6;
    anterior := -LIMITE;
    for v in 0 to 4095 loop
      muestra(v, referencia(v, centro), "Caso 6 barrido");
      if to_integer(pos) < anterior then
        fallo("Caso 6: salida no monotona en dato=" & integer'image(v));
      end if;
      if abs(to_integer(pos)) > LIMITE then
        fallo("Caso 6: salida fuera de +-LIMITE en dato=" & integer'image(v));
      end if;
      anterior := to_integer(pos);
    end loop;

    -- 7. La salida se mantiene si no llegan muestras
    caso <= 7;
    muestra(3000, referencia(3000, centro), "Caso 7 valor");
    wait for 50 * T_CLK;
    if to_integer(pos) /= referencia(3000, centro) then
      fallo("Caso 7: la salida ha cambiado sin muestra nueva");
    end if;

    -- Resumen
    if errores = 0 then
      report "acond_eje_tb: TODOS LOS CASOS OK" severity note;
    else
      report "acond_eje_tb: " & integer'image(errores) & " ERRORES" severity error;
    end if;
    fin <= true;
    wait;
  end process;

end architecture sim;
