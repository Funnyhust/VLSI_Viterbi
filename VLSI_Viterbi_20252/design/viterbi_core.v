// =============================================================================
// Module: VITERBI_CORE
// Description: Core giải mã Viterbi chứa BMU, ACSU, PMU, TBU.
//              Pipeline 2-stage: Stage1 (BMU+ACSU) | Stage2 (TBU)
//
// PPA Analysis:
//   Performance: [PERF OPT] Pipeline register giữa ACSU output → TBU input
//                Stage 1 critical path: BMU(~0.5ns) + ACSU(~2ns) = ~2.5ns
//                Stage 2 critical path: TBU tree comp(~1ns) + mux(~0.3ns) = ~1.5ns
//                → Fmax ước tính: 1/2.5ns = 400MHz @ GPDK045
//                → Dư margin lớn cho target 180MHz
//
//   Power:       Pipeline regs có data gating (chỉ toggle khi valid=1)
//                BMU data gating ngăn cascade toggle khi idle
//
//   Area:        Pipeline registers: 4×8+4+1 = 37 FFs thêm ≈ ~100µm²
//                Tổng core (without FIFO/PISO/SIPO) ≈ ~1230µm² @ GPDK045
//
//   Latency:     +1 cycle so với design cũ (TBL+1 = 16 cycles fill,
//                vs TBL = 15 cycles trước). BER không đổi.
//
// Naming Convention:
//   Input  từ PISO: PISO_data_serial, PISO_valid_serial
//   Output prefix = CORE_ (pass-through từ TBU)
// =============================================================================

`include "bmu.v"
`include "acsu.v"
`include "pmu.v"
`include "tbu.v"

module viterbi_core (
    input  wire       clk,
    input  wire       rst_n,

    // Input từ PISO (Match Connection với PISO output)
    input  wire [1:0] PISO_data_serial,
    input  wire       PISO_valid_serial,

    // Output (prefix = CORE, pass-through từ TBU)
    output wire       CORE_decoded_bit,
    output wire       CORE_valid
);

    // =========================================================================
    // Internal Wires: BMU → ACSU
    // =========================================================================
    wire [1:0] BMU_bm_s0_s0, BMU_bm_s0_s2;
    wire [1:0] BMU_bm_s1_s0, BMU_bm_s1_s2;
    wire [1:0] BMU_bm_s2_s1, BMU_bm_s2_s3;
    wire [1:0] BMU_bm_s3_s1, BMU_bm_s3_s3;

    // Internal Wires: ACSU outputs (pre-pipeline)
    wire [7:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3;
    wire [3:0] ACSU_dec_bits;

    // Internal Wires: PMU → ACSU (feedback)
    wire [7:0] PMU_pm_s0, PMU_pm_s1, PMU_pm_s2, PMU_pm_s3;

    // =========================================================================
    // [PERF OPT] Pipeline Registers: ACSU → TBU
    // Tách critical path: ACSU combinational → pipeline reg → TBU combinational
    // Thêm 37 FFs (4×8 PM + 4 dec_bits + 1 valid)
    // =========================================================================
    reg [7:0] ACSU_pm_s0_r, ACSU_pm_s1_r, ACSU_pm_s2_r, ACSU_pm_s3_r;
    reg [3:0] ACSU_dec_bits_r;
    reg       PIPE_valid;  // Delayed valid for TBU

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ACSU_pm_s0_r    <= 8'd0;
            ACSU_pm_s1_r    <= 8'd0;
            ACSU_pm_s2_r    <= 8'd0;
            ACSU_pm_s3_r    <= 8'd0;
            ACSU_dec_bits_r <= 4'd0;
            PIPE_valid      <= 1'b0;
        end else begin
            // [POWER OPT] Chỉ update pipeline regs khi có valid data
            // → ngăn toggle vô ích ở TBU inputs khi idle
            if (PISO_valid_serial) begin
                ACSU_pm_s0_r    <= ACSU_pm_s0;
                ACSU_pm_s1_r    <= ACSU_pm_s1;
                ACSU_pm_s2_r    <= ACSU_pm_s2;
                ACSU_pm_s3_r    <= ACSU_pm_s3;
                ACSU_dec_bits_r <= ACSU_dec_bits;
            end
            PIPE_valid <= PISO_valid_serial;
        end
    end

    // =========================================================================
    // Module Instantiations
    // Naming convention: port name ở cả 2 phía MATCH trực tiếp
    // → không cần wire trung gian phức tạp
    // =========================================================================

    // --- 1. BMU (Stage 1 — Combinational) ---
    bmu u_bmu (
        .PISO_data_serial (PISO_data_serial),
        .PISO_valid_serial(PISO_valid_serial),
        .BMU_bm_s0_s0     (BMU_bm_s0_s0),
        .BMU_bm_s0_s2     (BMU_bm_s0_s2),
        .BMU_bm_s1_s0     (BMU_bm_s1_s0),
        .BMU_bm_s1_s2     (BMU_bm_s1_s2),
        .BMU_bm_s2_s1     (BMU_bm_s2_s1),
        .BMU_bm_s2_s3     (BMU_bm_s2_s3),
        .BMU_bm_s3_s1     (BMU_bm_s3_s1),
        .BMU_bm_s3_s3     (BMU_bm_s3_s3)
    );

    // --- 2. ACSU (Stage 1 — Combinational) ---
    acsu u_acsu (
        .BMU_bm_s0_s0(BMU_bm_s0_s0), .BMU_bm_s0_s2(BMU_bm_s0_s2),
        .BMU_bm_s1_s0(BMU_bm_s1_s0), .BMU_bm_s1_s2(BMU_bm_s1_s2),
        .BMU_bm_s2_s1(BMU_bm_s2_s1), .BMU_bm_s2_s3(BMU_bm_s2_s3),
        .BMU_bm_s3_s1(BMU_bm_s3_s1), .BMU_bm_s3_s3(BMU_bm_s3_s3),
        .PMU_pm_s0   (PMU_pm_s0),     .PMU_pm_s1   (PMU_pm_s1),
        .PMU_pm_s2   (PMU_pm_s2),     .PMU_pm_s3   (PMU_pm_s3),
        .ACSU_dec_bits(ACSU_dec_bits),
        .ACSU_pm_s0  (ACSU_pm_s0),    .ACSU_pm_s1  (ACSU_pm_s1),
        .ACSU_pm_s2  (ACSU_pm_s2),    .ACSU_pm_s3  (ACSU_pm_s3)
    );

    // --- 3. PMU (Stage 1 — Sequential, 同一 cycle với ACSU) ---
    // PMU feedback loop: PMU(t) → ACSU(t) → PMU(t+1)
    // Không ảnh hưởng bởi pipeline register (vẫn 1-cycle feedback)
    pmu u_pmu (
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

    // --- 4. TBU (Stage 2 — nhận data từ pipeline registers) ---
    tbu u_tbu (
        .clk           (clk),
        .rst_n         (rst_n),
        .PIPE_valid    (PIPE_valid),        // Delayed valid
        .ACSU_dec_bits (ACSU_dec_bits_r),   // Registered ACSU output
        .ACSU_pm_s0    (ACSU_pm_s0_r),
        .ACSU_pm_s1    (ACSU_pm_s1_r),
        .ACSU_pm_s2    (ACSU_pm_s2_r),
        .ACSU_pm_s3    (ACSU_pm_s3_r),
        .TBU_decoded_bit(CORE_decoded_bit), // Pass-through to output
        .TBU_valid      (CORE_valid)        // Pass-through to output
    );

endmodule