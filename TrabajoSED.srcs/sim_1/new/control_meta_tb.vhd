----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 17.12.2026 11:27:06
-- Design Name: 
-- Module Name: control_meta_tb - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library ieee;
use ieee.std_logic_1164.all;

entity control_meta_tb is
end entity control_meta_tb;

architecture sim of control_meta_tb is
  constant T_CLK     : time     := 10 ns;
  constant DIV_1KHZ  : positive := 5;               -- "1 ms" = 5 ciclos (50 ns)
  constant IR_FILTRO : positive := 3;               -- 3 ticks seguidos = 150 ns
  constant T_TICK    : time     := DIV_1KHZ * T_CLK;

  signal clk         : std_logic := '0';
  signal reset       : std_logic := '1';
  signal tick_1khz   : std_logic;
  signal sensor_ir   : std_logic := '1';            -- '1' = sin bola
  signal flag_pelota : std_logic;
  signal timer_en    : std_logic;
  signal fin_sim     : boolean   := false;
begin

  -- Generador del tick usando tu prescaler real
  u_presc : entity work.prescaler
    generic map (DIVISOR => DIV_1KHZ)
    port map (
      clk   => clk,
      reset => reset,
      tick  => tick_1khz
    );

  -- Modulo bajo prueba (DUT)
  dut : entity work.control_meta
    generic map (IR_FILTRO_MS => IR_FILTRO)
    port map (
      clk         => clk,
      reset       => reset,
      tick_1khz   => tick_1khz,
      sensor_ir   => sensor_ir,
      flag_pelota => flag_pelota,
      timer_en    => timer_en
    );

  clk <= not clk after T_CLK / 2 when not fin_sim else '0';

  estimulos : process
  begin
    -- 1) Arranque en reset
    reset     <= '1';
    sensor_ir <= '1';
    wait for 4 * T_CLK;
    assert flag_pelota = '0' and timer_en = '1'
      report "ERROR: estado inicial tras reset incorrecto" severity error;

    wait until falling_edge(clk);
    reset <= '0';
    wait for 2 * T_TICK;
    assert flag_pelota = '0' and timer_en = '1'
      report "ERROR: disparo falso al soltar el reset" severity error;

    -- 2) Ruido corto (< IR_FILTRO ticks) -> no debe dispararse
    sensor_ir <= '0';
    wait for 1 * T_TICK;
    sensor_ir <= '1';
    wait for 3 * T_TICK;
    assert flag_pelota = '0' and timer_en = '1'
      report "ERROR: un pulso corto disparo flag_pelota o paro timer_en" severity error;

    -- 3) Paso real de la bola (>= IR_FILTRO ticks) -> flag_pelota='1', timer_en='0'
    sensor_ir <= '0';
    wait for (IR_FILTRO + 2) * T_TICK;
    assert flag_pelota = '1' and timer_en = '0'
      report "ERROR: no se activo flag_pelota o no se paro timer_en" severity error;

    -- 4) La bola sale y vuelve a pasar -> se mantienen enclavadas
    sensor_ir <= '1';
    wait for (IR_FILTRO + 2) * T_TICK;
    assert flag_pelota = '1' and timer_en = '0'
      report "ERROR: al salir la bola las flags deberian mantenerse" severity error;

    sensor_ir <= '0';
    wait for (IR_FILTRO + 2) * T_TICK;
    assert flag_pelota = '1' and timer_en = '0'
      report "ERROR: un segundo paso no debe revertir flag_pelota ni timer_en" severity error;
    sensor_ir <= '1';

    -- 5) Reset para nueva partida -> vuelve a flag_pelota='0' y timer_en='1'
    wait until falling_edge(clk);
    reset <= '1';
    wait for 2 * T_CLK;
    assert flag_pelota = '0' and timer_en = '1'
      report "ERROR: el reset no reinicia flag_pelota ni timer_en" severity error;

    reset <= '0';
    wait for 2 * T_TICK;
    assert flag_pelota = '0' and timer_en = '1'
      report "ERROR: disparo falso tras reiniciar partida" severity error;

    report "control_meta_tb: TODOS LOS CASOS OK" severity note;
    fin_sim <= true;
    wait;
  end process estimulos;

end architecture sim;
