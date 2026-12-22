# Phase 0: Setup and speed test

Details: `PLAN.md`, section 8, Phase 0. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Everything that can be done on the PC is done. The speed test app ("Word Editor") is **installed on the iPad but has never been opened**, so there are no measurements yet.

## Tasks

- [x] **0.1** Repo, build files, icon
- [~] **0.2** Tests pass on the PC, app installs. *Missing: seen opening on the iPad*
- [~] **0.3** Speed test app built. *Missing: the measurements*
- [~] **0.4** Our own undo, tested on the PC. *Missing: autocorrect, dictation, other keyboards, paste and bold on the iPad*
- [ ] **0.5** Record the results and choose A, B or C

## What the owner does

1. Plug in the iPad. Open **Word Editor**. If it closes at once, run Carbon again.
2. Wait until the top line says "Done. Now type by hand".
3. Tap in the middle of the text and type for a minute, with some typos. Try dictation or another keyboard if you use one.
4. Select a word, tap **Bold**, then **Undo** and **Redo**.
5. Tap **Check undo**. It should say PASS twice.
6. Say how the typing felt.

## What the next session does

1. `afcclient get /WordEditor/speed-test.txt speed-test.txt` (iPad plugged in and unlocked).
2. Fill in the table below and choose A, B or C.
3. If the app crashed: `idevicecrashreport -e -k <folder>`.

## Results

| Measure | Target | 300 paragraphs, lazy | 1,484, lazy | 1,484, full |
|---|---|---|---|---|
| First text | under 3 s | | | |
| Key press, start (p95) | under 50 ms | | | |
| Key press, middle (p95) | under 50 ms | | | |
| Key press, end (p95) | under 50 ms | | | |
| Longest freeze | under 250 ms | | | |
| Memory | under 200 MB | | | |
| Undo all, redo all | PASS | | | |

"Lazy" lays out only the text near the screen, "full" lays out everything. Times cover the main thread only, not the graphics chip.

**By hand:** not done. **Choice:** none yet.

## Code from this phase

| File | Keep? |
|---|---|
| `src/Core/WEUndoLog` | Yes: undo grouped by word |
| `src/UI/WETextStorage`, `WETextView` | Yes: record undo, replace Apple's |
| `src/Core/WESampleText`, `WETimings`, `src/UI/WESpeedTestViewController` | No: delete in Phase 3 |

## Log

Newest first.

- **Dec 22 2026:** Repo, test runner, undo log (19 tests), text view and speed test app built. Installed on the iPad. Not opened: the owner had no access to it. LibreOffice and the free fonts are installed on the PC.
