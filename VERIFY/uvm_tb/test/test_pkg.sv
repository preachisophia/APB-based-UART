package uart_pkg;

import uvm_pkg::*;
`include "uvm_macros.svh"

//APB AGENT
`include "apb_xtn.sv"
`include "apb_cfg.sv"
`include "apb_seqr.sv"
`include "apb_driver.sv"
`include "apb_monitor.sv"
`include "apb_agent.sv"

//UART AGENT (driver on RXD, monitors on TXD and RXD)
`include "uart_cfg.sv"
`include "uart_xtn.sv"
`include "uart_seqr.sv"
`include "uart_driver.sv"
`include "uart_monitor.sv"
`include "uart_agent.sv"
`include "uart_seqs.sv"

//ENV
`include "env_cfg.sv"
`include "sb.sv"
`include "vseqr.sv"
`include "env.sv"

//SEQUENCES
`include "vseq_base.sv"
`include "vseqs.sv"

//TESTS
`include "test.sv"

endpackage
