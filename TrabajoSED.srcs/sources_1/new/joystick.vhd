-- Joystick completo: conversion (XADC) + acondicionamiento de los dos ejes.
--
--   VAUX3/VAUX10 --> xadc_joystick --> acond_eje (X) --> pos_x  (-LIMITE..+LIMITE)
--                                  \-> acond_eje (Y) --> pos_y
--
-- 'calibrar' es un pulso de 1 ciclo (en el top vendra del pulsador del propio
-- joystick, pasado por sincronizador + antirrebote + detector_flanco).
--
-- SIN RESET: el joystick es independiente del reset del sistema.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity joystick is
  generic (
    CENTRO_INI  : natural  := 2048;
    ZONA_MUERTA : natural  := 40;
    LIMITE      : positive := 1800;
    SIM_FILE    : string   := "joystick_xadc_estimulo.txt"
  );
  port (
    clk      : in  std_logic;
    calibrar : in  std_logic;
    vauxp3   : in  std_logic;
    vauxn3   : in  std_logic;
    vauxp10  : in  std_logic;
    vauxn10  : in  std_logic;
    x_raw    : out unsigned(11 downto 0);  -- para depurar (LEDs / ILA)
    y_raw    : out unsigned(11 downto 0);
    pos_x    : out signed(12 downto 0);
    pos_y    : out signed(12 downto 0);
    x_valido : out std_logic;
    y_valido : out std_logic
  );
end entity joystick;

architecture estructural of joystick is
  signal s_x_raw, s_y_raw : unsigned(11 downto 0);
  signal s_x_v, s_y_v     : std_logic;
begin

  u_xadc : entity work.xadc_joystick
    generic map (SIM_FILE => SIM_FILE)
    port map (
      clk => clk,
      vauxp3 => vauxp3, vauxn3 => vauxn3, vauxp10 => vauxp10, vauxn10 => vauxn10,
      x_raw => s_x_raw, x_valido => s_x_v,
      y_raw => s_y_raw, y_valido => s_y_v
    );

  u_acond_x : entity work.acond_eje
    generic map (CENTRO_INI => CENTRO_INI, ZONA_MUERTA => ZONA_MUERTA, LIMITE => LIMITE)
    port map (
      clk => clk, calibrar => calibrar,
      dato_valido => s_x_v, dato => s_x_raw,
      pos => pos_x, pos_valido => x_valido
    );

  u_acond_y : entity work.acond_eje
    generic map (CENTRO_INI => CENTRO_INI, ZONA_MUERTA => ZONA_MUERTA, LIMITE => LIMITE)
    port map (
      clk => clk, calibrar => calibrar,
      dato_valido => s_y_v, dato => s_y_raw,
      pos => pos_y, pos_valido => y_valido
    );

  x_raw <= s_x_raw;
  y_raw <= s_y_raw;

end architecture estructural;
