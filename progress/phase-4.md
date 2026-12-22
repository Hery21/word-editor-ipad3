# Phase 4: Text editing

Details: `PLAN.md`, section 8, Phase 4. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Built and installed (branch `wip/phase-4`). The self test on the iPad passes; **the owner has not used it by hand yet**.

## Tasks

- [~] **4.1** Edit and Done, typing. *Missing: tried by the owner*
- [~] **4.2** Enter and Backspace. *Missing: tried by the owner*
- [~] **4.3** Locked areas. *Missing: tried by the owner*
- [~] **4.4** Undo and redo. *Missing: tried by the owner*
- [~] **4.5** Copy and paste. *Missing: tried by the owner*
- [~] **4.6** Autosave. *Missing: tried by the owner*
- [~] **4.7** Versions screen. *Missing: tried by the owner*
- [~] **4.8** Getting files out. *Missing: tried by the owner*
- [~] **4.9** Spelling, find and replace. *Missing: tried by the owner*

## Done when

- [ ] An hour of real use loses nothing
- [ ] Killing the app loses at most 15 seconds
- [ ] Files open in LibreOffice and real Word

## Log

Newest first.

- **Dec 23 2026:** self test after those fixes: 33 of 33. A simulated first tap left the screen at 84442 with the cursor 192 points below the top, where it was aimed. Keeping typed text after closing the app is for the owner to confirm.
- **Dec 23 2026:** owner: the last typed text was still lost, and the first tap after **Edit** jumped to the first page. Causes: the self test turned saving off and never back on, so nothing typed in that session was written; bringing up the keyboard scrolled to the old cursor. Changed: saving is turned back on; every change also goes at once to `recovery.plist`, applied on the next open (`WERecovery`, D21); the cursor is put where the finger is and the screen held. To be confirmed by the owner.
- **Dec 23 2026:** self test after the fixes: 33 of 33, a save takes 1.3 s (from 2.3 s), Edit left the screen where it was (84442 before and after). Keeping changes after closing the app is for the owner to confirm.
- **Dec 23 2026:** owner: editing works, but changes were kept only after going back to the list, and **Edit** jumped to the first page. Causes: a save took 2.3 s and closing the app cut it off; Edit put the cursor at the start. Changed: untouched paragraphs are skipped, saving starts 1 s after typing stops (at most every 5 s), and leaving the app waits for the save; a dot in the title means not yet saved; Edit keeps the place and waits for a tap. To be confirmed by the owner. (PLAN 4.6 said 2 s and 15 s.)
- **Dec 23 2026:** second self test, 33 of 33: Return and joining 25 to 35 ms (from about 270 ms), undoing 29 steps 3.3 s (from 8.4 s). **Inside a list they are still about 0.5 s**, because the numbers are counted again; to improve if felt.
- **Dec 23 2026:** 4.1 to 4.9 built. `WEEditor` and `WETextMap` (Core, tested): the paragraphs are the truth and the screen mirrors them (D20). Self test on the iPad 3 with the 1,485-block document: 33 of 33 steps pass, typing 16 to 40 ms, Return and joining about 270 ms (then changed to skip needless list recounting), undoing or redoing 29 steps 8 s, saving 2.3 s. The saved copy opens in LibreOffice and passes `wecheck`; it differs from the original only by the test's typing and the list numbers that moved.

## Differences from the plan, and known limits

- Locked blocks cannot be deleted at all (the plan allows it after a confirmation).
- "Replace All" is one undo step for each replacement.
- Text copied in the app keeps its formatting; markers and section breaks stay behind.
- A text box or a field shows as a picture of its words, so searching does not find them.
