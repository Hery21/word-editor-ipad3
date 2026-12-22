# Phase 1: Safe file core

Details: `PLAN.md`, section 8, Phase 1. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Started on branch `wip/phase-1`, written on Windows. 1.2 and 1.3 wait for Vidya's `RDZipArchive` files. Tasks 1.1 and 1.4 are built and tested in the assistant's sandbox only, **not yet with `make check` on the Linux PC**. Phase 0 is not needed first: this phase does not depend on the speed test.

## Tasks

- [~] **1.1** `WEXMLScanner`. *Missing: `make check` on the Linux PC*
- [ ] **1.2** Raw bytes from `RDZipArchive`
- [ ] **1.3** `WEPackage`
- [~] **1.4** `WEBlockIndex`. *Missing: `make check` on the Linux PC*
- [ ] **1.5** Zip writer
- [ ] **1.6** `WEBodyWriter` and `WESaver`
- [ ] **1.7** `wecheck` tool
- [ ] **1.8** Failure tests

## Done when

- [ ] Save without edits keeps every part identical
- [ ] One edit changes one block
- [ ] Every failure test leaves the original intact
- [ ] LibreOffice opens the results
- [ ] The owner opens a few in real Word

## Log

Newest first.

- **Dec 22 2026:** 1.4 `WEBlockIndex` (commits 1ff47383c, ed4c8c52f): every child of the body with its byte range and kind (paragraph, table, section, marker, other); refuses damaged parts, and marks Strict, unusual prefixes and missing bodies so the file can be opened read-only. 8 tests. Checked in the assistant's sandbox only: tests pass with address and undefined-behaviour checks, no memory left allocated, 16 of 16 deliberate breakages caught, compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, `make format-check`.
- **Dec 22 2026:** 1.1 `WEXMLScanner` (commits 793cbed53, 895d47a63): plain C scanner with byte positions, 20 tests. Checked in the assistant's sandbox only: the tests pass (gcc with address and undefined-behaviour checks), positions match Python's expat on 400 random documents, it refuses nothing expat accepts among 1,500 damaged ones, 15 of 15 deliberate breakages are caught, and it compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, and `make format-check` (formatted with clang-format 23; the Theos one may differ).
