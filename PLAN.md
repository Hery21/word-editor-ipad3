# The plan: our own Word editor for the iPad 3

Written Dec 22 2026. This is the **single source of truth** for what we build, why, and in what order. Where we are is tracked in [PROGRESS.md](PROGRESS.md).

**How to use this file**

| You want | Read |
|---|---|
| What we are doing, in one minute | Section 1 |
| Where we are right now | [PROGRESS.md](PROGRESS.md) |
| Why something is the way it is | Section 4 (decisions, numbered D1, D2...) |
| How it works inside | Sections 5 to 7 |
| What to do next | Section 8 (phases, tasks numbered 0.1, 0.2...) |
| How we know it works | Section 9 |
| A word you don't know | Section 13 (glossary) |

Labels used throughout: **Tested** = we ran it and saw it. **Decided** = a choice, can be revisited. **Target** = a goal, not a measurement. **Assumed** = not checked yet.

---

## 1. The project in one minute

**What:** an iPad app that opens, edits and saves Word documents (`.docx`), with no account, no subscription and no internet.

**For whom:** the owner, on their own iPad 3 (iOS 9.3.6, jailbroken). Not for a store.

**Why build it:** Word for iOS refuses to save without a Microsoft 365 subscription, and current versions need iOS 16, which the iPad 3 can never run. See `ANALYSIS.md`.

**The promise, in order of importance:**

1. **Never damage a document.** Anything the app does not understand is kept exactly as it was.
2. **Feel quick** on a slow, 1 GB device.
3. **Cover everyday writing**: type, format, lists, headings, links, pictures, save, export to PDF.

**What it is not:** a full copy of Word. No charts, SmartArt, drawing, mail merge, macros, co-authoring or cloud accounts.

**The central idea:** a `.docx` is a zip file with an XML text file inside. We never rewrite that XML as a whole. We cut it into paragraphs, let you edit some, and put **only those** back. Every other byte stays as it was.

---

## 2. The phases at a glance

The state of each phase is in [PROGRESS.md](PROGRESS.md), not here.

| Phase | What you get | Size |
|---|---|---|
| 0. Setup and speed test | Proof that typing in a long document is fast enough | S |
| 1. Safe file core | Open and save without damage (PC only) | M |
| 2. Document model | Text, styles and lists understood (PC only) | L |
| 3. Viewer app | Read your documents on the iPad | M |
| 4. Text editing | Type, undo, autosave | L |
| 5. Formatting | Bold, styles, lists, links, pictures, new documents | L |
| 6. Hardening | **Version 1.0, safe for daily use** | M |
| 7. Pages and PDF | Page preview, PDF export, printing, margins | M |
| 8. Tables | Edit and insert tables | L |
| 9. Optional extras | Comments, tracked changes, headers, footnotes | L |

Size compares the phases with each other. It is not a time estimate.

---

## 3. What we start with

### The device

| Fact | Effect on us |
|---|---|
| iPad3,3, A5X, 32-bit armv7, 1 GB RAM | Do slow work off the main thread. Keep memory low |
| iOS 9.3.6 | Only APIs from iOS 9.0 or earlier |
| Jailbroken with Carbon | **Re-run Carbon after every reboot** or the app will not open |
| AppSync installed | No Apple ID, certificate or expiry |
| Installed over USB | `ideviceinstaller install App.ipa` |
| Cannot be controlled from the PC | **The user opens the app and reports.** Claude reads logs and crash reports over USB |

### The build setup

Theos on this Linux PC, Objective-C, iOS 9.3 SDK. Full recipe: `../IPAD3-BUILD-CONTEXT.md`. It already works for the owner's reader app, **Vidya** (`../reader-ipad3`).

### What we copy from Vidya

Copy the files into this repo (Vidya stays untouched). They keep their `RD` prefix so their origin is clear.

| From Vidya | Used for |
|---|---|
| `Makefile`, `build-ipa.sh`, `deploy.sh`, `.clang-format`, `tests/Makefile`, `RDTest.*`, `tools/mutate.py` | Build, install, tests |
| `RDZipArchive` | Reading the `.docx` zip safely. We add access to an entry's raw compressed bytes |
| `RDJSONFile`, `RDSHA1` | Small data files, file identity |
| `RDInbox`, `push-book.sh` | Pattern for files arriving over USB |
| `RDTextChapter` | Pattern for laying text out in pages (Phase 7) |
| `RDZipBuilder` (tests) | Building test documents in memory |

**Do not reuse `RDXMLElement` for documents.** It drops namespace prefixes, so it cannot write a document back. MuPDF is not needed either.

### What we must install on the PC (the user runs this)

**Installed Dec 22 2026.** For checking our files against another word processor, and for free fonts:

```bash
sudo apt install libreoffice-writer fonts-crosextra-carlito fonts-crosextra-caladea
```

The test tools (GNUstep and the Objective-C compiler) are already installed.

---

## 4. Decisions and reasons

Change one only with a new entry that says why.

| # | Decision | Reason |
|---|---|---|
| D1 | A new native Objective-C app, not a port | Word's code is Microsoft's. WordCraft's engine is 13 MB of Rust source needing a graphics system this iPad lacks |
| D2 | **Save by splicing bytes**, not by re-writing the XML | Tested: untouched paragraphs stay byte-identical. An XML library changes quotes, entities and empty tags. This replaces the libxml2 idea in the first analysis |
| D3 | Our own small XML scanner that reports byte positions | Splicing needs exact positions, and `NSXMLParser` does not give them. Same code on PC and iPad, no new dependency |
| D4 | Start with Apple's `UITextView` | Gives keyboard, autocorrect, selection, copy and paste for free. Word uses its own text view, which is far more work. Phase 0 tests whether ours is fast enough |
| D5 | All document logic in `src/Core/`, using only Foundation and zlib | It can then be tested on the PC in seconds. The iPad cannot run tests unattended |
| D6 | Reflowing view first, pages later | Word's own app offers "Mobile View". It is faster and easier to read |
| D7 | Open in reading mode, tap Edit to type | Prevents accidental changes and makes opening faster |
| D8 | What we can't edit is **locked, not hidden** | You see that something is there, and it survives saving |
| D9 | Autosave writes the real document through the safe save. Older versions are kept | The replacement is all-or-nothing, so a separate recovery file adds nothing |
| D10 | Our own undo, not `UITextView`'s | Mixing Apple's typing undo with our formatting changes is a known source of crashes. Phase 0 tests this |
| D11 | Never change a font name in the file | If a font is missing we show a similar one. The document still says the original |
| D12 | Only `.docx` in version 1 | `.doc`, `.odt` and `.rtf` are different formats. Convert them on the PC |
| D13 | No network code at all | No accounts, no tracking, and old iOS has trouble with modern secure connections anyway |
| D14 | New classes use the prefix `WE` | Independent of the app's final name |
| D15 | Undo is recorded where characters change (`WETextStorage`), not in the keyboard code | Keyboard, autocorrect, paste and input methods all pass through that one method |
| D16 | Templates (`.dotx`) and files with a password to modify open read-only. A main part using a missing relationship id is refused as damaged. A missing settings part is accepted. No size limit until Phase 0 measures one | When in doubt, do not write. Word accepts a missing settings part. The Word analysis shows which file types Word opens, not how it treats these cases, so these are our own choices |
| D17 | A saved zip keeps every entry in order; unchanged ones are copied as they are. The changed part is deflated and re-dated, and keeps its extra field | Smallest change to the file. An old timestamp in the extra field does no harm, and Word writes none |
| D18 | **Plan A**: one `UITextView` holds the whole document, laid out lazily (non-contiguous) | Measured on the iPad 3 with 1,484 paragraphs: first text 0.6 s, typical key 14 to 20 ms, slowest 1 in 20 up to 58 ms (target 50), undo passes, scrolling smooth. Full layout froze 1.9 s. Chosen by the owner without typing by hand; memory not measured |
| D19 | After the first screens show, the rest of the text is laid out in small slices while the finger is off the screen | With lazy layout alone, jumps to headings and matches landed on guessed positions, and scrolling had to lay text out as it went |
| D20 | While editing, the paragraphs are the truth and the screen mirrors them; undo works on paragraphs. Replaces D10's text-storage undo and D15 | The saver needs paragraphs anyway, undo then brings back original bytes, and it can all be tested on the PC |
| D21 | Every change is also written at once to a small recovery file, applied to the document the next time it is opened. Adds to D9 | A save takes over a second, and closing the app cut it off. The recovery holds only what differs, and is applied only to the exact file it was made against |
| D22 | Phase 9 is built on its own branch, `wip/phase-9`, started from `wip/phase-5`. Version 1.0 stays on `wip/phase-5` | The week of use that closes Phase 6 is postponed: the owner will not use the app this month (Dec 23 2026). Phase 9 work should not change what that week tests |
| D23 | Dark theme for the screens **and** the document. The document's colours are made readable on screen only, never in the file. A button on the Documents screen; documents opened afterwards take it | iOS 9 has no dark mode of its own. Like D11 for fonts: only the display changes |
| D24 | Footnotes: tap the mark to read and edit the note in a panel; new footnotes can be inserted | Uses the paragraph code in another part (`footnotes.xml`) |
| D25 | Headers and footers: edit the text of the ones there, every variant (first page, odd and even). Adding new ones later | Editing is splicing in another part; adding one changes section settings |
| D26 | Comments: shown in a side panel; add, reply, edit and delete your own. The author name is set once in the app | Comment ranges are already kept as markers (section 6.3) |
| D27 | Tracked changes: shown in colour, accepted or rejected one at a time or all. The owner's own edits are not tracked | Accepting and rejecting is the most dangerous change to a file in Phase 9; tracking our own edits would be more again |
| D28 | `.odt` and `.rtf` are converted to a `.docx` copy when imported (text, styles, lists, pictures); the original is not kept. Changes D12 for these two | The owner asked for it. Read aloud was dropped (Dec 23 2026) |
| D29 | Replies to comments are separate comments on the same text, as Word 2010 and LibreOffice write them; no `commentsExtended.xml`. A comment added or deleted in the app is saved only while the text still marks it | Chosen by the owner (Dec 23 2026): simple and safe; Word shows replies as separate comments, not a thread. Saving by the marks means Undo and Redo never leave a mark without its comment |
| D30 | An imported `.odt` or `.rtf` keeps its original: stored unchanged in the document's folder as `source.odt` or `source.rtf`, and removed with the document. The new `.docx` is its `original.docx`, so Versions still works. Changes D28 | Asked by the owner (Dec 23 2026). The app keeps documents in its own folders (6.6), so "beside" means in the same folder there |
| D31 | After every conversion a warning says the file is a converted copy, that the original is kept, and counts what was not brought over and what was simplified, by kind. A file that cannot be converted is refused with a message and nothing is stored | Asked by the owner (Dec 23 2026). Always shown, so a converted copy is never mistaken for the original |
| D32 | RTF is read by our own scanner in plain C (`WERTFScan`), not by Apple's RTF reader. Lists keep their bullet or number as text. Code pages 874 and 1250 to 1258 and Unicode are read; the old East Asian code pages are not (most files also hold the Unicode) and are reported | The PC tests can then run it (D5). RTF lists are hard to map back to real lists; text keeps their look |
| D33 | Files over 20 MB are not converted; the refusal says so | The reader and writer hold the file, what was read and the new .docx at once, on an iPad 3 with 1 GB. Not measured: change it after the owner tries a large file |

---

## 5. How a .docx works (the minimum to know)

```
document.docx  (a zip file)
├── [Content_Types].xml          what type each part is
├── _rels/.rels                  says which part is the main document
└── word/
    ├── document.xml             THE TEXT
    ├── styles.xml               Normal, Heading 1, ...
    ├── numbering.xml            bullets and numbered lists
    ├── settings.xml             options, including protection
    ├── header1.xml, footer1.xml, footnotes.xml, comments.xml
    ├── media/image1.png         pictures
    └── _rels/document.xml.rels  links ids such as rId5 to pictures and web links
```

Inside `document.xml`:

```xml
<w:document ...namespaces...>
  <w:body>
    <w:p>                                  a paragraph: a BLOCK
      <w:pPr>                              paragraph properties
        <w:pStyle w:val="Heading1"/>
        <w:jc w:val="center"/>
      </w:pPr>
      <w:r>                                a run: text that looks the same
        <w:rPr><w:b/></w:rPr>              run properties: bold
        <w:t>Hello</w:t>
      </w:r>
    </w:p>
    <w:tbl>...</w:tbl>                     a table: also a BLOCK
    <w:sectPr>...</w:sectPr>               page size and margins
  </w:body>
</w:document>
```

**Units:** most distances are twips (20 per point). Font sizes are half-points (`w:sz="24"` is 12 pt). Picture sizes are EMU (12,700 per point).

**How a run's look is worked out**, later wins:

1. Document defaults (`docDefaults` in `styles.xml`)
2. The paragraph's style, following `basedOn` upwards
3. The run's character style (`rStyle`)
4. The run's own properties

Bold, italic, caps and similar are **toggles** between styles: bold in both the paragraph style and the character style cancels out. For paragraphs, list-level indents apply after the style and before direct settings.

---

## 6. Architecture

### 6.1 The flow

```
 OPEN                                                          SAVE
 file.docx                                                     file.docx
    |                                                             ^
 WEPackage: unzip, find main part                    WESaver: raw-copy zip, verify, swap
    |                                                             ^
 WEBlockIndex: byte range of every block             WEBodyWriter: original bytes, or
    |                                                  regenerated bytes if changed
 WEParagraph: runs + atoms + raw properties                       ^
    |                                                             |
 WEStyles, WENumbering: work out the look            compare each paragraph with its original
    |                                                             ^
 ============ Core (tested on the PC) above / UI (seen on the iPad) below ============
    |                                                             |
 WETextBuilder: attributed text  --->  WETextView (typing)  --->  snapshot of paragraphs
```

### 6.2 The parts

| Class | Job |
|---|---|
| `WEXMLScanner` | Walks XML bytes and reports each tag, its attributes and its exact position |
| `WEPackage` | Opens the zip, checks it, finds parts and relationships, decides if the file is editable |
| `WEBlockIndex` | The byte range and kind of each direct child of `w:body` |
| `WEParagraph` | One paragraph: its original bytes, property bytes, text runs, atoms and markers |
| `WEStyles`, `WENumbering`, `WETheme` | Turn style names and list ids into actual looks and labels |
| `WEProperties` | Add, change or remove one property in raw property bytes, in the order the standard requires |
| `WEBodyWriter` | Builds the new `document.xml` from original and regenerated blocks |
| `WESaver` | Writes the new zip, verifies it, swaps it in, keeps versions |
| `WEDocumentStore` | The list of documents, their versions and last positions |
| `WETextBuilder` (UI) | Paragraphs to attributed text, and back to a snapshot |
| `WETextStorage`, `WETextView` (UI) | Typing, locked areas, undo recording |

### 6.3 Three kinds of content

| Kind | Examples | On screen | When saving |
|---|---|---|---|
| **Editable** | Text, tabs, line breaks, links, formatting | Normal text | Regenerated only if changed |
| **Atom** (a sealed object inside an editable paragraph) | Picture, footnote mark, simple field, equation, text box | Shown or a small labelled box. Can be deleted, not edited | Its original bytes are written back |
| **Locked block** | Table, table of contents, content control, paragraph with tracked changes | Shown greyed, tap says why | Original bytes |

**Markers** have no visible size: bookmark starts and ends, comment ranges. They are stored with a text position. If their text is deleted they move to the nearest remaining place, never vanish, so pairs stay complete.

**Section breaks** hide inside a paragraph's properties (`w:sectPr`). That paragraph's text can be edited or emptied, but in version 1 the paragraph itself cannot be removed or merged. The sample document has 208 of them, so this rule matters.

### 6.4 The save method, and proof that it works

1. Take a snapshot of the paragraphs on screen. Each one remembers which original block it came from.
2. For each: if text, looks, atoms and markers all equal the original, **write the original bytes**. Otherwise regenerate it from its raw properties, its text and its atoms' original bytes. So undoing an edit brings back the exact original.
3. Join the blocks with the untouched beginning and end of the file.
4. Build a new zip. Every other part is copied **still compressed**, without unpacking.
5. **Verify** the new file: open it again, check every checksum, check the XML is well-formed, check the block count and text match the screen.
6. Only then swap it in with a single rename. If anything fails, the old file is untouched and the app says so.

A pasted or duplicated paragraph is written as new, without its old unique ids (`w14:paraId`), because Word expects those to be unique.

**Tested Dec 22 2026** with a Python prototype on two versions of a real document (1.45 MB of XML, 1,484 and 1,497 paragraphs):

| Check | Result |
|---|---|
| Split and rejoin without edits | Byte-identical |
| Edit one paragraph (first, middle, last) | Only that paragraph's bytes differ |
| New zip | Valid, all other parts identical |
| Scanner without an XML library | Same positions as a real XML parser |
| Same file through libxml2 | Not identical |

This proves the method, not the app. The prototype was not kept.

### 6.5 Files the app opens read-only or refuses

| Case | What happens |
|---|---|
| Password-protected, or an old `.doc` (starts with bytes `D0 CF 11 E0`) | Refused with a clear message |
| Damaged zip or XML | Refused, never "repaired" silently |
| Digitally signed | Read-only: editing would break the signature |
| Protected in `settings.xml` | Read-only |
| Macros (`.docm`) | Read-only in version 1 |
| "Strict" format, or an unusual namespace prefix or text encoding | Read-only in version 1 |
| Very large (limit set in Phase 0) | Read-only, with a message |

"Save a copy" stays available for read-only files, as an exact copy.

### 6.6 Where files live

```
App/Documents/Docs/<id>/current.docx      the document
App/Documents/Docs/<id>/original.docx     as first imported, never changed
App/Documents/Docs/<id>/versions/         the state before each of the last 5 editing sessions
App/Documents/docs.json                   list, titles, last position
/var/mobile/Media/WordEditor/Inbox/       PC to iPad over USB
/var/mobile/Media/WordEditor/Outbox/      iPad to PC over USB
```

The USB tools cannot reach a fake-signed app's private folder, which is why the Media folder is used (found while building Vidya). The app's private data survives a reinstall with the same bundle id, but **deleting the app deletes the documents**. Export first.

---

## 7. The app you will see

```
 Documents                         A document
┌──────────────────────────┐      ┌───────────────────────────────────┐
│ Documents         +  ⌕   │      │ ‹ Docs   Title   ☰ ⌕ ⇪   [Edit]  │
│ ┌────┐ ┌────┐ ┌────┐     │      │                                   │
│ │    │ │    │ │    │     │ tap  │   Heading                         │
│ └────┘ └────┘ └────┘     │ ───► │   Text flows to the screen width  │
│ Report  Letter  Book     │      │   ┌─────────────────────────┐     │
│ today   Monday  Dec 3    │      │   │ Table (locked)          │     │
└──────────────────────────┘      │   └─────────────────────────┘     │
                                  ├───────────────────────────────────┤
  ☰ headings  ⌕ find  ⇪ export    │ ↶ ↷ Style▾ B I U ≡ • 1. ⇥ A🔗🖼 │  while editing
                                  │ [ keyboard ]                      │
                                  └───────────────────────────────────┘
```

- **Reading mode** by default. **Edit** shows the keyboard and the format bar. **Done** saves and returns.
- The title shows "Saved", "Saving..." or "Not saved", so you never have to guess.
- The format bar shows the state at the cursor: B is lit inside bold text.
- With a hardware keyboard: Cmd+B, I, U, Z, Shift+Cmd+Z, S, F.
- Icons are drawn by us. Nothing is copied from Word: no icons, artwork or wording.

---

## 8. The phases

Every phase lists: the goal, the tasks, **what you do**, and **done when**. Do not start a phase until the previous "done when" is met. Commit after each task.

### Phase 0: Setup and speed test (S)

**Goal:** find out early whether typing in a long document is fast enough. This is the biggest unknown, and the answer shapes Phase 4.

| Task | Detail |
|---|---|
| 0.1 | `git init`, copy the Vidya build and test files, new bundle id, icon, `.gitignore` with `samples/` and `*.ipa` |
| 0.2 | First test green on the PC. Empty app installs and opens on the iPad |
| 0.3 | Speed-test app: generated text shaped like the sample document (1,500 paragraphs, 14,000 looks) in an editable `UITextView` using our own `NSTextStorage`. It logs open time, time per keystroke at the start, middle and end, scrolling stalls and memory |
| 0.4 | Undo test in the same app: our own undo with typing, autocorrect, an Asian keyboard, dictation, paste and bold |
| 0.5 | Write the results in `progress/phase-0.md` and choose A, B or C |

| Choice | When | Meaning |
|---|---|---|
| **A** | Targets met | One text view holds the whole document |
| **B** | Opening or typing too slow | Edit one part at a time (about 300 paragraphs), split at headings |
| **C** | Both fail | Our own text view on `UITextInput`, as Word does. Much bigger: re-plan before starting |

**Targets:** key press to screen under 50 ms, first text under 3 s, no freeze over 0.25 s, memory under 200 MB.

**You do:** re-run Carbon if needed, open the app, wait for the automatic part, type for a minute, say how it felt.
**Done when:** the numbers are in `progress/phase-0.md` and A, B or C is chosen.

### Phase 1: Safe file core (M, PC only)

**Goal:** open and save any `.docx` without harming it. No interface.

| Task | Detail |
|---|---|
| 1.1 | `WEXMLScanner`: tags, attributes, positions, comments, CDATA, entities. Refuse document type declarations and extreme nesting |
| 1.2 | `RDZipArchive`: give out an entry's raw compressed bytes and its checksum |
| 1.3 | `WEPackage`: find the main part through `_rels/.rels` (never assume the path), relationships, content types, the checks in 6.5 |
| 1.4 | `WEBlockIndex`: blocks and byte ranges |
| 1.5 | Zip writer: raw copy for unchanged parts. Sizes go in the entry header, so clear flag bit 3 |
| 1.6 | `WEBodyWriter` and `WESaver`: join, verify, swap, versions |
| 1.7 | PC command-line tool `wecheck`: open, save, report differences |
| 1.8 | Failure tests: disk full, app killed mid-save, damaged input. The old file must survive each one |

**Done when:** saving with no edits keeps every part's content identical, one edit changes one block, every failure test leaves the original intact, and LibreOffice opens the results.

### Phase 2: Document model (L, PC only)

**Goal:** understand paragraphs well enough to show them, change them and write them back.

| Task | Detail |
|---|---|
| 2.1 | `WEParagraph` reading: runs, tabs, breaks, special hyphens, links, atoms, markers. Decide editable or locked |
| 2.2 | `WEStyles`: defaults, `basedOn` chains (guard against loops), toggles, theme fonts and colours |
| 2.3 | `WENumbering`: bullets and numbers at 9 levels, restarts, custom formats |
| 2.4 | `WEParagraph` writing: escaping, `xml:space="preserve"`, dropping characters XML forbids |
| 2.5 | `WEProperties`: set or remove one property. **Order matters**: Word can reject a file whose properties are out of order (Appendix A) |
| 2.6 | Operations: insert, delete, split, merge, apply a look to a range, change style, join and leave lists |
| 2.7 | Fields: inside one paragraph it becomes an atom. Across paragraphs (table of contents) they are all locked |
| 2.8 | Random-edit test: thousands of random operations on test documents, then save, reopen and compare |

**Done when:** all tests pass, the random test runs clean, and LibreOffice shows the same text and formatting for edited files.

### Phase 3: Viewer app (M)

**Goal:** the first useful app. Read your documents on the iPad.

| Task | Detail |
|---|---|
| 3.1 | Documents screen: grid, title, date, delete with confirmation, rename |
| 3.2 | Getting files in: USB inbox with `push-doc.sh`, and "Open in..." from Mail, Drive and OneDrive |
| 3.3 | `WETextBuilder`: looks, alignment, spacing, indents, list labels, links, highlights |
| 3.4 | Fonts: bundle **Carlito** (replaces Calibri) and **Caladea** (replaces Cambria), both free, with their licence files |
| 3.5 | Pictures, decoded off the main thread at screen size |
| 3.6 | Locked blocks. Tables shown as a simple read-only grid |
| 3.7 | Headings list, find in document, remember the last position |
| 3.8 | Clear messages for refused and read-only files |

**You do:** send three or four real documents and say what looks wrong.
**Done when:** the sample opens within the target, scrolls without visible stutter, and your documents are readable.

### Phase 4: Text editing (L)

**Goal:** type and save with confidence.

| Task | Detail |
|---|---|
| 4.1 | Edit and Done, cursor, typing in the look at the cursor |
| 4.2 | Enter splits, Backspace merges. The section-break rule from 6.3 |
| 4.3 | Locked areas refuse edits and explain why. Deleting one needs a deliberate confirmation |
| 4.4 | Undo and redo: typing grouped by word, everything else one step |
| 4.5 | Copy, cut and paste: inside the app with formatting, from elsewhere as plain text |
| 4.6 | Autosave 2 s after typing stops, at most every 15 s, and always when leaving the app |
| 4.7 | Versions screen: view, restore, restore the original |
| 4.8 | Getting files out: share sheet, and "Send to PC" with `pull-docs.sh` |
| 4.9 | iOS spelling underline, find and replace |

**You do:** write a real page of text, then check the file on the PC.
**Done when:** an hour of real use loses nothing, killing the app mid-typing loses at most the last 15 seconds, and files open in LibreOffice.

### Phase 5: Formatting (L)

**Goal:** everyday documents without needing another app.

| Task | Detail |
|---|---|
| 5.1 | Format bar: bold, italic, underline, strikethrough, super and subscript, clear formatting |
| 5.2 | Font, size, colour, highlight |
| 5.3 | Styles: Normal, Title, Headings 1 to 3 and those in the document |
| 5.4 | Alignment, indents, line and paragraph spacing |
| 5.5 | Bullets and numbering, indent levels, continue or restart |
| 5.6 | Links: add, edit, remove |
| 5.7 | Pictures: insert from Photos, resize, delete. Shrink huge photos first |
| 5.8 | New document from our own blank template, page break |
| 5.9 | Hardware keyboard shortcuts |

Adding a link or picture also changes `document.xml.rels`, `[Content_Types].xml` and `word/media/`. Adding the first list may create `numbering.xml`. Each needs its own test.

**You do:** write one complete document only on the iPad.
**Done when:** that document looks right in LibreOffice and, if you can check it, in real Word.

### Phase 6: Hardening, version 1.0 (M)

**Goal:** safe for daily use.

| Task | Detail |
|---|---|
| 6.1 | Run the Core tests on the iPad itself |
| 6.2 | Long session: an hour of editing while recording memory |
| 6.3 | A wide set of documents from different programs: Word, Google Docs, LibreOffice |
| 6.4 | Speed work, only where the numbers show a need |
| 6.5 | Accessibility labels, larger interface text, both orientations |
| 6.6 | Walk the whole device checklist together |
| 6.7 | Short user guide, `handoff.md`, tag `v1.0` |

**Done when:** a week of your normal use without a lost or damaged document.

**This is a good place to stop.** Later phases are worth doing only if you miss them.

### Phase 7: Pages and PDF (M)

| Task | Detail |
|---|---|
| 7.1 | Page preview: paper size, margins and breaks from the section settings |
| 7.2 | Headers, footers and page numbers shown, not edited |
| 7.3 | Export to PDF, print through AirPrint |
| 7.4 | Page setup: size, orientation, margins |

Page breaks will be close to Word's, **not identical**. Exact matching is the hardest part of any word processor.
**Done when:** the PDF matches the preview page for page.

### Phase 8: Tables (L)

| Task | Detail |
|---|---|
| 8.1 | Better display: borders, widths, merged cells, shading |
| 8.2 | Tap a cell to edit its text, using the same paragraph code |
| 8.3 | Insert a table, add and remove rows and columns |

iOS 9's text system has no tables, so each is drawn by our own view. The byte method extends one level down: only the edited cell's paragraph changes.
**Done when:** editing one cell leaves the rest of the table byte-identical.

### Phase 9: Optional extras (L)

Pick only what you need: comments (read, then write), tracked changes (show, accept, reject), editing headers and footers, footnotes, `.odt` or `.rtf` import, read aloud, dark theme. Plan each one separately when we get there.

---

## 9. How we test

| Level | What | Where |
|---|---|---|
| Core tests | Every rule in `src/Core/`, written before the code | PC, in seconds |
| Break it on purpose | Remove a guard, and a test must fail (`tools/mutate.py`) | PC |
| Random edits | Thousands of operations, then the invariants below | PC |
| LibreOffice | `soffice --headless --convert-to pdf` on our output | PC |
| **Real Word** | The owner opens a few saved files: no repair message, looks right | At the end of Phases 1, 2, 4 and 5 |
| Device tests | Same Core tests on Apple's own Foundation | iPad, you open the app once |
| By hand | `docs/device-checklist.md` | iPad, together |

**Invariants. These must always hold:**

1. Save without edits: every part's content is identical.
2. An edit changes only the blocks it touched.
3. Reopening a saved file gives the same text and looks as the screen.
4. Every id used in the text exists in the relationships.
5. A failed save leaves the old file as it was.

**Test documents:** small ones we make ourselves live in `tests/fixtures/`. The owner's real documents go in `samples/`, which is never committed.

When reporting, always separate **"tested on the PC"** from **"seen working on the iPad"**.

---

## 10. Risks

| Risk | Likelihood | What we do |
|---|---|---|
| Long documents too slow to type in | Medium | Phase 0 measures it first. Plans B and C are ready |
| A bug damages a document | Low, but the worst outcome | Byte splicing, verify before swap, original always kept |
| Undo misbehaves with autocorrect or Asian keyboards | Medium | Phase 0 tests it. One recording point in `WETextStorage` |
| Word rejects a file LibreOffice accepts | Medium | Follow the property order. The owner opens files in real Word at the end of Phases 1, 2, 4 and 5 |
| PC tests pass but the iPad differs | Medium | Run Core tests on the iPad in Phases 2, 4 and 6 |
| Low memory closes the app | Medium | Pictures at screen size, free caches on warning, autosave |
| Plan grows endlessly | High | Phase 6 is a real finish line. New ideas go to Phase 9 |

---

## 11. Traps we already know about

**The device (learned with Vidya)**
- Nothing over a few hundred milliseconds on the main thread. iOS kills an app that blocks it (`0x8badf00d`).
- Logs: `idevicesyslog --syslog-relay -m 'WE '`. The default mode fails on iOS 9. Start our log lines with `WE `.
- "No device found" usually means a reboot, a locked iPad, or another session restarting `usbmuxd`. Check `idevice_id -l`.
- Avoid web views for documents: too slow on this iPad.

**Core code (because of the PC test tools)**
- No blocks, no `@(n)` or `@YES`, no `array[i]` or `dict[key]`. Use the long forms.
- Declare instance variables in the `@interface`, and write `@synthesize`.
- No `strong` or `weak` in properties: use `retain`, `copy` or `assign`.
- Full list: `../reader-ipad3/docs/plan.md`, "Core rules".

**Word files**
- `<w:b w:val="0"/>` means **not** bold. `<w:b/>` means bold.
- Searching for `<w:t` also finds `<w:tab>`, `<w:tbl>` and `<w:tabs>`. Compare whole tag names. (This fooled our own prototype.)
- One word can be split over many runs. The sample has a paragraph with 126.
- Text without `xml:space="preserve"` loses its outer spaces.
- Positions are UTF-8 bytes in the file but UTF-16 units in `NSString`. Never mix them.
- `mc:AlternateContent` holds the same object twice. Show one, keep both.

---

## 12. Rules for working on this

1. **Test first**, then the smallest code that passes. Commit each step apart: `test:` (may fail, this is the red step), `feat:`, `fix:`, `refactor:`, plus `build:` and `docs:`. Every commit except a red `test:` must pass `make format-check test-core`.
2. Keep logic out of screens. If it can be wrong, it belongs in `src/Core/`.
3. Do not copy code, artwork or text from Word. Do not decompile it. Build from the public standard (ECMA-376) and our own tests.
4. WordCraft (MIT or Apache-2.0) may be used as a reference. If we copy any code, record it and its licence. **Do not contribute our work back**: their rules exclude anyone who has read Word's install.
5. The user runs anything with `sudo` and types their own passwords.
6. Push or publish only when asked.
7. End every session by updating `PROGRESS.md` and the current phase's file.

**Answered:** the owner can open test files in real Word (Dec 22 2026).

### Questions for the owner

Work continues with the default until you say otherwise.

| Question | Default |
|---|---|
| What should the app be called? | "Word Editor", bundle id `dev.local.wordeditor` |
| Do you use tables a lot? If yes, Phase 8 moves before Phase 7 | Rarely |
| Do your documents use comments or tracked changes? | No |
| How do files usually reach the iPad? | USB, plus "Open in..." |

---

## 13. Glossary

| Word | Meaning |
|---|---|
| Atom | A sealed object inside a paragraph, such as a picture. Kept as original bytes |
| Block | A direct child of the document body: a paragraph or a table |
| Core | Our logic without any screens, testable on the PC |
| Locked | Visible but not editable, and saved unchanged |
| Marker | An invisible position, such as a bookmark |
| Part | One file inside the `.docx` zip |
| Relationship | An id such as `rId5` pointing to a picture or link |
| Run | A stretch of text with the same look |
| Section | A group of pages with the same size and margins |
| Splice | Replace a range of bytes and leave the rest alone |
| Theos | The tool that builds iOS apps on Linux |
| TextKit | Apple's text layout system, behind `UITextView` |

---

## Appendix A: property order

From the standard. Task 2.5 compared it with a partial reading of the public schema (`wml.xsd` as shipped in python-docx) and found no difference. Real Word is the real test.

**Run (`w:rPr`):** rStyle, rFonts, b, bCs, i, iCs, caps, smallCaps, strike, dstrike, outline, shadow, emboss, imprint, noProof, snapToGrid, vanish, webHidden, color, spacing, w, kern, position, sz, szCs, highlight, u, effect, bdr, shd, fitText, vertAlign, rtl, cs, em, lang, eastAsianLayout, specVanish, oMath

**Paragraph (`w:pPr`):** pStyle, keepNext, keepLines, pageBreakBefore, framePr, widowControl, numPr, suppressLineNumbers, pBdr, shd, tabs, suppressAutoHyphens, kinsoku, wordWrap, overflowPunct, topLinePunct, autoSpaceDE, autoSpaceDN, bidi, adjustRightInd, snapToGrid, spacing, ind, contextualSpacing, mirrorIndents, suppressOverlap, jc, textDirection, textAlignment, textboxTightWrap, outlineLvl, divId, cnfStyle, rPr, sectPr, pPrChange

## Appendix B: the sample document

`../The Broken Buddha.docx`, our long-document test:

| Measure | Value |
|---|---|
| `document.xml` | 1.45 MB |
| Paragraphs | 1,484 |
| Runs | 14,026, up to 126 in one paragraph |
| Section breaks inside paragraphs | 208 |
| Paragraphs with pictures or drawings | 72 |
| Paragraphs with links | 34 |
| Tables, fields, content controls | none |

It covers length and sections well, but not tables, fields or tracked changes. Those need our own test files.
