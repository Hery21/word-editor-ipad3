# word-editor

Our own `.docx` editor for the user's **iPad 3 (iOS 9.3.6, armv7, 1 GB, jailbroken)**. Native Objective-C, built with Theos on this Linux PC, installed over USB. No accounts, no network, no store.

## Read in this order

1. This file.
2. `PROGRESS.md`: **where we are**. Then only the current phase's file in `progress/`.
3. `PLAN.md`: what we build and why. Section 4 = decisions (D1-D21), 6 = architecture, 8 = phases and tasks.
4. `../IPAD3-BUILD-CONTEXT.md`: before building or installing anything (only on the owner's PC).
5. For what the app does from a person's side: `docs/user-guide.md`.
6. Only if needed: `ANALYSIS.md` (what Word 2.0.2 and 2.89 contain), `docs/word-reference.md` (the detailed readings: commands per phase, toolbar sizes, class names), `CONTEXT.md` (older notes on WordCraft, partly outdated).

## Commands

`export THEOS=~/theos` first.

- `make check`: format, Core tests on the PC, iPad build. `make test-core`, `make format`.
- `./pull-docs.sh`: fetch what "Send to PC" left (into `samples/from-ipad/`).
- `./push-doc.sh file.docx`: send a document to the app over USB.
- `./deploy.sh`: build and install over USB. `DEVICE_TESTS=1 ./deploy.sh` installs a build that runs the Core tests on the iPad.
- `make wecheck`, then `tests/build/wecheck -o samples/check-in-word file.docx`: save real documents every way and report what differs.
- `python3 -I tools/mutate.py <file> "<label>" "<old>" "<new>"`: break a guard, see if a test notices.
- Log: `idevicesyslog --syslog-relay -m 'WE '`.
- `tools/commit.sh "feat: ..." files...`: commit if format and tests pass (`RED=1` for a failing test). Types: `feat fix refactor test build docs`.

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
- At the end of a session, update `PROGRESS.md` and the current phase's file. A changed decision gets a new D-number with its reason.
