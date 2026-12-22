# word-editor

Our own `.docx` editor for the user's **iPad 3 (iOS 9.3.6, armv7, 1 GB, jailbroken)**. Native Objective-C, built with Theos on this Linux PC, installed over USB. No accounts, no network, no store.

## Read in this order

1. This file.
2. `PLAN.md`: **the single source of truth**. Section 2 = status, 4 = decisions (D1-D14), 6 = architecture, 8 = phases and tasks.
3. `../IPAD3-BUILD-CONTEXT.md`: before building or installing anything.
4. Only if needed: `ANALYSIS.md` (what Word 2.0.2 and 2.89 contain), `CONTEXT.md` (older notes on WordCraft, partly outdated).

## Where we are (Dec 22 2026)

Planning done. **No app code, no git repo yet.** Next: **Phase 0** (setup, then a typing speed test on the iPad that chooses plan A, B or C).

## The design in five lines

- Never rewrite `document.xml` as a whole. Index the byte range of each block, regenerate **only changed paragraphs**, splice them into the original bytes (tested with a prototype).
- Other zip parts are copied still compressed. Verify the new file, then swap it in. The original import is always kept.
- What we don't understand is an **atom** (inside a paragraph) or a **locked block**: visible, not editable, saved unchanged.
- `src/Core/` = all logic, Foundation + zlib only, tested on the PC. `src/UI/` = thin screens on `UITextView`.
- Reflowing view first. Pages, PDF and tables come after version 1.0 (Phase 6).

## Rules

- Test first, smallest change, commit per task. Core code follows the host limits in PLAN section 11 (no blocks, no `@(n)`, no subscripts).
- New classes: prefix `WE`. Files copied from Vidya (`../reader-ipad3`) keep `RD`. Do not edit Vidya itself.
- Never copy or decompile Word's code, art or text. Never commit `samples/` or any `.ipa`.
- The user opens the app on the iPad and reports. Always separate "tested on the PC" from "seen on the iPad".
- The user runs `sudo`. Push only when asked.
- At the end of a session, update PLAN section 2 and "Where we are" above. A changed decision gets a new D-number with its reason.
