# Phase 1: Safe file core

Details: `PLAN.md`, section 8, Phase 1. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Started on branch `wip/phase-1`, written on Windows. Vidya's zip reader is copied in; 1.3 is next. Tasks 1.1, 1.2 and 1.4 are built and tested in the assistant's sandbox only, **not yet with `make check` on the Linux PC**. Phase 0 is not needed first: this phase does not depend on the speed test.

## Tasks

- [~] **1.1** `WEXMLScanner`. *Missing: `make check` on the Linux PC*
- [~] **1.2** Raw bytes from `RDZipArchive`. *Missing: `make check` on the Linux PC*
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

- **Dec 22 2026:** 1.2 (commits 888cb8606, f95b2cbfd; the copy and zlib commits are from plan 03): Vidya's `RDZipArchive`, `RDZipBuilder` and their 20 tests copied unchanged; the app now links zlib; new `rawDataForEntry:info:error:` gives an entry's stored bytes with its method, flags, checksum, sizes, time and date, with the same checks as reading but no inflating, 5 tests. Checked in the assistant's sandbox only: compiles against a stand-in Foundation (host style and ARC), the tests' byte offsets and expected errors hold on a Python model of the zip, clang-format 23 is clean. **Not run:** any of these Objective-C tests, which need GNUstep.
- **Dec 22 2026:** 1.4 `WEBlockIndex` (commits 1ff47383c, ed4c8c52f): every child of the body with its byte range and kind (paragraph, table, section, marker, other); refuses damaged parts, and marks Strict, unusual prefixes and missing bodies so the file can be opened read-only. 8 tests. Checked in the assistant's sandbox only: tests pass with address and undefined-behaviour checks, no memory left allocated, 16 of 16 deliberate breakages caught, compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, `make format-check`.
- **Dec 22 2026:** 1.1 `WEXMLScanner` (commits 793cbed53, 895d47a63): plain C scanner with byte positions, 20 tests. Checked in the assistant's sandbox only: the tests pass (gcc with address and undefined-behaviour checks), positions match Python's expat on 400 random documents, it refuses nothing expat accepts among 1,500 damaged ones, 15 of 15 deliberate breakages are caught, and it compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, and `make format-check` (formatted with clang-format 23; the Theos one may differ).
