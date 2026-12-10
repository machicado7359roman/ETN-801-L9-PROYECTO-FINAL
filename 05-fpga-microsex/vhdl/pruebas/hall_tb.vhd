library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use ieee.std_logic_textio.all;
use work.microsex_pkg.all;

entity hall_tb is end;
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
  constant program:lines_t:=(
    "; DE10-Standard / variante Banco J15 y PWM. Prueba manual, iman sujeto.                                                         ",
    "; Cambiar NIVEL (0 a 25), ensamblar con F3 y ejecutar con F5.                                                                   ",
    "; F6 detiene. F004 devuelve CH0 del ADC de la placa en 8 bits.                                                                  ",
    "        .org 0x0800                                                                                                             ",
    "        .dseg                                                                                                                   ",
    "HALL    .equ 0xF004                                                                                                             ",
    "PWM     .equ 0xF006                                                                                                             ",
    "NIVEL   .equ 5                                                                                                                  ",
    "MUESTRA .rb 1                                                                                                                   ",
    "        .org 0                                                                                                                  ",
    "        .cseg                                                                                                                   ",
    "CICLO:                                                                                                                          ",
    "        lda a,HALL                                                                                                              ",
    "        sta a,MUESTRA                                                                                                           ",
    "        lda a,#NIVEL                                                                                                            ",
    "        sta a,PWM                                                                                                               ",
    "        bri CICLO                                                                                                               ",
    "        .fin                                                                                                                    ");
  signal pwm,conv,sclk,mosi,miso:std_logic;
  signal hall:unsigned(7 downto 0);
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
             drive,rd,wr,p,adc_clk,start_ale,pwm);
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
    wait until rising_edge(pwm) for 10 ms;assert pwm='1' severity failure;
    wait for 49980 ns;assert pwm='1' severity failure;
    wait for 40 ns;assert pwm='0' severity failure;
    wait for 949960 ns;assert pwm='0' severity failure;
    wait for 40 ns;assert pwm='1' severity failure;
    check_text(24,69+18," 180");
    dump("video_monitor.hex");
    press(282);wait for 1 ms;
    press(284);wait for 1 ms;
    for k in 0 to 79 loop
      if k<16 then raw_count<=180;
      elsif k<27 then raw_count<=180-(k-16)*5;
      elsif k<43 then raw_count<=125+(k-27)*5;
      elsif k<59 then raw_count<=200-(k-43);
      else raw_count<=184;end if;
      wait for 650 us;
    end loop;
    check_text(1,1,"MICROASTRA | HISTORIAL HALL Y PWM");
    check_text(3,7," 184");
    check_text(3,30," 180");
    check_text(3,51,"   5");
    assert screen(37*128+104)='#' report "PWM history missing" severity failure;
    assert screen(11*128+104)='+' report "Hall/reference history missing" severity failure;
    dump("video_grafico.hex");
    press(277);wait for 1 ms;assert pwm='0' severity failure;
    wait until rising_edge(pwm) for 2 ms;assert pwm='0' severity failure;
    check_text(3,51,"   0");
    dump("video_detenido.hex");
    report "PASS SPI, Hall history, F11, duty 5%, and stop";
    std.env.finish;
  end process;
end;
