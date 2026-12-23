# Phase 9: Optional extras

Details: `PLAN.md`, section 8, Phase 9. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Planned Dec 23 2026 (PLAN.md D22 to D28), on branch `wip/phase-9`. Dark theme written. Next: footnotes, then the others in the order below. Version 1.0 stays on `wip/phase-5`.

## Tasks

In this order, smallest and safest first. Each one's code is asked for when it starts.

- [~] **9.1** Dark theme, screens and document (D23). *Written on Windows; not built on Linux, not seen on the iPad*
- [~] **9.2** Footnotes and endnotes: read and edit in a panel, insert (D24). *Core and pop-up written; not built on Linux, not seen on the iPad, not opened in real Word*
- [~] **9.3** Headers and footers: edit the text of every variant (D25). *Core (3 tests) and list written; not built on Linux, not seen on the iPad, not opened in real Word*
- [~] **9.4** Comments: add, reply, edit, delete own; author name (D26, D29). *Core (8 tests) and list written; not built on Linux, not seen on the iPad, not opened in real Word*
- [ ] **9.5** Tracked changes: show, accept, reject, one or all (D27)
- [~] **9.6** `.odt` and `.rtf` converted to `.docx` on import (D28, D30 to D33). *Written: readers, writer, store and screens (21 tests); not built on Linux, not seen on the iPad, not opened in real Word*

Dropped: read aloud (owner, Dec 23 2026).

## Ideas added along the way

New ideas go here, so earlier phases do not grow.

None yet.

## Log

Newest first.

- **Dec 23 2026:** 9.6 part 3. An .odt or .rtf from the Inbox or "Open in" is read at once, converted on a background queue (one at a time; the title says "Converting ...") and stored with its original as `source.odt` or `source.rtf` (D30). The converted .docx must open for editing before it is kept. After each conversion a warning says it is a new copy, that the original is kept, and what was left out or simplified, with **Open** and **Not now** (D31). Refused files are renamed "….refused" in the Inbox, as .docx ones are. Alerts now wait their turn, so several files arriving together do not lose messages. Files over 20 MB are refused (D33). Known: the kept original cannot yet be sent back out of the app. Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** 9.6 part 2, Core only. `WEODTScan` reads content.xml and styles.xml in plain C through `WEXMLScanner`: styles with their parents (automatic and common, and the default paragraph style), real bulleted and numbered lists that restart or continue as the file says, tables with column widths (merged cells split, inner tables flattened), footnotes, endnotes, comments on a range or a point, links, pictures in frames, the first page style's header and footer, and fields, indexes and tracked changes as their text. `WEODTReader` opens the zip, refuses password-protected and non-text files, and fetches PNG and JPEG pictures. The writer now writes comments, and leaves pictures and links out of notes and comments, whose parts have relationships of their own (a fault in plan 17). The scanner was compiled and run in Copilot's sandbox with gcc (the 5 fixtures, 20,000 fuzzed files and deep nesting under AddressSanitizer); the Objective-C was **not compiled anywhere yet**.

- **Dec 23 2026:** 9.6 part 1, Core only. The owner approved the comments pop-up in place of a side panel, asked for a warning after each conversion and for the original to be kept (D30, D31). `WERTFScan` reads RTF in plain C: groups and destinations, code pages and `\u` with its fallback, `\bin` and hex pictures (PNG and JPEG), tables with merged cells split, footnotes and endnotes, HYPERLINK fields, the first header and footer, list labels as text. `WEImport` holds what was read and counts what was left out; `WEDocxWriter` writes it from `WEBlankDocument` through `WEParts` (pictures, lists, notes), adding headings 4 to 6 and a header and footer part. The scanner was compiled and run in Copilot's sandbox with gcc (20 event checks, 20,000 fuzzed files under AddressSanitizer); the Objective-C was **not compiled anywhere yet**.

- **Dec 23 2026:** 9.4 list and replies. Replies are separate comments on the same text (D29, owner). **Comments** on the reading bar lists them; tapping one goes to its text. **Comments** on the formatting bar adds one on the selected text (+), and tapping one offers Reply, and Change or Delete for your own; your name and initials are asked once. Comments are in a pop-up list like the headers, not a side panel: the screen has no room for a panel beside the text on this iPad without a new layout. Marking and deleting are Undo steps; a save leaves out comments added or deleted here that the text no longer marks. Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** 9.4 Core only, kept small on purpose while plans 08 to 14 wait for Linux: `WEComments` reads comments.xml (author, initials, date, paragraphs) and writes it back with one comment changed, added (numbered one past the highest, dated in UTC) or removed; `WEEditor+Comments` marks text as commented (start and end markers, and Word's reference inside a run) and takes a comment's marks out again, each one Undo step; `WEParts` adds an empty comments part. Replies not yet: how to write them is an open question. Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** 9.3: `WEHeaderFooter` finds the headers and footers each section names and edits one part with only the changed blocks new; the splicing is now shared with `WENotes` (`WEBlocksReplaced`). The session's note editing became shared code for notes, headers and footers. **Headers and footers** is in the share menu (to read) and on the formatting bar as **Headers** (to edit); each opens in the footnote pop-up. Page numbers and other fields show as sealed marks and cannot be removed there. Not part of Undo. Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** 9.2 pop-up: tapping a note mark opens the note next to it; in reading mode it only shows it, while editing it has Cancel and Done (owner's defaults), and a tap outside does not close it. Done works out what changed and edits the note's paragraphs with the same editor as the body, so its formatting and number are kept; removing the number or a picture there is refused. Note edits are saved and recovered like the body, but are not part of Undo. **Insert** in the formatting bar adds a footnote or endnote at the cursor, making the notes part when the document has none. Known: the new mark is not superscript (its run keeps the look around it), and undoing an inserted mark leaves its empty note in the file, unused. Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** 9.2 Core: `WENotes` reads a footnotes or endnotes part into paragraphs and writes it back with only the changed note's bytes new (block by block when the count stays, so gaps are kept); adds a note numbered one past the highest; finds the note a reference atom points to. `WEParts` can add an empty notes part (with the separators, content type and relationship); `WEDocument` finds a part by relationship type. Endnotes are included (owner's default). Written on Windows; **not yet built or checked on Linux**.

- **Dec 23 2026:** Planned with the owner: read aloud dropped, the rest on defaults; the dark theme covers the document too. 9.1 written: `WETheme`, used by the text builder, reader, documents, versions, headings, both bars and the keyboards. Written on Windows; **not yet built or checked on Linux**.
