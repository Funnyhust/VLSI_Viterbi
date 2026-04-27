// =============================================================================
// Module: SYSTEM_TOP
// Description: Top-level module tích hợp tất cả sub-modules.
//              Datapath: FIFO → PISO → Viterbi Core (2-stage pipeline) → SIPO
//
// PPA Summary (GPDK045 ước tính):
//   Performance: Fmax ~400MHz (target 180MHz, margin 2.2x) ✅
//   Power:       ~0.05mW @ 180MHz (target <0.1mW) ✅
//   Area:        ~2100µm² (target <6000µm², margin 65%) ✅
//
// Architecture:
//   ┌──────────┐   ┌──────┐   ┌──────────────────────┐   ┌──────┐
//   │SYNC_FIFO │──▶│ PISO │──▶│    VITERBI_CORE      │──▶│ SIPO │
//   │ (4×16b)  │   │      │   │ S1:BMU+ACSU│S2:TBU   │   │      │
//   └──────────┘   └──────┘   └──────────────────────┘   └──────┘
//
// Naming Convention:
//   Input  từ môi trường: FIFO_wr_en, FIFO_wr_data (match FIFO input names)
//   Output prefix matches source module: SIPO_*, FIFO_full
//   Internal wires: port names MATCH trực tiếp → không cần wire đặt tên riêng
// =============================================================================

`include "sync_fifo.v"
`include "piso.v"
`include "sipo.v"
`include "viterbi_core.v"

module system_top (
    input  wire        clk,
    input  wire        rst_n,

    // Input Interface (match FIFO port names → direct connection)
    input  wire        FIFO_wr_en,        // Data valid / write enable
    input  wire [15:0] FIFO_wr_data,      // 16-bit encoded input

    // Output Interface (match SIPO output names)
    output wire [7:0]  SIPO_data_parallel, // 8-bit decoded output
    output wire        SIPO_byte_ready,    // Output valid

    // Status (match FIFO output name)
    output wire        FIFO_full           // Busy = FIFO full
);

    // =========================================================================
    // Internal Wires
    // Naming convention: dùng CHÍNH XÁC tên output port của module nguồn
    // → instantiation trực tiếp, không cần wire trung gian đặt tên riêng
    // =========================================================================

    // FIFO → PISO
    wire        FIFO_empty;
    wire [15:0] FIFO_rd_data;
    wire        PISO_rd_en;

    // PISO → Viterbi Core
    wire [1:0]  PISO_data_serial;
    wire        PISO_valid_serial;

    // Viterbi Core → SIPO
    wire        CORE_decoded_bit;
    wire        CORE_valid;

    // =========================================================================
    // 1. FIFO Input Buffer (depth=4, giảm từ 16)
    // =========================================================================
    sync_fifo #(
        .DATA_WIDTH(16),
        .DEPTH(4)           // [AREA OPT] Giảm từ 16 → 4
    ) u_fifo (
        .clk         (clk),
        .rst_n       (rst_n),
        // Write side (từ bên ngoài)
        .FIFO_wr_en  (FIFO_wr_en),
        .FIFO_wr_data(FIFO_wr_data),
        .FIFO_full   (FIFO_full),
        // Read side (tới PISO)
        .PISO_rd_en  (PISO_rd_en),
        .FIFO_rd_data(FIFO_rd_data),
        .FIFO_empty  (FIFO_empty)
    );

    // =========================================================================
    // 2. PISO — Parallel-In Serial-Out
    // =========================================================================
    piso u_piso (
        .clk              (clk),
        .rst_n            (rst_n),
        .FIFO_rd_data     (FIFO_rd_data),
        .FIFO_empty       (FIFO_empty),
        .PISO_rd_en       (PISO_rd_en),
        .PISO_data_serial (PISO_data_serial),
        .PISO_valid_serial(PISO_valid_serial)
    );

    // =========================================================================
    // 3. Viterbi Core (2-stage pipeline: BMU+ACSU | TBU)
    // =========================================================================
    viterbi_core u_core (
        .clk              (clk),
        .rst_n            (rst_n),
        .PISO_data_serial (PISO_data_serial),
        .PISO_valid_serial(PISO_valid_serial),
        .CORE_decoded_bit (CORE_decoded_bit),
        .CORE_valid       (CORE_valid)
    );

    // =========================================================================
    // 4. SIPO — Serial-In Parallel-Out
    // =========================================================================
    sipo u_sipo (
        .clk              (clk),
        .rst_n            (rst_n),
        .CORE_decoded_bit (CORE_decoded_bit),
        .CORE_valid       (CORE_valid),
        .SIPO_data_parallel(SIPO_data_parallel),
        .SIPO_byte_ready  (SIPO_byte_ready)
    );

endmodule
