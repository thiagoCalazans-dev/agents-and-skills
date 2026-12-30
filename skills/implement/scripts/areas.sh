#!/usr/bin/env bash
# Lists what to read before changing each area the work touches, from the
# `areas` block of docs/agents/areas.md (regex -> skill:<name> or a file path).
#
# Usage: areas.sh [--base <ref>] [--body-file <file|->] [--paths <path>...]
#   no --paths: the branch's diff against origin/<main branch> (main-branch
#   block of docs/agents/commands.md), plus uncommitted and untracked files.
#   --base: diff against this ref instead (CI: origin/<the PR's base branch>).
#   --paths: these paths instead (before any code exists).
#   --body-file: also fail when a target isn't declared in that text (a PR
#   body) on an "Areas read:" line: "Areas read: docs/x.md, skill:y". A skill
#   may be named without its "skill:" prefix.
# A renamed file counts by its new path only.
# Prints one line per target: "READ: <target> (<first file>[, +<n> more])".
# Exit: 0 done, 1 a target not declared in the body, 2 usage or lookup error.
set -uo pipefail

fail() {
  echo "ERROR: $1" >&2
  exit 2
}

body_file="" base_ref="" paths=() explicit=0
while (($# > 0)); do
  case "$1" in
    --body-file)
      (($# >= 2)) || fail "--body-file needs a file or -"
      body_file=$2
      shift 2
      ;;
    --base)
      (($# >= 2)) || fail "--base needs a ref"
      base_ref=$2
      shift 2
      ;;
    --paths)
      explicit=1
      shift
      while (($# > 0)) && [[ "$1" != --* ]]; do paths+=("$1"); shift; done
      ((${#paths[@]} > 0)) || fail "--paths needs at least one path"
      ;;
    *) fail "usage: areas.sh [--base <ref>] [--body-file <file|->] [--paths <path>...]" ;;
  esac
done

root=$(git rev-parse --show-toplevel) || fail "not inside a git repository"
config="$root/docs/agents/areas.md"
[[ -f "$config" ]] || { echo "no docs/agents/areas.md: nothing to read"; exit 0; }

block() {
  awk -v name="$1" '
    $0 ~ "^```" name "[[:space:]]*$" { inside = 1; next }
    inside && /^```/ { exit }
    inside && NF { print }
  ' "$2"
}

regexes=() targets=()
while IFS= read -r rule; do
  [[ "$rule" == *" -> "* ]] || fail "rule without ' -> ' in $config: $rule"
  regex=${rule%% -> *} target=${rule#* -> }
  regex=$(sed -E 's/[[:space:]]+$//' <<<"$regex")
  target=$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$target")
  [[ -n "$regex" && -n "$target" ]] || fail "empty side in $config: $rule"
  status=0
  grep -qE -- "$regex" <<<"" 2>/dev/null || status=$?
  ((status != 2)) || fail "invalid regular expression in $config: $regex"
  regexes+=("$regex") targets+=("$target")
done < <(block areas "$config")

if ((explicit == 0)); then
  if [[ -z "$base_ref" ]]; then
    main=$(block main-branch "$root/docs/agents/commands.md" 2>/dev/null | head -1)
    [[ -n "$main" ]] || fail "no main-branch block in docs/agents/commands.md"
    base_ref="origin/$main"
  fi
  base=$(git -C "$root" merge-base "$base_ref" HEAD) || fail "no merge base with $base_ref"
  mapfile -t paths < <(
    {
      git -C "$root" diff --name-only "$base"
      git -C "$root" ls-files --others --exclude-standard
    } | sort -u
  )
fi

declare -A first=() count=() seen=()
order=()
for path in "${paths[@]}"; do
  [[ -n "$path" ]] || continue
  for i in "${!regexes[@]}"; do
    grep -qE -- "${regexes[$i]}" <<<"$path" || continue
    t=${targets[$i]}
    [[ -z "${seen[$t|$path]:-}" ]] || continue
    seen[$t|$path]=1
    if [[ -z "${first[$t]:-}" ]]; then
      first[$t]=$path count[$t]=0 order+=("$t")
    else
      count[$t]=$((count[$t] + 1))
    fi
  done
done

if ((${#order[@]} == 0)); then
  echo "no area matched: nothing to read"
  exit 0
fi
for t in "${order[@]}"; do
  more=""
  ((count[$t] > 0)) && more=", +${count[$t]} more"
  echo "READ: $t (${first[$t]}$more)"
done

[[ -n "$body_file" ]] || exit 0
if [[ "$body_file" == - ]]; then
  body=$(cat)
else
  [[ -r "$body_file" ]] || fail "no such file: $body_file"
  body=$(cat -- "$body_file")
fi
# The declaration: the text after each "Areas read:" label, bold or not.
declared=$(awk '
  /^[[:space:]]*(```|~~~)/ {
    line=$0; sub(/^[[:space:]]*/, "", line)
    token=substr(line,1,3)
    if (!fence) fence=token
    else if (token==fence) fence=""
    next
  }
  !fence {print}
' <<<"$body" | sed -nE 's/^[[:space:]]*([-*][[:space:]]+)?(\*\*)?[Aa]reas [Rr]ead:(\*\*)?//p' | tr ',' '\n' | sed -E 's/^[[:space:]`]+//;s/[[:space:]`]+$//')
missing=()
for t in "${order[@]}"; do
  name=${t#skill:}
  grep -qxF -e "$t" -e "$name" <<<"$declared" || missing+=("$t")
done
if ((${#missing[@]} > 0)); then
  echo "NOT DECLARED (add to the body: \"Areas read: <target>, ...\"):"
  printf -- '- %s\n' "${missing[@]}"
  exit 1
fi
echo "AREAS DECLARED"
