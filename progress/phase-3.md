# Phase 3: Viewer app

Details: `PLAN.md`, section 8, Phase 3. Overview: [PROGRESS.md](../PROGRESS.md).

## Where it stands

The reader works on the iPad (branch `wip/phase-3`): the owner's document looks right, and headings, search and scrolling work. A few things are not yet seen (marked below). Phase 4, editing, is next.

## Tasks

- [~] **3.1** Documents screen. *Not yet seen: rename and delete*
- [~] **3.2** Getting files in. *Not yet seen: "Open in" from another app (USB works)*
- [x] **3.3** `WETextBuilder`
- [x] **3.4** Free fonts
- [x] **3.5** Pictures
- [~] **3.6** Locked blocks and read-only tables. *Not yet seen: a document with a table or a content control*
- [~] **3.7** Headings, find, last position. *Not yet seen: coming back to the last position*
- [~] **3.8** Messages for refused files. *Not yet seen: a refused file*

## Done when

- [x] The long document opens within the target time
- [x] It scrolls without visible stutter
- [x] The owner's documents are readable

## Log

Newest first.

- **Dec 23 2026:** owner: scrolling is smooth after waiting. By hand: 13 of 97 frames late while the text was still being laid out, **1 of 524** afterwards. Laying out takes 5.7 to 7.1 s (the 18.5 s above was a single slower run), longest slice 41 ms. Left as it is: scrolling is a little uneven for the first few seconds after opening.
- **Dec 23 2026:** automatic scroll on the iPad, after all text was laid out: 200 frames, **0 late**, so drawing justified text keeps up. Laying out all 365,100 characters took 18.5 s (longest slice 84 ms). Likely cause of the lag: scrolling while that is still going on. To confirm by hand: scroll after 30 s. (The second, left-aligned run had one 4.4 s frame from re-setting the text; it says nothing about scrolling.)
- **Dec 23 2026:** owner: headings and search work, matches sometimes still behind the keyboard, scrolling still laggy (by hand: 71 of 475 frames late, worst 267 ms, taken before the text was laid out). Changed: the text view now ends above the keyboard; scroll reports keep a history; a `bench` file in `/WordEditor` makes the app scroll by itself, justified and then left aligned.
- **Dec 23 2026:** the owner: looks right; scrolling lags, headings jump only sometimes, search does not work (needs a second tap, matches hide behind the keyboard). Changed: jumps lay out everything before the target; the text is laid out ahead in slices (D19); a find bar under the title with count, previous and next, and search as you type; room is made for the keyboard; scroll frame times are written to `/WordEditor/scroll.txt`. **Not yet seen.**
- **Dec 22 2026:** first opening of the 1,485-block document on the iPad 3: 36 s. Caching looks and fonts: 5.9 s. Showing the first 80 blocks before building the rest: **first text 2.48 s** (reading 1.76 s of it), all of it 5.9 s, adding the rest froze 0.07 s. How it looks and scrolls is still the owner's to check.
- **Dec 22 2026:** first reader: `WEDocument` and `WEDocumentStore` (Core, tested), `WETextBuilder`, documents list, reader with headings, find and last position, Carlito and Caladea, "Open in", `push-doc.sh`. The Phase 0 speed test screen is gone.

## Differences from the plan, and known limits

- The documents screen is a list, not a grid.
- A table is drawn one row at a time as a picture, with equal columns; its text cannot be found or selected.
- Text boxes show their words in line; drawn shapes show as a small square.
- Pictures and tables are sized when the document opens and keep that size after rotating.
- Headers, footers and footnote text are not shown.
