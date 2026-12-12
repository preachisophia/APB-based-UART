//line settings of the DUT. The scoreboard keeps lcr/divisor/loopback in step with the
//APB writes, so the driver and the monitors use the same format and bit time as the DUT.
class uart_cfg extends uvm_object;

`uvm_object_utils(uart_cfg)
virtual uart_if vif;
uvm_active_passive_enum is_active=UVM_ACTIVE;//driver on RXD

bit [15:0] divisor =16'd0;
bit [7:0]  lcr     =8'h03;
bit        loopback=1'b0;

//filled in by the monitors
int unsigned tx_frames;
int unsigned rx_frames;
bit          tx_in_frame;
bit          rx_in_frame;
event        tx_frame_e;
event        rx_frame_e;

function new(string name="uart_cfg");
super.new(name);
endfunction

function int data_bits();
return 5+lcr[1:0];
endfunction

function bit parity_en();
return lcr[3];
endfunction

function bit [7:0] mask();
return 8'hff>>(2'd3-lcr[1:0]);
endfunction

//LCR[4]=1 even, 0 odd. LCR[5]=1 stick parity (bit is ~LCR[4])
function bit parity(bit [7:0] d);
d=d&mask();
if(lcr[5]) return ~lcr[4];
return lcr[4]?^d:~^d;
endfunction

function int bit_clks();
return 16*divisor;
endfunction

//one character in 16x ticks: start + data + parity + stop bit(s)
function int char_ticks();
return 16*(2+data_bits()+parity_en())+(lcr[2]?(data_bits()==5?8:16):0);
endfunction

function int char_clks();
return char_ticks()*divisor;
endfunction

task wait_clks(int n);
repeat(n) @(posedge vif.clk);
endtask

task wait_bits(int n);
wait_clks(n*bit_clks());
endtask

task wait_chars(int n);
wait_clks(n*char_clks());
endtask

function string lcr_str();
string p;
if(!lcr[3])     p="N";
else if(lcr[5]) p=lcr[4]?"S0":"S1";
else            p=lcr[4]?"E":"O";
return $sformatf("%0d%s%s",data_bits(),p,!lcr[2]?"1":(data_bits()==5?"1.5":"2"));
endfunction

endclass
