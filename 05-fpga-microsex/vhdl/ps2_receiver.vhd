-- PS/2 receive path, 50 MHz system clock. No clocks derived from PS/2 pins.
-- Two-stage synchronizers, stable-clock filter, odd parity and frame timeout.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity ps2_receiver is
  generic(TIMEOUT_CYCLES: positive := 100000; FILTER_CYCLES: positive := 8);
  port(clk,reset,ps2_clk,ps2_dat: in std_logic;
       data: out std_logic_vector(7 downto 0);
       valid,frame_error: out std_logic);
end;
architecture rtl of ps2_receiver is
  signal cs,ds: std_logic_vector(1 downto 0) := "11";
  attribute altera_attribute: string;
  attribute altera_attribute of cs,ds: signal is "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS";
  signal filtered: std_logic := '1';
  signal stable_count: natural range 0 to FILTER_CYCLES-1 := 0;
  signal bit_count: natural range 0 to 10 := 0;
  signal timeout: natural range 0 to TIMEOUT_CYCLES-1 := 0;
  signal value: std_logic_vector(7 downto 0) := (others=>'0');
  signal parity: std_logic := '0';
begin
  process(clk)
    variable falling: boolean;
  begin
    if rising_edge(clk) then
      cs<=cs(0)&ps2_clk;ds<=ds(0)&ps2_dat;
      valid<='0';frame_error<='0';falling:=false;
      if reset='1' then
        cs<="11";ds<="11";filtered<='1';stable_count<=0;bit_count<=0;timeout<=0;
        data<=(others=>'0');value<=(others=>'0');parity<='0';
      else
        if cs(1)=filtered then stable_count<=0;
        elsif stable_count=FILTER_CYCLES-1 then
          stable_count<=0;filtered<=cs(1);falling:=cs(1)='0';
        else stable_count<=stable_count+1; end if;
        if bit_count=0 then timeout<=0;
        elsif timeout=TIMEOUT_CYCLES-1 then
          bit_count<=0;timeout<=0;frame_error<='1';
        else timeout<=timeout+1;end if;
        if falling then
          timeout<=0;
          case bit_count is
            when 0 => if ds(1)='0' then bit_count<=1;parity<='0';end if;
            when 1 to 8 =>
              value(bit_count-1)<=ds(1);parity<=parity xor ds(1);bit_count<=bit_count+1;
            when 9 => parity<=parity xor ds(1);bit_count<=10;
            when 10 =>
              bit_count<=0;
              if ds(1)='1' and parity='1' then data<=value;valid<='1';
              else frame_error<='1';end if;
          end case;
        end if;
      end if;
    end if;
  end process;
end;
