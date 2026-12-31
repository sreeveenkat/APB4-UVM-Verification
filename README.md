# APB4 Slave: RTL Design and UVM Verification

A 16 x 32-bit register slave with an AMBA APB4 interface (PSTRB, PREADY wait
states, PSLVERR), verified with a UVM 1.2 environment on the Vivado simulator.
PPROT is not implemented.

## Design (`rtl/apb_slave.sv`)

| Address     | Register | Access | Reset value | Description                      |
|-------------|----------|--------|-------------|----------------------------------|
| 0x00        | ID       | RO     | 0xA9B40001  | Constant ID                      |
| 0x04        | CTRL     | RW     | 0           | [1:0] = number of wait states    |
| 0x08 - 0x3C | GPR      | RW     | 0           | General purpose registers        |

PSLVERR is returned for an unaligned address, an address above 0x3C, or a write
to ID. A failed write does not change any register.

## Testbench

```
 test -> env -+- agent -+- sequencer -> driver --> apb_if --> apb_slave
              |         +- monitor <-------------- apb_if       ^
              |              | analysis port                    | bind
              +- scoreboard <+                             apb_assertions
              +- coverage   <+
```

| File | Purpose |
|------|---------|
| `tb/env/apb_seq_item.sv`   | Transaction and constraints |
| `tb/env/apb_driver.sv`     | Drives SETUP/ACCESS, handles reset in mid transfer |
| `tb/env/apb_monitor.sv`    | Rebuilds transfers from the bus, counts wait states |
| `tb/env/apb_scoreboard.sv` | Reference model; checks RDATA, PSLVERR and wait states |
| `tb/env/apb_coverage.sv`   | Functional coverage |
| `tb/apb_assertions.sv`     | 14 SVA checks, bound to the DUT |
| `tb/seq/apb_sequences.sv`  | Directed and random sequences |
| `tb/test/apb_tests.sv`     | Tests |

## Test plan

| Test | What it verifies |
|------|------------------|
| `apb_reg_test`    | Reset values, write/read of every register, corner data, no aliasing |
| `apb_strobe_test` | All 16 PSTRB combinations |
| `apb_error_test`  | ID write, unaligned, unmapped; registers not corrupted |
| `apb_wait_test`   | 0 to 3 wait states, back-to-back and with gaps |
| `apb_reset_test`  | Reset during the ACCESS phase, registers cleared after it |
| `apb_random_test` | 1000 constrained-random transfers per seed |

## Results (Vivado 2024.1)

| Item | Result |
|------|--------|
| Regression | 10 / 10 runs pass (5 directed tests, random test with 5 seeds) |
| Functional coverage | 100 % |
| DUT code coverage | statement 100 %, branch 100 %, condition 100 % |
| Bug injection | 9 / 9 injected RTL bugs detected |

Coverage is merged over all 10 runs. Toggle coverage is not listed because the
Vivado report leaves it out when databases are merged. Vivado also does not
simulate `cover property`, so the cover properties in `apb_assertions.sv` are
only used by other simulators.

## Running

```
cd sim
./run.sh                       # full regression and coverage report
./run.sh apb_error_test 1      # one test, seed 1
./bug_injection.sh             # inject RTL bugs, check they are caught (1-2 min)
```

Set `VIVADO=/path/to/Vivado/2024.1` if `xvlog` is not on the PATH. Reports are
written to `sim/work/report`, logs to `sim/work/logs`.
