// tb_piso.sv - Testbench cho PISO (New naming convention)
// PISO moi tu dong doc tu FIFO thay vi nhan load command
`timescale 1ns/1ps
`include "../design/sync_fifo.v"
`include "../design/piso.v"

module tb_piso;

    parameter CLK_PERIOD = 10;
    parameter EXPECTED_GAP_CYCLES = 1;

    logic clk, rst_n;

    // FIFO interface
    logic        FIFO_wr_en;
    logic [15:0] FIFO_wr_data;
    wire         FIFO_full, FIFO_empty;
    wire [15:0]  FIFO_rd_data;

    // PISO interface
    wire         PISO_rd_en;
    wire [1:0]   PISO_data_serial;
    wire         PISO_valid_serial;

    integer error_count = 0;

    // Queue for expected 2-bit outputs
    logic [1:0] expected_queue [$];

    // Instantiate FIFO + PISO together
    sync_fifo #(.DATA_WIDTH(16), .DEPTH(4)) u_fifo (
        .clk(clk), .rst_n(rst_n),
        .FIFO_wr_en(FIFO_wr_en), .FIFO_wr_data(FIFO_wr_data), .FIFO_full(FIFO_full),
        .PISO_rd_en(PISO_rd_en), .FIFO_rd_data(FIFO_rd_data), .FIFO_empty(FIFO_empty)
    );

    piso u_piso (
        .clk(clk), .rst_n(rst_n),
        .FIFO_rd_data(FIFO_rd_data), .FIFO_empty(FIFO_empty),
        .PISO_rd_en(PISO_rd_en),
        .PISO_data_serial(PISO_data_serial), .PISO_valid_serial(PISO_valid_serial)
    );

    always #(CLK_PERIOD/2) clk = ~clk;

    task apply_reset();
        rst_n = 0;
        FIFO_wr_en = 0; FIFO_wr_data = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(3) @(posedge clk);
    endtask

    // Write data to FIFO (PISO will auto-read)
    task drive_data(input logic [15:0] data);
        int i;
        $display("[DRIVER] Writing to FIFO: 0x%h", data);

        // Build expected queue: MSB first, 8 pairs of 2 bits
        for (i = 7; i >= 0; i--) begin
            expected_queue.push_back(data[2*i +: 2]);
        end

        @(posedge clk);
        FIFO_wr_en  <= 1;
        FIFO_wr_data <= data;
        @(posedge clk);
        FIFO_wr_en  <= 0;
    endtask

    // Monitor: check all 8 serial outputs
    task monitor_check_packet();
        int bit_idx;
        logic [1:0] expected_val;

        for (bit_idx = 0; bit_idx < 8; bit_idx++) begin
            // Wait for valid
            fork : wait_valid
                begin wait(PISO_valid_serial == 1); end
                begin #(500 * CLK_PERIOD);
                    $display("[FAIL] Timeout at Idx %0d", bit_idx);
                    error_count = error_count + 1;
                    disable wait_valid;
                end
            join_any
            disable wait_valid;

            // Check data
            if (expected_queue.size() > 0) begin
                expected_val = expected_queue.pop_front();
                if (PISO_data_serial !== expected_val) begin
                    $display("[DATA FAIL] Idx %0d: Exp=%b Act=%b", bit_idx, expected_val, PISO_data_serial);
                    error_count = error_count + 1;
                end else begin
                    $display("[OK] Idx %0d: Data=%b", bit_idx, PISO_data_serial);
                end
            end

            // Wait for valid to drop
            @(posedge clk);
            if (PISO_valid_serial == 1) wait(PISO_valid_serial == 0);
        end
    endtask

    initial begin
        $display("==================================================");
        $display(" STARTING PISO TESTBENCH (FIFO+PISO integrated)");
        $display("==================================================");

        clk = 0;
        apply_reset();

        // TC_01: Basic Transfer (0xABCD)
        $display("\n--- TC_01: Basic Transfer (0xABCD) ---");
        drive_data(16'hABCD);
        monitor_check_packet();
        $display("-> TC_01 Finished.");

        #200;

        // TC_02: 0xFFFF
        $display("\n--- TC_02: All-ones (0xFFFF) ---");
        drive_data(16'hFFFF);
        monitor_check_packet();
        $display("-> TC_02 Finished.");

        #200;

        // TC_03: Continuous (0xAAAA then 0x5555)
        $display("\n--- TC_03: Continuous Transfer ---");
        drive_data(16'hAAAA);
        monitor_check_packet();
        drive_data(16'h5555);
        monitor_check_packet();
        $display("-> TC_03 Finished.");

        #200;

        // TC_04: Reset mid-stream
        $display("\n--- TC_04: Reset Check ---");
        drive_data(16'h1234);
        #(4 * CLK_PERIOD);
        $display("[TEST] Asserting Reset mid-stream!");
        rst_n = 0; #20;
        if (PISO_valid_serial == 0)
            $display("[PASS] Output dropped after reset.");
        else begin
            $display("[FAIL] Output not cleared!");
            error_count = error_count + 1;
        end
        expected_queue.delete();
        rst_n = 1; #100;

        // Summary
        $display("\n==================================================");
        if (error_count == 0)
            $display("[PASS] ALL TEST CASES PASSED!");
        else
            $display("[FAIL] FOUND %0d ERRORS.", error_count);
        $display("==================================================");
        $finish;
    end

    initial begin
        $dumpfile("piso_wave.vcd");
        $dumpvars(0, tb_piso);
    end

endmodule