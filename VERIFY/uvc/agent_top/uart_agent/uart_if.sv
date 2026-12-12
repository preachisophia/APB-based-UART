interface uart_if(input bit clk);

logic PRESETn;
logic TXD;//DUT output, checked by the TX monitor
logic RXD;//DUT input, driven by the UART driver
logic IRQ;
logic baud_o;

//---------------------------------------------------------------- ASSERTIONS
//serial lines and interrupt never X/Z after reset
property p_known;
@(posedge clk) disable iff(!PRESETn)
!$isunknown({TXD,RXD,IRQ,baud_o});
endproperty

//TXD idle (high) and no interrupt at the end of reset
property p_txd_reset;
@(posedge clk)
$rose(PRESETn) |-> TXD && !IRQ;
endproperty

//TXD goes low for at least one bit time (16 clocks with divisor 1)
property p_txd_low;
@(posedge clk) disable iff(!PRESETn)
$fell(TXD) |-> !TXD[*16];
endproperty

//baud_o is the 16x tick: it never runs before the divisor has been written after reset
property p_baud_reset;
@(posedge clk)
$rose(PRESETn) |-> !baud_o;
endproperty

A_KNOWN      : assert property(p_known)      else $error("UART: X/Z on TXD/RXD/IRQ/baud_o");
A_TXD_RESET  : assert property(p_txd_reset)  else $error("UART: TXD not idle or IRQ set after reset");
A_TXD_LOW    : assert property(p_txd_low)    else $error("UART: TXD low for less than 16 clocks");
A_BAUD_RESET : assert property(p_baud_reset) else $error("UART: baud_o active right after reset");

//---------------------------------------------------------------- COVER
C_TX_START : cover property(@(posedge clk) disable iff(!PRESETn) $fell(TXD));
C_RX_START : cover property(@(posedge clk) disable iff(!PRESETn) $fell(RXD));
C_IRQ      : cover property(@(posedge clk) disable iff(!PRESETn) $rose(IRQ));
C_IRQ_CLR  : cover property(@(posedge clk) disable iff(!PRESETn) $fell(IRQ));
C_TX_BREAK : cover property(@(posedge clk) disable iff(!PRESETn) $fell(TXD) ##1 !TXD[*1000]);
C_RX_BREAK : cover property(@(posedge clk) disable iff(!PRESETn) $fell(RXD) ##1 !RXD[*1000]);
C_DUPLEX   : cover property(@(posedge clk) disable iff(!PRESETn) !TXD && !RXD);

endinterface
