library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.microsex_pkg.all;
use work.text_pkg.all;
use work.ui_assets_pkg.all;
use work.scope_pkg.all;
entity microastra_console is
  generic (ADC_WAIT_CYCLES:positive:=250000; BUS_WAIT_CYCLES:positive:=250000; PANEL_SAMPLE_CYCLES:positive:=1000000);
  port(clk,reset: in std_logic;key_valid: in std_logic;key: in unsigned(8 downto 0);
    screen_we: out std_logic;screen_addr: out unsigned(12 downto 0);screen_data: out std_logic_vector(15 downto 0);
    layout: out unsigned(1 downto 0);debug_state: out cpu_state_t;compiled:out std_logic;
    debug_error:out unsigned(3 downto 0);
    upload_addr:out unsigned(16 downto 0);upload_data:in std_logic_vector(7 downto 0);
    upload_request:in std_logic;upload_last:in unsigned(9 downto 0);upload_accepted:out std_logic;
    pins_in:in byte_t:=(others=>'0'); pins_out:out byte_t; ext_address:out word_t;
    drive,rd,wr,peripheral,adc_clock,start_ale:out std_logic; pwm:out std_logic;
    scope_open, scope_reference_valid:out std_logic;
    scope_calibration,scope_reading_valid:out std_logic;
    scope_reading:out scope_byte;
    scope_reference:out scope_byte;
    scope_scale:out scope_zoom;
    scope_count:out natural range 0 to SCOPE_SAMPLES;
    scope_hall:out scope_history; scope_duty:out pwm_duty);
end;
architecture rtl of microastra_console is
  type listing_ram_t is array(0 to 1023) of std_logic_vector(43 downto 0);
  signal listing_ram:listing_ram_t;
  signal list_we:std_logic;signal list_row:unsigned(9 downto 0);
  signal list_data,list_q:std_logic_vector(43 downto 0);
  signal list_address:natural range 0 to 1023:=0;
  signal listing:boolean:=false;
  -- Map only executable rows while scanning for PI. The display port remains
  -- available for the current listing cell during the search.
  type code_map_t is array(0 to 1023) of unsigned(16 downto 0);
  signal code_map:code_map_t;
  signal map_q:unsigned(16 downto 0);
  signal search_row,returned_row:unsigned(9 downto 0):=(others=>'0');
  signal tracked_pc:word_t:=(others=>'0');
  signal seeking,was_listing:boolean:=false;
  signal list_top:natural range 0 to 988:=0;
  signal list_left:natural range 0 to 79:=0;
  signal source_ram: source_ram_t := STARTUP_SOURCE;
  type ram_t is array(0 to 65535) of byte_t;
  signal ram: ram_t := (others=>(others=>'0'));
  signal ram_addr: word_t;
  signal ram_write: std_logic;
  signal ram_data: byte_t;
  signal source_addr,asm_sa,edit_ra,edit_wa,render_sa: unsigned(16 downto 0);
  signal source_data,edit_wd: std_logic_vector(7 downto 0);
  signal edit_we,edit_busy,edit_changed,edit_error,edit_key,edit_reset: std_logic := '0';
  signal cursor_row: unsigned(9 downto 0);signal cursor_col: unsigned(6 downto 0);
  signal horizontal: natural range 0 to 65 := 0;
  signal viewport: natural range 0 to 988 := 0;
  signal comment_mode: boolean := false;
  signal data_base: word_t;
  signal asm_start,asm_busy,asm_done,asm_req: std_logic := '0';
  signal asm_error: unsigned(3 downto 0);signal asm_line: unsigned(10 downto 0);
  signal asm_ma,entry: word_t;signal asm_md: byte_t;
  signal cpu_step,cpu_load,cpu_busy,cpu_done,cpu_halted,cpu_fault,cpu_req,cpu_wr,cpu_ack: std_logic := '0';
  signal bus_rd:std_logic;
  signal bus_wr:std_logic;
  signal bus_peripheral:std_logic;
  signal bus_ext_address:word_t;
  signal operand_cycle,io_request,io_ready,ram_ack:std_logic;
  signal io_data,ram_q:byte_t;
  signal hall_ref:byte_t := x"00";
  signal ref_valid:std_logic := '0';
  signal samples:unsigned(47 downto 0);
  signal seen:unsigned(5 downto 0);
  signal progress:natural range 0 to 21;
  signal cpu_addr: word_t;signal cpu_wdata,cpu_rdata: byte_t;
  signal si,so,snapshot: cpu_state_t := CPU_ZERO;
  signal pwm_phase:integer range 0 to 49999:=0;
  signal requested_ticks, active_ticks:integer range 0 to 50000:=0;
  signal refresh_timeout:integer range 0 to 5000000:=0;
  signal valid_program,running: std_logic := '0';
  constant PANEL_POINTS:positive:=SCOPE_SAMPLES;
  signal panel_open:boolean:=false;
  signal panel_tick:natural range 0 to PANEL_SAMPLE_CYCLES-1:=0;
  signal panel_count:natural range 0 to PANEL_POINTS:=0;
  signal hall_history:scope_history := (others => (others=>'0'));
  signal plot_zoom:scope_zoom:=2;
  -- Read-only bench input F008. The Microsex program controls the PWM
  -- by transferring this value to the existing F007 output register.
  constant MANUAL_MAX:natural:=1000;
  constant LEGACY_MAX:natural:=120;
  signal manual_limit:natural range LEGACY_MAX to MANUAL_MAX;
  signal manual_full, full_write:std_logic:='0';
  signal manual_level:natural range 0 to MANUAL_MAX:=0;
  signal manual_active, manual_read:std_logic:='0';
  signal calibration_open:boolean:=false;
  type capture_values is array(0 to 3) of scope_byte;
  signal captured_hall:capture_values:=(others=>(others=>'0'));
  type pwm_captures is array(0 to 3) of pwm_duty;
  signal captured_pwm:pwm_captures:=(others=>(others=>'0'));
  signal captured_valid:std_logic_vector(0 to 3):=(others=>'0');
  signal position_difference, coil_difference:natural range 0 to 255;
  signal positions_valid,coil_pair_valid:boolean;
  signal requested_duty,period_duty:pwm_duty:=(others=>'0');
  signal actual_duty:pwm_duty;
  signal port_set: std_logic := '0';signal port_value: byte_t := (others=>'0');
  signal fifo_key: unsigned(8 downto 0);signal fifo_pop,fifo_empty,fifo_overflow: std_logic;
  signal selected_layout: unsigned(1 downto 0) := "00";
  type control_t is (normal,clear_memory,start_assembly,wait_assembly,reload_source,import_source,wait_release);
  signal reset_lines:integer range 1 to 1024:=STARTUP_LINES;
  signal control: control_t := normal;
  signal clear_index: natural range 0 to 131071 := 0;
  signal reload_demo: boolean := true;
  signal focus: natural range 0 to 2 := 0;
  signal help_visible: boolean := false;
  signal cursor_mem,render_ma: word_t := x"2000";
  signal mem_q: byte_t;
  signal edit_mem_we: std_logic := '0';signal edit_mem_value: byte_t := (others=>'0');
  signal high_nibble: unsigned(3 downto 0) := (others=>'0');
  signal nibble_pending: boolean := false;
  signal editor_problem: std_logic := '0';
  signal render_phase: natural range 0 to 2 := 0;
  signal cell: natural range 0 to 6143 := 0;
  signal render_row: natural range 0 to 47:=0;
  signal render_col: natural range 0 to 127:=0;
  signal rendered_char: character := ' ';
  signal rendered_color: std_logic_vector(7 downto 0) := x"07";
  function at(s:string;index:natural) return character is
  begin if index<s'length then return s(s'low+index);else return ' ';end if;end;
  function hex_at(v:word_t;index:natural;digits:positive:=4) return character is
  begin if index<digits then return hexchar(resize(shift_right(v,4*(digits-1-index)),4));else return ' ';end if;end;
  subtype decimal_word_t is unsigned(15 downto 0);
  type decimal_rom_t is array (0 to 1024) of decimal_word_t;
  function make_decimal_rom return decimal_rom_t is
    variable rom:decimal_rom_t := (others=>x"FFFF");
    variable remaining:natural;
  begin
    for value in rom'range loop
      remaining:=value;
      for place in 0 to 3 loop
        if place=0 or remaining/=0 then
          rom(value)(place*4+3 downto place*4):=to_unsigned(remaining mod 10,4);
        end if;
        remaining:=remaining/10;
      end loop;
    end loop;
    return rom;
  end;
  constant decimal_rom:decimal_rom_t:=make_decimal_rom;
  signal decimal_address:natural range 0 to 1024;
  signal decimal_digits:decimal_word_t;
  function decimal_at(digits:decimal_word_t;index:natural) return character is
    variable d:unsigned(3 downto 0);
  begin
    case index is
      when 0=>d:=digits(15 downto 12);
      when 1=>d:=digits(11 downto 8);
      when 2=>d:=digits(7 downto 4);
      when others=>d:=digits(3 downto 0);
    end case;
    if d=x"F" then return ' ';end if;
    return hexchar(d);
  end;

begin
  -- Rows and columns remain stable for three clocks per displayed character.
  -- Fetch all four digits synchronously before the final screen write.
  process(clk)
  begin
    if rising_edge(clk) then decimal_digits<=decimal_rom(decimal_address);end if;
  end process;
  compiled<=valid_program;debug_state<=snapshot;debug_error<=asm_error;layout<=selected_layout;
  -- F006 accepts percent. F007 accepts tenths of a percent.
  -- F009 applies the full-range keyboard setting. F006/F007 retain their existing cap.
  pwm <= '1' when running='1' and refresh_timeout>0 and pwm_phase<active_ticks else '0';
  scope_open<='1' when panel_open else '0';
  scope_reference_valid<=ref_valid;
  scope_calibration<='1' when calibration_open and panel_open else '0';
  scope_reading<=samples(39 downto 32);
  scope_reading_valid<=seen(4);
  position_difference<=abs(to_integer(captured_hall(1))-to_integer(captured_hall(0)));
  coil_difference<=abs(to_integer(captured_hall(3))-to_integer(captured_hall(2)));
  positions_valid<=captured_valid(0)='1' and captured_valid(1)='1';
  coil_pair_valid<=captured_valid(2)='1' and captured_valid(3)='1' and captured_pwm(2)/=captured_pwm(3);
  scope_reference<=hall_ref;
  scope_scale<=plot_zoom when ref_valid='1' else 0;
  scope_count<=panel_count;
  scope_hall<=hall_history;
  scope_duty<=actual_duty;
  actual_duty<=period_duty when running='1' and refresh_timeout>0 else (others=>'0');
  process(clk)
  begin
    if rising_edge(clk) then
      if reset='1' or running='0' or control/=normal or cpu_fault='1' or cpu_halted='1' then
        pwm_phase<=0; requested_ticks<=0; active_ticks<=0; refresh_timeout<=0;
        requested_duty<=(others=>'0');period_duty<=(others=>'0');
      else
        if pwm_phase=49999 then
          pwm_phase<=0; active_ticks<=requested_ticks;period_duty<=requested_duty;
        else
          pwm_phase<=pwm_phase+1;
        end if;
        if operand_cycle='1' and cpu_req='1' and cpu_wr='1' and cpu_ack='0'
          and (cpu_addr=x"F006" or cpu_addr=x"F007" or full_write='1') then
          if full_write='1' then
            requested_ticks<=manual_level*50;
            requested_duty<=to_unsigned(manual_level,pwm_duty'length);
          elsif cpu_addr=x"F006" then
            if cpu_wdata>25 then
              requested_ticks<=12500;requested_duty<=to_unsigned(250,pwm_duty'length);
            else
              requested_ticks<=to_integer(cpu_wdata)*500;
              requested_duty<=to_unsigned(to_integer(cpu_wdata)*10,pwm_duty'length);
            end if;
          elsif cpu_wdata>250 then
            requested_ticks<=12500;requested_duty<=to_unsigned(250,pwm_duty'length);
          else
            requested_ticks<=to_integer(cpu_wdata)*50;requested_duty<=resize(cpu_wdata,pwm_duty'length);
          end if;
          refresh_timeout<=5000000;
        elsif refresh_timeout>0 then
          refresh_timeout<=refresh_timeout-1;
        else
          requested_ticks<=0; active_ticks<=0;requested_duty<=(others=>'0');period_duty<=(others=>'0');
        end if;
      end if;
    end if;
  end process;
  -- VGA history is decimated at 50 Hz from the latest completed CPU read.
  -- Preserve the raw byte so the same history can be rescaled around F11.
  process(clk)
  begin
    if rising_edge(clk) then
      if reset='1' or control=clear_memory then
        panel_tick<=0;panel_count<=0;
      elsif running='0' or seen(4)='0' then
        panel_tick<=0;
      elsif panel_tick=PANEL_SAMPLE_CYCLES-1 then
        panel_tick<=0;
        hall_history(0 to PANEL_POINTS-2)<=hall_history(1 to PANEL_POINTS-1);
        hall_history(PANEL_POINTS-1)<=samples(39 downto 32);
        if panel_count<PANEL_POINTS then panel_count<=panel_count+1;end if;
      else
        panel_tick<=panel_tick+1;
      end if;
    end if;
  end process;

  fifo:entity work.key_fifo port map(clk,reset,key_valid,fifo_pop,key,fifo_key,fifo_empty,fifo_overflow);
  editor:entity work.source_editor generic map(INITIAL_LINES=>STARTUP_LINES)
    port map(clk,edit_reset,edit_key,fifo_key,edit_busy,edit_changed,edit_error,cursor_row,cursor_col,edit_ra,source_data,edit_we,edit_wa,edit_wd,reset_lines);
  assembler:entity work.source_assembler port map(clk,reset,asm_start,asm_sa,source_data,asm_busy,asm_done,asm_error,asm_line,entry,asm_req,asm_ma,asm_md,'1',data_base,list_we,list_row,list_data);
  core:entity work.microsex_core port map(clk,reset,cpu_load,cpu_step,si,so,cpu_busy,cpu_done,cpu_halted,cpu_fault,cpu_req,cpu_wr,cpu_addr,cpu_wdata,cpu_rdata,cpu_ack,port_set,port_value,operand_cycle);
  rd<=bus_rd;
  wr<=bus_wr;
  peripheral<=bus_peripheral;
  ext_address<=bus_ext_address;
  io_request<='1' when control=normal and operand_cycle='1' and cpu_req='1' and
    cpu_addr>=x"F000" and cpu_addr<=x"F005" else '0';
  bus_interface:entity work.peripheral_bus generic map(SETTLE_CYCLES=>BUS_WAIT_CYCLES, ADC_CYCLES=>ADC_WAIT_CYCLES)
    port map(clk,reset,io_request,cpu_wr,cpu_addr(2 downto 0),cpu_wdata,io_ready,io_data,
             bus_ext_address,pins_in,pins_out,drive,bus_rd,bus_wr,bus_peripheral,adc_clock,start_ale,samples,seen,progress);
  cpu_ack<=io_ready or ram_ack;
  manual_limit <= MANUAL_MAX when manual_full='1' else LEGACY_MAX;
  full_write <= '1' when control=normal and operand_cycle='1' and cpu_req='1' and
    cpu_wr='1' and cpu_addr=x"F009" else '0';
  manual_read<='1'  when control=normal and operand_cycle='1' and cpu_req='1' and
    cpu_wr='0' and cpu_addr=x"F008" else '0';
  cpu_rdata<=io_data when io_ready='1' else
             to_unsigned(manual_level mod 256,8) when manual_read='1' else ram_q;
  si.a<=(others=>'0');si.b<=(others=>'0');si.c<=(others=>'0');si.f<=(others=>'0');
  si.ix<=(others=>'0');si.iy<=(others=>'0');si.sp<=(others=>'0');si.pc<=entry;si.port_a<=port_value;
  source_addr<=asm_sa when asm_busy='1' else edit_ra when edit_busy='1' else render_sa;
  upload_addr<=to_unsigned(clear_index,17)+1 when control=import_source else (others=>'0');
  upload_accepted<='1' when control=import_source and clear_index=131071 else '0';
  -- One synchronous read/write port shared by CPU, loader and debugger,
  -- plus a synchronous read-only port for the display. Mux addresses BEFORE
  -- the RAM so Quartus can infer embedded memory instead of 524288 registers.
  process(all)
  begin
    ram_addr<=cpu_addr;ram_write<='0';ram_data<=cpu_wdata;
    if reset='0' then
      if control=clear_memory then ram_addr<=to_unsigned(clear_index,16);ram_data<=(others=>'0');ram_write<='1';
      elsif asm_req='1' then ram_addr<=asm_ma;ram_data<=asm_md;ram_write<='1';
      elsif edit_mem_we='1' then ram_addr<=cursor_mem;ram_data<=edit_mem_value;ram_write<='1';
      elsif cpu_req='1' and cpu_ack='0' and io_request='0' then ram_write<=cpu_wr;end if;
    end if;
  end process;
  process(clk)
  begin
    if rising_edge(clk) then
      list_q<=listing_ram(list_address);
      map_q<=code_map(to_integer(search_row));returned_row<=search_row;
      if control=clear_memory and clear_index<1024 then code_map(clear_index)<=(others=>'0');
      elsif list_we='1' then code_map(to_integer(list_row))<=unsigned'(list_data(42) & unsigned(list_data(39 downto 24)));end if;
      if control=clear_memory and clear_index<1024 then listing_ram(clear_index)<=(others=>'0');
      elsif list_we='1' then listing_ram(to_integer(list_row))<=list_data;end if;
      source_data<=source_ram(to_integer(source_addr));
      if control=import_source then source_ram(clear_index)<=upload_data;
      elsif control=reload_source then
        if reload_demo then source_ram(clear_index mod 131072)<=STARTUP_SOURCE(clear_index mod 131072);
        else source_ram(clear_index mod 131072)<=x"20";end if;
      elsif edit_we='1' then source_ram(to_integer(edit_wa))<=edit_wd;end if;
      mem_q<=ram(to_integer(render_ma));
      ram_q<=ram(to_integer(ram_addr));
      if ram_write='1' then ram(to_integer(ram_addr))<=ram_data;end if;
      ram_ack<='0';
      if reset='0' and control=normal and asm_req='0' and edit_mem_we='0' and cpu_req='1' and cpu_ack='0' and io_request='0' then
        ram_ack<='1';
      end if;
    end if;
  end process;
  process(clk)
    variable d: integer;
  begin
    if rising_edge(clk) then
      fifo_pop<='0';edit_key<='0';cpu_step<='0';cpu_load<='0';asm_start<='0';port_set<='0';edit_mem_we<='0';edit_reset<=reset;
      if reset='1' then
        list_top<=0;list_left<=0;seeking<=false;was_listing<=false;listing<=false;control<=normal;valid_program<='0';running<='0';focus<=0;viewport<=0;horizontal<=0;cursor_mem<=x"2000";
        panel_open<=false;calibration_open<=false;captured_valid<=(others=>'0');plot_zoom<=2;hall_ref<=x"00";ref_valid<='0';
        manual_level<=0;manual_active<='0';manual_full<='0';
        selected_layout<="00";snapshot<=CPU_ZERO;editor_problem<='0';nibble_pending<=false;help_visible<=false;reset_lines<=STARTUP_LINES;
      else
        if cpu_done='1' or cpu_load='1' or port_set='1' then snapshot<=so;end if;
        -- Capture again after the state-load edge.
        if cpu_busy='0' then snapshot<=so;end if;
        if cpu_halted='1' or cpu_fault='1' then running<='0';end if;
        was_listing<=listing and valid_program='1';
        if listing and valid_program='1' then
          if not was_listing or snapshot.pc/=tracked_pc then
            tracked_pc<=snapshot.pc;search_row<=(others=>'0');seeking<=true;
          elsif seeking then
            search_row<=search_row+1;
            if map_q(16)='1' and map_q(15 downto 0)=tracked_pc then
              if to_integer(returned_row)<list_top then list_top<=to_integer(returned_row);
              elsif to_integer(returned_row)>=list_top+36 then list_top<=to_integer(returned_row)-35;end if;
              seeking<=false;
            end if;
          end if;
        end if;
        if running='0' or control/=normal or cpu_fault='1' or cpu_halted='1' or upload_request='1' then
          manual_level<=0;
          manual_active<='0';manual_full<='0';
        elsif full_write='1' then manual_active<='1';manual_full<='1';
        elsif manual_read='1' then manual_active<='1';end if;
        if edit_changed='1' then valid_program<='0';end if;
        if edit_error='1' then editor_problem<='1';end if;
        if to_integer(cursor_row)<viewport then viewport<=to_integer(cursor_row);
        elsif to_integer(cursor_row)>=viewport+36 then viewport<=to_integer(cursor_row)-35;end if;
        if to_integer(cursor_col)<horizontal then horizontal<=to_integer(cursor_col);

        elsif to_integer(cursor_col)>=horizontal+63 then horizontal<=to_integer(cursor_col)-62;end if;
        case control is
          when clear_memory =>
            if clear_index=65535 then control<=start_assembly;else clear_index<=clear_index+1;end if;
          when start_assembly => asm_start<='1';control<=wait_assembly;
          when wait_assembly =>
            if asm_done='1' then
              if asm_error=0 then listing<=true;list_top<=0;list_left<=0;valid_program<='1';cpu_load<='1';cursor_mem<=data_base;end if;
              control<=normal;
            end if;
          when reload_source =>
            if clear_index=131071 then control<=normal;edit_reset<='1';viewport<=0;
            else clear_index<=clear_index+1;end if;
          when import_source =>
            if clear_index=131071 then
              edit_reset<='1';viewport<=0;horizontal<=0;control<=wait_release;
            else clear_index<=clear_index+1;end if;
          when wait_release =>
            if upload_request='0' then control<=normal;end if;
          when normal =>
            if upload_request='1' then
              listing<=false;
              running<='0';
              if edit_busy='0' and edit_key='0' and cpu_busy='0' and cpu_step='0' then
                clear_index<=0;reset_lines<=to_integer(upload_last)+1;
                valid_program<='0';editor_problem<='0';focus<=0;help_visible<=false;
                nibble_pending<=false;control<=import_source;
              end if;
            else
            if running='1' and cpu_busy='0' and cpu_step='0' and cpu_halted='0' and cpu_fault='0' then cpu_step<='1';end if;
            if cpu_busy='1' and fifo_empty='0' and fifo_pop='0' and (fifo_key=277 or fifo_key=27) then
              running<='0'; fifo_pop<='1'; -- finish the current instruction before stopping
            elsif fifo_empty='0' and fifo_pop='0' and edit_busy='0' and edit_key='0' and cpu_busy='0' and cpu_step='0' then
              fifo_pop<='1';
              case to_integer(fifo_key) is
                when 272 => help_visible<=not help_visible;
                when 273 => focus<=(focus+1) mod 3;nibble_pending<=false;
                when 274 =>
                  running<='0';cpu_step<='0';valid_program<='0';clear_index<=0;control<=clear_memory;editor_problem<='0';
                when 275 => if valid_program='1' and running='0' then cpu_step<='1';end if;
                when 276 => if valid_program='1' then running<='1';end if;
                when 277 | 27 => running<='0';cpu_step<='0';
                when 279 => listing<=not listing;focus<=0;list_top<=viewport;list_left<=0;
                when 278 => running<='0';cpu_step<='0';cpu_load<='1';
                when 280 | 281 =>
                  listing<=false;
                  running<='0';cpu_step<='0';valid_program<='0';control<=reload_source;clear_index<=0;reload_demo<=fifo_key=280;
                  if fifo_key=280 then reset_lines<=STARTUP_LINES;else reset_lines<=1;end if;
                when 282 =>
                  if seen(4)='1' then
                    hall_ref<=samples(39 downto 32);ref_valid<='1';
                    if plot_zoom=0 then plot_zoom<=2;end if;
                  end if;
                when 284 =>
                  panel_open<=not panel_open;
                  calibration_open<=false;
                when 283 =>
                  if selected_layout=2 then selected_layout<="00";else selected_layout<=selected_layout+1;end if;
                when others =>
                  if panel_open then
                    case to_integer(fifo_key) is
                      when 258 => if ref_valid='1' and hall_ref<255 then hall_ref<=hall_ref+1;end if;
                      when 259 => if ref_valid='1' and hall_ref>0 then hall_ref<=hall_ref-1;end if;
                      when 260 => calibration_open<=not calibration_open;
                      when 49 to 52 =>
                        if calibration_open and running='1' and seen(4)='1' then
                          captured_hall(to_integer(fifo_key)-49)<=samples(39 downto 32);
                          captured_pwm(to_integer(fifo_key)-49)<=actual_duty;
                          captured_valid(to_integer(fifo_key)-49)<='1';
                        end if;
                      when 67 | 99 =>
                        if calibration_open then captured_valid<=(others=>'0');end if;
                      when 256 =>
                        if running='1' and manual_active='1' and manual_level>0 then
                          manual_level<=manual_level-1;
                        end if;
                      when 257 =>
                        if running='1' and manual_active='1' and manual_level<manual_limit then
                          manual_level<=manual_level+1;
                        end if;
                      when 262 =>
                        if running='1' and manual_active='1' then
                            if manual_level>=manual_limit-10 then manual_level<=manual_limit;
                            else manual_level<=manual_level+10;end if;
                        elsif not calibration_open and ref_valid='1' and plot_zoom<4 then plot_zoom<=plot_zoom+1;end if;
                      when 263 =>
                        if running='1' and manual_active='1' then
                            if manual_level<=10 then manual_level<=0;
                            else manual_level<=manual_level-10;end if;
                        elsif not calibration_open and plot_zoom>0 then plot_zoom<=plot_zoom-1;end if;
                      when others => null;
                    end case;
                  elsif running='0' then
                    if focus=0 then
                      if listing then
                        case to_integer(fifo_key) is
                          when 256=>if list_left>0 then list_left<=list_left-1;end if;
                          when 257=>if list_left<79 then list_left<=list_left+1;end if;
                          when 258=>if list_top>0 then list_top<=list_top-1;end if;
                          when 259=>if list_top<988 then list_top<=list_top+1;end if;
                          when 260=>list_left<=0;
                          when 261=>list_left<=79;
                          when 262=>if list_top>=36 then list_top<=list_top-36;else list_top<=0;end if;
                          when 263=>if list_top<=952 then list_top<=list_top+36;else list_top<=988;end if;
                          when others=>null;
                        end case;
                      else edit_key<='1';editor_problem<='0';end if;
                    elsif focus=1 then
                      case to_integer(fifo_key) is
                        when 256 => cursor_mem<=cursor_mem-1;nibble_pending<=false;
                        when 257 => cursor_mem<=cursor_mem+1;nibble_pending<=false;
                        when 258 => cursor_mem<=cursor_mem-16;nibble_pending<=false;
                        when 259 => cursor_mem<=cursor_mem+16;nibble_pending<=false;
                        when 262 => cursor_mem<=cursor_mem-128;nibble_pending<=false;
                        when 263 => cursor_mem<=cursor_mem+128;nibble_pending<=false;
                        when others =>
                          d:=-1;if fifo_key<128 then d:=digit(character'val(to_integer(fifo_key)));end if;
                          if d>=0 then
                            if nibble_pending then edit_mem_value<=high_nibble&to_unsigned(d,4);edit_mem_we<='1';nibble_pending<=false;
                            else high_nibble<=to_unsigned(d,4);nibble_pending<=true;end if;
                          end if;
                      end case;
                    else
                      d:=-1;if fifo_key<128 then d:=digit(character'val(to_integer(fifo_key)));end if;
                      if d>=0 then port_value<=port_value(3 downto 0)&to_unsigned(d,4);port_set<='1';end if;
                    end if;
                  end if;
              end case;
            end if;
            end if;
        end case;
      end if;
    end if;
  end process;
  -- 128x48 dashboard. Source rows are zero-based decimal; memory is hex.
  -- Fixed 16-byte slots avoid a divider on the synchronous memory address path.
  process(all)
    variable row,col,r,n: natural;
    variable c:character;
    variable v:word_t;
    variable axis_label:string(1 to 4);
    variable zoomed:boolean;
  begin
    row:=render_row;col:=render_col;c:=' ';rendered_color<=x"8F";
    render_sa<=(others=>'0');render_ma<=cursor_mem;decimal_address<=0;list_address<=0;
    if panel_open then
      zoomed:=ref_valid='1' and plot_zoom/=0;
      if row=1 then
        if calibration_open then
          c:=at(" MICROASTRA 2.7   /   CALIBRACION DEL LEVITADOR",col);
        else
          c:=at(" MICROASTRA 2.7   /   OSCILOGRAMA DE LEVITACION",col);
        end if;
        rendered_color<=x"9B";
      elsif row=3 then
        c:=at(" HALL:      CUENTAS      REF:      CUENTAS     PWM:       %",col);
        if col>=7 and col<=10 and seen(4)='1' then
          decimal_address<=to_integer(samples(39 downto 32));c:=decimal_at(decimal_digits,col-7);
        elsif col>=30 and col<=33 and ref_valid='1' then
          decimal_address<=to_integer(hall_ref);c:=decimal_at(decimal_digits,col-30);
        elsif col>=51 and col<=55 then
          decimal_address<=to_integer(actual_duty);
          case col is
            when 51 => c:=decimal_at(decimal_digits,0);
            when 52 => c:=decimal_at(decimal_digits,1);
            when 53 => c:=decimal_at(decimal_digits,2);if c=' ' then c:='0';end if;
            when 54 => c:='.';
            when others => c:=decimal_at(decimal_digits,3);
            end case;
        elsif col>=72 then
          if running='1' then c:=at("MUESTREANDO",col-72);
          else c:=at("REGISTRO DETENIDO",col-72);end if;
        end if;
      elsif row=4 then
        c:=at(" BIN HALL:           BIN REF:",col);rendered_color<=x"8A";
        if col>=11 and col<=18 and seen(4)='1' then
          if samples(50-col)='1' then c:='1';else c:='0';end if;
        elsif col>=30 and col<=37 and ref_valid='1' then
          if hall_ref(37-col)='1' then c:='1';else c:='0';end if;
        end if;
      elsif calibration_open then
        if row=7 and col<64 then
          c:=at(" MAQUETA / VISTA LATERAL",col);rendered_color<=x"8B";
        elsif row=9 and col>=70 then
          c:=at("A  |  DESPLAZAR EL DISCO SUJETO",col-70);rendered_color<=x"8A";
        elsif row=10 and col>=70 then
          c:=at("Bobina sin corriente. Hall fijo.",col-70);
        elsif (row=12 or row=13 or row=15 or row=16) and col>=70 then
          if row=12 then
            c:=at("1   Disco mas cerca                 ----",col-70);n:=0;
          elsif row=13 then
            c:=at("2   Disco mas lejos                 ----",col-70);n:=1;
          elsif row=15 then
            c:=at("3   Disco fijo / PWM de partida     ----",col-70);n:=2;
          else
            c:=at("4   Disco fijo / PWM distinto       ----",col-70);n:=3;
          end if;
          if col>=106 and col<=109 and captured_valid(n)='1' then
            decimal_address<=to_integer(captured_hall(n));
            c:=decimal_at(decimal_digits,col-106);
          end if;
          if col>=111 and col<=116 and n>=2 and captured_valid(n)='1' then
            decimal_address<=to_integer(captured_pwm(n));
            case col is
              when 111 => c:=decimal_at(decimal_digits,0);
              when 112 => c:=decimal_at(decimal_digits,1);
              when 113 => c:=decimal_at(decimal_digits,2);if c=' ' then c:='0';end if;
              when 114 => c:='.';
              when 115 => c:=decimal_at(decimal_digits,3);
              when others => c:='%';
            end case;
          end if;
        elsif row=14 and col>=70 then
          c:=at("B  |  COMPROBAR CAMPO DE BOBINA",col-70);rendered_color<=x"8B";
        elsif row=18 and col>=70 then
          c:=at("Mantener el disco en la misma posicion.",col-70);
        elsif (row=20 or row=21) and col>=70 then
          if row=20 then c:=at("CAMBIO AL MOVERLO    ---- cuentas",col-70);
          else c:=at("CAMBIO CON PWM       ---- cuentas",col-70);end if;
          if col>=91 and col<=94 then
            if row=20 and positions_valid then
              decimal_address<=position_difference;c:=decimal_at(decimal_digits,col-91);
            elsif row=21 and coil_pair_valid then
              decimal_address<=coil_difference;c:=decimal_at(decimal_digits,col-91);
            end if;
          end if;
          rendered_color<=x"8E";
        elsif row=23 and col>=70 then
          if captured_valid(2)='1' and captured_valid(3)='1' and not coil_pair_valid then
            c:=at("Repetir 3 y 4 con dos PWM distintos.",col-70);
          elsif positions_valid then
            if captured_hall(0)<captured_hall(1) then
              c:=at("Sentido: el Hall sube al alejar el disco.",col-70);
            elsif captured_hall(0)>captured_hall(1) then
              c:=at("Sentido inverso. Revisar antes de cerrar.",col-70);
            else
              c:=at("Sin diferencia entre 1 y 2.",col-70);
            end if;
          else
            c:=at("Las teclas 1 a 4 guardan una lectura.",col-70);
          end if;
          rendered_color<=x"8D";
        elsif row=25 and col>=70 then
          c:=at("ERROR HALL - REF     ---- cuentas",col-70);
          if ref_valid='1' and seen(4)='1' then
            decimal_address<=abs(to_integer(samples(39 downto 32))-to_integer(hall_ref));
            if col=90 then
              if samples(39 downto 32)<hall_ref then c:='-';else c:='+';end if;
            elsif col>=91 and col<=94 then c:=decimal_at(decimal_digits,col-91);end if;
          end if;
          rendered_color<=x"8A";
        elsif row=28 and col>=70 then
          c:=at("F11 guarda la altura elegida en cuentas.",col-70);
        elsif row=29 and col>=70 then
          c:=at("Ajustar la referencia visual con flechas.",col-70);
        elsif row=30 and col>=70 then
          c:=at("Copiar REF al programa al iniciar control.",col-70);
        elsif row=32 and col>=70 then
          c:=at("Si el cambio B enmascara A, mover el Hall",col-70);
        elsif row=33 and col>=70 then
          c:=at("y repetir con la misma geometria.",col-70);
        elsif row=35 and col>=70 then
          if manual_active='1' then
            c:=at("MANDO DESDE TECLADO    ----- %",col-70);
            if col>=93 and col<=97 then
              decimal_address<=manual_level;
              case col is
                when 93 => c:=decimal_at(decimal_digits,0);
            when 94 => c:=decimal_at(decimal_digits,1);
            when 95 => c:=decimal_at(decimal_digits,2);if c=' ' then c:='0';end if;
            when 96 => c:='.';
            when others => c:=decimal_at(decimal_digits,3);
            end case;
            end if;
          else
            c:=at("Cargar 04 PWM TECLADO para usar el mando.",col-70);
          end if;
          rendered_color<=x"8B";
        elsif row=36 and col>=70 then
          c:=at("IZQ/DER 0.1 %  |  RE PAG / AV PAG 1 %",col-70);
          rendered_color<=x"8D";
        elsif row=13 and col>=41 and col<64 then
          c:=at("BOBINA",col-41);
        elsif row=24 and col>=11 and col<64 then
          c:=at("DISCO",col-11);
        elsif row=23 and col>=48 and col<64 then
          c:=at("HALL",col-48);
        elsif row=35 and col>=11 and col<64 then
          c:=at("BASE Y SOPORTE",col-11);rendered_color<=x"8D";
        elsif row=39 then
          c:=at(" El disco dibujado representa la desviacion de Hall. Escala del dibujo en cuentas del ADC.",col);
          rendered_color<=x"8D";
        elsif row=45 then
          c:=at(" INICIO GRAFICA  |  SHIFT+F12 EDITOR  |  F11 CAPTURA REF  |  1 A 4 CAPTURAS  |  C BORRA  |  F6 PARA",col);
          rendered_color<=x"9B";
        end if;
      elsif row=6 then
        c:=at(" HALL [CUENTAS]   /   TRAZA VERDE   /   REFERENCIA AMARILLA",col);
        rendered_color<=x"8A";
        if col>=83 and zoomed then
          case plot_zoom is
            when 1 => c:=at("ESCALA +/-64",col-83);
            when 2 => c:=at("ESCALA +/-32",col-83);
            when 3 => c:=at("ESCALA +/-16",col-83);
            when others => c:=at("ESCALA +/-8",col-83);
          end case;
        elsif col>=83 then c:=at("ESCALA 0 A 255",col-83);end if;
      elsif (row=8 or row=16 or row=24) and col>=10 and col<14 then
        axis_label:="    ";
        if zoomed then
          if row=16 then axis_label:=" REF";
          else
            case plot_zoom is
              when 1 => axis_label:="  64";
              when 2 => axis_label:="  32";
              when 3 => axis_label:="  16";
              when others => axis_label:="   8";
            end case;
            if plot_zoom=4 then n:=3;else n:=2;end if;
            if row=8 then axis_label(n):='+';else axis_label(n):='-';end if;
          end if;
        elsif row=8 then axis_label:=" 255";
        elsif row=16 then axis_label:=" 128";
        else axis_label:="   0";end if;
        c:=axis_label(col-9);rendered_color<=x"8D";
      elsif row=25 then
        c:=at(" HALL CADA 20 ms    |    HISTORIAL DE 1.92 s    |    AHORA A LA DERECHA",col);
      elsif row=28 then
        c:=at(" PWM JP1-19   /   PULSO DIGITAL   /   NIVEL NOMINAL 3.3 V   /   1 kHz   /   4 PERIODOS",col);
        rendered_color<=x"8B";
      elsif (row=31 or row=34 or row=39) and col>=8 and col<=13 then
        if row=31 then c:=at("5.0 V ",col-8);
        elsif row=34 then c:=at("3.3 V ",col-8);
        else c:=at("0.0 V ",col-8);end if;
        rendered_color<=x"8D";
      elsif row=41 then
        if col>=108 then c:=at("4 ms",col-108);
        elsif col>=86 then c:=at("3 ms",col-86);
        elsif col>=62 then c:=at("2 ms",col-62);
        elsif col>=38 then c:=at("1 ms",col-38);
        elsif col>=16 then c:=at("0 ms",col-16);end if;
      elsif row=43 then
        if manual_active='1' then
          c:=at(" PWM MANUAL   |   IZQ/DER 0.1 %   |   RE PAG / AV PAG 1 %   |   0 A 100 %",col);
        else
          c:=at(" CARGAR 04 PWM TECLADO PARA AJUSTAR   |   RE PAG / AV PAG ZOOM DEL HALL",col);
        end if;
      elsif row=45 then
        c:=at(" INICIO CALIBRACION  |  SHIFT+F12 EDITOR  |  F11 CAPTURA REF  |  F6 PARA",col);
        rendered_color<=x"9B";
      elsif row=46 then
        c:=at(" REFERENCIA VISUAL   /   EL CONTROL USA REFER DEL PROGRAMA MICROSEX",col);
        rendered_color<=x"8D";
      end if;
    elsif row=0 then
      c:=at(" MICROASTRA 2.3  |  ENSAMBLADOR Y MONITOR MICROSEX",col);rendered_color<=x"9B";
      if col>=83 then c:=at("ETN-801   /   FPGA CYCLONE V   /   PS2 + VGA",col-83);end if;
    elsif row=1 then
      c:=at(" F1 AYUDA   F2 PANEL   F3 ENSAMBLAR   F4 PASO   F5 EJECUTAR   F6 PARAR   F7 REINICIAR",col);rendered_color<=x"8D";
      if col>=91 then c:=at("F9 EJEMPLO   F10 NUEVO   SHIFT+F12 GRAFICA",col-91);end if;
    elsif row=2 then
      rendered_color<=x"9B";
      if col<68 then
        c:=at(" LIN  CODIGO FUENTE  /  F8 LISTADO",col);
        if listing then c:=at(" LIN MEM. OP.      CODIGO ORIGINAL / F8 EDITOR",col);end if;
        if focus=0 then rendered_color<=x"B0";end if;
      elsif col>=69 then
        c:=at(" SEGMENTO DE DATOS   /   DSEG: ",col-69);
        if col>=100 and col<104 then c:=hex_at(data_base,col-100);end if;
        if focus=1 then rendered_color<=x"B0";end if;
      end if;
    elsif row>=4 and row<=39 and col<68 then
      r:=row-4;
      if help_visible then
        rendered_color<=x"8D";
        case r is
          when 0=>c:=at("     AYUDA DE TECLADO",col);rendered_color<=x"8B";
          when 2=>c:=at("     F2     FUENTE > DATOS > PUERTO",col);
          when 4=>c:=at("     EDITOR",col);rendered_color<=x"8B";
          when 5=>c:=at("     FLECHAS / INICIO / FIN / RE PAG / AV PAG",col);
          when 6=>c:=at("     ENTER DIVIDE LINEA. BORRAR Y SUPR EDITAN CARACTERES.",col);
          when 7=>c:=at("     1024 LINEAS X 128 CARACTERES. DESPLAZAMIENTO LATERAL.",col);
          when 9=>c:=at("     MEMORIA",col);rendered_color<=x"8B";
          when 10=>c:=at("     FLECHAS: 1 BYTE HORIZONTAL, 16 BYTES VERTICAL.",col);
          when 11=>c:=at("     RE/AV PAG: 128 BYTES. DOS HEX EDITAN EL BYTE ELEGIDO.",col);
          when 12=>c:=at("     EL PANEL DE CODIGO SIGUE AL PI; VERDE = BYTE DEL PI.",col);
          when 14=>c:=at("     EJECUCION",col);rendered_color<=x"8B";
          when 15=>c:=at("     F3 BORRA RAM Y ENSAMBLA. F4 PASO. F5 EJECUTA.",col);
          when 16=>c:=at("     F6 O ESC DETIENEN. F7 REINICIA CPU SIN BORRAR RAM.",col);
          when 18=>c:=at("     PUERTO A: ESCRIBIR DOS DIGITOS HEXADECIMALES.",col);
          when 20=>c:=at("     F9 RESTAURA EJEMPLO. F10 BORRA LA FUENTE.",col);
          when 21=>c:=at("     F12 CAMBIA LATAM / ESPANA / US.",col);
          when 22=>c:=at("     TECLADO NUMERICO: 0-9 + - * / . ENTER (SIN NUM LOCK).",col);
          when 24=>c:=at("     FUENTE Y RAM SE PIERDEN AL APAGAR LA TARJETA.",col);
          when 25=>c:=at("     F1 CIERRA ESTA AYUDA.",col);rendered_color<=x"8B";
          when others=>null;
        end case;
      elsif listing then
        list_address<=list_top+r;
        if col<4 then decimal_address<=list_top+r+1;c:=decimal_at(decimal_digits,col);
        elsif col>=5 and col<9 and valid_program='1' and list_q(43)='1' then
          c:=hex_at(unsigned(list_q(39 downto 24)),col-5);
        elsif col>=10 and col<18 and valid_program='1' then
          n:=0;if col>=16 then n:=2;elsif col>=13 then n:=1;end if;
          if n<to_integer(unsigned(list_q(41 downto 40))) and col/=12 and col/=15 then
            case n is
              when 0=>c:=hex_at(resize(unsigned(list_q(23 downto 16)),16),col-10,2);
              when 1=>c:=hex_at(resize(unsigned(list_q(15 downto 8)),16),col-13,2);
              when others=>c:=hex_at(resize(unsigned(list_q(7 downto 0)),16),col-16,2);
            end case;
          end if;
        elsif col>=19 then
          render_sa<=to_unsigned((list_top+r)*128+list_left+col-19,17);
          c:=character'val(to_integer(unsigned(source_data)));
        end if;
        if valid_program='1' and list_q(42)='1' and unsigned(list_q(39 downto 24))=snapshot.pc then rendered_color<=x"A0";end if;
      else
        if r+viewport=to_integer(cursor_row) then rendered_color<=x"9F";end if;
        if col<4 then decimal_address<=viewport+r;c:=decimal_at(decimal_digits,col);rendered_color<=x"8D";
        elsif col=4 then c:=' ';
        else
          render_sa<=to_unsigned((viewport+r)*128+horizontal+col-5,17);
          c:=character'val(to_integer(unsigned(source_data)));
          if comment_mode or c=';' then rendered_color<=x"8A";
          elsif c='.' or c='#' or c=':' then rendered_color<=x"8E";end if;
          if r+viewport=to_integer(cursor_row) and horizontal+col-5=to_integer(cursor_col) and focus=0 then rendered_color<=x"B0";end if;
        end if;
      end if;
    elsif row>=3 and row<=39 and col>=69 then
      n:=col-69;
      if row=3 or row=13 then
        c:=at("DIR   0  1  2  3  4  5  6  7  8  9  A  B  C  D  E  F",n);rendered_color<=x"8E";
      elsif row=12 then
        c:=at(" SEGMENTO DE CODIGO   /   ENTRADA: ",n);rendered_color<=x"9B";
        if n>=35 and n<39 then c:=hex_at(entry,n-35);end if;
      elsif row=22 then
        c:=at(" LEVITACION / CALIBRACION DEL SENSOR HALL",n);rendered_color<=x"9B";
      elsif row=23 then
        c:=at(" HALL J15-2 / LTC2308 CH0 / MICROSEX F004",n);
      elsif row=24 then
        c:=at(" LECTURA DECIMAL:       HEX:",n);
        if seen(4)='1' then
          decimal_address<=to_integer(samples(39 downto 32));
          if n>=18 and n<=21 then c:=decimal_at(decimal_digits,n-18);end if;
          if n>=29 and n<=30 then c:=hex_at(resize(samples(39 downto 32),16),n-29,2);end if;
        elsif n=20 or n=29 then c:='-';end if;
      elsif row=25 then
        c:=at(" REFERENCIA:       F11 GUARDA LA LECTURA",n);
        if n>=13 and n<=16 then
          if ref_valid='1' then decimal_address<=to_integer(hall_ref);c:=decimal_at(decimal_digits,n-13);
          else c:='-';end if;
        end if;
      elsif row=26 then
        c:=at(" DIFERENCIA (LECTURA - REFERENCIA):",n);
        if ref_valid='1' then
          decimal_address<=abs(to_integer(samples(39 downto 32))-to_integer(hall_ref));
          if n=36 then
            if samples(39 downto 32)<hall_ref then c:='-';else c:='+';end if;
          elsif n>=37 and n<=40 then c:=decimal_at(decimal_digits,n-37);end if;
        elsif n=36 then c:='-';end if;
      elsif row=27 then c:=at(" PWM JP1-19 / MANDO F006 / F6 DETIENE",n);
      elsif row=28 then c:=at(" F3 ENSAMBLAR   F5 MEDIR   F6 DETENER",n);
      elsif row=29 then c:=at(" ADC INTERNO / PWM 1 kHz / LIMITE 25%",n);
      elsif row=30 then c:=at(" ESTADO DEL ENSAMBLADOR Y EJECUCION",n);rendered_color<=x"9B";
      elsif row>=31 then
        case row is
          when 31=>
            rendered_color<=x"8A";
            if control/=normal then c:=at(" PREPARANDO...",n);
            elsif cpu_fault='1' then c:=at(" FALLO: OPCODE NO IMPLEMENTADO EN REFERENCIA",n);rendered_color<=x"8C";
            elsif asm_error/=0 then c:=at(" ERROR DE ENSAMBLADO",n);rendered_color<=x"8C";
            elsif editor_problem='1' then c:=at(" FUENTE O LINEA LLENA",n);rendered_color<=x"8C";
            elsif valid_program='0' then c:=at(" PENDIENTE: F3 PARA ENSAMBLAR LA FUENTE",n);rendered_color<=x"8E";
            elsif bus_peripheral='1' then c:=at(" OK / CPU ESPERANDO E/S",n);
            elsif running='1' then c:=at(" EJECUTANDO",n);
            elsif cpu_halted='1' then c:=at(" OK / EJECUCION TERMINADA (HLT)",n);
            else c:=at(" OK / LISTO PARA EJECUTAR",n);end if;
          when 32=>
            if asm_error/=0 then
              c:=at(" LINEA:     (DECIMAL, BASE 0)   ERROR: ",n);rendered_color<=x"8C";
              if asm_line>0 then decimal_address<=to_integer(asm_line)-1;end if;
              if n>=8 and n<12 then c:=decimal_at(decimal_digits,n-8);end if;
              if n=39 then c:=hexchar(asm_error);end if;
            else c:=at(" F4: UNA INSTRUCCION   |   F5: EJECUTAR HASTA HLT",n);rendered_color<=x"8D";end if;
          when 33=>
            rendered_color<=x"8E";
            case to_integer(asm_error) is
              when 1=>c:=at(" SINTAXIS O ETIQUETA INVALIDA",n);
              when 2=>c:=at(" FALTA DIRECTIVA .DSEG O .CSEG",n);
              when 3=>c:=at(" DIRECTIVA DESCONOCIDA",n);
              when 4=>c:=at(" INSTRUCCION U OPERANDOS INVALIDOS",n);
              when 5=>c:=at(" EXPRESION INVALIDA O SIMBOLO NO RESUELTO",n);
              when 6=>c:=at(" DIRECCION O VALOR FUERA DE RANGO",n);
              when 7=>c:=at(" SIMBOLO DUPLICADO",n);
              when 8=>c:=at(" TABLA DE SIMBOLOS LLENA",n);
              when 9=>c:=at(" FALTA .FIN O SE ALCANZO EL LIMITE DE FUENTE",n);
              when others=>c:=at(" F6 / ESC: DETENER   |   F7: REINICIAR CPU",n);rendered_color<=x"8D";
            end case;
          when 34=>
            c:=at(" BUS: DIR=      RD=  WR=  P= ",n);
            if n>=10 and n<14 then c:=hex_at(bus_ext_address,n-10);end if;
            if n=19 or n=24 or n=28 then
              if (n=19 and bus_rd='1') or (n=24 and bus_wr='1') or (n=28 and bus_peripheral='1') then c:='1';else c:='0';end if;
            end if;
          when 35=>
            c:=at(" DATOS: SELECCION [    ]   HEX PENDIENTE: ",n);rendered_color<=x"8D";
            if n>=19 and n<23 then c:=hex_at(cursor_mem,n-19);end if;
            if n=42 then if nibble_pending then c:=hexchar(high_nibble);else c:='-';end if;end if;
            if n=43 then c:='-';end if;
          when 36=>c:=at(" ROMAN ABNER MACHICADO AREQUIPA",n);rendered_color<=x"9B";
          when 37=>c:=at(" JOEL ANGEL VARGAS PAZ",n);rendered_color<=x"9B";
          when 38=>
            c:=at(" FOCO: ",n);rendered_color<=x"8B";
            if n>=7 then
              case focus is when 0=>c:=at("EDITOR DE CODIGO FUENTE",n-7);when 1=>c:=at("SEGMENTO DE DATOS",n-7);when others=>c:=at("PUERTO A",n-7);end case;
            end if;
          when 39=>
            if fifo_overflow='1' then c:=at(" AVISO: COLA DE TECLADO LLENA",n);rendered_color<=x"8C";
            else c:=at(" DIRECCIONES Y MEMORIA EN HEXADECIMAL",n);rendered_color<=x"8D";end if;
          when others=>null;
        end case;
      else
        if row<12 then r:=row-4;v:=cursor_mem and x"FF80";
        else r:=row-14;v:=snapshot.pc and x"FF80";end if;
        v:=v+to_unsigned(r*16,16);
        if n<4 then c:=hex_at(v,n);rendered_color<=x"8D";
        elsif n=4 then c:=':';rendered_color<=x"8D";
        else
          for slot in 0 to 15 loop
            if n>=6+slot*3 and n<9+slot*3 then
              render_ma<=v+to_unsigned(slot,16);
              if n=6+slot*3 then c:=hexchar(mem_q(7 downto 4));
              elsif n=7+slot*3 then c:=hexchar(mem_q(3 downto 0));end if;
              if row<12 and v+slot=cursor_mem and focus=1 then rendered_color<=x"B0";
              elsif row>=14 and v+slot=snapshot.pc then rendered_color<=x"A0";
              elsif mem_q/=0 then rendered_color<=x"8B";else rendered_color<=x"8D";end if;
            end if;
          end loop;
        end if;
      end if;
    elsif row=40 then
      c:='-';rendered_color<=x"8D";
    elsif row>=41 and row<=44 then
      if col<25 then
        n:=col;
        case row is
          when 41=>c:=at(" CONTADOR DE PROGRAMA",n);rendered_color<=x"9B";
          when 42=>c:=at(" PI: [    ]",n);if n>=6 and n<10 then c:=hex_at(snapshot.pc,n-6);end if;
          when 43=>c:=at(" ENTRADA: [    ]",n);if n>=11 and n<15 then c:=hex_at(entry,n-11);end if;
          when others=>c:=at(" PI = PC",n);rendered_color<=x"8D";
        end case;
      elsif col>=26 and col<49 then
        n:=col-26;
        if row=41 then c:=at(" ACUMULADORES",n);rendered_color<=x"9B";
        else
          v:=resize(snapshot.a,16);c:=at(" A: [  ]",n);
          if row=43 then v:=resize(snapshot.b,16);c:=at(" B: [  ]",n);
          elsif row=44 then v:=resize(snapshot.c,16);c:=at(" C: [  ]",n);end if;
          if n>=5 and n<7 then c:=hex_at(v,n-5,2);end if;
        end if;
      elsif col>=50 and col<83 then
        n:=col-50;
        if row=41 then c:=at(" INDICES Y PUNTERO DE PILA",n);rendered_color<=x"9B";
        else
          v:=snapshot.ix;c:=at(" IX: [    ]",n);
          if row=43 then v:=snapshot.iy;c:=at(" IY: [    ]",n);
          elsif row=44 then v:=snapshot.sp;c:=at(" PP: [    ]",n);end if;
          if n>=6 and n<10 then c:=hex_at(v,n-6);end if;
        end if;
      elsif col>=84 then
        n:=col-84;
        case row is
          when 41=>c:=at(" BANDERAS ALU Y PUERTO",n);rendered_color<=x"9B";
          when 42=>
            c:=at(" C:   D:   H:   S:   Z:   P:",n);
            for bitnum in 0 to 5 loop
              if n=3+bitnum*5 then
                if snapshot.f(bitnum)='1' then c:='1';rendered_color<=x"8A";else c:='0';rendered_color<=x"8D";end if;
              end if;
            end loop;
          when 43=>
            c:=at(" PUERTO A: [  ]",n);if n>=12 and n<14 then c:=hex_at(resize(snapshot.port_a,16),n-12,2);if focus=2 then rendered_color<=x"B0";end if;end if;
          when others=>c:=at(" PP = SP    D = V    S = N",n);rendered_color<=x"8D";
        end case;
      end if;
    elsif row=45 then
      rendered_color<=x"8B";c:=at(" ESTADO CPU: ",col);
      if col>=13 and col<45 then
        if running='1' then c:=at("EJECUCION CONTINUA",col-13);
        elsif cpu_fault='1' then c:=at("FALLO DE OPCODE",col-13);
        elsif cpu_halted='1' then c:=at("DETENIDO / HLT",col-13);
        else c:=at("DETENIDO / PASO A PASO",col-13);end if;
      end if;
      if col>=50 then c:=at("LINEA: ",col-50);end if;
      if col>=57 and col<61 then decimal_address<=to_integer(cursor_row);c:=decimal_at(decimal_digits,col-57);end if;
      if col>=64 then c:=at("COLUMNA: ",col-64);end if;
      if col>=73 and col<77 then decimal_address<=to_integer(cursor_col);c:=decimal_at(decimal_digits,col-73);end if;
      if col>=84 then c:=at("TECLADO: ",col-84);end if;
      if col>=93 then
        case to_integer(selected_layout) is when 0=>c:=at("LATINOAMERICANO",col-93);when 1=>c:=at("ESPANA",col-93);when others=>c:=at("US",col-93);end case;
      end if;
    elsif row=46 then
      c:=at(" F2 PANEL | F3 ENSAMBLAR | F4 PASO | F5 EJECUTAR | F6 DETENER | F1 AYUDA | NUM: 0-9 + - * / . ENTER",col);rendered_color<=x"8D";
    elsif row=47 then
      rendered_color<=x"9B";
      if col>=20 then c:=at("UNIVERSIDAD MAYOR DE SAN ANDRES | FACULTAD DE INGENIERIA | ETN-801 MICROPROCESADORES",col-20);end if;
    end if;
    if not panel_open and col=68 and row>=2 and row<=39 then c:='|';rendered_color<=x"8D";end if;
    if not panel_open and row>=41 and row<=44 and (col=25 or col=49 or col=83) then c:='|';rendered_color<=x"8D";end if;
    rendered_char<=c;
  end process;
  process(clk)
  begin
    if rising_edge(clk) then
      screen_we<='0';
      if reset='1' then cell<=0;render_phase<=0;render_row<=0;render_col<=0;comment_mode<=false;
      elsif asm_busy='0' and edit_busy='0' and control=normal then
        if render_phase=2 then
          if render_col=0 then comment_mode<=false;
          elsif not help_visible and render_col>=5 and render_col<68 and render_row>=4 and render_row<=39 and source_data=x"3B" then comment_mode<=true;end if;
          screen_we<='1';screen_addr<=to_unsigned(cell,13);screen_data<=rendered_color&std_logic_vector(to_unsigned(character'pos(rendered_char),8));
          if cell=6143 then cell<=0;else cell<=cell+1;end if;render_phase<=0;
          if render_col=127 then
            render_col<=0;if render_row=47 then render_row<=0;else render_row<=render_row+1;end if;
          else render_col<=render_col+1;end if;
        else render_phase<=render_phase+1;end if;
      else render_phase<=0;end if;
    end if;
  end process;
end;
