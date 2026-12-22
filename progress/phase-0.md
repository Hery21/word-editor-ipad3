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
| First text (build + show) | under 3 s | 0.6 s | 0.6 s | 2.2 s |
| Key press, start (p95 / median) | under 50 ms | 51 / 14 | **58** / 20 | - |
| Key press, middle (p95 / median) | under 50 ms | 18 / 8 | 25 / 17 | - |
| Key press, end (p95 / median) | under 50 ms | 35 / 6 | 42 / 14 | - |
| Longest freeze | under 250 ms | 150 ms (jump to end) | 190 ms (jump to end) | **1.9 s** (show) |
| Memory | under 200 MB | not measured | not measured | not measured |
| Undo all, redo all | PASS | PASS, PASS | PASS, PASS | - |
| Scrolling, frame time p95 | 17 ms is smooth | 17 ms | 17 ms (one of 67) | - |

The full-layout run was cut off: the test build was installed over the app while it ran. The memory figures it reported (5 to 15 MB) are too small to be right on iOS 9, so memory is not measured.

"Lazy" lays out only the text near the screen, "full" lays out everything. Times cover the main thread only, not the graphics chip.

**By hand:** not done. **Choice:** none yet. The automatic numbers point to **A with lazy layout**: only the first keys of a long document are a little over target. The owner should feel the typing before it is settled.

## Code from this phase

| File | Keep? |
|---|---|
| `src/Core/WEUndoLog` | Yes: undo grouped by word |
| `src/UI/WETextStorage`, `WETextView` | Yes: record undo, replace Apple's |
| `src/Core/WESampleText`, `WETimings`, `src/UI/WESpeedTestViewController` | No: delete in Phase 3 |

## Log

Newest first.

- **Dec 22 2026:** first measurements from the iPad (table above). `deploy.sh` now picks the iPad 3 when an iPhone is also plugged in.
- **Dec 22 2026:** Repo, test runner, undo log (19 tests), text view and speed test app built. Installed on the iPad. Not opened: the owner had no access to it. LibreOffice and the free fonts are installed on the PC.
