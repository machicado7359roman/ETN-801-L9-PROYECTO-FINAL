-- Display RAM is written on sys_clk and read on the PLL pixel clock.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.ui_assets_pkg.all;
use work.scope_pkg.all;
entity text_video is
  port(sys_clk,pixel_clk,reset: in std_logic;
    write_en: in std_logic;write_addr: in unsigned(12 downto 0);write_data: in std_logic_vector(15 downto 0);
    red,green,blue: out std_logic_vector(7 downto 0);hs,vs,blank_n: out std_logic;
    sys_reset,scope_open,scope_reference_valid,scope_calibration,scope_reading_valid:in std_logic;
    scope_reading:in scope_byte;
    scope_reference:in scope_byte;scope_scale:in scope_zoom;
    scope_count:in natural range 0 to SCOPE_SAMPLES;
    scope_hall:in scope_history; scope_duty:in scope_byte);
end;
architecture rtl of text_video is
  type ram_t is array(0 to 8191) of std_logic_vector(15 downto 0);
  signal ram: ram_t := (others=>x"0020");
  type palette_t is array(0 to 15) of std_logic_vector(23 downto 0);
  constant palette: palette_t := (x"000000",x"0000DD",x"00DD00",x"00DDDD",
    x"DD0000",x"DD00DD",x"DDDD00",x"DDDDDD",x"101820",x"344552",
    x"70D6A3",x"58C6DE",x"FF7382",x"9FB0C4",x"F4C477",x"F4F7FA");
  signal x,y: unsigned(10 downto 0);
  signal h,v,active,frame_start,plot_override,calibration_overlay: std_logic;
  signal plot_color:std_logic_vector(23 downto 0);
  -- No power-up assignment here: M10K read-register power-up must remain
  -- unconstrained for Quartus 18.1 to infer the dual-clock RAM.
  signal cell: std_logic_vector(15 downto 0);
  signal gx: natural range 0 to 7:=0;signal gy: natural range 0 to 15:=0;
  signal h1,v1: std_logic:='1';signal a1:std_logic:='0';
begin
  timing: entity work.vga_timing port map(pixel_clk,reset,x,y,h,v,active,frame_start);
  traces:entity work.scope_plot port map(sys_clk,sys_reset,pixel_clk,reset,scope_open,scope_reference_valid,
    scope_calibration,scope_reading_valid,scope_reading,scope_reference,scope_scale,scope_count,
    scope_hall,scope_duty,x,y,frame_start,plot_override,calibration_overlay,plot_color);
  process(sys_clk) begin if rising_edge(sys_clk) then if write_en='1' then ram(to_integer(write_addr))<=write_data;end if;end if;end process;
  process(pixel_clk)
    variable on_pixel: std_logic;
    variable fg,bg,color: std_logic_vector(3 downto 0);
    variable ra: natural;
  begin
    if rising_edge(pixel_clk) then
      ra:=0;
      if active='1' then ra:=to_integer(y(9 downto 4))*128+to_integer(x(9 downto 3));end if;
      cell<=ram(ra);gx<=to_integer(x(2 downto 0));gy<=to_integer(y(3 downto 0));h1<=h;v1<=v;a1<=active;
      hs<=h1;vs<=v1;blank_n<=a1;
      on_pixel:='0';if a1='1' then on_pixel:=glyph(cell(7 downto 0),gx,gy);end if;
      fg:=cell(11 downto 8);bg:=cell(15 downto 12);
      if on_pixel='1' then color:=fg;else color:=bg;end if;
      red<=(others=>'0');green<=(others=>'0');blue<=(others=>'0');
      if a1='1' and plot_override='1' and (calibration_overlay='0' or on_pixel='0') then
        red<=plot_color(23 downto 16);green<=plot_color(15 downto 8);blue<=plot_color(7 downto 0);
      elsif a1='1' then
        red<=palette(to_integer(unsigned(color)))(23 downto 16);
        green<=palette(to_integer(unsigned(color)))(15 downto 8);
        blue<=palette(to_integer(unsigned(color)))(7 downto 0);
      end if;
    end if;
  end process;
end;
