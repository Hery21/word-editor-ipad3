# Phase 6: Hardening, version 1.0

Details: `PLAN.md`, section 8, Phase 6. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

6.1 done. 6.3, 6.5, 6.6 and 6.7 started. 6.4 and the larger-text half of 6.5 written, waiting for Linux and the iPad. The rest needs the app in use: walk [docs/device-checklist.md](../docs/device-checklist.md).

## Tasks

- [x] **6.1** Core tests on the iPad (Dec 22 2026: 168 tests, 0 failed)
- [~] **6.2** One-hour memory test. *The app logs its memory (memory.txt); the hour itself waits for the owner*
- [~] **6.3** Documents from other programs. *LibreOffice-made files done; files from real Word and Google Docs still wanted*
- [~] **6.4** Speed work where needed. *List labels kept per paragraph; not yet built on Linux or timed on the iPad*
- [~] **6.5** Accessibility and orientations. *Spoken names for the symbol buttons; bars and lists follow the iPad text size (the document keeps its own); none of it yet tried on the iPad; rotation not yet tried*
- [~] **6.6** Device checklist. *Written (docs/device-checklist.md); walking it together waits for the owner*
- [~] **6.7** User guide, handoff, `v1.0` tag. *Guide written (docs/user-guide.md); handoff drafted (docs/handoff.md); the tag waits for version 1.0*

## Done when

- [ ] A week of normal use without a lost or damaged document

## Log

Newest first.

- **Dec 23 2026:** 6.2 in part: `WEMemoryLog` writes memory in use and its peak every 30 seconds, on memory warnings and on going to the background, to `/var/mobile/Media/WordEditor/memory.txt` and the log (`WE mem`). It runs whenever the app is in front, not only with a document open. 6.7 in part: `docs/handoff.md` drafted. Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** Fix to 6.4: `WEListLabels.m` called release and `[super dealloc]`, which the app build (`-fobjc-arc`) refuses. Taken out. Still **not built on Linux**.

- **Dec 23 2026:** 6.4 in part: `WEListLabels` (Core) keeps whether each paragraph object is in a list, so Return or Backspace in a list works out only the changed paragraphs; counting still runs over the whole document. 6.5 in part: the formatting bar, find bar, documents, headings and versions lists follow the iPad text size; bars stay 44 points high, so their text stops growing at 24 points. Written on Windows; **not yet built or checked on Linux**, not yet tried on the iPad.

- **Dec 23 2026:** 6.1 ticked from the iPad run of Dec 22 (168 tests, 0 failed). 6.6: docs/device-checklist.md gathers every check by hand, with what was already seen. 6.5 in part: VoiceOver names for the B, I, U, S, superscript, subscript and find-bar arrow buttons. Written on Windows; **not yet built or checked on Linux**, not yet heard on the iPad.
- **Dec 23 2026:** 6.3 in part: documents made by LibreOffice with a table (merged cell), footnote, endnote, comment, tracked insertion, contents list, fields, bookmark, link, text box, lists and several scripts, in both its Word export formats, and a plain text conversion. `wecheck` passes on all; rebuilt copies look identical in LibreOffice. 6.7: the user guide.
