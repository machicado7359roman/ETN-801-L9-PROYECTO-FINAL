library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
package text_pkg is
  constant LINE_WIDTH: positive := 128;
  constant SOURCE_LINES: positive := 1024;
  subtype text_t is string(1 to LINE_WIDTH);
  constant NAME_WIDTH: positive := 32;
  subtype name_t is string(1 to NAME_WIDTH);
  constant EMPTY_TEXT: text_t := (others=>' ');
  constant EMPTY_NAME: name_t := (others=>' ');
  type parsed_t is record label_name: name_t; operation: string(1 to 6); args: text_t; valid: boolean; end record;
  function parse_line(s: text_t) return parsed_t;
  function upper(c: character) return character;
  function digit(c: character) return integer;
  function name_char(c: character) return boolean;
  function trimmed(s: string) return natural;
  function hexchar(n: unsigned(3 downto 0)) return character;
  function packed(s: string) return std_logic_vector;
end;
package body text_pkg is
  function parse_line(s: text_t) return parsed_t is
    variable r: parsed_t := (EMPTY_NAME,(others=>' '),EMPTY_TEXT,true);
    variable clean,t: text_t := EMPTY_TEXT;
    variable p,n: natural := 1;
    variable quote: character := ' ';
    procedure token(variable pos: inout natural; variable word: out text_t) is
      variable k: natural := 1;
    begin
      word:=EMPTY_TEXT;
      for i in 1 to 128 loop
        exit when pos>128;exit when clean(pos)/=' ';pos:=pos+1;
      end loop;
      for i in 1 to 128 loop
        exit when pos>128;exit when clean(pos)=' ' or clean(pos)=':';
        word(k):=upper(clean(pos));k:=k+1;pos:=pos+1;
      end loop;
    end;
  begin
    for i in 1 to 128 loop
      if quote=' ' and s(i)=';' then exit;end if;
      if s(i)='"' or s(i)=character'val(39) then
        if quote=' ' then quote:=s(i);elsif quote=s(i) then quote:=' ';end if;
      end if;
      clean(i):=s(i);
    end loop;
    token(p,t);
    if p<=128 and clean(p)=':' then
      if trimmed(t)>NAME_WIDTH then r.valid:=false;end if;
      r.label_name:=t(name_t'range);p:=p+1;token(p,t);
    else
      n:=p;
      for i in 1 to 128 loop exit when n>128;exit when clean(n)/=' ';n:=n+1;end loop;
      if n<=128 and clean(n)='.' then
        if trimmed(t)>NAME_WIDTH then r.valid:=false;end if;
        r.label_name:=t(name_t'range);p:=n;token(p,t);
      end if;
    end if;
    if trimmed(t)>6 then r.valid:=false;end if;
    r.operation:=t(1 to 6);
    for i in 1 to 128 loop exit when p>128;exit when clean(p)/=' ';p:=p+1;end loop;
    for i in 1 to 128 loop if p+i-1<=128 then r.args(i):=clean(p+i-1);end if;end loop;
    return r;
  end;
  function upper(c: character) return character is
  begin if (c>='a' and c<='z') or character'pos(c)=241 then return character'val(character'pos(c)-32);else return c;end if;end;
  function digit(c: character) return integer is
  begin
    if c>='0' and c<='9' then return character'pos(c)-48;
    elsif upper(c)>='A' and upper(c)<='F' then return character'pos(upper(c))-55;
    else return -1;end if;
  end;
  function name_char(c: character) return boolean is
  begin return (upper(c)>='A' and upper(c)<='Z') or character'pos(upper(c))=209 or (c>='0' and c<='9') or c='_';end;
  function trimmed(s: string) return natural is
    variable n: natural := 0;
  begin for i in s'range loop if s(i)/=' ' then n:=i-s'low+1;end if;end loop;return n;end;
  function hexchar(n: unsigned(3 downto 0)) return character is
  begin if n<10 then return character'val(48+to_integer(n));else return character'val(55+to_integer(n));end if;end;
  function packed(s: string) return std_logic_vector is
    variable r: std_logic_vector(s'length*8-1 downto 0);
  begin for i in 0 to s'length-1 loop r((s'length-i)*8-1 downto (s'length-i-1)*8):=std_logic_vector(to_unsigned(character'pos(s(s'low+i)),8));end loop;return r;end;
end;
