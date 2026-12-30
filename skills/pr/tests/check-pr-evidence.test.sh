#!/usr/bin/env bash
# Tests for check-pr-evidence.sh, with a fake gh. No network.
# Usage: skills/pr/tests/check-pr-evidence.test.sh
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script="$here/../scripts/check-pr-evidence.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin"
cat >"$tmp/bin/gh" <<'FAKE'
#!/usr/bin/env bash
[[ "$*" == "pr view 42 --json body --jq .body" ]] || { echo "fake gh: unexpected: $*" >&2; exit 1; }
cat "$FAKE_BODY"
FAKE
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

failures=0
check() { # name, expected exit, expected text, then the command
  local name=$1 code=$2 text=$3 out status
  shift 3
  out=$("$@" 2>&1)
  status=$?
  if [[ "$status" == "$code" && "$out" == *"$text"* ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $status, expected $code with '$text'"
    sed 's/^/     /' <<<"$out"
    failures=$((failures + 1))
  fi
}
# body: the PR body, from stdin, into a file; then check it.
body() { cat >"$tmp/body.md"; }
expect() { local name=$1 code=$2 text=$3; check "$name" "$code" "$text" "$script" --body-file "$tmp/body.md"; }

good_evidence='## Evidence

- **Before:** `go test ./auth` fails: TestExpiredToken expected 401, got 200
  **After:** `go test ./auth` passes (12 tests)'
good_criteria='## Acceptance criteria

- [x] An expired token gets 401 — `TestExpiredToken`
- [ ] Login with the real SSO — not verifiable: needs the production identity provider'

body <<<"## Summary

Expired tokens are refused.

$good_evidence

$good_criteria"
expect "a complete body passes" 0 "EVIDENCE OK"
check "stdin works as the body file" 0 "EVIDENCE OK" sh -c "\"$script\" --body-file - <\"$tmp/body.md\""
check "a PR number reads the body with gh" 0 "EVIDENCE OK" env FAKE_BODY="$tmp/body.md" "$script" 42

body <<<"## Summary

x

$good_criteria"
expect "no Evidence section fails" 1 "no 'Evidence' section"

body <<<"## Evidence

- **After:** tests pass

$good_criteria"
expect "Evidence without Before fails" 1 "Evidence: no 'Before:'"

body <<<"## Evidence

- **Before:** <screenshot/output/failing test run>
  **After:** <screenshot/output/passing test run>

$good_criteria"
expect "the template's placeholders fail" 1 "'Before:' is empty or still the template's placeholder"
expect "both placeholders are listed" 1 "'After:' is empty or still the template's placeholder"

body <<<"## Evidence

**Before:**

![before](https://example.com/before.png)

**After:**

<img src=\"https://example.com/after.png\" width=\"400\">

$good_criteria"
expect "screenshots on the lines below the labels pass" 0 "EVIDENCE OK"

body <<<"## Evidence

**Before:**
**After:** passes

$good_criteria"
expect "an empty Before followed by After fails" 1 "'Before:' is empty"

body <<<"$good_evidence"
expect "no Acceptance criteria section fails" 1 "no 'Acceptance criteria' section"

body <<<"$good_evidence

## Acceptance criteria

The token is refused."
expect "criteria without a checkbox fail" 1 "Acceptance criteria: no checkbox"

body <<<"$good_evidence

## Acceptance criteria

- [x] An expired token gets 401 — \`TestExpiredToken\`
- [ ] A revoked token gets 401"
expect "an unticked box without a reason fails" 1 "unticked without 'not verifiable: <reason>': - [ ] A revoked token gets 401"

body <<<"$good_evidence

## Acceptance criteria

- [ ] A works — not verifiable:"
expect "an unticked box with no reason fails" 1 "unticked with an empty reason: - [ ] A works — not verifiable:"

body <<<"$good_evidence

## Acceptance criteria

- [ ] Login works — not verifiable: <reason>"
expect "an unticked box with the placeholder reason fails" 1 "unticked with an empty reason"

body <<<"$good_evidence

## Acceptance criteria

- [x] An expired token gets 401"
expect "a ticked box without proof fails" 1 "ticked without proof"

body <<<"$good_evidence

## Acceptance criteria

- [x] An expired token gets 401 — works, checked by hand"
expect "a ticked box with words but no proof fails" 1 "ticked without proof (a \`test\` or \`command\`, a link or an image after ' — ', ' – ' or ' -- '): - [x] An expired token gets 401 — works"

body <<<"$good_evidence

## Acceptance criteria

- [x] \`/api/login\` refuses an expired token"
expect "code in the criterion itself is not proof" 1 "ticked without proof"

body <<<"$good_evidence

## Acceptance criteria

- [x] The \`/api/login\` page — refuses — ok"
expect "the proof is what follows the last dash" 1 "ticked without proof"

body <<<"$good_evidence

## Acceptance criteria

- [x] An expired token gets 401 — \`TestExpiredToken\`
- [x] The banner shows — ![banner](https://example.com/banner.png)
- [x] The login page refuses — <img src=\"https://example.com/login.png\">
- [x] Logs record it – https://example.com/run/42
- [x] Retries stop -- \`make test-retry\` passes"
expect "a test, an image, an HTML image, a link or a command is proof" 0 "EVIDENCE OK"

body <<<"$good_evidence

## Acceptance criteria

- [x] Tests pass — \`npm test -- --grep login\`
- [x] Go tests pass – \`go test ./... -- -run X\`"
expect "a dash inside the code span is part of the proof" 0 "EVIDENCE OK"

body <<<"$good_evidence

## Acceptance criteria

- [x] Logs record it — http://"
expect "a bare http:// is not proof" 1 "ticked without proof"

body <<<"$good_evidence

## Acceptance criteria

- [x] An expired token gets 401 — \`\`"
expect "an empty code span is not proof" 1 "ticked without proof"

body <<<"## Evidence

**Before:** the old output

~~~text
## not a heading
~~~

**After:** the new output

$good_criteria"
expect "a heading inside a tilde fence does not cut the section" 0 "EVIDENCE OK"

body <<<"$good_evidence

## Acceptance criteria

- [x] <criterion, as in the ticket> — <proof: \`test\` or \`command\`, screenshot link or image>"
expect "a box still holding the template fails" 1 "a box still holds the template's placeholder"

body <<<"## summary

\`\`\`markdown
## Evidence
- **Before:** x
  **After:** y
\`\`\`

$good_criteria"
expect "a heading inside a code fence does not count" 1 "no 'Evidence' section"

body <<<"## EVIDENCE

* Before: old output
* After: new output

## acceptance criteria

* [X] done — \`make test\`"
expect "headings, bullets and labels are case-insensitive" 0 "EVIDENCE OK"

body <<<"$good_evidence

## Acceptance criteria
- [x] empty image — ![]()"
expect "an empty image is not proof" 1 "ticked without proof"

check "a bad argument is a usage error" 2 "usage" "$script" abc
check "a missing body file is an error" 2 "no such file" "$script" --body-file "$tmp/none.md"

((failures == 0)) && echo "all passed" || { echo "$failures failed"; exit 1; }
