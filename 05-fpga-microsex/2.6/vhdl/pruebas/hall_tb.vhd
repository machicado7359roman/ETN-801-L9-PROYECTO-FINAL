library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use ieee.std_logic_textio.all;
use work.microsex_pkg.all;
use work.scope_pkg.all;

entity hall_tb is
  generic(PROGRAM_NAME:string:="02_hall_p_suave.asm"; LOWER_US:positive:=95; UPPER_US:positive:=104; PROPORTIONAL:boolean:=true; KEYBOARD_PWM:boolean:=false);
end;
architecture test of hall_tb is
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
  signal raw_count:natural range 0 to 255:=180;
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
  signal scope_hall:scope_history; signal scope_duty:scope_byte;
  signal transactions:natural:=0;
  type addresses_t is array(0 to 5) of word_t;
  constant expected:addresses_t:=(x"0000",x"8000",x"4000",x"C000",x"2000",x"A000");
begin
  clk<=not clk after 10 ns;
  adc:entity work.hall_ltc2308 port map(clk,reset,miso,conv,sclk,mosi,hall);
  din<=hall;
  process
    variable raw:unsigned(11 downto 0);
    constant cmd:std_logic_vector(5 downto 0):="100010";
  begin
    wait until falling_edge(conv);raw:=to_unsigned(16*raw_count,12);
    for i in 11 downto 0 loop
      miso<=raw(i); wait until rising_edge(sclk);
      if i>=6 then assert mosi=cmd(i-6) severity failure; end if;
      wait until falling_edge(sclk);
    end loop;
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
  dut:entity work.microastra_console generic map(ADC_WAIT_CYCLES=>20000, BUS_WAIT_CYCLES=>100,PANEL_SAMPLE_CYCLES=>30000)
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
    if KEYBOARD_PWM then
      wait until rising_edge(pwm) for 2 ms;
      assert pwm='0' report "Manual program must start with PWM off" severity failure;
      press(282);wait for 1 ms;
      press(284);wait for 1 ms;
      press(260);wait for 1 ms;
      check_text(35,93," 0.0");
      raw_count<=158;wait for 2 ms;press(49);wait for 1 ms;
      raw_count<=197;wait for 2 ms;press(50);wait for 1 ms;
      raw_count<=180;wait for 2 ms;
      for i in 1 to 10 loop
        press(262);wait for 1 ms;
      end loop;
      expect_duty(100 us);
      press(51);wait for 1 ms;
      press(257);wait for 2 ms;expect_duty(101 us);
      raw_count<=186;wait for 2 ms;press(52);wait for 1 ms;
      check_text(35,93,"10.1");
      check_text(20,91,"  39");
      check_text(21,91,"   6");
      dump("calibracion_teclado.hex");
      press(256);wait for 2 ms;expect_duty(100 us);
      for i in 1 to 3 loop
        press(262);wait for 1 ms;
      end loop;
      expect_duty(120 us);
      press(260);wait for 1 ms;
      assert scope_calibration='0' severity failure;
      press(263);wait for 2 ms;expect_duty(110 us);
      press(256);wait for 2 ms;expect_duty(109 us);
      press(257);wait for 2 ms;expect_duty(110 us);
      press(262);wait for 2 ms;expect_duty(120 us);
      dump("oscilograma_pwm.hex");
      press(277);wait for 1 ms;
      assert pwm='0' report "F6 failed to cut the keyboard PWM" severity failure;
      press(276);wait for 2 ms;
      wait until rising_edge(pwm) for 2 ms;
      assert pwm='0' report "F5 unexpectedly restored the previous keyboard duty" severity failure;
      report "PASS keyboard PWM: zero at start, increments, 12.0 percent cap and F6/restart";
      test_pass<=true;
      wait;
    end if;
    expect_duty(100 us);
    press(282);wait for 1 ms;
    press(284);wait for 1 ms;
    check_text(4,11,"10110100");
    check_text(4,30,"10110100");
    check_text(3,51,"10.0");
    raw_count<=158;wait for 4 ms;
    expect_duty(LOWER_US * 1 us);
    raw_count<=197;wait for 4 ms;
    expect_duty(UPPER_US * 1 us);
    raw_count<=186;wait for 4 ms;
    check_text(4,11,"10111010");
    assert scope_hall(SCOPE_SAMPLES-1)=186 report "Plot must receive the latest raw byte" severity failure;
    assert scope_reference=180 and scope_scale=2 report "F11 did not select the reference" severity failure;
    press(262);wait for 1 ms;
    assert scope_scale=3 report "Page Up did not zoom in" severity failure;
    press(262);wait for 1 ms;
    assert scope_scale=4 report "The finest ADC scale must be reachable" severity failure;
    press(263);wait for 1 ms;
    press(258);wait for 1 ms;
    assert scope_reference=181 report "Up did not increment visual reference" severity failure;
    press(259);wait for 1 ms;
    press(263);wait for 1 ms;
    assert scope_reference=180 and scope_scale=2 report "Key calibration round trip failed" severity failure;
    dump(PROGRAM_NAME & ".hex");
    if PROGRAM_NAME="02_hall_p_suave.asm" then
      press(260);wait for 1 ms;
      assert scope_calibration='1' report "Home did not open calibration" severity failure;
      raw_count<=158;wait for 2 ms;press(49);wait for 1 ms;
      raw_count<=197;wait for 2 ms;press(50);wait for 1 ms;
      raw_count<=180;wait for 2 ms;press(51);wait for 1 ms;
      raw_count<=186;wait for 2 ms;press(52);wait for 1 ms;
      check_text(20,91,"  39");
      check_text(21,91,"   6");
      check_text(25,90,"+   6");
      assert scope_reading_valid='1' and scope_reading=186 severity failure;
      dump("calibracion.hex");
      press(99);wait for 1 ms;
      check_text(20,91,"----");
      press(260);wait for 1 ms;
      assert scope_calibration='0' report "Home did not restore the graph" severity failure;
      report "PASS calibration capture, differences, clear and navigation";
    end if;
    if PROPORTIONAL then
      raw_count<=120;wait for 4 ms;
      wait until rising_edge(pwm) for 2 ms;
      assert pwm='0' report "Outside-window cutoff failed" severity failure;
      raw_count<=180;wait for 5 ms;
      wait until rising_edge(pwm) for 2 ms;
      assert pwm='0' report "Cutoff must remain latched" severity failure;
    end if;
    press(277);wait for 1 ms;
    assert pwm='0' report "F6 failed to stop PWM" severity failure;
    report "PASS " & PROGRAM_NAME & ": PWM, Hall binary, reference, zoom and stop";
    test_pass<=true;
    wait;
  end process;
end;
