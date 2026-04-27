// tb_system_top.sv - System-level Testbench (New naming convention)
// Encoder (G1=7o, G2=5o) -> Channel -> Viterbi Decoder -> Verify output
`timescale 1ns/1ps
`include "../design/system_top.v"

module tb_system_top;

    // Color codes for display
    string GREEN  = "\033[1;32m";
    string RED    = "\033[1;31m";
    string YELLOW = "\033[1;33m";
    string BLUE   = "\033[1;34m";
    string CYAN   = "\033[1;36m";
    string RESET  = "\033[0m";

    // --- 1. Signals (matching new system_top port names) ---
    logic        clk, rst_n;
    logic        FIFO_wr_en;
    logic [15:0] FIFO_wr_data;
    wire  [7:0]  SIPO_data_parallel;
    wire         SIPO_byte_ready;
    wire         FIFO_full;

    // --- 2. State ---
    logic [7:0] expected_queue [$];
    logic [1:0] encoder_state;
    bit first_byte_rcvd;

    // DUT (new port names)
    system_top u_dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .FIFO_wr_en       (FIFO_wr_en),
        .FIFO_wr_data     (FIFO_wr_data),
        .SIPO_data_parallel(SIPO_data_parallel),
        .SIPO_byte_ready  (SIPO_byte_ready),
        .FIFO_full        (FIFO_full)
    );

    // Clock
    initial begin clk = 0; forever #5 clk = ~clk; end

    // --- 3. Table Utils ---
    task print_separator();
        $display("+------------+--------+--------+----------+");
    endtask

    task print_header();
        print_separator();
        $display("|  Time (ns) |  Recv  | Expect |  Status  |");
        print_separator();
    endtask

    task print_row(input string status, input [7:0] recv, input [7:0] exp);
        string color;
        if (status == "PASS") color = GREEN;
        else if (status == "FAIL") color = RED;
        else if (status == "WARMUP") color = YELLOW;
        else if (status == "FLUSH")  color = CYAN;
        else color = RESET;

        if (status == "FLUSH" || status == "WARMUP")
            $display("| %10t |   %02h   |   --   | %s %-6s %s |", $time, recv, color, status, RESET);
        else
            $display("| %10t |   %02h   |   %02h   | %s %-6s %s |", $time, recv, exp, color, status, RESET);
    endtask

    // --- 4. Monitor Logic ---
    task monitor_and_check();
        logic [7:0] exp_data;
        forever begin
            @(posedge clk);
            if (SIPO_byte_ready) begin
                if (!first_byte_rcvd) begin
                    print_row("WARMUP", SIPO_data_parallel, 8'h00);
                    first_byte_rcvd = 1;
                end else begin
                    if (expected_queue.size() > 0) begin
                        exp_data = expected_queue.pop_front();
                        if (SIPO_data_parallel === exp_data)
                            print_row("PASS", SIPO_data_parallel, exp_data);
                        else
                            print_row("FAIL", SIPO_data_parallel, exp_data);
                    end else begin
                        print_row("FLUSH", SIPO_data_parallel, 8'h00);
                    end
                end
            end
        end
    endtask

    // --- 5. Drivers ---
    task reset_for_new_test();
        rst_n = 0; FIFO_wr_en = 0; expected_queue.delete();
        encoder_state = 0; first_byte_rcvd = 0;
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(10) @(posedge clk);
    endtask

    // Convolutional Encoder: G1=7o(111), G2=5o(101)
    task encode_and_drive(input logic [7:0] byte_in, input bit check_queue);
        logic [15:0] encoded_packet;
        logic [1:0] pair;
        for (int i = 0; i < 8; i++) begin
            // G1 = 1 + D + D2 = input ^ state[1] ^ state[0]
            pair[0] = byte_in[i] ^ encoder_state[1] ^ encoder_state[0];
            // G2 = 1 + D2     = input ^ state[0]
            pair[1] = byte_in[i] ^ encoder_state[0];
            encoder_state = {byte_in[i], encoder_state[1]};
            encoded_packet[15 - (2*i)]     = pair[0];
            encoded_packet[15 - (2*i) - 1] = pair[1];
        end
        @(posedge clk); while (FIFO_full) @(posedge clk);
        FIFO_wr_en <= 1; FIFO_wr_data <= encoded_packet;
        if (check_queue) expected_queue.push_back(byte_in);
        @(posedge clk); FIFO_wr_en <= 0;
    endtask

    task encode_and_drive_noisy(input logic [7:0] byte_in, input int num_errors);
        logic [15:0] encoded_packet;
        logic [1:0] pair;
        int i, err_pos;
        for (i = 0; i < 8; i++) begin
            pair[0] = byte_in[i] ^ encoder_state[1] ^ encoder_state[0];
            pair[1] = byte_in[i] ^ encoder_state[0];
            encoder_state = {byte_in[i], encoder_state[1]};
            encoded_packet[15 - (2*i)]     = pair[0];
            encoded_packet[15 - (2*i) - 1] = pair[1];
        end
        repeat(num_errors) begin
            err_pos = $urandom_range(0, 15);
            encoded_packet[err_pos] = ~encoded_packet[err_pos];
        end
        @(posedge clk); while (FIFO_full) @(posedge clk);
        FIFO_wr_en <= 1; FIFO_wr_data <= encoded_packet;
        expected_queue.push_back(byte_in);
        @(posedge clk); FIFO_wr_en <= 0;
    endtask

    task flush_pipeline();
        repeat(20) encode_and_drive(8'h00, 0);
        repeat(50) @(posedge clk);
    endtask

    task wait_for_queue_empty(input string name);
        fork : wait_blk
            begin wait(expected_queue.size() == 0); end
            begin #500000;
                $display("%s[TIMEOUT] %s! Remaining: %0d%s", RED, name, expected_queue.size(), RESET);
            end
        join_any
        disable wait_blk;
    endtask

    // --- 6. Main Test Sequence ---
    initial begin
        fork monitor_and_check(); join_none

        // PHASE 1: CLEAN CHANNEL
        reset_for_new_test();
        $display("\n%s[TEST PHASE 1] CLEAN CHANNEL%s", BLUE, RESET);
        print_header();
        for (int k = 0; k < 20; k++) encode_and_drive($urandom_range(0, 255), 1);
        flush_pipeline();
        wait_for_queue_empty("Phase 1");
        print_separator();

        // PHASE 2: NOISY CHANNEL (1-bit error)
        reset_for_new_test();
        $display("\n%s[TEST PHASE 2] NOISY CHANNEL (1-Bit Error)%s", BLUE, RESET);
        print_header();
        for (int k = 0; k < 20; k++) encode_and_drive_noisy($urandom_range(0, 255), 1);
        flush_pipeline();
        wait_for_queue_empty("Phase 2");
        print_separator();

        // PHASE 3: TEST PATTERNS
        reset_for_new_test();
        $display("\n%s[TEST PHASE 3] TEST PATTERN%s", BLUE, RESET);
        print_header();
        encode_and_drive(8'h00, 1);
        encode_and_drive(8'hFF, 1);
        encode_and_drive(8'hAA, 1);
        encode_and_drive(8'h55, 1);
        flush_pipeline();
        wait_for_queue_empty("Pattern Test");
        print_separator();

        // PHASE 4: STRESS (sequential bytes)
        reset_for_new_test();
        $display("\n%s[TEST PHASE 4] STRESS%s", BLUE, RESET);
        print_header();
        for (int k = 0; k < 20; k++) begin
            logic [7:0] val; val = k;
            encode_and_drive(val, 1);
        end
        flush_pipeline();
        wait_for_queue_empty("FIFO Stress");
        print_separator();

        // PHASE 5: BREAKING POINT (3-bit errors)
        reset_for_new_test();
        $display("\n%s[TEST PHASE 5] BREAKING POINT%s", BLUE, RESET);
        print_header();
        encode_and_drive_noisy(8'hAB, 3);
        flush_pipeline();
        fork : wait_bp
            wait(expected_queue.size() == 0);
            begin #100000; disable wait_bp; end
        join
        print_separator();

        // PHASE 6: RESET RECOVERY
        reset_for_new_test();
        $display("\n%s[TEST PHASE 6] RESET RECOVERY%s", BLUE, RESET);
        print_header();
        encode_and_drive(8'hAA, 1);
        $display("%s[ACTION] Asserting Mid-stream Reset...%s", YELLOW, RESET);
        reset_for_new_test();
        for (int k = 0; k < 10; k++) begin
            logic [7:0] val;
            val = (k << 4) | k;
            encode_and_drive(val, 1);
        end
        flush_pipeline();
        wait_for_queue_empty("Reset Recovery");
        print_separator();

        $display("\n%s*** ALL TESTS COMPLETED ***%s\n", GREEN, RESET);
        $finish;
    end
endmodule