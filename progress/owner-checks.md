# Checks only the owner can do

Work carries on without these. Tick one and say what you saw; a problem found here comes first.

## iPad

Plug in the iPad, and run Carbon again if it was rebooted.

- [x] **Speed test (Phase 0).** Plan A chosen on the automatic numbers (D18).
- [x] **Core tests on the iPad** (Dec 22 2026: 168 tests, 0 failed; the one test left out kills its own process and runs on the PC only). To repeat: After the speed test, run `DEVICE_TESTS=1 ./deploy.sh`, open the app and wait for the report. It should end with `0 failed`. The report is also saved as `/WordEditor/core-tests.txt`. This build replaces the speed test.

- [x] **The reader (Phase 3):** looks right; headings, search and scrolling work (Dec 23 2026).
- [ ] **The rest of the reader**, whenever it is handy:
  - Scroll to the middle, go back to the list, open again: you are where you were
  - The (i) button renames a document; swiping left deletes it (try on a second copy)
  - A document with a table looks readable: **test-tables-and-notes** is on the iPad for this (table, footnotes, a contents list, a text box)
  - "Open in Word Editor" from Mail or Files

- [ ] **Editing (Phase 4).** Tap **Edit** on your document. The original you imported is always kept.
  - Type a few sentences, with typos for autocorrect to fix, and use another keyboard or dictation if you do
  - Return, backspace at the start of a line, select and delete
  - **Undo** and **Redo**
  - Copy and paste inside the document, and from another app
  - Tap **Done**, close the app completely, reopen: your changes are there
  - The share button: **Older versions** brings back the earlier text; **Send to PC**, then `./pull-docs.sh`
  - Search while editing: **Replace** and **All**

- [x] **Formatting (Phase 5)** (Dec 23 2026: looks right). On a new document (the **+** button), tap **Edit** and use the bar above the keyboard:
  - Bold, italic, underline on selected text, and switched on before typing
  - Style, font, size, colour; alignment and spacing
  - Bulleted and numbered lists, level in and out, start again at 1
  - **Insert**: a link, a picture from Photos, a page break; select a picture to resize it
  - **Done**, close the app, reopen: everything is as you left it

## Real Word (Phases 1 and 2)

The files are on the Linux PC in `samples/check-in-word/` (private, not in git). Each should open with no repair message. There is the same set for `broken-buddha-2`.

- [ ] `features.docx`: every kind of formatting, made by us from nothing. It should open without repair and show a title, a heading, styled words, a link, three kinds of list items, a picture and two pages
- [ ] `broken-buddha.same.docx`: looks like the original
- [ ] `broken-buddha.edited.docx`: one paragraph near the middle ends in `[wecheck]`
- [ ] `broken-buddha.rewritten.docx`: **every paragraph rebuilt by us**; it should look like the original, 209 pages in LibreOffice
- [ ] `broken-buddha.operations.docx`: near the middle, a paragraph starts with a bold `[bold]` and is split in two; the second part is centred

## Decisions and housekeeping

- [ ] Push the branches when you want them on GitHub: `git push -u origin wip/phase-1 wip/phase-2`
- [ ] Say when `wip/phase-2` should be merged into `main`
