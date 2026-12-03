module apb_gpio (

    input logic        PCLK,
    input logic        PRESETn,

    // APB
    input logic [31:0] PADDR,
    input logic [31:0] PWDATA,
    input logic        PWRITE,
    input logic        PSEL,
    input logic        PENABLE,

    output logic [31:0] PRDATA,
    output logic        PREADY,
    output logic        PSLVERR,

    // GPIO
    output logic [31:0] gpio_out,
    output logic [31:0] gpio_dir,

    input logic [31:0] gpio_in

);


    // =====================================================
    // REGISTER
    // =====================================================

    logic [31:0] data_reg;
    logic [31:0] dir_reg;


    // =====================================================
    // ADDRESS
    // =====================================================

    localparam ADDR_DATA = 8'h00;
    localparam ADDR_DIR  = 8'h04;


    // =====================================================
    // WRITE
    // =====================================================

    always_ff @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin

            data_reg <= 32'd0;
            dir_reg  <= 32'd0;

        end

        else begin

            if (PSEL && PENABLE && PWRITE) begin

                case (PADDR[7:0])

                    ADDR_DATA:
                        data_reg <= PWDATA;

                    ADDR_DIR:
                        dir_reg <= PWDATA;

                    default: begin
                    end

                endcase

            end

        end

    end


    // =====================================================
    // READ
    // =====================================================

    always_comb begin

        PRDATA = 32'd0;

        if (PSEL && PENABLE && !PWRITE) begin

            case (PADDR[7:0])

                ADDR_DATA:
                    PRDATA = gpio_in;

                ADDR_DIR:
                    PRDATA = dir_reg;

                default:
                    PRDATA = 32'd0;

            endcase

        end

    end


    // =====================================================
    // APB RESPONSE
    // =====================================================

    assign PREADY  = PSEL && PENABLE;
    assign PSLVERR = 1'b0;


    // =====================================================
    // GPIO OUTPUT
    // =====================================================

    assign gpio_out = data_reg;
    assign gpio_dir = dir_reg;


endmodule