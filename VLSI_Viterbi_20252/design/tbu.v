// =============================================================================
// Module: TBU (Traceback Unit — Register Exchange Method)
// Description: Quản lý survivor path history bằng Register Exchange.
//              Mỗi cycle, shift history dựa trên ACSU decision bits.
//              Output decoded bit từ state có min PM sau TBL cycles.
//
// PPA Analysis:
//   Performance: Critical path = 4-way min compare (tree structure) + 4:1 mux
//                Tree comparator: 2 levels × ~0.5ns = ~1.0ns
//                Mux 4:1: ~0.3ns → Total ~1.5ns @ GPDK045
//                Pipeline register (ở viterbi_core) tách TBU khỏi ACSU
//                → critical path giảm từ 6-7ns xuống ~2ns.
//   Power:       Data gating — history chỉ shift khi valid=1.
//                valid_o chỉ assert khi pipeline full.
//   Area:        4 × TBL-bit history = 60 FFs + comparator tree + latency counter
//                ≈ ~650µm² @ GPDK045
//
// [PERF OPT] Tree Comparator thay vì chained if-else:
//   Cũ:  s0<=s1 && s0<=s2 && s0<=s3 → 3 comparisons serial = ~3ns
//   Mới: Level 1: min(s0,s1), min(s2,s3) → Level 2: min(result) = ~1ns
//
// Naming Convention:
//   Input  từ ACSU (qua pipeline reg): ACSU_dec_bits, ACSU_pm_*
//   Input  valid (pipeline-delayed):   PIPE_valid
//   Output prefix = TBU_
// =============================================================================

module tbu (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       PIPE_valid,       // Valid (đã qua pipeline register)

    // Input từ ACSU (qua pipeline register trong viterbi_core)
    input  wire [3:0] ACSU_dec_bits,    // 4 decision bits
    input  wire [7:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3,

    // Output (prefix = TBU)
    output reg        TBU_decoded_bit,
    output reg        TBU_valid
);

    // =========================================================================
    // Parameters
    // =========================================================================
    localparam TBL = 15;  // Traceback Length = 5 × K = 5 × 3

    // =========================================================================
    // History Registers (Register Exchange)
    // Mỗi state duy trì 1 bản history TBL-bit.
    // Mỗi cycle, history được kế thừa từ predecessor state (theo dec_bits).
    // =========================================================================
    reg [TBL-1:0] history_s0, history_s1, history_s2, history_s3;

    // Pipeline latency management
    reg [3:0] latency_counter;
    reg       pipeline_full;

    // =========================================================================
    // [PERF OPT] Tree Comparator cho Min-Finding
    // Level 1: So sánh cặp (s0 vs s1, s2 vs s3)
    // Level 2: So sánh winner của 2 cặp
    // Logic depth: 2 subtractor levels thay vì 3 chained comparisions
    //
    // Sử dụng modulo comparison (subtraction-based) nhất quán với ACSU
    // =========================================================================
    wire [7:0] diff_01, diff_23, diff_final;
    wire       sel_01, sel_23;       // 0=first wins, 1=second wins
    wire [7:0] win_01, win_23;       // PM winners

    // Level 1: s0 vs s1
    // diff = pm_s1 - pm_s0: MSB=1 → s0 > s1, chọn s1 (PM nhỏ hơn)
    assign diff_01 = ACSU_pm_s1 - ACSU_pm_s0;
    assign sel_01  = diff_01[7];  // 1 → s0 > s1 → winner = s1
    assign win_01  = sel_01 ? ACSU_pm_s1 : ACSU_pm_s0;

    // Level 1: s2 vs s3
    assign diff_23 = ACSU_pm_s3 - ACSU_pm_s2;
    assign sel_23  = diff_23[7];  // 1 → s2 > s3 → winner = s3
    assign win_23  = sel_23 ? ACSU_pm_s3 : ACSU_pm_s2;

    // Level 2: winner of {s0,s1} vs winner of {s2,s3}
    // diff = win_23 - win_01: MSB=0 → win_01 ≤ win_23 → chọn bên {s0,s1}
    assign diff_final = win_23 - win_01;

    wire [1:0] best_state = !diff_final[7]
                            ? {1'b0, sel_01}    // win_01 ≤ win_23 → winner trong {s0,s1}
                            : {1'b1, sel_23};   // win_23 < win_01 → winner trong {s2,s3}

    // =========================================================================
    // Decoded bit selection (4:1 MUX based on best_state)
    // =========================================================================
    reg decoded_bit_mux;
    always @(*) begin
        case (best_state)
            2'd0: decoded_bit_mux = history_s0[TBL-1];
            2'd1: decoded_bit_mux = history_s1[TBL-1];
            2'd2: decoded_bit_mux = history_s2[TBL-1];
            2'd3: decoded_bit_mux = history_s3[TBL-1];
        endcase
    end

    // =========================================================================
    // Sequential Logic: Register Exchange + Output
    // =========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            history_s0      <= {TBL{1'b0}};
            history_s1      <= {TBL{1'b0}};
            history_s2      <= {TBL{1'b0}};
            history_s3      <= {TBL{1'b0}};
            latency_counter <= 4'd0;
            pipeline_full   <= 1'b0;
            TBU_valid       <= 1'b0;
            TBU_decoded_bit <= 1'b0;
        end else if (PIPE_valid) begin
            // =============================================================
            // Register Exchange Update
            // Trellis butterfly:
            //   S0,S1 → (predecessors of S0, S2) → input bit = 0
            //   S2,S3 → (predecessors of S1, S3) → input bit = 1
            // =============================================================
            // S0: predecessor = S0 (dec=0) hoặc S1 (dec=1), input bit = 0
            history_s0 <= ACSU_dec_bits[0]
                          ? {history_s1[TBL-2:0], 1'b0}
                          : {history_s0[TBL-2:0], 1'b0};

            // S1: predecessor = S2 (dec=0) hoặc S3 (dec=1), input bit = 0
            history_s1 <= ACSU_dec_bits[1]
                          ? {history_s3[TBL-2:0], 1'b0}
                          : {history_s2[TBL-2:0], 1'b0};

            // S2: predecessor = S0 (dec=0) hoặc S1 (dec=1), input bit = 1
            history_s2 <= ACSU_dec_bits[2]
                          ? {history_s1[TBL-2:0], 1'b1}
                          : {history_s0[TBL-2:0], 1'b1};

            // S3: predecessor = S2 (dec=0) hoặc S3 (dec=1), input bit = 1
            history_s3 <= ACSU_dec_bits[3]
                          ? {history_s3[TBL-2:0], 1'b1}
                          : {history_s2[TBL-2:0], 1'b1};

            // =============================================================
            // Output Logic
            // =============================================================
            if (!pipeline_full) begin
                latency_counter <= latency_counter + 4'd1;
                if (latency_counter == TBL - 1)
                    pipeline_full <= 1'b1;
                TBU_valid <= 1'b0;
            end else begin
                TBU_valid       <= 1'b1;
                TBU_decoded_bit <= decoded_bit_mux;
            end
        end else begin
            // [POWER OPT] Khi PIPE_valid=0: giữ nguyên history, deassert valid
            TBU_valid <= 1'b0;
        end
    end

endmodule