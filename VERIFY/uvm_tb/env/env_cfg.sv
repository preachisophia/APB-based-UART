class env_cfg extends uvm_object;

`uvm_object_utils(env_cfg)
apb_cfg  a_cfg;
uart_cfg u_cfg;

bit has_sb=1;

function new(string name="env_cfg");
super.new(name);
endfunction

endclass
