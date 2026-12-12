onerror {quit -code 1}
if {![file exists work]} {vlib work}
vcom -2008 ui_assets_pkg.vhd vga_timing.vhd scope_pkg.vhd rig_diagram.vhd scope_plot.vhd text_video.vhd pruebas/video_tb.vhd
vsim -c work.video_tb
onbreak {quit -code 1}
run 35 ms
if {![string equal -nocase [examine sim:/video_tb/test_pass] true]} {quit -code 1}
quit -sim
vsim -c work.video_tb -gLABELS=calibracion_teclado.hex -gCAPTURE=vga_calibracion.hex -gCALIBRATION=true
onbreak {quit -code 1}
run 35 ms
if {![string equal -nocase [examine sim:/video_tb/test_pass] true]} {quit -code 1}
if {[file exists pruebas/replay_detalle.hex]} {
  quit -sim
  vsim -c work.video_tb -gLABELS=pruebas/replay_detalle.hex -gCAPTURE=vga_detalle.hex -gZOOM_LEVEL=4
  onbreak {quit -code 1}
  run 35 ms
  if {![string equal -nocase [examine sim:/video_tb/test_pass] true]} {quit -code 1}
}
quit -code 0
