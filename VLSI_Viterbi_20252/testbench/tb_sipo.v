// tb_sipo.v - Testbench cho Serial-In Parallel-Out (New naming convention)
`timescale 1ns / 1ps
`include "../design/sipo.v"

module tb_sipo;

    parameter CLK_PERIOD = 10;

    reg       clk, rst_n;
    reg       CORE_decoded_bit;
    reg       CORE_valid;
    wire [7:0] SIPO_data_parallel;
    wire       SIPO_byte_ready;

    integer error_count = 0;

    sipo dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .CORE_decoded_bit (CORE_decoded_bit),
        .CORE_valid       (CORE_valid),
        .SIPO_data_parallel(SIPO_data_parallel),
        .SIPO_byte_ready  (SIPO_byte_ready)
    );

    always #(CLK_PERIOD/2) clk = ~clk;

    task send_bit;
        input bit_val;
        begin
            CORE_decoded_bit = bit_val;
            CORE_valid = 1;
            #(CLK_PERIOD);
            CORE_valid = 0;
        end
    endtask

    initial begin
        clk = 0; rst_n = 0;
        CORE_decoded_bit = 0; CORE_valid = 0;
        $display("--- SIPO Test Start ---");

        #(2*CLK_PERIOD); rst_n = 1; #(2*CLK_PERIOD);

        // Test 1: Send 10101010 (MSB first)
        send_bit(1); send_bit(0); send_bit(1); send_bit(0);
        send_bit(1); send_bit(0); send_bit(1); send_bit(0);

        #(CLK_PERIOD);
        if (SIPO_data_parallel !== 8'b10101010) begin
            $display("FAIL: Expected 10101010, got %b", SIPO_data_parallel);
            error_count = error_count + 1;
        end else $display("PASS: data = %b", SIPO_data_parallel);

        if (SIPO_byte_ready !== 1'b1) begin
            $display("FAIL: byte_ready should be 1");
            error_count = error_count + 1;
        end

        #(CLK_PERIOD);
        if (SIPO_byte_ready !== 1'b0)
            $display("INFO: byte_ready did not drop (pulse behavior may differ)");

        // Test 2: 11110000 with idle gaps
        #(2*CLK_PERIOD);
        CORE_valid = 0; #(CLK_PERIOD);
        send_bit(1); send_bit(1); send_bit(1); send_bit(1);
        #(CLK_PERIOD); CORE_valid = 0; #(CLK_PERIOD);
        send_bit(0); send_bit(0); send_bit(0); send_bit(0);

        #(CLK_PERIOD);
        if (SIPO_data_parallel !== 8'b11110000) begin
            $display("FAIL: Expected 11110000, got %b", SIPO_data_parallel);
            error_count = error_count + 1;
        end else $display("PASS: data = %b", SIPO_data_parallel);

        // Test 3: Reset mid-byte
        send_bit(1); send_bit(0);
        rst_n = 0; #(2*CLK_PERIOD); rst_n = 1; #(2*CLK_PERIOD);
        if (SIPO_byte_ready !== 1'b0 || SIPO_data_parallel !== 8'b0) begin
            $display("FAIL: Reset did not clear state");
            error_count = error_count + 1;
        end else $display("PASS: Reset OK");

        #(10*CLK_PERIOD);
        $display("--- SIPO Test Done: %0d errors ---", error_count);
        $finish;
    end

endmodule