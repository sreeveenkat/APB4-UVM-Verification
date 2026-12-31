#!/usr/bin/env bash
# Usage:  ./run.sh                      full regression + coverage report
#         ./run.sh apb_error_test [seed] one test
#         ./run.sh clean
# Needs Vivado (xsim). Set VIVADO=/path/to/Vivado/2024.1 if it is not on PATH.
set -euo pipefail
SIM_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(dirname "$SIM_DIR")
WORK=${WORK:-$SIM_DIR/work}
RTL=${RTL:-$ROOT/rtl/apb_slave.sv}

[[ ${1:-} == clean ]] && { rm -rf "$WORK"; exit 0; }

if ! command -v xvlog >/dev/null; then
  VIVADO=${VIVADO:-$HOME/Desktop/vivado_install/Vivado/2024.1}
  export PATH="$VIVADO/bin:$PATH"
fi

rm -rf "$WORK"; mkdir -p "$WORK/logs"; cd "$WORK"

echo "== compile"
xvlog -sv -L uvm \
  -i "$ROOT/tb/env" -i "$ROOT/tb/seq" -i "$ROOT/tb/test" \
  "$RTL" "$ROOT/tb/apb_if.sv" "$ROOT/tb/apb_pkg.sv" \
  "$ROOT/tb/apb_assertions.sv" "$ROOT/tb/tb_top.sv" > logs/compile.log 2>&1 \
  || { grep -E 'ERROR' logs/compile.log; exit 1; }

echo "== elaborate"
cc_opts=(-cc_type sbct -cov_db_dir cov -cov_db_name apb)
[[ -n ${NO_REPORT:-} ]] && cc_opts=()      # code coverage only when it is reported
xelab -L uvm tb_top -s apb_sim -timescale 1ns/1ps "${cc_opts[@]}" > logs/elab.log 2>&1 \
  || { grep -E 'ERROR' logs/elab.log; exit 1; }

TEST_JOBS=${TEST_JOBS:-4}   # simulations at the same time
run_test() {   # name seed
  local id=$1_$2 log=$WORK/logs/$1_$2.log
  # xsim stores the test name and seed inside the snapshot folder, so every run
  # needs its own copy; sharing one makes parallel runs execute the wrong test
  mkdir -p "runs/$id"
  cp -r xsim.dir "runs/$id/"
  if [[ -d cov ]]; then cp -r cov "runs/$id/"; fi
  ( cd "runs/$id" && xsim apb_sim -R -sv_seed "$2" -testplusarg "UVM_TESTNAME=$1" \
      -cov_db_dir cov -cov_db_name apb ) > "$log" 2>&1 || true
  # the log must show that this exact test and seed ran and passed
  if grep -q "TEST PASSED : $1 " "$log" && grep -qE "sv_seed $2( |\$)" "$log"; then
    echo "PASS  $1 (seed $2)"
  else
    echo "FAIL  $1 (seed $2)  -> $log"
  fi
}

if [[ $# -ge 1 ]]; then
  run_test "$1" "${2:-1}" | tee logs/summary.txt
  grep -E 'UVM_ERROR|SCB|COV' "logs/$1_${2:-1}.log" || true
else
  runs=("apb_reg_test 1" "apb_strobe_test 1" "apb_error_test 1" "apb_wait_test 1" "apb_reset_test 1")
  for s in 1 2 3 4 5; do runs+=("apb_random_test $s"); done
  for r in "${runs[@]}"; do
    while (( $(jobs -rp | wc -l) >= TEST_JOBS )); do wait -n; done
    run_test $r > "logs/${r/ /_}.result" &
  done
  wait
  for r in "${runs[@]}"; do cat "logs/${r/ /_}.result"; done | tee logs/summary.txt

  if [[ -z ${NO_REPORT:-} ]]; then
    echo "== coverage report"
    dbs=()
    for r in "${runs[@]}"; do dbs+=(-cov_db_dir "runs/${r/ /_}/cov" -cov_db_name apb); done
    xcrg "${dbs[@]}" -merge_dir merged -report_dir report -report_format all > logs/xcrg.log 2>&1
    echo "reports in $WORK/report"
  fi
fi
! grep -q "^FAIL" logs/summary.txt
