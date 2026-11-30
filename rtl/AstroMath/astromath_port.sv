// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Jason Rowe

// The AstroCart math unit on the 7800 cartridge bus: $0420-$043F, for carts
// whose header bytes 59-61 are "ACM".
//
// The unit needs more clocks between a 6502 write and the next instruction's
// read than clk_sys has (divide 36, trig block about 85), so it runs on
// clk_vid (4 x clk_sys, same PLL, crossings fully timed). Every signal that
// crosses is a register on its own side; events cross as toggles.
//
//   write  taken at pclk0, like every other register in the slot
//   read   SALLY takes the byte at the pclk1 that ends phase 2. A halt can
//          fall between that cycle's pclk0 and its pclk1, with the same read
//          finishing after DMA. The random generator therefore steps at
//          pclk1, and only while SALLY owns the bus: exactly once per read.
module astromath_port
(
	input  logic        clk_sys,
	input  logic        clk_vid,
	input  logic        reset,
	input  logic        pclk0,
	input  logic        pclk1,
	input  logic        cpu_owns_bus,
	input  logic        cs,
	input  logic        rw,
	input  logic  [4:0] addr,
	input  logic  [7:0] din,
	output logic  [7:0] dout
);

logic       wr_tog = 1'b0, rd_tog = 1'b0;
logic [4:0] wr_addr;
logic [3:0] rd_addr;
logic [7:0] wr_data, rdata;

always_ff @(posedge clk_sys) begin
	if (cs && ~rw && pclk0) begin
		wr_tog  <= ~wr_tog;
		wr_addr <= addr;
		wr_data <= din;
	end
	if (cs && rw && pclk1 && cpu_owns_bus) begin
		rd_tog  <= ~rd_tog;
		rd_addr <= addr[3:0];
	end
	dout <= rdata;
end

logic       wr_seen = 1'b0, rd_seen = 1'b0, we = 1'b0, rd_evt = 1'b0, rst_n = 1'b0;
logic [4:0] wa;
logic [3:0] ra;
logic [7:0] wd;

always_ff @(posedge clk_vid) begin
	rst_n   <= ~reset;
	wr_seen <= wr_tog;
	rd_seen <= rd_tog;
	we      <= wr_tog ^ wr_seen;
	rd_evt  <= rd_tog ^ rd_seen;
	wa      <= wr_addr;
	wd      <= wr_data;
	ra      <= rd_addr;
end

// $0420-$042F has no register with a read side effect, and the unit's event
// address has no bit to say which half it is in: pass only the upper half.
logic rd_hi, rd_hi_v;
always_ff @(posedge clk_sys) if (cs && rw && pclk1 && cpu_owns_bus) rd_hi <= addr[4];
always_ff @(posedge clk_vid) rd_hi_v <= rd_hi;

astromath unit
(
	.clk       (clk_vid),
	.rst_n     (rst_n),
	.we        (we),
	.waddr     (wa),
	.wdata     (wd),
	.rd_evt    (rd_evt && rd_hi_v),
	.raddr_evt (ra),
	.raddr     (addr),
	.rdata     (rdata)
);

endmodule
