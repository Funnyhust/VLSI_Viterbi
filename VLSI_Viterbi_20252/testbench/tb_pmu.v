// tb_pmu.v — Testbench cho Path Metric Unit (New naming convention)
// PMU mới chỉ là Pure Storage (không có RAM/dec_bits history)
`timescale 1ns / 1ps
`include "../design/pmu.v"

module tb_pmu;

    parameter CLK_PERIOD = 10;

    reg       clk, rst_n;
    reg       PISO_valid_serial;
    reg [7:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3;

    wire [7:0] PMU_pm_s0, PMU_pm_s1, PMU_pm_s2, PMU_pm_s3;

    integer error_count = 0;

    // DUT
    pmu dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .PISO_valid_serial(PISO_valid_serial),
        .ACSU_pm_s0       (ACSU_pm_s0),
        .ACSU_pm_s1       (ACSU_pm_s1),
        .ACSU_pm_s2       (ACSU_pm_s2),
        .ACSU_pm_s3       (ACSU_pm_s3),
        .PMU_pm_s0        (PMU_pm_s0),
        .PMU_pm_s1        (PMU_pm_s1),
        .PMU_pm_s2        (PMU_pm_s2),
        .PMU_pm_s3        (PMU_pm_s3)
    );

    always #(CLK_PERIOD/2) clk = ~clk;

    task check_pm;
        input [7:0] exp0, exp1, exp2, exp3;
        input [8*30-1:0] msg;
        begin
            if (PMU_pm_s0 == exp0 && PMU_pm_s1 == exp1 &&
                PMU_pm_s2 == exp2 && PMU_pm_s3 == exp3) begin
                $display("PASS: %0s", msg);
            end else begin
                $display("FAIL: %0s — Got {%0d,%0d,%0d,%0d} Exp {%0d,%0d,%0d,%0d}",
                    msg, PMU_pm_s0, PMU_pm_s1, PMU_pm_s2, PMU_pm_s3,
                    exp0, exp1, exp2, exp3);
                error_count = error_count + 1;
            end
        end
    endtask

    initial begin
        clk = 0; rst_n = 0;
        PISO_valid_serial = 0;
        ACSU_pm_s0 = 0; ACSU_pm_s1 = 0; ACSU_pm_s2 = 0; ACSU_pm_s3 = 0;

        $display("--- PMU Test Start ---");

        // Test 1: Reset values
        #(2*CLK_PERIOD);
        rst_n = 1;
        #(CLK_PERIOD);
        check_pm(0, 255, 255, 255, "Reset: S0=0, S1-S3=255");

        // Test 2: Update with valid=1
        ACSU_pm_s0 = 8'd10; ACSU_pm_s1 = 8'd20;
        ACSU_pm_s2 = 8'd30; ACSU_pm_s3 = 8'd40;
        PISO_valid_serial = 1;
        #(CLK_PERIOD);
        PISO_valid_serial = 0;
        #(CLK_PERIOD/2);
        check_pm(10, 20, 30, 40, "Update with valid=1");

        // Test 3: No update without valid
        ACSU_pm_s0 = 8'd99; ACSU_pm_s1 = 8'd99;
        ACSU_pm_s2 = 8'd99; ACSU_pm_s3 = 8'd99;
        #(2*CLK_PERIOD);
        check_pm(10, 20, 30, 40, "No update when valid=0");

        // Test 4: Multiple updates
        PISO_valid_serial = 1;
        ACSU_pm_s0 = 8'd100; ACSU_pm_s1 = 8'd200;
        ACSU_pm_s2 = 8'd50;  ACSU_pm_s3 = 8'd150;
        #(CLK_PERIOD);
        ACSU_pm_s0 = 8'd5;   ACSU_pm_s1 = 8'd15;
        ACSU_pm_s2 = 8'd25;  ACSU_pm_s3 = 8'd35;
        #(CLK_PERIOD);
        PISO_valid_serial = 0;
        #(CLK_PERIOD/2);
        check_pm(5, 15, 25, 35, "Second consecutive update");

        // Test 5: Reset mid-operation
        rst_n = 0;
        #(CLK_PERIOD);
        rst_n = 1;
        #(CLK_PERIOD);
        check_pm(0, 255, 255, 255, "Mid-operation reset");

        $display("--- PMU Test Done: %0d errors ---", error_count);
        $finish;
    end

endmodule
