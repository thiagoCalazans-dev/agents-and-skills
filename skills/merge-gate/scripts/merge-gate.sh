#!/usr/bin/env bash
# Gate for merging without a human. When in doubt, call the human.
#
# Usage: merge-gate.sh <PR>
# Exit: 0 cleared, 10 call the human, 11 waiting for CI, 2 lookup error.
#
# It never merges. When cleared, it prints the merge command to run right after
# it, in the same command line, so the agent host sees the merge and applies
# its own rule for it: merge-gate.sh <PR> && gh pr merge ...
#
# The rules come from docs/agents/merge-gate.md (written by setup-skills),
# from the code blocks with these names: checks, sensitive-paths,
# auto-merge-risk, marker (one verdict marker per line: every reviewer axis
# must approve) and, optionally, merge-method, command-mode-risk and
# the docs pair, docs-spec-labels and docs-paths: a PR that closes exactly one
# issue carrying every docs-spec-label (a spec waiting for docs) and touches only
# docs-paths needs no risk label; everything else still holds.
# While the command-mode window, turned on by the human with command-mode.sh,
# is open (and the command-mode-risk block exists), a risk in command-mode-risk
# lands without a human and sensitive paths no longer block, except the gate's
# rules and the CI plus any path in command-mode-locked-paths, which never land
# without a human; every other check holds, and the window is read again right
# before clearing, so one that closed meanwhile refuses.
# The optional findings-policy block (fix or ask, default ask) only tells the
# agent what to do with the Reviewer's pending findings; it never clears or
# refuses a PR. The gate checks its value and prints it before clearing.
# The main branch comes from the main-branch block of docs/agents/commands.md.
set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/command-mode-lib.sh" || {
  echo "ERROR: missing command-mode-lib.sh next to this script" >&2
  exit 2
}

fail() {
  echo "ERROR: $1" >&2
  exit 2
}

pr="${1:-}"
if [[ ! "$pr" =~ ^[0-9]+$ ]] || (($# != 1)); then
  echo "Usage: merge-gate.sh <PR>" >&2
  exit 2
fi

root=$(git rev-parse --show-toplevel) || fail "not inside a git repository"
config="$root/docs/agents/merge-gate.md"
[[ -f "$config" ]] || fail "no $config: run setup-skills"
commands="$root/docs/agents/commands.md"
[[ -f "$commands" ]] || fail "no $commands: run setup-skills"

# Lines of a named code block in the config file, without blank lines.
block() {
  awk -v name="$1" '
    $0 ~ "^```" name "[[:space:]]*$" { inside = 1; next }
    inside && /^```/ { exit }
    inside && NF { print }
  ' "${2:-$config}"
}

mapfile -t required_checks < <(block checks)
mapfile -t sensitive_paths < <(block sensitive-paths)
mapfile -t auto_risk < <(block auto-merge-risk)
mapfile -t command_risk < <(block command-mode-risk)
mapfile -t docs_labels < <(block docs-spec-labels)
mapfile -t docs_paths < <(block docs-paths)
# The gate's rules and the CI never land without a human: always locked, and
# the block can only add to them, never take them away.
locked_paths=('^docs/agents/' '^\.github/')
while IFS= read -r pattern; do
  [[ -n "$pattern" ]] && locked_paths+=("$pattern")
done < <(block command-mode-locked-paths)
mapfile -t markers < <(block marker)
method=$(block merge-method | head -1)
findings_policy=$(block findings-policy | head -1)
findings_policy=${findings_policy:-ask}
method="${method:-merge}"
main_branch=$(block main-branch "$commands" | head -1)

((${#required_checks[@]} > 0)) || fail "empty 'checks' block in $config"
((${#auto_risk[@]} > 0)) || fail "empty 'auto-merge-risk' block in $config"
((${#markers[@]} > 0)) || fail "empty 'marker' block in $config"
if [[ $(printf '%s\n' "${markers[@]}" | sort -u | wc -l) -ne ${#markers[@]} ]]; then
  fail "duplicate verdict marker in $config"
fi
[[ "$findings_policy" == fix || "$findings_policy" == ask ]] ||
  fail "invalid 'findings-policy' block in $config: $findings_policy (use fix or ask)"
[[ -n "$main_branch" ]] || fail "empty 'main-branch' block in $commands"
[[ "$method" =~ ^(merge|squash|rebase)$ ]] || fail "invalid merge-method: $method"

reasons=()
command_label=""
command_cleared=""
refuse() { reasons+=("$1"); }

# The command-mode window: open while its end time is in the future, and never
# trusted for more than a day ahead. command_state is open, or the reason it is
# not; command_file is kept so the decision can read it again later.
command_state="off"
command_until=""
command_file=""
command_window() {
  command_file=$(command_mode_file) || { command_state="unreadable"; return; }
  command_mode_read "$command_file"
}

# Read the window once, and only for repos that use command mode.
((${#command_risk[@]} > 0)) && command_window

# The PR.
fields=$(gh pr view "$pr" --json state,isDraft,baseRefName,mergeable,headRefOid,createdAt \
  --jq '[.state, .isDraft, .baseRefName, .mergeable, .headRefOid, .createdAt] | @tsv') ||
  fail "could not read PR $pr"
IFS=$'\t' read -r state draft base mergeable head created <<<"$fields"
[[ -n "${head:-}" ]] || fail "PR $pr has no commit"

[[ "$state" == "OPEN" ]] || refuse "PR is not open ($state)"
[[ "$draft" == "false" ]] || refuse "PR is a draft"
[[ "$base" == "$main_branch" ]] || refuse "base is not $main_branch ($base)"
[[ "$mergeable" == "MERGEABLE" ]] || refuse "GitHub does not confirm the merge ($mergeable)"

# The ticket: the PR closes exactly one, open, with a risk that allows merging without a human.
closes=$(gh pr view "$pr" --json closingIssuesReferences \
  --jq '[.closingIssuesReferences[].number] | map(tostring) | join(",")') ||
  fail "could not read the issues the PR closes"
if [[ -z "$closes" || "$closes" == *,* ]]; then
  refuse "the PR must close exactly one ticket; it closes: ${closes:-none}"
else
  ticket="$closes"
  issue=$(gh api graphql -F owner='{owner}' -F name='{repo}' -F number="$ticket" \
    -f query='query($owner: String!, $name: String!, $number: Int!) {
      repository(owner: $owner, name: $name) {
        issue(number: $number) { state lastEditedAt labels(first: 50) { nodes { name } } }
      }
    }' --jq '.data.repository.issue | [.state, ([.labels.nodes[].name] | join(",")), (.lastEditedAt // "-")] | @tsv') ||
    fail "could not read ticket #$ticket"
  IFS=$'\t' read -r ticket_state ticket_labels ticket_edited <<<"$issue"

  [[ "$ticket_state" == "OPEN" ]] || refuse "ticket #$ticket is not open ($ticket_state)"
  allowed=0
  # A spec waiting for docs: every docs-spec-label on it, and the docs pair
  # configured. Then no risk label is needed, but every file must be a docs path
  # (checked with the files below).
  docs_spec=""
  if ((${#docs_labels[@]} > 0 && ${#docs_paths[@]} > 0)); then
    docs_spec=1
    for label in "${docs_labels[@]}"; do
      [[ ",$ticket_labels," == *",$label,"* ]] || docs_spec=""
    done
    [[ -n "$docs_spec" ]] && allowed=1
  fi
  for label in "${auto_risk[@]}"; do
    [[ ",$ticket_labels," == *",$label,"* ]] && allowed=1
  done
  command_label=""
  if ((!allowed)); then
    for label in "${command_risk[@]}"; do
      [[ ",$ticket_labels," == *",$label,"* ]] && command_label="$label"
    done
  fi
  if [[ -n "$command_label" ]]; then
    if [[ "$command_state" == "open" ]]; then
      allowed=1
      command_cleared=1
    else
      refuse "ticket #$ticket risk $command_label needs human approval; command mode: $command_state"
    fi
  else
    ((allowed)) || refuse "ticket #$ticket risk needs human approval (labels: ${ticket_labels:-none})"
  fi
  # Dates in UTC and the same format: string comparison follows time order.
  if [[ "$ticket_edited" != "-" && "$ticket_edited" > "$created" ]]; then
    refuse "ticket #$ticket edited after the PR was opened"
  fi
fi

# The required checks, on the latest commit.
pending=()
for check in "${required_checks[@]}"; do
  result=$(gh api "repos/{owner}/{repo}/commits/$head/check-runs?per_page=100" \
    --jq ".check_runs | map(select(.name == \"$check\")) | sort_by(.started_at) | last | if . == null then \"missing\" else (.conclusion // .status) end") ||
    fail "could not read the checks"
  case "$result" in
    success) ;;
    queued | in_progress | waiting | pending | requested) pending+=("$check") ;;
    *) refuse "check '$check': $result" ;;
  esac
done

behind=$(gh api "repos/{owner}/{repo}/compare/$main_branch...$head" --jq '.behind_by') ||
  fail "could not compare with $main_branch"
[[ "$behind" == "0" ]] || refuse "branch is $behind commit(s) behind $main_branch; CI did not test the merge result"

# The files: no sensitive path (unless the command-mode window is open), no removed test.
released=()
files=$(gh api --paginate "repos/{owner}/{repo}/pulls/$pr/files" \
  --jq '.[] | [.status, .filename, (.previous_filename // "")] | @tsv') ||
  fail "could not read the PR files"
[[ -n "$files" ]] || refuse "PR has no files"
while IFS=$'\t' read -r file_status file previous; do
  [[ -n "${file:-}" ]] || continue
  for path in "$file" "$previous"; do
    [[ -n "$path" ]] || continue
    if [[ "$command_state" == "open" ]]; then
      locked=0
      for pattern in "${locked_paths[@]}"; do
        [[ "$path" =~ $pattern ]] && locked=1 && break
      done
      if ((locked)); then
        refuse "gate rules path: $path; never cleared by command mode"
        continue
      fi
    fi
    for pattern in "${sensitive_paths[@]}"; do
      [[ "$path" =~ $pattern ]] || continue
      if [[ "$command_state" == "open" ]]; then
        released+=("$path")
      else
        refuse "sensitive path: $path${command_risk:+; command mode: $command_state}"
      fi
      break
    done
  done
  if [[ -n "${docs_spec:-}" ]]; then
    for path in "$file" "$previous"; do
      [[ -n "$path" ]] || continue
      in_docs=0
      for pattern in "${docs_paths[@]}"; do
        [[ "$path" =~ $pattern ]] && in_docs=1 && break
      done
      ((in_docs)) || refuse "docs PR for spec #$ticket touches a path outside docs-paths: $path"
    done
  fi
  if [[ "$file_status" == "removed" && "$file" =~ (_test\.|\.test\.|\.spec\.|/tests?/) ]]; then
    refuse "removes a test: $file"
  fi
done <<<"$files"

# The latest PR comment carrying a verdict marker, with its lines restored.
latest_verdict() {
  local marker_json
  marker_json=$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')
  gh api --paginate "repos/{owner}/{repo}/issues/$pr/comments" \
    --jq ".[] | select(.body | gsub(\"\\r\"; \"\") | split(\"\\n\")[0] == \"$marker_json\") | .body | gsub(\"\\r\"; \"\") | gsub(\"\\n\"; \"\\u001f\")" |
    tail -1 | tr '\037' '\n'
}
opinion=""
field() { sed -nE "s/^$1:[[:space:]]*(.*[^[:space:]])[[:space:]]*$/\1/p" <<<"$opinion" | head -1; }

# The Commit field goes to git as an argument: only a full sha (40 hexadecimal
# characters, as git prints it) is accepted. Anything else, an option included,
# is refused before it reaches git. Git itself takes a sha in upper case.
is_sha() { [[ "$1" =~ ^[0-9a-fA-F]{40}$ ]]; }

# The PR diff at a commit: the diff against the base branch of that moment, by
# patch-id (its first field, the one that identifies the diff). --verbatim, not
# --stable: a whitespace or indentation change is a change too (in YAML or
# Python it changes behavior), so it must not keep an old approve.
patch_id() {
  local commit=$1 mb
  mb=$(git -C "$root" merge-base --end-of-options "$commit" "origin/$base" 2>/dev/null) || return 1
  git -C "$root" diff "$mb" "$commit" | git -C "$root" patch-id --verbatim | awk 'NR == 1 { print $1 }'
}

# Whether the approve at commit A still holds on the head: every commit in
# A..head is a merge of exactly two parents whose second parent is the base
# branch, and the PR diff is the same in A and in the head. On success sets
# carried_line; on failure sets carry_why and returns 1.
carried_line=""
carry_why=""
carried_lines=()
carry_approve() {
  local a=$1 h=$2 afull hfull line parents sha second pa ph
  carried_line=""
  carry_why=""
  a=$(printf '%s' "$a" | tr '[:upper:]' '[:lower:]')
  h=$(printf '%s' "$h" | tr '[:upper:]' '[:lower:]')
  git -C "$root" fetch --no-tags --end-of-options origin "$base" >/dev/null 2>&1 ||
    { carry_why="could not fetch origin/$base"; return 1; }
  git -C "$root" fetch --no-tags --end-of-options origin "$a" >/dev/null 2>&1 ||
    { carry_why="could not fetch $a"; return 1; }
  git -C "$root" fetch --no-tags --end-of-options origin "$h" >/dev/null 2>&1 ||
    { carry_why="could not fetch $h"; return 1; }
  afull=$(git -C "$root" rev-parse --verify --quiet --end-of-options "$a^{commit}" 2>/dev/null) ||
    { carry_why="$a is not a commit"; return 1; }
  hfull=$(git -C "$root" rev-parse --verify --quiet --end-of-options "$h^{commit}" 2>/dev/null) ||
    { carry_why="$h is not a commit"; return 1; }
  git -C "$root" merge-base --is-ancestor "$afull" "$hfull" 2>/dev/null
  case $? in
    0) ;;
    1) carry_why="the approved commit is not an ancestor of the head"; return 1 ;;
    *) carry_why="could not compare $a with the head"; return 1 ;;
  esac
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    read -ra parents <<<"$line"
    sha=${parents[0]}
    if ((${#parents[@]} != 3)); then
      carry_why="$sha is not a merge"
      return 1
    fi
    second=${parents[2]}
    git -C "$root" merge-base --is-ancestor "$second" "origin/$base" 2>/dev/null || {
      carry_why="the second parent of $sha is not $base"
      return 1
    }
  done < <(git -C "$root" rev-list --first-parent --parents "$afull..$hfull")
  pa=$(patch_id "$afull") || { carry_why="could not compute the patch-id of $a"; return 1; }
  ph=$(patch_id "$hfull") || { carry_why="could not compute the patch-id of $h"; return 1; }
  [[ -n "$pa" && -n "$ph" ]] || { carry_why="empty diff or patch-id"; return 1; }
  [[ "$pa" == "$ph" ]] || {
    carry_why="the diff changed since the approve (patch-id $pa != $ph)"
    return 1
  }
  carried_line="APPROVE CARRIED: ${afull:0:7} → ${hfull:0:7}, diff igual"
}

# The Reviewer verdicts, one per marker (one per review axis): each marker's
# latest comment must approve the latest commit, or an earlier commit whose only
# commits after it are merges of the base branch and whose PR diff did not change
# (the approve is carried). A missing verdict refuses.
for marker in "${markers[@]}"; do
  opinion=$(latest_verdict "$marker") || fail "could not read the PR comments"
  # With more than one marker, each reason names the axis it comes from.
  who=""
  ((${#markers[@]} > 1)) && who="$marker "
  if [[ -z "$opinion" ]]; then
    refuse "no Reviewer verdict ($marker)"
    continue
  fi
  verdict_commit=$(field Commit)
  verdict_kind=$(field Verdict)
  if [[ "$verdict_commit" == "$head" ]]; then
    [[ "$verdict_kind" == "approve" ]] || refuse "${who}verdict: $verdict_kind"
  elif [[ "$verdict_kind" != "approve" ]]; then
    refuse "${who}verdict is for another commit: $verdict_commit"
  elif [[ -z "$verdict_commit" ]]; then
    refuse "${who}verdict is for another commit: "
  elif ! is_sha "$verdict_commit"; then
    refuse "${who}verdict Commit is not a 40-character hexadecimal sha: $verdict_commit"
  elif carry_approve "$verdict_commit" "$head"; then
    # The approve is carried to the head: keep the line for the output.
    carried_lines+=("$carried_line${who:+ (${who% })}")
  else
    refuse "${who}verdict is for another commit: $verdict_commit${carry_why:+; $carry_why}"
  fi
done

# The window can expire or be turned off while the checks above run: when it is
# what clears the PR, read it again right before clearing, from closed, so a
# window that is no longer open refuses.
if ((${#reasons[@]} == 0)) && [[ -n "$command_cleared" || ${#released[@]} -gt 0 ]]; then
  if [[ -n "$command_file" ]]; then
    command_mode_read "$command_file"
  else
    command_state="unreadable"
  fi
  [[ "$command_state" == "open" ]] ||
    refuse "command mode closed while the gate ran: $command_state"
fi

if ((${#reasons[@]} > 0)); then
  echo "CALL THE HUMAN: PR $pr at $head"
  printf -- '- %s\n' "${reasons[@]}"
  exit 10
fi

if ((${#pending[@]} > 0)); then
  echo "WAITING FOR CI: PR $pr at $head"
  printf -- '- %s\n' "${pending[@]}"
  exit 11
fi

if [[ -n "$command_label" ]]; then
  echo "COMMAND MODE: $command_label cleared only because the command-mode window is open until $command_until"
fi
if ((${#released[@]} > 0)); then
  mapfile -t released < <(printf '%s\n' "${released[@]}" | sort -u)
  echo "COMMAND MODE: sensitive paths cleared only because the command-mode window is open until $command_until: $(printf '%s, ' "${released[@]}" | sed 's/, $//')"
fi
if ((${#carried_lines[@]} > 0)); then
  printf '%s\n' "${carried_lines[@]}"
fi
if [[ -n "${docs_spec:-}" ]]; then
  echo "DOCS: closes spec #$ticket, waiting for docs; only docs paths, no risk label needed"
fi
echo "FINDINGS POLICY: $findings_policy"
echo "CLEARED: PR $pr at $head"
echo "MERGE WITH: gh pr merge $pr --$method --match-head-commit $head"
