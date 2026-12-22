# Context: WordCraft on iPad 3 (iOS 9)

This file is a handoff for a new Claude Code session. Read it before doing anything.

> **Update Dec 22 2026:** see `PLAN.md` (what we are building) and `ANALYSIS.md` (Word 2.0.2 and 2.89). They choose a native Objective-C editor instead of a WordCraft port. Some statements below are outdated: the build host is now Linux with Theos (no Mac or Xcode needed), and the iPad is jailbroken on iOS 9.3.6. For building, read `../IPAD3-BUILD-CONTEXT.md`.

## Goal

The owner wants to run WordCraft on an iPad 3 (A5X chip, 32-bit ARM, 1 GB RAM, iOS 9.3.5 max). The question so far has been: how much of WordCraft can be rebuilt for that device?

## Source project

- **WordCraft** is a Rust word processor targeting Microsoft Word parity, for macOS, Windows, Linux, BSD and the web (WASM). It lives in a separate local checkout, not in this repo. Its `AGENTS.md` sets the rules for agents working in it; read that checkout's `AGENTS.md` and `README.md` before changing anything there.
- Workspace: Rust edition 2024, `rust-version = 1.95`. Crates live in `crates/` and apps in `apps/` (`wordcraft` desktop, `wordcraft-cli`, `wordcraft-web`).
- The apps use egui with eframe, winit and wgpu. Shared libraries come from `storytold/craft-libs` and the `storytold/egui` fork, pinned by `rev`.
- **Do not** push to, or open PRs against, the `storytold` repositories without the owner's explicit say-so. This repo, `Hery21/wordcraft-ipad3`, is the owner's own space for this work.

## What we found

### Hard blockers for the full app on iPad 3

1. **No GPU path.** WordCraft renders through wgpu. On Apple devices wgpu needs Metal, which requires A7 or newer. The iPad 3's A5X only offers OpenGL ES 2.0. eframe has no OpenGL ES 2 path on iOS.
2. **Web version won't run.** `wordcraft-web` is WebAssembly. Safari on iOS 9 has no WebAssembly support.
3. **Rust target.** The iPad 3 is plain armv7. The only 32-bit Apple target in the installed rustc (1.99.0, checked on this PC) is `armv7s-apple-ios`, which is for A6 and newer. The iPad 3 may crash on code built for it. A custom target or nightly with `-Zbuild-std` would be needed.
4. **Build host.** Building, signing and installing for iOS needs macOS and Xcode. This PC is Windows.

### What could plausibly run on the iPad 3 (not yet built or tested)

| Part | Crates | Notes |
|---|---|---|
| Document model, file formats | `doc`, `docx`, `docbin`, `formats` | Plain Rust. Likely portable. |
| Fonts, layout, proofing | `fonts`, `layout`, `wordcraft-proof` | Likely portable. Slow on A5X. |
| Page rendering (CPU) | `render` | Uses `vello_cpu`, not the GPU. Likely portable. Expect seconds per page. |
| PDF export | `pdf` | Likely portable. |
| Commands, undo, session | `engine` | Likely portable. |
| On-screen editor | `ui-egui`, `apps/wordcraft` | **Not portable** as is (needs GPU). |

Realistic ceiling: the engine runs on the device (open, convert, edit via commands, render pages to images, export PDF). A word-processor UI would be a new, simple app. Bridging to iOS UI would need Objective-C, which conflicts with AGENTS.md rule 11 (Rust only).

### Unverified claims (check before relying on them)

- That Rust's iOS standard library needs iOS 10 or later (possible `clock_gettime` issue on iOS 9).
- That Xcode 13 or older is needed for 32-bit device builds. Newer Xcode versions may not link 32-bit apps.
- That the iPad 3's A5X lacks the instructions `armv7s` code assumes.
- That dependencies (especially `craft-*` libraries) build for armv7. No build has been attempted.

### Cheapest route worth testing first

If the iPad is jailbroken (iOS 9.3.5 can be), build `wordcraft-cli` for armv7 and run `convert` on the device over SSH. This shows whether the engine runs on the hardware without any app or signing work.

## Suggested next steps for the new session

1. Confirm the owner's goal: engine-only on the iPad (headless / CLI), or a full UI.
2. Check whether the iPad is jailbroken and whether a Mac with an older Xcode is available.
3. Try a cross-compile feasibility check of the engine crates for `armv7-apple-ios` (or a custom target). Record each error and where it comes from.
4. Keep changes to WordCraft in its own checkout and branch. Put notes and findings in this repo.
5. Report what was built and what was not verified. Do not present a failed or skipped build as a pass.

## Working rules

- Commit and push only when the owner asks. Ask before force-pushing, deleting branches, or any step that publishes or spends money.
- Do not commit secrets, credentials, local settings, or `hs_err_*.log` crash files.
- Keep this file current as findings change.
