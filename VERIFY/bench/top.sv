//one APB UART (DUT)
//  APB side   : apb_if  <- APB agent (CPU model: programs registers, writes THR, reads RBR)
//  serial side: uart_if <- UART agent (driver on RXD, monitors on TXD and RXD)
module top;

import uvm_pkg::*;
import uart_pkg::*;

bit clk;
bit presetn;

initial
begin
clk=0;
forever #5 clk=~clk;//100MHz PCLK
end

initial
begin
presetn<=0;
repeat(5) @(posedge clk);
presetn<=1;
end

apb_if  apb_if0(clk);
uart_if uart_if0(clk);

assign apb_if0.PRESETn =presetn;
assign uart_if0.PRESETn=presetn;

//DUT INSTANTIATION
uart_16550 DUT(
.PCLK   (clk),
.PRESETn(presetn),
.PADDR  (apb_if0.PADDR),
.PWDATA (apb_if0.PWDATA),
.PWRITE (apb_if0.PWRITE),
.PENABLE(apb_if0.PENABLE),
.PSEL   (apb_if0.PSEL),
.RXD    (uart_if0.RXD),
.PRDATA (apb_if0.PRDATA),
.PREADY (apb_if0.PREADY),
.PSLVERR(apb_if0.PSLVERR),
.IRQ    (uart_if0.IRQ),
.TXD    (uart_if0.TXD),
.baud_o (uart_if0.baud_o)
);

//---------------------------------------------------------------- DUT ASSERTIONS
//checks that need DUT internals (white box), so they live here and not in the interfaces

//loopback: the transmitter is disconnected from TXD, which stays idle
A_LOOPBACK_TXD : assert property(@(posedge clk) disable iff(!presetn)
                 DUT.loopback |-> DUT.TXD)
                 else $error("DUT: TXD not idle in loopback mode");

//no interrupt while every interrupt source is disabled
A_IRQ_MASKED   : assert property(@(posedge clk) disable iff(!presetn)
                 (DUT.u_reg.IER==4'h0) |=> !DUT.IRQ)
                 else $error("DUT: IRQ set with IER = 0");

//the FIFOs never hold more than 16 characters
A_TX_FIFO_MAX  : assert property(@(posedge clk) disable iff(!presetn)
                 DUT.tx_fifo_count<=5'd16)
                 else $error("DUT: TX FIFO count above 16");
A_RX_FIFO_MAX  : assert property(@(posedge clk) disable iff(!presetn)
                 DUT.rx_fifo_count<=5'd16)
                 else $error("DUT: RX FIFO count above 16");

//IIR always shows one of the five legal interrupt codes
A_IIR_LEGAL    : assert property(@(posedge clk) disable iff(!presetn)
                 DUT.u_reg.IIR inside {4'h1,4'h2,4'h4,4'h6,4'hc})
                 else $error("DUT: illegal IIR code");

C_TX_FIFO_FULL : cover property(@(posedge clk) disable iff(!presetn) DUT.tx_fifo_full);
C_RX_FIFO_FULL : cover property(@(posedge clk) disable iff(!presetn) DUT.rx_fifo_full);
C_LOOPBACK     : cover property(@(posedge clk) disable iff(!presetn) DUT.loopback && !DUT.tx_fifo_empty);

initial
begin
uvm_config_db#(virtual apb_if)::set(null,"*","apb_vif",apb_if0);
uvm_config_db#(virtual uart_if)::set(null,"*","uart_vif",uart_if0);
run_test();
end

//+ENABLE_DUMP writes waves, +fsdbfile=<name> picks the file
initial
begin
string fsdb="uart.fsdb";
if($test$plusargs("ENABLE_DUMP"))
begin
	void'($value$plusargs("fsdbfile=%s",fsdb));
	$fsdbDumpfile(fsdb);
	$fsdbDumpvars(0,top);
end
end

endmodule
