-- Traduccion: posicion acondicionada -> anchura del pulso del servo (en ciclos de reloj).
--
--   ancho = CENTRO_PULSO + pos * DESVIO_MAX / LIMITE
--
--   pos = 0        -> CENTRO_PULSO               (servo en el centro)
--   pos = +LIMITE  -> CENTRO_PULSO + DESVIO_MAX  (inclinacion maxima hacia un lado)
--   pos = -LIMITE  -> CENTRO_PULSO - DESVIO_MAX  (inclinacion maxima hacia el otro)
--
-- Con un reloj de 100 MHz: 1 ms = 100 000 ciclos.
--   CENTRO_PULSO = 150 000 -> 1,5 ms (centro del servo)
--   DESVIO_MAX   =  25 000 -> +-0,25 ms (la mitad del recorrido del servo a cada lado;
--                             el recorrido completo seria +-0,5 ms, de 1 a 2 ms)
--
-- DESVIO_MAX fija el angulo maximo del tablero (la sensibilidad).
-- INVERTIR = true cambia el sentido de giro (si un eje se mueve al reves).
--
-- Implementacion: para no dividir entre LIMITE en hardware, se multiplica por
-- una constante K = DESVIO_MAX * 2^14 / LIMITE (calculada al sintetizar) y luego
-- se desplaza 14 bits a la derecha (dividir entre 2^14), redondeando.
-- Error maximo: 1 ciclo de reloj (10 ns), despreciable frente a 1,5 ms.
--
-- Sin reset: al programar la FPGA la salida vale CENTRO_PULSO (servo centrado).
-- Latencia: 2 ciclos desde pos_valido hasta ancho_valido.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity traduccion is
  generic (
    LIMITE       : positive := 1800;      -- rango de la entrada: -LIMITE..+LIMITE
    CENTRO_PULSO : positive := 150_000;   -- ciclos (1,5 ms)
    DESVIO_MAX   : natural  := 25_000;    -- ciclos (0,25 ms)
    INVERTIR     : boolean  := false      -- true: sentido de giro al reves
  );
  port (
    clk          : in  std_logic;
    pos_valido   : in  std_logic;              -- pulso: hay posicion nueva
    pos          : in  signed(12 downto 0);    -- -LIMITE..+LIMITE
    ancho        : out unsigned(17 downto 0);  -- anchura del pulso en ciclos
    ancho_valido : out std_logic               -- pulso: 'ancho' actualizado
  );
end entity traduccion;

architecture behavioral of traduccion is
  constant BITS_ESCALA : natural := 14;
  constant K : natural := (DESVIO_MAX * 2**BITS_ESCALA + LIMITE / 2) / LIMITE;

  signal s_prod  : signed(36 downto 0) := (others => '0');   -- pos * K
  signal s_v1    : std_logic := '0';
  signal s_ancho : unsigned(17 downto 0) := to_unsigned(CENTRO_PULSO, 18);
  signal s_v2    : std_logic := '0';
begin

  assert CENTRO_PULSO + DESVIO_MAX < 2**18 and DESVIO_MAX < CENTRO_PULSO
    report "traduccion: CENTRO_PULSO/DESVIO_MAX fuera de rango" severity failure;

  process (clk)
    variable v_p    : integer range -4096 to 4095;
    variable v_desv : signed(19 downto 0);
    variable v_suma : signed(19 downto 0);
  begin
    if rising_edge(clk) then
      -- Etapa 1: limitar por seguridad, sentido de giro y multiplicar por K
      s_v1 <= pos_valido;
      if pos_valido = '1' then
        v_p := to_integer(pos);
        if v_p > LIMITE then
          v_p := LIMITE;
        elsif v_p < -LIMITE then
          v_p := -LIMITE;
        end if;
        if INVERTIR then
          v_p := -v_p;
        end if;
        s_prod <= to_signed(v_p, 13) * to_signed(K, 24);
      end if;

      -- Etapa 2: dividir entre 2^14 (redondeando) y sumar el centro
      s_v2 <= s_v1;
      if s_v1 = '1' then
        v_desv  := resize(shift_right(s_prod + 2**(BITS_ESCALA - 1), BITS_ESCALA), 20);
        v_suma  := to_signed(CENTRO_PULSO, 20) + v_desv;   -- siempre positivo (< 2^18)
        s_ancho <= unsigned(v_suma(17 downto 0));
      end if;
    end if;
  end process;

  ancho        <= s_ancho;
  ancho_valido <= s_v2;

end architecture behavioral;
