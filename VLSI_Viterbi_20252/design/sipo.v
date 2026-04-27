// =============================================================================
// Module: SIPO (Serial-In Parallel-Out)
// Description: Thu thập 8 decoded bits serial từ TBU, đóng gói thành 1 byte.
//
// PPA Analysis:
//   Performance: Shift register + counter. Critical path ≈ ~0.3ns @ 45nm
//   Power:       Chỉ shift khi TBU_valid=1, idle nguyên.
//   Area:        8-bit shift reg + 3-bit counter ≈ ~80µm² @ GPDK045
//
// Naming Convention:
//   Input  từ TBU (qua viterbi_core/system_top):
//     CORE_decoded_bit, CORE_valid (match viterbi_core output)
//   Output prefix = SIPO_
// =============================================================================

module sipo (
    input  wire       clk,
    input  wire       rst_n,

    // Input từ Viterbi Core (Match Connection với viterbi_core output)
    input  wire       CORE_decoded_bit,
    input  wire       CORE_valid,

    // Output (prefix = SIPO)
    output reg [7:0]  SIPO_data_parallel,
    output reg        SIPO_byte_ready
);

    reg [2:0] count;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            SIPO_data_parallel <= 8'b0;
            SIPO_byte_ready    <= 1'b0;
            count              <= 3'b0;
        end else begin
            SIPO_byte_ready <= 1'b0;  // Default: deassert

            if (CORE_valid) begin
                // Shift left: bits cu dich len, bit moi vao LSB
                // TBU tra bit MSB truoc -> shift left dat dung vi tri
                SIPO_data_parallel <= {SIPO_data_parallel[6:0], CORE_decoded_bit};

                count <= count + 3'd1;
                if (count == 3'd7) begin
                    SIPO_byte_ready <= 1'b1;  // Đủ 8 bits → output ready
                end
            end
        end
    end

endmodule
