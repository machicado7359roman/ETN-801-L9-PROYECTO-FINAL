library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use work.scope_pkg.all;

entity video_tb is
  generic (LABELS:string:="pruebas/replay_labels.hex"; CAPTURE:string:="vga_oscilograma.hex";
           CALIBRATION:boolean:=false; READING:natural:=186; ZOOM_LEVEL:scope_zoom:=2; DUTY_TENTHS:natural range 0 to 1000:=120);
end entity;

architecture test of video_tb is
  signal clk,pixel_clk : std_logic := '0';
  signal reset : std_logic := '1';
  signal we,hs,vs,visible : std_logic := '0';
  signal address : unsigned(12 downto 0) := (others=>'0');
  signal word_in : std_logic_vector(15 downto 0) := (others=>'0');
  signal r,g,b : std_logic_vector(7 downto 0);
  signal hall : scope_history := (others=>(others=>'0'));
  signal duty : pwm_duty := to_unsigned(DUTY_TENTHS,pwm_duty'length);
  signal loaded : boolean := false;
  signal test_pass : boolean := false;
  signal calibration_view : std_logic;
begin
  calibration_view <= '1' when CALIBRATION else '0';
  clk<=not clk after 10 ns;
  pixel_clk<=not pixel_clk after 7.692 ns;

  video:entity work.text_video
    port map(clk,pixel_clk,reset,we,address,word_in,r,g,b,hs,vs,visible,
             reset,'1','1',calibration_view,'1',to_unsigned(READING,8),to_unsigned(180,8),ZOOM_LEVEL,SCOPE_SAMPLES,hall,duty);

  process
    file replay : text open read_mode is "pruebas/pid_replay.txt";
    file cells : text open read_mode is LABELS;
    variable ln : line;
    variable sample_value,duty_value : integer;
    variable cell : std_logic_vector(15 downto 0);
  begin
    wait for 200 ns;
    reset<='0';
    for i in hall'range loop
      readline(replay,ln);
      read(ln,sample_value);
      read(ln,duty_value);
      hall(i)<=to_unsigned(sample_value,8);
    end loop;
    for i in 0 to 6143 loop
      readline(cells,ln);
      hread(ln,cell);
      wait until falling_edge(clk);
      we<='1'; address<=to_unsigned(i,13);word_in<=cell;
    end loop;
    wait until falling_edge(clk);
    we<='0';
    loaded<=true;
    wait;
  end process;

  process
    file image : text open write_mode is CAPTURE;
    type x_flags is array(0 to SCOPE_WIDTH-1) of boolean;
    type edge_list is array(0 to SCOPE_WIDTH-1) of integer;
    variable saw_hall,saw_pwm : x_flags := (others=>false);
    variable top_hall : edge_list := (others=>1024);
    variable bottom_hall : edge_list := (others=>-1);
    variable ln : line;
    variable rgb : std_logic_vector(23 downto 0);
    variable phase, width : natural;
    variable mark_count : natural := 0;
    variable coil_count, wood_count, disc_count : natural := 0;
  begin
    wait until loaded;
    wait until rising_edge(vs);
    for y_i in 0 to 767 loop
      wait until visible='1';
      for x_i in 0 to 1023 loop
        rgb:=r&g&b;
        hwrite(ln,rgb);
        if rgb=x"285BC5" then coil_count:=coil_count+1;end if;
        if rgb=x"C89259" then wood_count:=wood_count+1;end if;
        if rgb=x"DAEFFA" then disc_count:=disc_count+1;end if;
        if CALIBRATION and x_i=261 and y_i=409+(READING-180)*3 then
          assert rgb=x"DAEFFA" report "Calibration disc does not follow the Hall error" severity failure;
        end if;
        if x_i>=SCOPE_X and x_i<SCOPE_X+SCOPE_WIDTH then
          if rgb=x"61E9B4" and y_i>=HALL_TOP and y_i<=HALL_BOTTOM then
            saw_hall(x_i-SCOPE_X):=true;
            if y_i<top_hall(x_i-SCOPE_X) then top_hall(x_i-SCOPE_X):=y_i;end if;
            bottom_hall(x_i-SCOPE_X):=y_i;
          elsif rgb=x"69CAFF" and y_i>=PWM_TOP and y_i<=PWM_BOTTOM then
            saw_pwm(x_i-SCOPE_X):=true;
            phase := (x_i-SCOPE_X) mod PWM_PERIOD_WIDTH;
            width := (DUTY_TENTHS*PWM_PERIOD_WIDTH+500)/1000;
            if DUTY_TENTHS > 0 and width = 0 then width := 1; end if;
            if DUTY_TENTHS < 1000 and width = PWM_PERIOD_WIDTH then width := PWM_PERIOD_WIDTH-1; end if;
            if DUTY_TENTHS > 0 and DUTY_TENTHS < 1000 and (phase = 0 or phase = width) then
              assert y_i>=PWM_HIGH-1 and y_i<=PWM_BOTTOM severity failure;
            elsif phase < width then
              assert abs(y_i-PWM_HIGH)<=1 report "PWM pulse high level misplaced" severity failure;
            else
              assert abs(y_i-PWM_BOTTOM)<=1 report "PWM pulse low level misplaced" severity failure;
            end if;
          elsif rgb=x"FFC577" and y_i=HALL_MID then
            mark_count:=mark_count+1;
          end if;
        end if;
        if x_i<1023 then
          wait until rising_edge(pixel_clk);wait for 1 ns;
        end if;
      end loop;
      writeline(image,ln);
    end loop;
    if CALIBRATION then
      assert coil_count>500 and wood_count>1000 and disc_count>300
        report "Calibration diagram missing from the VGA frame" severity failure;
      report "PASS VGA calibration frame: coil, support and disc at the expected height";
    else
    for i in saw_hall'range loop
      assert saw_hall(i) and saw_pwm(i) report "A trace has a missing time column" severity failure;
      if i>0 then
        assert top_hall(i)<=bottom_hall(i-1)+1 and top_hall(i-1)<=bottom_hall(i)+1
          report "The Hall trace is disconnected" severity failure;
      end if;
    end loop;
    assert mark_count>60 report "Reference missing from VGA" severity failure;
    report "PASS VGA frame: four PWM periods and Hall history are visible, Hall trace is connected and reference is visible";
    end if;
    test_pass<=true;
    wait;
  end process;
end architecture;
