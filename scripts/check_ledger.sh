#!/usr/bin/env bash
set -uo pipefail

failures=0
fail() { printf 'FAIL: %s\n' "$1" >&2; ((failures += 1)); }
pass() { printf 'PASS: %s\n' "$1"; }

check_structure() {
  local path
  for path in batches scripts tests/sample_batches; do
    if [[ -d "$path" ]]; then pass "directory $path exists"; else fail "missing directory $path"; fi
  done
  for path in scripts/generate_ledger.sh scripts/check_ledger.sh .github/workflows/ci.yml; do
    if [[ -f "$path" ]]; then pass "file $path exists"; else fail "missing file $path"; fi
  done
  if [[ -f tests/expected_output.txt ]]; then pass 'expected report exists'; else fail 'missing tests/expected_output.txt'; fi
}

check_scripts() {
  local script first_line
  shopt -s nullglob
  local scripts=(scripts/*.sh)
  shopt -u nullglob
  for script in "${scripts[@]}"; do
    IFS= read -r first_line < "$script" || true
    if [[ "$first_line" == '#!/usr/bin/env bash' || "$first_line" == '#!/bin/bash' ]]; then pass "$script has a Bash shebang"; else fail "$script has an invalid shebang"; fi
    if [[ -x "$script" ]]; then pass "$script is executable"; else fail "$script is not executable"; fi
    if bash -n "$script"; then pass "$script syntax is valid"; else fail "$script has Bash syntax errors"; fi
  done
  ((${#scripts[@]} > 0)) || fail 'no scripts/*.sh files found'
}

check_secrets() {
  if grep -rEn --exclude='check_ledger.sh' 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches scripts; then
    fail 'possible secret marker found'
  else
    pass 'no secret markers found'
  fi
}

check_batches() {
  local file line line_no fields tx_id category status amount extra
  shopt -s nullglob
  local files=(batches/*.csv)
  shopt -u nullglob
  ((${#files[@]} > 0)) || { fail 'no batches/*.csv files found'; return; }
  for file in "${files[@]}"; do
    if [[ ! -s "$file" ]]; then fail "$file is empty"; continue; fi
    line_no=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      ((line_no += 1))
      IFS=, read -r tx_id category status amount extra <<< "$line"
      fields=$(awk -F, '{print NF}' <<< "$line")
      if [[ "$fields" != 4 || -n "${extra:-}" || -z "${tx_id:-}" || -z "${category:-}" ]]; then fail "$file:$line_no must have exactly 4 nonempty columns"; continue; fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then fail "$file:$line_no has invalid status"; fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then fail "$file:$line_no amount must be a nonnegative integer"; fi
    done < "$file"
    pass "$file rows checked"
  done
}

check_functional_test() {
  if [[ ! -f tests/expected_output.txt ]]; then fail 'functional test skipped: expected output missing'; return; fi
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then pass 'sample report matches expected output'; else fail 'sample report differs from expected output'; fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test
if ((failures == 0)); then printf 'RESULT: ALL CHECKS PASSED!\n'; exit 0; fi
printf 'RESULT: %s CHECK(S) FAILED!\n' "$failures" >&2
exit 1
