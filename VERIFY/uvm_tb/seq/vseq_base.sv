//register addresses (32 bit slots)
localparam bit [31:0] ADDR_DATA=32'h00,//RBR (R) / THR (W)
                      ADDR_IER =32'h04,
                      ADDR_IIR =32'h08,//IIR (R)
                      ADDR_FCR =32'h08,//FCR (W)
                      ADDR_LCR =32'h0c,
                      ADDR_MCR =32'h10,
                      ADDR_LSR =32'h14,
                      ADDR_MSR =32'h18,
                      ADDR_DIV1=32'h1c,
                      ADDR_DIV2=32'h20;

//base virtual sequence: register access on the APB side, character traffic on the
//serial side (THR writes -> TXD, UART driver -> RXD) and the waits between them
class vseq_base extends uvm_sequence#(uvm_sequence_item);

`uvm_object_utils(vseq_base)
`uvm_declare_p_sequencer(vseqr)
apb_seqr  apb_seqrh;
uart_seqr uart_seqrh;
uart_cfg  u_cfg;

function new(string name="vseq_base");
super.new(name);
endfunction

task body();
apb_seqrh =p_sequencer.apb_seqrh;
uart_seqrh=p_sequencer.uart_seqrh;
u_cfg     =p_sequencer.u_cfg;
endtask

//------------------------------------------------------------------ APB
task write_reg(bit [31:0] addr,bit [7:0] data);
apb_xtn xtn=apb_xtn::type_id::create("xtn");
start_item(xtn,-1,apb_seqrh);
xtn.addr =addr;
xtn.data ={24'h0,data};
xtn.write=1'b1;
finish_item(xtn);
endtask

task read_reg(bit [31:0] addr,output bit [7:0] data);
apb_xtn xtn=apb_xtn::type_id::create("xtn");
start_item(xtn,-1,apb_seqrh);
xtn.addr =addr;
xtn.data =32'h0;
xtn.write=1'b0;
finish_item(xtn);
data=xtn.data[7:0];
endtask

task check_reg(bit [31:0] addr,bit [7:0] exp,bit [7:0] msk=8'hff,string what="");
bit [7:0] d;
read_reg(addr,d);
if((d&msk)!==(exp&msk))
	`uvm_error(get_type_name(),$sformatf("%s @%02h: read %02h, expected %02h (mask %02h)",what,addr,d,exp,msk))
endtask

task check_irq(bit exp,string what="");
u_cfg.wait_clks(2);
if(u_cfg.vif.IRQ!==exp)
	`uvm_error(get_type_name(),$sformatf("%s: IRQ is %b, expected %b",what,u_cfg.vif.IRQ,exp))
endtask

//divisor, line control, FIFO control (flushes both FIFOs), interrupt enable
task configure(bit [15:0] div,bit [7:0] lcr,bit [7:0] fcr=8'hc6,bit [3:0] ier=4'h0);
write_reg(ADDR_DIV2,div[15:8]);
write_reg(ADDR_DIV1,div[7:0]);
write_reg(ADDR_LCR, lcr);
write_reg(ADDR_FCR, fcr);
write_reg(ADDR_IER, {4'h0,ier});
u_cfg.wait_clks(2*div+2);
`uvm_info(get_type_name(),$sformatf("DUT: divisor %0d, format %s, FCR %02h, IER %01h",
                                    div,u_cfg.lcr_str(),fcr,ier),UVM_LOW)
endtask

//------------------------------------------------------------- waits
task wait_tx(int unsigned target);
wait_count(1,target);
endtask

task wait_rx(int unsigned target);
wait_count(0,target);
endtask

task wait_count(bit tx,int unsigned target);
int unsigned now=tx?u_cfg.tx_frames:u_cfg.rx_frames;
int limit=(target-now+2)*u_cfg.char_clks()*2+1000;
fork
begin
	fork
		if(tx) while(u_cfg.tx_frames<target) @(u_cfg.tx_frame_e);
		else   while(u_cfg.rx_frames<target) @(u_cfg.rx_frame_e);
		begin
			u_cfg.wait_clks(limit);
			`uvm_error(get_type_name(),$sformatf("timeout: %0d %s characters, waiting for %0d",
			           tx?u_cfg.tx_frames:u_cfg.rx_frames,tx?"TX":"RX",target))
		end
	join_any
	disable fork;
end
join
endtask

//poll LSR until the transmitter is empty (TEMT)
task wait_tx_idle();
bit [7:0] lsr;
int polls;
do
begin
	u_cfg.wait_bits(1);
	read_reg(ADDR_LSR,lsr);
	polls++;
end
while(!lsr[6] && polls<400);
if(!lsr[6]) `uvm_error(get_type_name(),"transmitter never became empty")
endtask

//------------------------------------------------------------- DUT transmits (TXD)
//write n random bytes to THR; pace=1 keeps at most 16 bytes waiting so the TX FIFO never overflows
task send(int n,bit pace=1);
int unsigned base=u_cfg.tx_frames;
for(int i=0;i<n;i++)
begin
	if(pace)
		while(i-(u_cfg.tx_frames-base)>=16) @(u_cfg.tx_frame_e);
	write_reg(ADDR_DATA,$urandom);
end
endtask

//transmit n bytes and wait until the last stop bit has left the DUT
task tx(int n);
int unsigned base=u_cfg.tx_frames;
send(n);
wait_tx(base+n);
wait_tx_idle();
endtask

//LCR[6] holds TXD low for n character times
task tx_break(int n);
bit [7:0] lcr=u_cfg.lcr;
write_reg(ADDR_LCR,lcr|8'h40);
u_cfg.wait_chars(n);
write_reg(ADDR_LCR,lcr&8'hbf);
u_cfg.wait_bits(1);
endtask

//------------------------------------------------------------- DUT receives (RXD)
//drive n characters into RXD (returns when the last one has been driven)
task drive(int cnt,bit pe=0,bit fe=0,bit brk=0,bit glitch=0,int baud=0,bit gap=0,int err=0);
uart_seq s=uart_seq::type_id::create("s");
if(!s.randomize() with {n==cnt; parity_err==pe; framing_err==fe; is_break==brk; is_glitch==glitch;
                        baud_pct==baud; gaps==gap; err_pct==err;})
	`uvm_fatal(get_type_name(),"uart_seq randomization failed")
s.start(uart_seqrh);
endtask

//drive one known byte (bit 0 must be 1 for a framing error, see uart_xtn)
task drive_byte(bit [7:0] d,bit pe=0,bit fe=0);
uart_seq s=uart_seq::type_id::create("s");
s.fixed   =1'b1;
s.data_fix=d;
if(!s.randomize() with {n==1; parity_err==pe; framing_err==fe;})
	`uvm_fatal(get_type_name(),"uart_seq randomization failed")
s.start(uart_seqrh);
endtask

task read_rx(int n);
bit [7:0] d;
repeat(n) read_reg(ADDR_DATA,d);
endtask

//read n characters, each one as soon as it has arrived
task reader(int n);
int unsigned base=u_cfg.rx_frames;
bit [7:0] d;
for(int i=0;i<n;i++)
begin
	while(u_cfg.rx_frames<=base+i) @(u_cfg.rx_frame_e);
	read_reg(ADDR_DATA,d);
end
endtask

//receive n good characters, read as they arrive, then the LSR must be clean
task rx(int n,int baud=0,bit gap=0);
fork
	drive(n,0,0,0,0,baud,gap);
	reader(n);
join
check_reg(ADDR_LSR,8'h00,8'h9f,"LSR after receiving");
endtask

//------------------------------------------------------------- both
//full duplex: the DUT transmits n_tx bytes while it receives n_rx bytes
task duplex(int n_tx,int n_rx);
int unsigned base=u_cfg.tx_frames;
fork
	send(n_tx);
	drive(n_rx);
	reader(n_rx);
join
wait_tx(base+n_tx);
wait_tx_idle();
check_reg(ADDR_LSR,8'h60,8'hff,"LSR after full duplex");
endtask

endclass
