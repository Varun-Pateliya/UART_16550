`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.2025
// Module Name: apb_slave
// Project Name: UART_16550
// Description: apb slave interface module
//                  - Contains memory-mapped standard register of UART16550
//                  - Instantiates uart_core
// Dependencies:    uart_core,
//                  tx_module,
//                  rx_module,
//                  fifo,
//                  baud_rate
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////////


module apb_slave #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    // ------------------------------------------------------------
    // APB Interface
    // ------------------------------------------------------------
    input  wire                  PCLK,     // APB clock
    input  wire                  PRESETN,  // Active-low reset
    input  wire [ADDR_WIDTH-1:0] PADDR,    // APB address bus
    input  wire                  PSEL,     // Slave select
    input  wire                  PENABLE,  // Transfer enable
    input  wire                  PWRITE,   // Write control
    input  wire [DATA_WIDTH-1:0] PWDATA,   // Write data bus
    output reg                   PREADY,   // Ready signal
    output reg  [DATA_WIDTH-1:0] PRDATA,   // Read data bus

    // ------------------------------------------------------------
    // UART External Interface
    // ------------------------------------------------------------
    output wire                  TX,       // Transmit pin
    input  wire                  RX,       // Receive pin
    output wire                  IRQ       // Interrupt request
);

    // ------------------------------------------------------------
    // UART Registers Mapping (16550 standard registers)
    // ------------------------------------------------------------
    reg  [7:0] thr_reg;   // THR - Transmit Holding Register
    wire [7:0] rbr_data;  // RBR - Receive Buffer Register
    reg  [7:0] ier_reg;   // IER - Interrupt Enable Register
    wire [7:0] iir_data;  // IIR - Interrupt Identification Register
    reg  [7:0] fcr_reg;   // FCR - FIFO Control Register
    reg  [7:0] lcr_reg;   // LCR - Line Control Register
    wire [7:0] lsr_data;  // LSR - Line Status Register
    reg  [7:0] scr_reg;   // SCR - Scratch Register
    reg  [7:0] dll_reg;   // DLL - Divisor Latch Low
    reg  [7:0] dlm_reg;   // DLM - Divisor Latch High

    // ------------------------------------------------------------
    // APB Access Decode (Write/Read Strobes)
    // ------------------------------------------------------------    
    wire iir_read  = !PWRITE && (PADDR[4:0] == 5'h08) && PENABLE && PSEL; // IIR read
    wire thr_write =  PWRITE && !lcr_reg[7] && (PADDR[4:0] == 5'h00) && PENABLE && PSEL; // THR write
    wire rbr_read  = !PWRITE && !lcr_reg[7] && (PADDR[4:0] == 5'h00) && PENABLE && PSEL; // RBR read
    wire lsr_read  = !PWRITE && (PADDR[4:0] == 5'h14) && PENABLE && PSEL;                // LSR read
    reg  thr_valid; // Indicates THR has valid data
    wire thr_read;  // Handshake to core
    
    // ------------------------------------------------------------
    // THR Valid Tracking
    // ------------------------------------------------------------
    always @ (posedge PCLK or negedge PRESETN) begin
        if(!PRESETN) begin
            thr_valid <= 1'b0;
        end else begin
            if(thr_write) begin
                thr_valid <= 1'b1;
            end else if(thr_read) begin
                thr_valid <= 1'b0;
            end
        end
    end

    // ------------------------------------------------------------
    // UART Core Instance
    // ------------------------------------------------------------
    uart_core uart_core_inst (
        .CLK       (PCLK),
        .RESETN    (PRESETN),
        .THR       (thr_reg),
        .IER       (ier_reg),
        .FCR       (fcr_reg),
        .LCR       (lcr_reg),
        .DLL       (dll_reg),
        .DLM       (dlm_reg),
        .RBR       (rbr_data),
        .LSR       (lsr_data),
        .IIR       (iir_data),
        .RX        (RX),
        .TX        (TX),
        .IRQ       (IRQ),
        .RBR_READ  (rbr_read),
        .LSR_READ  (lsr_read),
        .THR_VALID (thr_valid),
        .IIR_READ  (iir_read),
        .THR_READ  (thr_read)
    );

    // ------------------------------------------------------------
    // APB Write Operation
    // ------------------------------------------------------------
    always @(posedge PCLK or negedge PRESETN) begin
        if (!PRESETN) begin
            // Reset registers
            thr_reg  <= 8'h00;
            ier_reg  <= 8'h00;
            fcr_reg  <= 8'h00;
            lcr_reg  <= 8'h00;
            scr_reg  <= 8'h00;
            dll_reg  <= 8'h00;
            dlm_reg  <= 8'h00;
            PREADY   <= 1'b0;
        end else begin
            PREADY  <= 1'b1;   // Always ready
            if (PSEL && PENABLE && PWRITE) begin
                case (PADDR[4:0])
                    5'h00: begin
                        if (lcr_reg[7]) dll_reg <= PWDATA[7:0];
                        else            thr_reg <= PWDATA[7:0];
                    end
                    5'h04: begin
                        if (lcr_reg[7]) dlm_reg <= PWDATA[7:0];
                        else            ier_reg <= PWDATA[7:0];
                    end
                    5'h08: fcr_reg <= PWDATA[7:0];
                    5'h0C: lcr_reg <= PWDATA[7:0];
                    5'h1C: scr_reg <= PWDATA[7:0];
                endcase
            end
        end
    end 
    
    // ------------------------------------------------------------
    // APB Read Operation
    // ------------------------------------------------------------
    always @ (*) begin
        if(PSEL && PENABLE && !PWRITE) begin
            case (PADDR[4:0])
                5'h00: begin
                    if (lcr_reg[7]) PRDATA = {24'h0, dll_reg}; // DLL
                    else            PRDATA = {24'h0, rbr_data}; // RBR
                end
                5'h04: begin
                    if (lcr_reg[7]) PRDATA = {24'h0, dlm_reg}; // DLM
                    else            PRDATA = {24'h0, ier_reg}; // IER
                end
                5'h08: PRDATA = {24'h0, iir_data}; // Interrupt ID
                5'h0C: PRDATA = {24'h0, lcr_reg}; // Line Control
                5'h14: PRDATA = {24'h0, lsr_data}; // Line Status
                5'h1C: PRDATA = {24'h0, scr_reg}; // Scratch Register
                default: PRDATA  = {DATA_WIDTH{1'b0}};
            endcase
        end else begin
            PRDATA = {DATA_WIDTH{1'b0}};
        end
    end

endmodule
