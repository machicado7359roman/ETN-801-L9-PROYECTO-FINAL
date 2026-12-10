library ieee;use ieee.std_logic_1164.all;use ieee.numeric_std.all;
library altera_mf;use altera_mf.altera_mf_components.all;
entity video_pll is port(clock_50:in std_logic;pixel_clock,locked:out std_logic);end;
architecture rtl of video_pll is
  signal clocks:std_logic_vector(4 downto 0);
  signal startup:unsigned(4 downto 0):=(others=>'0');
  signal pll_reset:std_logic;
begin
  process(clock_50)begin if rising_edge(clock_50)then
    if startup/=31 then startup<=startup+1;end if;
  end if;end process;
  pll_reset<='1' when startup/=31 else '0';
  pll:altpll generic map(inclk0_input_frequency=>20000,clk0_multiply_by=>13,clk0_divide_by=>10,
    intended_device_family=>"Cyclone V",operation_mode=>"NORMAL",compensate_clock=>"CLK0",
    clk0_counter=>"C0",clk1_counter=>"UNUSED",clk2_counter=>"UNUSED",clk3_counter=>"UNUSED",clk4_counter=>"UNUSED",
    clk5_counter=>"UNUSED",clk6_counter=>"UNUSED",clk7_counter=>"UNUSED",clk8_counter=>"UNUSED",clk9_counter=>"UNUSED",feedback_source=>"CLK0",
    port_clk1=>"PORT_UNUSED",port_clk2=>"PORT_UNUSED",port_clk3=>"PORT_UNUSED",port_clk4=>"PORT_UNUSED",
    width_clock=>5,port_activeclock=>"PORT_UNUSED",port_areset=>"PORT_USED",
    port_inclk0=>"PORT_USED",port_inclk1=>"PORT_UNUSED",port_locked=>"PORT_USED",
    port_clk0=>"PORT_USED")
    port map(inclk=>(0=>clock_50,1=>'0'),clk=>clocks,locked=>locked,areset=>pll_reset);
  pixel_clock<=clocks(0);
end;
