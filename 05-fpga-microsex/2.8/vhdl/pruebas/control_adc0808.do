onerror {quit -code 1}
if {![file exists work]} {vlib work}

vcom -2008 hall_ltc2308.vhd microsex_decode_pkg.vhd microsex_pkg.vhd microsex_core.vhd text_pkg.vhd assembler_table_pkg.vhd expression_eval.vhd line_parser.vhd source_assembler.vhd source_editor.vhd key_fifo.vhd keyboard_ascii.vhd ui_assets_pkg.vhd vga_timing.vhd scope_pkg.vhd rig_diagram.vhd scope_plot.vhd text_video.vhd peripheral_bus.vhd microastra_console.vhd pruebas/control_adc0808_tb.vhd
foreach {program pid p_control} {
  07_p_captura_adc0808.asm false true
  09_pd_captura_adc0808.asm false false
  10_pid_captura_adc0808.asm true false
} {
  vsim -c work.control_adc0808_tb -gPROGRAM_NAME=$program -gIS_PID=$pid -gIS_P=$p_control -onfinish stop
  onbreak {quit -code 1}
  run 95 ms
  if {![string equal -nocase [examine sim:/control_adc0808_tb/test_pass] true]} {quit -code 1}
  quit -sim
}
quit -code 0
