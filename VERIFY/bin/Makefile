#===============================================================================
# APB UART (16550) - one UART, APB agent + UART agent - VCS / UVM Makefile
#===============================================================================

PROJ_HOME ?= $(abspath $(CURDIR)/../..)
RTL_HOME  ?= $(PROJ_HOME)/RTL
TB_HOME   ?= $(PROJ_HOME)/VERIFY
OUT_HOME  ?= $(PROJ_HOME)/outputs

#-------------------------------------------------------------------------------
# TOOL PATHS
#-------------------------------------------------------------------------------

# Override on the command line or in the environment to match your install
VCS_HOME   ?= /tools/synopsys/vcs/R-2020.12-SP2
VERDI_HOME ?= /tools/synopsys/verdi/R-2020.12-SP2

# Tool environment, so make works without sourcing a setup script first.
# The licence default assumes the licence server runs on this host.
export VCS_HOME VERDI_HOME
export SNPSLMD_LICENSE_FILE ?= 27000@$(shell hostname -s)
export PATH := $(VCS_HOME)/bin:$(VERDI_HOME)/bin:$(PATH)

#-------------------------------------------------------------------------------
# TEST / RUN OPTIONS
#-------------------------------------------------------------------------------

UVM_TEST  ?= uart_tx_test
SEED      ?= 1
GUI       ?= 0
DUMP      ?= 0
VERBOSITY ?= UVM_LOW

#-------------------------------------------------------------------------------
# SEED
#-------------------------------------------------------------------------------

ifeq ($(SEED),random)
    COMMON_RUN_OPTS += +ntb_random_seed_automatic
else
    COMMON_RUN_OPTS += +ntb_random_seed=$(SEED)
endif

#-------------------------------------------------------------------------------
# GUI
#-------------------------------------------------------------------------------

ifeq ($(GUI),1)
    COMMON_RUN_OPTS += -gui
endif

#===============================================================================
# COVERAGE
#===============================================================================

# Functional coverage comes from the scoreboard covergroups (cg_frame, cg_mode,
# cg_rx_err, cg_iir, cg_fifo). Code coverage is collected on the DUT only
# (cm_hier.cfg), assertion coverage on the testbench top (cm_assert_hier.cfg),
# so the UVM library's own asserts are left out. Every test adds to uart_cov.vdb.

COVERAGE_OPTS = line+cond+fsm+tgl+branch+assert
COV_DIR       = ./uart_cov.vdb

#-------------------------------------------------------------------------------
# Compilation Options
#-------------------------------------------------------------------------------

COMMON_COMPILE_OPTS += -full64
COMMON_COMPILE_OPTS += -sverilog
COMMON_COMPILE_OPTS += -l ./logs/compile.log
COMMON_COMPILE_OPTS += -lca
COMMON_COMPILE_OPTS += -kdb
COMMON_COMPILE_OPTS += +lint=none
COMMON_COMPILE_OPTS += -timescale=1ns/1ps
COMMON_COMPILE_OPTS += -debug_access+all
COMMON_COMPILE_OPTS += +warn=noLCA_FEATURES_ENABLED

#-------------------------------------------------------------------------------
# CODE + ASSERTION COVERAGE
#-------------------------------------------------------------------------------

COMMON_COMPILE_OPTS += -cm $(COVERAGE_OPTS)
COMMON_COMPILE_OPTS += -cm_hier ./cm_hier.cfg
COMMON_COMPILE_OPTS += -cm_assert_hier ./cm_assert_hier.cfg
COMMON_COMPILE_OPTS += -cm_dir $(COV_DIR)

#-------------------------------------------------------------------------------
# TOP
#-------------------------------------------------------------------------------

COMMON_COMPILE_OPTS += -top top

#===============================================================================
# RTL
#===============================================================================

RTL_COMPILE_OPTS += $(RTL_HOME)/uart_fifo.v
RTL_COMPILE_OPTS += $(RTL_HOME)/uart_tx.v
RTL_COMPILE_OPTS += $(RTL_HOME)/uart_rx.v
RTL_COMPILE_OPTS += $(RTL_HOME)/uart_reg.v
RTL_COMPILE_OPTS += $(RTL_HOME)/uart_16550.v

#===============================================================================
# UVM TB
#===============================================================================

TB_COMPILE_OPTS += -ntb_opts uvm-1.2

#-------------------------------------------------------------------------------
# UVM TB Directories
#-------------------------------------------------------------------------------

TB_COMPILE_OPTS += +incdir+$(TB_HOME)/uvm_tb/env
TB_COMPILE_OPTS += +incdir+$(TB_HOME)/uvm_tb/sb
TB_COMPILE_OPTS += +incdir+$(TB_HOME)/uvm_tb/seq
TB_COMPILE_OPTS += +incdir+$(TB_HOME)/uvm_tb/test

#-------------------------------------------------------------------------------
# Agents
#-------------------------------------------------------------------------------

TB_COMPILE_OPTS += +incdir+$(TB_HOME)/uvc/agent_top/apb_agent
TB_COMPILE_OPTS += +incdir+$(TB_HOME)/uvc/agent_top/uart_agent

#-------------------------------------------------------------------------------
# Interfaces
#-------------------------------------------------------------------------------

TB_COMPILE_OPTS += $(TB_HOME)/uvc/agent_top/apb_agent/apb_if.sv
TB_COMPILE_OPTS += $(TB_HOME)/uvc/agent_top/uart_agent/uart_if.sv

#-------------------------------------------------------------------------------
# TB Package
#-------------------------------------------------------------------------------

TB_COMPILE_OPTS += $(TB_HOME)/uvm_tb/test/test_pkg.sv

#-------------------------------------------------------------------------------
# TOP
#-------------------------------------------------------------------------------

TB_COMPILE_OPTS += $(TB_HOME)/bench/top.sv

#===============================================================================
# RUNTIME OPTIONS
#===============================================================================

COMMON_RUN_OPTS += +UVM_NO_RELNOTES
COMMON_RUN_OPTS += +UVM_VERBOSITY=$(VERBOSITY)
ifeq ($(DUMP),1)
    COMMON_RUN_OPTS += +ENABLE_DUMP +fsdbfile=$(OUT_HOME)/waves/$(UVM_TEST).fsdb
endif

#-------------------------------------------------------------------------------
# COVERAGE DURING SIMULATION
#-------------------------------------------------------------------------------

COMMON_RUN_OPTS += -cm $(COVERAGE_OPTS)
COMMON_RUN_OPTS += -cm_dir $(COV_DIR)
COMMON_RUN_OPTS += -cm_name $(UVM_TEST)_$(SEED)

#===============================================================================
# TEST LIST
#===============================================================================

TESTS  = uart_reset_test             # run_test1   reset values, divisor 0 holds TX
TESTS += uart_reg_rw_test            # run_test2   walking 1/0 + random register read back
TESTS += uart_reg_access_test        # run_test3   read only / unmapped addresses
TESTS += uart_tx_test                # run_test4   DUT transmits (THR -> TXD)
TESTS += uart_rx_test                # run_test5   DUT receives (RXD -> RBR)
TESTS += uart_full_duplex_test       # run_test6   transmit and receive together
TESTS += uart_all_formats_test       # run_test7   all 64 LCR formats, TX and RX
TESTS += uart_baud_rate_test         # run_test8   divisors 1..261, baud_o period
TESTS += uart_baud_tolerance_test    # run_test9   RX with the sender +/-3% off
TESTS += uart_parity_error_test      # run_test10  driver sends a wrong parity bit
TESTS += uart_framing_error_test     # run_test11  driver sends a 0 stop bit
TESTS += uart_break_test             # run_test12  RX break and TX break (LCR[6])
TESTS += uart_overrun_test           # run_test13  RX FIFO overrun
TESTS += uart_fifo_test              # run_test14  TX FIFO depth, THRE/TEMT, FCR flush
TESTS += uart_rx_trigger_irq_test    # run_test15  RX data interrupt at 1/4/8/14
TESTS += uart_rx_timeout_irq_test    # run_test16  character time-out interrupt
TESTS += uart_thre_irq_test          # run_test17  THR empty interrupt
TESTS += uart_line_status_irq_test   # run_test18  line status interrupt
TESTS += uart_irq_priority_test      # run_test19  IIR priority
TESTS += uart_loopback_test          # run_test20  MCR loopback
TESTS += uart_rx_glitch_test         # run_test21  short pulses on RXD rejected
TESTS += uart_random_test            # run_test22  constrained random config, traffic, errors

TEST_NUMS := $(shell seq 1 $(words $(TESTS)))
RUN_TESTS := $(addprefix run_test,$(TEST_NUMS))

#===============================================================================
# TEST TARGETS
#===============================================================================

.PHONY: help info compile run regress regress_report save waves report functional_cov \
        code_cov cov verdi all clean $(RUN_TESTS)

help:
	@echo ""
	@echo "APB UART VCS/UVM Makefile (one DUT)"
	@echo "Usage: make <target> [UVM_TEST=class_name] [SEED=random|number] [DUMP=0|1] [GUI=0|1]"
	@echo "                     [VERBOSITY=UVM_LOW|UVM_MEDIUM|UVM_HIGH]"
	@echo ""
	@echo "General targets:"
	@echo "  make compile        Compile RTL + UVM testbench"
	@echo "  make run            Run selected test (UVM_TEST=class_name)"
	@echo "  make regress        Compile once, run every listed test, save passed logs"
	@echo "  make regress_report PASS/FAIL table of the last runs"
	@echo "  make save           Copy passed logs + summary to outputs/"
	@echo "  make waves          Rerun every test with DUMP=1 (outputs/waves/<test>.fsdb)"
	@echo "  make all            Clean + compile + regress + coverage report"
	@echo "  make verdi          Open outputs/waves/<UVM_TEST>.fsdb"
	@echo "  make clean          Remove generated files (outputs/ is kept)"
	@echo "  make info           Show Makefile variables"
	@echo ""
	@echo "Individual test targets:"
	@n=1; for t in $(TESTS); do printf "  make run_test%-6s %s\n" $$n $$t; n=$$((n+1)); done
	@echo ""
	@echo "Coverage/report targets: make report | make functional_cov | make code_cov | make cov"
	@echo ""

info:
	@echo ""
	@echo "---------------- Makefile variables ----------------"
	@echo "PROJ_HOME  = $(PROJ_HOME)"
	@echo "RTL_HOME   = $(RTL_HOME)"
	@echo "TB_HOME    = $(TB_HOME)"
	@echo "OUT_HOME   = $(OUT_HOME)"
	@echo "VCS_HOME   = $(VCS_HOME)"
	@echo "VERDI_HOME = $(VERDI_HOME)"
	@echo "LICENSE    = $(SNPSLMD_LICENSE_FILE)"
	@echo "UVM_TEST   = $(UVM_TEST)"
	@echo "SEED       = $(SEED)"
	@echo "DUMP       = $(DUMP)"
	@echo "VERBOSITY  = $(VERBOSITY)"
	@echo "COVERAGE   = Functional + $(COVERAGE_OPTS)"
	@echo "TESTS      = $(words $(TESTS)) tests"
	@echo "----------------------------------------------------"

compile:
	@mkdir -p logs
	@rm -f logs/compile.log
	vcs $(COMMON_COMPILE_OPTS) \
	    $(RTL_COMPILE_OPTS) \
	    $(TB_COMPILE_OPTS)

# Run one test. Each test writes to a separate log and adds to the coverage database.
# simv is rebuilt when it is missing or older than an RTL/TB source file.
run:
	@if [ ! -x ./simv ]; then \
	  echo "simv missing - compiling"; \
	  $(MAKE) --no-print-directory compile; \
	elif [ -n "`find $(RTL_HOME) $(TB_HOME) -name '*.*v' -newer ./simv | head -1`" ]; then \
	  echo "sources changed since the last compile - recompiling"; \
	  rm -rf simv simv.daidir csrc; \
	  $(MAKE) --no-print-directory compile; \
	fi
	@mkdir -p logs $(OUT_HOME)/waves
	./simv +UVM_TESTNAME=$(UVM_TEST) $(COMMON_RUN_OPTS) -l ./logs/$(UVM_TEST).log
	@if grep -q "TEST PASSED" ./logs/$(UVM_TEST).log; then \
	  echo "==> PASS  $(UVM_TEST)  (seed $(SEED), logs/$(UVM_TEST).log)"; \
	else \
	  echo "==> FAIL  $(UVM_TEST)  (seed $(SEED), logs/$(UVM_TEST).log)"; \
	fi

# run_test1 .. run_test22, numbered as in the TEST LIST above
$(foreach n,$(TEST_NUMS),$(eval run_test$(n): ; @$$(MAKE) --no-print-directory run UVM_TEST=$(word $(n),$(TESTS))))

# Run all test classes sequentially. Compile only once, then preserve one log per test.
regress: compile
	@for test in $(TESTS); do \
	  echo ""; echo "============================================================"; \
	  echo "REGRESSION: $$test"; \
	  echo "============================================================"; \
	  $(MAKE) --no-print-directory run UVM_TEST=$$test > /dev/null; \
	  grep -h "TEST PASSED\|TEST FAILED" ./logs/$$test.log | tail -1; \
	done
	@$(MAKE) --no-print-directory regress_report
	@$(MAKE) --no-print-directory save

regress_report:
	@echo ""
	@echo "==================== REGRESSION RESULT ===================="
	@pass=0; fail=0; n=1; \
	for test in $(TESTS); do \
	  if grep -q "TEST PASSED" ./logs/$$test.log 2>/dev/null; then r=PASS; pass=$$((pass+1)); \
	  else r=FAIL; fail=$$((fail+1)); fi; \
	  printf "  %-4s  run_test%-3s %s\n" $$r $$n $$test; n=$$((n+1)); \
	done; \
	echo "-----------------------------------------------------------"; \
	echo "  $$pass passed, $$fail failed, $(words $(TESTS)) total"; \
	echo "==========================================================="

# Passed logs and a summary go to outputs/, which make clean keeps
save:
	@mkdir -p $(OUT_HOME)/logs
	@cp -f ./logs/compile.log $(OUT_HOME)/logs/ 2>/dev/null || true
	@( echo "SEED=$(SEED)  `date '+%Y-%m-%d %H:%M'`"; echo ""; \
	  for test in $(TESTS); do \
	    if grep -q "TEST PASSED" ./logs/$$test.log 2>/dev/null; then \
	      cp -f ./logs/$$test.log $(OUT_HOME)/logs/; r=PASS; else r=FAIL; fi; \
	    printf "%-28s %s   UVM_ERROR : %4s   UVM_FATAL : %4s\n" $$test $$r \
	      "`grep -h '^UVM_ERROR :' ./logs/$$test.log 2>/dev/null | awk '{print $$3}'`" \
	      "`grep -h '^UVM_FATAL :' ./logs/$$test.log 2>/dev/null | awk '{print $$3}'`"; \
	  done ) > $(OUT_HOME)/summary.txt
	@echo "Passed logs saved in $(OUT_HOME)/logs, summary in $(OUT_HOME)/summary.txt"

# Waveforms for every test (outputs/waves/<test>.fsdb)
waves:
	@for test in $(TESTS); do \
	  $(MAKE) --no-print-directory run UVM_TEST=$$test DUMP=1 | grep "==>"; \
	done
	@ls -l $(OUT_HOME)/waves

report:
	@echo "Generating coverage report..."
	urg -dir $(COV_DIR) -format both -report ./uart_urg_report
	@echo "Report generated at ./uart_urg_report"

functional_cov:
	@echo "Opening scoreboard functional coverage..."
	@firefox ./uart_urg_report/groups.html &

code_cov:
	@echo "Opening code coverage..."
	@firefox ./uart_urg_report/hierarchy.html &

cov:
	@firefox ./uart_urg_report/dashboard.html &

verdi:
	verdi -dbdir ./simv.daidir -ssf $(OUT_HOME)/waves/$(UVM_TEST).fsdb &

all: clean compile regress report

clean:
	rm -rf simv simv.daidir csrc logs waves
	rm -rf uart_cov* uart_urg_report* verdiLog DVEfiles
	rm -rf novas* ucli.key *.fsdb *.vpd *.log *.key *.vdb
	rm -rf vc_hdrs.h vdCovLog verdi_config_file tr_db.log .fsm.sch.verilog.xml
	@echo "Clean completed."
