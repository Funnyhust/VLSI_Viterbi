// tb_acsu.v - Testbench cho Add-Compare-Select Unit (New naming convention)
`timescale 1ns / 1ps
`include "../design/acsu.v"

module tb_acsu;

reg [1:0] BMU_bm_s0_s0, BMU_bm_s0_s2, BMU_bm_s1_s0, BMU_bm_s1_s2;
reg [1:0] BMU_bm_s2_s1, BMU_bm_s2_s3, BMU_bm_s3_s1, BMU_bm_s3_s3;
reg [7:0] PMU_pm_s0, PMU_pm_s1, PMU_pm_s2, PMU_pm_s3;

wire [3:0] ACSU_dec_bits;
wire [7:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3;

integer error_count = 0;

acsu uut (
    .BMU_bm_s0_s0(BMU_bm_s0_s0), .BMU_bm_s0_s2(BMU_bm_s0_s2),
    .BMU_bm_s1_s0(BMU_bm_s1_s0), .BMU_bm_s1_s2(BMU_bm_s1_s2),
    .BMU_bm_s2_s1(BMU_bm_s2_s1), .BMU_bm_s2_s3(BMU_bm_s2_s3),
    .BMU_bm_s3_s1(BMU_bm_s3_s1), .BMU_bm_s3_s3(BMU_bm_s3_s3),
    .PMU_pm_s0(PMU_pm_s0), .PMU_pm_s1(PMU_pm_s1),
    .PMU_pm_s2(PMU_pm_s2), .PMU_pm_s3(PMU_pm_s3),
    .ACSU_dec_bits(ACSU_dec_bits),
    .ACSU_pm_s0(ACSU_pm_s0), .ACSU_pm_s1(ACSU_pm_s1),
    .ACSU_pm_s2(ACSU_pm_s2), .ACSU_pm_s3(ACSU_pm_s3)
);

task check_state;
    input [7:0] got_pm, exp_pm;
    input       got_dec, exp_dec;
    input [79:0] label;
    begin
        if (got_pm !== exp_pm || got_dec !== exp_dec) begin
            $display("FAIL %0s: PM=%0d(exp %0d) Dec=%b(exp %b)", label, got_pm, exp_pm, got_dec, exp_dec);
            error_count = error_count + 1;
        end else begin
            $display("PASS %0s: PM=%0d Dec=%b", label, got_pm, got_dec);
        end
    end
endtask

initial begin
    $display("--- ACSU Test Start ---");

    // Test 1: Clear-cut winners (cand0 < cand1 for all states)
    PMU_pm_s0 = 8'd0; PMU_pm_s1 = 8'd10; PMU_pm_s2 = 8'd20; PMU_pm_s3 = 8'd30;
    BMU_bm_s0_s0 = 2'd0; BMU_bm_s1_s0 = 2'd2;
    BMU_bm_s2_s1 = 2'd0; BMU_bm_s3_s1 = 2'd2;
    BMU_bm_s0_s2 = 2'd0; BMU_bm_s1_s2 = 2'd2;
    BMU_bm_s2_s3 = 2'd0; BMU_bm_s3_s3 = 2'd2;
    #10;
    $display("Test 1: All cand0 wins");
    check_state(ACSU_pm_s0, 0,  ACSU_dec_bits[0], 0, "S0");
    check_state(ACSU_pm_s1, 20, ACSU_dec_bits[1], 0, "S1");
    check_state(ACSU_pm_s2, 0,  ACSU_dec_bits[2], 0, "S2");
    check_state(ACSU_pm_s3, 20, ACSU_dec_bits[3], 0, "S3");

    // Test 2: S1 has lower PM -> cand1 wins for S0
    PMU_pm_s0 = 8'd50; PMU_pm_s1 = 8'd5;
    BMU_bm_s0_s0 = 2'd0; BMU_bm_s1_s0 = 2'd2;
    #10;
    $display("Test 2: cand1 wins for S0");
    check_state(ACSU_pm_s0, 7, ACSU_dec_bits[0], 1, "S0");

    // Test 3: Equal candidates -> cand0 selected (dec=0)
    PMU_pm_s0 = 8'd10; PMU_pm_s1 = 8'd10;
    BMU_bm_s0_s0 = 2'd0; BMU_bm_s1_s0 = 2'd0;
    #10;
    $display("Test 3: Tie-breaker (cand0 wins)");
    check_state(ACSU_pm_s0, 10, ACSU_dec_bits[0], 0, "S0");

    // Test 4: Modulo overflow test
    PMU_pm_s0 = 8'd253; PMU_pm_s1 = 8'd253;
    BMU_bm_s0_s0 = 2'd2; BMU_bm_s1_s0 = 2'd1;
    // S0: 253+2=255 vs 253+1=254 -> cand1(254) < cand0(255) -> dec=1
    #10;
    $display("Test 4: Near-overflow PM");
    check_state(ACSU_pm_s0, 254, ACSU_dec_bits[0], 1, "S0");

    // Test 5: Wrap-around modulo
    PMU_pm_s0 = 8'd254; PMU_pm_s1 = 8'd1;
    BMU_bm_s0_s0 = 2'd2; BMU_bm_s1_s0 = 2'd0;
    // S0: 254+2=0 (overflow) vs 1+0=1. cand0=0 < cand1=1 -> dec=0
    #10;
    $display("Test 5: Overflow modulo");
    check_state(ACSU_pm_s0, 0, ACSU_dec_bits[0], 0, "S0");

    $display("--- ACSU Test Done: %0d errors ---", error_count);
    $finish;
end

endmodule
