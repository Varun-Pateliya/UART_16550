`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Varun Pateliya
// Create Date: 13.08.2025
// Module Name: tb_uart_16550
// Project Name: UART_16550
// Description: Testbench for UART16550.
//                  - Create task for read and write from uart register through apb_slave
//                  - Provide interrupt handler
// Dependencies:    apb_slave,
//                  uart_core,
//                  tx_module,
//                  rx_module,
//                  fifo,
//                  baud_rate
// Revision: Revision 0.01 - File Created
//////////////////////////////////////////////////////////////////////////////////


module tb_uart_16550;
    
    // ---------------------------------------------------------------------------
    // APB Interface Signals
    // ---------------------------------------------------------------------------
    logic           presetn;        // APB active-low reset
    logic           pclk;           // APB clock
    logic           pready;         // APB slave ready
    logic   [31:0]  prdata;         // APB read data bus
    logic           psel;           // APB slave select
    logic           penable;        // APB slave enable
    logic   [31:0]  paddr;          // APB address bus
    logic   [31:0]  pwdata;         // APB write data bus
    logic           pwrite;         // APB write/read
    
    // ---------------------------------------------------------------------------
    // UART Specific Signals
    // ---------------------------------------------------------------------------
    logic           irq;            // UART interrupt
    logic           rx;             // UART receive pin
    logic           tx;             // UART transmit pin
    
    // ------------------------------------------------------------
    // UART Register Addresses (APB mapped)
    // ------------------------------------------------------------
    localparam RBR_ADDR = 32'h0000_0000; // Receive Buffer Register
    localparam THR_ADDR = 32'h0000_0000; // Transmit Holding Register
    localparam DLL_ADDR = 32'h0000_0000; // Divisor Latch Low
    localparam DLM_ADDR = 32'h0000_0004; // Divisor Latch High
    localparam IER_ADDR = 32'h0000_0004; // Interrupt Enable Register
    localparam IIR_ADDR = 32'h0000_0008; // Interrupt Identification Register
    localparam FCR_ADDR = 32'h0000_0008; // FIFO Control Register
    localparam LCR_ADDR = 32'h0000_000C; // Line Control Register
    localparam LSR_ADDR = 32'h0000_0014; // Line Status Register
    
    
    // ------------------------------------------------------------
    // Simulation Variables
    // ------------------------------------------------------------
    reg [15:0] divisor = 100_000_000 / (9600 * 16);  // Baud divisor
    integer i, j;                                    // Iterators
    initial j = 0;
    string tx_message = "Let's Do It";            // Message to send
    byte    rx_data;                                 // Temporary read buffer
    byte    rx_buffer[0:15];                         // Received message buffer
   
    // ------------------------------------------------------------
    // Task: APB Write
    // Description: Perform a single APB write cycle
    // ------------------------------------------------------------
    task automatic apb_write(input [31:0] addr, input [31:0] data);
        @(posedge pclk);
        psel    <= 1;
        pwrite  <= 1;
        penable <= 0;
        pwdata  <= data;
        paddr   <= addr;
        @(posedge pclk);
        penable <= 1;
        @(posedge pclk);
        penable <= 0;
        psel    <= 0;
        pwrite  <= 0;
        paddr   <= '0;
        pwdata  <= '0;
    endtask
    
    // ------------------------------------------------------------
    // Task: APB Read
    // Description: Perform a single APB read cycle
    // ------------------------------------------------------------
    task automatic apb_read(input [31:0] addr);
        @(posedge pclk);
        psel    <= 1;
        penable <= 0;
        pwrite  <= 0;
        paddr   <= addr;
        @(posedge pclk);
        penable <= 1;
        @(posedge pclk);
        rx_data <= prdata[7:0];
        psel    <= 0;
        penable <= 0;
        @(posedge pclk);
    endtask
    
    // ------------------------------------------------------------
    // DUT: APB Slave with UART16550
    // ------------------------------------------------------------
    apb_slave #(.ADDR_WIDTH(32), .DATA_WIDTH(32)) 
    apb_uart_inst (
        .PCLK     (pclk),
        .PRESETN  (presetn),
        .PADDR    (paddr),
        .PSEL     (psel),
        .PENABLE  (penable),
        .PWRITE   (pwrite),
        .PWDATA   (pwdata),
        .PREADY   (pready),
        .PRDATA   (prdata),
        .TX       (tx),
        .RX       (rx),
        .IRQ      (irq)
    );
    
    // ------------------------------------------------------------
    // Clock Generation
    // ------------------------------------------------------------
    initial begin
        pclk = 0;
        forever #5 pclk = ~pclk; // 100 MHz clock
    end
    
    // ------------------------------------------------------------
    // Reset Generation
    // ------------------------------------------------------------
    initial begin
        presetn = 0;
        #20 presetn = 1;
    end
    
    // ------------------------------------------------------------
    // Loopback: Connect TX back to RX
    // ------------------------------------------------------------
    always_comb rx = tx;
    
    // ------------------------------------------------------------
    // Stimulus: Configure UART and send data
    // ------------------------------------------------------------
    initial begin
        // Reset APB controls
        pwrite  = 0;
        psel    = 0;
        penable = 0;
        paddr   = 0;
        pwdata  = 0;
        @(posedge presetn);
        #50;
        @(posedge pclk);
        // Set DLAB to access divisor registers
        apb_write(LCR_ADDR, 32'h00000080);
        apb_write(DLL_ADDR, {24'h0, divisor[7:0]}); 
        apb_write(DLM_ADDR, {24'h0, divisor[15:8]});
        
        // Enable FIFO, set RX trigger at 4 chars
        apb_write(FCR_ADDR, 32'h00000041);
        
        // Disable DLAB, set word length = 8 bits, 1 stop bit, parity = enabled (stick = 1)
        apb_write(LCR_ADDR, 32'h0000002B);
        
        // Enable THR Empty, RX Data Available, and Line Status interrupts
        apb_write(IER_ADDR, 32'h00000007);
        
        // Write message into THR
        for (i = 0; (tx_message[i] != "\0"); i++) begin
            apb_write(THR_ADDR, tx_message[i]);
        end
    end
    
    // ------------------------------------------------------------
    // Interrupt Handler
    // ------------------------------------------------------------
    always @(posedge pclk) begin
        if (irq) begin
            apb_read(IIR_ADDR);
            case (rx_data[3:0])
                4'b0010: begin
                    $display("\n[INTERRUPT] THR Empty - Transmission complete.");
                    apb_write(IER_ADDR, 32'h00000001); // Only enable RX interrupt after TX done
                end
                
                4'b0100: begin
                    $display("\n[INTERRUPT] RX FIFO Triggered - >= 4 chars received.");
                    repeat(4) begin
                        apb_read(RBR_ADDR);
                        rx_buffer[j] <= rx_data;
                        j++;
                        $display("RX Data: \"%c\"", rx_data);
                    end
                end
                
                4'b1100: begin
                    $display("\n[INTERRUPT] RX Timeout - Reading remaining data...");
                    do begin
                        apb_read(RBR_ADDR);
                        rx_buffer[j] <= rx_data;
                        j++;
                        $display("RX Data: \"%c\"", rx_data);
                        apb_read(LSR_ADDR);
                    end while (rx_data[0]); // Keep reading until LSR shows no more data
                    $display("\n>>> RX Complete. Message: %s", rx_buffer);
                end
                
                default: begin
                    $display("\n[ERROR] Unexpected interrupt condition!");
                    $finish;
                end
            endcase
        end
    end
endmodule
