
`timescale 1ns / 1ps

module main (
    inout [14:0] DDR_addr,
    inout [2:0] DDR_ba,
    inout DDR_cas_n,
    inout DDR_ck_n,
    inout DDR_ck_p,
    inout DDR_cke,
    inout DDR_cs_n,
    inout [3:0] DDR_dm,
    inout [31:0] DDR_dq,
    inout [3:0] DDR_dqs_n,
    inout [3:0] DDR_dqs_p,
    inout DDR_odt,
    inout DDR_ras_n,
    inout DDR_reset_n,
    inout DDR_we_n,

    inout FIXED_IO_ddr_vrn,
    inout FIXED_IO_ddr_vrp,
    inout [53:0] FIXED_IO_mio,
    inout FIXED_IO_ps_clk,
    inout FIXED_IO_ps_porb,
    inout FIXED_IO_ps_srstb,

    input wire eth_clk_125MHz,

    output wire led0_r,
    output wire led0_g,
    output wire led0_b,
    output wire led1_r,
    output wire led1_g,
    output wire led1_b
);

    wire clk_50MHz;
    wire axi_rst_n;
    
    wire [255:0] regs_in;
    wire [255:0] regs_out;
    
    wire run;
    wire aack;
    wire [31:0] atrials;
    wire [31:0] aover;
    
    // AXI register mapping
    assign regs_in[31:0]    = regs_out[31:0];
    assign regs_in[63:32]   = {31'b0, aack};
    assign regs_in[95:64]   = atrials;
    assign regs_in[127:96]  = aover;
    assign regs_in[255:128] = 128'b0;

    // Independent processing clock

    wire proc_clk;
    wire proc_rst_n;

    clk_wiz_0 clock_inst (
        .clk_in1(eth_clk_125MHz),
        .clk_out1(proc_clk)
    );

    reg [7:0] reset_count = 8'd0;

    always @(posedge proc_clk) begin
        if (!reset_count[7])
            reset_count <= reset_count + 1'b1;
    end

    assign proc_rst_n = reset_count[7];

    // RNG signals

    (* MARK_DEBUG = "TRUE" *)
    wire [31:0] rng_word;

    (* MARK_DEBUG = "TRUE" *)
    wire rng_valid;

    (* MARK_DEBUG = "TRUE" *)
    wire [31:0] trip_cnt;

    (* MARK_DEBUG = "TRUE" *)
    wire [31:0] lfsr_word;

    (* MARK_DEBUG = "TRUE" *)
    wire [31:0] trng_word;

    wire [31:0] trng_word_count;
    wire trng_valid;
    wire trng_busy;
    wire trng_error;

    // Pseudorandom number generator

    lfsr u_lfsr (
        .clk(proc_clk),
        .rst_n(proc_rst_n),
        .q(lfsr_word)
    );

    // True random number generator
    // Keep u_trng to match the original ro_trng.xdc

    ro_trng u_trng (
        .clk(proc_clk),
        .rst_n(proc_rst_n),
        .en(1'b1),
        .word(trng_word),
        .word_valid(trng_valid),
        .word_count(trng_word_count),
        .trip_count(trip_cnt),
        .busy(trng_busy),
        .error(trng_error)
    );

    // Combine LFSR and TRNG

    assign rng_word = lfsr_word ^ trng_word;
    assign rng_valid = trng_valid;

    // Monte Carlo Pi counters

    (* MARK_DEBUG = "TRUE" *)
    wire [31:0] trials;

    (* MARK_DEBUG = "TRUE" *)
    wire [31:0] over;

       mc_pi u_mc (
        .clk(proc_clk),
        .rst_n(proc_rst_n & run),
        .in_word(rng_word),
        .in_valid(rng_valid),
        .trials(trials),
        .over(over)
    );
    pi_cdc u_pi_cdc (
        .aclk(clk_50MHz),
        .clk(proc_clk),
        .arst_n(axi_rst_n),
    
        .arun(regs_out[0]),
        .areq(regs_out[1]),
    
        .trials(trials),
        .over(over),
    
        .run(run),
        .atrials(atrials),
        .aover(aover),
        .aack(aack)
    );

    // RGB LED 0

    assign led0_r = rng_word[0];
    assign led0_g = rng_word[1];
    assign led0_b = rng_valid;
    
    //RGB LED 1
    assign led1_r = trng_error;
    assign led1_g = regs_out[0];
    assign led1_b = aack;
    // Existing Zynq block design

    design_main design_main_inst (
        .DDR_addr(DDR_addr),
        .DDR_ba(DDR_ba),
        .DDR_cas_n(DDR_cas_n),
        .DDR_ck_n(DDR_ck_n),
        .DDR_ck_p(DDR_ck_p),
        .DDR_cke(DDR_cke),
        .DDR_cs_n(DDR_cs_n),
        .DDR_dm(DDR_dm),
        .DDR_dq(DDR_dq),
        .DDR_dqs_n(DDR_dqs_n),
        .DDR_dqs_p(DDR_dqs_p),
        .DDR_odt(DDR_odt),
        .DDR_ras_n(DDR_ras_n),
        .DDR_reset_n(DDR_reset_n),
        .DDR_we_n(DDR_we_n),

        .FIXED_IO_ddr_vrn(FIXED_IO_ddr_vrn),
        .FIXED_IO_ddr_vrp(FIXED_IO_ddr_vrp),
        .FIXED_IO_mio(FIXED_IO_mio),
        .FIXED_IO_ps_clk(FIXED_IO_ps_clk),
        .FIXED_IO_ps_porb(FIXED_IO_ps_porb),
        .FIXED_IO_ps_srstb(FIXED_IO_ps_srstb),

        .clk_50MHz(clk_50MHz),
        .axi_rst_n(axi_rst_n),
        .regs_out(regs_out),
        .regs_in(regs_in)
    );

endmodule
