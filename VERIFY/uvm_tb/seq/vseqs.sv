//one virtual sequence per test. Data is checked by the scoreboard (THR -> TXD, RXD -> RBR,
//shadow registers, LSR error bits); the sequences check LSR/IIR/IRQ at the points where
//the expected value is known.

//-------------------------------------------------------------------------- 1
//reset values of every register, idle line, no interrupt, baud generator stopped
class reset_vseq extends vseq_base;
`uvm_object_utils(reset_vseq)
function new(string name="reset_vseq"); super.new(name); endfunction

task body();
super.body();
check_reg(ADDR_IER, 8'h00,8'hff,"IER reset");
check_reg(ADDR_IIR, 8'hc1,8'hff,"IIR reset");
check_reg(ADDR_LCR, 8'h03,8'hff,"LCR reset");
check_reg(ADDR_MCR, 8'h00,8'hff,"MCR reset");
check_reg(ADDR_LSR, 8'h60,8'hff,"LSR reset");
check_reg(ADDR_MSR, 8'h00,8'hff,"MSR reset");
check_reg(ADDR_DIV1,8'h00,8'hff,"DIV1 reset");
check_reg(ADDR_DIV2,8'h00,8'hff,"DIV2 reset");
if(u_cfg.vif.TXD!==1'b1) `uvm_error(get_type_name(),"TXD is not idle (1) after reset")
check_irq(1'b0,"after reset");
//the baud generator does not run while the divisor is 0
repeat(200)
begin
	@(posedge u_cfg.vif.clk);
	if(u_cfg.vif.baud_o!==1'b0) `uvm_error(get_type_name(),"baud_o toggles with divisor 0")
end
//nothing is transmitted before the divisor is written
write_reg(ADDR_DATA,8'h55);
u_cfg.wait_clks(500);
if(u_cfg.tx_frames!=0) `uvm_error(get_type_name(),"character sent with divisor 0")
check_reg(ADDR_LSR,8'h00,8'h60,"LSR: THR holds the byte, divisor 0");
//once the divisor is written the byte goes out
configure(16'd4,8'h03,8'h00);
wait_tx(1);
wait_tx_idle();
endtask
endclass

//-------------------------------------------------------------------------- 2
//walking 1/0 and random data on every R/W register
class reg_rw_vseq extends vseq_base;
`uvm_object_utils(reg_rw_vseq)
function new(string name="reg_rw_vseq"); super.new(name); endfunction

task body();
bit [31:0] addr[5]='{ADDR_IER,ADDR_LCR,ADDR_MCR,ADDR_DIV1,ADDR_DIV2};
bit [7:0]  msk[5] ='{8'h0f,8'hbf,8'h1f,8'hff,8'hff};//LCR[6] (break) left out
bit [7:0]  v;
super.body();
foreach(addr[r])
	for(int i=0;i<8;i++)
	begin
		v=(8'h01<<i)&msk[r];
		write_reg(addr[r],v);
		check_reg(addr[r],v,8'hff,"walking 1");
		v=~(8'h01<<i)&msk[r];
		write_reg(addr[r],v);
		check_reg(addr[r],v,8'hff,"walking 0");
	end
repeat(60)
begin
	int r=$urandom_range(0,4);
	v=$urandom&msk[r];
	write_reg(addr[r],v);
	check_reg(addr[r],v,8'hff,"random");
end
write_reg(ADDR_MCR,8'h00);
//the DUT still works after all that
configure(16'd4,8'h03);
tx(2);
rx(2);
endtask
endclass

//-------------------------------------------------------------------------- 3
//read only and unmapped addresses
class reg_access_vseq extends vseq_base;
`uvm_object_utils(reg_access_vseq)
function new(string name="reg_access_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'h0104,8'h1b,8'hc6,4'h0);
write_reg(ADDR_MCR,8'h0a);
//writes to read only and unmapped addresses have no effect
repeat(4)
begin
	write_reg(ADDR_LSR,$urandom);
	write_reg(ADDR_MSR,$urandom);
	for(bit [31:0] a=32'h24;a<32'h80;a+=4)
		write_reg(a,$urandom);
end
check_reg(ADDR_IER, 8'h00,8'hff,"IER");
check_reg(ADDR_LCR, 8'h1b,8'hff,"LCR");
check_reg(ADDR_MCR, 8'h0a,8'hff,"MCR");
check_reg(ADDR_DIV1,8'h04,8'hff,"DIV1");
check_reg(ADDR_DIV2,8'h01,8'hff,"DIV2");
check_reg(ADDR_LSR, 8'h60,8'hff,"LSR");
check_reg(ADDR_MSR, 8'h00,8'hff,"MSR");
//unmapped addresses read 0 (PRDATA[31:8] is checked by the scoreboard and A_RUPPER)
for(bit [31:0] a=32'h24;a<32'h80;a+=4)
	check_reg(a,8'h00,8'hff,"unmapped");
check_reg(ADDR_LSR,8'h60,8'hff,"LSR after unmapped accesses");
if(u_cfg.tx_frames!=0) `uvm_error(get_type_name(),"a write to an unmapped address was transmitted")
endtask
endclass

//-------------------------------------------------------------------------- 4
//DUT transmits: THR -> TX FIFO -> TXD
class tx_vseq extends vseq_base;
`uvm_object_utils(tx_vseq)
function new(string name="tx_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'd4,8'h03);//8N1
tx(40);//more than the 16 deep FIFO, paced
check_reg(ADDR_LSR,8'h60,8'hff,"LSR after transmit");
configure(16'd8,8'h1e);//7E2
tx(16);
configure(16'd2,8'h0d);//6O2
tx(16);
endtask
endclass

//-------------------------------------------------------------------------- 5
//DUT receives: RXD -> RX FIFO -> RBR
class rx_vseq extends vseq_base;
`uvm_object_utils(rx_vseq)
function new(string name="rx_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'd4,8'h03);
rx(40);       //back to back characters, read as they arrive
rx(20,0,1);   //random idle time between characters
//fill the FIFO exactly: 16 characters, no overrun
drive(16);
check_reg(ADDR_LSR,8'h01,8'h9f,"LSR with 16 characters waiting");
read_rx(16);
check_reg(ADDR_LSR,8'h00,8'h9f,"LSR after reading all 16");
configure(16'd8,8'h1e);//7E2
rx(16);
configure(16'd2,8'h0d);//6O2
rx(16,0,1);
endtask
endclass

//-------------------------------------------------------------------------- 6
//transmit and receive at the same time
class full_duplex_vseq extends vseq_base;
`uvm_object_utils(full_duplex_vseq)
function new(string name="full_duplex_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'd1,8'h03);
duplex(16,16);
configure(16'd4,8'h1f);
duplex(24,24);
configure(16'd16,8'h2a);
duplex(12,20);
configure(16'd6,8'h0c);
duplex(20,8);
endtask
endclass

//-------------------------------------------------------------------------- 7
//every LCR[5:0]: 4 lengths x 2 stop x 8 parity settings, both directions
class all_formats_vseq extends vseq_base;
`uvm_object_utils(all_formats_vseq)
function new(string name="all_formats_vseq"); super.new(name); endfunction

task body();
super.body();
for(int l=0;l<64;l++)
begin
	configure(16'd2,l);
	tx(3);
	rx(3);
end
endtask
endclass

//-------------------------------------------------------------------------- 8
//baud_o period equals the divisor, data passes at every divisor
class baud_rate_vseq extends vseq_base;
`uvm_object_utils(baud_rate_vseq)
function new(string name="baud_rate_vseq"); super.new(name); endfunction

task measure(int div);
int cnt;
cnt=0;
while(u_cfg.vif.baud_o!==1'b1 && cnt<4*div+10) begin @(posedge u_cfg.vif.clk); cnt++; end
repeat(4)
begin
	cnt=0;
	do begin @(posedge u_cfg.vif.clk); cnt++; end
	while(u_cfg.vif.baud_o!==1'b1 && cnt<4*div+10);
	if(cnt!=div)
		`uvm_error(get_type_name(),$sformatf("baud_o period %0d clocks, divisor %0d",cnt,div))
end
endtask

task body();
int div[]='{1,2,3,7,16,100,261};
super.body();
foreach(div[i])
begin
	configure(div[i],8'h03);
	measure(div[i]);
	tx(2);
	rx(2);
end
endtask
endclass

//-------------------------------------------------------------------------- 9
//the sender's clock is off by up to +/-3%: the DUT samples in the middle of the bit
//and must still receive every character without errors
class baud_tolerance_vseq extends vseq_base;
`uvm_object_utils(baud_tolerance_vseq)
function new(string name="baud_tolerance_vseq"); super.new(name); endfunction

task body();
int pct[]='{-3,-2,-1,1,2,3};
super.body();
foreach(pct[i])
begin
	configure(16'd8,8'h03);//8N1
	rx(16,pct[i]);
	configure(16'd8,8'h1b);//8E1: one more bit, the stop bit is sampled later
	rx(16,pct[i]);
end
endtask
endclass

//------------------------------------------------------------------------- 10
//the driver sends the wrong parity bit: LSR.PE (and FIFO error) is set, the data is still stored
class parity_error_vseq extends vseq_base;
`uvm_object_utils(parity_error_vseq)
function new(string name="parity_error_vseq"); super.new(name); endfunction

task body();
bit [7:0] fmt[]='{8'h1b,8'h0b,8'h2b,8'h3b,8'h1a,8'h08};//8E1 8O1 8S1 8S0 7E1 5O1
super.body();
foreach(fmt[f])
begin
	configure(16'd4,fmt[f]);
	for(int i=0;i<6;i++)
	begin
		bit err=i[0];
		drive(1,err);
		check_reg(ADDR_LSR,err?8'h85:8'h01,8'h9f,err?"LSR parity error":"LSR good parity");
		check_reg(ADDR_LSR,8'h01,8'h9f,"LSR error bits cleared by the read");
		read_rx(1);
	end
	rx(4);//the receiver recovers
end
endtask
endclass

//------------------------------------------------------------------------- 11
//the driver sends a 0 stop bit: LSR.FE is set
class framing_error_vseq extends vseq_base;
`uvm_object_utils(framing_error_vseq)
function new(string name="framing_error_vseq"); super.new(name); endfunction

task body();
bit [7:0] fmt[]='{8'h03,8'h1b,8'h00,8'h07,8'h1e};//8N1 8E1 5N1 8N2 7E2
super.body();
foreach(fmt[f])
begin
	configure(16'd4,fmt[f]);
	for(int i=0;i<4;i++)
	begin
		bit err=i[0];
		drive(1,0,err);
		check_reg(ADDR_LSR,err?8'h89:8'h01,8'h9f,err?"LSR framing error":"LSR good stop bit");
		read_rx(1);
	end
	rx(4);//the receiver recovers
end
endtask
endclass

//------------------------------------------------------------------------- 12
//RX break (driver holds RXD low) and TX break (LCR[6] holds TXD low)
class break_vseq extends vseq_base;
`uvm_object_utils(break_vseq)
function new(string name="break_vseq"); super.new(name); endfunction

task rx_brk(bit [7:0] lcr,bit [7:0] exp);
configure(16'd4,lcr);
rx(2);
drive(1,0,0,1);
check_reg(ADDR_LSR,exp,8'h9f,"LSR after break");
check_reg(ADDR_LSR,8'h01,8'h9f,"LSR after break, second read");
read_rx(1);//a single 00 character is stored
check_reg(ADDR_LSR,8'h00,8'h9f,"only one character for the break");
rx(3);
endtask

task body();
super.body();
//a break also gives FE, and PE when the parity of 0 is odd
rx_brk(8'h03,8'h99);
rx_brk(8'h1b,8'h99);
rx_brk(8'h0b,8'h9d);
rx_brk(8'h07,8'h99);
rx_brk(8'h00,8'h99);
//TX break
configure(16'd4,8'h03);
tx(2);
fork
	tx_break(2);
	begin
		u_cfg.wait_clks(10);
		repeat(15)
		begin
			if(u_cfg.vif.TXD!==1'b0) `uvm_error(get_type_name(),"TXD not low with LCR[6] set")
			u_cfg.wait_clks(u_cfg.char_clks()/10);
		end
	end
join
if(u_cfg.vif.TXD!==1'b1) `uvm_error(get_type_name(),"TXD not idle after break")
tx(3);
endtask
endclass

//------------------------------------------------------------------------- 13
//17th and 18th characters arrive while the RX FIFO is full
class overrun_vseq extends vseq_base;
`uvm_object_utils(overrun_vseq)
function new(string name="overrun_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'd4,8'h03);
drive(16);
check_reg(ADDR_LSR,8'h01,8'h9f,"LSR with a full FIFO");
drive(2);//both are lost
check_reg(ADDR_LSR,8'h03,8'h9f,"LSR overrun");
check_reg(ADDR_LSR,8'h01,8'h9f,"LSR overrun cleared by the read");
read_rx(16);//the first 16 characters are intact
check_reg(ADDR_LSR,8'h00,8'h9f,"LSR after draining");
rx(4);
//one read makes room for exactly one more character
drive(16);
read_rx(1);
drive(1);
check_reg(ADDR_LSR,8'h01,8'h9f,"no overrun after one read");
drive(1);
check_reg(ADDR_LSR,8'h03,8'h9f,"overrun again");
read_rx(16);
endtask
endclass

//------------------------------------------------------------------------- 14
//TX FIFO depth, THRE/TEMT, and FCR flush of the RX and TX FIFOs
class fifo_vseq extends vseq_base;
`uvm_object_utils(fifo_vseq)
function new(string name="fifo_vseq"); super.new(name); endfunction

task body();
int unsigned base;
super.body();
configure(16'd16,8'h03);
base=u_cfg.tx_frames;
send(17,0);//16 in the FIFO and one in the shift register
check_reg(ADDR_LSR,8'h00,8'h60,"LSR with data in the TX FIFO");
wait_tx(base+16);
u_cfg.wait_bits(1);
check_reg(ADDR_LSR,8'h20,8'h60,"LSR THRE=1 TEMT=0 for the last character");
wait_tx(base+17);
wait_tx_idle();
check_reg(ADDR_LSR,8'h60,8'hff,"LSR after the FIFO is empty");
//refill while transmitting
base=u_cfg.tx_frames;
send(8,0);
wait_tx(base+4);
send(8,0);
wait_tx(base+16);
wait_tx_idle();

configure(16'd4,8'h03);
//RX flush
drive(5);
check_reg(ADDR_LSR,8'h01,8'h01,"LSR.DR before RX flush");
write_reg(ADDR_FCR,8'hc2);
check_reg(ADDR_LSR,8'h00,8'h01,"LSR.DR after RX flush");
rx(3);
//TX flush: the character being sent completes, the rest is dropped
base=u_cfg.tx_frames;
send(8,0);
while(!u_cfg.tx_in_frame) u_cfg.wait_clks(1);
write_reg(ADDR_FCR,8'hc4);
check_reg(ADDR_LSR,8'h20,8'h60,"LSR after TX flush");
u_cfg.wait_chars(4);
if(u_cfg.tx_frames!=base+1)
	`uvm_error(get_type_name(),$sformatf("%0d characters after TX flush, expected 1",u_cfg.tx_frames-base))
check_reg(ADDR_LSR,8'h60,8'h60,"transmitter empty after flush");
//flush both while receiving nothing and transmitting
drive(3);
base=u_cfg.tx_frames;
send(6,0);
while(!u_cfg.tx_in_frame) u_cfg.wait_clks(1);
write_reg(ADDR_FCR,8'hc6);
u_cfg.wait_chars(2);
check_reg(ADDR_LSR,8'h60,8'hff,"LSR after flushing both");
tx(3);
rx(3);
endtask
endclass

//------------------------------------------------------------------------- 15
//receive data interrupt at trigger levels 1, 4, 8 and 14
class rx_trigger_irq_vseq extends vseq_base;
`uvm_object_utils(rx_trigger_irq_vseq)
function new(string name="rx_trigger_irq_vseq"); super.new(name); endfunction

task body();
bit [7:0] fcr[4] ='{8'h06,8'h46,8'h86,8'hc6};
int       trig[4]='{1,4,8,14};
super.body();
foreach(fcr[i])
begin
	configure(16'd4,8'h03,fcr[i],4'h1);
	if(trig[i]>1)
	begin
		drive(trig[i]-1);
		check_reg(ADDR_IIR,8'hc1,8'hff,$sformatf("IIR below trigger %0d",trig[i]));
		check_irq(1'b0,"below trigger");
	end
	drive(1);
	check_irq(1'b1,$sformatf("trigger %0d reached",trig[i]));
	check_reg(ADDR_IIR,8'hc4,8'hff,$sformatf("IIR at trigger %0d",trig[i]));
	read_rx(1);
	check_reg(ADDR_IIR,8'hc1,8'hff,"IIR after one read");
	check_irq(1'b0,"after one read");
	read_rx(trig[i]-1);
end
endtask
endclass

//------------------------------------------------------------------------- 16
//character time-out: data below the trigger level and no activity for 4 character times
class rx_timeout_irq_vseq extends vseq_base;
`uvm_object_utils(rx_timeout_irq_vseq)
function new(string name="rx_timeout_irq_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'd4,8'h03,8'hc6,4'h1);
drive(3);
check_reg(ADDR_IIR,8'hc1,8'hff,"IIR right after the data");
u_cfg.wait_chars(3);
check_reg(ADDR_IIR,8'hc1,8'hff,"IIR after 3 character times");
u_cfg.wait_chars(2);
check_irq(1'b1,"character time-out");
check_reg(ADDR_IIR,8'hcc,8'hff,"IIR character time-out");
read_rx(1);//a read restarts the time-out
check_reg(ADDR_IIR,8'hc1,8'hff,"IIR after a read");
check_irq(1'b0,"after a read");
u_cfg.wait_chars(5);
check_reg(ADDR_IIR,8'hcc,8'hff,"IIR time-out again");
read_rx(2);
u_cfg.wait_chars(5);
check_reg(ADDR_IIR,8'hc1,8'hff,"no time-out with an empty FIFO");
check_irq(1'b0,"empty FIFO");
//a new character also restarts the time-out
drive(1);
u_cfg.wait_chars(3);
drive(1);
u_cfg.wait_chars(3);
check_reg(ADDR_IIR,8'hc1,8'hff,"time-out restarted by the second character");
u_cfg.wait_chars(2);
check_reg(ADDR_IIR,8'hcc,8'hff,"time-out after the second character");
read_rx(2);
//time-out length follows the frame format
configure(16'd4,8'h1f,8'hc6,4'h1);
drive(1);
u_cfg.wait_chars(3);
check_reg(ADDR_IIR,8'hc1,8'hff,"8E2: no time-out after 3 characters");
u_cfg.wait_chars(2);
check_reg(ADDR_IIR,8'hcc,8'hff,"8E2: time-out after 5 characters");
read_rx(1);
endtask
endclass

//------------------------------------------------------------------------- 17
//THR empty interrupt: set when the TX FIFO empties, cleared by an IIR read or a THR write
class thre_irq_vseq extends vseq_base;
`uvm_object_utils(thre_irq_vseq)
function new(string name="thre_irq_vseq"); super.new(name); endfunction

task body();
int unsigned base;
super.body();
configure(16'd4,8'h03);
write_reg(ADDR_IER,8'h02);
check_irq(1'b1,"THRE enabled with an empty FIFO");
check_reg(ADDR_IIR,8'hc2,8'hff,"IIR THR empty");
check_reg(ADDR_IIR,8'hc1,8'hff,"IIR read clears THRE");
check_irq(1'b0,"after IIR read");

base=u_cfg.tx_frames;
send(4,0);
check_irq(1'b0,"TX FIFO not empty");
fork
begin
	fork
		wait(u_cfg.vif.IRQ===1'b1);
		begin
			u_cfg.wait_chars(6);
			`uvm_error(get_type_name(),"no THRE interrupt after the FIFO emptied")
		end
	join_any
	disable fork;
end
join
//the FIFO is empty when the 4th byte moves to the shift register, i.e. after 3 characters
if(u_cfg.tx_frames!=base+3)
	`uvm_error(get_type_name(),$sformatf("THRE interrupt after %0d characters, expected 3",u_cfg.tx_frames-base))
check_reg(ADDR_IIR,8'hc2,8'hff,"IIR THR empty after transmit");
check_reg(ADDR_IIR,8'hc1,8'hff,"IIR after clearing");
wait_tx(base+4);

//a THR write also clears it
send(1,0);
u_cfg.wait_bits(2);
check_irq(1'b1,"THRE after the byte moved to the shift register");
send(1,0);
check_irq(1'b0,"THR write clears THRE");
wait_tx(base+6);
wait_tx_idle();

//masked while IER[1]=0, pending again when it is set
write_reg(ADDR_IER,8'h00);
check_reg(ADDR_IIR,8'hc1,8'hff,"IIR with THRE masked");
send(2,0);
wait_tx(base+8);
wait_tx_idle();
check_irq(1'b0,"THRE masked");
write_reg(ADDR_IER,8'h02);
check_reg(ADDR_IIR,8'hc2,8'hff,"IIR THRE pending after enable");
write_reg(ADDR_IER,8'h00);
endtask
endclass

//------------------------------------------------------------------------- 18
//line status interrupt for parity, framing, break and overrun; cleared by an LSR read
class line_status_irq_vseq extends vseq_base;
`uvm_object_utils(line_status_irq_vseq)
function new(string name="line_status_irq_vseq"); super.new(name); endfunction

task check_rls(bit [7:0] lsr,string what);
check_irq(1'b1,what);
check_reg(ADDR_IIR,8'hc6,8'hff,{"IIR ",what});
check_reg(ADDR_LSR,lsr,8'h9f,{"LSR ",what});
check_reg(ADDR_IIR,8'hc1,8'hff,{"IIR after LSR read, ",what});
check_irq(1'b0,{"after LSR read, ",what});
endtask

task body();
super.body();
configure(16'd4,8'h1b,8'hc6,4'h4);
drive(1);
check_irq(1'b0,"good character");
read_rx(1);
drive(1,1);
check_rls(8'h85,"parity error");
read_rx(1);
drive(1,0,1);
check_rls(8'h89,"framing error");
read_rx(1);
drive(1,0,0,1);
check_rls(8'h99,"break");
read_rx(1);
drive(17);
check_rls(8'h03,"overrun");
read_rx(16);
//masked: the error is still in the LSR but there is no interrupt
write_reg(ADDR_IER,8'h00);
drive(1,1);
check_irq(1'b0,"parity error with IER[2]=0");
check_reg(ADDR_LSR,8'h85,8'h9f,"LSR parity error while masked");
read_rx(1);
endtask
endclass

//------------------------------------------------------------------------- 19
//IIR priority: line status > receive data > time-out > THR empty
class irq_priority_vseq extends vseq_base;
`uvm_object_utils(irq_priority_vseq)
function new(string name="irq_priority_vseq"); super.new(name); endfunction

task body();
super.body();
configure(16'd4,8'h1b,8'h06,4'h0);
write_reg(ADDR_IER,8'h07);
check_reg(ADDR_IIR,8'hc2,8'hff,"only THRE pending");
check_reg(ADDR_IIR,8'hc1,8'hff,"nothing pending");
//line status above receive data
drive(1,1);
check_reg(ADDR_IIR,8'hc6,8'hff,"line status and data pending");
check_reg(ADDR_LSR,8'h85,8'h9f,"LSR");
check_reg(ADDR_IIR,8'hc4,8'hff,"data pending");
read_rx(1);
check_reg(ADDR_IIR,8'hc1,8'hff,"nothing pending");
//receive data above THR empty
write_reg(ADDR_FCR,8'h06);
send(1,0);
drive(1);
check_reg(ADDR_IIR,8'hc4,8'hff,"data and THRE pending");
read_rx(1);
check_reg(ADDR_IIR,8'hc2,8'hff,"THRE left");
check_reg(ADDR_IIR,8'hc1,8'hff,"nothing pending");
wait_tx_idle();
//time-out above THR empty
write_reg(ADDR_FCR,8'h46);
drive(1);
send(1,0);
u_cfg.wait_bits(2);
check_reg(ADDR_IIR,8'hc2,8'hff,"THRE pending, below trigger");
send(1,0);//clears THRE, it comes back when this byte moves to the shift register
u_cfg.wait_chars(5);
check_reg(ADDR_IIR,8'hcc,8'hff,"time-out and THRE pending");
read_rx(1);
check_reg(ADDR_IIR,8'hc2,8'hff,"THRE left");
check_reg(ADDR_IIR,8'hc1,8'hff,"nothing pending");
check_irq(1'b0,"all cleared");
write_reg(ADDR_IER,8'h00);
wait_tx_idle();
endtask
endclass

//------------------------------------------------------------------------- 20
//MCR[4]: TX feeds the own receiver, TXD stays idle and RXD is ignored
class loopback_vseq extends vseq_base;
`uvm_object_utils(loopback_vseq)
function new(string name="loopback_vseq"); super.new(name); endfunction

task body();
int unsigned tx_base;
bit watch=1;
super.body();
configure(16'd4,8'h1b);
write_reg(ADDR_MCR,8'h10);
check_reg(ADDR_MCR,8'h10,8'hff,"MCR loopback");
tx_base=u_cfg.tx_frames;
fork
	//TXD stays idle in loopback
	while(watch)
	begin
		@(posedge u_cfg.vif.clk);
		if(u_cfg.vif.TXD!==1'b1)
		begin
			`uvm_error(get_type_name(),"TXD left idle during loopback")
			watch=0;
		end
	end
	begin
		fork
			send(8);
			drive(4);//RXD is ignored in loopback
		join
		u_cfg.wait_chars(9);
		check_reg(ADDR_LSR,8'h01,8'h01,"LSR.DR in loopback");
		read_rx(8);//the 8 bytes come back through the own receiver
		check_reg(ADDR_LSR,8'h00,8'h01,"LSR.DR after loopback reads");
		watch=0;
	end
join
if(u_cfg.tx_frames!=tx_base)
	`uvm_error(get_type_name(),"characters on TXD during loopback")
//other formats in loopback
write_reg(ADDR_LCR,8'h05);//6N2
send(4);
u_cfg.wait_chars(5);
read_rx(4);
write_reg(ADDR_MCR,8'h00);
u_cfg.wait_bits(1);
tx(4);
rx(4);
endtask
endclass

//------------------------------------------------------------------------- 21
//low pulses shorter than half a bit on RXD are rejected by the start bit check
class rx_glitch_vseq extends vseq_base;
`uvm_object_utils(rx_glitch_vseq)
function new(string name="rx_glitch_vseq"); super.new(name); endfunction

task body();
int div[]='{4,8,16};
super.body();
foreach(div[i])
begin
	int unsigned base;
	configure(div[i],8'h03);
	base=u_cfg.rx_frames;
	drive(3,0,0,0,1);
	check_reg(ADDR_LSR,8'h60,8'hff,"LSR after glitches");
	if(u_cfg.rx_frames!=base)
		`uvm_error(get_type_name(),"a glitch was taken for a character")
	rx(4);//real characters right after the glitches
end
endtask
endclass

//------------------------------------------------------------------------- 22
//random configuration of the DUT (constrained), random traffic and random RX errors
class uart_rand_cfg extends uvm_object;
`uvm_object_utils(uart_rand_cfg)

rand bit [15:0]   div;
rand bit [1:0]    wls;    //LCR[1:0] data bits 5..8
rand bit          stb;    //LCR[2]   stop bits
rand bit          pen;    //LCR[3]   parity enable
rand bit          eps;    //LCR[4]   even parity
rand bit          sp;     //LCR[5]   stick parity
rand bit [1:0]    trig;   //FCR[7:6] RX trigger level
rand bit [1:0]    mode;   //0 TX only, 1 RX only, 2 full duplex
rand int unsigned n_tx,n_rx;
rand int unsigned err_pct;//chance of an RX error per character

constraint c_div   {div inside {[1:8]}; div dist {1:=1, [2:4]:/5, [5:8]:/4};}
constraint c_par   {sp -> pen;}             //stick parity only with parity enabled
constraint c_order {solve pen before sp;}
constraint c_mode  {mode inside {[0:2]}; mode dist {0:=3, 1:=3, 2:=4};}
constraint c_len   {n_tx inside {[1:24]}; n_rx inside {[1:16]};}
constraint c_err   {err_pct dist {0:=6, [5:20]:/4};}

function new(string name="uart_rand_cfg");
super.new(name);
endfunction

function bit [7:0] lcr(); return {2'b00,sp,eps,pen,stb,wls}; endfunction
function bit [7:0] fcr(); return {trig,6'b000110};          endfunction

function string convert2string();
return $sformatf("div=%0d lcr=%02h fcr=%02h mode=%s n_tx=%0d n_rx=%0d err_pct=%0d",
                 div,lcr(),fcr(),mode==0?"TX":mode==1?"RX":"DUPLEX",n_tx,n_rx,err_pct);
endfunction
endclass

class random_vseq extends vseq_base;
`uvm_object_utils(random_vseq)
function new(string name="random_vseq"); super.new(name); endfunction

task body();
uart_rand_cfg c=uart_rand_cfg::type_id::create("c");
bit [7:0] d;
super.body();
repeat(15)
begin
	if(!c.randomize()) `uvm_fatal(get_type_name(),"uart_rand_cfg randomization failed")
	`uvm_info(get_type_name(),c.convert2string(),UVM_LOW)
	configure(c.div,c.lcr(),c.fcr(),4'h7);
	case(c.mode)
	0 : tx(c.n_tx);
	1 : fork
	    	drive(c.n_rx,0,0,0,0,0,1,c.err_pct);
	    	reader(c.n_rx);
	    join
	2 : begin
	    	int unsigned base=u_cfg.tx_frames;
	    	fork
	    		send(c.n_tx);
	    		drive(c.n_rx,0,0,0,0,0,1,c.err_pct);
	    		reader(c.n_rx);
	    	join
	    	wait_tx(base+c.n_tx);
	    	wait_tx_idle();
	    end
	endcase
	//the scoreboard predicts these from the injected errors
	read_reg(ADDR_IIR,d);
	read_reg(ADDR_LSR,d);
	read_reg(ADDR_LSR,d);
	write_reg(ADDR_IER,8'h00);
end
endtask
endclass
