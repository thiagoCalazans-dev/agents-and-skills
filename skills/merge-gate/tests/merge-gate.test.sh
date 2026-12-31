#!/usr/bin/env bash
# Tests for merge-gate.sh and command-mode.sh, with a fake gh. No network.
# Usage: skills/merge-gate/tests/merge-gate.test.sh
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
gate="$here/../scripts/merge-gate.sh"
mode="$here/../scripts/command-mode.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

head_sha=abc123
mkdir -p "$tmp/bin" "$tmp/hooks" "$tmp/repo/docs/agents"
cat >"$tmp/bin/gh" <<FAKE
#!/usr/bin/env bash
args="\$*"
case "\$args" in
  "repo view"*) echo "acme/app" ;;
  *"closingIssuesReferences"*) echo "\${FAKE_CLOSES:-7}" ;;
  "pr view"*) printf 'OPEN\tfalse\tmain\tMERGEABLE\t%s\t2026-11-20T10:00:00Z\n' "\${FAKE_HEAD:-$head_sha}" ;;
  "api graphql"*) printf 'OPEN\t%s\t-\n' "\${FAKE_LABELS:-risk:high}" ;;
  *check-runs*)
    # A real CI query takes a while: a hook can expire or close the window meanwhile.
    [[ -n "\${FAKE_CHECK_HOOK:-}" ]] && "\$FAKE_CHECK_HOOK"
    echo "\${FAKE_CHECK:-success}"
    ;;
  *compare*) echo 0 ;;
  *"/files"*) printf '%b\n' "\${FAKE_FILES:-modified\tsrc/app.go\t}" ;;
  *"/comments"*)
    # One verdict per marker the gate asks for: FAKE_<AXIS>_VERDICT, FAKE_<AXIS>_COMMIT
    # and FAKE_<AXIS>_MISSING override the shared FAKE_VERDICT and FAKE_COMMIT.
    case "\$args" in
      *"REVIEWER-VERDICT:standards"*) m='<!-- REVIEWER-VERDICT:standards -->' v=\${FAKE_STANDARDS_VERDICT:-} c=\${FAKE_STANDARDS_COMMIT:-} x=\${FAKE_STANDARDS_MISSING:-} ;;
      *"REVIEWER-VERDICT:spec"*) m='<!-- REVIEWER-VERDICT:spec -->' v=\${FAKE_SPEC_VERDICT:-} c=\${FAKE_SPEC_COMMIT:-} x=\${FAKE_SPEC_MISSING:-} ;;
      *"QA-VERDICT"*) m='<!-- QA-VERDICT -->' v=\${FAKE_QA_VERDICT:-} c=\${FAKE_QA_COMMIT:-} x=\${FAKE_QA_MISSING:-} ;;
      *) m='<!-- REVIEWER-VERDICT -->' v='' c='' x='' ;;
    esac
    [[ -n "\$x" ]] && exit 0
    printf '%s\037Verdict: %s\037Commit: %s\037Round: 1/2\n' "\$m" "\${v:-\${FAKE_VERDICT:-approve}}" "\${c:-\${FAKE_COMMIT:-\${FAKE_HEAD:-$head_sha}}}"
    ;;
  *) echo "fake gh: unexpected: \$args" >&2; exit 1 ;;
esac
FAKE
chmod +x "$tmp/bin/gh"

cat >"$tmp/repo/docs/agents/commands.md" <<'CFG'
```main-branch
main
```
CFG
write_config() {
  {
    printf '```checks\nCI\n```\n```sensitive-paths\n^deploy/\n^docs/agents/\n^\\.github/\n^auth/\n```\n'
    printf '```auto-merge-risk\nrisk:low\nrisk:medium\n```\n'
    [[ "${1:-}" == with-command-mode ]] && printf '```command-mode-risk\nrisk:high\n```\n'
    [[ "${2:-}" == with-locked ]] && printf '```command-mode-locked-paths\n^deploy/\n```\n'
    [[ "${3:-}" == with-docs ]] && printf '```docs-spec-labels\nspec\nto-docs\n```\n```docs-paths\n^docs/features/\n^GLOSSARY\\.md$\n```\n'
    if [[ "${4:-}" == one-marker ]]; then
      printf '```marker\n<!-- REVIEWER-VERDICT -->\n```\n'
    elif [[ "${4:-}" == three-markers ]]; then
      printf '```marker\n<!-- REVIEWER-VERDICT:standards -->\n<!-- REVIEWER-VERDICT:spec -->\n<!-- QA-VERDICT -->\n```\n'
    else
      printf '```marker\n<!-- REVIEWER-VERDICT:standards -->\n<!-- REVIEWER-VERDICT:spec -->\n```\n'
    fi
  } >"$tmp/repo/docs/agents/merge-gate.md"
}
git -C "$tmp/repo" init -q

export PATH="$tmp/bin:$PATH" MERGE_GATE_STATE_DIR="$tmp/state"
window="$tmp/state/acme__app.command-mode"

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
gate_out() { (cd "$tmp/repo" && env "$@" "$gate" 42); }
mode_out() { (cd "$tmp/repo" && "$mode" "$@"); }
expect() { local name=$1 code=$2 text=$3; shift 3; check "$name" "$code" "$text" gate_out "$@"; }
check_mode() { local name=$1 code=$2 text=$3; shift 3; check "$name" "$code" "$text" mode_out "$@"; }
set_window() { mkdir -p "$tmp/state" && printf '%s\n' "$1" >"$window"; }
iso() { date -d "$1" -Iseconds; }

# Two reviewers: one marker per axis, and every marker needs its own approve.
write_config
rm -f "$window"
other=0123456789abcdef0123456789abcdef01234567
expect "both axes approving the head clears" 0 "CLEARED: PR 42" FAKE_LABELS=risk:low
expect "a Spec request-changes refuses even with Standards approving" 10 "<!-- REVIEWER-VERDICT:spec --> verdict: request-changes" FAKE_LABELS=risk:low FAKE_SPEC_VERDICT=request-changes
expect "a Standards request-changes refuses even with Spec approving" 10 "<!-- REVIEWER-VERDICT:standards --> verdict: request-changes" FAKE_LABELS=risk:low FAKE_STANDARDS_VERDICT=request-changes
expect "a missing Standards verdict refuses" 10 "no Reviewer verdict (<!-- REVIEWER-VERDICT:standards -->)" FAKE_LABELS=risk:low FAKE_STANDARDS_MISSING=1
expect "a missing Spec verdict refuses" 10 "no Reviewer verdict (<!-- REVIEWER-VERDICT:spec -->)" FAKE_LABELS=risk:low FAKE_SPEC_MISSING=1
expect "an approve on another commit for one axis refuses" 10 "<!-- REVIEWER-VERDICT:spec --> verdict is for another commit: $other" FAKE_LABELS=risk:low FAKE_SPEC_COMMIT=$other
write_config "" "" with-docs
expect "a docs PR also needs both axes" 10 "no Reviewer verdict (<!-- REVIEWER-VERDICT:spec -->)" FAKE_LABELS=spec,to-docs FAKE_SPEC_MISSING=1 FAKE_FILES='modified\tdocs/features/auth.md\t'
write_config "" "" "" one-marker
expect "a single marker (one reviewer) still clears" 0 "CLEARED: PR 42" FAKE_LABELS=risk:low
expect "a single marker still refuses a request-changes" 10 "verdict: request-changes" FAKE_LABELS=risk:low FAKE_VERDICT=request-changes

# A third marker (QA): every marker needs its own approve, and QA is enforced
# like the two review axes.
write_config "" "" "" three-markers
expect "three markers approving the head clear" 0 "CLEARED: PR 42" FAKE_LABELS=risk:low
expect "a missing QA verdict refuses even with both reviewers approving" 10 "no Reviewer verdict (<!-- QA-VERDICT -->)" FAKE_LABELS=risk:low FAKE_QA_MISSING=1
expect "a QA request-changes refuses even with both reviewers approving" 10 "<!-- QA-VERDICT --> verdict: request-changes" FAKE_LABELS=risk:low FAKE_QA_VERDICT=request-changes
expect "a QA approve on another commit for the QA marker refuses" 10 "<!-- QA-VERDICT --> verdict is for another commit: $other" FAKE_LABELS=risk:low FAKE_QA_COMMIT=$other
write_config "" "" with-docs three-markers
expect "a docs PR also needs a QA verdict" 10 "no Reviewer verdict (<!-- QA-VERDICT -->)" FAKE_LABELS=spec,to-docs FAKE_QA_MISSING=1 FAKE_FILES='modified\tdocs/features/auth.md\t'

write_config
sed -i 's/REVIEWER-VERDICT:spec/REVIEWER-VERDICT:standards/' "$tmp/repo/docs/agents/merge-gate.md"
expect "duplicate markers cannot count twice" 2 "duplicate verdict marker" FAKE_LABELS=risk:low

# The findings policy: printed before clearing, default ask, never clears or refuses.
write_config
rm -f "$tmp/state/acme__app.command-mode"
expect "without a findings-policy block the policy is ask" 0 "FINDINGS POLICY: ask" FAKE_LABELS=risk:low
printf '```findings-policy\nfix\n```\n' >>"$tmp/repo/docs/agents/merge-gate.md"
expect "findings-policy fix is printed before clearing" 0 "FINDINGS POLICY: fix
CLEARED: PR 42" FAKE_LABELS=risk:low
out=$(gate_out FAKE_LABELS=risk:high)
if [[ "$out" == *"FINDINGS POLICY"* ]]; then
  echo "FAIL a refused PR prints no findings policy"; failures=$((failures + 1))
else
  echo "ok   a refused PR prints no findings policy"
fi
expect "findings-policy fix never clears a refused PR" 10 "risk needs human approval" FAKE_LABELS=risk:high
write_config
printf '```findings-policy\nmerge\n```\n' >>"$tmp/repo/docs/agents/merge-gate.md"
expect "an invalid findings-policy is a lookup error" 2 "invalid 'findings-policy' block" FAKE_LABELS=risk:low

# The docs path: a spec waiting for docs, only docs paths, no risk label.
write_config "" "" with-docs
rm -f "$window"
expect "docs PR closing a spec waiting for docs clears" 0 "DOCS: closes spec #7" FAKE_LABELS=spec,to-docs FAKE_FILES='modified\tdocs/features/auth.md\t\nmodified\tGLOSSARY.md\t'
expect "docs PR touching code calls the human" 10 "outside docs-paths: src/app.go" FAKE_LABELS=spec,to-docs FAKE_FILES='modified\tdocs/features/auth.md\t\nmodified\tsrc/app.go\t'
expect "docs PR touching the gate rules calls the human" 10 "sensitive path: docs/agents/domain.md" FAKE_LABELS=spec,to-docs FAKE_FILES='modified\tdocs/agents/domain.md\t'
expect "a spec without to-docs needs a risk label" 10 "risk needs human approval" FAKE_LABELS=spec FAKE_FILES='modified\tdocs/features/auth.md\t'
expect "docs PR still needs green CI" 10 "check 'CI': failure" FAKE_LABELS=spec,to-docs FAKE_CHECK=failure FAKE_FILES='modified\tdocs/features/auth.md\t'
expect "docs PR still needs an approving verdict" 10 "verdict: request-changes" FAKE_LABELS=spec,to-docs FAKE_VERDICT=request-changes FAKE_FILES='modified\tdocs/features/auth.md\t'
expect "a risk ticket keeps its rules with the docs pair configured" 0 "CLEARED: PR 42" FAKE_LABELS=risk:low
write_config
expect "without the docs blocks, a spec waiting for docs calls the human" 10 "risk needs human approval" FAKE_LABELS=spec,to-docs FAKE_FILES='modified\tdocs/features/auth.md\t'

# Without the command-mode block, nothing changes.
write_config
rm -f "$window"
expect "risk:medium clears as before" 0 "CLEARED: PR 42" FAKE_LABELS=risk:medium
set_window "$(iso '+2 hours')"
expect "risk:high without the command-mode block calls the human, even with a window" 10 "risk needs human approval" FAKE_LABELS=risk:high
expect "a sensitive path without the command-mode block calls the human, even with a window" 10 "sensitive path: deploy/x.yml" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t'

write_config with-command-mode
rm -f "$window"
expect "risk:high without a window calls the human" 10 "command mode: off" FAKE_LABELS=risk:high
set_window "$(iso '-1 minute')"
expect "risk:high with an expired window calls the human" 10 "command mode: expired at" FAKE_LABELS=risk:high
set_window "$(iso '+30 hours')"
expect "risk:high with a window over 24h calls the human" 10 "ends more than 24h ahead" FAKE_LABELS=risk:high
set_window "not a date"
expect "risk:high with an invalid window calls the human" 10 "invalid end time" FAKE_LABELS=risk:high
set_window "+2 hours"
expect "a relative end time in the window file calls the human" 10 "invalid end time (+2 hours)" FAKE_LABELS=risk:high
expect "a relative end time also blocks a sensitive path" 10 "sensitive path: deploy/x.yml; command mode: invalid end time (+2 hours)" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t'

rm -f "$window"
expect "no window: a sensitive path calls the human" 10 "sensitive path: deploy/x.yml; command mode: off" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t'
set_window "$(iso '-1 minute')"
expect "expired window: a sensitive path calls the human" 10 "sensitive path: deploy/x.yml; command mode: expired at" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t'
set_window "$(iso '+30 hours')"
expect "window over 24h: a sensitive path calls the human" 10 "sensitive path: deploy/x.yml; command mode: ends more than 24h ahead" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t'

set_window "$(iso '+2 hours')"
expect "risk:high inside the window clears" 0 "CLEARED: PR 42" FAKE_LABELS=risk:high
expect "the output says command mode cleared it" 0 "COMMAND MODE: risk:high cleared only because the command-mode window is open until" FAKE_LABELS=risk:high
out=$(gate_out FAKE_LABELS=risk:medium)
if [[ "$out" == *"COMMAND MODE"* ]]; then
  echo "FAIL risk:medium does not mention command mode"; failures=$((failures + 1))
else
  echo "ok   risk:medium does not mention command mode"
fi

# Inside the window, sensitive paths no longer block, and the output lists them.
SENS='FAKE_FILES=modified\tdeploy/x.yml\nmodified\tsrc/app.go\nrenamed\tdeploy/b.yml\tdeploy/a.yml'
expect "inside the window: a sensitive path clears" 0 "CLEARED: PR 42" FAKE_LABELS=risk:high "$SENS"
expect "inside the window: the output lists the cleared sensitive paths" 0 "COMMAND MODE: sensitive paths cleared only because the command-mode window is open until $(head -1 "$window"): deploy/a.yml, deploy/b.yml, deploy/x.yml" FAKE_LABELS=risk:high "$SENS"
expect "inside the window: risk:medium on a sensitive path clears" 0 "COMMAND MODE: sensitive paths cleared" FAKE_LABELS=risk:medium "$SENS"
out=$(gate_out FAKE_LABELS=risk:high)
if [[ "$out" == *"sensitive paths cleared"* ]]; then
  echo "FAIL no sensitive path, no sensitive-path line"; failures=$((failures + 1))
else
  echo "ok   no sensitive path, no sensitive-path line"
fi

# Inside the window, the gate's rules and the CI never clear (always locked).
expect "inside the window: docs/agents/ calls the human" 10 "gate rules path: docs/agents/merge-gate.md; never cleared by command mode" FAKE_LABELS=risk:high 'FAKE_FILES=modified\tdocs/agents/merge-gate.md\nmodified\tdeploy/x.yml\t'
expect "inside the window: .github/ calls the human" 10 "gate rules path: .github/workflows/ci.yml; never cleared by command mode" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\t.github/workflows/ci.yml\t'
expect "inside the window: a rename out of docs/agents/ calls the human" 10 "gate rules path: docs/agents/old.md" FAKE_LABELS=risk:high 'FAKE_FILES=renamed\tsrc/new.md\tdocs/agents/old.md'
out=$(gate_out FAKE_LABELS=risk:high 'FAKE_FILES=modified\tdocs/agents/merge-gate.md\nmodified\tdeploy/x.yml\t')
if [[ "$out" == *"sensitive path: deploy/x.yml"* || "$out" == *"CLEARED"* ]]; then
  echo "FAIL inside the window: only the gate rules path blocks"; failures=$((failures + 1))
else
  echo "ok   inside the window: only the gate rules path blocks"
fi

# A command-mode-locked-paths block adds to the always-locked paths: it can
# never take docs/agents/ or .github/ out of the list.
write_config with-command-mode with-locked
expect "custom locked list: its own path calls the human" 10 "gate rules path: deploy/x.yml; never cleared by command mode" FAKE_LABELS=risk:high 'FAKE_FILES=modified\tdeploy/x.yml\t'
expect "custom locked list cannot remove .github/" 10 "gate rules path: .github/workflows/ci.yml; never cleared by command mode" FAKE_LABELS=risk:high 'FAKE_FILES=modified\t.github/workflows/ci.yml\t'
expect "custom locked list cannot remove docs/agents/" 10 "gate rules path: docs/agents/merge-gate.md; never cleared by command mode" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdocs/agents/merge-gate.md\t'
expect "custom locked list: other sensitive paths still clear" 0 "COMMAND MODE: sensitive paths cleared" FAKE_LABELS=risk:high 'FAKE_FILES=modified\tauth/login.go\t'
write_config with-command-mode

# The window must still be open when the decision is made: a CI query can take
# long enough for it to expire or be turned off meanwhile.
cat >"$tmp/hooks/expire" <<HOOK
#!/usr/bin/env bash
# The window ends while the CI query runs.
printf '%s\n' "\$(date -d '-1 minute' -Iseconds)" >"$window"
HOOK
cat >"$tmp/hooks/turn-off" <<HOOK
#!/usr/bin/env bash
rm -f "$window"
HOOK
chmod +x "$tmp/hooks/expire" "$tmp/hooks/turn-off"
set_window "$(iso '+2 hours')"
expect "a window expiring while the gate runs calls the human" 10 "command mode closed while the gate ran: expired at" FAKE_LABELS=risk:high FAKE_CHECK_HOOK="$tmp/hooks/expire"
set_window "$(iso '+2 hours')"
expect "a window expiring while the gate runs also refuses a sensitive path" 10 "command mode closed while the gate ran: expired at" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t' FAKE_CHECK_HOOK="$tmp/hooks/expire"
set_window "$(iso '+2 hours')"
expect "a window turned off while the gate runs calls the human" 10 "command mode closed while the gate ran: off" FAKE_LABELS=risk:high FAKE_CHECK_HOOK="$tmp/hooks/turn-off"

# Inside the window, every other check still holds.
set_window "$(iso '+2 hours')"
expect "inside the window: a sensitive path with a removed test calls the human" 10 "removes a test" FAKE_LABELS=risk:high 'FAKE_FILES=modified\tdeploy/x.yml\nremoved\tsrc/app_test.go\t'
expect "inside the window: a sensitive path with a red check calls the human" 10 "check 'CI': failure" FAKE_LABELS=risk:high FAKE_CHECK=failure "$SENS"
expect "inside the window: a sensitive path with no verdict for the commit calls the human" 10 "verdict is for another commit" FAKE_LABELS=risk:high FAKE_COMMIT=0123456789abcdef0123456789abcdef01234567 "$SENS"
expect "inside the window: a removed test calls the human" 10 "removes a test" FAKE_LABELS=risk:high 'FAKE_FILES=removed\tsrc/app_test.go\t'
expect "inside the window: a red check calls the human" 10 "check 'CI': failure" FAKE_LABELS=risk:high FAKE_CHECK=failure
expect "inside the window: two tickets call the human" 10 "exactly one ticket" FAKE_LABELS=risk:high FAKE_CLOSES=7,8
expect "inside the window: a running check waits for CI" 11 "WAITING FOR CI" FAKE_LABELS=risk:high FAKE_CHECK=in_progress

# command-mode.sh
rm -f "$window"
check_mode "status with no window" 0 "COMMAND MODE OFF" status
check_mode "on refuses the past" 2 "in the past" on "$(iso '-1 hour')"
check_mode "on refuses more than 24h" 2 "more than 24h" on "$(iso '+25 hours')"
check_mode "on refuses a relative end" 2 "use 06:00 or an absolute date-time" on "+2 hours"
check_mode "on opens the window" 0 "COMMAND MODE ON until" on "$(iso '+3 hours')"
check_mode "status shows it open" 0 "COMMAND MODE ON until" status
set_window "+2 hours"
check_mode "status refuses a relative end in the file" 0 "COMMAND MODE OFF: invalid end time (+2 hours)" status
rm -f "$window"
check_mode "on opens the window" 0 "COMMAND MODE ON until" on "$(iso '+3 hours')"
expect "the window from command-mode.sh clears risk:high" 0 "COMMAND MODE: risk:high" FAKE_LABELS=risk:high
check_mode "a bare past time means the next one" 0 "COMMAND MODE ON until" on "$(date -d '-1 hour' +%H:%M)"
check_mode "off closes it" 0 "COMMAND MODE OFF" off
check_mode "status after off" 0 "COMMAND MODE OFF" status
expect "after off, risk:high calls the human" 10 "command mode: off" FAKE_LABELS=risk:high
expect "after off, docs/agents/ calls the human as a sensitive path" 10 "sensitive path: docs/agents/merge-gate.md; command mode: off" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdocs/agents/merge-gate.md\t'
expect "after off, a sensitive path calls the human" 10 "sensitive path: deploy/x.yml; command mode: off" FAKE_LABELS=risk:medium 'FAKE_FILES=modified\tdeploy/x.yml\t'

# The approve carried over commits after it: a real git repo with an origin and
# a local origin/<base>, no network.
write_config
G="$tmp/repo"
git -C "$G" config user.email test@example.com
git -C "$G" config user.name "Merge gate tests"
git -C "$G" switch -q -c main
git -C "$G" add -A && git -C "$G" commit -qm "base"
git init -q --bare "$tmp/origin.git"
git -C "$G" remote add origin "$tmp/origin.git"
git -C "$G" push -q origin main
commit_file() { # file, content, message
  printf '%s\n' "$2" >"$G/$1"
  git -C "$G" add -A
  git -C "$G" commit -qm "$3"
}
push_branch() { git -C "$G" push -q origin "$1" && git -C "$G" fetch -q origin main; }

# A ticket commit, then two times the base moves and comes in by a merge.
git -C "$G" switch -q -c carried main
commit_file feature.txt ticket "ticket change"
a_carried=$(git -C "$G" rev-parse HEAD)
git -C "$G" switch -q main
commit_file develop.txt first "base moves"
git -C "$G" push -q origin main
git -C "$G" switch -q carried
git -C "$G" merge -q --no-ff main -m "Merge branch 'main' into carried"
git -C "$G" switch -q main
commit_file develop2.txt second "base moves again"
git -C "$G" push -q origin main
git -C "$G" switch -q carried
git -C "$G" merge -q --no-ff main -m "Merge branch 'main' into carried"
head_carried=$(git -C "$G" rev-parse HEAD)
push_branch carried

expect "an approve on an earlier commit is carried when only the base came in" 0 \
  "APPROVE CARRIED: ${a_carried:0:7} → ${head_carried:0:7}, diff igual" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried"
expect "the carried approve still clears the PR" 0 "CLEARED: PR 42" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried"
expect "one axis on the head and the other carried clears" 0 "APPROVE CARRIED: ${a_carried:0:7} → ${head_carried:0:7}, diff igual (<!-- REVIEWER-VERDICT:spec -->)" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_SPEC_COMMIT="$a_carried"
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_SPEC_COMMIT="$a_carried")
if [[ "$out" == *"REVIEWER-VERDICT:standards"* ]]; then
  echo "FAIL the axis approved on the head prints no carried line"; failures=$((failures + 1))
else
  echo "ok   the axis approved on the head prints no carried line"
fi
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried")
if [[ $(grep -c "^APPROVE CARRIED:" <<<"$out") == 2 ]]; then
  echo "ok   both axes carried print one line each"
else
  echo "FAIL both axes carried print one line each"; sed 's/^/     /' <<<"$out"; failures=$((failures + 1))
fi
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried")
if [[ "$out" == *"APPROVE CARRIED:"*"CLEARED:"* ]]; then
  echo "ok   the carried line comes before CLEARED"
else
  echo "FAIL the carried line comes before CLEARED"; failures=$((failures + 1))
fi
write_config "" "" "" three-markers
expect "three markers carried print the QA line too" 0 \
  "APPROVE CARRIED: ${a_carried:0:7} → ${head_carried:0:7}, diff igual (<!-- QA-VERDICT -->)" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried"
expect "only the QA marker carried clears and names the QA marker" 0 \
  "APPROVE CARRIED: ${a_carried:0:7} → ${head_carried:0:7}, diff igual (<!-- QA-VERDICT -->)" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_STANDARDS_COMMIT="$head_carried" FAKE_SPEC_COMMIT="$head_carried" FAKE_QA_COMMIT="$a_carried"
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried")
if [[ $(grep -c "^APPROVE CARRIED:" <<<"$out") == 3 ]]; then
  echo "ok   three markers carried print one line each"
else
  echo "FAIL three markers carried print one line each"; sed 's/^/     /' <<<"$out"; failures=$((failures + 1))
fi
write_config
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried" FAKE_CHECK=failure)
if [[ "$out" == *"APPROVE CARRIED"* ]]; then
  echo "FAIL a red check does not carry the approve"; failures=$((failures + 1))
else
  echo "ok   a red check does not carry the approve"
fi
expect "a red check on the head still calls the human while carrying" 10 "check 'CI': failure" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried" FAKE_CHECK=failure
expect "a request-changes verdict on the head refuses" 10 "verdict: request-changes" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_VERDICT=request-changes
expect "a request-changes verdict on an earlier commit refuses as before" 10 "verdict is for another commit: $a_carried" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_carried" FAKE_VERDICT=request-changes

# A commit that is not a merge between A and the head refuses.
git -C "$G" switch -q -c plain main
commit_file plain.txt ticket "ticket change"
a_plain=$(git -C "$G" rev-parse HEAD)
commit_file plain2.txt more "more work"
head_plain=$(git -C "$G" rev-parse HEAD)
push_branch plain
expect "a commit that is not a merge refuses the carried approve" 10 "verdict is for another commit: $a_plain" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_plain" FAKE_COMMIT="$a_plain"

# A merge of a branch that is not the base refuses too.
git -C "$G" switch -q -c foreign main
commit_file foreign.txt ticket "ticket change"
a_foreign=$(git -C "$G" rev-parse HEAD)
git -C "$G" switch -q -c other main
commit_file other.txt other "other work"
git -C "$G" push -q origin other
git -C "$G" switch -q foreign
git -C "$G" merge -q --no-ff other -m "Merge branch 'other' into foreign"
head_foreign=$(git -C "$G" rev-parse HEAD)
push_branch foreign
expect "a merge of another branch refuses the carried approve" 10 "verdict is for another commit: $a_foreign" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_foreign" FAKE_COMMIT="$a_foreign"

# A hand-resolved conflict changed the diff: the patch-id differs.
git -C "$G" switch -q main
commit_file conflict.txt base "conflict base"
git -C "$G" push -q origin main
git -C "$G" switch -q -c conflict main
commit_file conflict.txt ticket "ticket side"
a_conflict=$(git -C "$G" rev-parse HEAD)
git -C "$G" switch -q main
commit_file conflict.txt develop "base side"
git -C "$G" push -q origin main
git -C "$G" switch -q conflict
git -C "$G" merge main -m "Merge branch 'main' into conflict" >/dev/null 2>&1
printf 'resolved\n' >"$G/conflict.txt"
git -C "$G" add -A && git -C "$G" commit -qm "resolve conflict by hand"
head_conflict=$(git -C "$G" rev-parse HEAD)
push_branch conflict
expect "a changed patch-id refuses the carried approve" 10 "the diff changed since the approve" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_conflict" FAKE_COMMIT="$a_conflict"
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_conflict" FAKE_COMMIT="$a_conflict")
if [[ "$out" == *"CLEARED"* ]]; then
  echo "FAIL a changed patch-id never clears"; failures=$((failures + 1))
else
  echo "ok   a changed patch-id never clears"
fi
write_config "" "" "" three-markers
expect "a QA approve on an earlier commit with a changed diff refuses" 10 \
  "<!-- QA-VERDICT --> verdict is for another commit: $a_conflict; the diff changed since the approve" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_conflict" FAKE_STANDARDS_COMMIT="$head_conflict" FAKE_SPEC_COMMIT="$head_conflict" FAKE_QA_COMMIT="$a_conflict"
write_config

# A hand-resolved conflict that only reindents the ticket's lines is a change:
# the patch-id is compared verbatim, so an old approve is not carried (with
# --stable the two diffs would look equal and it would carry).
git -C "$G" switch -q main
printf 'alpha\nbeta\ngamma\n' >"$G/indent.txt"
git -C "$G" add -A && git -C "$G" commit -qm "indent base"
git -C "$G" push -q origin main
git -C "$G" switch -q -c indent main
printf 'alpha\n  ticket\ngamma\n' >"$G/indent.txt"
git -C "$G" add -A && git -C "$G" commit -qm "ticket side"
a_indent=$(git -C "$G" rev-parse HEAD)
git -C "$G" switch -q main
printf 'alpha\n  beta  \ngamma\n' >"$G/indent.txt"
git -C "$G" add -A && git -C "$G" commit -qm "base moved by whitespace"
git -C "$G" push -q origin main
git -C "$G" switch -q indent
git -C "$G" merge main -m "Merge branch 'main' into indent" >/dev/null 2>&1
printf 'alpha\n    ticket\ngamma\n' >"$G/indent.txt"
git -C "$G" add -A && git -C "$G" commit -qm "resolve the conflict by reindenting the ticket"
head_indent=$(git -C "$G" rev-parse HEAD)
push_branch indent
expect "a reindent after the approve refuses the carried approve" 10 "verdict is for another commit: $a_indent; the diff changed since the approve" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_indent" FAKE_COMMIT="$a_indent"
out=$(gate_out FAKE_LABELS=risk:medium FAKE_HEAD="$head_indent" FAKE_COMMIT="$a_indent")
if [[ "$out" == *"CLEARED"* ]]; then
  echo "FAIL a reindent after the approve never clears"; failures=$((failures + 1))
else
  echo "ok   a reindent after the approve never clears"
fi

# An approve that is not an ancestor of the head refuses, saying why.
git -C "$G" switch -q -c side main
commit_file side.txt side "side work"
a_side=$(git -C "$G" rev-parse HEAD)
git -C "$G" push -q origin side
expect "an approve that is not an ancestor refuses" 10 "verdict is for another commit: $a_side; the approved commit is not an ancestor of the head" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$a_side"

# The commit field goes straight into git: only a full sha is accepted, and a
# value that looks like a git option never runs anything.
pwned="$tmp/pwned"
expect "a Commit that is too short refuses with the reason" 10 "not a 40-character hexadecimal sha: deadbeef" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT=deadbeef
expect "a Commit that is not hexadecimal refuses with the reason" 10 "not a 40-character hexadecimal sha" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"
expect "a Commit that looks like a git option refuses before git sees it" 10 "not a 40-character hexadecimal sha" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" "FAKE_COMMIT=--upload-pack=touch $pwned"
if [[ -e "$pwned" ]]; then
  echo "FAIL a Commit that looks like a git option ran the command"; failures=$((failures + 1))
else
  echo "ok   a Commit that looks like a git option runs nothing"
fi
expect "a Commit that cannot be resolved refuses with the reason" 10 "could not fetch" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT=0123456789abcdef0123456789abcdef01234567
expect "a Commit in upper case still carries the approve" 0 \
  "APPROVE CARRIED: ${a_carried:0:7} → ${head_carried:0:7}, diff igual" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_carried" FAKE_COMMIT="$(printf '%s' "$a_carried" | tr '[:lower:]' '[:upper:]')"

# An empty diff has no patch-id: refuse.
git -C "$G" switch -q main
git -C "$G" switch -q -c empty main
git -C "$G" commit -q --allow-empty -m "nothing here"
a_empty=$(git -C "$G" rev-parse HEAD)
git -C "$G" switch -q main
commit_file later.txt later "base moves later"
git -C "$G" push -q origin main
git -C "$G" switch -q empty
git -C "$G" merge -q --no-ff main -m "Merge branch 'main' into empty"
head_empty=$(git -C "$G" rev-parse HEAD)
push_branch empty
expect "an empty diff has no patch-id and refuses" 10 "empty diff or patch-id" \
  FAKE_LABELS=risk:medium FAKE_HEAD="$head_empty" FAKE_COMMIT="$a_empty"

((failures == 0)) && echo "all passed" || { echo "$failures failed"; exit 1; }
