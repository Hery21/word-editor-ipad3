# Checks only the owner can do

Work carries on without these. Tick one and say what you saw; a problem found here comes first.

## iPad

Plug in the iPad, and run Carbon again if it was rebooted.

- [ ] **Speed test (Phase 0, decides how the screen is built).** The installed **Word Editor** is this test. Steps are in [phase-0.md](phase-0.md).
- [x] **Core tests on the iPad** (Dec 22 2026: 168 tests, 0 failed; the one test left out kills its own process and runs on the PC only). To repeat: After the speed test, run `DEVICE_TESTS=1 ./deploy.sh`, open the app and wait for the report. It should end with `0 failed`. The report is also saved as `/WordEditor/core-tests.txt`. This build replaces the speed test.

## Real Word (Phases 1 and 2)

The files are on the Linux PC in `samples/check-in-word/` (private, not in git). Each should open with no repair message. There is the same set for `broken-buddha-2`.

- [ ] `broken-buddha.same.docx`: looks like the original
- [ ] `broken-buddha.edited.docx`: one paragraph near the middle ends in `[wecheck]`
- [ ] `broken-buddha.rewritten.docx`: **every paragraph rebuilt by us**; it should look like the original, 209 pages in LibreOffice
- [ ] `broken-buddha.operations.docx`: near the middle, a paragraph starts with a bold `[bold]` and is split in two; the second part is centred

## Decisions and housekeeping

- [ ] Push the branches when you want them on GitHub: `git push -u origin wip/phase-1 wip/phase-2`
- [ ] Say when `wip/phase-2` should be merged into `main`
