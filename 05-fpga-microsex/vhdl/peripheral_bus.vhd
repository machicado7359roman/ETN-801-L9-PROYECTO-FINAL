library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.microsex_pkg.all;

-- At 50 MHz each digital phase lasts 5 ms for the external level converters.
entity peripheral_bus is
  generic (SETTLE_CYCLES : positive := 250000; ADC_CYCLES : positive := 250000);
  port (clk, reset, request, writing : in std_logic;
        slot : in unsigned(2 downto 0); payload : in byte_t;
        ready : out std_logic; result : out byte_t;
        address : out word_t; pins_in : in byte_t; pins_out : out byte_t;
        drive, rd, wr, peripheral, adc_clock, start_ale : out std_logic;
        history : out unsigned(47 downto 0); seen : out unsigned(5 downto 0);
        progress : out natural range 0 to 21);
end;

architecture rtl of peripheral_bus is
  type phase_t is (idle, setup, strobe, hold_data, acknowledge);
  signal phase : phase_t := idle;
  signal channel : natural range 0 to 5 := 0;
  type addresses_t is array(0 to 5) of word_t;
  constant ports : addresses_t := (x"0000",x"8000",x"4000",x"C000",x"2000",x"A000");
  signal ticks : natural range 0 to ADC_CYCLES + SETTLE_CYCLES := 0;
  signal clk_div : natural range 0 to 49 := 0;
  -- At 50 MHz allow 100 us for the external address decoder before ALE,
  -- then pulse START/ALE for 100 us. Leave the remaining time for conversion.
  constant select_delay : positive := 5000;
  constant start_width : positive := 5000;
  signal input_meta, input_sync : byte_t;
  signal elapsed : natural range 0 to 4999999 := 0;
  signal reg_progress:natural range 0 to 21;
  signal reg_drive:std_logic;
  signal reg_adc_clock:std_logic;
  signal reg_pins_out:byte_t;
begin
  progress<=reg_progress;
  drive<=reg_drive;
  adc_clock<=reg_adc_clock;
  pins_out<=reg_pins_out;
  ready <= '1' when phase=acknowledge else '0';
  process(clk)
  begin
    if rising_edge(clk) then
      input_meta <= pins_in;
      input_sync <= input_meta;
      if reset='1' then
        clk_div<=0; reg_adc_clock<='0'; start_ale<='0';
        phase<=idle; reg_drive<='0'; peripheral<='0'; rd<='0'; wr<='0';
        address<=x"0000"; reg_pins_out<=x"00"; result<=x"00";
        seen<=(others=>'0'); history<=(others=>'0'); reg_progress<=0; elapsed<=0;
      else
        if clk_div=49 then clk_div<=0; reg_adc_clock<=not reg_adc_clock;
        else clk_div<=clk_div+1; end if;
        case phase is
          when idle =>
            if request='1' then
              channel<=to_integer(slot); address<=ports(to_integer(slot));
              reg_pins_out<=payload; result<=x"00"; reg_progress<=0; elapsed<=0;
              if ((slot=2 or slot=3) and writing='1') or
                 ((slot/=2 and slot/=3) and writing='0') then
                reg_drive<=writing; peripheral<='1'; ticks<=SETTLE_CYCLES-1; phase<=setup;
              else
                phase<=acknowledge; -- unsupported direction has no pin activity
              end if;
            end if;
          when setup =>
            if ticks=0 then
              wr<=reg_drive; rd<=not reg_drive; phase<=strobe;
              if channel>=4 then ticks<=ADC_CYCLES-1; else ticks<=SETTLE_CYCLES-1; end if;
            else ticks<=ticks-1; end if;
          when strobe =>
            if channel>=4 then
              if ticks=ADC_CYCLES-1-select_delay then start_ale<='1';end if;
              if ticks=ADC_CYCLES-1-select_delay-start_width then start_ale<='0';end if;
            end if;
            if ticks=0 then
              if reg_drive='1' then history(8*channel+7 downto 8*channel)<=reg_pins_out;
              else history(8*channel+7 downto 8*channel)<=input_sync; result<=input_sync; end if;
              seen(channel)<='1'; rd<='0'; wr<='0'; ticks<=SETTLE_CYCLES-1; phase<=hold_data;
            else ticks<=ticks-1; end if;
          when hold_data =>
            if ticks=0 then reg_drive<='0'; peripheral<='0'; phase<=acknowledge;
            else ticks<=ticks-1; end if;
          when acknowledge => phase<=idle;
        end case;
      end if;
    end if;
  end process;
end;
