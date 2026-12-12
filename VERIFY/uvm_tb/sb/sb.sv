`uvm_analysis_imp_decl(_apb)
`uvm_analysis_imp_decl(_utx)
`uvm_analysis_imp_decl(_urx)

//reference model of the DUT, fed by three monitors
// - APB monitor : register writes update shadow registers, every read is compared
// - TX monitor  : characters on TXD are compared with the bytes written to THR (tx_q)
// - RX monitor  : characters driven into RXD go into a 16 deep model RX FIFO (rx_q),
//                 which is compared with every RBR read; parity/framing/break/overrun
//                 are tracked to predict the LSR error bits
//LSR bits 5/6 (THRE/TEMT) depend on transmit timing and are checked by the sequences.
class sb extends uvm_scoreboard;

`uvm_component_utils(sb)

uvm_analysis_imp_apb#(apb_xtn, sb) apb_imp;
uvm_analysis_imp_utx#(uart_xtn,sb) tx_imp;
uvm_analysis_imp_urx#(uart_xtn,sb) rx_imp;

uart_cfg u_cfg;

//shadow registers
bit [3:0] ier;
bit [7:0] fcr=8'hc0;
bit [7:0] lcr=8'h03;
bit [4:0] mcr;
bit [7:0] div1,div2;
bit       oe,pe,fe,bi;

bit [7:0] tx_q[$];//written to THR, not yet seen on TXD
bit [7:0] rx_q[$];//model of the RX FIFO

int unsigned n_tx,n_rx,n_rd,n_reg,n_lsr,n_iir,n_lost;

//every frame format, on TXD (DUT transmits) and RXD (DUT receives)
covergroup cg_frame with function sample(bit [7:0] l,bit is_rx);
type_option.merge_instances=1;
cp_len  : coverpoint l[1:0] {bins b5={0}; bins b6={1}; bins b7={2}; bins b8={3};}
cp_stop : coverpoint l[2]   {bins one={0}; bins two={1};}
cp_par  : coverpoint l[5:3] {bins none  ={3'b000,3'b010,3'b100,3'b110};
                             bins odd   ={3'b001};
                             bins even  ={3'b011};
                             bins stick1={3'b101};
                             bins stick0={3'b111};}
cp_dir  : coverpoint is_rx  {bins tx={0}; bins rx={1};}
cx_fmt  : cross cp_len,cp_stop,cp_par;
cx_dir  : cross cp_len,cp_par,cp_dir;
endgroup

//half duplex: only TX or only RX active, full duplex: both lines busy together
covergroup cg_mode with function sample(bit full,bit [15:0] d);
type_option.merge_instances=1;
cp_mode : coverpoint full {bins half={0}; bins full={1};}
cp_div  : coverpoint d    {bins one={1}; bins low={[2:7]}; bins mid={[8:255]}; bins high={[256:16'hffff]};}
cx_mode : cross cp_mode,cp_div {ignore_bins full_high=binsof(cp_mode.full) && binsof(cp_div.high);}
endgroup

//receive errors injected by the driver, and RX FIFO overrun
covergroup cg_rx_err with function sample(bit p,bit f,bit b,bit o);
type_option.merge_instances=1;
cp_pe : coverpoint p {bins hit={1};}
cp_fe : coverpoint f {bins hit={1};}
cp_bi : coverpoint b {bins hit={1};}
cp_oe : coverpoint o {bins hit={1};}
endgroup

//every interrupt code, receive data interrupt at every trigger level
covergroup cg_iir with function sample(bit [3:0] iir,bit [1:0] trig);
type_option.merge_instances=1;
cp_iir  : coverpoint iir {bins none={4'h1}; bins thre={4'h2}; bins rda={4'h4};
                          bins rls={4'h6};  bins cti={4'hc};}
cp_trig : coverpoint trig iff(iir==4'h4);
endgroup

//RX FIFO fill level when the CPU reads RBR
covergroup cg_fifo with function sample(int lvl);
type_option.merge_instances=1;
cp_lvl : coverpoint lvl {bins one={1}; bins some={[2:8]}; bins many={[9:15]}; bins full={16};}
endgroup

function new(string name="sb",uvm_component parent);
super.new(name,parent);
apb_imp  =new("apb_imp",this);
tx_imp   =new("tx_imp",this);
rx_imp   =new("rx_imp",this);
cg_frame =new();
cg_mode  =new();
cg_rx_err=new();
cg_iir   =new();
cg_fifo  =new();
endfunction

function void build_phase(uvm_phase phase);
super.build_phase(phase);
if(!uvm_config_db#(uart_cfg)::get(this,"","uart_cfg",u_cfg))
`uvm_fatal("SB","UART_CFG GETTING FAILED")
endfunction

function void compare(string what,bit [7:0] act,bit [7:0] exp,bit [7:0] msk=8'hff);
if((act&msk)!==(exp&msk))
	`uvm_error("SB",$sformatf("%s mismatch: read %02h expected %02h (mask %02h)",what,act,exp,msk))
endfunction

function void rx_push(bit [7:0] d,bit p,bit f,bit b);
pe|=p;
fe|=f;
bi|=b;
if(rx_q.size()>=16)
begin
	oe=1'b1;
	n_lost++;
	`uvm_info("SB",$sformatf("RX FIFO full, %02h is lost (overrun)",d),UVM_MEDIUM)
end
else
	rx_q.push_back(d);
cg_rx_err.sample(p,f,b,oe);
endfunction

//------------------------------------------------------------------ APB
function void write_apb(apb_xtn xtn);
bit [4:0] a=xtn.addr[6:2];
bit [7:0] d=xtn.data[7:0];

if(xtn.write)
begin
	case(a)
	5'h0 : if(mcr[4]) rx_push(d&u_cfg.mask(),0,0,0);//loopback: THR goes to the own receiver
	       else       tx_q.push_back(d);
	5'h1 : ier=d[3:0];
	5'h2 : begin
	       fcr=d;
	       if(d[1]) rx_q.delete();
	       if(d[2])//the character already in the shift register still goes out
	       begin
	       	if(u_cfg.tx_in_frame && tx_q.size()>0) tx_q=tx_q[0:0];
	       	else                                   tx_q.delete();
	       end
	       end
	5'h3 : begin lcr=d; u_cfg.lcr=d; end
	5'h4 : begin mcr=d[4:0]; u_cfg.loopback=d[4]; end
	5'h7 : begin div1=d; u_cfg.divisor={div2,div1}; end
	5'h8 : begin div2=d; u_cfg.divisor={div2,div1}; end
	default : ;
	endcase
	return;
end

if(xtn.data[31:8]!=0)
	`uvm_error("SB",$sformatf("PRDATA[31:8] = %06h, expected 0",xtn.data[31:8]))

case(a)
5'h0 : begin
       if(rx_q.size()==0)
       	`uvm_error("SB",$sformatf("RBR read %02h but the RX FIFO model is empty",d))
       else
       begin
       	cg_fifo.sample(rx_q.size());
       	compare("RBR",d,rx_q.pop_front());
       end
       n_rd++;
       end
5'h1 : begin compare("IER",d,{4'h0,ier}); n_reg++; end
5'h2 : check_iir(d);
5'h3 : begin compare("LCR",d,lcr); n_reg++; end
5'h4 : begin compare("MCR",d,{3'b000,mcr}); n_reg++; end
5'h5 : check_lsr(d);
5'h6 : begin compare("MSR",d,8'h00); n_reg++; end
5'h7 : begin compare("DIV1",d,div1); n_reg++; end
5'h8 : begin compare("DIV2",d,div2); n_reg++; end
default : begin compare($sformatf("unmapped %02h",xtn.addr),d,8'h00); n_reg++; end
endcase
endfunction

function void check_lsr(bit [7:0] d);
bit [7:0] exp={pe|fe|bi,2'b00,bi,fe,pe,oe,rx_q.size()!=0};
bit [7:0] msk=8'h9f;
if(mcr[4]) msk[0]=1'b0;//loopback characters arrive one frame after the write
if(!u_cfg.rx_in_frame)//the DUT may already hold a character the monitor has not finished
begin
	compare("LSR",d,exp,msk);
	n_lsr++;
end
oe=0; pe=0; fe=0; bi=0;
endfunction

function void check_iir(bit [7:0] d);
bit ls=oe|pe|fe|bi;
if(d[7:4]!=4'hc || !(d[3:0] inside {4'h1,4'h2,4'h4,4'h6,4'hc}))
	`uvm_error("SB",$sformatf("IIR read %02h is not a legal value",d))
if(ier==4'h0)
	compare("IIR (no interrupt enabled)",d,8'hc1);
else if(ier[2] && ls && !u_cfg.rx_in_frame)
	compare("IIR (line status pending)",d,8'hc6);
cg_iir.sample(d[3:0],fcr[7:6]);
n_iir++;
endfunction

//------------------------------------------------------------- TXD
function void write_utx(uart_xtn xtn);
bit [7:0] exp;
if(xtn.is_break)
begin
	if(!lcr[6]) `uvm_error("SB","break on TXD without LCR[6]")
	return;
end
if(tx_q.size()==0)
begin
	`uvm_error("SB",$sformatf("unexpected character on TXD: %s",xtn.convert2string()))
	return;
end
exp=tx_q.pop_front()&u_cfg.mask();
compare("TXD data",xtn.data&u_cfg.mask(),exp);
if(xtn.parity_err)  `uvm_error("SB",$sformatf("wrong parity bit on TXD for %02h",exp))
if(xtn.framing_err) `uvm_error("SB",$sformatf("stop bit low on TXD for %02h",exp))
if(xtn.stop2_err)   `uvm_error("SB",$sformatf("second stop bit low on TXD for %02h",exp))
cg_frame.sample(lcr,0);
cg_mode.sample(u_cfg.rx_in_frame,u_cfg.divisor);
n_tx++;
endfunction

//------------------------------------------------------------- RXD
function void write_urx(uart_xtn xtn);
if(mcr[4]) return;//loopback: RXD is ignored by the DUT
rx_push(xtn.data&u_cfg.mask(),xtn.parity_err,xtn.framing_err,xtn.is_break);
if(!xtn.is_break)
begin
	cg_frame.sample(lcr,1);
	cg_mode.sample(u_cfg.tx_in_frame,u_cfg.divisor);
end
n_rx++;
endfunction

function void check_phase(uvm_phase phase);
super.check_phase(phase);
if(tx_q.size()!=0)
	`uvm_error("SB",$sformatf("%0d byte(s) written to THR never appeared on TXD",tx_q.size()))
if(rx_q.size()!=0)
	`uvm_info("SB",$sformatf("%0d received character(s) left unread in the RX FIFO",rx_q.size()),UVM_LOW)
endfunction

function void report_phase(uvm_phase phase);
super.report_phase(phase);
`uvm_info("SB",$sformatf({"checked: %0d TX characters, %0d RX characters (%0d lost to overrun), ",
          "%0d RBR reads, %0d register reads, %0d LSR reads, %0d IIR reads"},
          n_tx,n_rx,n_lost,n_rd,n_reg,n_lsr,n_iir),UVM_NONE)
endfunction

endclass
