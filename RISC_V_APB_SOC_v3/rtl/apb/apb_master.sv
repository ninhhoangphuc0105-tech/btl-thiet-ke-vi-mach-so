module apb_master (
    input  logic        PCLK,
    input  logic        PRESETn,

    // =====================================================
    // CPU / MEMORY INTERFACE
    // =====================================================

    input  logic        req,
    input  logic        write,

    input  logic [31:0] addr,
    input  logic [31:0] wdata,

    output logic [31:0] rdata,
    output logic        done,
    output logic        stall,

    // =====================================================
    // APB MASTER SIGNALS
    // =====================================================

    output logic [31:0] PADDR,
    output logic [31:0] PWDATA,
    output logic        PWRITE,
    output logic        PSEL,
    output logic        PENABLE,

    // =====================================================
    // APB SLAVE RESPONSE
    // =====================================================

    input  logic [31:0] PRDATA,
    input  logic        PREADY,
    input  logic        PSLVERR
);

    // =====================================================
    // APB STATES
    // =====================================================

    typedef enum logic [1:0] {
        IDLE   = 2'b00,
        SETUP  = 2'b01,
        ACCESS = 2'b10
    } state_t;

    state_t state;
    state_t next_state;


    // =====================================================
    // HOLD REQUEST INFORMATION
    // =====================================================

    logic [31:0] addr_reg;
    logic [31:0] wdata_reg;
    logic        write_reg;


    // =====================================================
    // STATE REGISTER
    // =====================================================

    always_ff @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin

            state     <= IDLE;

            addr_reg  <= 32'd0;
            wdata_reg <= 32'd0;
            write_reg <= 1'b0;

        end
        else begin

            state <= next_state;

            // Ch? nh?n request m?i khi ?ang IDLE
            if ((state == IDLE) && req) begin

                addr_reg  <= addr;
                wdata_reg <= wdata;
                write_reg <= write;

            end

        end

    end


    // =====================================================
    // NEXT STATE LOGIC
    // =====================================================

    always_comb begin

        next_state = state;

        case (state)

            IDLE: begin

                if (req)
                    next_state = SETUP;

            end


            SETUP: begin

                next_state = ACCESS;

            end


            ACCESS: begin

                // PREADY = 0:
                // ti?p t?c gi? ACCESS

                if (PREADY)
                    next_state = IDLE;

            end


            default: begin

                next_state = IDLE;

            end

        endcase

    end


    // =====================================================
    // APB OUTPUT
    // =====================================================

    always_comb begin

        PADDR   = addr_reg;
        PWDATA  = wdata_reg;
        PWRITE  = write_reg;

        PSEL    = 1'b0;
        PENABLE = 1'b0;


        // APB SETUP
        if (state == SETUP) begin

            PSEL    = 1'b1;
            PENABLE = 1'b0;

        end


        // APB ACCESS
        else if (state == ACCESS) begin

            PSEL    = 1'b1;
            PENABLE = 1'b1;

        end

    end


    // =====================================================
    // CPU RESPONSE
    // =====================================================

    always_comb begin

        rdata = PRDATA;

        done  = 1'b0;
        stall = 1'b0;


        // Transaction hoàn thành
        if ((state == ACCESS) && PREADY) begin

            done = 1'b1;

        end


        // ?ang ch? Slave
        if ((state == ACCESS) && !PREADY) begin

            stall = 1'b1;

        end

    end

endmodule