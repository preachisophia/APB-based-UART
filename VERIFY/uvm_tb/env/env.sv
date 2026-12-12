//one UART: an active APB agent (CPU side), an active UART agent (serial side:
//driver on RXD, monitors on TXD and RXD), the scoreboard and the virtual sequencer
class env extends uvm_env;

`uvm_component_utils(env)
env_cfg    e_cfg;
apb_agent  apb_agth;
uart_agent uart_agth;
sb         sb_h;
vseqr      vseqrh;

function new(string name="env",uvm_component parent);
super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(env_cfg)::get(this,"","env_cfg",e_cfg))
`uvm_fatal("ENV","ENV_CFG GETTING FAILED")
uvm_config_db#(apb_cfg)::set(this,"apb_agth*","apb_cfg",e_cfg.a_cfg);
uvm_config_db#(uart_cfg)::set(this,"uart_agth*","uart_cfg",e_cfg.u_cfg);
uvm_config_db#(uart_cfg)::set(this,"sb_h","uart_cfg",e_cfg.u_cfg);
apb_agth =apb_agent::type_id::create("apb_agth",this);
uart_agth=uart_agent::type_id::create("uart_agth",this);
if(e_cfg.has_sb)
	sb_h=sb::type_id::create("sb_h",this);
vseqrh=vseqr::type_id::create("vseqrh",this);
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
vseqrh.apb_seqrh =apb_agth.seqrh;
vseqrh.uart_seqrh=uart_agth.seqrh;
vseqrh.u_cfg     =e_cfg.u_cfg;
if(e_cfg.has_sb)
begin
	apb_agth.monh.monitor_port.connect(sb_h.apb_imp);
	uart_agth.tx_monh.monitor_port.connect(sb_h.tx_imp);
	uart_agth.rx_monh.monitor_port.connect(sb_h.rx_imp);
end
endfunction

endclass
