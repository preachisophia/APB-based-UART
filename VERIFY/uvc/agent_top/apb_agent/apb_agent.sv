class apb_agent extends uvm_agent;

`uvm_component_utils(apb_agent)
apb_cfg     a_cfg;
apb_seqr    seqrh;
apb_driver  drvh;
apb_monitor monh;

function new(string name="apb_agent",uvm_component parent);
super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(apb_cfg)::get(this,"","apb_cfg",a_cfg))
`uvm_fatal("APB_AGENT","APB_CFG GETTING FAILED")
monh=apb_monitor::type_id::create("monh",this);
if(a_cfg.is_active==UVM_ACTIVE)
begin
	seqrh=apb_seqr::type_id::create("seqrh",this);
	drvh =apb_driver::type_id::create("drvh",this);
end
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
if(a_cfg.is_active==UVM_ACTIVE)
	drvh.seq_item_port.connect(seqrh.seq_item_export);
endfunction

endclass
