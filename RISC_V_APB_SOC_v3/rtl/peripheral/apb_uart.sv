module apb_uart #(
    parameter integer CLK_FREQ = 27_000_000,
    parameter integer BAUD_RATE = 115200,
    parameter integer WAIT_CYCLES = 0      // so chu ky wait state (PREADY=0) moi giao dich APB
) (

    input logic        PCLK,
    input logic        PRESETn,

    input logic [31:0] PADDR,
    input logic [31:0] PWDATA,
    input logic        PWRITE,
    input logic        PSEL,
    input logic        PENABLE,

    output logic [31:0] PRDATA,
    output logic        PREADY,
    output logic        PSLVERR,

    output logic        uart_tx

);


    localparam ADDR_TXDATA  = 8'h00;
    localparam ADDR_STATUS  = 8'h04;
    localparam ADDR_CONTROL = 8'h08;


    localparam integer CLKS_PER_BIT =
        CLK_FREQ / BAUD_RATE;


    logic [7:0] tx_data;

    logic       tx_start;
    logic       tx_busy;

    logic [3:0] tx_bit;

    logic [31:0] baud_counter;

    logic [9:0] tx_shift;

    // ---- wait state: giu PREADY=0 them WAIT_CYCLES chu ky trong pha ACCESS ----
    logic [7:0] wait_cnt;

    always_ff @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn)
            wait_cnt <= 8'd0;
        else if (PSEL && PENABLE && !PREADY)
            wait_cnt <= wait_cnt + 8'd1;
        else
            wait_cnt <= 8'd0;
    end


    // =====================================================
    // APB WRITE
    // =====================================================

    always_ff @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin

            tx_data  <= 8'd0;
            tx_start <= 1'b0;

        end

        else begin

            tx_start <= 1'b0;

            if (PSEL && PENABLE && PREADY && PWRITE) begin

                case (PADDR[7:0])

                    ADDR_TXDATA: begin

                        tx_data  <= PWDATA[7:0];
                        tx_start <= 1'b1;

                    end

                    default: begin
                    end

                endcase

            end

        end

    end


    // =====================================================
    // UART TRANSMITTER
    // =====================================================

    always_ff @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin

            tx_busy     <= 1'b0;
            baud_counter <= 32'd0;
            tx_bit      <= 4'd0;
            tx_shift    <= 10'b1111111111;

        end

        else begin

            if (tx_start && !tx_busy) begin

                // Start bit + 8 data bits + stop bit
                tx_shift <= {
                    1'b1,
                    tx_data,
                    1'b0
                };

                tx_busy      <= 1'b1;
                baud_counter <= 32'd0;
                tx_bit       <= 4'd0;

            end

            else if (tx_busy) begin

                if (baud_counter == CLKS_PER_BIT - 1) begin

                    baud_counter <= 32'd0;

                    if (tx_bit == 4'd9) begin

                        tx_busy <= 1'b0;

                    end

                    else begin

                        tx_bit <= tx_bit + 1'b1;

                        tx_shift <= {
                            1'b1,
                            tx_shift[9:1]
                        };

                    end

                end

                else begin

                    baud_counter <= baud_counter + 1'b1;

                end

            end

        end

    end


    assign uart_tx = tx_shift[0];


    // =====================================================
    // APB READ
    // =====================================================

    always_comb begin

        PRDATA = 32'd0;

        if (PSEL && PENABLE && !PWRITE) begin

            case (PADDR[7:0])

                ADDR_TXDATA:
                    PRDATA = {24'd0, tx_data};

                ADDR_STATUS:
                    PRDATA = {31'd0, tx_busy};

                ADDR_CONTROL:
                    PRDATA = 32'd0;

                default:
                    PRDATA = 32'd0;

            endcase

        end

    end


    assign PREADY  = PSEL && PENABLE && (wait_cnt >= WAIT_CYCLES);
    assign PSLVERR = 1'b0;

endmodule