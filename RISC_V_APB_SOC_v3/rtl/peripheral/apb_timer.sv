module apb_timer (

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

    output logic        timer_irq

);


    localparam ADDR_LOAD    = 8'h00;
    localparam ADDR_VALUE   = 8'h04;
    localparam ADDR_CONTROL = 8'h08;
    localparam ADDR_STATUS  = 8'h0C;


    logic [31:0] load_reg;
    logic [31:0] value_reg;

    logic enable;
    logic irq_enable;
    logic timeout;


    // =====================================================
    // APB WRITE + TIMER
    // =====================================================

    always_ff @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin

            load_reg  <= 32'd0;
            value_reg <= 32'd0;

            enable    <= 1'b0;
            irq_enable <= 1'b0;

            timeout   <= 1'b0;

        end

        else begin

            // ---------------------------------------------
            // APB WRITE
            // ---------------------------------------------

            if (PSEL && PENABLE && PWRITE) begin

                case (PADDR[7:0])

                    ADDR_LOAD: begin

                        load_reg  <= PWDATA;
                        value_reg <= PWDATA;

                    end


                    ADDR_CONTROL: begin

                        enable     <= PWDATA[0];
                        irq_enable <= PWDATA[1];

                    end


                    default: begin
                    end

                endcase

            end


            // ---------------------------------------------
            // TIMER COUNT
            // ---------------------------------------------

            if (enable) begin

                if (value_reg > 0) begin

                    value_reg <= value_reg - 1'b1;

                end

                else begin

                    timeout <= 1'b1;

                    value_reg <= load_reg;

                end

            end


            // ---------------------------------------------
            // Clear timeout
            // ---------------------------------------------

            if (PSEL &&
                PENABLE &&
                PWRITE &&
                (PADDR[7:0] == ADDR_STATUS)) begin

                if (PWDATA[0])
                    timeout <= 1'b0;

            end

        end

    end


    // =====================================================
    // APB READ
    // =====================================================

    always_comb begin

        PRDATA = 32'd0;

        if (PSEL && PENABLE && !PWRITE) begin

            case (PADDR[7:0])

                ADDR_LOAD:
                    PRDATA = load_reg;

                ADDR_VALUE:
                    PRDATA = value_reg;

                ADDR_CONTROL:
                    PRDATA = {
                        30'd0,
                        irq_enable,
                        enable
                    };

                ADDR_STATUS:
                    PRDATA = {
                        31'd0,
                        timeout
                    };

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
    // INTERRUPT
    // =====================================================

    assign timer_irq = timeout && irq_enable;


endmodule