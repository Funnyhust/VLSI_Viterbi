// tb_bmu.v - Testbench cho Branch Metric Unit (New naming convention)
`timescale 1ns / 1ps
`include "../design/bmu.v"

module tb_bmu;

reg  [1:0] PISO_data_serial;
reg        PISO_valid_serial;

wire [1:0] BMU_bm_s0_s0, BMU_bm_s0_s2;
wire [1:0] BMU_bm_s1_s0, BMU_bm_s1_s2;
wire [1:0] BMU_bm_s2_s1, BMU_bm_s2_s3;
wire [1:0] BMU_bm_s3_s1, BMU_bm_s3_s3;

bmu uut (
    .PISO_data_serial (PISO_data_serial),
    .PISO_valid_serial(PISO_valid_serial),
    .BMU_bm_s0_s0(BMU_bm_s0_s0), .BMU_bm_s0_s2(BMU_bm_s0_s2),
    .BMU_bm_s1_s0(BMU_bm_s1_s0), .BMU_bm_s1_s2(BMU_bm_s1_s2),
    .BMU_bm_s2_s1(BMU_bm_s2_s1), .BMU_bm_s2_s3(BMU_bm_s2_s3),
    .BMU_bm_s3_s1(BMU_bm_s3_s1), .BMU_bm_s3_s3(BMU_bm_s3_s3)
);

integer error_count = 0;

task check_bm;
    input [1:0] got, expected;
    input [159:0] label;
    begin
        if (got !== expected) begin
            $display("FAIL: %0s = %0d (Expected %0d)", label, got, expected);
            error_count = error_count + 1;
        end
    end
endtask

initial begin
    PISO_valid_serial = 1'b1;
    PISO_data_serial  = 2'b00;
    $display("--- BMU Test Start ---");

    // Test 1: Input = 00
    #10;
    $display("Input=00");
    check_bm(BMU_bm_s0_s0, 0, "S0->S0(exp=00)");
    check_bm(BMU_bm_s0_s2, 2, "S0->S2(exp=11)");
    check_bm(BMU_bm_s1_s0, 2, "S1->S0(exp=11)");
    check_bm(BMU_bm_s1_s2, 0, "S1->S2(exp=00)");
    check_bm(BMU_bm_s2_s1, 1, "S2->S1(exp=10)");
    check_bm(BMU_bm_s2_s3, 1, "S2->S3(exp=01)");
    check_bm(BMU_bm_s3_s1, 1, "S3->S1(exp=01)");
    check_bm(BMU_bm_s3_s3, 1, "S3->S3(exp=10)");

    // Test 2: Input = 11
    PISO_data_serial = 2'b11; #10;
    $display("Input=11");
    check_bm(BMU_bm_s0_s0, 2, "S0->S0(exp=00)");
    check_bm(BMU_bm_s0_s2, 0, "S0->S2(exp=11)");
    check_bm(BMU_bm_s1_s0, 0, "S1->S0(exp=11)");
    check_bm(BMU_bm_s1_s2, 2, "S1->S2(exp=00)");

    // Test 3: Input = 10
    PISO_data_serial = 2'b10; #10;
    $display("Input=10");
    check_bm(BMU_bm_s2_s1, 0, "S2->S1(exp=10)");
    check_bm(BMU_bm_s2_s3, 2, "S2->S3(exp=01)");
    check_bm(BMU_bm_s3_s1, 2, "S3->S1(exp=01)");
    check_bm(BMU_bm_s3_s3, 0, "S3->S3(exp=10)");

    // Test 4: Input = 01
    PISO_data_serial = 2'b01; #10;
    $display("Input=01");
    check_bm(BMU_bm_s2_s1, 2, "S2->S1(exp=10)");
    check_bm(BMU_bm_s2_s3, 0, "S2->S3(exp=01)");
    check_bm(BMU_bm_s3_s1, 0, "S3->S1(exp=01)");
    check_bm(BMU_bm_s3_s3, 2, "S3->S3(exp=10)");

    // Test 5: Data gating - valid=0, input=11 should act as 00
    PISO_valid_serial = 1'b0;
    PISO_data_serial  = 2'b11;
    #10;
    $display("Data Gating: valid=0, input=11 (should act as 00)");
    check_bm(BMU_bm_s0_s0, 0, "Gated S0->S0");
    check_bm(BMU_bm_s0_s2, 2, "Gated S0->S2");

    $display("--- BMU Test Done: %0d errors ---", error_count);
    $finish;
end

endmodule
