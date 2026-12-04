#!/usr/bin/env bash
# Sums the bytes of code per language across every repo owned by the account,
# then rewrites the stats block in README.md between the markers.
# Needs GH_TOKEN with read access to the account's repos (a PAT stored as a secret).
set -euo pipefail

OWNER="${OWNER:-WisperGatis}"
TOP_N="${TOP_N:-8}"
README="${README:-README.md}"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# Gather {language: bytes} from each non-fork, non-archived repo.
gh repo list "$OWNER" --limit 500 --no-archived --source --json nameWithOwner --jq '.[].nameWithOwner' |
while read -r repo; do
  gh api "repos/${repo}/languages" --jq 'to_entries[] | "\(.key)\t\(.value)"' || true
done | awk -F'\t' '{ bytes[$1] += $2; total += $2 }
  END {
    for (lang in bytes) printf "%s\t%d\t%.2f\n", lang, bytes[lang], (total ? bytes[lang] * 100 / total : 0)
  }' | sort -t$'\t' -k2,2nr | head -n "$TOP_N" > "$tmp"

if [[ ! -s "$tmp" ]]; then
  echo "No language data found; leaving README unchanged." >&2
  exit 0
fi

# Build a markdown table with a simple bar per language.
block="$(
  echo "| Language | Share | |"
  echo "| :-- | --: | :-- |"
  while IFS=$'\t' read -r lang _bytes pct; do
    filled=$(printf '%.0f' "$(echo "$pct / 5" | bc -l)")
    bar="$(printf '█%.0s' $(seq 1 "$filled"))"
    printf '| %s | %s%% | `%s` |\n' "$lang" "$pct" "$bar"
  done < "$tmp"
  echo ""
  echo "_Updated $(date -u +'%Y-%m-%d') from public and private repos._"
)"

# Replace everything between the markers with the new block.
awk -v block="$block" '
  /<!-- LANG-STATS:START -->/ { print; print block; skip=1; next }
  /<!-- LANG-STATS:END -->/   { skip=0 }
  !skip { print }
' "$README" > "$README.new" && mv "$README.new" "$README"

echo "Updated $README with top $TOP_N languages."
