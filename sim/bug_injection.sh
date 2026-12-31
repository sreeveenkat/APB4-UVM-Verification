#!/usr/bin/env bash
# Checks the checkers: injects one bug at a time into a COPY of the RTL and
# runs the regression. Every bug must make at least one test fail.
set -uo pipefail
SIM_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(dirname "$SIM_DIR")
BUGDIR=$SIM_DIR/bugs
rm -rf "$BUGDIR"; mkdir -p "$BUGDIR"

# name | sed expression applied to apb_slave.sv
BUGS=(
  "strobe_ignored|s/if (pstrb\[b\]) regs/regs/"
  "byte_lane_shifted|s/pwdata\[8\*b +: 8\]/pwdata[8*(b^1) +: 8]/"
  "id_write_not_flagged|s/assign ro_err    = .*/assign ro_err    = 1'b0;/"
  "unaligned_not_flagged|s/(paddr\[1:0\] != 2'b00) || //"
  "extra_wait_state|s/wait_cnt >= regs\[CTRL_IDX\]\[1:0\]/wait_cnt >= regs[CTRL_IDX][1:0] + (regs[CTRL_IDX][1:0] == 2'd1)/"
  "slverr_outside_access|s/assign pslverr = .*/assign pslverr = psel \&\& (addr_err || ro_err);/"
  "pready_without_penable|s/assign access  = .*/assign access  = psel;/"
  "reset_misses_register|s/for (int i = 1; i < NUM_REGS; i++) regs/for (int i = 1; i < NUM_REGS-1; i++) regs/"
  "write_despite_error|s/pready \&\& pwrite \&\& !pslverr/pready \&\& pwrite/"
)

# Parallel jobs: half the CPU cores, at most one per 1 GB of free memory
# (one regression was measured at 0.86 GB peak)
cores=$(( $(nproc) / 2 ))
mem=$(( $(awk '/MemAvailable/ {print $2}' /proc/meminfo) / 1048576 ))
JOBS=${JOBS:-$(( cores < mem ? cores : mem ))}
(( JOBS >= 1 )) || JOBS=1

# Make all buggy copies first and check that each one differs from the RTL
for entry in "${BUGS[@]}"; do
  name=${entry%%|*}; expr=${entry#*|}
  sed "$expr" "$ROOT/rtl/apb_slave.sv" > "$BUGDIR/$name.sv"
  if cmp -s "$ROOT/rtl/apb_slave.sv" "$BUGDIR/$name.sv"; then
    echo "SETUP ERROR: $name did not change the RTL"; exit 1
  fi
done

# Each bug has its own work folder, so the regressions are independent
echo "running ${#BUGS[@]} regressions, $JOBS at a time"
for entry in "${BUGS[@]}"; do
  name=${entry%%|*}
  while (( $(jobs -rp | wc -l) >= JOBS )); do wait -n; done
  RTL=$BUGDIR/$name.sv WORK=$BUGDIR/work_$name NO_REPORT=1 TEST_JOBS=2 \
    "$SIM_DIR/run.sh" > "$BUGDIR/$name.log" 2>&1 &
done
wait

caught=0
for entry in "${BUGS[@]}"; do
  name=${entry%%|*}
  # a compile error or a crash is not a detected bug: all 10 runs must report
  runs=$(grep -cE '^(PASS|FAIL)' "$BUGDIR/$name.log")
  checks=$(grep -h 'UVM_ERROR .*\[' "$BUGDIR/work_$name/logs/"*.log 2>/dev/null |
           grep -oE '\[(SCB|SVA|RST)\] [A-Za-z_]+' | awk '{print $1":"$2}' |
           sort -u | tr '\n' ' ')
  if [[ $runs -ne 10 ]]; then
    echo "INVALID $name ($runs of 10 runs completed, see $BUGDIR/$name.log)"
  elif grep -q '^FAIL' "$BUGDIR/$name.log" && [[ -n $checks ]]; then
    caught=$((caught+1))
    echo "CAUGHT  $name"
    echo "        tests : $(grep '^FAIL' "$BUGDIR/$name.log" | awk '{print $2}' | sort -u | tr '\n' ' ')"
    echo "        checks: $checks"
  else
    echo "MISSED  $name"
  fi
done
echo "Result: $caught / ${#BUGS[@]} injected bugs detected"
[[ $caught -eq ${#BUGS[@]} ]]
