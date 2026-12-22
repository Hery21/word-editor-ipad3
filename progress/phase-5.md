# Phase 5: Formatting

Details: `PLAN.md`, section 8, Phase 5. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

The owner tried formatting on the iPad and it looks right (branch `wip/phase-5`). Keyboard shortcuts are untried.

## Tasks

- [x] **5.1** Format bar
- [x] **5.2** Font, size, colour, highlight
- [x] **5.3** Styles
- [x] **5.4** Alignment and spacing
- [x] **5.5** Lists
- [x] **5.6** Links
- [x] **5.7** Pictures
- [x] **5.8** New document
- [~] **5.9** Keyboard shortcuts. *Not yet tried: needs a hardware keyboard*

## Done when

- [ ] A document written only on the iPad looks right in LibreOffice
- [ ] The same document looks right in real Word

## Log

Newest first.

- **Dec 23 2026:** the owner tried it: everything looks right.
- **Dec 23 2026:** self test on the iPad with formatting, lists, a link, a picture, resizing and clearing: 47 of 47. The copy saved there passes `wecheck` and opens in LibreOffice.
- **Dec 23 2026:** 5.1 to 5.9 built. Core: `WEFormat` (formatting over the editor), `WEParts` (links, pictures, list definitions, the blank document), several parts per save and in the recovery file; 183 tests. `wecheck -f` writes `features.docx`, which LibreOffice shows with every feature. UI: a bar above the keyboard with menus, pictures from Photos, a + button for new documents, Command-B, I, U, Z, F.

## Known limits

- The style menu lists at most 14 styles.
- With nothing selected, only character formatting waits for the next typing; the look of the paragraph mark is not changed.
- A picture that is undone or deleted stays inside the file, unused.
- Tables cannot be made or changed (Phase 8).
