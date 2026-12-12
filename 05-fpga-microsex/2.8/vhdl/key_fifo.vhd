library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity key_fifo is
  port(clk,reset,push,pop: in std_logic;data_in: in unsigned(8 downto 0);
    data_out: out unsigned(8 downto 0);empty,overflow: out std_logic);
end;
architecture rtl of key_fifo is
  type memory_t is array(0 to 63) of unsigned(8 downto 0);
  signal ram: memory_t;
  signal head,tail: natural range 0 to 63 := 0;
  signal count: natural range 0 to 64 := 0;
begin
  data_out<=ram(head);empty<='1' when count=0 else '0';
  process(clk)
    variable put,take: boolean;
  begin
    if rising_edge(clk) then
      if reset='1' then head<=0;tail<=0;count<=0;overflow<='0';
      else
        take:=pop='1' and count>0;put:=push='1' and (count<64 or take);
        if push='1' and not put then overflow<='1';end if;
        if put then ram(tail)<=data_in;tail<=(tail+1) mod 64;end if;
        if take then head<=(head+1) mod 64;end if;
        if put and not take then count<=count+1;elsif take and not put then count<=count-1;end if;
      end if;
    end if;
  end process;
end;
