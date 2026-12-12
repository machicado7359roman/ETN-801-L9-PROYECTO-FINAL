onerror {quit -code 1}
if {![file exists work]} {vlib work}

vcom -2008 hall_ltc2308.vhd microsex_decode_pkg.vhd microsex_pkg.vhd microsex_core.vhd text_pkg.vhd assembler_table_pkg.vhd expression_eval.vhd line_parser.vhd source_assembler.vhd source_editor.vhd key_fifo.vhd keyboard_ascii.vhd ui_assets_pkg.vhd vga_timing.vhd scope_pkg.vhd rig_diagram.vhd scope_plot.vhd text_video.vhd peripheral_bus.vhd microastra_console.vhd pruebas/hall_tb.vhd
foreach variant {{"02_hall_p_suave.asm" 95 104 true} {"03_hall_p_mayor.asm" 92 108 true} {"01_pwm_manual_fino.asm" 100 100 false}} {
  foreach {filename low high proportional} $variant {break}
  vsim -c work.hall_tb -gPROGRAM_NAME=$filename -gLOWER_US=$low -gUPPER_US=$high -gPROPORTIONAL=$proportional -onfinish stop
  onbreak {quit -code 1}
  run 80 ms
  if {![string equal -nocase [examine sim:/hall_tb/test_pass] true]} {quit -code 1}
  quit -sim
}
vsim -c work.hall_tb -gPROGRAM_NAME=04_pwm_teclado.asm -gKEYBOARD_PWM=true -onfinish stop
onbreak {quit -code 1}
run 100 ms
if {![string equal -nocase [examine sim:/hall_tb/test_pass] true]} {quit -code 1}
quit -code 0
