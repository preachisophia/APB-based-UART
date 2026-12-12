//sequence on the UART sequencer: n characters driven into RXD of the DUT.
//The knobs are rand so a virtual sequence can set them with randomize() with {...}.
// - error knobs (parity_err, framing_err, is_break, is_glitch): every character gets that error
// - err_pct > 0: random traffic, each character gets a random error with that probability
class uart_seq extends uvm_sequence#(uart_xtn);

`uvm_object_utils(uart_seq)

rand int unsigned n;
rand int unsigned err_pct;
rand bit          parity_err;
rand bit          framing_err;
rand bit          is_break;
rand bit          is_glitch;
rand int          baud_pct;
rand bit          gaps;     //random idle time between characters
bit               fixed;    //send data_fix instead of random data
bit [7:0]         data_fix;

constraint c_n       {n inside {[1:64]}; soft n inside {[1:16]};}
constraint c_default {soft err_pct==0; soft parity_err==0; soft framing_err==0;
                      soft is_break==0; soft is_glitch==0; soft baud_pct==0; soft gaps==0;}
constraint c_err_pct {err_pct<=50;}
constraint c_baud    {baud_pct inside {[-3:3]};}
constraint c_one_err {int'(parity_err)+int'(framing_err)+int'(is_break)+int'(is_glitch)<=1;}
//random errors and forced errors are not mixed
constraint c_mixed   {err_pct>0 -> !parity_err && !framing_err && !is_break && !is_glitch;}

function new(string name="uart_seq");
super.new(name);
endfunction

task body();
repeat(n)
begin
	req=uart_xtn::type_id::create("req");
	start_item(req);
	if(!req.randomize() with {
		if(local::err_pct==0)
		{
			parity_err ==local::parity_err;
			framing_err==local::framing_err;
			is_break   ==local::is_break;
			is_glitch  ==local::is_glitch;
		}
		else
		{
			parity_err  dist {1:=local::err_pct,   0:=100};
			framing_err dist {1:=local::err_pct,   0:=100};
			is_break    dist {1:=local::err_pct/4, 0:=100};
			is_glitch==0;//a glitch is no character, readers would wait for it
		}
		baud_pct==local::baud_pct;
		if(!local::gaps) idle_bits==0;
		if(local::fixed && !is_break) data==local::data_fix;
	})
		`uvm_fatal("UART_SEQ","uart_xtn randomization failed")
	finish_item(req);
end
endtask

endclass
