// =============================================================================
// Module: PMU (Path Metric Unit)
// Description: Lưu trữ Path Metrics hiện tại. Cập nhật từ ACSU mỗi valid cycle.
//              Feedback Path Metrics về ACSU cho chu kỳ tiếp theo.
//
// PPA Analysis:
//   Performance: Reg-to-reg path = setup time only (~0.1ns @ 45nm)
//                Không nằm trên critical path (chỉ là storage element).
//   Power:       Data gating — chỉ cập nhật khi PISO_valid_serial=1.
//                Khi idle, registers giữ nguyên → zero switching power.
//   Area:        4 × 8-bit registers = 32 FFs ≈ ~100µm² @ GPDK045
//
// Naming Convention:
//   Input  từ ACSU:  ACSU_pm_*  (match ACSU output)
//   Input  valid:    PISO_valid_serial (match PISO output, qua viterbi_core)
//   Output prefix =  PMU_
// =============================================================================

module pmu (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       PISO_valid_serial,  // Enable update (từ PISO qua core)

    // Input từ ACSU (Match Connection với ACSU output)
    input  wire [7:0] ACSU_pm_s0, ACSU_pm_s1, ACSU_pm_s2, ACSU_pm_s3,

    // Output: Current Path Metrics → feedback về ACSU (prefix = PMU)
    output reg  [7:0] PMU_pm_s0, PMU_pm_s1, PMU_pm_s2, PMU_pm_s3
);

    // =========================================================================
    // Path Metric Storage
    // Reset: S0 = 0 (starting state), S1-S3 = 255 (max distance = unreachable)
    //
    // [POWER OPT] Data gating tự nhiên: chỉ update khi valid_i=1
    // Khi valid_i=0, registers không toggle → tiết kiệm dynamic power.
    // =========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            PMU_pm_s0 <= 8'd0;    // S0: starting state → metric = 0
            PMU_pm_s1 <= 8'd255;  // S1: unreachable → max penalty
            PMU_pm_s2 <= 8'd255;  // S2: unreachable → max penalty
            PMU_pm_s3 <= 8'd255;  // S3: unreachable → max penalty
        end else if (PISO_valid_serial) begin
            PMU_pm_s0 <= ACSU_pm_s0;
            PMU_pm_s1 <= ACSU_pm_s1;
            PMU_pm_s2 <= ACSU_pm_s2;
            PMU_pm_s3 <= ACSU_pm_s3;
        end
        // else: giữ nguyên → data gating tự nhiên
    end

endmodule