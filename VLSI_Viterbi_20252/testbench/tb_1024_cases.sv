// tb_1024_cases.sv - Full regression: 1025 test vectors as continuous stream
// Input/output files are PAIRED: feed all 1025 encoded packets as a single
// continuous stream (no reset between), then match decoded bytes against
// expected output with a fixed latency offset.
`timescale 1ns/1ps
`include "../design/system_top.v"

module tb_1024_cases;

    // ================================================================
    // Signals
    // ================================================================
    logic        clk, rst_n;
    logic        FIFO_wr_en;
    logic [15:0] FIFO_wr_data;
    wire  [7:0]  SIPO_data_parallel;
    wire         SIPO_byte_ready;
    wire         FIFO_full;

    system_top u_dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .FIFO_wr_en       (FIFO_wr_en),
        .FIFO_wr_data     (FIFO_wr_data),
        .SIPO_data_parallel(SIPO_data_parallel),
        .SIPO_byte_ready  (SIPO_byte_ready),
        .FIFO_full        (FIFO_full)
    );

    always #5 clk = ~clk;

    // ================================================================
    // Test Vectors
    // ================================================================
    parameter NUM_CASES  = 1025;
    parameter NUM_FLUSH  = 30;

    reg [15:0] input_vectors  [0:1024];
    reg [7:0]  output_vectors [0:1024];

    initial begin
        $readmemb("../../input.txt",  input_vectors);
        $readmemb("../../output.txt", output_vectors);
    end

    // ================================================================
    // Statistics
    // ================================================================
    integer sent_count, recv_count;
    integer pass_count, fail_count;
    integer latency_offset;

    // Store received bytes for later comparison
    reg [7:0] received_bytes [0:NUM_CASES+NUM_FLUSH+10-1];

    // ================================================================
    // Monitor: collect ALL output bytes
    // ================================================================
    always @(posedge clk) begin
        if (SIPO_byte_ready) begin
            received_bytes[recv_count] = SIPO_data_parallel;
            recv_count = recv_count + 1;
        end
    end

    // ================================================================
    // Main
    // ================================================================
    initial begin
        clk = 0; rst_n = 0;
        FIFO_wr_en = 0; FIFO_wr_data = 0;
        sent_count = 0; recv_count = 0;
        pass_count = 0; fail_count = 0;

        $display("================================================================");
        $display("  VITERBI DECODER - 1024-CASE CONTINUOUS STREAM TEST");
        $display("================================================================");

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        // Drive all 1024 input vectors as continuous stream
        $display("[INFO] Sending %0d packets as continuous stream...", NUM_CASES);
        for (sent_count = 0; sent_count < NUM_CASES; sent_count = sent_count + 1) begin
            @(posedge clk);
            while (FIFO_full) @(posedge clk);
            FIFO_wr_en  <= 1;
            FIFO_wr_data <= input_vectors[sent_count];
            @(posedge clk);
            FIFO_wr_en  <= 0;

            if ((sent_count % 256) == 255)
                $display("[INFO] Sent %0d/%0d", sent_count+1, NUM_CASES);
        end
        $display("[INFO] All %0d packets sent.", NUM_CASES);

        // Flush pipeline
        $display("[INFO] Flushing pipeline (%0d packets)...", NUM_FLUSH);
        repeat(NUM_FLUSH) begin
            @(posedge clk);
            while (FIFO_full) @(posedge clk);
            FIFO_wr_en  <= 1;
            FIFO_wr_data <= 16'h0000;
            @(posedge clk);
            FIFO_wr_en  <= 0;
        end

        // Wait for remaining output
        repeat(500) @(posedge clk);

        // ============================================================
        // Find best latency offset by trying different offsets
        // ============================================================
        $display("[INFO] Received %0d bytes total. Finding latency offset...", recv_count);

        begin
            integer best_offset, best_pass, offset, i;
            integer cur_pass;

            best_offset = 0;
            best_pass = 0;

            for (offset = 0; offset < 10; offset = offset + 1) begin
                cur_pass = 0;
                for (i = 0; i < NUM_CASES; i = i + 1) begin
                    if ((i + offset) < recv_count) begin
                        if (received_bytes[i + offset] === output_vectors[i])
                            cur_pass = cur_pass + 1;
                    end
                end
                $display("  Offset %0d: %0d/%0d match", offset, cur_pass, NUM_CASES);
                if (cur_pass > best_pass) begin
                    best_pass = cur_pass;
                    best_offset = offset;
                end
            end

            latency_offset = best_offset;
            pass_count = best_pass;
            fail_count = NUM_CASES - best_pass;

            $display("[INFO] Best offset = %0d (%0d matches)", best_offset, best_pass);

            // Print first failures at best offset
            if (fail_count > 0) begin
                integer shown;
                shown = 0;
                $display("\nFirst failing cases (offset=%0d):", best_offset);
                for (i = 0; i < NUM_CASES && shown < 20; i = i + 1) begin
                    if ((i + best_offset) < recv_count) begin
                        if (received_bytes[i + best_offset] !== output_vectors[i]) begin
                            $display("  [FAIL] Case %4d: Got=%b(%02h) Exp=%b(%02h) In=%b",
                                i, received_bytes[i + best_offset], received_bytes[i + best_offset],
                                output_vectors[i], output_vectors[i],
                                input_vectors[i]);
                            shown = shown + 1;
                        end
                    end
                end
            end
        end

        // ============================================================
        // Results
        // ============================================================
        $display("");
        $display("================================================================");
        $display("  Total: %0d | Pass: %0d | Fail: %0d | Offset: %0d",
            NUM_CASES, pass_count, fail_count, latency_offset);
        $display("----------------------------------------------------------------");
        if (fail_count == 0)
            $display("  >>> ALL %0d CASES PASSED! <<<", NUM_CASES);
        else
            $display("  >>> FAILED: %0d errors <<<", fail_count);
        $display("================================================================");
        $finish;
    end

    // Timeout
    initial begin
        #50000000;
        $display("[TIMEOUT] recv=%0d pass=%0d fail=%0d", recv_count, pass_count, fail_count);
        $finish;
    end

endmodule
