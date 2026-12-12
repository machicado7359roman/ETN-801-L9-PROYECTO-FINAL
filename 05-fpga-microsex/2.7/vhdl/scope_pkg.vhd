library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package scope_pkg is
  constant SCOPE_SAMPLES : positive := 96;
  subtype pwm_duty is unsigned(9 downto 0);
  subtype scope_byte is unsigned(7 downto 0);
  type scope_history is array(0 to SCOPE_SAMPLES-1) of scope_byte;
  -- 0 spans the full ADC range. 1..4 span +/-64, +/-32, +/-16, +/-8 counts.
  subtype scope_zoom is natural range 0 to 4;
  constant SCOPE_X : natural := 128;
  constant SCOPE_WIDTH : positive := SCOPE_SAMPLES * 8;
  constant HALL_TOP : natural := 128;
  constant HALL_MID : natural := 256;
  constant HALL_BOTTOM : natural := 384;
  constant PWM_PERIODS : positive := 4;
  constant PWM_PERIOD_WIDTH : positive := SCOPE_WIDTH / PWM_PERIODS;
  constant PWM_TOP : natural := 496;
  constant PWM_HIGH : natural := PWM_TOP + (128 * 17 + 25) / 50;
  constant PWM_BOTTOM : natural := 624;
end package;
