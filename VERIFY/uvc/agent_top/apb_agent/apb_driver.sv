class apb_driver extends uvm_driver#(apb_xtn);

`uvm_component_utils(apb_driver)
virtual apb_if.apb_drv_mp vif;
apb_cfg a_cfg;

function new(string name="apb_driver",uvm_component parent);
super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(apb_cfg)::get(this,"","apb_cfg",a_cfg))
`uvm_fatal("APB_DRIVER","APB_CFG GETTING FAILED")
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
vif=a_cfg.vif;
endfunction

task run_phase(uvm_phase phase);
super.run_phase(phase);
vif.apb_drv_cb.PSEL   <=1'b0;
vif.apb_drv_cb.PENABLE<=1'b0;
vif.apb_drv_cb.PWRITE <=1'b0;
vif.apb_drv_cb.PADDR  <='0;
vif.apb_drv_cb.PWDATA <='0;
wait(vif.PRESETn===1'b1);
forever
begin
	seq_item_port.get_next_item(req);
	send_to_dut(req);
	seq_item_port.item_done();
end
endtask

//SETUP cycle, then ACCESS until PREADY
task send_to_dut(apb_xtn xtn);
@(vif.apb_drv_cb);
vif.apb_drv_cb.PSEL   <=1'b1;
vif.apb_drv_cb.PENABLE<=1'b0;
vif.apb_drv_cb.PADDR  <=xtn.addr;
vif.apb_drv_cb.PWRITE <=xtn.write;
vif.apb_drv_cb.PWDATA <=xtn.write?xtn.data:32'h0;
@(vif.apb_drv_cb);
vif.apb_drv_cb.PENABLE<=1'b1;
do @(vif.apb_drv_cb); while(vif.apb_drv_cb.PREADY!==1'b1);
if(!xtn.write)
	xtn.data=vif.apb_drv_cb.PRDATA;
xtn.slverr=vif.apb_drv_cb.PSLVERR;
vif.apb_drv_cb.PSEL   <=1'b0;
vif.apb_drv_cb.PENABLE<=1'b0;
`uvm_info(get_full_name(),xtn.convert2string(),UVM_HIGH)
endtask

endclass
