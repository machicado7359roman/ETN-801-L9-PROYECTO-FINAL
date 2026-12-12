library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.microsex_decode_pkg.all;

package microsex_pkg is
  subtype byte_t is unsigned(7 downto 0);
  subtype word_t is unsigned(15 downto 0);
  -- Flag bit numbers follow upstream: C,V,H,N,Z,P = 0..5.
  subtype flags_t is std_logic_vector(5 downto 0);
  type cpu_state_t is record
    a,b,c: byte_t;
    f: flags_t;
    ix,iy,sp,pc: word_t;
    port_a: byte_t;
  end record;
  constant CPU_ZERO: cpu_state_t := ((others=>'0'), (others=>'0'), (others=>'0'),
    (others=>'0'), (others=>'0'), (others=>'0'), (others=>'0'), (others=>'0'), (others=>'0'));
  type alu_result_t is record
    value: byte_t;
    flags: flags_t;
  end record;
  function alu(a,b: byte_t; carry: std_logic; s: control_t) return alu_result_t;
  function execute_datapath(r: cpu_state_t; mem: byte_t; data: word_t;
                            s: control_t) return cpu_state_t;
  function store_value(r: cpu_state_t; mem: byte_t; s: control_t) return byte_t;
  function take_branch(s: control_t; f: flags_t) return boolean;
end package;

package body microsex_pkg is
  function selected_a(r: cpu_state_t; s: control_t) return byte_t is
  begin
    case s(23 to 24) is
      when "00" => return r.a;
      when "10" => return r.b;
      when "01" => return r.c;
      when others => return resize(unsigned(r.f),8);
    end case;
  end;
  function selected_b(r: cpu_state_t; mem: byte_t; s: control_t) return byte_t is
  begin
    case s(25 to 27) is
      when "000" => return r.port_a;
      when "100" => return mem;
      when "010" => return r.a;
      when "110" => return r.b;
      when "001" => return r.c;
      when others => return (others=>'0');
    end case;
  end;
  function alu(a,b: byte_t; carry: std_logic; s: control_t) return alu_result_t is
    variable o: alu_result_t := ((others=>'0'), (others=>'0'));
    variable x,y,t: byte_t;
    variable ci,co,v,p: std_logic;
    variable sum: unsigned(8 downto 0);
    variable half: unsigned(4 downto 0);
    variable op: natural;
  begin
    x := (others=>'0'); y := (others=>'0'); ci := s(0);
    if s(4)='1' then x:=a; end if;
    if s(3)='1' then y:=b; end if;
    if s(2)='1' then x:=not x; end if;
    if s(1)='1' then y:=not y; end if;
    if s(5)='1' then ci:=carry; end if;
    sum := ('0' & x)+('0' & y); half := ('0' & x(3 downto 0))+('0' & y(3 downto 0));
    if ci='1' then sum:=sum+1; half:=half+1; end if;
    case s(9 to 11) is
      when "000" => o.value:=a and b;
      when "100" => o.value:=a or b;
      when "010" => o.value:=a xor b;
      when "110" =>
        o.value:=sum(7 downto 0); o.flags(0):=sum(8); o.flags(2):=half(4);
        op:=0;
        for i in 0 to 4 loop if s(i)='1' then op:=op+2**i; end if; end loop;
        v:='0';
        if op>=24 then
          if (s(4) and s(3) and s(0))='1' then
            v:=(a(7) xor b(7)) and (o.value(7) xor a(7));
          else
            v:=(not(a(7) xor b(7))) and (o.value(7) xor a(7));
          end if;
        elsif op=17 and a=127 then v:='1';
        elsif op=18 and a=128 then v:='1';
        elsif op=21 and o.value=128 then v:='1'; end if;
        o.flags(1):=v;
      when "001" =>
        t:=a; if s(3)='1' then t:=b; end if;
        co:=carry;
        if s(8)='0' then
          if s(7)='0' then
            o.value:=t(0) & t(7 downto 1);
            if s(6)='1' then o.value(7):=carry; co:=t(0); end if;
          else
            o.value:=t(6 downto 0) & t(7);
            if s(6)='1' then o.value(0):=carry; co:=t(7); end if;
          end if;
        elsif s(7)='0' then
          o.value:=t(7) & t(7 downto 1); co:=t(0);
          if s(6)='1' then o.value(7):='0'; end if;
        else
          o.value:=t(6 downto 0) & '0'; co:=t(7);
        end if;
        o.flags(0):=co; o.flags(1):=o.value(7) xor co;
      when others => null;
    end case;
    o.flags(3):=o.value(7);
    if o.value=0 then o.flags(4):='1'; end if;
    p:='1'; for i in 0 to 7 loop p:=p xor o.value(i); end loop;
    o.flags(5):=p;
    return o;
  end;
  function execute_datapath(r: cpu_state_t; mem: byte_t; data: word_t;
                            s: control_t) return cpu_state_t is
    variable o: cpu_state_t := r;
    variable ar: alu_result_t;
    variable f: flags_t;
    variable ptr, delta: word_t;
    variable cmp: unsigned(16 downto 0);
  begin
    delta:=to_unsigned(1,16);
    if s(59)='0' then delta:=(others=>'1'); end if;
    if s(56)='1' then
      o.ix:=r.ix+delta; if s(60)='1' then o.ix:=data; end if;
    elsif s(57)='1' then
      o.iy:=r.iy+delta; if s(60)='1' then o.iy:=data; end if;
    elsif s(58)='1' then
      o.sp:=r.sp+delta; if s(60)='1' then o.sp:=data; end if;
    end if;
    ar:=alu(selected_a(r,s),selected_b(r,mem,s),r.f(0),s);
    f:=ar.flags;
    f(0):=(f(0) and s(12)) or s(13);
    f(1):=(f(1) and s(15)) or s(16);
    f(2):=f(2) and s(18);
    if s(20)='1' then
      ptr:=o.ix; if s(63)='1' then ptr:=o.iy; end if;
      cmp:=('0' & ptr)+('0' & (not data))+1;
      f(0):=cmp(16);
      -- Preserve the upstream comparator expression, including its unusual V behavior.
      f(1):=((not ptr(15)) and (not data(15)) and cmp(15)) or
             (ptr(15) and data(15) and (not cmp(15)));
      f(3):=cmp(15); f(4):='0'; if cmp(15 downto 0)=0 then f(4):='1'; end if;
    end if;
    if s(21)='1' then f:=std_logic_vector(ar.value(5 downto 0)); end if;
    if s(14)='1' then o.f(0):=f(0); end if;
    if s(17)='1' then o.f(1):=f(1); end if;
    if s(19)='1' then o.f(5 downto 2):=f(5 downto 2); end if;
    if s(28)='1' then o.a:=ar.value; end if;
    if s(29)='1' then o.b:=ar.value; end if;
    if s(30)='1' then o.c:=ar.value; end if;
    return o;
  end;
  function store_value(r: cpu_state_t; mem: byte_t; s: control_t) return byte_t is
    variable ar: alu_result_t;
  begin
    ar:=alu(selected_a(r,s),selected_b(r,mem,s),r.f(0),s);
    case s(64 to 66) is
      when "000" => return selected_a(r,s);
      when "100" => return ar.value;
      when "010" => return r.ix(15 downto 8);
      when "110" => return r.ix(7 downto 0);
      when "001" => return r.iy(15 downto 8);
      when "101" => return r.iy(7 downto 0);
      when "011" => return r.sp(15 downto 8);
      when others => return r.sp(7 downto 0);
    end case;
  end;
  function take_branch(s: control_t; f: flags_t) return boolean is
    variable c,v,n,z: std_logic;
    variable cond: std_logic_vector(0 to 19);
  begin
    c:=f(0); v:=f(1); n:=f(3); z:=f(4);
    cond := (c,v,n,z,not c,not v,not n,not z,'1',
      (not z) and not(v xor n), z or not(v xor n), (not z) and (v xor n),
      z or (v xor n), c and not z,c,(not c) and (not z),not(c xor z),'1','1','1');
    for i in 0 to 19 loop
      if (s(i+35) and cond(i))='1' then return true; end if;
    end loop;
    return false;
  end;
end package body;
