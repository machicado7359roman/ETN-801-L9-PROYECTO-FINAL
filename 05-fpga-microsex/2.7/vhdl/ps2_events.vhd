-- Set-2 E0/F0 prefix handling; Pause E1 sequence is consumed, not emitted as Ctrl.
library ieee;
use ieee.std_logic_1164.all;
entity ps2_events is
  port(clk,reset: in std_logic; data: in std_logic_vector(7 downto 0);
       valid,frame_error: in std_logic;
       keycode: out std_logic_vector(7 downto 0);
       extended,released,event_valid: out std_logic);
end;
architecture rtl of ps2_events is
  signal ext,brk: std_logic := '0';
  signal skip: natural range 0 to 7 := 0;
begin
  process(clk)
  begin
    if rising_edge(clk) then
      event_valid<='0';
      if reset='1' or frame_error='1' then
        ext<='0';brk<='0';skip<=0;keycode<=(others=>'0');extended<='0';released<='0';
      elsif valid='1' then
        if skip>0 then skip<=skip-1;
        elsif data=x"E1" then skip<=7;ext<='0';brk<='0';
        elsif data=x"E0" then ext<='1';
        elsif data=x"F0" then brk<='1';
        elsif data=x"AA" or data=x"FA" or data=x"FE" then ext<='0';brk<='0';
        else
          keycode<=data;extended<=ext;released<=brk;event_valid<='1';ext<='0';brk<='0';
        end if;
      end if;
    end if;
  end process;
end;
