-- Set-2 to ASCII/navigation. F1..F12 are 272..283; arrows/home/end are 256..263.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity keyboard_ascii is
  port(clk,reset: in std_logic;scan: in std_logic_vector(7 downto 0);
    extended,released,valid: in std_logic;layout: in unsigned(1 downto 0);
    key: out unsigned(8 downto 0);key_valid: out std_logic);
end;
architecture rtl of keyboard_ascii is
  signal left_shift,right_shift,altgr,caps: std_logic := '0';
begin
  process(clk)
    variable c: character;
    variable n: natural;
    variable shift: boolean;
  begin
    if rising_edge(clk) then
      key_valid<='0';
      if reset='1' then left_shift<='0';right_shift<='0';altgr<='0';caps<='0';
      elsif valid='1' then
        shift:=(left_shift or right_shift)='1';c:=character'val(0);n:=0;
        if scan=x"12" and extended='0' then left_shift<=not released;
        elsif scan=x"59" and extended='0' then right_shift<=not released;
        elsif scan=x"11" and extended='1' then altgr<=not released;
        elsif scan=x"58" and released='0' then caps<=not caps;
        elsif released='0' then
          if extended='1' then
            case scan is
              when x"6B"=>n:=256;when x"74"=>n:=257;when x"75"=>n:=258;when x"72"=>n:=259;
              when x"6C"=>n:=260;when x"69"=>n:=261;when x"7D"=>n:=262;when x"7A"=>n:=263;
              when x"71"=>n:=127;when x"5A"=>n:=13;
              -- The keypad slash and Enter use E0-prefixed Set-2 codes.
              when x"4A"=>c:='/';
              when others=>null;
            end case;
          else
            case scan is
              when x"1C"=>c:='a';when x"32"=>c:='b';when x"21"=>c:='c';when x"23"=>c:='d';
              when x"24"=>c:='e';when x"2B"=>c:='f';when x"34"=>c:='g';when x"33"=>c:='h';
              when x"43"=>c:='i';when x"3B"=>c:='j';when x"42"=>c:='k';when x"4B"=>c:='l';
              when x"3A"=>c:='m';when x"31"=>c:='n';when x"44"=>c:='o';when x"4D"=>c:='p';
              when x"15"=>c:='q';when x"2D"=>c:='r';when x"1B"=>c:='s';when x"2C"=>c:='t';
              when x"3C"=>c:='u';when x"2A"=>c:='v';when x"1D"=>c:='w';when x"22"=>c:='x';
              when x"35"=>c:='y';when x"1A"=>c:='z';
              when x"16"=>c:='1';if shift then c:='!';end if;
              when x"1E"=>c:='2';if shift then c:='"';if layout=2 then c:='@';end if;end if;
              when x"26"=>c:='3';if shift or altgr='1' then c:='#';end if;
              when x"25"=>c:='4';if shift then c:='$';end if;
              when x"2E"=>c:='5';if shift then c:='%';end if;
              when x"36"=>c:='6';if shift then c:='&';if layout=2 then c:='^';end if;end if;
              when x"3D"=>c:='7';if shift then c:='/';if layout=2 then c:='&';end if;end if;
              when x"3E"=>c:='8';if shift then c:='(';if layout=2 then c:='*';end if;end if;
              when x"46"=>c:='9';if shift then c:=')';if layout=2 then c:='(';end if;end if;
              when x"45"=>c:='0';if shift then c:='=';if layout=2 then c:=')';end if;end if;
              when x"4E"=>c:=character'val(39);if shift then c:='?';end if;
                if layout=2 then c:='-';if shift then c:='_';end if;end if;
              when x"55"=>c:='+';if shift then c:='*';end if;
                if layout=2 then c:='=';if shift then c:='+';end if;end if;
              when x"5B"=>c:='+';if shift then c:='*';end if;
              when x"4C"=>if layout=2 then c:=';';if shift then c:=':';end if;
                else c:=character'val(241);end if;
              when x"52"=>c:=character'val(39);if shift then c:='"';end if;
              when x"41"=>c:=',';if shift then c:=';';if layout=2 then c:='<';end if;end if;
              when x"49"=>c:='.';if shift then c:=':';if layout=2 then c:='>';end if;end if;
              when x"4A"=>c:='-';if shift then c:='_';end if;
                if layout=2 then c:='/';if shift then c:='?';end if;end if;
              -- Numeric keypad. These always emit calculator characters,
              -- independently of Num Lock, so the FPGA editor remains usable
              -- with keyboards whose LED state is unknown after power-up.
              when x"70"=>c:='0';when x"69"=>c:='1';when x"72"=>c:='2';
              when x"7A"=>c:='3';when x"6B"=>c:='4';when x"73"=>c:='5';
              when x"74"=>c:='6';when x"6C"=>c:='7';when x"75"=>c:='8';
              when x"7D"=>c:='9';when x"71"=>c:='.';when x"79"=>c:='+';
              when x"7B"=>c:='-';when x"7C"=>c:='*';
              when x"29"=>c:=' ';when x"66"=>n:=8;when x"5A"=>n:=13;when x"0D"=>n:=9;when x"76"=>n:=27;
              when x"05"=>n:=272;when x"06"=>n:=273;when x"04"=>n:=274;when x"0C"=>n:=275;
              when x"03"=>n:=276;when x"0B"=>n:=277;when x"83"=>n:=278;when x"0A"=>n:=279;
              when x"01"=>n:=280;when x"09"=>n:=281;when x"78"=>n:=282;when x"07"=>if shift then n:=284;else n:=283;end if;
              when others=>null;
            end case;
            if ((c>='a' and c<='z') or character'pos(c)=241) and (shift xor (caps='1')) then c:=character'val(character'pos(c)-32);end if;
          end if;
          -- Character-producing extended keys (currently keypad '/') must
          -- follow the same output path as ordinary keys.
          if c/=character'val(0) then n:=character'pos(c);end if;
          if n/=0 then key<=to_unsigned(n,9);key_valid<='1';end if;
        end if;
      end if;
    end if;
  end process;
end;
