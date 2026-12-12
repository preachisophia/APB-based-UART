class uart_test extends uvm_test;

`uvm_component_utils(uart_test)
env      e_h;
env_cfg  e_cfg;
apb_cfg  a_cfg;
uart_cfg u_cfg;

bit has_sb=1;

function new(string name="uart_test",uvm_component parent);
super.new(name,parent);
endfunction

//each test returns its virtual sequence
virtual function vseq_base create_vseq();
return null;
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
e_cfg=env_cfg::type_id::create("e_cfg");
a_cfg=apb_cfg::type_id::create("a_cfg");
u_cfg=uart_cfg::type_id::create("u_cfg");
if(!uvm_config_db#(virtual apb_if)::get(this,"","apb_vif",a_cfg.vif))
	`uvm_fatal("TEST","APB_VIF GETTING FAILED")
if(!uvm_config_db#(virtual uart_if)::get(this,"","uart_vif",u_cfg.vif))
	`uvm_fatal("TEST","UART_VIF GETTING FAILED")
a_cfg.is_active=UVM_ACTIVE;
u_cfg.is_active=UVM_ACTIVE;
e_cfg.a_cfg =a_cfg;
e_cfg.u_cfg =u_cfg;
e_cfg.has_sb=has_sb;
uvm_config_db#(env_cfg)::set(this,"e_h","env_cfg",e_cfg);
e_h=env::type_id::create("e_h",this);
uvm_top.set_timeout(50ms,1);
endfunction

function void end_of_elaboration_phase(uvm_phase phase);
uvm_top.print_topology();
endfunction

task run_phase(uvm_phase phase);
vseq_base vseq=create_vseq();
phase.raise_objection(this);
if(vseq==null)
	`uvm_fatal("TEST","NO VIRTUAL SEQUENCE FOR THIS TEST")
wait(u_cfg.vif.PRESETn===1'b1);
repeat(10) @(posedge u_cfg.vif.clk);
vseq.start(e_h.vseqrh);
repeat(20) @(posedge u_cfg.vif.clk);
phase.drop_objection(this);
endtask

function void report_phase(uvm_phase phase);
uvm_report_server svr=uvm_report_server::get_server();
int errs=svr.get_severity_count(UVM_ERROR)+svr.get_severity_count(UVM_FATAL);
if(errs==0) $display("\n*** TEST PASSED: %s ***\n",get_type_name());
else        $display("\n*** TEST FAILED: %s (%0d errors) ***\n",get_type_name(),errs);
endfunction

endclass

//test name -> virtual sequence
`define UART_TEST(TNAME,VSEQ) \
class TNAME extends uart_test; \
`uvm_component_utils(TNAME) \
function new(string name=`"TNAME`",uvm_component parent); \
super.new(name,parent); \
endfunction \
virtual function vseq_base create_vseq(); \
VSEQ s=VSEQ::type_id::create("vseq"); \
return s; \
endfunction \
endclass

`UART_TEST(uart_reset_test,           reset_vseq)
`UART_TEST(uart_reg_rw_test,          reg_rw_vseq)
`UART_TEST(uart_reg_access_test,      reg_access_vseq)
`UART_TEST(uart_tx_test,              tx_vseq)
`UART_TEST(uart_rx_test,              rx_vseq)
`UART_TEST(uart_full_duplex_test,     full_duplex_vseq)
`UART_TEST(uart_all_formats_test,     all_formats_vseq)
`UART_TEST(uart_baud_rate_test,       baud_rate_vseq)
`UART_TEST(uart_baud_tolerance_test,  baud_tolerance_vseq)
`UART_TEST(uart_parity_error_test,    parity_error_vseq)
`UART_TEST(uart_framing_error_test,   framing_error_vseq)
`UART_TEST(uart_break_test,           break_vseq)
`UART_TEST(uart_overrun_test,         overrun_vseq)
`UART_TEST(uart_fifo_test,            fifo_vseq)
`UART_TEST(uart_rx_trigger_irq_test,  rx_trigger_irq_vseq)
`UART_TEST(uart_rx_timeout_irq_test,  rx_timeout_irq_vseq)
`UART_TEST(uart_thre_irq_test,        thre_irq_vseq)
`UART_TEST(uart_line_status_irq_test, line_status_irq_vseq)
`UART_TEST(uart_irq_priority_test,    irq_priority_vseq)
`UART_TEST(uart_loopback_test,        loopback_vseq)
`UART_TEST(uart_rx_glitch_test,       rx_glitch_vseq)
`UART_TEST(uart_random_test,          random_vseq)
