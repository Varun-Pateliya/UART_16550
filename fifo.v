`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.202524
// Module Name: fifo
// Project Name: UART_16550
// Description: Generic synchronous FIFO.
//              - Parameterizable width and depth.
//              - Implements circular buffer using read/write pointers.
//              - Provides FULL, EMPTY, and VALID_DATA_COUNT status signals.
// Dependencies:    No dependency
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////////

module fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 16
)(
    input CLK,                          // System Clock
    input RESETN,                       // System active-low Reset
    input RD_EN,                        // FIFO read enable
    input WR_EN,                        // FIFO write enable
    input [DATA_WIDTH - 1: 0] DATA_IN,  // FIFO input bus
    
    output FULL,                        // FIFO full flag
    output EMPTY,                       // FIFO empty flag
    output [$clog2(DEPTH) : 0] VALID_DATA_COUNT,
    output [DATA_WIDTH - 1: 0] DATA_OUT // FIFO output bus
    );

    // ------------------------------------------------------------
    // FIFO Memory
    // ------------------------------------------------------------
    reg [DATA_WIDTH - 1: 0] MEM [0 : DEPTH - 1];
        
    // Pointer width calculation
    localparam ptr_width = $clog2(DEPTH);
    
    // Read/Write pointers
    reg [ptr_width : 0] wr_ptr, rd_ptr;
    
    // ------------------------------------------------------------
    // Status Signals
    // ------------------------------------------------------------
    assign VALID_DATA_COUNT = wr_ptr - rd_ptr;
    wire fifo_empty = (rd_ptr == wr_ptr);
    wire fifo_full = (  (rd_ptr[ptr_width] != wr_ptr[ptr_width]) && 
                        (rd_ptr[ptr_width - 1 : 0] == wr_ptr[ptr_width - 1: 0]));
    assign FULL = fifo_full;
    assign EMPTY = fifo_empty;
    
    // ------------------------------------------------------------
    // Write Logic
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            wr_ptr <= {(ptr_width + 1){1'b0}};
        end else if(WR_EN && !fifo_full) begin
            wr_ptr <= wr_ptr + 1'b1;
            MEM[wr_ptr[ptr_width - 1: 0]] <= DATA_IN;
        end
    end
    
    // ------------------------------------------------------------
    // Read Logic
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            rd_ptr <= {(ptr_width + 1){1'b0}};
        end else if(RD_EN && !fifo_empty) begin
            rd_ptr <= rd_ptr + 1'b1;
        end
    end
    
    // ------------------------------------------------------------
    // Data Output
    // ------------------------------------------------------------
    assign DATA_OUT = MEM[rd_ptr[ptr_width - 1: 0]];
    
endmodule
