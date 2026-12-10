-- Insertion editor for a 1024x128 source RAM. Operations finish before the next key.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity source_editor is
  generic(INITIAL_LINES: positive := 16);
  port(clk,reset,key_valid: in std_logic; key: in unsigned(8 downto 0);
    busy,changed,error: out std_logic;
    cursor_row: out unsigned(9 downto 0);cursor_col: out unsigned(6 downto 0);
    rd_addr: out unsigned(16 downto 0);rd_data: in std_logic_vector(7 downto 0);
    wr_en: out std_logic;wr_addr: out unsigned(16 downto 0);wr_data: out std_logic_vector(7 downto 0);
    reset_lines:in integer range 1 to 1024 := INITIAL_LINES);
end;
architecture rtl of source_editor is
  type phase_t is (idle,check_wait,check_end,copy_wait,copy_read,copy_write,put_char,clear_tail,clear_rest);
  type operation_t is (insert_char,delete_char,new_line_shift,new_line_tail);
  signal phase: phase_t := idle;
  signal op: operation_t := insert_char;
  signal row: natural range 0 to 1023 := 0;
  signal col: natural range 0 to 127 := 0;
  signal used_lines: natural range 1 to 1024 := INITIAL_LINES;
  signal source_index,target_index,limit: natural range 0 to 131071 := 0;
  signal split_col: natural range 0 to 127 := 0;
  signal payload,character_value: std_logic_vector(7 downto 0) := x"20";
begin
  busy<='0' when phase=idle else '1';cursor_row<=to_unsigned(row,10);cursor_col<=to_unsigned(col,7);
  rd_addr<=to_unsigned(source_index,17);
  wr_en<='1' when phase=copy_write or phase=put_char or phase=clear_tail or phase=clear_rest else '0';
  wr_addr<=to_unsigned(row*128+col,17) when phase=put_char else to_unsigned(source_index,17) when phase=clear_tail else to_unsigned(target_index,17);
  wr_data<=character_value when phase=put_char else x"20" when phase=clear_tail or phase=clear_rest else payload;
  process(clk)
  begin
    if rising_edge(clk) then
      changed<='0';error<='0';
      if reset='1' then phase<=idle;row<=0;col<=0;used_lines<=reset_lines;
      else
        case phase is
          when idle =>
            if key_valid='1' then
              case to_integer(key) is
                when 256 => if col>0 then col<=col-1;end if; -- left
                when 257 => if col<127 then col<=col+1;end if;
                when 258 => if row>0 then row<=row-1;end if;
                when 259 => if row<1023 then row<=row+1;end if;
                when 260 => col<=0;
                when 261 => col<=127;
                when 262 => if row>=24 then row<=row-24;else row<=0;end if;
                when 263 => if row<=999 then row<=row+24;else row<=1023;end if;
                when 9 => if col<124 then col<=((col/4)+1)*4;end if;
                when 8 | 127 =>
                  if key=127 or col>0 then
                    op<=delete_char;phase<=copy_wait;
                    if key=8 then
                      col<=col-1;source_index<=row*128+col;target_index<=row*128+col-1;
                    else
                      if col=127 then target_index<=row*128+127;phase<=clear_rest;
                      else source_index<=row*128+col+1;target_index<=row*128+col;end if;
                    end if;
                    limit<=row*128+127;
                  end if;
                when 13 =>
                  if used_lines=1024 or row=1023 then error<='1';
                  else
                    split_col<=col;
                    if used_lines>row+1 then
                      op<=new_line_shift;source_index<=used_lines*128-1;target_index<=(used_lines+1)*128-1;
                      limit<=(row+1)*128;used_lines<=used_lines+1;
                    else
                      used_lines<=row+2;op<=new_line_tail;source_index<=row*128+col;target_index<=(row+1)*128;limit<=row*128+127;
                    end if;
                    phase<=copy_wait;
                  end if;
                when 32 to 126 | 209 | 241 =>
                  character_value<=std_logic_vector(key(7 downto 0));op<=insert_char;
                  source_index<=row*128+127;phase<=check_wait;
                  if used_lines<row+1 then used_lines<=row+1;end if;
                when others => null;
              end case;
            end if;
          when check_wait => phase<=check_end;
          when check_end =>
            if rd_data/=x"20" and rd_data/=x"00" then error<='1';phase<=idle;
            elsif col=127 then phase<=put_char;
            else source_index<=row*128+126;target_index<=row*128+127;limit<=row*128+col;phase<=copy_wait;end if;
          when copy_wait => phase<=copy_read;
          when copy_read => payload<=rd_data;phase<=copy_write;
          when copy_write =>
            changed<='1';
            case op is
              when insert_char =>
                if source_index=limit then phase<=put_char;
                else source_index<=source_index-1;target_index<=target_index-1;phase<=copy_wait;end if;
              when delete_char =>
                if source_index=limit then target_index<=limit;phase<=clear_rest;
                else source_index<=source_index+1;target_index<=target_index+1;phase<=copy_wait;end if;
              when new_line_shift =>
                if source_index=limit then
                  op<=new_line_tail;source_index<=row*128+split_col;target_index<=(row+1)*128;limit<=row*128+127;
                else source_index<=source_index-1;target_index<=target_index-1;end if;
                phase<=copy_wait;
              when new_line_tail => phase<=clear_tail;
            end case;
          when clear_tail =>
            if source_index=limit then
              if split_col=0 then row<=row+1;col<=0;phase<=idle;
              else target_index<=target_index+1;phase<=clear_rest;end if;
            else source_index<=source_index+1;target_index<=target_index+1;phase<=copy_wait;end if;
          when clear_rest =>
            changed<='1';
            if op=delete_char then phase<=idle;
            elsif target_index=(row+2)*128-1 then row<=row+1;col<=0;phase<=idle;
            else target_index<=target_index+1;end if;
          when put_char =>
            changed<='1';if col<127 then col<=col+1;end if;phase<=idle;
        end case;
      end if;
    end if;
  end process;
end;
