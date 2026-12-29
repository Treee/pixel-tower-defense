---
name: backlog
description: Run Pixel Tower Defense's backlog on GitHub (issues, milestones and the project board) with the gh CLI, so the user does no admin. Use when the user says "add to backlog", "what's next", "wrap up", "plan the next milestone", reports a bug or idea to keep for later, asks about the board or an issue, and when starting or finishing any piece of work.
---

# Backlog

The user finds the admin side hard: do it for them. They talk normally; you keep the board right and report in one or two lines. Never ask them to fill in fields.

- **Repo** `Treee/pixel-tower-defense` is **public**, so issues are too: no personal details, private paths, tokens or raw logs in them.
- **Board** https://github.com/users/Treee/projects/3 (number 3, owner `Treee`, private). Fields: **Status** (Backlog, Next, In progress, Needs your input, To test, Done) and **Area** (Balance, Bot, Design, Grid, Horde, Overlays, Roster, Scale, Turrets, UI, Visuals, World).
- **Milestones** are goals that can be seen in play. They end when the goal is met, never on a date.

## Rules
- One card In progress at a time.
- **To test holds at most 5 cards.** Over 5: test before building anything new, unless the user asks for something else.
- No points or time estimates. A card that won't fit in one session gets split.
- An issue says what and why in a few lines, then **Done when** as checkboxes. Test issues mark each check **Claude** or **By hand**.
- What the user asked for (creating, editing, moving, closing issues) needs no second confirmation. Ask before deleting an issue or closing one as not planned.

## Working on your own
The user wants cards carried through without a prompt at each step. Once they've started you on work, go from card to merge, then take the next one, without asking.
- **Next card:** the order under "What's next?". Take build work only from Next: the user fills that column, so don't pull cards out of Backlog yourself.
- **Stop and say why** when: Next is empty (suggest 2-3 Backlog cards to move there); the card needs a design decision (move it to Needs your input with the question in a comment, then take the next card); To test is over 5 and only **By hand** checks are left; the same check keeps failing after real attempts to fix it; or the context nears 150k tokens (say it's time to `/clear`, and which card is next).
- **Still the user's call:** design and balance decisions, deleting issues, and changing repo settings or branch rules.

## From card to merge
Branch and release rules are in CLAUDE.md ("Branches and releases"). For each card:
1. **Start:** card to In progress; new branch from an up-to-date `main`: `feature/`, `fix/`, `docs/`, `test/` or `ci/` plus a short name.
2. **Commit:** one commit per card where possible. The subject says what changed and ends with the issue number, `Add the milestone ladder (#54)`; the body says why in a few lines. Stage only files that belong to the card.
3. **Check locally:** GUT, plus the scenario tests when behavior changed. CI runs only GUT, so scenario failures are yours to catch: a new one blocks the pull request, because `main` goes to testers every night. Update `NEXT.md` and the docs on the same branch.
4. **Pull request:** what changed for the player, what was tested and what wasn't. `Closes #54` when every check on the issue is done; `Part of #54` when it still goes to To test, so merging doesn't close it.
5. **Merge:** switch on auto-merge; GitHub merges once "Unit tests" passes. If it fails, fix it on the branch. Never go around the check.
6. **Clean up:** once it's merged, update `main`, delete the local branch, update the board. GitHub deletes the remote branch.

## What the user says
- **"Add to backlog: ..."** Search open issues first; add to a matching one, else create it, put it on the board as Backlog with an Area. Reply with the number and title. Don't start on it.
- **"What's next?"** Read the board. Order: the In progress card; To test while it holds more than 5; then Next, top to bottom. Name the card, say what done looks like, and start on it ("Working on your own").
- **While building:** a new idea or bug that isn't part of the card becomes its own issue, not extra work now.
- **"Wrap up"**, and at every finished piece of work: tick the finished checks, comment the result in a line or two, move the card. Built but not fully checked → To test; every check done → close it. Then update the repo files (CLAUDE.md "End of session") and say it's a good point to `/clear`.
- **Testing:** do the **Claude** checks yourself (`playtest` skill or scenario tests). Give the user the **By hand** ones a few at a time: what to do, what to look for. A problem becomes a new issue and the check is still ticked.
- **"Plan the next milestone"** Ask for the goal (offer one or two), suggest 3-6 issues that reach it, split big ones, and after their yes create the milestone and move the cards to Next in order.
- **Milestone finished:** summarize what shipped, ask what felt good or bad, suggest cards to drop or change, close the milestone.

## Commands
In Git Bash, no leading slash on `gh api` paths. If `gh` isn't found: `export PATH="$PATH:/c/Program Files/GitHub CLI"`. Batch several into one call.

```bash
R=Treee/pixel-tower-defense
# The board, without Done
gh project item-list 3 --owner Treee --limit 200 --format json -q '.items[]|select(.status!="Done")|"#\(.content.number) [\(.status)] \(.area) | \(.title) | \(.milestone.title // "-")"'
# Look for an existing issue, read one
gh issue list -R $R --search "words" --state all
gh issue view 12 -R $R --comments
# New issue on the board (item-add prints nothing useful; the URL is the handle)
url=$(gh issue create -R $R --title "..." --body-file body.md)      # --milestone "..." if it belongs to one
gh project item-add 3 --owner Treee --url "$url"
gh project item-edit 3 --owner Treee --url "$url" --field Status --value "Backlog"
gh project item-edit 3 --owner Treee --url "$url" --field Area --value "Bot"
# Tick checks: write the body out, edit it, send it back
gh issue view 12 -R $R --json body -q .body > body.md; gh issue edit 12 -R $R --body-file body.md
# Finish: close, and set Done
gh issue close 12 -R $R --comment "..."; gh project item-edit 3 --owner Treee --url https://github.com/$R/issues/12 --field Status --value "Done"
# Pull request that merges itself when the tests pass (always a merge commit, so `git branch -d` works)
git push -u origin HEAD; gh pr create -R $R --base main --title "..." --body-file body.md
gh pr merge -R $R --auto --merge "$(git branch --show-current)"
# Wait for it (in the background), then clean up
gh pr checks 62 -R $R --watch; gh pr view 62 -R $R --json state,mergeStateStatus
git switch main && git pull --prune && git branch -d feature/name      # -d refuses unmerged work; never -D
# Milestones
gh api repos/$R/milestones -q '.[]|"\(.number) \(.title): \(.open_issues) open, \(.closed_issues) closed"'
gh api repos/$R/milestones -f title="..." -f description="Goal: ..."
gh api -X PATCH repos/$R/milestones/1 -f state=closed
```
Put `body.md` in the scratchpad, not in the repo.
