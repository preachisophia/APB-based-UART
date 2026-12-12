# APB UART (16550) – UVM Verification

UVM verification of an APB-based UART, register compatible with the NS16550A (FIFO mode, no modem lines).
One DUT, an active APB agent on the CPU side and an active UART agent on the serial side.

**Results:** 22/22 tests pass · functional coverage 100% · assertion coverage 100% · line 98% · branch 97%

## Design under test

| Feature | Details |
|---|---|
| Bus | AMBA APB slave, one wait state, 8-bit registers in 32-bit slots |
| Registers | RBR/THR, IER, IIR/FCR, LCR, MCR (loopback), LSR, MSR, DIV1, DIV2 |
| FIFOs | 16 × 8 TX and RX |
| Frame | 5–8 data bits, none/odd/even/stick parity, 1, 1.5 or 2 stop bits |
| Baud | PCLK / (16 × divisor) |
| Errors | parity, framing, break, overrun |
| Interrupts | line status > RX data (trigger 1/4/8/14) > character time-out > THR empty |

## Testbench

```
            virtual sequencer
           /                 \
     APB agent            UART agent
  (seqr, driver,      (seqr, driver -> RXD,
    monitor)        TX monitor, RX monitor)
        |                    |
        +---- UART DUT ------+
        |                    |
        +---> scoreboard <---+
```

- **APB agent** – programs registers, writes THR, reads RBR/LSR/IIR.
- **UART agent** – the driver sends frames into RXD with the DUT's format and divisor and can inject a wrong parity bit, a 0 stop bit, a break, a ¼-bit glitch or a ±3% baud offset. Two monitors decode TXD and RXD.
- **Scoreboard** – reference model: shadow registers, expected TX queue, 16-deep RX FIFO model, LSR/IIR prediction, FIFO flush and loopback.
- **Assertions** – APB protocol (`apb_if`), serial lines (`uart_if`), DUT internals (`top`).
- **Coverage** – frame format crosses, half/full duplex × divisor, RX errors, IIR codes × trigger level, RX FIFO level.

```
RTL/                      design
VERIFY/bench/top.sv       DUT, interfaces, white-box assertions
VERIFY/uvc/agent_top/     apb_agent/, uart_agent/
VERIFY/uvm_tb/            env/, sb/, seq/, test/
VERIFY/bin/Makefile       compile, run, regress, waves, coverage
outputs/                  logs, summary, waves (FSDB), screenshots, coverage
bug_injection/            planted bugs: patch, logs, waves, screenshots
```

## Running (VCS + Verdi)

```bash
cd VERIFY/bin
make regress                                 # compile once, run all 22 tests
make run UVM_TEST=uart_rx_test SEED=5        # one test
make run UVM_TEST=uart_rx_test DUMP=1        # with FSDB in outputs/waves
make verdi UVM_TEST=uart_rx_test             # open the waves
make report                                  # coverage report (urg)
```

Set `VCS_HOME`, `VERDI_HOME` and `SNPSLMD_LICENSE_FILE` for your install if the Makefile defaults do not match.

## Tests

| # | Test | Checks |
|---|---|---|
| 1 | uart_reset_test | reset values, idle line, no baud tick at divisor 0 |
| 2 | uart_reg_rw_test | walking 1/0 and random read-back on R/W registers |
| 3 | uart_reg_access_test | read-only and unmapped addresses |
| 4 | uart_tx_test | THR → TXD, more than the FIFO depth, several formats |
| 5 | uart_rx_test | RXD → RBR, back to back and with gaps, full FIFO |
| 6 | uart_full_duplex_test | TX and RX at the same time |
| 7 | uart_all_formats_test | all 64 LCR[5:0] formats, both directions |
| 8 | uart_baud_rate_test | baud_o period = divisor, divisors 1–261 |
| 9 | uart_baud_tolerance_test | receive with the sender ±3% off |
| 10 | uart_parity_error_test | wrong parity bit → LSR.PE |
| 11 | uart_framing_error_test | 0 stop bit → LSR.FE |
| 12 | uart_break_test | RX break → LSR.BI, TX break via LCR[6] |
| 13 | uart_overrun_test | 17th character with a full FIFO → LSR.OE |
| 14 | uart_fifo_test | TX FIFO depth, THRE/TEMT, FCR flush |
| 15 | uart_rx_trigger_irq_test | RX data interrupt at 1/4/8/14 |
| 16 | uart_rx_timeout_irq_test | character time-out interrupt |
| 17 | uart_thre_irq_test | THR empty interrupt set/clear/mask |
| 18 | uart_line_status_irq_test | line status interrupt for PE/FE/BI/OE |
| 19 | uart_irq_priority_test | IIR priority |
| 20 | uart_loopback_test | MCR loopback, TXD idle, RXD ignored |
| 21 | uart_rx_glitch_test | short pulses on RXD rejected |
| 22 | uart_random_test | constrained-random config, traffic and RX errors |

Results: [`outputs/summary.txt`](outputs/summary.txt), coverage: [`outputs/coverage/dashboard.txt`](outputs/coverage/dashboard.txt).

## Coverage

| Group | Assert | Line | Branch | Cond | FSM | Toggle |
|---|---|---|---|---|---|---|
| 100% | 100% | 98.3% | 96.8% | 94.2% | 75% | 72.4% |

- FSM: the only missed transition is APB SETUP → IDLE, which needs a master that violates APB (blocked by assertion `A_SETUP`).
- Toggle: upper bits of the 32-bit PADDR/PWDATA never toggle (8-bit registers below 0x40).

## Bug injection

To check that the testbench catches real defects, single-line bugs were planted in a copy of the RTL.
The RTL in `RTL/` is the correct design; each bug is kept as a patch (`git apply bug_injection/<bug>/bug.patch` to reproduce).
Each folder has the patch, the failing and passing logs, both FSDBs and both screenshots at the same time.

| Bug | Caught by | First error |
|---|---|---|
| [01 TX parity inverted](bug_injection/01_tx_parity) | uart_tx_test | `wrong parity bit on TXD for 03` |
| [02 IRQ priority: RX data above line status](bug_injection/02_irq_priority) | uart_irq_priority_test | `IIR (line status pending) mismatch: read c4 expected c6` |
| [03 RX overrun never flagged](bug_injection/03_rx_overrun) | uart_overrun_test | `LSR mismatch: read 61 expected 03 (mask 9f)` |

**01 – TX parity** (clean / buggy): parity bit 0 vs 1 for the same byte, TXD rises one bit early.

![clean](bug_injection/01_tx_parity/clean.png)
![buggy](bug_injection/01_tx_parity/buggy.png)

**02 – IRQ priority** (clean / buggy): with a parity error and RX data pending, IIR must read C6; the bug gives C4.

![clean](bug_injection/02_irq_priority/clean.png)
![buggy](bug_injection/02_irq_priority/buggy.png)

**03 – RX overrun** (clean / buggy): characters arrive while the FIFO holds 16; `rx_overrun` and `lsr_oe` stay low and LSR reads 61 instead of 63.

![clean](bug_injection/03_rx_overrun/clean.png)
![buggy](bug_injection/03_rx_overrun/buggy.png)

## Tools

Synopsys VCS and Verdi R-2020.12-SP2, UVM 1.2.
