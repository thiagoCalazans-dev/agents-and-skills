#!/usr/bin/env bash
# Tests for areas.sh, on a throwaway git repo. No network.
# Usage: skills/implement/tests/areas.test.sh
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script="$here/../scripts/areas.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
git init -q --bare "$tmp/origin.git"
git init -q -b main "$repo"
git -C "$repo" config user.email t@example.com
git -C "$repo" config user.name test
git -C "$repo" remote add origin "$tmp/origin.git"
mkdir -p "$repo/docs/agents" "$repo/db/migrations" "$repo/web/ui" "$repo/src"
cat >"$repo/docs/agents/commands.md" <<'CFG'
```main-branch
main
```
CFG
areas() {
  { printf '# Areas\n\n```areas\n'; cat; printf '```\n'; } >"$repo/docs/agents/areas.md"
}
areas <<'RULES'
^db/migrations/ -> docs/migrations.md
^web/ui/ -> skill:design-system
\.sql$ -> docs/migrations.md
RULES
echo base >"$repo/README.md"
git -C "$repo" add -A && git -C "$repo" commit -qm base && git -C "$repo" push -q origin main
git -C "$repo" switch -q -c work

failures=0
check() { # name, expected exit, expected text, then the command
  local name=$1 code=$2 text=$3 out status
  shift 3
  out=$(cd "$repo" && "$@" 2>&1)
  status=$?
  if [[ "$status" == "$code" && "$out" == *"$text"* ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $status, expected $code with '$text'"
    sed 's/^/     /' <<<"$out"
    failures=$((failures + 1))
  fi
}
refute() { # name, text that must not appear, then the command
  local name=$1 text=$2 out
  shift 2
  out=$(cd "$repo" && "$@" 2>&1)
  if [[ "$out" == *"$text"* ]]; then
    echo "FAIL $name: found '$text'"; sed 's/^/     /' <<<"$out"; failures=$((failures + 1))
  else
    echo "ok   $name"
  fi
}

check "an untouched area lists nothing" 0 "no area matched" "$script"

echo x >"$repo/src/app.go"
git -C "$repo" add -A && git -C "$repo" commit -qm app
check "a diff outside every area lists nothing" 0 "no area matched" "$script"

echo y >"$repo/db/migrations/0001_init.sql"
check "an untracked file in an area is listed" 0 "READ: docs/migrations.md (db/migrations/0001_init.sql)" "$script"
refute "a file matching two rules of one target counts once" "+1 more" "$script"
git -C "$repo" add -A && git -C "$repo" commit -qm migration
echo z >"$repo/web/ui/button.tsx"
git -C "$repo" add web/ui/button.tsx
echo w >"$repo/schema.sql"
git -C "$repo" add schema.sql && git -C "$repo" commit -qm more
check "committed files are listed, with the skill" 0 "READ: skill:design-system (web/ui/button.tsx)" "$script"
check "more files of one target are counted" 0 "READ: docs/migrations.md (db/migrations/0001_init.sql, +1 more)" "$script"

check "--paths matches before any code exists" 0 "READ: skill:design-system (web/ui/new.tsx)" "$script" --paths web/ui/new.tsx src/x.go
refute "--paths ignores the diff" "docs/migrations.md" "$script" --paths web/ui/new.tsx

printf 'Read: docs/migrations.md and the design-system skill.\n' >"$tmp/body.md"
check "a body naming every target passes" 0 "READ: docs/migrations.md" "$script" --body-file "$tmp/body.md"
printf 'Read: docs/migrations.md.\n' >"$tmp/body.md"
check "a body missing a target fails" 1 "NOT IN THE BODY:
- skill:design-system" "$script" --body-file "$tmp/body.md"
areas <<'RULES'
^api/ -> skill:api
RULES
check "a target inside another word is not named" 1 "NOT IN THE BODY:
- skill:api" "$script" --paths api/x.go --body-file <(printf 'We tapped the rapid path.\n')
check "a target as a whole word is named" 0 "READ: skill:api" "$script" --paths api/x.go --body-file <(printf 'Read the api skill.\n')
check "--paths without a path is a usage error" 2 "needs at least one path" "$script" --paths
areas <<'RULES'
^db/migrations/ -> docs/migrations.md
^web/ui/ -> skill:design-system
\.sql$ -> docs/migrations.md
RULES
check "the body can come from stdin" 1 "skill:design-system" sh -c "printf 'nothing' | \"$script\" --body-file -"

rm "$repo/docs/agents/areas.md"
check "without areas.md there is nothing to read" 0 "no docs/agents/areas.md" "$script"
areas <<'RULES'
^db/migrations/ docs/migrations.md
RULES
check "a rule without the arrow is an error" 2 "rule without ' -> '" "$script"
areas <<'RULES'
^db/( -> docs/migrations.md
RULES
check "an invalid regex is an error" 2 "invalid regular expression" "$script"
check "an unknown argument is a usage error" 2 "usage" "$script" --nope

((failures == 0)) && echo "all passed" || { echo "$failures failed"; exit 1; }
