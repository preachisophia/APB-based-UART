interface apb_if(input bit PCLK);

logic        PRESETn;
logic [31:0] PADDR;
logic [31:0] PWDATA;
logic [31:0] PRDATA;
logic        PWRITE;
logic        PENABLE;
logic        PSEL;
logic        PREADY;
logic        PSLVERR;

clocking apb_drv_cb@(posedge PCLK);
default input #1 output #1;
output PADDR,PWDATA,PWRITE,PENABLE,PSEL;
input  PRDATA,PREADY,PSLVERR;
endclocking

clocking apb_mon_cb@(posedge PCLK);
default input #1;
input PADDR,PWDATA,PWRITE,PENABLE,PSEL,PRDATA,PREADY,PSLVERR;
endclocking

modport apb_drv_mp(clocking apb_drv_cb,input PRESETn);
modport apb_mon_mp(clocking apb_mon_cb,input PRESETn);

//---------------------------------------------------------------- ASSERTIONS
//SETUP cycle (PSEL without PENABLE) before every ACCESS cycle
property p_setup;
@(posedge PCLK) disable iff(!PRESETn)
$rose(PSEL) |-> !PENABLE ##1 PENABLE;
endproperty

//address, direction and write data held during the wait state
property p_stable;
@(posedge PCLK) disable iff(!PRESETn)
(PSEL && PENABLE && !PREADY) |=> PSEL && PENABLE && $stable(PADDR) && $stable(PWRITE) && $stable(PWDATA);
endproperty

//PREADY only in the ACCESS cycle, PSLVERR never set
property p_ready;
@(posedge PCLK) disable iff(!PRESETn)
PREADY |-> PSEL && PENABLE && !PSLVERR;
endproperty

//one wait state: ACCESS cycle without PREADY, then PREADY
property p_wait;
@(posedge PCLK) disable iff(!PRESETn)
$rose(PENABLE) |-> !PREADY ##1 PREADY;
endproperty

//control signals never X/Z after reset
property p_known;
@(posedge PCLK) disable iff(!PRESETn)
!$isunknown({PSEL,PENABLE}) && (PSEL -> !$isunknown({PADDR,PWRITE}));
endproperty

//read data known when the read completes
property p_rdata;
@(posedge PCLK) disable iff(!PRESETn)
(PSEL && PENABLE && PREADY && !PWRITE) |-> !$isunknown(PRDATA);
endproperty

A_SETUP  : assert property(p_setup)  else $error("APB: PENABLE without a SETUP cycle");
A_STABLE : assert property(p_stable) else $error("APB: control/data changed in the wait state");
A_READY  : assert property(p_ready)  else $error("APB: PREADY outside ACCESS or PSLVERR set");
A_WAIT   : assert property(p_wait)   else $error("APB: slave did not insert one wait state");
A_KNOWN  : assert property(p_known)  else $error("APB: X/Z on PSEL/PENABLE/PADDR/PWRITE");
//8 bit registers: PRDATA[31:8] always 0 on a read
property p_rdata_upper;
@(posedge PCLK) disable iff(!PRESETn)
(PSEL && PENABLE && PREADY && !PWRITE) |-> PRDATA[31:8]==24'h0;
endproperty

A_RDATA  : assert property(p_rdata)  else $error("APB: X/Z on PRDATA");
A_RUPPER : assert property(p_rdata_upper) else $error("APB: PRDATA[31:8] not 0");

//---------------------------------------------------------------- COVER
C_WRITE  : cover property(@(posedge PCLK) disable iff(!PRESETn) PSEL && PENABLE && PREADY &&  PWRITE);
C_READ   : cover property(@(posedge PCLK) disable iff(!PRESETn) PSEL && PENABLE && PREADY && !PWRITE);
C_WAIT   : cover property(@(posedge PCLK) disable iff(!PRESETn) PSEL && PENABLE && !PREADY ##1 PREADY);

endinterface
