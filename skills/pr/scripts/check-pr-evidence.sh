#!/usr/bin/env bash
# Checks that a PR body carries the evidence the `pr` skill's template asks for:
# an "Evidence" section with a filled-in Before and After, and an
# "Acceptance criteria" section whose boxes are all ticked, each with its proof
# after a dash: a test or command in `backticks`, a link or an image (an
# unticked box passes only when its line says "not verifiable: <reason>").
#
# Usage: check-pr-evidence.sh <PR>             (reads the body with gh)
#        check-pr-evidence.sh --body-file <file|->
# Exit: 0 the body has the evidence, 1 something is missing (listed), 2 usage
# or lookup error.
set -uo pipefail

fail() {
  echo "ERROR: $1" >&2
  exit 2
}

case "${1:-}" in
  --body-file)
    (($# == 2)) || fail "usage: check-pr-evidence.sh <PR> | --body-file <file|->"
    if [[ "$2" == - ]]; then
      body=$(cat)
    else
      [[ -f "$2" ]] || fail "no such file: $2"
      body=$(cat -- "$2")
    fi
    ;;
  *)
    [[ "${1:-}" =~ ^[0-9]+$ ]] && (($# == 1)) ||
      fail "usage: check-pr-evidence.sh <PR> | --body-file <file|->"
    body=$(gh pr view "$1" --json body --jq .body) || fail "could not read PR #$1"
    ;;
esac

# Lines of a level-2 section, by heading (case-insensitive), outside code fences.
section() {
  awk -v want="$1" '
    /^[[:space:]]*(```|~~~)/ { fence = !fence; if (inside) print; next }
    !fence && /^## / {
      title = tolower(substr($0, 4)); sub(/[[:space:]]+$/, "", title)
      inside = (title == tolower(want)); next
    }
    inside { print }
  ' <<<"$body"
}

# What follows a "Before:"/"After:" label, bold or not: the rest of its line and
# the lines below it, up to the next label.
label_value() {
  awk -v want="$(tr '[:upper:]' '[:lower:]' <<<"$1")" '
    {
      line = tolower($0)
      if (match(line, /^[[:space:]]*([-*][[:space:]]+)?(\*\*)?[a-z]+:(\*\*)?/)) {
        label = substr(line, 1, RLENGTH); gsub(/[^a-z]/, "", label)
        if (label == "before" || label == "after") {
          inside = (label == want)
          if (inside) print substr($0, RLENGTH + 1)
          next
        }
      }
      if (inside) print
    }
  ' <<<"$2"
}

# Nothing but the template's <placeholders> (an HTML tag like <img src=...> is
# content, not a placeholder), separators and "not verifiable".
is_blank() {
  local v
  v=$(sed -E 's/<[^<>=]*>//g; s/[Nn][Oo][Tt] [Vv][Ee][Rr][Ii][Ff][Ii][Aa][Bb][Ll][Ee]//g; s/[][[:space:]:.,;—–*_-]//g' <<<"$1" | tr -d '\n')
  [[ -z "$v" ]]
}

# The proof after a ticked criterion: what follows its last " — " (or " – ",
# " -- ") outside code spans, holding a `code span` (a test, a command, a file), a link, or an
# image. Words alone ("works", "done") are not proof.
has_proof() {
  local proof
  # A dash inside `backticks` (npm test -- --grep x) is part of the proof: look
  # for it in a copy whose code spans are masked, same length, then cut there.
  proof=$(awk '{
    masked = ""; code = 0; rest = $0
    while (rest != "") {
      c = substr(rest, 1, 1)
      if (match(rest, /^`/)) code = !code
      else if (code) c = "x"
      masked = masked c; rest = substr(rest, 2)
    }
    n = 0
    while (match(substr(masked, n + 1), / (—|–|--) /)) n += RSTART + RLENGTH - 1
    if (n) print substr($0, n + 1)
  }' <<<"$1")
  is_blank "$proof" && return 1
  grep -qE '`[^`]*[^`[:space:]][^`]*`|https?://[^[:space:]]|!\[[^]]*\]\([^[:space:])]+\)|<img[[:space:]][^>]*src="[^"[:space:]]+"' <<<"$proof"
}

problems=()

evidence=$(section Evidence)
if [[ -z "$(tr -d '[:space:]' <<<"$evidence")" ]]; then
  problems+=("no 'Evidence' section")
else
  for label in Before After; do
    if ! grep -qiE "^[[:space:]]*([-*][[:space:]]+)?(\*\*)?$label:" <<<"$evidence"; then
      problems+=("Evidence: no '$label:'")
    elif is_blank "$(label_value "$label" "$evidence")"; then
      problems+=("Evidence: '$label:' is empty or still the template's placeholder")
    fi
  done
fi

criteria=$(section "Acceptance criteria")
boxes=$(grep -E '^[[:space:]]*[-*][[:space:]]+\[[ xX]\]' <<<"$criteria")
if [[ -z "$(tr -d '[:space:]' <<<"$criteria")" ]]; then
  problems+=("no 'Acceptance criteria' section")
elif [[ -z "$boxes" ]]; then
  problems+=("Acceptance criteria: no checkbox")
else
  while IFS= read -r line; do
    if [[ "$line" =~ ^[[:space:]]*[-*][[:space:]]+\[\ \] ]] && ! grep -qi 'not verifiable:' <<<"$line"; then
      problems+=("Acceptance criteria: unticked without 'not verifiable: <reason>': $(sed -E 's/^[[:space:]]+//' <<<"$line")")
    elif [[ "$line" =~ ^[[:space:]]*[-*][[:space:]]+\[\ \] ]] &&
      is_blank "$(sed -E 's/.*[Nn][Oo][Tt] [Vv][Ee][Rr][Ii][Ff][Ii][Aa][Bb][Ll][Ee]:(.*)$/\1/' <<<"$line")"; then
      problems+=("Acceptance criteria: unticked with an empty reason: $(sed -E 's/^[[:space:]]+//' <<<"$line")")
    elif is_blank "$(sed -E 's/^[[:space:]]*[-*][[:space:]]+\[[ xX]\][[:space:]]*//' <<<"$line")"; then
      problems+=("Acceptance criteria: a box still holds the template's placeholder")
    elif [[ "$line" =~ ^[[:space:]]*[-*][[:space:]]+\[[xX]\] ]] && ! has_proof "$line"; then
      problems+=("Acceptance criteria: ticked without proof (a \`test\` or \`command\`, a link or an image after ' — ', ' – ' or ' -- '): $(sed -E 's/^[[:space:]]+//' <<<"$line")")
    fi
  done <<<"$boxes"
fi

if ((${#problems[@]} > 0)); then
  echo "MISSING EVIDENCE:"
  printf -- '- %s\n' "${problems[@]}"
  exit 1
fi
echo "EVIDENCE OK"
