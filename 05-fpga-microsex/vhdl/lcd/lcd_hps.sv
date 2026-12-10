// The ROM and the Microsex snapshot occupy separate regions behind HPS2FPGA.
// The ARM uses internal OCRAM for its stack. Fabric accesses are reads.
module lcd_hps(output reg [3:0] progress = 4'h8, input clk, input reset, input [95:0] live,
    output HPS_LCM_SPIM_CLK, output HPS_LCM_SPIM_SS, output HPS_LCM_SPIM_MOSI,
    input HPS_LCM_SPIM_MISO, inout HPS_LCM_RST_N, HPS_LCM_D_C, HPS_LCM_BK);

// Request one HPS cold reset once the configured FPGA clock is running.
reg [17:0] startup = 0;
always @(posedge clk) if (!(&startup)) startup <= startup + 1'b1;
wire hps_cold_n = startup[17:16] != 2'b01;
wire hps_reset_n;
cyclonev_hps_interface_clocks_resets clocks_resets(
    .f2h_pending_rst_ack(1'b1), .f2h_warm_rst_req_n(1'b1),
    .f2h_cold_rst_req_n(hps_cold_n), .f2h_dbg_rst_req_n(1'b1), .h2f_rst_n(hps_reset_n));
cyclonev_hps_interface_boot_from_fpga boot_from_fpga(
    .boot_from_fpga_ready(1'b1), .boot_from_fpga_on_failure(1'b1),
    .bsel_en(1'b1), .bsel(3'd1), .csel_en(1'b0), .csel(2'd0));

wire [29:0] araddr;
wire [11:0] arid;
wire [3:0] arlen;
wire [2:0] arsize;
wire [1:0] arburst;
wire arvalid, rready;
reg [11:0] id;
reg [29:0] addr, stride, wrap_mask;
reg [1:0] burst;
reg [3:0] remaining;
reg [1:0] state = 0;
reg [95:0] sample;
reg [31:0] monitor_word;
wire [31:0] instruction;
wire [29:0] first_stride = 30'd1 << arsize;
wire [29:0] incremented = addr + stride;
always @(posedge clk) begin
    if (reset) state <= 0;
    else case (state)
        0: if (arvalid) begin
            addr <= araddr; id <= arid; remaining <= arlen;
            stride <= first_stride; burst <= arburst;
            wrap_mask <= (({26'd0,arlen} + 30'd1) << arsize) - 1'b1;
            state <= 1;
        end
        1: begin
            if (addr[29:4] == (30'h10100 >> 4) || addr == 30'h10110)
                progress <= addr[5:2];
            case (addr[3:2])
                0: begin monitor_word <= live[95:64]; if(addr[16]) sample <= live; end
                1: monitor_word <= sample[63:32];
                default: monitor_word <= sample[31:0];
            endcase
            state <= 2;
        end
        2: if (rready) begin
            if (remaining == 0) state <= 0;
            else begin
                remaining <= remaining - 1'b1;
                if (burst == 1) addr <= incremented;
                if (burst == 2) addr <= (addr & ~wrap_mask) | (incremented & wrap_mask);
                state <= 1;
            end
        end
    endcase
end
altsyncram #(.operation_mode("ROM"), .width_a(32), .widthad_a(12), .numwords_a(4096),
    .outdata_reg_a("UNREGISTERED"), .init_file("lcd/firmware.mif"),
    .intended_device_family("Cyclone V")) rom(.clock0(clk), .address_a(addr[13:2]), .q_a(instruction));
cyclonev_hps_interface_hps2fpga hps2fpga(
    .clk(clk), .port_size_config(2'b00), .araddr(araddr), .arid(arid),
    .arlen(arlen), .arsize(arsize), .arburst(arburst), .arvalid(arvalid),
    .arready(state == 0 && !reset), .rvalid(state == 2),
    .rready(rready), .rid(id), .rresp(2'b00), .rlast(remaining == 0),
    .rdata(addr[16] ? monitor_word : instruction),
    .awready(1'b0), .wready(1'b0), .bvalid(1'b0), .bid(12'd0), .bresp(2'd0));
lcd_io_border border(.HPS_LCM_SPIM_CLK(HPS_LCM_SPIM_CLK), .HPS_LCM_SPIM_SS(HPS_LCM_SPIM_SS), .HPS_LCM_SPIM_MOSI(HPS_LCM_SPIM_MOSI), .HPS_LCM_SPIM_MISO(HPS_LCM_SPIM_MISO), .HPS_LCM_RST_N(HPS_LCM_RST_N), .HPS_LCM_D_C(HPS_LCM_D_C), .HPS_LCM_BK(HPS_LCM_BK));
endmodule

module lcd_io_border(output [0:0] HPS_LCM_SPIM_CLK,HPS_LCM_SPIM_SS,HPS_LCM_SPIM_MOSI, input [0:0] HPS_LCM_SPIM_MISO, inout [0:0] HPS_LCM_RST_N,HPS_LCM_D_C,HPS_LCM_BK);
wire mosi, mosi_enable;
assign HPS_LCM_SPIM_MOSI = mosi_enable ? mosi : 1'bz;
cyclonev_hps_peripheral_spi_master spim0_inst(.SPI_MASTER_RXD(HPS_LCM_SPIM_MISO),
    .SPI_MASTER_TXD(mosi), .SPI_MASTER_SSI_OE_N(mosi_enable),
    .SPI_MASTER_SCLK(HPS_LCM_SPIM_CLK), .SPI_MASTER_SS_0_N(HPS_LCM_SPIM_SS));
wire [28:0] gpio_out, gpio_enable;
wire [28:0] gpio_input;
assign gpio_input[8] = HPS_LCM_BK;
assign gpio_input[12] = HPS_LCM_D_C;
assign gpio_input[15] = HPS_LCM_RST_N;
assign HPS_LCM_BK = gpio_enable[8] ? gpio_out[8] : 1'bz;
assign HPS_LCM_D_C = gpio_enable[12] ? gpio_out[12] : 1'bz;
assign HPS_LCM_RST_N = gpio_enable[15] ? gpio_out[15] : 1'bz;
cyclonev_hps_peripheral_gpio gpio_inst(.GPIO1_PORTA_I(gpio_input),
    .GPIO1_PORTA_O(gpio_out), .GPIO1_PORTA_OE(gpio_enable));
endmodule
