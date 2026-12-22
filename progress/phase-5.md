# Phase 5: Formatting

Details: `PLAN.md`, section 8, Phase 5. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

Built and installed (branch `wip/phase-5`). The logic is tested on the PC and a document using every feature looks right in LibreOffice. **The screens have not been used by hand.**

## Tasks

- [~] **5.1** Format bar. *Missing: tried by the owner*
- [~] **5.2** Font, size, colour, highlight. *Missing: tried by the owner*
- [~] **5.3** Styles. *Missing: tried by the owner*
- [~] **5.4** Alignment and spacing. *Missing: tried by the owner*
- [~] **5.5** Lists. *Missing: tried by the owner*
- [~] **5.6** Links. *Missing: tried by the owner*
- [~] **5.7** Pictures. *Missing: tried by the owner*
- [~] **5.8** New document. *Missing: tried by the owner*
- [~] **5.9** Keyboard shortcuts. *Missing: tried by the owner*

## Done when

- [ ] A document written only on the iPad looks right in LibreOffice
- [ ] The same document looks right in real Word

## Log

Newest first.

- **Dec 23 2026:** self test on the iPad with formatting, lists, a link, a picture, resizing and clearing: 47 of 47. The copy saved there passes `wecheck` and opens in LibreOffice.
- **Dec 23 2026:** 5.1 to 5.9 built. Core: `WEFormat` (formatting over the editor), `WEParts` (links, pictures, list definitions, the blank document), several parts per save and in the recovery file; 183 tests. `wecheck -f` writes `features.docx`, which LibreOffice shows with every feature. UI: a bar above the keyboard with menus, pictures from Photos, a + button for new documents, Command-B, I, U, Z, F.

## Known limits

- The style menu lists at most 14 styles.
- With nothing selected, only character formatting waits for the next typing; the look of the paragraph mark is not changed.
- A picture that is undone or deleted stays inside the file, unused.
- Tables cannot be made or changed (Phase 8).
