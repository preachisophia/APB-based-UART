//one character on the serial line.
//driver : the rand fields say what to drive on RXD (data, errors to inject, gap, baud offset)
//monitor: data and the error flags it decoded from TXD or RXD
class uart_xtn extends uvm_sequence_item;

rand bit [7:0]    data;
rand bit          parity_err; //drive the wrong parity bit
rand bit          framing_err;//drive the stop bit as 0
rand bit          is_break;   //hold RXD low for brk_chars character times
rand int unsigned brk_chars;
rand bit          is_glitch;  //short low pulse, not a character
rand int unsigned idle_bits;  //idle (high) bit times before the start bit
rand int          baud_pct;   //bit time of the driver = nominal * (100+baud_pct)/100
bit               stop2_err;  //monitor only: second stop bit low on TXD

`uvm_object_utils_begin(uart_xtn)
`uvm_field_int(data,       UVM_ALL_ON)
`uvm_field_int(parity_err, UVM_ALL_ON)
`uvm_field_int(framing_err,UVM_ALL_ON)
`uvm_field_int(is_break,   UVM_ALL_ON)
`uvm_field_int(brk_chars,  UVM_ALL_ON|UVM_DEC)
`uvm_field_int(is_glitch,  UVM_ALL_ON)
`uvm_field_int(idle_bits,  UVM_ALL_ON|UVM_DEC)
`uvm_field_int(baud_pct,   UVM_ALL_ON|UVM_DEC)
`uvm_field_int(stop2_err,  UVM_ALL_ON)
`uvm_object_utils_end

//a good character unless a sequence asks for an error
constraint c_no_err    {soft parity_err==0; soft framing_err==0; soft is_break==0; soft is_glitch==0;}

//only one kind of error per item
constraint c_one_err   {int'(parity_err)+int'(framing_err)+int'(is_break)+int'(is_glitch)<=1;}

//mostly back to back characters, sometimes a gap of a few bit times
constraint c_idle      {idle_bits inside {[0:6]}; idle_bits dist {0:=60, [1:2]:/30, [3:6]:/10};}

//nominal baud rate unless a sequence asks for an offset; a UART tolerates about +/-3%
constraint c_baud      {baud_pct inside {[-3:3]}; soft baud_pct==0;}

constraint c_brk       {brk_chars inside {[1:3]};}

//a framing error with bit 0 high: the line is not low for a whole character,
//so the DUT must report FE and not a break
constraint c_fe_data   {framing_err -> data[0]==1'b1;}

//a break carries no data
constraint c_brk_data  {is_break -> data==8'h00;}

function new(string name="uart_xtn");
super.new(name);
endfunction

function string convert2string();
if(is_break)  return $sformatf("BREAK (%0d chars)",brk_chars);
if(is_glitch) return "GLITCH";
return $sformatf("data=%02h%s%s%s%s",data,parity_err?" PE":"",framing_err?" FE":"",stop2_err?" STOP2":"",
                 baud_pct!=0?$sformatf(" baud%+0d%%",baud_pct):"");
endfunction

endclass
