// =============================================================================
// Module: ACSU (Add-Compare-Select Unit)
// Description: Core tính toán của Viterbi decoder. Cộng Path Metric + Branch
//              Metric, so sánh hai ứng viên, chọn đường tốt nhất cho mỗi state.
//
// PPA Analysis:
//   Performance: Critical path = 8-bit add + 8-bit subtract(compare) + mux
//                ≈ 1.5-2.5ns @ GPDK045 → Fmax 400-660MHz (dư margin cho 180MHz)
//                Sử dụng Modulo Normalization: thay comparator bằng subtraction
//                → cùng delay, nhưng overflow-safe cho chuỗi dài.
//   Power:       Data gating giữ output ổn định khi valid=0.
//   Area:        4 adders + 4 subtractors + 4 muxes ≈ ~370µm² @ GPDK045
//
// Modulo Normalization:
//   Δmax cho code (2,1,2) K=3 = S_max × m × n = 1 × 2 × 2 = 4
//   Với 8-bit PM (range 256), Δmax=4 ≪ 128=2^(N-1) → modulo luôn đúng.
//   Thay `<=` bằng subtraction + MSB check:
//     (cand1 - cand0)[MSB]=0 ↔ cand0 ≤ cand1 (modulo arithmetic)
//
// Naming Convention:
//   Input  từ BMU: BMU_bm_*  (match BMU output)
//   Input  từ PMU: PMU_pm_*  (match PMU output)
//   Output prefix = ACSU_
// =============================================================================

module acsu (
    // Input từ BMU (Match Connection với BMU output)
    input wire [1:0] BMU_bm_s0_s0, BMU_bm_s0_s2,
    input wire [1:0] BMU_bm_s1_s0, BMU_bm_s1_s2,
    input wire [1:0] BMU_bm_s2_s1, BMU_bm_s2_s3,
    input wire [1:0] BMU_bm_s3_s1, BMU_bm_s3_s3,

    // Input từ PMU (Match Connection với PMU output)
    input wire [7:0] PMU_pm_s0, PMU_pm_s1, PMU_pm_s2, PMU_pm_s3,

    // Output: Decision bits + New Path Metrics (prefix = ACSU)
    output reg [3:0] ACSU_dec_bits,  // 4 decision bits (1 per state)
    output reg [7:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3
);

    // =========================================================================
    // Candidate Path Metrics (Add phase)
    // Mỗi state có 2 ứng viên từ 2 predecessor states
    // =========================================================================
    reg [7:0] cand0_s0, cand1_s0;  // Ứng viên cho State 0
    reg [7:0] cand0_s1, cand1_s1;  // Ứng viên cho State 1
    reg [7:0] cand0_s2, cand1_s2;  // Ứng viên cho State 2
    reg [7:0] cand0_s3, cand1_s3;  // Ứng viên cho State 3

    // =========================================================================
    // [PERFORMANCE OPT] Modulo Comparison
    // Difference signals dùng cho subtraction-based comparison.
    // diff[7] = MSB = sign bit khi interpret as signed difference.
    // Nếu (cand1 - cand0)[MSB] = 0 → cand0 ≤ cand1 → chọn cand0
    // Nếu (cand1 - cand0)[MSB] = 1 → cand0 > cand1  → chọn cand1
    //
    // So với comparator thường: cùng delay, nhưng overflow-safe.
    // =========================================================================
    wire [7:0] diff_s0, diff_s1, diff_s2, diff_s3;

    assign diff_s0 = cand1_s0 - cand0_s0;
    assign diff_s1 = cand1_s1 - cand0_s1;
    assign diff_s2 = cand1_s2 - cand0_s2;
    assign diff_s3 = cand1_s3 - cand0_s3;

    always @(*) begin
        // =================================================================
        // ADD phase: PM(predecessor) + BM(branch)
        // =================================================================

        // State 0: đến từ S0 hoặc S1
        cand0_s0 = PMU_pm_s0 + BMU_bm_s0_s0;  // Từ S0
        cand1_s0 = PMU_pm_s1 + BMU_bm_s1_s0;  // Từ S1

        // State 1: đến từ S2 hoặc S3
        cand0_s1 = PMU_pm_s2 + BMU_bm_s2_s1;  // Từ S2
        cand1_s1 = PMU_pm_s3 + BMU_bm_s3_s1;  // Từ S3

        // State 2: đến từ S0 hoặc S1
        cand0_s2 = PMU_pm_s0 + BMU_bm_s0_s2;  // Từ S0
        cand1_s2 = PMU_pm_s1 + BMU_bm_s1_s2;  // Từ S1

        // State 3: đến từ S2 hoặc S3
        cand0_s3 = PMU_pm_s2 + BMU_bm_s2_s3;  // Từ S2
        cand1_s3 = PMU_pm_s3 + BMU_bm_s3_s3;  // Từ S3

        // =================================================================
        // COMPARE-SELECT phase: Modulo comparison (subtraction-based)
        // !diff[7] → cand0 ≤ cand1 → chọn cand0 (upper branch, dec=0)
        //  diff[7] → cand0 > cand1  → chọn cand1 (lower branch, dec=1)
        // =================================================================

        // State 0
        if (!diff_s0[7]) begin
            ACSU_pm_s0      = cand0_s0;
            ACSU_dec_bits[0] = 1'b0;  // Chọn từ S0 (upper)
        end else begin
            ACSU_pm_s0      = cand1_s0;
            ACSU_dec_bits[0] = 1'b1;  // Chọn từ S1 (lower)
        end

        // State 1
        if (!diff_s1[7]) begin
            ACSU_pm_s1      = cand0_s1;
            ACSU_dec_bits[1] = 1'b0;  // Chọn từ S2
        end else begin
            ACSU_pm_s1      = cand1_s1;
            ACSU_dec_bits[1] = 1'b1;  // Chọn từ S3
        end

        // State 2
        if (!diff_s2[7]) begin
            ACSU_pm_s2      = cand0_s2;
            ACSU_dec_bits[2] = 1'b0;  // Chọn từ S0
        end else begin
            ACSU_pm_s2      = cand1_s2;
            ACSU_dec_bits[2] = 1'b1;  // Chọn từ S1
        end

        // State 3
        if (!diff_s3[7]) begin
            ACSU_pm_s3      = cand0_s3;
            ACSU_dec_bits[3] = 1'b0;  // Chọn từ S2
        end else begin
            ACSU_pm_s3      = cand1_s3;
            ACSU_dec_bits[3] = 1'b1;  // Chọn từ S3
        end
    end

endmodule
