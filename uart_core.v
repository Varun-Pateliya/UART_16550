`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.2025
// Module Name: uart_core
// Project Name: UART_16550
// Description: Core of the UART16550.
//               - Instantiates TX, RX, FIFOs, and baud rate generator.  
//               - Manages LSR (status), IIR (interrupts), and IRQ logic.  
//               - Provides handshake with APB slave registers (THR, RBR).
// Dependencies:    uart_core,
//                  tx_module,
//                  rx_module,
//                  fifo,
//                  baud_rate
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////////

module uart_core (  
    
    input CLK,
    input RESETN,
    
    // ------------------------------------------------------------
    // APB Slave Register Inputs
    // ------------------------------------------------------------
    input [7:0] THR,                        // Transmit Holding Register
    input [7:0] IER,                        // Interrupt Enable Register
    input [7:0] FCR,                        // FIFO Control Register
    input [7:0] LCR,                        // Line Control Register
    input [7:0] DLL,                        // Divisor Latch Low
    input [7:0] DLM,                        // Divisor Latch High
    
    // ------------------------------------------------------------
    // APB Slave Register Outputs
    // ------------------------------------------------------------
    output reg [7:0] RBR,                      // Receive Buffer Register
    output [7:0] IIR,                       // Interrupt Identification Register
    output [7:0] LSR,                       // Line Status Register
    
    // ------------------------------------------------------------
    // UART Serial Interface
    // ------------------------------------------------------------
    input RX,                               // UART receive pin
    output TX,                              // UART transmit pin
    
    // ------------------------------------------------------------
    // Interrupt + Handshake Signals
    // ------------------------------------------------------------
    output IRQ,                             // UART interrupt
    input RBR_READ,                         // APB read from RBR
    input LSR_READ,                         // APB read from LSR
    input THR_VALID,                        // APB write to THR
    input IIR_READ,                         // APB read from IIR
    output THR_READ                         // TX has consumed data from THR
  );
    
    // ------------------------------------------------------------
    // Interrupt Enable Register decoding
    // ------------------------------------------------------------
    wire ERBI  = IER[0]; // Enable Received Data Available Interrupt
    wire ETBEI = IER[1]; // Enable Transmitter Holding Register Empty Interrupt
    wire ELSI  = IER[2]; // Enable Receiver Line Status Interrupt
    
    // ------------------------------------------------------------
    // FIFO Control Register decoding
    // ------------------------------------------------------------
    wire FFE = FCR[0];                   // FIFO Enable
    wire RXFR = FCR[1];                  // RX FIFO Reset
    wire TXFR = FCR[2];                  // TX FIFO Reset
    wire RXTL0 = FCR[6];                 // RX FIFO Triger Level bit 0
    wire RXTL1 = FCR[7];                 // RX FIFO Triger Level bit 1
    
    // ------------------------------------------------------------
    // Line Status Register bits
    // -----------------------------------------------------------
    wire DR;                            // Data Ready
    wire OE;                            // Overrun Error
    wire PE;                            // Parity Error
    wire FE;                            // Framing Error
    wire BI;                            // Break Indicator
    wire THRE;                          // Transmit Holding Register Empty
    wire TEMT;                          // Transmit Empty
    wire FIER;                          // FIFO error Indicator (parity /framing /Break)
    
    // Map status bits into LSR
    assign LSR[0] = DR;
    assign LSR[1] = OE;
    assign LSR[2] = PE;
    assign LSR[3] = FE;
    assign LSR[4] = BI;
    assign LSR[5] = THRE;
    assign LSR[6] = TEMT;
    assign LSR[7] = FIER;
    
    // FIFO error indicator is active only if FIFO is enabled
    assign FIER = FFE ? (FE || BI || PE) : 1'b0;
    
    // ------------------------------------------------------------
    // Interrupt Identification Register (IIR)
    // ------------------------------------------------------------
    reg         IPEND;                  // Interrupt pending (0- pending, 1- none)
    reg [2:0]   ICODE;                  // Encoded Interrrupt
    wire        RX_DATA_READY_TRIG;     // RX FIFO triger reached
    
    // Receiver timeout detection (no activity for 4 character times)
    wire RX_TIME_OUT;
    
    // THRE interrupt enable latch
    reg ENABLE_THRE;
    
    // IIR output mapping
    assign IRQ      = ~IPEND;           // IRQ is active low-pending
    assign IIR[0]   = IPEND;
    assign IIR[3:1] = ICODE;
    assign IIR[5:4] = 2'b00;            // Reserved
    assign IIR[7:6] = {FFE, FFE};       // FIFO enabled indicator
    
    // Interrupt detection conditions
    wire LSI_DETECT = ELSI && (FE || BI || PE || OE);   // Line status interrupt
    wire FTI_DETECT = (ERBI && RX_DATA_READY_TRIG);     // RX data ready
    wire RBI_DETECT = (ERBI && RX_TIME_OUT);            // RX timeout
    wire TBEI_DETECT = (ETBEI && THRE && ENABLE_THRE);  // THR empty
    
    // ------------------------------------------------------------
    // Priority encoder for interrupts
    // Priority: LSI > RX data ready > Timeout > THRE
    // ------------------------------------------------------------
    always @(*) begin
        casex({LSI_DETECT, FTI_DETECT, RBI_DETECT, TBEI_DETECT})
            4'b1??? : {ICODE, IPEND} = 4'b0110; // Line status interrupt
            4'b01?? : {ICODE, IPEND} = 4'b0100; // RX data available
            4'b001? : {ICODE, IPEND} = 4'b1100; // RX timeout
            4'b0001 : {ICODE, IPEND} = 4'b0010; // THR empty
            default : {ICODE, IPEND} = 4'b0001; // No interrupt
        endcase
    end
    
    // ------------------------------------------------------------
    // Line Control Register decoding
    // ------------------------------------------------------------
    wire WLS0 = LCR[0]; // Word Length Select Bit 0
    wire WLS1 = LCR[1]; // Word Length Select Bit 1
    wire STB  = LCR[2]; // Stop Bits
    wire PEN  = LCR[3]; // Parity Enable
    wire EPS  = LCR[4]; // Even Parity
    wire SPS  = LCR[5]; // Stick Parity
    wire SB   = LCR[6]; // Break Control
    wire DLAB = LCR[7]; // Divisor Latch Access Bit
    
    // ------------------------------------------------------------
    // Baud Rate Generator signals
    // ------------------------------------------------------------
    wire BAUD_TICK;      // 1x baud tick
    wire BAUD_TICK_16x;  // 16x baud tick for oversampling
    
    // ------------------------------------------------------------
    // TX FIFO signals
    // ------------------------------------------------------------
    wire TX_FIFO_RD_EN;
    wire TX_FIFO_WR_EN;
    wire TX_FIFO_FULL;
    wire TX_FIFO_EMPTY;
    wire [7:0] TX_FIFO_DATA_OUT;
    
    // ------------------------------------------------------------
    // RX FIFO signals
    // ------------------------------------------------------------
    wire RX_FIFO_RD_EN;
    wire RX_FIFO_WR_EN;
    wire RX_FIFO_FULL;
    wire RX_FIFO_EMPTY;
    wire [4:0] RX_FIFO_VALID_DATA_COUNT;
    wire [7:0] RX_FIFO_DATA_OUT;
    
    // ------------------------------------------------------------
    // RX module signals
    // ------------------------------------------------------------
    wire RX_SFT_VALID;       // RX shift register valid
    wire LOAD_RBR;           // Load into Receive Buffer
    wire RX_SFT_READED;      // RX shift register consumed
    wire [7:0] RX_SFT;       // RX shift register data
    reg  RBR_VALID;          // RBR has valid data
    
    // ------------------------------------------------------------
    // TX module signals
    // ------------------------------------------------------------
    wire TX_DATA_VALID;      // THR/TX FIFO has valid data
    wire [7:0] TX_DATA_IN;   // TX shift register input
    wire LOAD_TX_SFT;        // Load TX shift register
    wire TX_BUSY;            // TX shift in progress
    
    // ------------------------------------------------------------
    // RX FIFO Trigger logic (based on FCR[7:6] trigger level)
    // ------------------------------------------------------------
    assign RX_DATA_READY_TRIG =   !FFE ? RBR_VALID :
                    ({RXTL1, RXTL0} == 2'b00) ? (!RX_FIFO_EMPTY || RBR_VALID) : 
                    ({RXTL1, RXTL0} == 2'b01) ? (RX_FIFO_VALID_DATA_COUNT > 5'h03) :
                    ({RXTL1, RXTL0} == 2'b10) ? (RX_FIFO_VALID_DATA_COUNT > 5'h07) : 
                                                (RX_FIFO_VALID_DATA_COUNT > 5'h0E);
    
    // ------------------------------------------------------------
    // Submodule Instantiations
    // ------------------------------------------------------------
    baud_rate baud_rate_inst (
        .CLK(CLK),
        .RESETN(RESETN),
        .DIVISOR({DLM, DLL}),
        .BAUD_TICK(BAUD_TICK),
        .BAUD_TICK_16x(BAUD_TICK_16x)
    );
    
    tx_module tx_module_inst (
        CLK, RESETN, BAUD_TICK, TX_DATA_IN,
        {WLS1, WLS0}, PEN, EPS, SPS, STB, SB,
        TX_DATA_VALID,
        TX_BUSY, LOAD_TX_SFT, TX
    );
    
    rx_module rx_module_inst (
        CLK, RESETN, BAUD_TICK_16x,
        {WLS1, WLS0}, PEN, EPS, SPS, STB,
        RX_SFT_READED, RX, LSR_READ,
        FFE, RX_FIFO_FULL, RBR_VALID, RBR_READ,
        RX_SFT, RX_SFT_VALID, RX_TIME_OUT,
        FE, PE, BI, OE
    );
    
    fifo TX_FIFO (
        .CLK(CLK),
        .RESETN(~TXFR && RESETN),
        .RD_EN(TX_FIFO_RD_EN),
        .WR_EN(TX_FIFO_WR_EN),
        .DATA_IN(THR),
        .FULL(TX_FIFO_FULL),
        .EMPTY(TX_FIFO_EMPTY),
        .VALID_DATA_COUNT(),
        .DATA_OUT(TX_FIFO_DATA_OUT)
    );
    
    fifo RX_FIFO (
        .CLK(CLK),
        .RESETN(~RXFR && RESETN),
        .RD_EN(RX_FIFO_RD_EN),
        .WR_EN(RX_FIFO_WR_EN),
        .DATA_IN(RX_SFT),
        .FULL(RX_FIFO_FULL),
        .EMPTY(RX_FIFO_EMPTY),
        .VALID_DATA_COUNT(RX_FIFO_VALID_DATA_COUNT),
        .DATA_OUT(RX_FIFO_DATA_OUT)
    );
    
    // ------------------------------------------------------------
    // Receive Buffer Register (RBR) handling
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(!RESETN) begin
            RBR_VALID <= 1'b0;
        end else begin
            if(FFE) begin
                if(LOAD_RBR) begin
                    RBR_VALID <= 1'b1;
                    RBR <= RX_FIFO_DATA_OUT;
                end else if(RBR_READ) begin
                    RBR_VALID <= 1'b0;
                end
            end else begin
                if(LOAD_RBR) begin
                    RBR_VALID <= 1'b1;
                    RBR <= RX_SFT;
                end else if(RBR_READ) begin
                    RBR_VALID <= 1'b0;
                end
            end
        end
    end
    
    // ------------------------------------------------------------
    // THRE interrupt enable logic
    // ------------------------------------------------------------
    always @ (posedge CLK or negedge RESETN) begin
        if(RESETN) begin
            ENABLE_THRE <= 1'b0;
        end else begin
            if(ETBEI) begin
                if(TBEI_DETECT) begin
                    if(IIR_READ) begin
                        ENABLE_THRE <= 1'b0;
                    end
                end
                else  begin
                    if(THR_VALID || (FFE && !TX_FIFO_EMPTY)) begin
                        ENABLE_THRE <= 1'b1;
                    end
                end
            end else begin
                ENABLE_THRE <= 1'b0;
            end
        end
    end
    
    // ------------------------------------------------------------
    // FIFO Handshakes and TX/RX datapath connections
    // ------------------------------------------------------------
    assign TX_FIFO_RD_EN = FFE && LOAD_TX_SFT;
    assign TX_FIFO_WR_EN = FFE && THR_VALID && !TX_FIFO_FULL;
    assign THR_READ = FFE ? TX_FIFO_WR_EN : LOAD_TX_SFT;
    
    assign RX_FIFO_RD_EN = FFE && ((RBR_READ) || (!RBR_VALID)) && !RX_FIFO_EMPTY;
    assign RX_FIFO_WR_EN = FFE && !RX_FIFO_FULL && RX_SFT_VALID;
    
    assign TX_DATA_IN = FFE ? TX_FIFO_DATA_OUT : THR;
    assign TX_DATA_VALID = FFE ? !TX_FIFO_EMPTY : THR_VALID;
    
    assign RX_SFT_READED = FFE ? RX_FIFO_WR_EN : LOAD_RBR;
    assign LOAD_RBR = ((RBR_READ) || (!RBR_VALID)) && (FFE ? !RX_FIFO_EMPTY : RX_SFT_VALID);
    
    // ------------------------------------------------------------
    // Line Status Flags
    // ------------------------------------------------------------
    assign THRE = FFE ? TX_FIFO_EMPTY : !THR_VALID;
    assign TEMT = FFE ? !TX_BUSY && TX_FIFO_EMPTY : !TX_BUSY && !THR_VALID;
    assign DR = (FFE && !RX_FIFO_EMPTY) || RBR_VALID;
    
endmodule
