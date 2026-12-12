//UART agent on the serial side of the DUT
// tx_monh : decodes what the DUT transmits on TXD
// rx_monh : decodes what is driven into RXD (used by the scoreboard as the expected RX data)
// drvh    : drives characters into RXD (active agent only)
class uart_agent extends uvm_agent;

`uvm_component_utils(uart_agent)
uart_cfg     u_cfg;
uart_monitor tx_monh;
uart_monitor rx_monh;
uart_driver  drvh;
uart_seqr    seqrh;

function new(string name="uart_agent",uvm_component parent);
super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(uart_cfg)::get(this,"","uart_cfg",u_cfg))
`uvm_fatal("UART_AGENT","UART_CFG GETTING FAILED")
tx_monh=uart_monitor::type_id::create("tx_monh",this);
rx_monh=uart_monitor::type_id::create("rx_monh",this);
tx_monh.is_tx=1'b1;
rx_monh.is_tx=1'b0;
if(u_cfg.is_active==UVM_ACTIVE)
begin
	seqrh=uart_seqr::type_id::create("seqrh",this);
	drvh =uart_driver::type_id::create("drvh",this);
end
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
if(u_cfg.is_active==UVM_ACTIVE)
	drvh.seq_item_port.connect(seqrh.seq_item_export);
endfunction

endclass
