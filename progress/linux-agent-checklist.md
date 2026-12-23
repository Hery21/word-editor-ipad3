# Linux checks for the agent

Each plan written on Windows adds its items here. Everything below was written on Windows and tested only in the assistant's sandbox. Nothing counts as done until it passes here, on the Linux PC. Work top to bottom. Tick each box in this file as you go and commit it with the rest.

**Rule:** if a check fails, fix the code, not the test. Never weaken a test or a check to make it pass. If a test looks wrong, stop and ask the owner.

## 1. Setup

- [x] `export THEOS=~/theos`
- [x] `git switch wip/phase-1 && git pull`, then `git status` is clean
- [x] `node --version` is 18 or newer, `gnustep-config --variable=GNUSTEP_MAKEFILES` prints a path

## 2. Automatic checks: one plan

```bash
node .phase-runner/run.mjs .phase-runner/plans/99-linux-verify.plan.mjs
```

It runs `make format`, then `make format-check`, `make test-core` and `make` (the iPad build). It commits nothing. The report lands in `.phase-runner/reports/`.

- [x] The plan ended with `status: ok`
- [x] `make format` changed nothing, **or** `git diff` shows whitespace and line breaks only. If so, commit it: `git commit -am "refactor: apply clang-format from the Theos toolchain"`. The sandbox used clang-format 23; Theos may ship another version that wraps lines differently
- [x] The test summary says `0 failed`. Write the count here: **117** tests

### If it fails

To run the plan again after `make format` changed files, commit the formatting first (see above) or add `--allow-dirty`.

| Symptom | Likely cause | What to do |
|---|---|---|
| Compile errors in `WEPackageCheck.m` naming `WEXMLToken`, `WEXMLAttribute`, `WEXMLNextAttribute`, `WEXMLDecode` or a `WEBlockIndex` field | 1.3 was written against **reconstructed** copies of the scanner and block index, not the committed ones | Change `WEPackageCheck.m` to the real API. Do not change the scanner or block index for it |
| Most `package...` tests fail with refusal 3 (damaged) or 6 (not a Word document) | The real scanner counts depth differently (the sandbox copy gives the root depth 0, its children depth 1) | Fix `VisitChildren` in `WEPackageCheck.m` |
| `__bridge` refused in `WEPackageZip.m` | The cast is a no-op without ARC in clang; it should compile on both sides | Report the exact error to the owner before changing the approach |
| An `RDZipArchive` test fails | Plans 03 and 04 were never run before either | Compare with Vidya's copy (`../reader-ipad3`), which passes there |
| Any test crashes | A real bug | Run it alone under `gdb`; ask the owner if unsure |

## 3. Mutation checks

**Linux results, Dec 22 2026:** every guard is caught except as noted here.

- *Climbing above the package root* **survives the normal test run**: without the guard the resolver reads below its buffer and still refuses by luck. Under AddressSanitizer (gcc, temporary copy) the same input reports `stack-buffer-underflow`, so the test does reach the guard.
- *Central record bounds* survived, as expected.
- *New offset written* and *mismatched end tag* were rewritten so they compile (`Put32(c + 42, offset * 0);` and the `return Fail(...)` replaced by `{}`); both caught.

A guard is only tested if breaking it makes a test fail. For each line: `python3 -I tools/mutate.py <file> "<label>" "<old>" "<new>"`. Read what it prints: `caught by ...` or `CRASHED` is good; `SURVIVED` means no test noticed (the script still exits 0); `NOT APPLIED` means the text was not found once, so find the line again. Afterwards `git status` must be clean.

### 1.3 `WEPackageCheck` (exact text: from the assistant's sandbox, where all 29 of its mutations were caught)

- [x] Climbing above the package root: `if (o == 0) // above the package root` -> `if (0) // above the package root`
- [x] Backslash in a part name: `if (c == 0 || c == '\\' || n >= sizeof path - 1)` -> `if (c == 0 || n >= sizeof path - 1)`
- [x] Dangling relationship id: `resolved = 0;` -> `;`
- [x] Missing or repeated Id: `return visited == 1 && !f->badTarget && !f->badId ? 1 : -1;` -> `return 1;`
- [x] Wrong root element: `rootOK = !root || LocalNameIs(bytes, &t, root);` -> `rootOK = 1;`
- [x] VBA project in content types: `s->macroProject = 1;` -> `;`
- [x] Two main documents: `if (package->officeDocuments > 1)` -> `if (package->officeDocuments > 9)`
- [x] Enforced protection: `p->enforced = 1;` -> `;`
- [x] Write protection: `p->writeProtected = 1;` -> `;`
- [x] Refusal keeps no block index: `WEBlockIndexFree(&result->blocks);` (inside `Refuse`) -> remove the line

If clang-format rewrapped a line, use the new text.

### 1.5 `WEZipWriter` (exact text: 24 of its 25 sandbox mutations were caught; the 25th changed nothing a test could see)

- [x] Record signature: `if (length < CentralSize || U32(b) != 0x02014b50)` -> `if (length < CentralSize)`
- [x] Record length: `if (length != CentralSize + r->nameLength + r->extraLength + U16(b + 32))` -> `if (0)`
- [x] Repeated name: `if (n == r->nameLength && memcmp(other + CentralSize, b + CentralSize, n) == 0)` -> `if (memcmp(other + CentralSize, b + CentralSize, n) == 0)`
- [x] Entry limit: `if (w->count == MaxEntries)` -> `if (w->count > MaxEntries)`
- [x] Flag bit 3 cleared: `(uint16_t)(r.flags & ~8u)` -> `r.flags`
- [x] Encrypted copy refused: `(r.flags & 1) || (r.method != 0 && r.method != 8)` -> `(r.method != 0 && r.method != 8)`
- [x] Stored size checked: `if (storedLength != r.compressedSize ||` -> `if (0 &&`
- [x] New content keeps only the UTF-8 flag: `(uint16_t)(r.flags & 0x0800), 8,` -> `r.flags, 8,`
- [x] New offset written: `Put32(c + 42, offset);` -> remove the line
- [x] A failure is final: `writer->failure = status;` -> remove the line
- [x] RDZipArchive: in `centralRecordForEntry:error:`, `_data.length - entry->centralOffset < entry->centralLength` -> `0`. **Expected to survive**: no test can make a record run past the end, as the reader refuses such files first. Note the result; it is a second line of defence

### 1.1, 1.2, 1.4 (pick the lines in the committed code)

- [x] 1.1 `WEXMLScanner`: refusing a DOCTYPE, the depth limit, a mismatched end tag, a bad entity, text outside the root
- [x] 1.2 raw zip access: the local-header check shared with `readEntry`, the size check, the reported method and flags
- [x] 1.4 `WEBlockIndex`: Strict detection, the unusual-prefix check, the gap between blocks kept byte for byte, the end of `<w:body>`

## 4. Read through

- [x] `WEPackageZip.m`: the parts read for the check are kept in an array until it returns, so their bytes stay valid under ARC and without it
- [x] `WEZipRewrite.m`: every early return frees the writer, and the result takes over the writer's buffer (`freeWhenDone:YES`), so nothing leaks or is freed twice
- [x] `WEPackageCheck.m` and `WEZipWriter.m`: no `malloc` result is used unchecked (the sandbox failed every allocation in turn: each gave `WEPackageRefusalOutOfMemory`, nothing leaked)
- [x] Nothing in `src/Core/` breaks the Core rules in `PLAN.md` (no blocks, no `@(n)`, no subscripts, no `strong`/`weak`)

## 5. Provisional decisions to confirm with the owner

Confirmed Dec 22 2026: the owner asked the assistant to decide. Recorded as **D16** and **D17** in `PLAN.md` section 4.

- [x] A template (`.dotx`) opens read-only
- [x] `w:writeProtection` (a password to modify) opens read-only
- [x] A main document using a relationship id that does not exist is refused as damaged
- [x] A settings relationship whose part is missing is accepted (Word opens such files)
- [x] No file size limit until Phase 0 measures one
- [x] The rewritten zip: entries in their original order; unchanged ones keep their time, extra field and everything else; the changed part is deflated at the default level and dated at the save. Decided: the changed part keeps its extra field.

## 6. When everything above is ticked

- [x] In `progress/phase-1.md`, change `[~]` to `[x]` for 1.1 to 1.5, drop their *Missing: ...* notes, update "Where it stands", and add a log entry with the test count
- [x] In `PROGRESS.md`, update the phase 1 row (tasks done: 5 of 8)
- [x] Commit: `docs: record tasks 1.1 to 1.5 as checked on Linux`
- [ ] Still not covered: running the Core tests **on the iPad** (`PLAN.md` risk table), which needs the owner
## Plan 07: Phase 6 (6.1, 6.5 in part, 6.6). Written Dec 23 2026 on Windows, not built

- [ ] `make check` passes (format, Core tests, iPad build). Only `src/UI/WEFormatting.m` and `src/UI/WEFindBar.m` changed in code; `make format` may rewrap them
- [ ] Read through: `Spoken()` in `WEFormatting.m` uses `objectForKey:` and the titles match the ones passed to `add:` (B, I, U, S, x\u00B2, x\u2082)
- [ ] `docs/device-checklist.md`: every "seen" date matches `progress/owner-checks.md` and the phase files; nothing listed there is missing
- [ ] No Core change, so the Core tests need not be run on the iPad again
## Plan 08: Phase 6 (6.4 list labels, 6.5 text size). Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes. New files: `src/Core/WEListLabels.{h,m}`, `tests/core/WEListLabelsTests.m`, `src/UI/WEType.{h,m}`. If the Makefile or test runner lists files by name rather than by wildcard, add them, and say so in the commit
- [ ] The four `listLabels...` tests run and pass (check they appear in the test output; the count goes up by 4)
- [ ] `WEListLabels.m` is Core: ARC like the rest of Core (the app builds every `src/` file with `-fobjc-arc`; plan 09 took out the release calls plan 08 had), no UIKit. `tests/core/WEListLabelsTests.m` stays manual like the other tests (`-fno-objc-arc`)
- [ ] The test builds its `WEDocument` with `alloc init` and the setters, not from a zip. If `WEDocument` must not be made that way, change the fixture, not the class

Read through:
- [ ] `WEListLabels` relies on paragraphs never being changed in place once in a document or editor. Look for any place that changes one in place (`insertText:`, `setList:`, `splitAtIndex:` ... on a paragraph still in `_editor.paragraphs`); if there is one, the cache is wrong there
- [ ] `WEDocument.useParts:` replaces `styles` and `numbering` with new objects (the cache forgets only when one of them is a different object). If it changes them in place, add a way to forget
- [ ] `WETextBuilder.layoutFor:` and `WEListLabels listOf:` work out a paragraph's list the same way
- [ ] UI: `WEType.m`, the `textSizeChanged` methods in `WEFormatting.m` and `WEFindBar.m`, and row heights in the three lists; ARC as in the rest of `src/UI`

Only on the iPad (owner, in docs/device-checklist.md): larger and smaller text, the speed of Return in a long list. Core changed, so run `DEVICE_TESTS=1 ./deploy.sh` again.
## Plan 09: ARC fix for WEListLabels. Written Dec 23 2026 on Windows, not built

- [ ] `grep -n "release\]\|autorelease\]\|dealloc" src/Core/WEListLabels.m` finds nothing
- [ ] `make check` passes (covers plans 08 and 09 together)
- [ ] `tests/Makefile`: the host Core tests pick up `tests/core/WEListLabelsTests.m` and `src/Core/WEListLabels.m` (the app Makefile uses wildcards; check the test one does too)
## Plan 10: Phase 6 (6.2 memory log, 6.7 handoff draft). Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes. New: `src/UI/WEMemoryLog.{h,m}` (picked up by the Makefile wildcard); changed: `src/UI/WEAppDelegate.m`
- [ ] `WEMemoryLog.m` compiles for armv7 with the iOS 9.3 SDK: `MACH_TASK_BASIC_INFO` and `resident_size_max` exist there. If not, use `TASK_BASIC_INFO` and drop the peak

Read through:
- [ ] ARC only, no release calls; the log starts only in the normal build, not with `DEVICE_TESTS=1`
- [ ] `docs/handoff.md`: every command, path and file name it gives exists in the repo (`deploy.sh`, `push-doc.sh`, `pull-docs.sh`, `tools/mutate.py`, `tests/build/wecheck`, the files in `/var/mobile/Media/WordEditor/`). Fix the handoff, not the code, where they differ

On the iPad (owner): the one-hour session in `docs/device-checklist.md`; then compare `memory.txt` with the 200 MB target and record it in `progress/phase-6.md`.
## Plan 11: Phase 9 decisions and dark theme (D22, D23). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes. New: `src/UI/WETheme.{h,m}`. Changed: `WETextBuilder.m`, `WEReaderViewController.m`, `WEDocumentsViewController.m`, `WEVersionsViewController.m`, `WEFormatting.m`, `WEFindBar.m`, `WEAppDelegate.m`. No Core change
- [ ] `[UINavigationBar appearance].barStyle` and `[UITableView appearance].backgroundColor` compile with `-Werror` on the iOS 9.3 SDK

Read through, most important first:
- [ ] **The file never gets a dark colour.** Nothing in `src/UI` or `src/Core` reads `NSForegroundColorAttributeName` or `NSBackgroundColorAttributeName` back from the text view into paragraphs (copy and paste inside the app, typing attributes, the text map). `grep -rn "ForegroundColor\|BackgroundColor" src/` and check each use is display only
- [ ] Light theme looks exactly as before: `MakeAttributes` adds no text colour when light; table text is black on white as before
- [ ] Every remaining fixed colour in `src/UI` (`grep -rn "Color\]\|colorWithWhite" src/UI`) is either intended in both themes (the orange find highlight) or now comes from `WETheme`

Only on the iPad (owner): the "Dark theme" section of `docs/device-checklist.md`. Known and accepted: action sheets and alerts stay light (iOS 9), and the arrow of the headings popover stays white.
## Plan 12: Phase 9.2 Core, footnotes and endnotes (D24). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes. New: `src/Core/WENotes.{h,m}`, `tests/core/WENotesTests.m` (8 tests, all named `notes...`). Changed: `WEDocument.{h,m}`, `WEParts.{h,m}`
- [ ] Core rules (PLAN.md section 11) in `WENotes.m` and the new `WEParts.m` code: no blocks, literals or subscripts; ARC, no release calls. The test file is manual like the others
- [ ] Assumptions to confirm, fixing the code if wrong: `WEElement` child ranges are byte offsets into the whole data (as `WETableRows` uses them); `splitAtIndex:` keeps the start in the receiver and returns the rest
- [ ] `make wecheck` on `samples/` files that have footnotes: open and save unchanged still gives identical parts

Read through:
- [ ] `dataWithNote:paragraphs:` never touches a separator note, and with the same paragraphs returns the very same bytes
- [ ] `addNotesPart:` adds no second relationship when the document already has a notes part

Real Word (owner, later, with the panel): a document saved with an edited footnote, and one with a new notes part, open with no repair message. Word normally also lists the separators in `settings.xml` (`w:footnotePr`); we do not, which LibreOffice accepts. If Word complains, that is the first suspect.
## Plan 13: Phase 9.2 pop-up and inserting notes (D24). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes. New: `src/UI/WENoteViewController.{h,m}`. Changed: `WEEditSession.{h,m}`, `WEReaderViewController.m`, `WEFormatting.m`. No Core change, no new tests (the Core is tested in plan 12)

Read through, most important first:
- [ ] `changeNoteTo:` only ever writes through `WENotes dataWithNote:paragraphs:` and `WEParts setData:ofPart:`; a refused change leaves `_parts` untouched
- [ ] `saveNow`: a note edit alone is saved (`_noteEdits`), and the "unsaved" dot goes only when both counts are saved
- [ ] `insertNote:` checks the refusal before touching any part; `WEEditor insertAtom:at:` puts the reference inside a run, as it must be (as for pictures)
- [ ] `preferNoteTap`: the text view's own taps still work (they wait for the note tap, which fails at once off a mark)
- [ ] The note text from `WETextBuilder textFor:` matches `WENote text` for plain notes (one character per character); otherwise the pop-up is read-only, never wrong

On the iPad and in real Word (owner): the "Footnotes and endnotes" section of `docs/device-checklist.md`.
## Plan 14: Phase 9.3 headers and footers (D25). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes after each of the two commits. New: `src/Core/WEHeaderFooter.{h,m}`, `tests/core/WEHeaderFooterTests.m` (3 tests, `headerFooter...`), `src/UI/WEHeadersViewController.{h,m}`. Changed: `WENotes.{h,m}` (splicing moved to `WEBlocksReplaced`; the 8 `notes...` tests must still pass unchanged), `WEDocument.{h,m}`, `WEEditSession.{h,m}`, `WEReaderViewController.m`, `WEFormatting.m`
- [ ] `WEElement` reads a `<w:pPr>` slice that uses `r:id` without declaring `xmlns:r` (the test declares it on `<w:p>`, outside the slice). If it refuses, have `WEHeaderFooterReferences` look inside `p.original` instead
- [ ] `make wecheck` on `samples/` files with headers and footers: unchanged saves still give identical parts

Read through:
- [ ] The session section "Footnotes, endnotes, headers and footers": behaviour of notes unchanged from plan 13 (same refusals, same saving through `changePart:to:`)
- [ ] `changeHeaderFooter:to:` writes only through `WEHeaderFooter dataWithParagraphs:`, and refuses when the part is not plain

On the iPad and in real Word (owner): the "Headers and footers" section of `docs/device-checklist.md`.
## Plan 15: Phase 9.4 Core, comments (D26). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes. New: `src/Core/WEComments.{h,m}`, `src/Core/WEEditor+Comments.{h,m}`, `tests/core/WECommentsTests.m` (6 tests, `comments...`). Changed: `WEParts.{h,m}`. No UI change
- [ ] The `+` in `WEEditor+Comments.m` is fine for both Makefiles' wildcards and for `clang-format`
- [ ] `WEEditor+Comments.m` calls the editor's `change:at:caret:joining:` through its own category declaration, as `WEFormat.m` does. Check the signature still matches `WEEditor.m`
- [ ] Assumptions to confirm: `WEParagraph insertAtom:atIndex:` puts the atom's character in the run around it (the test then sets `inRun`); `deleteRange:` of that one character leaves the paragraph as before
- [ ] `NSDateFormatter` with `en_US_POSIX` and GMT gives `2026-12-23T04:00:00Z` under GNUstep as on the iPad

Read through:
- [ ] `unmarkComment:caret:` matches only comment markers and references by id (`WECommentIdOf`), never bookmarks, which also have a `w:id`
- [ ] `addCommentsPart` adds no second relationship when the document already has comments

Real Word, later with the panel: a comment added here opens with no repair message. Word normally also writes `commentsExtended.xml` and `commentsIds.xml`; we do not, which older Word and LibreOffice accept.
## Plan 16: Phase 9.4 replies and the comments list (D26, D29). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Automated, on Linux:
- [ ] `make check` passes after each of the two commits. New: `tests/core/WECommentRepliesTests.m` (2 tests), `src/UI/WECommentsViewController.{h,m}`. Changed: `WEComments.{h,m}`, `WEEditor+Comments.{h,m}`, `WEParts.{h,m}`, `WEEditSession.{h,m}`, `WEReaderViewController.m`, `WEFormatting.m`, `WENoteViewController.m`. The 6 `comments...` tests of plan 15 must still pass

Read through, most important first:
- [ ] `partsToSave` (session): only comments added or deleted in this session and no longer marked are left out; comments that came with the file are never dropped, even when their marks are in locked paragraphs
- [ ] `addComment:...` touches no part until the text is marked; a refused mark leaves at most an empty comments part
- [ ] `saveNow` and `saveCopyTo:` both write `partsToSave`; the recovery still writes `_parts.changed` (it may keep a comment that is no longer marked, which is harmless)
- [ ] The reading bar now has five buttons; `sessionChanged` counts five only while editing, where the bar is unchanged

On the iPad and in real Word (owner): the "Comments" section of `docs/device-checklist.md`.
## Plan 17: Phase 9.6 part 1, RTF reader and .docx writer (D30 to D32). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

What was checked before: `WERTFScan.m` alone, as C, in Copilot's sandbox (gcc 13, `-Wall -Wextra -Werror`): 20 event checks and 20,000 random files under AddressSanitizer and UBSan. Nothing in Objective-C was compiled.

Automated, on Linux:
- [ ] `make check` passes. New: `src/Core/WERTFScan.{h,m}`, `WEImport.{h,m}`, `WEDocxWriter.{h,m}`, `WERTFReader.{h,m}`, `tests/core/WEImportTests.m` (10 tests, `import...`). No existing file changed
- [ ] `tests/Makefile` picks the new Core files up by wildcard; if not, add them
- [ ] `make format` reflows the one-line `case` labels in `WERTFScan.m`; the code-page and word tables sit inside `clang-format off`. Commit the formatting with any fix
- [ ] Assumptions to confirm: `WENoteReferenceAtom` gives only the reference element, to go inside a `<w:r>`; `WEPackageCheck` accepts relationship ids that are not `rIdN` (`rIdWEHeader1`); `WETableRows` takes the `<w:tbl>` bytes alone
- [ ] Core rules: no blocks, literals or subscripts; ivars in `@interface`. `WEDocxBuilder` and `WERTFBuilder` use `@public` ivars from C functions: fine under ARC and without it?

By hand, on Linux:
- [ ] Write the .docx of each fixture in `WEImportTests.m` to a file and run `soffice --headless --convert-to pdf` on it: it opens and looks right
- [ ] A real .rtf from Word or LibreOffice (`samples/`, not committed): convert it the same way and compare with the original

Real Word, later with plan 19: a converted file opens with no repair message.
## Plan 18: Phase 9.6 part 2, .odt reader and comments in the writer (D30 to D32). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

What was checked before: `WEODTScan.m` with the real `WEXMLScanner.m`, as C, in Copilot's sandbox (gcc 13, `-Wall -Wextra -Werror`): the 5 fixtures of the new tests, 20,000 damaged copies and deep nesting under AddressSanitizer and UBSan. Nothing in Objective-C was compiled.

Automated, on Linux:
- [ ] `make check` passes. New: `src/Core/WEODTScan.{h,m}`, `WEODTReader.{h,m}`, `tests/core/WEODTImportTests.m` (6 tests, `odt...`). Changed: `WEImport.{h,m}` (comments), `WEDocxWriter.m` (comments; no pictures or links in notes; lists restart only when the reader says)
- [ ] Plan 17's 10 `import...` tests still pass after the writer changes
- [ ] The tests build their .odt files with `RDZipBuilder`, from `NSDictionary` entries made with `dictionaryWithObjectsAndKeys:`
- [ ] Assumptions to confirm: `WEComments` reads the comments the writer makes (`w:id`, author, date, initials, `annotationRef` first); `WETableRows` gives `""` for a cell with one empty paragraph; `WEElement valueOf:` reads `w:numId`

By hand, on Linux:
- [ ] Save a real document from LibreOffice as .odt (`samples/`, not committed), convert it with the reader and writer, and open the .docx with `soffice --headless --convert-to pdf`: lists, tables, notes and comments look right
- [ ] The same with an .odt that Word saved: Word writes the same prefixes (office:, text:, style:), which the scanner expects

Real Word, later with plan 19: a converted file with comments and notes opens with no repair message.
## Plan 19: Phase 9.6 part 3, importing .odt and .rtf (D30, D31, D33). Branch wip/phase-9. Written Dec 23 2026 on Windows, not built

Nothing in this plan was compiled.

Automated, on Linux:
- [ ] `make check` passes. New: `src/Core/WEConvert.{h,m}`, `tests/core/WEConvertTests.m` (5 tests, `convert...`). Changed: `WEDocumentStore.{h,m}`, `src/UI/WEDocumentsViewController.m`, `Resources/Info.plist`
- [ ] `plutil -lint Resources/Info.plist` (or `python3 -c "import plistlib; plistlib.load(open('Resources/Info.plist','rb'))"`)
- [ ] The device build (`make`) compiles the screen changes: blocks and `dispatch_queue_t` ivars under ARC, `NSMutableSet<NSString *>` generics
- [ ] `push-doc.sh` sends .odt and .rtf to the Inbox, not only .docx; change it if it filters

Read through:
- [ ] `convert:name:finished:` touches the store only on the main thread; the background block only calls `WEConvertToDocx`
- [ ] `importFile:` reads the file before returning, because `WEAppDelegate` removes it right after

On the iPad (also in `docs/device-checklist.md`): later, with the owner.
