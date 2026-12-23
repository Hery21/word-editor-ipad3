# Read-through of Phase 9 plans 11 to 19, before the Linux run

Done on Windows on Dec 23 2026, at `ef2db02ef` on `wip/phase-9`. **Read only: nothing was compiled or run**, because this PC has no clang, Theos or clang-format. The only check that ran was a Python parse of `Resources/Info.plist`, which is valid.

Use this alongside `.phase-runner/linux-run-plans-11-19.md` and `progress/linux-agent-checklist.md`. Each finding below is a guess until the Linux build confirms or clears it.

## Findings, most important first

### 1. Lost indentation can be a build error, not just a format diff

- `src/Core/WENotes.m:119`: `return WEBlocksReplaced(...)` is indented as if it belonged to the `if` above it.
- `src/UI/WEFindBar.m:31`: an unbraced `if ([WETheme isDark])` sits at column 0, and the next line is indented like its body.
- Newer clang reports both as `-Wmisleading-indentation`, which `-Werror` turns into errors. 405 added lines start at column 0, so there may be more.
- The code is right; `make format` restores the indentation.

What to do:
- [ ] Run `make format` before any `make check`, **also in each walk worktree** (step 2 of the run order). Otherwise every plan will look broken.

### 2. Core breaks its "ARC-neutral" rule in several places

Vidya's Core rules (`../reader-ipad3/docs/plan.md`, "Core rules") say: ivars are assigned directly only for primitive types, and an autoreleased object is never kept in a plain ivar. These lines break that rule:

- `src/Core/WENotes.m:101-103`: `_data`, `_notes`
- `src/Core/WEComments.m:77-78`: `_data`, `_comments`
- `src/Core/WEHeaderFooter.m:66-69`: `_data`, `_paragraphs`, `_blockRanges`
- `src/Core/WEDocxWriter.m:518-519`: `builder->_parts`, `builder->_report`
- `src/Core/WERTFReader.m:222, 301`: `b->_link`, `b->_document`
- `src/Core/WEODTReader.m:207, 286, 290, 386-387`: `_link`, `_commentName`, `_comment`, `_document`, `_archive`

Why nothing crashes today: the iPad build uses ARC, and Core has no inner `@autoreleasepool`, so each object lives until its test or call ends. On the PC (no ARC, one pool per test), a test that keeps one of these objects past its pool would read freed memory.

What to do:
- [ ] Decide with the owner whether to fix it now. The fix is small: assign through the existing `retain` properties (or keep a `copy`) instead of `->_x = `.

### 3. After a crash, a comment can be left in the file without its place in the text

- `keepRecovery` in `src/UI/WEEditSession.m` saves `_parts.changed`, not `partsToSave`, and `_commentIds` is not restored after recovery.
- So a comment deleted in the session, or added and then undone, comes back in `comments.xml` with nothing in the text pointing to it.

What to do:
- [ ] Note it for the owner. Whether it matters depends on real Word, which probably ignores such a comment. Not a build fault.

### 4. Note taps could make scrolling and selecting feel slow (iPad only)

- `preferNoteTap` in `src/UI/WEReaderViewController.m` makes every gesture of the text view wait for `_noteTap` to fail. That includes the scroll pan and the long press that starts a selection.
- If scrolling or selecting starts late on the iPad, this is the cause.

What to do:
- [ ] List it under "Left for the owner".

## Read and found right

These match the checklist items they cover, so tick them there only once the build confirms them.

- No blocks, `@(n)`, `@YES` or object subscripts in the new Core code. The one `@{}` in `WEDocumentStore.m:86` predates Phase 9, and Vidya's rules allow dictionary and array literals.
- Every `WE…()` C function that is called is defined, and no new `static` function is left unused.
- The category in `WEEditor+Comments.m` declares `change:at:caret:joining:` exactly as `WEEditor.m:99` defines it (checklist, plan 15).
- `WERTFHandler` and `WEODTHandler` are filled in the struct's field order.
- A table inside a header, footer or note never reaches the body. `WERTFScan` reports cells and rows only in the body (`EndParagraph(s, InBody(s))`, `W_row` checks `InBody`), and `WEODTScan` flattens tables inside notes, comments, headers and footers (`s->flat`).
- `WEDocxWriter` writes run, paragraph, table and section properties in the order the schema requires. Its search string `<w:body><w:p/><w:sectPr>` matches `WEBlankDocument` exactly.
- `WEDocument useParts:` calls `readParts` again, so a notes or comments part added during a session is found by `partOfType:`.
- The background conversion block in `WEDocumentsViewController.m` calls only `WEConvertToDocx`. Core has no mutable statics, and the store and `_converting` are touched on the main thread only (checklist, plans 17 to 19).
- `partsToSave` keys the comments part with `entryNameOfPart:`, the same key `WEParts set:part:` uses.
- The reader's Comments button is enabled once loading finishes, because the bar is rebuilt in `append:`. `sessionChanged` reads buttons 1 and 2 only while editing.
- `importFolder:` skips anything that is not .docx, so .odt and .rtf files in the Inbox reach the converter.
- `push-doc.sh` sends any extension; only its usage line still says `.docx`.
- `Resources/Info.plist` parses, and declares `org.oasis-open.opendocument.text` and `public.rtf` (this one was run).

## Not read

- The insides of `WERTFScan.m` and `WEODTScan.m`, only how they are called. They were fuzzed as C elsewhere and still need a clang build with this project's flags.
- The new tests, except `WEConvertTests.m`, which was read line by line and matches the code. The expectations in `WENotesTests`, `WEHeaderFooterTests`, `WECommentsTests`, `WECommentRepliesTests`, `WEImportTests` and `WEODTImportTests` were not checked against the code.
- Selectors that two classes declare with different types (checklist, "Everywhere"). By reasoning only: clang's loose matching accepts two object pointers, or two numbers of the same size, so `link`, `kind`, `text`, `date` and `paragraphs` should not warn. `width` could still clash when sent to an untyped object: `double` in `WEImportRun` against a `CGFloat`, which is a `float` on armv7. The build will settle it.
