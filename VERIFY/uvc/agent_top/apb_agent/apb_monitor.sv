class apb_monitor extends uvm_monitor;

`uvm_component_utils(apb_monitor)
virtual apb_if.apb_mon_mp vif;
apb_cfg a_cfg;
uvm_analysis_port#(apb_xtn) monitor_port;

function new(string name="apb_monitor",uvm_component parent);
super.new(name,parent);
monitor_port=new("monitor_port",this);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(apb_cfg)::get(this,"","apb_cfg",a_cfg))
`uvm_fatal("APB_MONITOR","APB_CFG GETTING FAILED")
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
vif=a_cfg.vif;
endfunction

//one xtn per completed transfer (ACCESS cycle with PREADY)
task run_phase(uvm_phase phase);
super.run_phase(phase);
forever
begin
	@(vif.apb_mon_cb);
	if(vif.PRESETn && vif.apb_mon_cb.PSEL && vif.apb_mon_cb.PENABLE && vif.apb_mon_cb.PREADY)
	begin
		apb_xtn xtn;
		xtn=apb_xtn::type_id::create("xtn");
		xtn.addr  =vif.apb_mon_cb.PADDR;
		xtn.write =vif.apb_mon_cb.PWRITE;
		xtn.data  =vif.apb_mon_cb.PWRITE?vif.apb_mon_cb.PWDATA:vif.apb_mon_cb.PRDATA;
		xtn.slverr=vif.apb_mon_cb.PSLVERR;
		`uvm_info(get_full_name(),xtn.convert2string(),UVM_HIGH)
		monitor_port.write(xtn);
	end
end
endtask

endclass
