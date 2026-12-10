-- VESA DMT 1024x768 at 60 Hz: 65 MHz, 1344x806 total, negative sync.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity vga_timing is
  port(pixel_clk,reset: in std_logic;
       x,y: out unsigned(10 downto 0);
       hsync,vsync,active,frame_start: out std_logic);
end;
architecture rtl of vga_timing is
  signal h: natural range 0 to 1343 := 0;
  signal v: natural range 0 to 805 := 0;
begin
  x<=to_unsigned(h,11);y<=to_unsigned(v,11);
  hsync<='0' when h>=1048 and h<1184 else '1';
  vsync<='0' when v>=771 and v<777 else '1';
  active<='1' when h<1024 and v<768 else '0';
  frame_start<='1' when h=0 and v=0 else '0';
  process(pixel_clk)
  begin
    if rising_edge(pixel_clk) then
      if reset='1' then h<=0;v<=0;
      elsif h=1343 then
        h<=0;if v=805 then v<=0;else v<=v+1;end if;
      else h<=h+1;end if;
    end if;
  end process;
end;
