onerror {quit -code 1}
if {![file exists work]} {vlib work}

vcom -2008 hall_ltc2308.vhd microsex_decode_pkg.vhd microsex_pkg.vhd microsex_core.vhd text_pkg.vhd assembler_table_pkg.vhd expression_eval.vhd line_parser.vhd source_assembler.vhd source_editor.vhd key_fifo.vhd keyboard_ascii.vhd ui_assets_pkg.vhd vga_timing.vhd scope_pkg.vhd rig_diagram.vhd scope_plot.vhd text_video.vhd peripheral_bus.vhd microastra_console.vhd pruebas/pid_j15_tb.vhd
foreach {program pid} {09_pd_captura_j15.asm false 10_pid_captura_j15.asm true} {
  vsim -c work.pid_j15_tb -gPROGRAM_NAME=$program -gIS_PID=$pid -onfinish stop
  onbreak {quit -code 1}
  run 800 ms
  if {![string equal -nocase [examine sim:/pid_j15_tb/test_pass] true]} {quit -code 1}
  quit -sim
}
quit -code 0
