`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/27/2026 06:23:34 PM
// Design Name: 
// Module Name: tb_pi_cdc
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module tb_pi_cdc;

    // Independent clocks
    reg aclk = 0;
    reg clk = 0;

    always #7 aclk = ~aclk;
    always #10 clk = ~clk;

    // AXI control signals
    reg arst_n = 0;
    reg arun = 0;
    reg areq = 0;

    // Behavioral Monte Carlo counters
    reg [31:0] trials = 0;
    reg [31:0] over = 0;

    // CDC outputs
    wire run;
    wire [31:0] atrials;
    wire [31:0] aover;
    wire aack;

    // Testbench bookkeeping
    integer errors = 0;
    integer snapshots = 0;
    integer i;

    reg [31:0] previous_trials = 0;
    reg [31:0] held_trials;
    reg [31:0] held_over;

    // Device under test
    pi_cdc dut (
        .aclk(aclk),
        .clk(clk),
        .arst_n(arst_n),
        .arun(arun),
        .areq(areq),
        .trials(trials),
        .over(over),
        .run(run),
        .atrials(atrials),
        .aover(aover),
        .aack(aack)
    );

    // ---------------------------------------------
    // Behavioral Monte Carlo model
    // ---------------------------------------------

    always @(posedge clk) begin
        if (!run) begin
            trials <= 32'd0;
            over   <= 32'd0;
        end
        else begin
            trials <= trials + 32'd1;
            over   <= ~(trials + 32'd1);
        end
    end

    // ---------------------------------------------
    // Request and verify a snapshot
    // ---------------------------------------------

    task request_snapshot;

        input expect_running;
        integer wait_cycles;

        begin

            @(negedge aclk);

            // Toggle the request
            areq = ~areq;

            wait_cycles = 0;

            // Wait for acknowledgment
            while ((aack !== areq) &&
                   (wait_cycles < 100)) begin

                @(posedge aclk);
                #1;

                wait_cycles = wait_cycles + 1;
            end

            if (aack !== areq) begin

                $display("FAIL: acknowledgment timeout");
                errors = errors + 1;

            end
            else begin

                snapshots = snapshots + 1;

                $display(
                    "SNAPSHOT %0d: trials=%h over=%h req=%b ack=%b",
                    snapshots,
                    atrials,
                    aover,
                    areq,
                    aack
                );

                if (expect_running) begin

                    // Check for torn counter pairs
                    if (aover !== ~atrials) begin

                        $display("FAIL: torn snapshot");
                        errors = errors + 1;

                    end

                    // Check increasing trial counts
                    if (atrials <= previous_trials ||
                        (^atrials === 1'bx)) begin

                        $display("FAIL: trials did not increase");
                        errors = errors + 1;

                    end

                    previous_trials = atrials;

                end
                else begin

                    // Stopped counters must be zero
                    if (atrials !== 32'd0 ||
                        aover !== 32'd0) begin

                        $display("FAIL: stopped snapshot not zero");
                        errors = errors + 1;

                    end
                end

                // Check snapshot stability
                held_trials = atrials;
                held_over   = aover;

                repeat (5) begin

                    @(posedge aclk);
                    #1;

                    if (atrials !== held_trials ||
                        aover !== held_over ||
                        aack !== areq) begin

                        $display(
                            "FAIL: snapshot changed without request"
                        );

                        errors = errors + 1;

                    end
                end
            end
        end
    endtask

    // ---------------------------------------------
    // Verify counters are held in reset
    // ---------------------------------------------

    task check_stopped;

        begin

            repeat (8) begin

                @(posedge clk);
                #1;

                if (run !== 1'b0 ||
                    trials !== 32'd0 ||
                    over !== 32'd0) begin

                    $display(
                        "FAIL: counters not held in reset"
                    );

                    errors = errors + 1;

                end
            end
        end
    endtask

    // ---------------------------------------------
    // Main simulation
    // ---------------------------------------------

    initial begin

        $display("Starting pi_cdc simulation");

        // Initial PS reset
        repeat (5) @(negedge aclk);

        check_stopped;

        // Release PS reset while arun remains low
        @(negedge aclk);
        arst_n = 1'b1;

        check_stopped;

        $display("Completed initial reset checks");

        // -----------------------------------------
        // Start Monte Carlo
        // -----------------------------------------

        @(negedge aclk);
        arun = 1'b1;

        repeat (10) @(posedge clk);

        previous_trials = 0;

        // Take snapshots at varying intervals
        for (i = 0; i < 20; i = i + 1) begin

            repeat ((i % 7) + 1) @(negedge aclk);

            request_snapshot(1'b1);

        end

        // -----------------------------------------
        // Test arun = 0
        // -----------------------------------------

        $display("Testing arun = 0");

        @(negedge aclk);
        arun = 1'b0;

        check_stopped;

        // Request a snapshot while stopped
        request_snapshot(1'b0);

        $display("Completed arun reset checks");

        // -----------------------------------------
        // Restart Monte Carlo
        // -----------------------------------------

        @(negedge aclk);
        arun = 1'b1;

        previous_trials = 0;

        repeat (10) @(posedge clk);

        for (i = 0; i < 10; i = i + 1) begin

            repeat ((i % 5) + 1) @(negedge aclk);

            request_snapshot(1'b1);

        end

        // -----------------------------------------
        // Test PS reset while arun remains high
        // -----------------------------------------

        $display("Testing arst_n = 0");

        @(negedge aclk);
        arst_n = 1'b0;
        areq = 1'b0;

        check_stopped;

        if (atrials !== 32'd0 ||
            aover !== 32'd0 ||
            aack !== 1'b0) begin

            $display("FAIL: AXI outputs not reset");
            errors = errors + 1;

        end

        $display("Completed PS reset checks");

        // -----------------------------------------
        // Release PS reset and verify restart
        // -----------------------------------------

        @(negedge aclk);
        arst_n = 1'b1;

        previous_trials = 0;

        repeat (10) @(posedge clk);

        for (i = 0; i < 10; i = i + 1) begin

            repeat ((i % 3) + 1) @(negedge aclk);

            request_snapshot(1'b1);

        end

        // -----------------------------------------
        // Final results
        // -----------------------------------------

        $display("");
        $display("========== FINAL RESULTS ==========");
        $display("Snapshots checked = %0d", snapshots);
        $display("Errors            = %0d", errors);

        if (errors == 0)
            $display("PASS: ALL CDC TESTS PASSED");
        else
            $display("FAIL: %0d errors detected", errors);

        $finish;

    end

    // Simulation timeout
    initial begin

        #1000000;

        $display("FAIL: simulation timeout");

        $finish;

    end

endmodule
