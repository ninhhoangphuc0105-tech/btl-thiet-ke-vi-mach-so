module apb_decoder (

    input logic [31:0] PADDR,

    input logic        PSEL,

    output logic       PSEL_GPIO,
    output logic       PSEL_UART,
    output logic       PSEL_TIMER

);

    always_comb begin

        PSEL_GPIO  = 1'b0;
        PSEL_UART  = 1'b0;
        PSEL_TIMER = 1'b0;


        if (PSEL) begin

            case (PADDR[11:8])

                4'h1:
                    PSEL_GPIO = 1'b1;

                4'h2:
                    PSEL_UART = 1'b1;

                4'h3:
                    PSEL_TIMER = 1'b1;

                default: begin

                    PSEL_GPIO  = 1'b0;
                    PSEL_UART  = 1'b0;
                    PSEL_TIMER = 1'b0;

                end

            endcase

        end

    end

endmodule