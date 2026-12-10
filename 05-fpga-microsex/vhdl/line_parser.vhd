-- Serial lexer: bounded work per clock, independent of source-line length.
library ieee;use ieee.std_logic_1164.all;
use work.text_pkg.all;
entity line_parser is
  port(clk,reset,start:in std_logic;text:in text_t;done:out std_logic;result:out parsed_t);
end;
architecture rtl of line_parser is
  type phase_t is (idle,skip_first,first_word,after_first,skip_op,op_word,args,finish);
  signal phase:phase_t:=idle;
  signal p:natural range 1 to 129:=1;
  signal n:natural range 0 to 128:=0;
  signal arg_pos:natural range 1 to 129:=1;
  signal token:text_t:=EMPTY_TEXT;
  signal r:parsed_t:=(EMPTY_NAME,(others=>' '),EMPTY_TEXT,true);
  signal quote:character:=' ';
begin
  result<=r;
  process(clk)
    variable c:character;
  begin
    if rising_edge(clk) then
      done<='0';c:=' ';if p<=128 then c:=text(p);end if;
      if reset='1' then phase<=idle;
      else
        case phase is
          when idle=>if start='1' then
            p<=1;n<=0;arg_pos<=1;token<=EMPTY_TEXT;r<=(EMPTY_NAME,(others=>' '),EMPTY_TEXT,true);quote<=' ';phase<=skip_first;
          end if;
          when skip_first=>
            if p=129 or c=';' then phase<=finish;
            elsif c=' ' then p<=p+1;else phase<=first_word;end if;
          when first_word=>
            if c=':' then
              r.label_name<=token(name_t'range);if n>NAME_WIDTH then r.valid<=false;end if;
              p<=p+1;n<=0;token<=EMPTY_TEXT;phase<=skip_op;
            elsif p=129 or c=';' then
              r.operation<=token(1 to 6);if n>6 then r.valid<=false;end if;phase<=finish;
            elsif c=' ' then p<=p+1;phase<=after_first;
            else token(n+1)<=upper(c);n<=n+1;p<=p+1;end if;
          when after_first=>
            if p=129 or c=';' then r.operation<=token(1 to 6);if n>6 then r.valid<=false;end if;phase<=finish;
            elsif c=' ' then p<=p+1;
            elsif c='.' then
              r.label_name<=token(name_t'range);if n>NAME_WIDTH then r.valid<=false;end if;n<=0;token<=EMPTY_TEXT;phase<=op_word;
            else r.operation<=token(1 to 6);if n>6 then r.valid<=false;end if;phase<=args;end if;
          when skip_op=>
            if p=129 or c=';' then phase<=finish;
            elsif c=' ' then p<=p+1;else phase<=op_word;end if;
          when op_word=>
            if p=129 or c=';' then r.operation<=token(1 to 6);if n>6 then r.valid<=false;end if;phase<=finish;
            elsif c=' ' then
              r.operation<=token(1 to 6);if n>6 then r.valid<=false;end if;p<=p+1;phase<=args;
            else token(n+1)<=upper(c);n<=n+1;p<=p+1;end if;
          when args=>
            if p=129 or (c=';' and quote=' ') then phase<=finish;
            elsif c=' ' and arg_pos=1 then p<=p+1;
            else
              r.args(arg_pos)<=c;arg_pos<=arg_pos+1;p<=p+1;
              if c='"' or c=character'val(39) then
                if quote=' ' then quote<=c;elsif quote=c then quote<=' ';end if;
              end if;
            end if;
          when finish=>if quote/=' ' then r.valid<=false;end if;done<='1';phase<=idle;
        end case;
      end if;
    end if;
  end process;
end;
