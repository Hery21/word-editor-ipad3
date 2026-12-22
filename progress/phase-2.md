# Phase 2: Document model

Details: `PLAN.md`, section 8, Phase 2. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

All tasks built and checked on the Linux PC (branch `wip/phase-2`, which includes `wip/phase-1`). **Waiting for the owner:** real Word and the iPad ([owner-checks.md](owner-checks.md)).

## Tasks

- [x] **2.1** Reading paragraphs
- [x] **2.2** `WEStyles`
- [x] **2.3** `WENumbering`
- [x] **2.4** Writing paragraphs
- [x] **2.5** `WEProperties`
- [x] **2.6** Editing operations
- [x] **2.7** Fields
- [x] **2.8** Random-edit test

## Done when

- [x] All tests pass and the random test runs clean
- [x] LibreOffice shows the same text and formatting
- [ ] The owner checks edited files in real Word

## Log

Newest first.

- **Dec 22 2026:** the Core tests run on the iPad 3 (iOS 9.3.6): 168 tests, 0 failed.
- **Dec 22 2026:** 2.1 to 2.8 built, test first. `WEParagraph` (read, write, lock), `WEParagraphEdit` (operations), `WEProperties` and `WEElement`, `WEStyles`, `WENumbering`, `WESaveParagraphs`. 169 tests; about 7,000 random edits with 180 save and reopen rounds. On both real documents: every paragraph rebuilt from the model renders the same in LibreOffice (text, formatting, 209 pages), and the 42 list labels match LibreOffice's.
  - Found by the real document, not by the unit tests: `xml:space="preserve"` declared on an outer element was ignored, so space-only runs lost their space. Fixed, with a test.
  - Removing or emptying a paragraph that ends a section is refused by the body writer, whoever asks.

## Known limits

- Theme colours use the fallback value Word writes beside them. East Asian and right-to-left fonts, and table styles, are not worked out.
- Formatting a range does not change the paragraph mark's own look.
- The property order was checked against a partial reading of the public schema; real Word is the real test.
