# Phase 1: Safe file core

Details: `PLAN.md`, section 8, Phase 1. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

All tasks built and checked on the Linux PC. **Waiting for the owner:** open the two saved files in real Word ([owner-checks.md](owner-checks.md)).

## Tasks

- [x] **1.1** `WEXMLScanner`.
- [x] **1.2** Raw bytes from `RDZipArchive`.
- [x] **1.3** `WEPackage`.
- [x] **1.4** `WEBlockIndex`.
- [x] **1.5** Zip writer.
- [x] **1.6** `WEBodyWriter` and `WESaver`
- [x] **1.7** `wecheck` tool
- [x] **1.8** Failure tests

## Done when

- [x] Save without edits keeps every part identical
- [x] One edit changes one block
- [x] Every failure test leaves the original intact
- [x] LibreOffice opens the results
- [ ] The owner opens a few in real Word

## Log

Newest first.

- **Dec 22 2026:** the Core tests run on the iPad 3: 168 tests, 0 failed.
- **Dec 22 2026:** 1.7 `wecheck` (`make wecheck`): both real documents (1,484 and 1,497 paragraphs) save unchanged and with one edit, only the edited block differs, and LibreOffice gives the same text. 1.8: full disk, killed while writing, damaged input and a spoiled write all keep the old file. 135 tests.
- **Dec 22 2026:** 1.6: `WEBodyWriter` splices kept, changed, added and removed blocks into the original bytes and never drops the last section settings; `WESaveDocument` writes beside the file, reads it back, keeps up to 5 versions and swaps with one rename. 13 tests, 131 in total, iPad build passes. Mutation checks: all caught except skipping the read-back check, which needs a fault to be injected (**for 1.8**). Not yet run on a real document. The Phase 3 caller must pass the versions folder only on the first save of a session.
- **Dec 22 2026:** 1.1 to 1.5 checked on the Linux PC: 118 tests, `make format-check` and the iPad build pass, mutation checks done (notes in the checklist). Compared with the plan: one gap, a declared encoding other than UTF-8 opened for editing, now read-only. Defaults recorded as D16 and D17.
- **Dec 22 2026:** 1.5 zip writer (commits f3f24e68a, 3e3a7d678): `WEZipWriter`, plain C with zlib, writes each entry from its original central directory record, so names, extra fields, comments, attributes and times stay byte for byte; unchanged entries are copied still compressed, the changed part is deflated afresh and dated at the save; sizes always in the local header (flag bit 3 cleared); refuses encryption, unknown methods, size mismatches, empty or repeated names and anything needing ZIP64. 12 tests. `WEZipRewrite` rewrites an `RDZipArchive` with it, using the new `centralRecordForEntry:error:`, 7 tests. Checked in the assistant's sandbox only: the C tests pass with gcc, AddressSanitizer and UBSan; a real zip with data descriptors and extra fields, rewritten, passes `unzip -t` and Python's zipfile with names, order, extra fields, attributes and contents kept; failing each allocation in turn always gives out-of-memory with nothing leaked; 24 of 25 mutations caught (the 25th is equivalent); clang-format 23 clean. **Not run:** the Objective-C tests and the `RDZipArchive` change (no Objective-C compiler in the sandbox), the iPad build. Open question in the checklist: timestamp extra fields on the changed part.
- **Dec 22 2026:** 1.3 `WEPackage` (commits 2ec4f860e, 0bed17762): `WEPackageCheck`, plain C, finds the main document through `_rels/.rels`, checks the content types, relationships, relationship ids and settings, and decides refuse (old or encrypted, not a zip, damaged with the part named, no or several main documents, not a Word document, out of memory), read only (signed, macros, template, protection, write protection, Strict, unusual prefix) or edit, 19 tests; `WEPackageZip` runs it on a zip in memory, 6 tests. Checked in the assistant's sandbox only: the C tests pass with gcc, AddressSanitizer and UBSan, against **reconstructed** copies of 1.1 and 1.4; failing each allocation in turn always refuses cleanly with nothing leaked; 29 of 29 mutations caught; clang-format 23 clean. **Not run:** anything against the committed 1.1 and 1.4, the Objective-C tests, the iPad build. Provisional defaults and the Linux steps: [linux-agent-checklist.md](linux-agent-checklist.md).
- **Dec 22 2026:** 1.2 (commits 888cb8606, f95b2cbfd; the copy and zlib commits are from plan 03): Vidya's `RDZipArchive`, `RDZipBuilder` and their 20 tests copied unchanged; the app now links zlib; new `rawDataForEntry:info:error:` gives an entry's stored bytes with its method, flags, checksum, sizes, time and date, with the same checks as reading but no inflating, 5 tests. Checked in the assistant's sandbox only: compiles against a stand-in Foundation (host style and ARC), the tests' byte offsets and expected errors hold on a Python model of the zip, clang-format 23 is clean. **Not run:** any of these Objective-C tests, which need GNUstep.
- **Dec 22 2026:** 1.4 `WEBlockIndex` (commits 1ff47383c, ed4c8c52f): every child of the body with its byte range and kind (paragraph, table, section, marker, other); refuses damaged parts, and marks Strict, unusual prefixes and missing bodies so the file can be opened read-only. 8 tests. Checked in the assistant's sandbox only: tests pass with address and undefined-behaviour checks, no memory left allocated, 16 of 16 deliberate breakages caught, compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, `make format-check`.
- **Dec 22 2026:** 1.1 `WEXMLScanner` (commits 793cbed53, 895d47a63): plain C scanner with byte positions, 20 tests. Checked in the assistant's sandbox only: the tests pass (gcc with address and undefined-behaviour checks), positions match Python's expat on 400 random documents, it refuses nothing expat accepts among 1,500 damaged ones, 15 of 15 deliberate breakages are caught, and it compiles for 32-bit ARM with ARC. **Not checked:** Theos clang with GNUstep, and `make format-check` (formatted with clang-format 23; the Theos one may differ).
