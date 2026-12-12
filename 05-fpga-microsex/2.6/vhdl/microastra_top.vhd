library ieee;use ieee.std_logic_1164.all;use ieee.numeric_std.all;
library altera_mf; use altera_mf.altera_mf_components.all;
use work.microsex_pkg.all;
use work.scope_pkg.all;
entity microastra_top is
  port(ADC_DOUT:in std_logic; ADC_CONVST,ADC_SCLK,ADC_DIN:out std_logic; GPIO_DATA:inout std_logic_vector(7 downto 0); GPIO_ADDR:out unsigned(15 downto 0); GPIO_RD,GPIO_WR,GPIO_P,ADC_CLOCK,ADC_START_ALE:out std_logic; LEDR:out std_logic_vector(3 downto 0);HPS_LCM_SPIM_CLK,HPS_LCM_SPIM_SS,HPS_LCM_SPIM_MOSI:out std_logic; HPS_LCM_SPIM_MISO:in std_logic; HPS_LCM_RST_N,HPS_LCM_D_C,HPS_LCM_BK:inout std_logic; CLOCK_50:in std_logic;PS2_CLK,PS2_DAT:in std_logic;
    VGA_R,VGA_G,VGA_B:out std_logic_vector(7 downto 0);
    VGA_CLK,VGA_HS,VGA_VS,VGA_BLANK_N,VGA_SYNC_N:out std_logic);
end;
architecture rtl of microastra_top is
  component lcd_hps is port(progress:out std_logic_vector(3 downto 0);clk,reset:in std_logic;live:in std_logic_vector(95 downto 0);HPS_LCM_SPIM_CLK,HPS_LCM_SPIM_SS,HPS_LCM_SPIM_MOSI:out std_logic; HPS_LCM_SPIM_MISO:in std_logic; HPS_LCM_RST_N,HPS_LCM_D_C,HPS_LCM_BK:inout std_logic); end component;
  signal bus_address:word_t; signal hall_byte, bus_input:byte_t; signal pwm:std_logic;
  signal cpu:cpu_state_t;
  signal pins_out:byte_t; signal drive:std_logic;
  signal ready:std_logic;
  signal live:std_logic_vector(95 downto 0);
  signal pixel_clk,locked,reset,pixel_reset:std_logic;
  signal power_on:unsigned(15 downto 0):=(others=>'0');
  signal lock_sync:std_logic_vector(1 downto 0):="00";
  signal pixel_rst_sync:std_logic_vector(1 downto 0):="11";
  attribute altera_attribute:string;
  attribute altera_attribute of pixel_rst_sync:signal is "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS";
  signal scan,keycode:std_logic_vector(7 downto 0);
  signal valid,frame_error,extended,released,event_valid,key_valid,screen_we:std_logic;
  signal key:unsigned(8 downto 0);signal layout:unsigned(1 downto 0);
  signal screen_addr:unsigned(12 downto 0);signal screen_data:std_logic_vector(15 downto 0);
  signal upload_addr:unsigned(16 downto 0);signal upload_data:std_logic_vector(7 downto 0);
  signal upload_request,upload_accepted:std_logic;signal upload_last:unsigned(9 downto 0);
  signal scope_open,scope_reference_valid,scope_calibration,scope_reading_valid:std_logic;
  signal scope_reference,scope_reading:scope_byte;
  signal scope_scale:scope_zoom;
  signal scope_count:natural range 0 to SCOPE_SAMPLES;
  signal scope_hall:scope_history; signal scope_duty:scope_byte;
begin
  hall:entity work.hall_ltc2308 port map(CLOCK_50,reset,ADC_DOUT,ADC_CONVST,ADC_SCLK,ADC_DIN,hall_byte);
  bus_input<=hall_byte when bus_address=x"2000" else unsigned(GPIO_DATA);
  GPIO_ADDR<=bus_address(15 downto 1)&pwm; -- JP1-19 replaces unused A0 on this bench
  GPIO_DATA<=std_logic_vector(pins_out) when drive='1' else (others=>'Z');
  pll:entity work.video_pll port map(CLOCK_50,pixel_clk,locked);
  process(CLOCK_50) begin if rising_edge(CLOCK_50) then
    lock_sync<=lock_sync(0)&locked;
    if power_on/=65535 then power_on<=power_on+1;end if;
  end if;end process;
  reset<='1' when power_on/=65535 or lock_sync(1)='0' else '0';
  process(pixel_clk) begin if rising_edge(pixel_clk) then pixel_rst_sync<=pixel_rst_sync(0)&reset;end if;end process;
  pixel_reset<=pixel_rst_sync(1);
  rx:entity work.ps2_receiver port map(CLOCK_50,reset,PS2_CLK,PS2_DAT,scan,valid,frame_error);
  events:entity work.ps2_events port map(CLOCK_50,reset,scan,valid,frame_error,keycode,extended,released,event_valid);
  keyboard:entity work.keyboard_ascii port map(CLOCK_50,reset,keycode,extended,released,event_valid,layout,key,key_valid);
  loader:entity work.jtag_import port map(CLOCK_50,upload_addr,upload_data,upload_request,upload_last,upload_accepted);
  console:entity work.microastra_console port map(CLOCK_50,reset,key_valid,key,screen_we,screen_addr,screen_data,layout,cpu,ready,open,
    upload_addr,upload_data,upload_request,upload_last,upload_accepted,
    bus_input,pins_out,bus_address,drive,GPIO_RD,GPIO_WR,GPIO_P,ADC_CLOCK,ADC_START_ALE,pwm,
    scope_open,scope_reference_valid,scope_calibration,scope_reading_valid,scope_reading,scope_reference,scope_scale,scope_count,scope_hall,scope_duty);
  -- One 96-bit JTAG word holds a complete, retired CPU snapshot.
  live<=std_logic_vector(unsigned'(cpu.pc & cpu.ix & cpu.iy & cpu.sp & cpu.a & cpu.b & cpu.c)) & ready & '0' & cpu.f;
  lcd: lcd_hps port map(LEDR,CLOCK_50,reset,live,HPS_LCM_SPIM_CLK,HPS_LCM_SPIM_SS,HPS_LCM_SPIM_MOSI,HPS_LCM_SPIM_MISO,HPS_LCM_RST_N,HPS_LCM_D_C,HPS_LCM_BK);
  video:entity work.text_video port map(CLOCK_50,pixel_clk,pixel_reset,screen_we,screen_addr,screen_data,VGA_R,VGA_G,VGA_B,VGA_HS,VGA_VS,VGA_BLANK_N,
    reset,scope_open,scope_reference_valid,scope_calibration,scope_reading_valid,scope_reading,scope_reference,scope_scale,scope_count,scope_hall,scope_duty);
  VGA_CLK<=not pixel_clk;VGA_SYNC_N<='0';
end;
