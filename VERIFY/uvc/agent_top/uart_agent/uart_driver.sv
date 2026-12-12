//drives serial characters into RXD of the DUT, with the format and divisor the DUT is
//programmed with (uart_cfg, kept in step by the scoreboard). Errors are injected on request:
//wrong parity bit, stop bit 0, break, short glitch, and a bit time that is a few % off.
class uart_driver extends uvm_driver#(uart_xtn);

`uvm_component_utils(uart_driver)
virtual uart_if vif;
uart_cfg u_cfg;

function new(string name="uart_driver",uvm_component parent);
super.new(name,parent);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(uart_cfg)::get(this,"","uart_cfg",u_cfg))
`uvm_fatal("UART_DRIVER","UART_CFG GETTING FAILED")
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
vif=u_cfg.vif;
endfunction

task run_phase(uvm_phase phase);
super.run_phase(phase);
vif.RXD<=1'b1;//idle line
forever
begin
	seq_item_port.get_next_item(req);
	send_to_dut(req);
	seq_item_port.item_done();
end
endtask

task clks(int n);
repeat(n) @(posedge vif.clk);
endtask

task drive_bit(bit b,int n);
vif.RXD<=b;
clks(n);
endtask

task send_to_dut(uart_xtn xtn);
int bc;
bit [7:0] d;
if(u_cfg.divisor==0)
begin
	`uvm_error("UART_DRIVER","divisor is 0, the DUT is not running - character dropped")
	return;
end
bc=u_cfg.bit_clks()*(100+xtn.baud_pct)/100;
d =xtn.data&u_cfg.mask();
`uvm_info("UART_DRIVER",{"RXD <= ",xtn.convert2string()},UVM_HIGH)

drive_bit(1'b1,xtn.idle_bits*bc);

if(xtn.is_glitch)
begin
	drive_bit(1'b0,bc/4);//shorter than half a bit: the start bit check must reject it
	drive_bit(1'b1,2*bc);
	return;
end

if(xtn.is_break)
begin
	drive_bit(1'b0,xtn.brk_chars*u_cfg.char_clks()+bc);
	drive_bit(1'b1,2*bc);//the DUT needs the line high again before the next start bit
	return;
end

drive_bit(1'b0,bc);//start
for(int i=0;i<u_cfg.data_bits();i++)
	drive_bit(d[i],bc);
if(u_cfg.parity_en())
	drive_bit(u_cfg.parity(d)^xtn.parity_err,bc);
drive_bit(!xtn.framing_err,bc);//stop
if(u_cfg.lcr[2])//second stop bit, half a bit for 5 bit characters
	drive_bit(1'b1,u_cfg.data_bits()==5?bc/2:bc);
if(xtn.framing_err)
	drive_bit(1'b1,bc);//idle again so the next start bit is seen
endtask

endclass
