# Word for iOS (2.0.2 and 2.89): analysis

Written Dec 22 2026. Labels: **Seen** = read directly from the file. **Inferred** = my conclusion. **Unknown** = not established.

## 1. Conclusion

Do not port Word or WordCraft. Build a small native editor in Objective-C, on the setup that already works for Vidya (`../reader-ipad3`), that **edits the original `.docx` in place and leaves everything it does not understand untouched**.

- Word's code is not needed (2.0.2 is encrypted; 2.89 is readable, see section 2b, and it does not change the plan): `.docx` is a public standard (ECMA-376 / ISO 29500).
- WordCraft's code is too large and modern for this iPad, but its licence (MIT or Apache-2.0) lets us use its document handling and tests as a reference.
- Full Word parity is not realistic. Writing, formatting, saving and PDF export is.

## 2. Word 2.0.2 (2017, the iPad 3 era)

SHA-256 `cf254cd35c962a4873ea522251cef36f131ee5542177b820635d49510ed49c53`

| Fact (all Seen) | Value |
|---|---|
| Version | 2.0.2 (build 170415), April 2017, iOS 9.0 or later, iPhone and iPad |
| Code | one 209 MB executable, armv7 + arm64, no separate frameworks |
| Size of the armv7 half | 98 MB, of which about 77 MB is machine code |
| **Encryption** | **App Store encrypted (`cryptid 1`)**: code, class names and embedded text are unreadable |
| Drawing | OpenGL ES (80 `gl*` functions), Core Text, Core Graphics |
| Documents | libxml2 for XML, zlib for compression, SQLite |
| PDF, printing | Core Graphics PDF context, `UIPrintInteractionController` |
| Fonts | 22 bundled files: Arial, Calibri, Tahoma, Segoe UI Symbol, Symbol, Wingdings |
| Commands | 957 toolbar commands, 333 of them for charts and shapes |

I did not decrypt the executable. That would mean breaking its copy protection. Everything here comes from the unencrypted parts: load commands, imported symbols, property lists and text resources.

**Inferred:** the app is Microsoft's shared desktop Office code with a touch interface on top. It carries Excel's text (pivot tables, worksheet functions) and desktop macro messages an iPad user would never see. So its size says little about what an iPad editor needs.

**Seen:** saving can be refused: "Save isn't available. To save this file, sign in with a qualifying Office 365 subscription." **Unknown:** exactly when that appears, and whether sign-in still works on iOS 9.

**Seen:** Word is not in the iPad's app list today (Excel and Google Docs are). **Unknown:** whether this IPA would run there. An encrypted copy needs the purchasing Apple ID, and this iPad fails Apple's online authorization.

### Features, from the command table

| Tab | What it has | Rebuild? |
|---|---|---|
| Home | font, size, bold/italic/underline/strike, sub/superscript, colour, highlight, bullets, numbering, indent, alignment, line spacing, styles, find; 2.89 adds replace and format painter | **v1** |
| Insert | page break, table, picture, link | **v1** breaks, pictures, links; **v2** tables |
| Insert | shapes, text box, header/footer, footnote, charts, SmartArt, add-ins | keep untouched; headers/footers maybe v3 |
| Layout | margins, orientation, size, columns, breaks | **v2** margins, size, orientation |
| Review | spelling, comments, track changes, co-authoring | **v1** iOS spelling; **v3** comments and changes |
| View | page view and a reflowing view (`PageLayoutView`, `WebScalingView`) | **v1** reflowing, read mode with an edit button; **v2** page preview |
| Draw | pens, highlighter, eraser | no |
| Account | sign-in, Intune, rights management, cloud | no: this is what we want to be free of |

Word itself has a reflowing view that ignores page layout, which is the right first target for a 1 GB iPad.

## 2b. Word 2.89 (September 2024)

A copy of unverified origin that was not encrypted. I read it as data and never ran it. Its signature folder is missing, so **nothing proves it is unmodified Microsoft code. Do not install it on a device you sign in on.**

| Fact (all Seen) | Value |
|---|---|
| Requires | **iOS 16 and arm64: it cannot run on the iPad 3** |
| Encryption | none (`cryptid 0`), so class names and text are readable |
| Main executable | 180 MB, about 127 MB of it machine code |
| Technology | C++, Objective-C, Swift/SwiftUI, some React Native; Metal is linked, no OpenGL functions are imported |
| Documents | still libxml2, zlib and SQLite |
| Commands | 1,205: 265 added since 2.0.2, 17 removed |

### What it teaches us

| Word does this | Evidence (Seen) | For our editor (Inferred) |
|---|---|---|
| Handles typing in its own view | `TIDTextInputDriverView`, `TIDTextInputTokenizer`, `CUITextSelectionHandle`, `CUILoupe`, and the `UITextInput` methods | Start with `UITextView`. If long documents are slow, a custom `UITextInput` view is the proven next step, and Vidya already has selection handles and page views |
| Opens phones into a reading mode with an edit button | `EnterMobileConsumptionView`, `MobileConsumptionViewEditButton` | Open documents read-only and tap to edit. It avoids accidental edits and defers loading editing tools |
| Reflowing "Mobile View" beside "Print Layout" | button labels | Confirms reflowing first, pages later |
| Autosaves after a pause in typing | `AutoSaveIdleToSaveTimeMicroseconds`, `AutoSaveIdleCooldownTimeMicroseconds` | Save when idle, with a minimum gap between saves |
| Keeps a separate recovery copy | `AutoRecovery`, `autorecoverysave` | Keep a recovery file apart from the document |
| Navigates by headings | `WDHeadingPaneController`, `WDDetectedHeadingsToggle` | Cheap: headings are already in the styles. Good for v1 |
| Read aloud | `PlayReadAloud`, `ReadAloudSpeechRateSlider` | iOS 9 has speech built in. Optional |

Most of the other additions are 3D models, SVG styling, Copilot, ink tools, sensitivity labels and purchase screens. None are needed.

**Seen:** this version still carries "To edit and save, a Microsoft 365 subscription is required", so a newer Word does not remove the dependency.

I looked at names and text only. I did not decompile Word's functions, and the rebuild should not use its code.

## 3. WordCraft compared

`CONTEXT.md` is a port assessment of WordCraft, a separate clean-room project. It is not an analysis of modern Microsoft Word.

| | Word 2.0.2 | WordCraft 0.21 | Our editor |
|---|---|---|---|
| Language | not readable; C++ and Objective-C runtimes linked | Rust, about 23 MB of source | Objective-C |
| Drawing | OpenGL ES | wgpu (Metal) for the UI, CPU for pages | TextKit |
| Runs on iPad 3 | built for its CPU and iOS version | no | yes, same stack as Vidya |
| Licence | proprietary | MIT or Apache-2.0 | yours |

The engine alone (document, docx, layout, fonts, render, engine) is about 13.3 MB of Rust including tests. Even if it compiled, it would still need a new interface, a Rust build for a CPU that standard Rust no longer targets, and most of 1 GB of RAM to be available. I did not attempt that build.

### Corrections to CONTEXT.md

- **Build host:** this is a Linux PC and no Mac or Xcode is needed. Theos builds and installs armv7 apps here (proven by Vidya).
- **Jailbreak:** done (Carbon + AppSync, iOS 9.3.6).
- **"Rust only" rule:** applies to contributions to WordCraft, not to a separate app.
- **"No GPU path":** true for wgpu only. Word drew with OpenGL ES, so the iPad's GPU can handle an editor.

## 4. Design and stages

Moved to `PLAN.md`, which replaces the first draft that was here. One change matters: documents are saved by splicing bytes, not through libxml2, because libxml2 was found to rewrite parts of the XML that nobody edited.

## 5. Checked and not checked

- **Checked:** both IPAs' structure, encryption flags, imported functions, resources, 2.89's class names and text, WordCraft's public file tree and manifests, the sample's tag counts. A test program using libxml2 and zlib compiled and linked for armv7/iOS 9.
- **Not checked:** anything running on the iPad, typing speed in long documents, Word's actual screens or behaviour, WordCraft builds.
- REA's own server failed to connect, so this used the Theos toolchain and Python instead.
- The compatibility check needs LibreOffice, which is not installed on this PC.
