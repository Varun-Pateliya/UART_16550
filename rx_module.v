`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.2025
// Module Name: rx_module
// Project Name: UART_16550
// Description: UART Receiver module.
//              - Samples RX input at 16x oversampling rate.
//              - Detects start, data, parity, and stop bits.
//              - Handles frame errors, parity errors, break detection, and overrun.
//              - Provides timeout detection for received characters.
//              - Outputs received data, status flags, and handshake signals.
// Dependencies:    No dependency
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////

module rx_module(
    input CLK,                      // System clock
    input RESETN,                   // System active-low reset
    input BAUD_TICK_16x,            // 16x Baud rate
    input [1:0] CSZ,                // Character size
    input PEN,                      // Parity enable
    input EPS,                      // Even parity select
    input SPS,                      // Stick parity select
    input STB,                      // Stop bit select
    input RX_SFT_READED,            // RX shift register readed
    input RX,                       // RX pin
    input LSR_READ,                 // Line status register readed
    input FFE,                      // FIFO enable
    input FIFO_FULL,                // FIFO full flag
    input RBR_VALID,                // Receive Buffer is valid
    input RBR_READED,               // Receive Buffer readed
    
    output [7:0] RX_SFT_OUT,        // RX shift register out data
    output RX_SFT_VALID,            // RX shift register data valid
    output RX_TIME_OUT,             // RX pin not receive data timeout
    output FE,                      // Frame Error
    output PE,                      // Parity Error
    output BI,                      // Breal Indicator
    output OE                       // Overrun Error
    );
    
    // ------------------------------------------------------------
    // Local Parameters (State Machine)
    // ------------------------------------------------------------
    localparam ST_IDLE = 3'b000;    // Idle state
    localparam ST_START = 3'b001;   // Start state
    localparam ST_DATA = 3'b010;    // Data state
    localparam ST_PARITY = 3'b011;  // Parity state
    localparam ST_STOP = 3'b100;    // Stop state
    
    // ------------------------------------------------------------
    // Internal Registers
    // ------------------------------------------------------------
    reg [2:0] state;                // State register
    reg [7:0] rx_sft_reg;           // RX shift register
    reg [3:0] bit_count;            // Current bit count
    reg [3:0] total_bit;            // Total bit count
    reg two_stop_bit;               // two stop bit flag
    wire even_parity;               // even parity result
    reg [4:0] baud_count;           // Counting 16x baud rate
    
    // ------------------------------------------------------------
    // Error/Status flags
    // ------------------------------------------------------------
    reg parity_error;
    reg frame_error;
    reg break_detect;
    reg overrun_error;
    reg rx_sft_valid;
    reg parity_bit;
    reg time_out;
    
    reg [7:0] time_out_count;
    
    // ------------------------------------------------------------
    // Assign Outputs
    // ------------------------------------------------------------
    assign RX_SFT_OUT = rx_sft_reg;
    assign FE = frame_error;
    assign PE = parity_error;
    assign BI = break_detect;
    assign OE = overrun_error;
    assign RX_SFT_VALID = rx_sft_valid;
    assign even_parity = ^(rx_sft_reg);
    assign RX_TIME_OUT = time_out;
    
    wire [3:0] frame_bit;               // number of bits per frame
    reg [2:0] frame_count;              // 4 frame count for time out
    wire [7:0] one_frame_count;         // one frame time
    
    reg [7:0] break_count;              // track one frame time for break detection
    
    assign frame_bit =  1                   // start
                        + ( 5 + CSZ)        // data bits
                        + (PEN ? 1 : 0)     // parity
                        + (STB ? 2 : 1);    // stop
    
    assign one_frame_count = (frame_bit << 4);    
    
    // ------------------------------------------------------------
    // Break Detection Logic
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            break_detect <= 1'b0;
            break_count <= 8'h00;
        end else begin
            if(LSR_READ) begin
                break_count <= 8'h00;
                break_detect <= 1'b0;
            end
            if(BAUD_TICK_16x) begin
                if(RX) begin
                    break_count <= 8'h00;
                    break_detect <= 1'b0;
                end else begin
                    if(break_count > one_frame_count) begin
                        break_detect <= 1'b1;
                    end else begin
                        break_count <= break_count + 1'b1;
                    end
                end
            end
        end
    end
    
    // ------------------------------------------------------------
    // RX State Machine
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            state <= ST_IDLE;
            parity_bit <= 1'b0;
            frame_error <= 1'b0;
            parity_error <= 1'b0;
            overrun_error <= 1'b0;
            rx_sft_valid <= 1'b0;
            rx_sft_reg <= 8'h00;
            bit_count <= 4'h00;
            baud_count <= 5'h00;
            two_stop_bit <= 1'b0;
            total_bit <= 4'h0;
            time_out <= 1'b0;
            time_out_count <= 8'h00;
            frame_count <= 3'b000;
        end else begin
            // Clear valid after read
            if(RX_SFT_READED) begin
                rx_sft_valid <= 1'b0;
            end
            // Clear errors after LSR read
            if(LSR_READ) begin
                frame_error <= 1'b0;
                parity_error <= 1'b0;
                overrun_error <= 1'b0;
            end
            
            case (state)
            ST_IDLE :   begin
                        // Start bit detection
                        if(!RX ) begin
                            state <= ST_START;
                            baud_count <= 5'h00;
                            rx_sft_valid <= 1'b0;
                            time_out_count <= 8'h00;
                            time_out <= 1'b0;
                        end else begin
                            // Timeout tracking
                            if(RBR_VALID) begin
                                if(RBR_READED) begin
                                    time_out_count <= 8'h00;
                                    time_out <= 1'b0;
                                    frame_count <= 3'b000;
                                end else if(BAUD_TICK_16x && !time_out)begin
                                    if(frame_count == 3'b100) begin
                                        time_out <= 1'b1;
                                    end else if(time_out_count == one_frame_count) begin
                                        frame_count <= frame_count + 1'b1;
                                        time_out_count <= 8'h00;
                                    end else begin
                                        time_out_count <= time_out_count + 1;
                                    end
                                end
                            end else begin
                                time_out_count <= 8'h00;
                                time_out <= 1'b0;
                            end
                        end
                        end
            ST_START:   begin
                            if(BAUD_TICK_16x) begin
                                if(baud_count != 8) begin
                                    baud_count <= baud_count + 1;
                                end
                                else begin
                                    if(!RX) begin
                                        baud_count <= 5'h00;
                                        total_bit <=    CSZ == 2'b11 ? 4'h7 :
                                                        CSZ == 2'b10 ? 4'h6 :
                                                        CSZ == 2'b01 ? 4'h5 : 4'h4;
                                        bit_count <= 4'h0;
                                        state <= ST_DATA;
                                        rx_sft_reg <= 8'h00;
                                        two_stop_bit <= STB;
                                    end
                                    else begin
                                        state <= ST_IDLE;
                                    end
                                end
                            end
                        end
            ST_DATA :   begin
                            if(BAUD_TICK_16x) begin
                                if(baud_count != 15) begin
                                    baud_count <= baud_count + 5'h01;
                                end else begin
                                    rx_sft_reg[bit_count] <= RX;
                                    baud_count <= 5'b0;
                                    if(bit_count != total_bit) begin
                                        state <= ST_DATA;
                                        bit_count <= bit_count + 4'h1;
                                    end else begin
                                        rx_sft_valid <= 1'b1;
                                        if((FFE ? FIFO_FULL : RBR_VALID) && !overrun_error) begin
                                            overrun_error <= 1'b1;
                                        end
                                        if(PEN) begin
                                            state <= ST_PARITY;
                                        end else begin
                                            state <= ST_STOP;
                                            end
                                    end
                                end
                            end
                        end
            ST_PARITY:  begin
                            if(BAUD_TICK_16x) begin
                                if(baud_count != 15) begin
                                    baud_count <= baud_count + 5'h01;
                                end else begin
                                    baud_count <= 5'h00;
                                    state <= ST_STOP;
                                    if(!parity_error) begin
                                    parity_error <=     ({SPS, EPS} == 2'b00) ? !(even_parity == RX) : 
                                                        ({SPS, EPS} == 2'b01) ? !(even_parity != RX) :
                                                        ({SPS, EPS} == 2'b10) ? !(1'b1) : !(1'b0);
                                    end
                                    parity_bit <= RX;
                                end
                            end
                        end
            ST_STOP :   begin
                            if(BAUD_TICK_16x) begin
                                if(baud_count != 15) begin
                                    baud_count <= baud_count + 5'h01;
                                end else begin
                                    baud_count <= 0;
                                    if(!frame_error) begin
                                        frame_error <= !RX;
                                    end
                                    if(two_stop_bit) begin
                                        state <= ST_STOP;
                                        two_stop_bit <= 1'b0;
                                    end else begin
                                        state <= ST_IDLE;
                                    end
                                end
                            end
                        end
            default:    begin
                        
                        end
            endcase
        end
    end
endmodule
