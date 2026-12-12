library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library altera_mf;
use altera_mf.altera_mf_components.all;

-- AS15 is written and verified by the PC before it publishes a command in CM15.
-- Address zero of CM15 is A5150000 + (line count - 1), or zero when idle.
entity jtag_import is
  port(clk: in std_logic; address: in unsigned(16 downto 0);
       data: out std_logic_vector(7 downto 0); request: out std_logic;
       last_row: out unsigned(9 downto 0); accepted: in std_logic);
end;
architecture rtl of jtag_import is
  signal command:std_logic_vector(31 downto 0);
begin
  staging:altsyncram generic map(
    intended_device_family=>"Cyclone V", operation_mode=>"ROM",
    width_a=>8,widthad_a=>17,numwords_a=>131072,outdata_reg_a=>"UNREGISTERED",init_file=>"staging.mif",
    lpm_hint=>"ENABLE_RUNTIME_MOD=YES,INSTANCE_NAME=AS15")
    port map(clock0=>clk,address_a=>std_logic_vector(address),q_a=>data);
  mailbox:altsyncram generic map(
    intended_device_family=>"Cyclone V",operation_mode=>"SINGLE_PORT",
    width_a=>32,widthad_a=>1,numwords_a=>2,outdata_reg_a=>"UNREGISTERED",
    power_up_uninitialized=>"FALSE",lpm_hint=>"ENABLE_RUNTIME_MOD=YES,INSTANCE_NAME=CM15")
    port map(clock0=>clk,address_a=>"0",wren_a=>accepted,data_a=>(others=>'0'),q_a=>command);
  request<='1' when command(31 downto 16)=x"A515" and command(15 downto 10)="000000" else '0';
  last_row<=unsigned(command(9 downto 0));
end;
