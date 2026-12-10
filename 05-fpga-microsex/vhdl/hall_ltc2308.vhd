library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- CH0 single-ended, unipolar. At 50 MHz each half-clock is 500 ns.
entity hall_ltc2308 is
  port(clk, reset, dout: in std_logic;
       convst, sclk, din: out std_logic;
       sample: out unsigned(7 downto 0));
end;
architecture rtl of hall_ltc2308 is
  constant command: std_logic_vector(11 downto 0) := "100010000000";
  signal divider: integer range 0 to 24 := 0;
  signal phase: integer range 0 to 63 := 0;
  signal shift: unsigned(11 downto 0);
  signal primed: boolean := false;
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset='1' then
        divider<=0; phase<=0; primed<=false; sample<=(others=>'0');
        convst<='0'; sclk<='0'; din<=command(11);
      elsif divider<24 then
        divider<=divider+1;
      else
        divider<=0;
        if phase=63 then phase<=0; else phase<=phase+1; end if;
        case phase is
          when 0 => convst<='1'; din<=command(11);
          when 5 => convst<='0';
          when 6 to 29 =>
            if phase mod 2=0 then
              sclk<='1'; shift<=shift(10 downto 0)&dout;
            else
              sclk<='0';
              if phase<29 then din<=command(10-(phase-7)/2); end if;
            end if;
          when 30 =>
            if primed then sample<=shift(11 downto 4); end if;
            primed<=true;
          when others => null;
        end case;
      end if;
    end if;
  end process;
end;
