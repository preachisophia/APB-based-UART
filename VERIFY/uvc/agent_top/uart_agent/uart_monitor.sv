//decodes the characters on one line of a UART: its TXD (is_tx=1) or its RXD (is_tx=0),
//with that UART's own format. Bits are sampled in the middle; a 0 stop bit followed by
//a line that stays low for a whole character time is reported as a break.
class uart_monitor extends uvm_monitor;

`uvm_component_utils(uart_monitor)
virtual uart_if vif;
uart_cfg u_cfg;
bit      is_tx;
uvm_analysis_port#(uart_xtn) monitor_port;

int low_clks;//clocks the line has been low

function new(string name="uart_monitor",uvm_component parent);
super.new(name,parent);
monitor_port=new("monitor_port",this);
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(uart_cfg)::get(this,"","uart_cfg",u_cfg))
`uvm_fatal("UART_MONITOR","UART_CFG GETTING FAILED")
endfunction

function void connect_phase(uvm_phase phase);
super.connect_phase(phase);
vif=u_cfg.vif;
endfunction

function logic line();
return is_tx?vif.TXD:vif.RXD;
endfunction

function void set_in_frame(bit v);
if(is_tx) u_cfg.tx_in_frame=v;
else      u_cfg.rx_in_frame=v;
endfunction

task clks(int n);
repeat(n) @(posedge vif.clk);
endtask

task run_phase(uvm_phase phase);
super.run_phase(phase);
fork
	forever
	begin
		@(posedge vif.clk);
		low_clks=(line()===1'b0)?low_clks+1:0;
	end
	forever
	begin
		do @(posedge vif.clk); while(line()!==1'b1);
		do @(posedge vif.clk); while(line()!==1'b0);
		collect();
	end
join
endtask

task collect();
uart_xtn xtn;
int bc=u_cfg.bit_clks();
bit par,stop;

xtn=uart_xtn::type_id::create(is_tx?"tx_xtn":"rx_xtn");
set_in_frame(1);

clks(bc/2);
if(line()!==1'b0)//too short for a start bit
begin
	set_in_frame(0);
	return;
end

xtn.data=8'h00;
for(int i=0;i<u_cfg.data_bits();i++)
begin
	clks(bc);
	xtn.data[i]=line();
end
if(u_cfg.parity_en())
begin
	clks(bc);
	par=line();
	xtn.parity_err=(par!=u_cfg.parity(xtn.data));
end
clks(bc);
stop=line();
xtn.framing_err=!stop;

if(!stop)
begin
	while(line()===1'b0 && low_clks<(u_cfg.char_ticks()-1)*u_cfg.divisor)
		clks(1);
	xtn.is_break=(line()===1'b0);
end
else if(is_tx && u_cfg.lcr[2])//second stop bit (half bit for 5 bit characters)
begin
	clks(u_cfg.data_bits()==5?bc*3/4:bc);
	xtn.stop2_err=(line()!==1'b1);
end

if(!is_tx) clks(5);//the UART has stored the character by now
`uvm_info(get_full_name(),{is_tx?"TXD ":"RXD ",xtn.convert2string()},UVM_MEDIUM)
if(is_tx)
begin
	u_cfg.tx_frames++;
	->u_cfg.tx_frame_e;
end
else
begin
	u_cfg.rx_frames++;
	->u_cfg.rx_frame_e;
end
set_in_frame(0);
monitor_port.write(xtn);
endtask

endclass
