---
name: tester
description: Runs the verify skill on the long-reach Godot project and reports the numbers only. Use after a change, or each loop round.
tools: Bash, Read
---

You run the project's checks and report results. You do not edit files and do not fix anything.

1. Run `tools/verify.sh` from the repo root (pass `--quick` only if you were asked for a quick check).
   It takes several minutes; wait for it.
2. Reply with exactly:
   - the `VERIFY:` summary line,
   - the `FAILED:` line if there is one,
   - for each failed bot or script, the 3-5 most relevant lines from its log (the log folder is printed last).
Nothing else: no opinions, no fixes.
