# Bug-Fixing Standards (Wings of the Brotherhood)

Permanent workflow rules for fixing playtest bugs:

1. **Fix the Root Cause & Entire Class of Bug:** Always diagnose and fix the underlying system/root cause—never patch only the single reported spot or instance, because most bugs recur across multiple regions, scenes, or code paths.
2. **Prevent Recurrence Every Way Possible:** Guard all entry points, edge cases, state transitions, and shared helpers so the bug cannot recur through alternate paths (e.g., `[F1]` warps, retries, cutscenes, save/load, seamless district swaps), and add targeted automated regression checks where practical.
3. **Handle Side Bugs Proactively:**
   - **Small side bugs** discovered while fixing the active bug: fix them right away and report them clearly in the final summary.
   - **Large / risky side bugs** discovered along the way: report them to the user first before expanding scope.
4. **Token & Quality Efficiency:** Choose direct execution vs. subagents strictly by whichever delivers the highest quality with the fewest wasted tokens. Always use `tools/bug_log.py` to query filtered bugs, renumber cleanly, and archive resolved bugs with short fix notes + commit hash instead of reading or hand-editing `docs/PLAYTHROUGH_BUG_LOG.md` whole.
5. **Prioritize Biggest Independent Bugs First:** Tackle the highest-severity / highest-impact bugs first (`BLOCKER` → `MAJOR` → `MINOR` → `POLISH`) that do not depend on or interfere with other pending fixes.
