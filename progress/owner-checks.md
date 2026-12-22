# Checks only the owner can do

Work carries on without these. Tick one and say what you saw; a problem found here comes first.

## iPad

Plug in the iPad, and run Carbon again if it was rebooted.

- [x] **Speed test (Phase 0).** Plan A chosen on the automatic numbers (D18).
- [x] **Core tests on the iPad** (Dec 22 2026: 168 tests, 0 failed; the one test left out kills its own process and runs on the PC only). To repeat: After the speed test, run `DEVICE_TESTS=1 ./deploy.sh`, open the app and wait for the report. It should end with `0 failed`. The report is also saved as `/WordEditor/core-tests.txt`. This build replaces the speed test.

- [ ] **The reader (Phase 3).** Open **Word Editor**; "broken-buddha" should be in the list. Say what looks wrong.
  - It opens (seen: first text in 2.5 s, Dec 22 2026)
  - Scrolling is smooth; pictures and headings look right
  - **Headings** and search jump to the right place
  - Close the document and open it again: you are back where you were

## Real Word (Phases 1 and 2)

The files are on the Linux PC in `samples/check-in-word/` (private, not in git). Each should open with no repair message. There is the same set for `broken-buddha-2`.

- [ ] `broken-buddha.same.docx`: looks like the original
- [ ] `broken-buddha.edited.docx`: one paragraph near the middle ends in `[wecheck]`
- [ ] `broken-buddha.rewritten.docx`: **every paragraph rebuilt by us**; it should look like the original, 209 pages in LibreOffice
- [ ] `broken-buddha.operations.docx`: near the middle, a paragraph starts with a bold `[bold]` and is split in two; the second part is centred

## Decisions and housekeeping

- [ ] Push the branches when you want them on GitHub: `git push -u origin wip/phase-1 wip/phase-2`
- [ ] Say when `wip/phase-2` should be merged into `main`
