----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 17.12.2026 11:24:18
-- Design Name: 
-- Module Name: control_meta - Behavioral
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

entity control_meta is
  generic (
    IR_FILTRO_MS : positive := 4  -- ticks de 1 ms seguidos para aceptar la bola
  );
  port (
    clk         : in  std_logic;
    reset       : in  std_logic;  -- activo a nivel alto (como el resto de modulos)
    tick_1khz   : in  std_logic;  -- pulso de 1 ciclo cada 1 ms (desde prescaler)
    sensor_ir   : in  std_logic;  -- '1' = sin bola (reposo), '0' = bola detectada
    flag_pelota : out std_logic;  -- pasa a '1' al pasar la bola y se enclava
    timer_en    : out std_logic   -- '1' = temporizador activo, '0' = temporizador parado
  );
end entity control_meta;

architecture estructural of control_meta is
  signal s_ir_raw_activo : std_logic;
  signal s_ir_sync       : std_logic;
  signal s_ir_filt       : std_logic;
  signal s_bola_pulso    : std_logic;
  signal s_flag_pelota   : std_logic := '0';
  signal s_timer_en      : std_logic := '1';
begin

  -- Invertimos antes del sincronizador: '0' = sin bola, '1' = bola
  -- Asi coincide con el valor '0' que fuerza el reset en sincronizador
  s_ir_raw_activo <= not sensor_ir;

  -- 1) Sincronizar la entrada del sensor IR
  u_sync_ir : entity work.sincronizador
    port map (
      clk      => clk,
      reset    => reset,
      async_in => s_ir_raw_activo,
      sync_out => s_ir_sync
    );

  -- 2) Filtrar pulsos cortos de ruido
  u_debo_ir : entity work.antirrebote
    generic map (ESTABLE_MS => IR_FILTRO_MS)
    port map (
      clk     => clk,
      reset   => reset,
      tick    => tick_1khz,
      entrada => s_ir_sync,
      salida  => s_ir_filt
    );

  -- 3) Pulso de 1 ciclo cuando la deteccion filtrada sube a '1'
  u_flanco_ir : entity work.detector_flanco
    port map (
      clk     => clk,
      reset   => reset,
      entrada => s_ir_filt,
      pulso   => s_bola_pulso
    );

  -- 4) Enclavamiento de flags: al detectar la bola se activa flag_pelota y se para timer_en
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        s_flag_pelota <= '0';
        s_timer_en    <= '1';
      elsif s_bola_pulso = '1' then
        s_flag_pelota <= '1';
        s_timer_en    <= '0';
      end if;
    end if;
  end process;

  flag_pelota <= s_flag_pelota;
  timer_en    <= s_timer_en;

end architecture estructural;
