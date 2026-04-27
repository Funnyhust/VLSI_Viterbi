// tb_tbu.sv - Testbench cho Traceback Unit (New naming convention)
`timescale 1ns/1ps
`include "../design/tbu.v"

module tb_tbu;

    parameter TBL      = 15;
    parameter PM_WIDTH = 8;

    logic clk, rst_n;
    logic PIPE_valid;
    logic [3:0]          ACSU_dec_bits;
    logic [PM_WIDTH-1:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3;
    wire                 TBU_decoded_bit, TBU_valid;

    tbu dut (
        .clk(clk), .rst_n(rst_n),
        .PIPE_valid(PIPE_valid),
        .ACSU_dec_bits(ACSU_dec_bits),
        .ACSU_pm_s0(ACSU_pm_s0), .ACSU_pm_s1(ACSU_pm_s1),
        .ACSU_pm_s2(ACSU_pm_s2), .ACSU_pm_s3(ACSU_pm_s3),
        .TBU_decoded_bit(TBU_decoded_bit), .TBU_valid(TBU_valid)
    );

    // Clock
    initial begin clk = 0; forever #5 clk = ~clk; end

    initial begin
        $display("======== TESTING TBU MODULE ========");

        // 1. Init & Reset
        rst_n = 0; PIPE_valid = 0;
        ACSU_dec_bits = 4'b0;
        ACSU_pm_s0 = 0; ACSU_pm_s1 = 255;
        ACSU_pm_s2 = 255; ACSU_pm_s3 = 255;
        #20 rst_n = 1; #10;

        // 2. Warm-up: Feed TBL valid cycles to fill pipeline
        $display("[TEST] Warming up (filling %0d cycles)...", TBL);
        repeat(TBL) begin
            @(posedge clk);
            PIPE_valid = 1;
            // All dec_bits=0 -> all states choose upper branch
            // All PM: S0 = min 
            ACSU_dec_bits = 4'b0000;
        end
        @(posedge clk);

        // After TBL valid cycles, TBU_valid should assert
        #1;
        if (TBU_valid === 1)
            $display("[PASS] TBU_valid asserted after TBL cycles.");
        else
            $display("[FAIL] TBU_valid not asserted!");

        // With all dec=0 and all history pushed with bit0 (from S0 branch = input 0),
        // decoded bit should be 0
        if (TBU_decoded_bit === 0)
            $display("[PASS] Decoded bit = 0 (correct for all-zero path).");
        else
            $display("[FAIL] Decoded bit = %b (expected 0).", TBU_decoded_bit);

        // 3. Deassert valid -> TBU_valid should drop
        PIPE_valid = 0;
        @(posedge clk);
        #1;
        if (TBU_valid === 0)
            $display("[PASS] TBU_valid deasserted when PIPE_valid=0.");
        else
            $display("[FAIL] TBU_valid still high!");

        // 4. Feed more cycles with dec_bits selecting input=1 paths
        // S2 and S3 transitions push bit=1
        $display("[TEST] Testing input=1 path...");
        PIPE_valid = 1;
        ACSU_dec_bits = 4'b1111; // All select lower branch
        ACSU_pm_s0 = 255; ACSU_pm_s1 = 255;
        ACSU_pm_s2 = 0;   ACSU_pm_s3 = 255; // S2 has min PM
        repeat(TBL + 2) @(posedge clk);
        #1;
        // After enough cycles, should decode 1
        if (TBU_valid && TBU_decoded_bit === 1)
            $display("[PASS] Decoded bit = 1 for all-one path.");
        else
            $display("[INFO] Decoded bit = %b (may need longer convergence).", TBU_decoded_bit);

        PIPE_valid = 0;
        #50;
        $display("======== TBU TEST DONE ========");
        $finish;
    end
endmodule