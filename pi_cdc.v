`timescale 1ns / 1ps

module pi_cdc(
    input wire aclk,
    input wire clk,
    input wire arst_n,
    input wire arun,
    input wire areq,

    input wire [31:0] trials,
    input wire [31:0] over,

    output wire run,
    output reg [31:0] atrials,
    output reg [31:0] aover,
    output reg aack
);

    // ---------------------------------------------
    // Synchronize reset into the pi clock domain
    // ---------------------------------------------

    (* ASYNC_REG = "TRUE" *)
    reg [1:0] reset_sync;

    always @(posedge clk or negedge arst_n) begin
        if (!arst_n)
            reset_sync <= 2'b00;
        else
            reset_sync <= {reset_sync[0], 1'b1};
    end

    wire pi_rst_n;

    assign pi_rst_n = reset_sync[1];

    // ---------------------------------------------
    // Run control
    // Asynchronous assertion, synchronous release
    // ---------------------------------------------

      (* ASYNC_REG = "TRUE" *)
    reg [1:0] run_sync;
    
    always @(posedge clk or negedge pi_rst_n) begin
        if (!pi_rst_n)
            run_sync <= 2'b00;
        else
            run_sync <= {run_sync[0], arun};
    end
    
    assign run = run_sync[1];

    // ---------------------------------------------
    // Synchronize request into the pi clock domain
    // ---------------------------------------------

    (* ASYNC_REG = "TRUE" *)
    reg [1:0] req_sync;

    always @(posedge clk or negedge pi_rst_n) begin
        if (!pi_rst_n)
            req_sync <= 2'b00;
        else
            req_sync <= {req_sync[0], areq};
    end

    // ---------------------------------------------
    // Capture both counters on the same clock edge
    // ---------------------------------------------

    reg [31:0] snapshot_trials;
    reg [31:0] snapshot_over;
    reg snapshot_ack;

    always @(posedge clk or negedge pi_rst_n) begin
        if (!pi_rst_n) begin
            snapshot_trials <= 32'd0;
            snapshot_over   <= 32'd0;
            snapshot_ack    <= 1'b0;
        end
        else begin
            if (req_sync[1] != snapshot_ack) begin
                snapshot_trials <= trials;
                snapshot_over   <= over;
                snapshot_ack    <= req_sync[1];
            end
        end
    end

    // ---------------------------------------------
    // Synchronize acknowledgment into AXI domain
    // ---------------------------------------------

    (* ASYNC_REG = "TRUE" *)
    reg [1:0] ack_sync;

    always @(posedge aclk or negedge arst_n) begin
        if (!arst_n)
            ack_sync <= 2'b00;
        else
            ack_sync <= {ack_sync[0], snapshot_ack};
    end

    // ---------------------------------------------
    // Transfer stable snapshot into AXI registers
    // ---------------------------------------------

    reg ack_pending;

    always @(posedge aclk or negedge arst_n) begin
        if (!arst_n) begin
            atrials     <= 32'd0;
            aover       <= 32'd0;
            aack        <= 1'b0;
            ack_pending <= 1'b0;
        end
        else begin
            if (ack_pending) begin
                aack <= ack_sync[1];
                ack_pending <= 1'b0;
            end
            else if (ack_sync[1] != aack) begin
                atrials <= snapshot_trials;
                aover   <= snapshot_over;
                ack_pending <= 1'b1;
            end
        end
    end

endmodule