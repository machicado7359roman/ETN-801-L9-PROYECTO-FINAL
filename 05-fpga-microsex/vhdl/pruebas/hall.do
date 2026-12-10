onerror {quit -code 1}
if {![file exists work]} {vlib work}

vcom -2008 hall_ltc2308.vhd microsex_decode_pkg.vhd microsex_pkg.vhd microsex_core.vhd text_pkg.vhd assembler_table_pkg.vhd expression_eval.vhd line_parser.vhd source_assembler.vhd source_editor.vhd key_fifo.vhd keyboard_ascii.vhd ui_assets_pkg.vhd vga_timing.vhd text_video.vhd peripheral_bus.vhd microastra_console.vhd pruebas/hall_tb.vhd
vsim -c work.hall_tb
onbreak {quit -code 1}
run -all
quit -code 0

