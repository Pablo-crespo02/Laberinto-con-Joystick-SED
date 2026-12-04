-- Monitor del joystick por UART: cada PERIODO_ENVIO ciclos envia al PC una linea
-- de texto con las lecturas del XADC y las salidas acondicionadas:
--
--   X raw=2048 pos=+0000 | Y raw=1966 pos=-0042<CR><LF>
--
-- Funcionamiento (maquina de estados):
--   ESPERAR    : cuenta hasta PERIODO_ENVIO (100 ms por defecto -> 10 lineas/s)
--   CAPTURAR   : foto de los 4 valores en el mismo ciclo y arranque de los
--                4 conversores a decimal (bin2bcd)
--   CONVERTIR  : espera a que los 4 conversores terminen
--   ENVIAR     : manda el caracter numero 'indice' de la linea a la UART
--   ESPERAR_TX : espera a que la UART termine ese caracter; siguiente caracter
--                o, si era el ultimo (LF), vuelta a ESPERAR
--
-- 45 caracteres a 115200 baudios tardan ~3,9 ms: cabe de sobra en 100 ms.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity monitor_joystick is
  generic (
    CLK_FREQ      : positive := 100_000_000;
    BAUD          : positive := 115_200;
    PERIODO_ENVIO : positive := 10_000_000   -- ciclos entre lineas (100 ms)
  );
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    x_raw : in  unsigned(11 downto 0);
    y_raw : in  unsigned(11 downto 0);
    pos_x : in  signed(12 downto 0);
    pos_y : in  signed(12 downto 0);
    tx    : out std_logic
  );
end entity monitor_joystick;

architecture behavioral of monitor_joystick is

  -- Plantilla de la linea. Los '0' y '+' se sustituyen por los valores reales.
  --  posiciones:      1234567890123456789012345678901234567890123
  constant PLANTILLA : string(1 to 45) :=
                      "X raw=0000 pos=+0000 | Y raw=0000 pos=+0000" & CR & LF;
  constant LONGITUD  : positive := PLANTILLA'length;

  type t_estado is (ESPERAR, CAPTURAR, CONVERTIR, ENVIAR, ESPERAR_TX);
  signal s_estado : t_estado := ESPERAR;
  signal s_cuenta : natural range 0 to PERIODO_ENVIO - 1 := 0;
  signal s_indice : natural range 1 to LONGITUD := 1;

  -- Signos capturados (1 = negativo)
  signal s_neg_x, s_neg_y : std_logic := '0';

  -- Conversores a decimal: 0 = raw X, 1 = |pos X|, 2 = raw Y, 3 = |pos Y|
  type t_valores is array (0 to 3) of unsigned(11 downto 0);
  type t_digito  is array (0 to 3) of unsigned(3 downto 0);
  signal s_valor    : t_valores;
  signal s_ocup     : std_logic_vector(0 to 3);
  signal s_mil, s_cen, s_dec, s_uni : t_digito;
  signal s_empezar  : std_logic;

  -- UART
  signal s_tx_dato   : std_logic_vector(7 downto 0);
  signal s_tx_enviar : std_logic;
  signal s_tx_ocup   : std_logic;

  -- Valor absoluto de una posicion (|pos| <= 1800 cabe en 12 bits)
  function magnitud (p : signed(12 downto 0)) return unsigned is
    variable a : signed(12 downto 0);
  begin
    a := abs(p);
    return unsigned(a(11 downto 0));
  end function;

  -- Codigo ASCII de un caracter / de un digito 0..9
  function ascii (c : character) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(character'pos(c), 8));
  end function;

  function ascii_digito (d : unsigned(3 downto 0)) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(character'pos('0'), 8) + d);
  end function;

  function ascii_signo (negativo : std_logic) return std_logic_vector is
  begin
    if negativo = '1' then return ascii('-'); else return ascii('+'); end if;
  end function;

begin

  -- Valores que se convierten (se leen en el ciclo de CAPTURAR)
  s_valor(0) <= x_raw;
  s_valor(1) <= magnitud(pos_x);
  s_valor(2) <= y_raw;
  s_valor(3) <= magnitud(pos_y);

  s_empezar <= '1' when s_estado = CAPTURAR else '0';

  gen_conv : for i in 0 to 3 generate
    u_conv : entity work.bin2bcd
      port map (
        clk => clk, reset => reset,
        empezar => s_empezar, valor => s_valor(i),
        ocupado => s_ocup(i),
        miles => s_mil(i), centenas => s_cen(i), decenas => s_dec(i), unidades => s_uni(i)
      );
  end generate;

  -- Caracter que toca enviar segun la posicion en la linea
  process (s_indice, s_neg_x, s_neg_y, s_mil, s_cen, s_dec, s_uni)
    variable n : natural range 0 to 3;  -- que numero
    variable k : natural range 0 to 3;  -- que digito dentro del numero
  begin
    case s_indice is
      when 7 to 10  => n := 0; k := s_indice - 7;
      when 17 to 20 => n := 1; k := s_indice - 17;
      when 30 to 33 => n := 2; k := s_indice - 30;
      when 40 to 43 => n := 3; k := s_indice - 40;
      when others   => n := 0; k := 0;
    end case;

    case s_indice is
      when 7 to 10 | 17 to 20 | 30 to 33 | 40 to 43 =>
        case k is
          when 0      => s_tx_dato <= ascii_digito(s_mil(n));
          when 1      => s_tx_dato <= ascii_digito(s_cen(n));
          when 2      => s_tx_dato <= ascii_digito(s_dec(n));
          when others => s_tx_dato <= ascii_digito(s_uni(n));
        end case;
      when 16     => s_tx_dato <= ascii_signo(s_neg_x);
      when 39     => s_tx_dato <= ascii_signo(s_neg_y);
      when others => s_tx_dato <= ascii(PLANTILLA(s_indice));
    end case;
  end process;

  s_tx_enviar <= '1' when s_estado = ENVIAR else '0';

  u_uart : entity work.uart_tx
    generic map (CLK_FREQ => CLK_FREQ, BAUD => BAUD)
    port map (
      clk => clk, reset => reset,
      dato => s_tx_dato, enviar => s_tx_enviar,
      ocupado => s_tx_ocup, tx => tx
    );

  -- Maquina de estados
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        s_estado <= ESPERAR;
        s_cuenta <= 0;
        s_indice <= 1;
        s_neg_x  <= '0';
        s_neg_y  <= '0';
      else
        case s_estado is
          when ESPERAR =>
            if s_cuenta = PERIODO_ENVIO - 1 then
              s_cuenta <= 0;
              s_estado <= CAPTURAR;
            else
              s_cuenta <= s_cuenta + 1;
            end if;

          when CAPTURAR =>
            -- Los conversores toman los valores en este mismo flanco
            s_neg_x  <= pos_x(12);   -- bit de signo
            s_neg_y  <= pos_y(12);
            s_estado <= CONVERTIR;

          when CONVERTIR =>
            if s_ocup = "0000" then
              s_indice <= 1;
              s_estado <= ENVIAR;
            end if;

          when ENVIAR =>
            -- La UART toma el caracter en este flanco
            s_estado <= ESPERAR_TX;

          when ESPERAR_TX =>
            if s_tx_ocup = '0' then
              if s_indice = LONGITUD then
                s_estado <= ESPERAR;
              else
                s_indice <= s_indice + 1;
                s_estado <= ENVIAR;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;

end architecture behavioral;
