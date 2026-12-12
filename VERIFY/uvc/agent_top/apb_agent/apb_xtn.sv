class apb_xtn extends uvm_sequence_item;

rand bit [31:0] addr;
rand bit [31:0] data;//write data, read data after the transfer
rand bit        write;
bit             slverr;

`uvm_object_utils_begin(apb_xtn)
`uvm_field_int(addr,  UVM_ALL_ON)
`uvm_field_int(data,  UVM_ALL_ON)
`uvm_field_int(write, UVM_ALL_ON)
`uvm_field_int(slverr,UVM_ALL_ON)
`uvm_object_utils_end

constraint c_addr {addr[1:0]==2'b00; addr<32'h40;}

function new(string name="apb_xtn");
super.new(name);
endfunction

function string convert2string();
return $sformatf("%s addr=%02h data=%02h",write?"WR":"RD",addr,data[7:0]);
endfunction

endclass
