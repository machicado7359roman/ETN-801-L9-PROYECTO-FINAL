library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use ieee.std_logic_textio.all;
use work.microsex_pkg.all;
use work.scope_pkg.all;

entity control_adc0808_tb is
  generic(PROGRAM_NAME:string:="02_hall_p_suave.asm"; LOWER_US:positive:=95; UPPER_US:positive:=104; PROPORTIONAL:boolean:=true; KEYBOARD_PWM:boolean:=false; IS_PID:boolean:=false; IS_P:boolean:=false);
end;
architecture test of control_adc0808_tb is
  signal clk,reset,request,accepted,compiled,key_valid,screen_we:std_logic:='0';
  signal key:unsigned(8 downto 0):=(others=>'0');
  signal address:unsigned(16 downto 0);
  signal source:std_logic_vector(7 downto 0);
  signal screen_address:unsigned(12 downto 0);
  signal screen_data:std_logic_vector(15 downto 0);
  signal state:cpu_state_t;
  signal error_code:unsigned(3 downto 0);
  signal last:unsigned(9 downto 0);
  signal addr:word_t;
  signal din,dout:byte_t;
  signal drive,rd,wr,p,adc_clk,start_ale:std_logic;
  type screen_t is array(0 to 6143) of character;
  type frame_t is array(0 to 6143) of std_logic_vector(15 downto 0);
  signal frame:frame_t;
  signal raw_count:natural range 0 to 255:=148;
  signal screen:screen_t;
  type lines_t is array(natural range <>) of string(1 to 128);
  impure function load_source(name:string) return lines_t is
    file input:text open read_mode is name;
    variable buf:lines_t(0 to 1023):=(others=>(others=>' '));
    variable ln:line;
    variable rows:natural:=0;
  begin
    while not endfile(input) loop
      readline(input,ln);
      for i in 1 to ln.all'length loop
        buf(rows)(i):=ln.all(i);
      end loop;
      rows:=rows+1;
      deallocate(ln);
    end loop;
    return buf(0 to rows-1);
  end;
  constant program:lines_t:=load_source(PROGRAM_NAME);
  signal test_pass:boolean:=false;
  signal pwm,conv,sclk,mosi,miso:std_logic;
  signal hall:unsigned(7 downto 0);
  signal scope_open, scope_reference_valid:std_logic;
  signal scope_reference,scope_reading:scope_byte;
  signal scope_calibration,scope_reading_valid:std_logic;
  signal scope_scale:scope_zoom;
  signal scope_count:natural range 0 to SCOPE_SAMPLES;
  signal scope_hall:scope_history; signal scope_duty:pwm_duty;
  signal transactions:natural:=0;
  type addresses_t is array(0 to 5) of word_t;
  constant expected:addresses_t:=(x"0000",x"8000",x"4000",x"C000",x"2000",x"A000");
begin
  clk<=not clk after 10 ns;
  din <= to_unsigned(raw_count,8) when rd='1' and p='1' else (others=>'Z');
  process
  begin
    wait until rising_edge(start_ale);
    assert addr=x"2000" and rd='1' and p='1' and drive='0'
      report "Wrong ADC0808 read cycle" severity failure;
    transactions<=transactions+1;
    wait until falling_edge(start_ale);
  end process;
  process(clk)
    variable pos:natural;
  begin
    if rising_edge(clk) then
      pos:=to_integer(address);
      if pos/128<program'length then
        source<=std_logic_vector(to_unsigned(character'pos(program(pos/128)(1+pos mod 128)),8));
      else source<=x"20";end if;
    end if;
  end process;
  dut:entity work.microastra_console generic map(ADC_WAIT_CYCLES=>55000, BUS_WAIT_CYCLES=>5000,PANEL_SAMPLE_CYCLES=>30000)
    port map(clk,reset,key_valid,key,screen_we,screen_address,screen_data,open,state,
             compiled,error_code,address,source,request,last,accepted,din,dout,addr,
             drive,rd,wr,p,adc_clk,start_ale,pwm,
             scope_open,scope_reference_valid,scope_calibration,scope_reading_valid,scope_reading,scope_reference,scope_scale,scope_count,scope_hall,scope_duty);
  process(clk) begin
    if rising_edge(clk) and screen_we='1' then
      frame(to_integer(screen_address))<=screen_data;
      screen(to_integer(screen_address))<=character'val(to_integer(unsigned(screen_data(7 downto 0))));
    end if;
  end process;
  process
    procedure check_text(row,col:natural; expected:string) is
    begin
      for i in expected'range loop
        assert screen(128*row+col+i-expected'low)=expected(i)
          report "VGA mismatch at "&integer'image(row)&","&integer'image(col+i-expected'low) severity failure;
      end loop;
    end;
    procedure dump(name:string) is
      file fout:text open write_mode is name;
      variable ln:line;
    begin
      for i in frame'range loop
        hwrite(ln,frame(i));writeline(fout,ln);
      end loop;
    end;
    procedure expect_duty(width:time) is
      variable start_at:time;
    begin
      wait until rising_edge(pwm) for 3 ms;
      assert pwm='1' report "PWM does not start" severity failure;
      start_at:=now;
      wait until falling_edge(pwm) for 1 ms;
      assert pwm='0' and now-start_at=width
        report "Unexpected pulse width " & time'image(now-start_at) severity failure;
    end;
    procedure press(k:natural) is
    begin
      wait until falling_edge(clk);key<=to_unsigned(k,9); key_valid<='1';
      wait until falling_edge(clk);key_valid<='0';
    end;
  begin
    reset<='1';wait for 200 ns;wait until falling_edge(clk);reset<='0';
    request<='1';last<=to_unsigned(program'length-1,10);
    wait until accepted='1' for 8 ms;assert accepted='1' severity failure;
    wait for 60 ns;request<='0';wait for 2 us;
    press(274);wait until compiled='1' for 30 ms;
    assert compiled='1' report "Banco ASM failed to assemble" severity failure;
    wait for 5 us;press(276);
    wait for 4 ms;
    wait for 25 ms;
    assert scope_duty=85 report "Reference capture failed" severity failure;
    assert transactions>0 report "No external ADC conversions" severity failure;
    if IS_P then
      raw_count<=141;
      wait until scope_duty=71 for 4 ms;
      assert scope_duty=71 severity failure;
      raw_count<=152;
      wait until scope_duty=93 for 4 ms;
      assert scope_duty=93 severity failure;
      press(277);wait for 1 ms;
      assert scope_duty=0 and pwm='0' severity failure;
      report "PASS P: ADC0808 bus, direction of correction and F6";
      test_pass<=true;
      wait;
    end if;
    raw_count<=160;
    wait until scope_duty=101 for 4 ms;
    assert scope_duty=101 report "Upper clamp failed" severity failure;
    wait for 8 ms;
    raw_count<=148;
    if IS_PID then
      wait until scope_duty=78 for 4 ms;
      assert scope_duty=78 report "Negative derivative missing or integral wound up" severity failure;
      wait until scope_duty=86 for 4 ms;
      assert scope_duty=86 report "Integral did not freeze at the upper clamp" severity failure;
    else
      wait until scope_duty=77 for 4 ms;
      assert scope_duty=77 report "Negative derivative missing" severity failure;
      wait until scope_duty=85 for 4 ms;
      assert scope_duty=85 report "PD did not return to bias" severity failure;
    end if;
    raw_count<=144;
    if IS_PID then
      wait until scope_duty=74 for 4 ms;
      assert scope_duty=74 report "PID first correction incorrect" severity failure;
      wait until scope_duty=75 for 14 ms;
      assert scope_duty=75 report "Integral did not build under steady error" severity failure;
    else
      wait until scope_duty=73 for 4 ms;
      assert scope_duty=73 report "PD first correction incorrect" severity failure;
      wait until scope_duty=77 for 4 ms;
      assert scope_duty=77 report "Derivative must decay at constant Hall" severity failure;
    end if;
    raw_count<=130;
    wait until scope_duty=61 for 4 ms;
    assert scope_duty=61 report "Lower clamp failed or latched too early" severity failure;
    raw_count<=123;
    wait for 4 ms;
    assert scope_duty=0 and pwm='0' report "Outside-window cutoff failed" severity failure;
    raw_count<=148;
    wait for 4 ms;
    assert scope_duty=0 and pwm='0' report "Cutoff must remain latched" severity failure;
    press(277); wait for 1 ms;
    assert scope_duty=0 and pwm='0' report "F6 failed" severity failure;
    report "PASS " & PROGRAM_NAME & ": capture, derivative, clamp, anti-windup and cutoff";
    test_pass<=true;
    wait;
  end process;
end;
