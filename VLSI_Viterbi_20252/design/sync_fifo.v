// =============================================================================
// Module: SYNC_FIFO (Synchronous FIFO Buffer)
// Description: Input buffer register-based. Lưu trữ gói tin đầu vào khi
//              PISO đang bận xử lý gói trước đó.
//
// PPA Analysis:
//   Performance: Critical path = count compare → pass/fail → ~0.3ns
//   Power:       RAM chỉ write khi wr_en=1 && !full, chỉ read khi rd_en=1
//   Area:        DEPTH × DATA_WIDTH FFs + pointer logic
//                Default 4×16 = 64 FFs ≈ ~500µm² @ GPDK045
//                (Giảm từ 16 entries → tiết kiệm ~1000µm²)
//
// [AREA OPT] Giảm depth từ 16 xuống 4 (default):
//   - 16 entries over-provisioned cho hầu hết use cases
//   - 4 entries đủ buffer burst ngắn
//   - Register-based FIFO tối ưu hơn SRAM cho depth nhỏ
//   - Parameterizable: tăng lên nếu cần qua parameter override
//
// Naming Convention:
//   Input  từ môi trường: FIFO_wr_en, FIFO_wr_data (prefix = FIFO)
//   Input  từ PISO:       PISO_rd_en (match PISO output)
//   Output prefix = FIFO_
// =============================================================================

module sync_fifo #(
    parameter DATA_WIDTH = 16,
    parameter DEPTH      = 4    // [AREA OPT] Giảm từ 16 → 4
)(
    input  wire                  clk,
    input  wire                  rst_n,

    // Write Interface (Input từ môi trường, prefix = FIFO)
    input  wire                  FIFO_wr_en,
    input  wire [DATA_WIDTH-1:0] FIFO_wr_data,
    output wire                  FIFO_full,

    // Read Interface (Input từ PISO, match PISO output name)
    input  wire                  PISO_rd_en,
    output wire [DATA_WIDTH-1:0] FIFO_rd_data,
    output wire                  FIFO_empty
);

    // =========================================================================
    // Storage: Register-based RAM
    // [AREA] Register-based tối ưu cho depth ≤ 16 trong ASIC.
    //        SRAM compiler thường min depth = 32-64, overhead lớn.
    // =========================================================================
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Pointer width tự tính dựa trên DEPTH
    localparam PTR_W = $clog2(DEPTH);

    reg [PTR_W-1:0] wr_ptr;
    reg [PTR_W-1:0] rd_ptr;
    reg [PTR_W:0]   count;   // +1 bit để phân biệt full vs empty

    // Status flags
    assign FIFO_full  = (count == DEPTH);
    assign FIFO_empty = (count == 0);

    // Write Logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= {PTR_W{1'b0}};
        end else if (FIFO_wr_en && !FIFO_full) begin
            mem[wr_ptr] <= FIFO_wr_data;
            wr_ptr      <= (wr_ptr == DEPTH - 1) ? {PTR_W{1'b0}} : wr_ptr + 1'b1;
        end
    end

    // Read Logic: Combinational read-through (no output register latency)
    // FIFO_rd_data = mem[rd_ptr] always available
    // rd_ptr increments registered on rd_en pulse
    assign FIFO_rd_data = mem[rd_ptr];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr <= {PTR_W{1'b0}};
        end else if (PISO_rd_en && !FIFO_empty) begin
            rd_ptr <= (rd_ptr == DEPTH - 1) ? {PTR_W{1'b0}} : rd_ptr + 1'b1;
        end
    end

    // Count Logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count <= {(PTR_W+1){1'b0}};
        end else begin
            case ({FIFO_wr_en && !FIFO_full, PISO_rd_en && !FIFO_empty})
                2'b10: count <= count + 1'b1;  // Write only
                2'b01: count <= count - 1'b1;  // Read only
                2'b11: count <= count;          // Simultaneous R/W
                default: count <= count;        // No operation
            endcase
        end
    end

endmodule
