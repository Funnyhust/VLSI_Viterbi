// =============================================================================
// Module: PISO (Parallel-In Serial-Out)
// Description: Nhan 16-bit encoded data tu FIFO, chuyen thanh 8 cap 2-bit
//              serial output cho BMU.
//
// Naming Convention:
//   Input  tu FIFO: FIFO_rd_data, FIFO_empty (match FIFO output)
//   Output prefix = PISO_
// =============================================================================

module piso (
    input  wire        clk,
    input  wire        rst_n,

    // Input tu FIFO
    input  wire [15:0] FIFO_rd_data,
    input  wire        FIFO_empty,

    // Output
    output reg         PISO_rd_en,
    output reg  [1:0]  PISO_data_serial,
    output reg         PISO_valid_serial
);

    localparam IDLE      = 2'b00;
    localparam READ_WAIT = 2'b01;  // FIFO output is combinational -> data available next cycle
    localparam SHIFT     = 2'b10;

    reg [1:0]  state;
    reg [15:0] shift_reg;
    reg [2:0]  count;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state             <= IDLE;
            shift_reg         <= 16'b0;
            PISO_data_serial  <= 2'b00;
            PISO_valid_serial <= 1'b0;
            PISO_rd_en        <= 1'b0;
            count             <= 3'd0;
        end else begin
            case (state)
                IDLE: begin
                    PISO_valid_serial <= 1'b0;
                    if (!FIFO_empty) begin
                        PISO_rd_en <= 1'b1;     // Request read
                        state      <= READ_WAIT;
                    end
                end

                // FIFO has combinational read-through output:
                // mem[rd_ptr] is directly on FIFO_rd_data.
                // After rd_en pulse, rd_ptr increments on next posedge,
                // but data is available BEFORE that increment.
                // So on this cycle FIFO_rd_data still shows the read data.
                READ_WAIT: begin
                    PISO_rd_en <= 1'b0;

                    // FIFO_rd_data is valid (combinational output)
                    PISO_data_serial  <= FIFO_rd_data[15:14];
                    shift_reg         <= {FIFO_rd_data[13:0], 2'b00};
                    PISO_valid_serial <= 1'b1;
                    count             <= 3'd7;  // 7 more pairs
                    state             <= SHIFT;
                end

                SHIFT: begin
                    PISO_rd_en <= 1'b0;
                    if (count > 0) begin
                        PISO_data_serial  <= shift_reg[15:14];
                        shift_reg         <= {shift_reg[13:0], 2'b00};
                        PISO_valid_serial <= 1'b1;
                        count             <= count - 3'd1;
                    end else begin
                        PISO_valid_serial <= 1'b0;
                        state             <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
