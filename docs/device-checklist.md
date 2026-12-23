# Device checklist

Everything to try on the iPad by hand before calling version 1.0 done (PLAN.md task 6.6). Walk it together; tick each line with the date, or write what went wrong under it. A problem found here comes before new work.

Where a line was already seen, the date says so. Seen once is enough unless the code it covers has changed since.

## Before starting

- [ ] Plug in the iPad, unlock it, run Carbon if it was restarted
- [ ] `./deploy.sh` installs the build from `wip/phase-5`
- [ ] The app opens to the Documents screen

## Core tests on the iPad

- [x] `DEVICE_TESTS=1 ./deploy.sh`, open the app, the report ends with `0 failed` (Dec 22 2026: 168 tests). Repeat after any change to `src/Core/`

## Getting documents in and out

- [ ] `./push-doc.sh file.docx`: the document appears when the app comes to the front
- [ ] "Open in Word Editor" from Mail
- [ ] "Open in Word Editor" from Files
- [ ] **+** makes a new, empty document with the name given
- [ ] Share button, **Send to PC**, then `./pull-docs.sh`: the file arrives in `samples/from-ipad/` and opens in LibreOffice
- [ ] Share button, **Share...**: the share sheet offers the file

## Documents screen

- [ ] The (i) button renames a document
- [ ] Swiping left deletes, after a question (try on a second copy)
- [ ] With no documents, the footer explains how to add one

## Reading

- [x] The owner's long document looks right (Dec 23 2026)
- [x] Headings jumps to the heading; find shows the count and steps through matches (Dec 23 2026)
- [x] Scrolling is smooth once the text is laid out (Dec 23 2026; uneven for the first few seconds, accepted)
- [ ] Scroll to the middle, go back to the list, open again: it opens where you were
- [ ] **test-tables-and-notes**: the table is readable, the text box shows its words, the contents list is grey
- [ ] A refused file (an old `.doc`, or a password-protected one) gives a clear message and nothing changes
- [ ] A read-only file (protected or signed) says why under the title, and **Edit** is off

## Editing

- [x] Typing, and typed text survives closing the app (Dec 23 2026)
- [ ] Typos fixed by autocorrect; another keyboard or dictation, if used
- [ ] Return, backspace at the start of a line, select and delete
- [ ] **Undo** and **Redo**, word by word
- [ ] Copy and paste inside the document, and from another app (arrives as plain text)
- [ ] Typing into a table or other locked block is refused with a reason
- [ ] **Done**, close the app completely, reopen: the changes are there
- [ ] Kill the app straight after typing (swipe it away): reopening loses at most the last few seconds
- [ ] Share button, **Older versions**: bringing one back shows the earlier text, and what you had is kept as a version
- [ ] Find while editing: **Replace** and **All**

## Formatting

- [x] Formatting bar, lists, links, pictures, new document (Dec 23 2026: looks right)
- [ ] With a hardware keyboard: Command with B, I, U, Z, Shift-Z, F

## Both orientations

- [ ] Rotate while reading: the text reflows and stays at the same place
- [ ] Rotate while editing with the keyboard up: the formatting bar spans the width, the cursor stays in view
- [ ] Find bar in landscape and portrait: all buttons visible

## Accessibility

- [ ] VoiceOver (Settings, General, Accessibility): the formatting bar reads "Bold", "Italic", "Underline", "Strikethrough", "Superscript", "Subscript", not letters
- [ ] VoiceOver on the find bar: "Previous match", "Next match"
- [ ] Bold Text and Larger Text in Settings: the app still opens and nothing overlaps
- [ ] Text size (Settings, Display & Brightness) at its largest and smallest, changed while the app is open: the documents, headings and versions lists and both bars change with it; the document text does not; no button is cut off
- [ ] A long document with lists: Return and Backspace inside a list feel instant, and the numbers below stay right

## Dark theme (Phase 9, branch wip/phase-9 only)

- [ ] **Dark** on the Documents screen: the list and bar go dark; the button now says **Light**; it stays so after closing the app
- [ ] A document opened afterwards: dark page, light text; coloured text still readable and still its colour; highlights readable; table, locked text and notes readable
- [ ] Edit in dark: the keyboard is dark; typed text is light; formatting bar and find bar dark
- [ ] Save, then open the file on the PC: its colours are exactly as before (nothing dark was written)
- [ ] **Light** again: everything as it was

## Footnotes and endnotes (Phase 9, branch wip/phase-9 only)

- [ ] A document with footnotes: tapping a **[note]** mark shows the note in a pop-up; tapping beside it does nothing new; Done closes it
- [ ] While editing: change a word in a note, Done; the title shows the dot, then saves; close and reopen: the change is there
- [ ] Cancel, and a tap outside the pop-up: nothing changes
- [ ] Try to delete the note's number in the pop-up: refused with a message
- [ ] Return inside a note makes two paragraphs; both are there after reopening
- [ ] **Insert, Footnote** in a document with none, then **Insert, Endnote**: a mark appears; tap it, type, Done
- [ ] Send to PC: LibreOffice shows the notes; the owner opens it in real Word, no repair message
- [ ] Tapping text, links and pictures still works as before, in reading and in editing

## Headers and footers (Phase 9, branch wip/phase-9 only)

- [ ] Share button, **Headers and footers**: every header and footer of a document with several sections is listed with its text; tapping one shows it, read-only
- [ ] Editing, **Headers** on the formatting bar: change a footer's words, Done; the list shows the new text; close and reopen: still there
- [ ] A footer with a page number: the number shows as a sealed mark and deleting it is refused
- [ ] A document with no headers: the list says so
- [ ] Send to PC: LibreOffice shows the new header; the owner opens it in real Word, no repair message

## Comments (Phase 9, branch wip/phase-9 only)

- [ ] A document with comments: **Comments** lists them with author and date; tapping one goes to its text
- [ ] Editing: select words, **Comments** on the formatting bar, **+**: asked for your name once; type, Done; the comment is listed
- [ ] Tap it: **Reply** adds a second comment on the same words; **Change** and **Delete** only on your own
- [ ] Delete one, then Undo: it is back in the list; Redo: gone again
- [ ] Add one, then Undo, close and reopen: it is not there (nothing left half-written)
- [ ] Send to PC: LibreOffice shows the comments on the right words; the owner opens it in real Word, no repair message

## A week of use (Phase 6 "done when")

- [ ] A week of normal use without a lost or damaged document. Note the start date here: ____
- [ ] One-hour session while the memory is recorded (task 6.2): open a long document, edit for an hour (typing, formatting, find, undo), then fetch `/var/mobile/Media/WordEditor/memory.txt`. Note the start and end times here: ____. Target (PLAN.md Phase 0): under 200 MB, and no steady climb

## Real Word

The files are on the Linux PC in `samples/check-in-word/` (private). Each should open with no repair message. See `progress/owner-checks.md` for what each one should show.

- [ ] features.docx
- [ ] broken-buddha.same.docx, .edited.docx, .rewritten.docx, .operations.docx
- [ ] A document written only on the iPad
## Importing .odt and .rtf (Phase 9.6)

- [ ] Send an .odt and an .rtf with push-doc.sh: the title says "Converting ...", then a warning for each, one after the other
- [ ] The warning names the new .docx, says the original is kept, and lists what was left out; **Open** opens the document
- [ ] "Open in Word Editor" from Files or Mail offers this app for .odt and .rtf
- [ ] Lists, tables, notes, comments and pictures look right; the converted file opens in real Word with no repair message
- [ ] A damaged or password-protected file is refused with a reason and is renamed "….refused" in the Inbox
- [ ] A large file (10 to 20 MB) converts without the app being closed
