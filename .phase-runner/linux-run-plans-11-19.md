# Linux run: Phase 9, plans 11 to 19

For the agent on the Linux PC. Branch `wip/phase-9`, last commit `ef2db02ef` (Dec 23 2026).
Plans 11 to 19 were written on Windows and committed with `--no-verify`: **none of it has been compiled or tested.**
This file sets the order of the work. The detail for each plan is in its section of `progress/linux-agent-checklist.md`; tick the boxes there as you go.
(`.phase-runner/plans/linux-agent-checklist.md` is an older copy: do not use it.)

## Rules

- Work on `wip/phase-9`. Never rewrite history, force-push or push at all. Fixes are new commits on top.
- Commit types: `fix:` for a fault, `test:` for a test change, `refactor:` for formatting only, `docs:` for notes. Every commit except a red `test:` must pass `make format-check test-core`.
- Do not change a decision (PLAN.md D22 to D33). If one looks wrong, stop and write it down for the owner.
- The owner runs anything with `sudo` and types their own passwords.
- Report "built and tested on Linux" separately from "seen on the iPad". The iPad and real Word are the owner's, later.
- When one fix is not obvious, stop at that point and report rather than guess.

## 0. Before starting

- [ ] `git status` is clean and `git log -1` shows `ef2db02ef`
- [ ] `echo $THEOS` points to the Theos install; `make --version`, `clang-format` from `$THEOS/toolchain` work
- [ ] The state before Phase 9 builds: `git worktree add ../we-base e19e70c85^ && (cd ../we-base && make check)`. If it fails, stop: the fault is older than plan 11. Compare with `.phase-runner/baseline-linux.txt`, then `git worktree remove ../we-base`

## 1. First try at the top

```sh
make format          # the Windows runner drops indentation in replaced lines; this restores it
git diff --stat      # expect only whitespace changes
make check           # format-check, Core tests, device build
```

- [ ] If `make format` changed files: commit them alone as `refactor: format the Phase 9 files with clang-format`
- [ ] If `make check` passes: go to step 3
- [ ] If it fails: go to step 2. Do not fix at the top yet

## 2. If it fails: walk the plans in order

Each plan was built on the ones before it, so a fault is easiest to find at the first plan that brings it. Use a second worktree, so `wip/phase-9` stays as it is:

```sh
git worktree add ../we-walk <commit>
cd ../we-walk && make format && make check
```

| Plan | What | Check at |
|---|---|---|
| 11 | Dark theme, screens and document (D23) | `02213282a` |
| 12 | Footnotes and endnotes, Core (D24) | `64c1ece13` |
| 13 | Note pop-up, insert a note, saving note edits | `b82d97847` |
| 14 | Headers and footers: Core, list and editing (D25) | `5bec740a0` |
| 15 | Comments, Core (D26) | `d825ff713` |
| 16 | Replies as separate comments (D29), comments list | `79243ea09` (Core), `c341143bc` (screens) |
| 17 | RTF reader and .docx writer, Core (D30 to D32) | `b4886e7e3` |
| 18 | .odt reader, comments in the writer | `eba894d05` |
| 19 | Converting on import, the warning (D33) | `37533ae8a` (Core), `9c27a24e6` (screens) |

- [ ] Find the first commit where `make check` fails. Write down which plan, file and line
- [ ] Make the fix on `wip/phase-9` (not in the walk worktree), then carry on the walk from the next plan
- [ ] Remove the worktree when done: `git worktree remove ../we-walk`

## 3. Known risks to look at, whether or not the build passes

**Everywhere**
- [ ] Core rules (PLAN.md section 11): no blocks, `@(n)`, `@[]`, `@{}` or subscripts in `src/Core/`; ivars in `@interface`; `retain`/`copy`/`assign` properties. New Core files to read: `WENotes`, `WEHeaderFooter`, `WEComments`, `WEEditor+Comments`, `WERTFScan`, `WERTFReader`, `WEODTScan`, `WEODTReader`, `WEImport`, `WEDocxWriter`, `WEConvert`
- [ ] Core is compiled with and without ARC: no `release` calls, and no autoreleased object kept in an ivar without a `retain` property. `WEDocxBuilder`, `WERTFBuilder` and `WEODTBuilder` use `@public` ivars from C functions
- [ ] `tests/Makefile` picks up every new Core file and test file. The test-file count should rise by: plan 12 `WENotesTests`, 14 `WEHeaderFooterTests`, 15 `WECommentsTests`, 16 `WECommentRepliesTests`, 17 `WEImportTests`, 18 `WEODTImportTests`, 19 `WEConvertTests`
- [ ] A `selector` named the same in two classes with different types gives a warning that `-Werror` turns into an error: `link`, `kind`, `width`, `text`, `date`, `paragraphs`. The tests use KVC for `link` for this reason

**Plans 11 to 16** (detail in their sections)
- [ ] 11: every screen and the document take `WETheme` colours; nothing still uses a fixed colour
- [ ] 12 to 14: the assumptions listed there, chiefly reading section properties for headers and footers, and that an unchanged part saves byte for byte
- [ ] 15: `WEEditor+Comments.m` calls the editor's `change:at:caret:joining:` through its own declaration: check it still matches `WEEditor.m`
- [ ] 16: `saveNow` and `saveCopyTo:` save `partsToSave`, which leaves out comments added or deleted in the session that the text no longer marks

**Plans 17 to 19**
- [ ] `WERTFScan.m` and `WEODTScan.m` were compiled and fuzzed as C with gcc in Copilot's sandbox (`WEODTScan` with the real `WEXMLScanner.m`). Now confirm under clang with the project's flags. `make format` reflows their short `case` lines; the tables are inside `clang-format off`
- [ ] Every Objective-C file of plans 17 to 19 was never compiled
- [ ] `WENoteReferenceAtom` gives only the reference element, to go inside a `<w:r>`
- [ ] `WEPackageCheck` accepts relationship ids that are not `rIdN` (`rIdWEHeader1`, `rIdWEFooter1`)
- [ ] `WEComments` reads the comments the writer makes; `WETableRows` gives `""` for an empty cell
- [ ] `plutil -lint Resources/Info.plist` (or `python3 -c "import plistlib; plistlib.load(open('Resources/Info.plist','rb'))"`)
- [ ] `push-doc.sh` sends .odt and .rtf files, not only .docx
- [ ] In `WEDocumentsViewController.m`, the background block only calls `WEConvertToDocx`; the store is touched on the main thread only

## 4. Checks by hand on Linux

- [ ] Convert each import fixture (in `WEImportTests.m` and `WEODTImportTests.m`) to a .docx with a small throwaway program (do not commit it), then `soffice --headless --convert-to pdf` each one: it opens, and the text, lists, tables, notes and comments look right
- [ ] The same with one real .rtf and one real .odt from `samples/` (never committed)
- [ ] `tools/mutate.py` on `WERTFScan.m` and `WEODTScan.m`: removing a guard makes a test fail
- [ ] `make DEVICE_TESTS=1` builds (the owner runs it on the iPad later)

## 5. When done

- [ ] `make check` passes at the top of `wip/phase-9`
- [ ] Every box for plans 11 to 19 in `progress/linux-agent-checklist.md` is ticked, or has a note saying why not
- [ ] Add a line to the Log in `progress/phase-9.md` for each fix: what was wrong and where
- [ ] Write the report below to `progress/linux-run-2026-12.md` and commit it as `docs: record the Linux run of plans 11 to 19`

### Report

```
Date:
Top commit before / after:
make check at the top: pass / fail
First failing plan in the walk (if any):
Fixes (commit, plan, file, what was wrong):
Tests: total, failed, new ones added:
LibreOffice checks: which files, result:
Left for the owner (iPad, real Word):
Questions for the owner (any decision that looked wrong):
```
