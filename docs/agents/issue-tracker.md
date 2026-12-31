# GitHub Issues

Publish specs and tickets as issues in [achvanov7/DrakeVPN](https://github.com/achvanov7/DrakeVPN/issues). Run `gh repo view --json nameWithOwner` before the first write in a session. If the target differs, confirm it with the user before writing.

## Working with issues

- Create an issue with `gh issue create --title "…" --body-file -` and supply the Markdown body on standard input.
- Read a ticket with `gh issue view <number> --json number,title,body,labels,comments`. Find open tickets with `gh issue list --state open` and filter by `--label` as needed.
- Link a ticket to its parent with `gh issue create --parent <parent>` or `gh issue edit <child> --parent <parent>`. If sub-issues are unavailable, put `Part of #<parent>` at the top of the ticket.
- Record dependencies with `--blocked-by <numbers>` on creation or `gh issue edit <child> --add-blocked-by <blocker>`. Check open blockers with `gh issue view <child> --json blockedBy --jq '[.blockedBy[] | select(.state == "OPEN")] | length'`. If dependencies are unavailable, use a `Blocked by: #12, #13` line and check each issue.
- Change [triage labels](triage-labels.md) with `gh issue edit <number> --remove-label <old> --add-label <new>`. Omit the removal for an unlabeled issue.
- Comment with `gh issue comment <number> --body "…"`. Post the resolution before running `gh issue close <number>`.

**PRs as a request surface: no.** Keep external pull requests out of the issue triage queue.

## Wayfinder

Create a parent issue labeled `wayfinder:map` with sections for Notes, Decisions so far and Fog. Label child issues by type using `wayfinder:research`, `wayfinder:prototype`, `wayfinder:grilling` or `wayfinder:task`. If sub-issues are unavailable, keep an ordered task list in the map.

Choose the first open, unassigned child in map order with no open blockers. Claim it with `gh issue edit <number> --add-assignee @me` before starting. Post the answer as a comment, close the child and add a summary and link under Decisions so far in the map.
