# Phase 1: Safe file core

Details: `PLAN.md`, section 8, Phase 1. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Started on branch `wip/phase-1`, written on Windows. 1.5, the zip writer, is next. Tasks 1.1 to 1.4 are built and tested in the assistant's sandbox only, **not yet with `make check` on the Linux PC**. What the Linux PC must check: [linux-agent-checklist.md](linux-agent-checklist.md). Phase 0 is not needed first: this phase does not depend on the speed test.

## Tasks

- [~] **1.1** `WEXMLScanner`. *Missing: `make check` on the Linux PC*
- [~] **1.2** Raw bytes from `RDZipArchive`. *Missing: `make check` on the Linux PC*
- [~] **1.3** `WEPackage`. *Missing: `make check` on the Linux PC*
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

- **Dec 22 2026:** 1.3 `WEPackage` (commits 2ec4f860e, 0bed17762): `WEPackageCheck`, plain C, finds the main document through `_rels/.rels`, checks the content types, relationships, relationship ids and settings, and decides refuse (old or encrypted, not a zip, damaged with the part named, no or several main documents, not a Word document, out of memory), read only (signed, macros, template, protection, write protection, Strict, unusual prefix) or edit, 19 tests; `WEPackageZip` runs it on a zip in memory, 6 tests. Checked in the assistant's sandbox only: the C tests pass with gcc, AddressSanitizer and UBSan, against **reconstructed** copies of 1.1 and 1.4; failing each allocation in turn always refuses cleanly with nothing leaked; 29 of 29 mutations caught; clang-format 23 clean. **Not run:** anything against the committed 1.1 and 1.4, the Objective-C tests, the iPad build. Provisional defaults and the Linux steps: [linux-agent-checklist.md](linux-agent-checklist.md).
- **Dec 22 2026:** 1.2 (commits 888cb8606, f95b2cbfd; the copy and zlib commits are from plan 03): Vidya's `RDZipArchive`, `RDZipBuilder` and their 20 tests copied unchanged; the app now links zlib; new `rawDataForEntry:info:error:` gives an entry's stored bytes with its method, flags, checksum, sizes, time and date, with the same checks as reading but no inflating, 5 tests. Checked in the assistant's sandbox only: compiles against a stand-in Foundation (host style and ARC), the tests' byte offsets and expected errors hold on a Python model of the zip, clang-format 23 is clean. **Not run:** any of these Objective-C tests, which need GNUstep.
- **Dec 22 2026:** 1.4 `WEBlockIndex` (commits 1ff47383c, ed4c8c52f): every child of the body with its byte range and kind (paragraph, table, section, marker, other); refuses damaged parts, and marks Strict, unusual prefixes and missing bodies so the file can be opened read-only. 8 tests. Checked in the assistant's sandbox only: tests pass with address and undefined-behaviour checks, no memory left allocated, 16 of 16 deliberate breakages caught, compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, `make format-check`.
- **Dec 22 2026:** 1.1 `WEXMLScanner` (commits 793cbed53, 895d47a63): plain C scanner with byte positions, 20 tests. Checked in the assistant's sandbox only: the tests pass (gcc with address and undefined-behaviour checks), positions match Python's expat on 400 random documents, it refuses nothing expat accepts among 1,500 damaged ones, 15 of 15 deliberate breakages are caught, and it compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, and `make format-check` (formatted with clang-format 23; the Theos one may differ).
