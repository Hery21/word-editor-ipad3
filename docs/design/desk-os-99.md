# Desk OS '99: the app's own look (design reference)

For the next session that picks up the UI design. Started Dec 23 2026 on the owner's Windows PC. **Status: the look is chosen. How to build it is not, and nothing has been built.** No decision number exists yet. The switch to our own UI parts is to be recorded as **D34** in PLAN.md once the design plan is approved.

Pictures, in this folder:
- `concepts-4-panels.png`: the four first concepts. Panel 1 (top left) is the one chosen.
- `desk-os-99-sheets.png`: seven sheets (components, documents, editing, overlays, print layout, dark reader, app icon). **This is the main reference.**

Both are generated images, not pixel-exact art. Read them for intent; take measurements from the spec below.

## What the owner asked for

- Every part of the app's own UI is drawn by us: buttons, bars, menus, pop-ups, lists, dialogs. No stock iOS look.
- The style is the owner's personal aesthetic, "Soft Pixel Nostalgia": real hand-placed pixel art, 1990s game sprites crossed with dreamy Y2K electronics, quiet deadpan humour, a fictional retro OS that grew into modern software. Avoid glossy 3D, neon, glow, smooth vector flat design, kawaii mascots and real logos.
- The owner's way of working on visuals: propose 3 to 5 concepts, recommend one, then wait for their pick. Do not generate images unless asked. On feedback, keep what they like and change only what they name.
- They also want **pages and PDF** (phase 7): see the pages on the iPad, then send a PDF to the PC that looks like Word.

## Decided by the owner

1. **Concept: Desk OS '99**: cream windows, plum-brown outlines, chunky raised buttons, notched corners.
2. **Orange stays** as the frame and accent colour (`#D9733F`), even though it is not in the owner's original palette. Asked and answered: they chose orange over lavender frames.
3. The TVA (Loki) and Fantastic Four retro-tech ideas were raised and then **not taken**. The owner chose the sheet as drawn.

## Calls made in the session (the owner has seen them and not objected; still open to change)

- **Close box only where something closes** (dialogs, the comments panel, the page screen). No minimise or maximise boxes: on an iPad they would do nothing.
- **Tap areas are at least 44 pt.** The art keeps its proportions; the touch area grows around it. This conflicts with the spec's row heights (about 10 art px = 20 pt), so list and menu rows need padding. Settle it in the design plan.
- **Pressed is blue (`#86B3D6`) everywhere.** The sheets also show an orange pressed state on the dark theme; that is treated as a generator inconsistency.
- **Send to PC sends at once,** as it does today. The "Confirm Send to PC" dialog on the sheet is an invention of the generator and is not wanted.
- **The page screen stacks pages in a column** you scroll, like Word's Print Layout (sheet 5 drew them in a row with arrows). Its "Page 3 of 12" counter and the "Sent." floppy-to-PC moment stay.
- **"Pages and PDF"** is a new item in the share menu. The page screen's top bar holds **Send to PC as PDF**. The PDF is made from the same pages the screen shows (PLAN phase 7: "the PDF matches the preview page for page").
- **Icons: 12 in both sizes,** the full list below, including the printer and redo the sheets left out.
- **Switch and progress bar are stepped pixels,** not the smooth pills drawn in the image.

## Fixed limits (not choices)

- **The document is never pixelated.** The page, its text, fonts and pictures show as the file says (D11: font names are never changed). The bundled Carlito and Caladea fonts stay for documents. The spec's suggestion of Source Serif 4 or Libre Baskerville for body text is **dropped**.
- **The dark theme's document colours stay** as built in phase 9 (WETheme: page grey 0.11, text grey 0.88; D22 to D33 are not to be changed). Only the chrome around the page takes the dark palette below. The sheet's indigo page is not used.
- **iOS draws these, and they stay stock:** the on-screen keyboard (sheet 3 redrew it in pixels; ignore that), the text selection handles and magnifier, the Cut/Copy/Paste bubble, and the "Share..." sheet. The bar above the keyboard is ours.
- iPad 3: armv7, 1 GB, Retina (2x). Keep drawing cheap.
- One art pixel = 2 pt = 4 device pixels on the iPad 3. Every chrome edge snaps to that grid, with nearest-neighbour scaling and no smoothing.

## Spec (taken from the sheet by the image tool, cleaned up here)

**All hex values and sizes are estimates read from a generated image. Not yet checked against the picture: measure them before they go into code.**

### Palette, light

| Hex | Job |
|---|---|
| `#3B2635` | Outline (plum-brown): all chrome strokes, icon outlines, pixel labels |
| `#FBF0DA` | Window and panel fill |
| `#F3DDB8` | Button face, inner title bar |
| `#FFF8EA` | Button highlight (top and left) |
| `#C9A67C` | Button shadow (bottom and right) |
| `#D9733F` | Accent: window frame, section tab, dialog title bar |
| `#F2B98C` | Accent light: inner frame band, desk behind pages |
| `#A8492A` | Accent shadow under orange frames |
| `#86B3D6` | Pressed face, selected row, primary buttons (Send, Open, Done) |
| `#4F7FA8` | Pressed shadow, switch track |
| `#BDBDBD` / `#8A8A8A` | Disabled face / disabled label |
| `#A9D79B` | Mint (undo icon, initials) |
| `#EBA5B0` | Dusty pink (initials) |
| `#F2D84A` | Find match highlight |

### Palette, dark (chrome only)

| Hex | Job |
|---|---|
| `#2A2136` | Window and frame fill |
| `#3A2C47` | Top bar fill |
| `#F3DDB8` | Outlines, labels, button faces in the top bar |
| `#F3DDB8` / `#3B2635` | Menus stay light: fill / text |
| `#D9733F` | Outer frame stays orange |

### Construction

- **Outline:** 1 art px on chrome; section frames 2 art px.
- **Raised button**, from outside in: 1 px outline with notched corners (1 px removed per corner), 1 px highlight top and left, 1 px shadow bottom and right (often 2 px at the bottom), face fills the rest, label centred.
- **Pressed:** blue face, highlight and shadow swap, label does not move. **Disabled:** grey face, grey label, flat. **Default:** normal plus a dotted 1 px ring inside the face.
- **Window frame:** 2 px outline, 4 to 5 px orange band, 1 px outline, 2 to 3 px apricot band, then the cream inside. Corners stepped 2 to 3 px.
- **Top bar:** about 14 art px, cream, 1 px line below. Back button with an arrow on the left, plain centred title, buttons on the right, 3 to 4 px apart. Buttons that open a list carry a small ▾.
- **Dialog:** orange title bar (about 11 px) with the title on the left and a close box on the right, cream body with left-aligned text, buttons at the right: secondary cream on the left, primary blue on the right, 8 px apart. Behind it, the screen is veiled at about 40 to 50%.
- **Menu and list rows:** about 10 art px (document rows about 15), 1 px separators, selected row filled blue, right chevron a 3×5 px solid triangle. No tail on menus.
- **Footnote pop-up:** cream box, 1 px outline, no title bar, stepped tail about 6×5 px pointing at the note mark.
- **Comments panel:** docked right, title bar "Comments" with ✕, cards with a 12×12 px coloured initial square, text and a Reply button.
- **Text field:** 1 px outline, white fill, 1 px inset shadow top and left, 1 px caret. **Find bar:** field with "2 of 5" inside at the right, ▲ ▼, Done.
- **Switch:** track about 22×9 px, square knob 8×8; on = blue, knob right. **Progress:** outlined track, blue segments 2 px on, 1 px off.
- **Print layout:** pages 8 px apart, each with a 2 px stepped shadow, on the apricot desk.

### Type

- Labels, buttons, menus and headings use a **pixel font**. Headings and section tabs are in capitals; everything else is in sentence case.
- Longer text (dialog messages, comments, footnotes) uses a **plain readable font**, which should not be pixelated.
- Candidates are all OFL: **Silkscreen** for capitals, **Pixelify Sans** for mixed case, and **VT323** for readouts. Check each licence, and check them on the iPad, before bundling. The app already bundles fonts through `UIAppFonts` in `Resources/Info.plist`.

### Icons

- They come in two sizes, 24 px and 16 px.
- Each has a 1 px plum outline, a flat fill and a 1 px highlight on the top and left.
- **There are 12:** document, folder, magnifier, share, pencil, comment, undo, redo, page/list, printer, floppy disk and trash.
- Fills:
  - folder: orange or yellow
  - undo: mint
  - redo: pink-orange
  - every other icon: cream

### Personality, used sparingly

- **Empty document list:** a stack of three sheets of paper, with two 2×2 eyes set 6 px apart and a 5×1 mouth 3 px below them.
- **App icon:** a sheet with a folded corner and three lines of text, with 3×3 eyes and a 6×1 mouth. At 29 px it may lose the face; decide whether that is acceptable.
- The floppy disk icon has no face.

## The app's real labels (use these in mockups and code)

- **Reader bar:** Comments, Find, Share (the menu holds Older versions, Headers and footers, Send to PC and Share..., and Pages and PDF will be added), Edit.
- **Editing bar:** Headings, Find, Undo, Redo, Done.
- **Formatting bar:** B, I, U, S, x², x₂, Style, Font, Size, Colour, Align, List, Spacing, Insert, Headers, Comments, Clear.
- **Documents bar:** the title Documents, a + button and a Dark/Light button. The empty list says: "No documents yet. Send a .docx, .odt or .rtf from the PC with push-doc.sh, or use "Open in Word Editor" in Mail or Files."
- **Conversion warning:** titled "Converted from <name>", with the buttons Not now and Open.

## Next steps (brainstorming is still running, on the superpowers:brainstorming skill)

1. **Lay out how to build the parts** in a message of its own, and let the owner pick one. The options are:
   - draw everything in code on the pixel grid
   - small stretchable images (9-slice PNGs scaled up with nearest-neighbour)
   - a mix of the two

   The rules in PLAN section 11 apply to Core only; this work is in `src/UI/`. Weigh:
   - memory on a 1 GB device
   - how the dark theme switches
   - how the parts can be tested on the PC
2. Settle the open points:
   - row height against the 44 pt tap area
   - checking the colour values against the picture
   - the font choice
   - whether the app icon at 29 px keeps a face
3. Size the work. Restyling every screen is a phase of its own, separate from the phase 7 PDF feature. Agree with the owner which comes first.
4. Write the design doc to `docs/superpowers/specs/2026-12-23-<topic>-design.md`, have it checked by a builder subagent, then get the owner's approval. After that, write the plan with superpowers:writing-plans, record **D34**, and update PROGRESS.md.

The Linux run of plans 11 to 19 is still pending on the Linux PC; its checklist is `progress/linux-readthrough-2026-12-23.md`. Before the next commit, add `.superpowers/` (mockup server files) to `.gitignore`.
