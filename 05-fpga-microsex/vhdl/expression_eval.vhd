-- Bounded, serial expression evaluator: literals, symbols, + - * %, parentheses.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.text_pkg.all;
entity expression_eval is
  port(clk,reset,start: in std_logic; expression: in text_t;
    busy,done,error: out std_logic; result: out unsigned(31 downto 0);
    symbol_name: out name_t; symbol_req: out std_logic;
    symbol_ready,symbol_found: in std_logic; symbol_value: in unsigned(31 downto 0));
end;
architecture rtl of expression_eval is
  type phase_t is (idle,scan,number_parse,identifier_parse,lookup,push_value,reduce_op,modulus,finish,failed);
  signal phase: phase_t := idle;
  type values_t is array(0 to 15) of unsigned(31 downto 0);
  type ops_t is array(0 to 15) of character;
  signal values: values_t;
  signal ops: ops_t;
  signal nv,no: natural range 0 to 16 := 0;
  signal pos: natural range 1 to 129 := 1;
  signal token: name_t := EMPTY_NAME;
  signal token_len: natural range 0 to NAME_WIDTH := 0;
  signal number_value,atom,divisor,dividend: unsigned(31 downto 0) := (others=>'0');
  signal remainder_value: unsigned(32 downto 0) := (others=>'0');
  signal remaining: natural range 0 to 32 := 0;
  signal base: natural range 2 to 16 := 10;
  signal have_digit: boolean := false;
  signal expect_value,negate: boolean := true;
  signal pending: character := ' ';
  function priority(c: character) return natural is
  begin if c='~' then return 3;elsif c='*' or c='%' then return 2;elsif c='+' or c='-' then return 1;else return 0;end if;end;
begin
  busy<='0' when phase=idle else '1';symbol_req<='1' when phase=lookup else '0';symbol_name<=token;
  process(clk)
    variable c: character;
    variable d: integer;
    variable rem_next: unsigned(32 downto 0);
  begin
    if rising_edge(clk) then
      done<='0';
      if reset='1' then phase<=idle;error<='0';result<=(others=>'0');
      else
        c:=' ';if pos<=128 then c:=upper(expression(pos));end if;
        case phase is
          when idle =>
            if start='1' then
              nv<=0;no<=0;pos<=1;expect_value<=true;negate<=false;error<='0';phase<=scan;
            end if;
          when scan =>
            if pos=129 then
              if expect_value then phase<=failed;else pending<=' ';phase<=reduce_op;end if;
            elsif c=' ' then pos<=pos+1;
            elsif expect_value then
              if c='-' then negate<=not negate;pos<=pos+1;
              elsif c='+' then pos<=pos+1;
              elsif c='(' then
                if no=16 or (negate and no>=15) then phase<=failed;
                elsif negate then ops(no)<='~';ops(no+1)<='(';no<=no+2;pos<=pos+1;negate<=false;
                else ops(no)<='(';no<=no+1;pos<=pos+1;end if;
              elsif c>='0' and c<='9' then
                number_value<=(others=>'0');base<=10;have_digit<=false;phase<=number_parse;
                if c='0' and pos<128 then
                  if upper(expression(pos+1))='X' then base<=16;pos<=pos+2;
                  elsif upper(expression(pos+1))='B' then base<=2;pos<=pos+2;end if;
                end if;
              elsif name_char(c) then token<=EMPTY_NAME;token_len<=0;phase<=identifier_parse;
              else phase<=failed;end if;
            elsif c='+' or c='-' or c='*' or c='%' or c=')' then pending<=c;phase<=reduce_op;
            else phase<=failed;end if;
          when number_parse =>
            d:=digit(c);
            if pos<=128 and d>=0 and d<base then
              have_digit<=true;
              if base=16 then number_value<=shift_left(number_value,4)+to_unsigned(d,32);
              elsif base=2 then number_value<=shift_left(number_value,1)+to_unsigned(d,32);
              else number_value<=shift_left(number_value,3)+shift_left(number_value,1)+to_unsigned(d,32);end if;
              pos<=pos+1;
            elsif not have_digit then phase<=failed;
            else atom<=number_value;phase<=push_value;end if;
          when identifier_parse =>
            if pos<=128 and name_char(c) then
              if token_len=NAME_WIDTH then phase<=failed;
              else token(token_len+1)<=c;token_len<=token_len+1;pos<=pos+1;end if;
            else phase<=lookup;end if;
          when lookup =>
            if symbol_ready='1' then
              if symbol_found='1' then atom<=symbol_value;phase<=push_value;else phase<=failed;end if;
            end if;
          when push_value =>
            if nv=16 then phase<=failed;
            else
              values(nv)<=atom;if negate then values(nv)<=0-atom;end if;
              nv<=nv+1;negate<=false;expect_value<=false;phase<=scan;
            end if;
          when reduce_op =>
            if no>0 and ops(no-1)/='(' and (pending=')' or pending=' ' or priority(ops(no-1))>=priority(pending)) then
              if ops(no-1)='~' then
                if nv=0 then phase<=failed;else values(nv-1)<=0-values(nv-1);no<=no-1;end if;
              elsif nv<2 then phase<=failed;
              else
                case ops(no-1) is
                  when '+' => values(nv-2)<=values(nv-2)+values(nv-1);
                  when '-' => values(nv-2)<=values(nv-2)-values(nv-1);
                  when '*' => values(nv-2)<=resize(values(nv-2)*values(nv-1),32);
                  when '%' =>
                    if values(nv-1)=0 then phase<=failed;
                    else divisor<=values(nv-1);dividend<=values(nv-2);remaining<=32;remainder_value<=(others=>'0');phase<=modulus;end if;
                  when others => phase<=failed;
                end case;
                if ops(no-1)/='%' then nv<=nv-1;no<=no-1;end if;
              end if;
            elsif pending=' ' then
              if no/=0 or nv/=1 then phase<=failed;else result<=values(0);phase<=finish;end if;
            elsif pending=')' then
              if no=0 then phase<=failed;else no<=no-1;pos<=pos+1;phase<=scan;end if;
            elsif no=16 then phase<=failed;
            else ops(no)<=pending;no<=no+1;expect_value<=true;pos<=pos+1;phase<=scan;end if;
          when modulus =>
            rem_next:=shift_left(remainder_value,1);rem_next(0):=dividend(31);
            if rem_next>=('0'&divisor) then rem_next:=rem_next-('0'&divisor);end if;
            dividend<=shift_left(dividend,1);remainder_value<=rem_next;remaining<=remaining-1;
            if remaining=1 then values(nv-2)<=rem_next(31 downto 0);nv<=nv-1;no<=no-1;phase<=reduce_op;end if;
          when finish => done<='1';phase<=idle;
          when failed => error<='1';done<='1';phase<=idle;
        end case;
      end if;
    end if;
  end process;
end;
