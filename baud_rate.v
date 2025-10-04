`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.2025
// Module Name: baud_rate
// Project Name: UART_16550
// Description: Baud rate generator for UART.
//              - Generates 1x baud tick for transmitter/receiver timing.
//              - Generates 16x baud tick for receiver oversampling.
//              - Configurable through 16-bit divisor latch (DLL/DLM).
//              - Ensures minimum divisor of 1 to prevent lock-up.
// Dependencies:    No dependency
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////////


module baud_rate(
    input CLK,                  // System Clock
    input RESETN,                // System Reset
    input [15:0] DIVISOR,       // Baud Rate Divisor
    
    output BAUD_TICK,           // Baud Rate Signal
    output BAUD_TICK_16x        // Baud Rate 16x Signal for Sampling
    );
    
    // ------------------------------------------------------------
    // Internal Registers
    // ------------------------------------------------------------
    reg baud_tick;
    reg baud_tick_16x;
    reg [15:0] count_16x;
    reg [3:0] count;
    
    wire [15:0] effective_divisor = (DIVISOR == 0) ? 16'h0001 : DIVISOR;
    
    // ------------------------------------------------------------
    // Assign Outputs
    // ------------------------------------------------------------
    assign BAUD_TICK = baud_tick;
    assign BAUD_TICK_16x = baud_tick_16x;
    
    // ------------------------------------------------------------
    // Clock Divider Logic
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            baud_tick <= 1'b0;
            baud_tick_16x <= 1'b0;
            count_16x <= 16'h0000;
            count <= 4'h0;
        end else begin
            if(count_16x != effective_divisor - 1) begin
                count_16x <= count_16x + 1'b1;
                baud_tick <= 1'b0;
                baud_tick_16x <= 1'b0;
            end else begin
                baud_tick_16x <= 1'b1;
                count_16x <= 16'h0000;
                if(count != 15) begin
                    count <= count + 1'b1;
                end else begin
                    baud_tick <= 1'b1;
                    count <= 4'h0;
                end
            end
        end
    end
endmodule
