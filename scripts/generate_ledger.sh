#!/usr/bin/env bash
set -euo pipefail

CARD_NUMBER=4111-2222-3333-4444

target_dir="${1:-batches}"
maintainer_id="241008858"
high_value_limit="900"

if [[ ! -d "$target_dir" ]] || ! compgen -G "$target_dir/*.csv" >/dev/null; then
  echo "ERROR: '$target_dir' must exist and contain at least one .csv file." >&2
  exit 1
fi

declare -A cat_tx=() cat_approved=() cat_issues=()
total_tx=0 approved_volume=0 total_issues=0 high_value_tx=0

for filepath in "$target_dir"/*.csv; do
  [[ -f "$filepath" ]] || continue
  while IFS=, read -r tx_id category status amount extra || [[ -n "${tx_id:-}" ]]; do
    [[ -n "${tx_id:-}" ]] || continue
    ((total_tx += 1))
    ((cat_tx["$category"] += 1))
    if [[ "$status" == APPROVED ]]; then
      ((approved_volume += amount))
      ((cat_approved["$category"] += amount))
    fi
    if [[ "$status" == FLAGGED || "$status" == DECLINED ]]; then
      ((total_issues += 1))
      ((cat_issues["$category"] += 1))
    fi
    if (( amount > high_value_limit )); then
      ((high_value_tx += 1))
    fi
  done < "$filepath"
done

printf '# Payment Ledger Audit Report\n'
printf -- '-Maintainer ID: %s\n' "$maintainer_id"
printf -- '-Total Transactions: %s\n' "$total_tx"
printf -- '-Approved Volume: $%s\n' "$approved_volume"
printf -- '-Flagged or Declined: %s\n' "$total_issues"
printf -- '-High-Value Transactions (>%s): %s\n' "$high_value_limit" "$high_value_tx"
printf '\n## Category Breakdown\n'
while IFS= read -r category; do
  [[ -n "$category" ]] || continue
  mark='[CLEAR]'
  (( ${cat_issues["$category"]:-0} > 0 )) && mark='[REVIEW]'
  printf -- '-%s: %s transactions ($%s approved, %s issues) %s\n' \
    "$category" "${cat_tx["$category"]}" "${cat_approved["$category"]:-0}" \
    "${cat_issues["$category"]:-0}" "$mark"
done < <(printf '%s\n' "${!cat_tx[@]}" | LC_ALL=C sort)
