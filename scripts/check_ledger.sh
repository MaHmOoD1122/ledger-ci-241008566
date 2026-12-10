#!/usr/bin/env bash

failures=0

pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1" >&2; failures=$((failures + 1)); }

check_structure() {
  echo "== Phase 1: Structure =="
  local d
  for d in batches scripts tests/sample_batches; do
    [[ -d "$d" ]] && pass "dir $d exists" || fail "missing dir $d"
  done
  [[ -f tests/expected_output.txt ]] && pass "expected_output.txt exists" \
    || fail "missing tests/expected_output.txt"
}

check_scripts() {
  echo "== Phase 2: Script Hygiene =="
  local script first_line
  for script in scripts/*.sh; do
    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "$script shebang"
    else
      fail "$script bad shebang"
    fi
    [[ -x "$script" ]] && pass "$script executable" || fail "$script not executable"
    bash -n "$script" && pass "$script syntax OK" || fail "$script syntax error"
  done
}

check_secrets() {
  echo "== Phase 3: Secret Scan =="
  if grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/; then
    fail "secret found"
  else
    pass "no secrets found"
  fi
}

check_batches() {
  echo "== Phase 4: CSV Schema =="
  local file tx_id category status amount extra line_no
  for file in batches/*.csv; do
    if [[ ! -s "$file" ]]; then
      fail "$file is empty"
      continue
    fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_no=$((line_no + 1))
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        fail "$file:$line_no wrong column count"
      fi
      [[ "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]] || fail "$file:$line_no invalid status '$status'"
      [[ "$amount" =~ ^[0-9]+$ ]] || fail "$file:$line_no invalid amount '$amount'"
    done < "$file"
    pass "$file checked"
  done
}

check_functional_test() {
  echo "== Phase 5: Functional Test =="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "output matches expected"
  else
    fail "output differs from expected"
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
