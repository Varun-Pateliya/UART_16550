`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.2025
// Module Name: tx_module
// Project Name: UART_16550
// Description: UART Transmitter module.
//              - Implements start, data, optional parity, and stop bits.
//              - Supports variable character size (5-8 bits).
//              - Configurable parity (none, even, odd, stick).
//              - Handles single or two stop bits.
//              - Generates TX output and TX_BUSY flag.
//              - Provides LOAD_SFT signal to request new data.
// Dependencies:    No dependency
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////////


module tx_module (
    
    input CLK,                          // System clock
    input RESETN,                       // Active-low reset
    input BAUD_TICK,                    // Baud rate tick
    
    input [7:0] DATA_IN,                // TX data input
    input [1:0] CSZ,                    // Character size
    input PEN,                          // Parity enable
    input EPS,                          // Even parity select
    input SPS,                          // Stick parity select
    input STB,                          // Stop bit select
    input SB,                           // Set break
    input TX_DATA_VALID,                // Data valid
    
    output TX_BUSY,                     // TX module busy
    output LOAD_SFT,                    // Load TX shift register
    output TX                           // TX pin
    );
    
    // ------------------------------------------------------------
    // Local Parameters (State machine)
    // ------------------------------------------------------------
    localparam ST_IDLE      = 3'b000;   // Idle state
    localparam ST_START     = 3'b001;   // Start bit
    localparam ST_DATA      = 3'b010;   // data bits
    localparam ST_PARITY    = 3'b011;   // parity bit
    localparam ST_STOP      = 3'b100;   // stop bit
    
    // ------------------------------------------------------------
    // Internal Registers
    // ------------------------------------------------------------
    reg tx_pin;                         // TX-pin register
    reg [2:0] state;                    // State register
    reg [7:0] tx_shift_reg;             // TX shift register
    reg [3:0] bit_count;                // Bit counting register
    reg two_stop_bit;                   // Two stop bit transmit flag
    reg even_parity;                    // Even parity result
    reg load_sft;                       // Load TX sift flag
    reg tx_busy;                        // TX module busy in transmit
    
    // ------------------------------------------------------------
    // Output Assignments
    // ------------------------------------------------------------
    assign TX = tx_pin && !SB;
    assign TX_BUSY = tx_busy;
    assign LOAD_SFT = load_sft;
    
    // ------------------------------------------------------------
    // TX State Machine
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            tx_pin <= 1'b1;
            state <= ST_IDLE;
            tx_shift_reg <= 0;
            bit_count <= 0;
            tx_busy <= 0;
            two_stop_bit <= 0;
            load_sft <= 0;
            even_parity <= 0;
        end else begin
            case (state)
                ST_IDLE :   begin
                                if(TX_DATA_VALID) begin
                                    state <= ST_START;
                                    bit_count <= 4'h0;
                                    load_sft <= 1'b1;
                                    tx_busy <= 1'b1;
                                    end else if (BAUD_TICK) begin
                                        tx_busy <= 0;
                                end
                                
                            end
                ST_START:   begin
                                if(load_sft) begin
                                    tx_shift_reg <= DATA_IN;
                                    even_parity <= ^(DATA_IN);
                                    load_sft <= 1'b0;
                                end
                                if(BAUD_TICK) begin
                                    tx_pin <= 1'b0;
                                    bit_count <=  CSZ == 2'b11 ? 4'h7 :
                                                  CSZ == 2'b10 ? 4'h6 :
                                                  CSZ == 2'b01 ? 4'h5 :
                                                                 4'h4;
                                    two_stop_bit <= STB;
                                    state <= ST_DATA;
                                end
                            end
                ST_DATA :   begin
                                if(BAUD_TICK)  begin
                                    tx_pin <= tx_shift_reg[0];
                                    bit_count <= bit_count - 1'b1;
                                    tx_shift_reg <= tx_shift_reg >> 1'b1;
                                    if (bit_count == 0) begin
                                        bit_count <= 4'h0;
                                        if(PEN) begin
                                            state <= ST_PARITY;
                                        end else begin
                                            state <= ST_STOP;
                                        end
                                    end
                                end
                            end
                ST_PARITY:  begin
                                if(BAUD_TICK) begin
                                    tx_pin <= ({SPS, EPS} == 2'b00) ? even_parity : 
                                              ({SPS, EPS} == 2'b01) ? ~even_parity :
                                              ({SPS, EPS} == 2'b10) ? 1'b1 : 1'b0;
                                    state <= ST_STOP;
                                end
                            end
                ST_STOP:    begin
                                if(BAUD_TICK) begin
                                    tx_pin <= 1'b1;
                                    if(two_stop_bit) begin
                                        state <= ST_STOP;
                                        two_stop_bit <= 1'b0;
                                    end else begin
                                        state <= ST_IDLE;
                                    end
                                end
                            end
                default :   begin
                                state <= ST_IDLE;
                            end
            endcase
        end
    end
endmodule
