create_clock -name clock_50 -period 20.000 [get_ports CLOCK_50]
derive_pll_clocks
derive_clock_uncertainty
# PS/2 is asynchronous; only the first synchronizer stages are excluded.
set_false_path -from [get_ports {PS2_CLK PS2_DAT}] -to [get_registers {*rx*|cs[0] *rx*|ds[0]}]
# Reset crosses into the pixel domain through two flip-flops. Only its first
# capture is asynchronous; the second stage remains normally timed.
set_false_path -to [get_registers {pixel_rst_sync[0]}]
# RGB/sync are registered and captured by ADV7123 on the opposite pixel-clock edge.
create_generated_clock -name vga_out -source [get_pins {pll|pll|auto_generated|generic_pll1~PLL_OUTPUT_COUNTER|divclk}] -invert [get_ports VGA_CLK]
set_output_delay -clock vga_out -max 2.0 [get_ports {VGA_R[*] VGA_G[*] VGA_B[*] VGA_HS VGA_VS VGA_BLANK_N VGA_SYNC_N}]
set_output_delay -clock vga_out -min 0.0 [get_ports {VGA_R[*] VGA_G[*] VGA_B[*] VGA_HS VGA_VS VGA_BLANK_N VGA_SYNC_N}]
# The renderer changes row/column only on render_phase=2, and captures the
# corresponding screen_data on the NEXT phase=2, three cycles later. Pauses
# restart phase at zero and only lengthen this interval. Other live inputs
# (CPU snapshot, RAM data, focus...) remain single-cycle paths.
set_multicycle_path -setup -end 3 -from [get_registers {*console*|render_col[*] *console*|render_row[*]}] -to [get_registers {*console*|screen_data[*]}]
set_multicycle_path -hold -end 2 -from [get_registers {*console*|render_col[*] *console*|render_row[*]}] -to [get_registers {*console*|screen_data[*]}]
# args_scan writes the final operand character at arg_index=128. At 129 it
# only changes the state. Only the following encode_instruction edge can
# capture these operand registers into expression. Directives load expression
# from parsed.args instead, outside this exception.
set operand_text [get_registers {*assembler|left_text[*][*] *assembler|right_text[*][*]}]
set operand_expression [get_registers {*assembler|expression[*][*]}]
set_multicycle_path -setup -end 2 -from $operand_text -to $operand_expression
set_multicycle_path -hold -end 1 -from $operand_text -to $operand_expression

# The plot uses a double-buffer handshake. Only the synchronizer inputs and
# the stable metadata bundled with that handshake are asynchronous paths.
set_false_path -to [get_registers {*traces*|request_meta *traces*|ack_meta}]
set_false_path -from [get_registers {*traces*|pending_*}] -to [get_registers {*traces*|display_*}]
