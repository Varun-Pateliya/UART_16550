# UART_16550

RTL design of a **UART-16550** core.

## Table of Contents

- [Overview](#overview)  
- [Features](#features)  
- [Repository Structure](#repository-structure)  
- [Usage / Simulation](#usage--simulation)  
- [Module Descriptions](#module-descriptions)

## Overview

This project provides a Register-Transfer Level (RTL) implementation of a **UART-16550** core in Verilog / SystemVerilog. It includes transmit, receive, FIFOs, baud rate generator, and APB slave interface.

The design is useful for embedding into FPGA or ASIC systems, or as a learning project to understand UART internals.

## Features

- Full UART-16550 style functionality  
- Transmit (TX) and Receive (RX) modules  
- FIFO buffer (for both TX and RX)  
- Baud rate generation  
- APB (Advanced Peripheral Bus) slave interface  
- Testbench provided (`tb_uart_16550.sv`) for simulation  

---

## Repository Structure
```
UART_16550/
├── apb_slave.v
├── baud_rate.v
├── fifo.v
├── rx_module.v
├── tx_module.v
├── uart_core.v
├── tb_uart_16550.sv
├── .gitattributes
└── README.md
```
---

- `uart_core.v` — top-level integration of TX, RX, FIFO, APB interface, etc.  
- `tx_module.v` / `rx_module.v` — transmit / receive logic  
- `fifo.v` — FIFO buffer logic for data storage  
- `baud_rate.v` — generation of timing signals (baud rate clocks)  
- `apb_slave.v` — interface logic for APB bus  
- `tb_uart_16550.sv` — SystemVerilog testbench to verify functionality  

## Usage / Simulation

1. Use your preferred simulator (e.g. ModelSim, Vivado, Questa, Icarus, etc.)  
2. Include all `.v` / `.sv` files in your simulation project  
3. Run `tb_uart_16550.sv` to simulate and verify behaviors  
4. You may assign parameters (if present) for baud rate, FIFO depth, etc.  

You can expand the testbench to cover edge cases (overflow, framing error, etc.).

## Module Descriptions

| Module | Responsibility |
|---|---|
| `uart_core.v` | Top-level integration of all submodules |
| `tx_module.v` | Serial data transmission logic |
| `rx_module.v` | Serial data receiving and framing |
| `fifo.v` | Buffering logic for RX/TX paths |
| `baud_rate.v` | Generate the clock enable / timing for UART bit periods |
| `apb_slave.v` | Interface to APB bus for register read/write |
| `tb_uart_16550.sv` | Testbench to drive stimuli and check responses |


