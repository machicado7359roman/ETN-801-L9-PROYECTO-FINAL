-- Two-pass source assembler with bounded source and symbol RAM. Pure VHDL.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.text_pkg.all;
use work.assembler_table_pkg.all;
entity source_assembler is
  port(clk,reset,start: in std_logic;
    source_addr: out unsigned(16 downto 0); source_data: in std_logic_vector(7 downto 0);
    busy,done: out std_logic; error_code: out unsigned(3 downto 0); error_line: out unsigned(10 downto 0);
    entry_pc: out unsigned(15 downto 0);
    mem_req: out std_logic;mem_addr: out unsigned(15 downto 0);mem_data: out unsigned(7 downto 0);mem_ready: in std_logic;
    data_base: out unsigned(15 downto 0) := (others=>'0');
    list_we:out std_logic;list_row:out unsigned(9 downto 0);
    list_data:out std_logic_vector(43 downto 0));
end;
architecture rtl of source_assembler is
  type phase_t is (idle,fetch_wait,fetch_char,parse,parse_wait,prepare,args_scan,encode_instruction,eval_start,eval_wait,resolve,
    define_symbol,define_wait,emit,next_line,finished,failed);
  type action_t is (nothing,instruction,origin,constant_value,reserve,define_bytes,stack_reserve);
  type names_t is array(0 to 511) of std_logic_vector(8*NAME_WIDTH-1 downto 0);
  type values_t is array(0 to 511) of unsigned(31 downto 0);
  type bytes_t is array(0 to 127) of unsigned(7 downto 0);
  signal names: names_t;
  signal values: values_t;
  signal symbol_count: natural range 0 to 512 := 0;
  signal in_data_segment: boolean := false;
  signal data_seen: boolean := false;
  signal phase: phase_t := idle;
  signal action: action_t := nothing;
  signal line_no: natural range 0 to 1023 := 0;
  signal col: natural range 0 to 127 := 0;
  signal text: text_t := EMPTY_TEXT;
  signal parsed: parsed_t;
  signal parsed_result:parsed_t;
  signal parse_start,parse_done:std_logic:='0';
  signal left_text,right_text:text_t:=EMPTY_TEXT;
  signal arg_index,arg_pos:natural range 1 to 129:=1;
  signal arg_right:boolean:=false;
  signal second_pass,entry_set,have_dseg,have_cseg,stack_pending: boolean := false;
  signal pc: natural range 0 to 65536 := 0;
  signal stack_value: unsigned(15 downto 0) := (others=>'0');
  signal bytes: bytes_t := (others=>(others=>'0'));
  signal length: natural range 0 to 128 := 0;
  signal emit_index: natural range 0 to 127 := 0;
  signal enc: encoding_t;
  signal expression: text_t := EMPTY_TEXT;
  signal expression_value,definition_value: unsigned(31 downto 0) := (others=>'0');
  signal ev_start,ev_done,ev_error,ev_req,lookup_req,lookup_ready,lookup_found: std_logic := '0';
  signal ev_name,lookup_name: name_t := EMPTY_NAME;
  signal ev_value,lookup_value: unsigned(31 downto 0);
  signal lookup_index: natural range 0 to 512 := 0;
  signal lookup_delay: boolean := false;
  signal name_q: std_logic_vector(8*NAME_WIDTH-1 downto 0);
  signal value_q: unsigned(31 downto 0);
  signal err: unsigned(3 downto 0) := (others=>'0');
  signal symbol_def_req: std_logic;

  procedure classify(s: text_t; mnemonic: string(1 to 3); variable kind: out natural; variable expr: out text_t) is
    variable n: natural;
  begin
    expr:=EMPTY_TEXT;n:=trimmed(s);kind:=9;
    if n=0 then kind:=0;
    elsif n=1 then
      case s(1) is
        when 'A'=>kind:=1;when 'B'=>kind:=2;when 'C'=>kind:=3;
        when 'X'=>kind:=4;when 'Y'=>kind:=5;when 'P'=>kind:=6;when 'F'=>kind:=7;
        when others=>expr:=s;
      end case;
    else expr:=s;end if;
    if s(1)='#' then
      kind:=8;if mnemonic="SRV" then kind:=12;end if;
      expr:=EMPTY_TEXT;expr(1 to 127):=s(2 to 128);
    elsif s(1 to 2)="IX" or s(1 to 2)="IY" then
      if n=2 or s(3)='+' then
        kind:=10;if s(2)='Y' then kind:=11;end if;
        expr:=EMPTY_TEXT;expr(1):='0';
        if s(3)='+' then expr:=EMPTY_TEXT;expr(1 to 125):=s(4 to 128);end if;
      end if;
    end if;
  end;
begin
  list_we<='1' when second_pass and phase=define_symbol else '0';
  list_row<=to_unsigned(line_no,10);
  process(all)
    variable item:std_logic_vector(43 downto 0);
  begin
    item:=(others=>'0');
    item(39 downto 24):=std_logic_vector(to_unsigned(pc mod 65536,16));
    if action=constant_value or action=reserve or action=stack_reserve then
      item(43):='1';item(39 downto 24):=std_logic_vector(definition_value(15 downto 0));
    elsif action=origin or length>0 or parsed.label_name/=EMPTY_NAME then item(43):='1';end if;
    if action=instruction and length>0 then item(42):='1';end if;
    if length>0 then
      if length>=3 then item(41 downto 40):="11";else item(41 downto 40):=std_logic_vector(to_unsigned(length,2));end if;
      item(23 downto 16):=std_logic_vector(bytes(0));
      item(15 downto 8):=std_logic_vector(bytes(1));
      item(7 downto 0):=std_logic_vector(bytes(2));
    end if;
    list_data<=item;
  end process;
  busy<='0' when phase=idle else '1';error_code<=err;error_line<=to_unsigned(line_no+1,11);
  source_addr<=to_unsigned(line_no*128+col,17);
  mem_req<='1' when phase=emit and second_pass else '0';
  mem_addr<=to_unsigned((pc+emit_index) mod 65536,16);mem_data<=bytes(emit_index);
  symbol_def_req<='1' when phase=define_wait else '0';
  lookup_req<=ev_req or symbol_def_req;
  lookup_name<=parsed.label_name when symbol_def_req='1' else ev_name;
  evaluator: entity work.expression_eval port map(clk,reset,ev_start,expression,open,ev_done,ev_error,ev_value,
    ev_name,ev_req,lookup_ready,lookup_found,lookup_value);
  lexer:entity work.line_parser port map(clk,reset,parse_start,text,parse_done,parsed_result);

  -- One synchronous read port for both symbol resolution and duplicate detection.
  process(clk)
  begin
    if rising_edge(clk) then
      if lookup_index<512 then name_q<=names(lookup_index);value_q<=values(lookup_index);end if;
      if reset='1' or lookup_req='0' then
        lookup_index<=0;lookup_ready<='0';lookup_found<='0';lookup_delay<=false;
      elsif lookup_ready='0' then
        if lookup_index>=symbol_count then lookup_ready<='1';lookup_found<='0';
        elsif not lookup_delay then lookup_delay<=true;
        elsif name_q=packed(lookup_name) then lookup_value<=value_q;lookup_found<='1';lookup_ready<='1';
        else lookup_index<=lookup_index+1;lookup_delay<=false;end if;
      end if;
    end if;
  end process;

  process(clk)
    variable p: parsed_t;
    variable left_arg,right_arg,ex1,ex2,compact: text_t;
    variable lhs,rhs,k,comma,n,v: natural;
    variable e: encoding_t;
    variable key: std_logic_vector(31 downto 0);
    variable need_eval: boolean;
  begin
    if rising_edge(clk) then
      done<='0';ev_start<='0';parse_start<='0';
      if reset='1' then phase<=idle;err<=(others=>'0');entry_pc<=(others=>'0');
      else
        case phase is
          when idle =>
            if start='1' then
              line_no<=0;col<=0;pc<=0;symbol_count<=0;second_pass<=false;entry_set<=false;
              in_data_segment<=false;data_seen<=false;data_base<=(others=>'0');
              have_dseg<=false;have_cseg<=false;stack_pending<=false;err<=(others=>'0');phase<=fetch_wait;
            end if;
          when fetch_wait => phase<=fetch_char;
          when fetch_char =>
            if source_data=x"00" then text(col+1)<=' ';else text(col+1)<=character'val(to_integer(unsigned(source_data)));end if;
            if col=127 then phase<=parse;else col<=col+1;phase<=fetch_wait;end if;
          when parse => parse_start<='1';phase<=parse_wait;
          when parse_wait=>if parse_done='1' then parsed<=parsed_result;phase<=prepare;end if;
          when prepare =>
            p:=parsed;length<=0;emit_index<=0;action<=nothing;expression<=EMPTY_TEXT;expression_value<=(others=>'0');
            definition_value<=to_unsigned(pc,32);need_eval:=false;phase<=resolve;
            if not p.valid then err<=x"1";phase<=failed;
            elsif p.operation="      " then null;
            elsif p.operation=".DSEG " then have_dseg<=true;in_data_segment<=true;
            elsif p.operation=".CSEG " then
              have_cseg<=true;in_data_segment<=false;
              if stack_pending then
                bytes(0)<=x"C3";bytes(1)<=stack_value(15 downto 8);bytes(2)<=stack_value(7 downto 0);length<=3;
                if not entry_set then entry_pc<=to_unsigned(pc,16);entry_set<=true;end if;
              end if;
            elsif p.operation=".FIN  " then
              if not have_dseg or not have_cseg then err<=x"2";phase<=failed;
              elsif not second_pass then
                second_pass<=true;in_data_segment<=false;pc<=0;line_no<=0;col<=0;have_dseg<=false;have_cseg<=false;
                entry_set<=false;stack_pending<=false;phase<=fetch_wait;
              else phase<=finished;end if;
            elsif p.operation=".ORG  " then action<=origin;expression<=p.args;need_eval:=true;
            elsif p.operation=".EQU  " then action<=constant_value;expression<=p.args;need_eval:=true;
            elsif p.operation=".RB   " then action<=reserve;expression<=p.args;need_eval:=true;
            elsif p.operation=".SSEG " then action<=stack_reserve;expression<=p.args;need_eval:=true;
            elsif p.operation=".DB   " then
              n:=trimmed(p.args);
              if n>=2 and (p.args(1)='"' or p.args(1)=character'val(39)) and p.args(n)=p.args(1) then
                length<=n-2;
                for i in 0 to 125 loop if i<n-2 then bytes(i)<=to_unsigned(character'pos(p.args(i+2)),8);end if;end loop;
              else action<=define_bytes;expression<=p.args;need_eval:=true;end if;
            elsif p.operation(1)='.' then err<=x"3";phase<=failed;
            else
              left_text<=EMPTY_TEXT;right_text<=EMPTY_TEXT;arg_index<=1;arg_pos<=1;arg_right<=false;phase<=args_scan;
            end if;
            if need_eval then phase<=eval_start;end if;
          when args_scan=>
            if arg_index=129 then phase<=encode_instruction;
            else
              if parsed.args(arg_index)=',' then
                if arg_right then err<=x"1";phase<=failed;else arg_right<=true;arg_pos<=1;end if;
              elsif parsed.args(arg_index)/=' ' then
                if arg_right then right_text(arg_pos)<=upper(parsed.args(arg_index));
                else left_text(arg_pos)<=upper(parsed.args(arg_index));end if;
                arg_pos<=arg_pos+1;
              end if;
              arg_index<=arg_index+1;
            end if;
          when encode_instruction=>
              phase<=resolve;
              classify(left_text,parsed.operation(1 to 3),lhs,ex1);classify(right_text,parsed.operation(1 to 3),rhs,ex2);
              key:=packed(parsed.operation(1 to 3)) & std_logic_vector(to_unsigned(lhs,4)) & std_logic_vector(to_unsigned(rhs,4));
              e:=encoding(key);enc<=e;action<=instruction;
              if not e.valid or parsed.operation(4 to 6)/="   " then err<=x"4";phase<=failed;
              else
                bytes(0)<=to_unsigned(e.first,8);bytes(1)<=to_unsigned(e.second,8);length<=e.length;
                if not entry_set then entry_pc<=to_unsigned(pc,16);entry_set<=true;end if;
                if second_pass and e.length>1 then
                  expression<=ex1;if trimmed(ex2)>0 then expression<=ex2;end if;phase<=eval_start;
                end if;
              end if;
          when eval_start => ev_start<='1';phase<=eval_wait;
          when eval_wait =>
            if ev_done='1' then
              if ev_error='1' then err<=x"5";phase<=failed;
              else expression_value<=ev_value;phase<=resolve;end if;
            end if;
          when resolve =>
            phase<=define_symbol;
            -- Display metadata only; never changes encoding or memory placement.
            if not second_pass and not data_seen and in_data_segment
              and (action=reserve or action=define_bytes or parsed.operation=".DB   ") and pc<65536 then
              data_base<=to_unsigned(pc,16);data_seen<=true;
            end if;
            case action is
              when origin =>
                if expression_value>65535 then err<=x"6";phase<=failed;
                else pc<=to_integer(expression_value(15 downto 0));end if;
              when constant_value =>
                definition_value<=expression_value;
                if parsed.label_name=EMPTY_NAME then err<=x"1";phase<=failed;end if;
              when reserve | stack_reserve =>
                if expression_value>65536 or resize(expression_value,33)+pc>65536 then err<=x"6";phase<=failed;
                else
                  pc<=pc+to_integer(expression_value(16 downto 0));
                  if action=stack_reserve then
                    if pc+to_integer(expression_value(16 downto 0))<2 then err<=x"6";phase<=failed;
                    else stack_value<=to_unsigned(pc+to_integer(expression_value(16 downto 0))-2,16);stack_pending<=true;end if;
                  end if;
                end if;
              when define_bytes =>
                -- Upstream splits hex(value) from the left, even with an odd
                -- digit count: .DB 0x123 is 12 03, not 01 23.
                v:=1;
                for j in 1 to 7 loop if shift_right(expression_value,j*4)/=0 then v:=j+1;end if;end loop;
                n:=(v+1)/2;
                length<=n;
                for i in 0 to 3 loop
                  if i<n then
                    if 2*i+1=v then bytes(i)<=resize(expression_value(3 downto 0),8);
                    else bytes(i)<=resize(shift_right(expression_value,4*(v-2-2*i)),8);end if;
                  end if;
                end loop;
              when instruction =>
                if second_pass and enc.length>1 then
                  if enc.prefix then bytes(2)<=expression_value(7 downto 0);
                  elsif enc.length=3 then bytes(1)<=expression_value(15 downto 8);bytes(2)<=expression_value(7 downto 0);
                  elsif parsed.operation(1 to 3)="SRV" then
                    if expression_value>31 then err<=x"6";phase<=failed;end if;
                    bytes(1)<=shift_left(expression_value(7 downto 0),3);
                  else bytes(1)<=expression_value(7 downto 0);end if;
                end if;
              when others => null;
            end case;
          when define_symbol =>
            if not second_pass and parsed.label_name/=EMPTY_NAME then phase<=define_wait;
            elsif pc+length>65536 then err<=x"6";phase<=failed;
            elsif length>0 then phase<=emit;else phase<=next_line;end if;
          when define_wait =>
            if lookup_ready='1' then
              if lookup_found='1' then err<=x"7";phase<=failed;
              elsif symbol_count=512 then err<=x"8";phase<=failed;
              else
                names(symbol_count)<=packed(parsed.label_name);values(symbol_count)<=definition_value;symbol_count<=symbol_count+1;
                if pc+length>65536 then err<=x"6";phase<=failed;
                elsif length>0 then phase<=emit;else phase<=next_line;end if;
              end if;
            end if;
          when emit =>
            if not second_pass or mem_ready='1' then
              if emit_index+1=length then pc<=pc+length;phase<=next_line;
              else emit_index<=emit_index+1;end if;
            end if;
          when next_line =>
            if line_no=1023 then err<=x"9";phase<=failed;
            else line_no<=line_no+1;col<=0;phase<=fetch_wait;end if;
          when finished => done<='1';phase<=idle;
          when failed => done<='1';phase<=idle;
        end case;
      end if;
    end if;
  end process;
end;
