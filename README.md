# APB based UART

UVM verification of an APB UART that is register compatible with the 16550 (FIFO mode, no modem lines).
I used one DUT with two active agents: an APB agent that acts like the CPU, and a UART agent that sits on the serial side.

All 22 tests pass. Functional coverage and assertion coverage are 100%.

## The design

The RTL was given to me. What it does:

| | |
|---|---|
| Bus | APB slave, one wait state, 8-bit registers in 32-bit slots |
| Registers | RBR/THR, IER, IIR/FCR, LCR, MCR, LSR, MSR, DIV1, DIV2 |
| FIFOs | 16 deep for TX and RX |
| Frame | 5 to 8 data bits, no/odd/even/stick parity, 1, 1.5 or 2 stop bits |
| Baud | PCLK / (16 x divisor) |
| Errors | parity, framing, break, overrun |
| Interrupts | line status > RX data (trigger 1/4/8/14) > time-out > THR empty |
| Loopback | MCR[4], TX goes back into RX and TXD stays high |

## My testbench

```
            virtual sequencer
           /                 \
     APB agent            UART agent
  (seqr, driver,      (seqr, driver on RXD,
    monitor)        monitor on TXD, monitor on RXD)
        |                    |
        +---- UART DUT ------+
        |                    |
        +---> scoreboard <---+
```

- **APB agent** - writes the registers, writes bytes to THR and reads RBR, LSR and IIR.
- **UART agent** - the driver sends frames into RXD using the same format and divisor the DUT is set to. I can make it send a wrong parity bit, a 0 stop bit, a break, a short glitch, or run the bit time up to 3% off. Two monitors decode TXD and RXD.
- **Scoreboard** - my reference model. It keeps shadow registers, a queue of bytes expected on TXD and a 16 deep model of the RX FIFO, and predicts the LSR and IIR. It also handles FIFO flush and loopback.
- **Assertions** - APB protocol in `apb_if`, serial lines in `uart_if`, and a few checks on DUT internals in `top`.
- **Coverage** - frame formats (length x stop bits x parity), half/full duplex x divisor, RX errors, IIR codes x trigger level, RX FIFO level.

The scoreboard watches the LCR, divisor and MCR writes and updates a shared config, so the driver and monitors always use what the DUT is set to.

```
RTL/                      the design
VERIFY/bench/top.sv       DUT, interfaces, white box assertions
VERIFY/uvc/agent_top/     apb_agent/, uart_agent/
VERIFY/uvm_tb/            env/, sb/, seq/, test/
VERIFY/bin/Makefile       compile, run, regress, waves, coverage
outputs/                  logs, summary, waves, screenshots, coverage
bug_injection/            bugs I planted to check the testbench
```

## How to run

I ran it on VCS and Verdi R-2020.12-SP2 with UVM 1.2.

```bash
cd VERIFY/bin
make regress                                 # compile once and run all 22 tests
make run UVM_TEST=uart_rx_test SEED=5        # one test
make run UVM_TEST=uart_rx_test DUMP=1        # with FSDB in outputs/waves
make verdi UVM_TEST=uart_rx_test             # open the waves
make report                                  # coverage report
```

If your tool paths are different, set `VCS_HOME`, `VERDI_HOME` and `SNPSLMD_LICENSE_FILE`.

## Tests

| # | Test | What it checks |
|---|---|---|
| 1 | uart_reset_test | reset values, idle line, nothing sent while divisor is 0 |
| 2 | uart_reg_rw_test | walking 1/0 and random read back |
| 3 | uart_reg_access_test | read only and unmapped addresses |
| 4 | uart_tx_test | THR to TXD, more bytes than the FIFO holds |
| 5 | uart_rx_test | RXD to RBR, back to back and with gaps |
| 6 | uart_full_duplex_test | TX and RX at the same time |
| 7 | uart_all_formats_test | all 64 LCR formats, both ways |
| 8 | uart_baud_rate_test | baud_o period = divisor, from 1 to 261 |
| 9 | uart_baud_tolerance_test | RX still works with the sender 3% off |
| 10 | uart_parity_error_test | wrong parity bit sets LSR.PE |
| 11 | uart_framing_error_test | 0 stop bit sets LSR.FE |
| 12 | uart_break_test | RX break sets LSR.BI, TX break with LCR[6] |
| 13 | uart_overrun_test | 17th byte with a full FIFO sets LSR.OE |
| 14 | uart_fifo_test | TX FIFO depth, THRE/TEMT, FCR flush |
| 15 | uart_rx_trigger_irq_test | RX data interrupt at 1/4/8/14 |
| 16 | uart_rx_timeout_irq_test | character time-out interrupt |
| 17 | uart_thre_irq_test | THR empty interrupt set, clear and mask |
| 18 | uart_line_status_irq_test | line status interrupt for PE/FE/BI/OE |
| 19 | uart_irq_priority_test | IIR priority |
| 20 | uart_loopback_test | loopback, TXD stays high, RXD ignored |
| 21 | uart_rx_glitch_test | short pulses on RXD are not taken as start bits |
| 22 | uart_random_test | random config, traffic and RX errors |

Results are in [`outputs/summary.txt`](outputs/summary.txt) and the logs in `outputs/logs`.

## Coverage

| Group | Assert | Line | Branch | Cond | FSM | Toggle |
|---|---|---|---|---|---|---|
| 100% | 100% | 98.3% | 96.8% | 94.2% | 75% | 72.4% |

- FSM is 75% because APB SETUP to IDLE is never hit. That needs a master that breaks the APB protocol, and my `A_SETUP` assertion does not allow it.
- Toggle is low because PADDR and PWDATA are 32 bit but the registers are 8 bit and below 0x40, so the upper bits never move.

## Bug injection

To make sure the testbench really catches bugs, I changed one line of the RTL at a time in a copy and ran the test for that feature.
The RTL in `RTL/` is the correct one. Each bug is saved as a patch, so you can try it with `git apply bug_injection/<bug>/bug.patch`.
Every folder has the patch, the failing and passing log, both FSDBs and a screenshot of each at the same time.

| Bug | Caught by | First error |
|---|---|---|
| [01 TX parity inverted](bug_injection/01_tx_parity) | uart_tx_test | `wrong parity bit on TXD for 03` |
| [02 RX data interrupt above line status](bug_injection/02_irq_priority) | uart_irq_priority_test | `IIR (line status pending) mismatch: read c4 expected c6` |
| [03 overrun never set](bug_injection/03_rx_overrun) | uart_overrun_test | `LSR mismatch: read 61 expected 03 (mask 9f)` |

**01 TX parity** (clean, then buggy) - same byte, parity bit is 0 in the clean run and 1 with the bug, so TXD goes high one bit early.

![clean](bug_injection/01_tx_parity/clean.png)
![buggy](bug_injection/01_tx_parity/buggy.png)

**02 IRQ priority** (clean, then buggy) - with a parity error and RX data both pending, IIR should read C6. With the bug it reads C4.

![clean](bug_injection/02_irq_priority/clean.png)
![buggy](bug_injection/02_irq_priority/buggy.png)

**03 RX overrun** (clean, then buggy) - two bytes come in while the FIFO already has 16. With the bug `rx_overrun` and `lsr_oe` never go high and LSR reads 61 instead of 63.

![clean](bug_injection/03_rx_overrun/clean.png)
![buggy](bug_injection/03_rx_overrun/buggy.png)
