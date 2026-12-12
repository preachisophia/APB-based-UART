//virtual sequencer: APB side (registers) and serial side (RXD driver) of the DUT
class vseqr extends uvm_sequencer#(uvm_sequence_item);

`uvm_component_utils(vseqr)
apb_seqr  apb_seqrh;
uart_seqr uart_seqrh;
uart_cfg  u_cfg;

function new(string name="vseqr",uvm_component parent);
super.new(name,parent);
endfunction

endclass
