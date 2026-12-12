library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.scope_pkg.all;
use work.rig_diagram.all;

entity scope_plot is
  port (
    sys_clk, sys_reset, pixel_clk, pixel_reset : in std_logic;
    enabled, reference_valid : in std_logic;
    calibration, reading_valid : in std_logic;
    reading, reference : in scope_byte;
    zoom : in scope_zoom;
    samples : in natural range 0 to SCOPE_SAMPLES;
    hall : in scope_history;
    duty : in pwm_duty;
    x, y : in unsigned(10 downto 0);
    frame_start : in std_logic;
    pixel_override, calibration_overlay : out std_logic;
    pixel_color : out std_logic_vector(23 downto 0)
  );
end entity;

architecture rtl of scope_plot is
  -- The system clock draws a line into the back bank. The pixel clock switches
  -- banks only at the start of a frame and acknowledges before that bank can
  -- be reused. Reference metadata is held with the bank until acknowledgment.
  type line_ram is array(0 to 2047) of std_logic_vector(9 downto 0);
  signal pixels : line_ram;
  signal request, acknowledge : std_logic := '0';
  signal request_meta, request_sync, ack_meta, ack_sync : std_logic := '0';
  attribute altera_attribute : string;
  attribute altera_attribute of request_meta, ack_meta : signal is
    "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS";

  type draw_state is (idle, endpoints, draw, publish);
  signal state : draw_state := idle;
  signal captured_hall : scope_history;
  signal captured_count : natural range 0 to SCOPE_SAMPLES;
  signal captured_zoom : scope_zoom;
  signal captured_ref : scope_byte;
  signal pending_enabled, pending_ref_valid : std_logic := '0';
  signal pending_ref_y : natural range 0 to 256 := 0;
  signal pending_calibration, pending_disc_valid : std_logic := '0';
  signal pending_disc_y : natural range 352 to 476 := 409;
  signal segment : natural range 0 to SCOPE_SAMPLES-1 := 0;
  signal subpixel : natural range 0 to 7 := 0;
  signal last_hall : natural range 0 to 256 := 0;
  signal hall_acc : unsigned(11 downto 0) := (others => '0');
  signal hall_step : signed(11 downto 0) := (others => '0');
  signal valid_segment : std_logic := '0';
  signal write_address : natural range 0 to 2047;
  signal read_address : natural range 0 to 2047;

  signal display_enabled, display_ref_valid : std_logic := '0';
  signal display_ref_y : natural range 0 to 256 := 0;
  signal display_calibration, display_disc_valid : std_logic := '0';
  signal display_disc_y : natural range 352 to 476 := 409;
  signal pwm_phase_x : unsigned(7 downto 0);
  signal x_q, y_q : natural range 0 to 2047 := 0;
  type pulse_width_table is array(0 to 1023) of natural range 0 to PWM_PERIOD_WIDTH;
  function make_pulse_width_table return pulse_width_table is
    variable widths : pulse_width_table;
  begin
    widths(0) := 0;
    for value in 1 to widths'high loop
      if value >= 1000 then widths(value) := PWM_PERIOD_WIDTH;
      else widths(value) := (value*PWM_PERIOD_WIDTH + 500)/1000; end if;
      if widths(value) = 0 then widths(value) := 1; end if;
      if widths(value) = PWM_PERIOD_WIDTH and value < 1000 then
        widths(value) := PWM_PERIOD_WIDTH - 1;
      end if;
    end loop;
    return widths;
  end function;
  constant PULSE_WIDTHS : pulse_width_table := make_pulse_width_table;
  signal video_duty : pwm_duty := (others => '0');
  signal pending_pulse, display_pulse : natural range 0 to PWM_PERIOD_WIDTH := 0;
  signal point, previous_point : std_logic_vector(9 downto 0);

  function clamp(value, lower, upper : integer) return integer is
  begin
    if value < lower then return lower; end if;
    if value > upper then return upper; end if;
    return value;
  end function;

  function hall_position(value, center : scope_byte; scale : scope_zoom) return natural is
    variable delta : signed(8 downto 0);
  begin
    if scale = 0 then return 256 - to_integer(value); end if;
    delta := signed('0' & center) - signed('0' & value);
    return clamp(128 + to_integer(shift_left(resize(delta, 13), scale)), 0, 256);
  end function;

  function on_trace(y_i, current_y, previous_y : integer) return boolean is
  begin
    return (y_i >= current_y - 1 and y_i <= previous_y + 1) or
           (y_i >= previous_y - 1 and y_i <= current_y + 1);
  end function;
begin
  write_address <= segment * 8 + subpixel when request = '1' else
                   1024 + segment * 8 + subpixel;
  read_address <= to_integer(x) - SCOPE_X when to_integer(x) >= SCOPE_X and
                  to_integer(x) < SCOPE_X + SCOPE_WIDTH and acknowledge = '0' else
                  1024 + to_integer(x) - SCOPE_X when to_integer(x) >= SCOPE_X and
                  to_integer(x) < SCOPE_X + SCOPE_WIDTH else 0;

  process(sys_clk)
  begin
    if rising_edge(sys_clk) and state = draw then
      pixels(write_address) <= valid_segment &
        std_logic_vector(hall_acc(11 downto 3));
    end if;
  end process;

  process(sys_clk)
    variable next_hall : integer;
    variable previous_hall : integer;
  begin
    if rising_edge(sys_clk) then
      video_duty <= duty;
      if sys_reset = '1' then
        request <= '0';
        ack_meta <= '0';
        ack_sync <= '0';
        state <= idle;
      else
        ack_meta <= acknowledge;
        ack_sync <= ack_meta;
        case state is
          when idle =>
            if request = ack_sync then
              captured_hall <= hall;
              pending_pulse <= PULSE_WIDTHS(to_integer(video_duty));
              captured_count <= samples;
              captured_zoom <= zoom;
              captured_ref <= reference;
              pending_enabled <= enabled;
              pending_calibration <= calibration;
              pending_disc_valid <= reading_valid and reference_valid;
              pending_disc_y <= clamp(409 + (to_integer(reading)-to_integer(reference))*3,352,476);
              pending_ref_valid <= reference_valid;
              pending_ref_y <= hall_position(reference, reference, zoom);
              segment <= 0;
              state <= endpoints;
            end if;
          when endpoints =>
            next_hall := hall_position(captured_hall(segment), captured_ref, captured_zoom);
            previous_hall := last_hall;
            valid_segment <= '0';
            if segment >= SCOPE_SAMPLES - captured_count then
              valid_segment <= '1';
              if segment = SCOPE_SAMPLES - captured_count then
                previous_hall := next_hall;
              end if;
            end if;
            last_hall <= next_hall;
            hall_step <= to_signed(next_hall - previous_hall, hall_step'length);
            hall_acc <= to_unsigned(previous_hall * 8 + next_hall - previous_hall, hall_acc'length);
            subpixel <= 0;
            state <= draw;
          when draw =>
            if subpixel < 7 then
              subpixel <= subpixel + 1;
              hall_acc <= unsigned(signed(hall_acc) + hall_step);
            elsif segment = SCOPE_SAMPLES - 1 then
              state <= publish;
            else
              segment <= segment + 1;
              state <= endpoints;
            end if;
          when publish =>
            request <= not request;
            state <= idle;
        end case;
      end if;
    end if;
  end process;

  process(pixel_clk)
  begin
    if rising_edge(pixel_clk) then
      if pixel_reset = '1' then
        request_meta <= '0';
        request_sync <= '0';
        acknowledge <= '0';
        display_enabled <= '0';
      else
        request_meta <= request;
        request_sync <= request_meta;
        if frame_start = '1' and request_sync /= acknowledge then
          acknowledge <= request_sync;
          display_enabled <= pending_enabled;
          display_pulse <= pending_pulse;
          display_ref_valid <= pending_ref_valid;
          display_ref_y <= pending_ref_y;
          display_calibration <= pending_calibration;
          display_disc_valid <= pending_disc_valid;
          display_disc_y <= pending_disc_y;
        end if;
      end if;
      point <= pixels(read_address);
      previous_point <= point;
      -- Compute phase alongside the registered VGA coordinates.
      -- The result fits in eight bits inside each 192-pixel period.
      if x >= SCOPE_X + 3*PWM_PERIOD_WIDTH then
        pwm_phase_x <= resize(x, 8) - ((SCOPE_X + 3*PWM_PERIOD_WIDTH) mod 256);
      elsif x >= SCOPE_X + 2*PWM_PERIOD_WIDTH then
        pwm_phase_x <= resize(x, 8) - ((SCOPE_X + 2*PWM_PERIOD_WIDTH) mod 256);
      elsif x >= SCOPE_X + PWM_PERIOD_WIDTH then
        pwm_phase_x <= resize(x, 8) - ((SCOPE_X + PWM_PERIOD_WIDTH) mod 256);
      else
        pwm_phase_x <= resize(x, 8) - (SCOPE_X mod 256);
      end if;
      x_q <= to_integer(x);
      y_q <= to_integer(y);
    end if;
  end process;

  process(all)
    variable is_hall, is_pwm, grid, pwm_pixel : boolean;
    variable current_y, previous_y, local_y, phase_x : integer;
  begin
    current_y := 0;
    previous_y := 0;
    local_y := 0;
    phase_x := 0;
    pixel_override <= '0';
    calibration_overlay <= display_calibration;
    pixel_color <= x"101820";
    is_hall := y_q >= HALL_TOP and y_q <= HALL_BOTTOM;
    is_pwm := y_q >= PWM_TOP and y_q <= PWM_BOTTOM;
    if display_enabled='1' and display_calibration='1' then
      if x_q>=32 and x_q<=527 and y_q>=112 and y_q<=607 then
        pixel_override<='1';
        pixel_color<=rig_pixel(x_q,y_q,display_disc_y,display_disc_valid,display_ref_valid);
      end if;
    elsif display_enabled = '1' and x_q >= SCOPE_X and x_q < SCOPE_X + SCOPE_WIDTH and
       (is_hall or is_pwm) then
      pixel_override <= '1';
      pixel_color <= x"121E2C";
      grid := x_q = SCOPE_X or x_q = SCOPE_X + 192 or x_q = SCOPE_X + 384 or
              x_q = SCOPE_X + 576 or x_q = SCOPE_X + SCOPE_WIDTH - 1;
      pwm_pixel := false;
      if is_hall then
        current_y := to_integer(unsigned(point(8 downto 0)));
        previous_y := to_integer(unsigned(previous_point(8 downto 0)));
        local_y := y_q - HALL_TOP;
        grid := grid or y_q = HALL_TOP or y_q = 192 or y_q = HALL_MID or y_q = 320 or y_q = HALL_BOTTOM;
      else
        phase_x := to_integer(pwm_phase_x);
        local_y := y_q;
        if phase_x < display_pulse then
          pwm_pixel := y_q >= PWM_HIGH - 1 and y_q <= PWM_HIGH + 1;
        else
          pwm_pixel := y_q >= PWM_BOTTOM - 1;
        end if;
        if display_pulse > 0 and display_pulse < PWM_PERIOD_WIDTH and (phase_x = 0 or phase_x = display_pulse) then
          pwm_pixel := y_q >= PWM_HIGH and y_q <= PWM_BOTTOM;
        end if;
        grid := grid or y_q = PWM_TOP or y_q = PWM_HIGH or y_q = PWM_BOTTOM;
      end if;
      if grid then pixel_color <= x"294056"; end if;
      if is_hall and display_ref_valid = '1' and local_y = display_ref_y and x_q mod 16 < 10 then
        pixel_color <= x"FFC577";
      end if;
      if is_pwm then
        if pwm_pixel then pixel_color <= x"69CAFF"; end if;
      elsif point(9) = '1' then
        if (x_q = SCOPE_X or previous_point(9) /= '1') then previous_y := current_y; end if;
        if on_trace(local_y, current_y, previous_y) then
          pixel_color <= x"61E9B4";
        end if;
      end if;
    end if;
  end process;
end architecture;
