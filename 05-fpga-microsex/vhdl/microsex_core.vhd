-- Instruction-stepped Microsex core. External memory uses req/ready transactions.
-- Keep req and all payload signals stable until ready. One outstanding transaction.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.microsex_decode_pkg.all;
use work.microsex_pkg.all;

entity microsex_core is
  port(clk, reset: in std_logic;
       load_state, step: in std_logic;
       state_in: in cpu_state_t;
       state_out: out cpu_state_t;
       busy, done, halted, fault: out std_logic;
       mem_req, mem_write: out std_logic;
       mem_addr: out word_t; mem_wdata: out byte_t;
       mem_rdata: in byte_t; mem_ready: in std_logic;
       port_set: in std_logic := '0'; port_input: in byte_t := (others=>'0'); operand_cycle:out std_logic);
end;

architecture rtl of microsex_core is
  type phase_t is (idle, fetch, decode, imm_first, imm_second, ext_opcode,
    ext_offset, read_operand, read_ptr_high, read_ptr_low, pop_ptr_low,
    pop_ptr_high, pop_byte, push_byte, push_ptr_high, push_ptr_low,
    call_high, call_low, ret_low, ret_high, exec_op, write_result, retire);
  signal phase: phase_t := idle;
  signal r: cpu_state_t := CPU_ZERO;
  signal s: control_t := (others=>'0');
  signal opcode: natural range 0 to 255 := 0;
  signal data, addr, return_pc: word_t := (others=>'0');
  signal operand, pending_write: byte_t := (others=>'0');
  signal stop, failed: std_logic := '0';
begin
  operand_cycle<='1' when phase=read_operand or phase=write_result else '0';
  state_out<=r; halted<=stop; fault<=failed;
  busy<='0' when phase=idle else '1';
  process(all)
  begin
    mem_req<='1'; mem_write<='0'; mem_addr<=addr; mem_wdata<=pending_write;
    case phase is
      when fetch | imm_first | imm_second | ext_opcode | ext_offset => mem_addr<=r.pc;
      when read_operand | read_ptr_high | read_ptr_low => null;
      when pop_ptr_low | pop_ptr_high | pop_byte | ret_low | ret_high => mem_addr<=r.sp;
      when push_byte | push_ptr_high | push_ptr_low =>
        mem_addr<=r.sp; mem_write<='1'; mem_wdata<=store_value(r,operand,s);
      when call_high => mem_addr<=r.sp; mem_write<='1'; mem_wdata<=return_pc(15 downto 8);
      when call_low => mem_addr<=r.sp; mem_write<='1'; mem_wdata<=return_pc(7 downto 0);
      when write_result => mem_write<='1';
      when others => mem_req<='0';
    end case;
  end process;

  process(clk)
    variable v: cpu_state_t;
    variable d: word_t;
  begin
    if rising_edge(clk) then
      done<='0';
      if reset='1' then
        r<=CPU_ZERO; phase<=idle; stop<='0'; failed<='0';
        s<=(others=>'0'); data<=(others=>'0'); operand<=(others=>'0');
      else
        case phase is
          when idle =>
            if port_set='1' then r.port_a<=port_input;end if;
            if load_state='1' then
              r<=state_in; stop<='0'; failed<='0'; data<=(others=>'0'); operand<=(others=>'0');
            elsif step='1' and stop='0' and failed='0' then phase<=fetch; end if;
          when fetch =>
            if mem_ready='1' then
              opcode<=to_integer(mem_rdata); s<=DECODE_BASE(to_integer(mem_rdata));
              if DECODE_BASE_VALID(to_integer(mem_rdata))='0' then
                failed<='1'; phase<=retire;
              else phase<=decode; end if;
            end if;
          when decode =>
            if s(31)='1' and s(67)='1' then
              if s(22)='1' then
                r.sp<=r.sp-1;
                if s(62)='1' then phase<=push_ptr_high; else phase<=push_byte; end if;
              elsif s(56 to 58)="000" then phase<=pop_byte;
              else phase<=pop_ptr_low; end if;
            elsif s(31 to 34)="1111" then
              r.port_a<=r.a; phase<=exec_op;
            elsif s(31)='1' and s(53)='0' then phase<=exec_op;
            elsif s(34)='1' then r.pc<=r.pc+1; phase<=ext_opcode;
            elsif s(53)='1' then phase<=ret_low;
            else r.pc<=r.pc+1; phase<=imm_first; end if;
          when imm_first =>
            if mem_ready='1' then
              operand<=mem_rdata;
              if s(32)='1' and s(56 to 58)="000" then phase<=exec_op;
              else
                data(15 downto 8)<=mem_rdata; r.pc<=r.pc+1;
                if s(54)='1' then
                  data<=resize(mem_rdata,16); return_pc<=r.pc+1;
                  r.sp<=r.sp-1; phase<=call_high;
                else phase<=imm_second; end if;
              end if;
            end if;
          when imm_second =>
            if mem_ready='1' then
              d:=data(15 downto 8) & mem_rdata; data<=d; addr<=d;
              if s(32)='1' then phase<=exec_op;
              elsif s(52)='1' then
                return_pc<=r.pc+1; r.sp<=r.sp-1; phase<=call_high;
              elsif s(62)='1' then
                pending_write<=store_value(r,operand,s); phase<=write_result;
              elsif s(56 to 58)/="000" then phase<=read_ptr_high;
              else phase<=read_operand; end if;
            end if;
          when ext_opcode =>
            if mem_ready='1' then
              s<=DECODE_EXT(to_integer(mem_rdata)); r.pc<=r.pc+1;
              if DECODE_EXT_VALID(to_integer(mem_rdata))='0' then failed<='1'; phase<=retire;
              else phase<=ext_offset; end if;
            end if;
          when ext_offset =>
            if mem_ready='1' then
              if s(61)='0' then addr<=r.ix+resize(mem_rdata,16);
              else addr<=r.iy+resize(mem_rdata,16); end if;
              phase<=read_operand;
            end if;
          when read_operand =>
            if mem_ready='1' then operand<=mem_rdata; phase<=exec_op; end if;
          when read_ptr_high =>
            if mem_ready='1' then data(15 downto 8)<=mem_rdata; addr<=addr+1; phase<=read_ptr_low; end if;
          when read_ptr_low =>
            if mem_ready='1' then data(7 downto 0)<=mem_rdata; phase<=exec_op; end if;
          when pop_ptr_low | ret_low =>
            if mem_ready='1' then
              data(7 downto 0)<=mem_rdata; r.sp<=r.sp+1;
              if phase=ret_low then phase<=ret_high; else phase<=pop_ptr_high; end if;
            end if;
          when pop_ptr_high | ret_high =>
            if mem_ready='1' then
              data(15 downto 8)<=mem_rdata; r.sp<=r.sp+1; phase<=exec_op;
            end if;
          when pop_byte =>
            if mem_ready='1' then operand<=mem_rdata; r.sp<=r.sp+1; phase<=exec_op; end if;
          when push_byte =>
            if mem_ready='1' then phase<=exec_op; end if;
          when push_ptr_high =>
            if mem_ready='1' then
              r.sp<=r.sp-1; s<=DECODE_EXT(opcode); phase<=push_ptr_low;
            end if;
          when push_ptr_low =>
            if mem_ready='1' then phase<=exec_op; end if;
          when call_high =>
            if mem_ready='1' then r.sp<=r.sp-1; phase<=call_low; end if;
          when call_low => if mem_ready='1' then phase<=exec_op; end if;
          when exec_op =>
            v:=execute_datapath(r,operand,data,s);
            if take_branch(s,v.f) then v.pc:=data;
            elsif s(55)='0' then stop<='1';
            elsif r.pc=x"FFFF" then stop<='1';
            else v.pc:=r.pc+1; end if;
            r<=v;
            -- Stack stores already completed; other memory stores commit here.
            if s(22)='1' and s(67)='0' then
              pending_write<=store_value(v,operand,s);
              -- ALU store source must use the PRE-update accumulators/flags.
              if s(64 to 66)="000" or s(64 to 66)="100" then
                pending_write<=store_value(r,operand,s);
              end if;
              phase<=write_result;
            else phase<=retire; end if;
          when write_result =>
            if mem_ready='1' then
              if s(62)='1' and (s(64 to 66)="010" or s(64 to 66)="001" or s(64 to 66)="011") then
                addr<=addr+1; s<=DECODE_EXT(opcode); phase<=exec_op;
              else phase<=retire; end if;
            end if;
          when retire => done<='1'; phase<=idle;
        end case;
      end if;
    end if;
  end process;
end;
