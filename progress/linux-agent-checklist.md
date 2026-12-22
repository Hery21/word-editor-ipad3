# Linux checks for the agent

Each plan written on Windows adds its items here. Everything below was written on Windows and tested only in the assistant's sandbox. Nothing counts as done until it passes here, on the Linux PC. Work top to bottom. Tick each box in this file as you go and commit it with the rest.

**Rule:** if a check fails, fix the code, not the test. Never weaken a test or a check to make it pass. If a test looks wrong, stop and ask the owner.

## 1. Setup

- [ ] `export THEOS=~/theos`
- [ ] `git switch wip/phase-1 && git pull`, then `git status` is clean
- [ ] `node --version` is 18 or newer, `gnustep-config --variable=GNUSTEP_MAKEFILES` prints a path

## 2. Automatic checks: one plan

```bash
node .phase-runner/run.mjs .phase-runner/plans/99-linux-verify.plan.mjs
```

It runs `make format`, then `make format-check`, `make test-core` and `make` (the iPad build). It commits nothing. The report lands in `.phase-runner/reports/`.

- [ ] The plan ended with `status: ok`
- [ ] `make format` changed nothing, **or** `git diff` shows whitespace and line breaks only. If so, commit it: `git commit -am "refactor: apply clang-format from the Theos toolchain"`. The sandbox used clang-format 23; Theos may ship another version that wraps lines differently
- [ ] The test summary says `0 failed`. Write the count here: ____ tests

### If it fails

To run the plan again after `make format` changed files, commit the formatting first (see above) or add `--allow-dirty`.

| Symptom | Likely cause | What to do |
|---|---|---|
| Compile errors in `WEPackageCheck.m` naming `WEXMLToken`, `WEXMLAttribute`, `WEXMLNextAttribute`, `WEXMLDecode` or a `WEBlockIndex` field | 1.3 was written against **reconstructed** copies of the scanner and block index, not the committed ones | Change `WEPackageCheck.m` to the real API. Do not change the scanner or block index for it |
| Most `package...` tests fail with refusal 3 (damaged) or 6 (not a Word document) | The real scanner counts depth differently (the sandbox copy gives the root depth 0, its children depth 1) | Fix `VisitChildren` in `WEPackageCheck.m` |
| `__bridge` refused in `WEPackageZip.m` | The cast is a no-op without ARC in clang; it should compile on both sides | Report the exact error to the owner before changing the approach |
| An `RDZipArchive` test fails | Plans 03 and 04 were never run before either | Compare with Vidya's copy (`../reader-ipad3`), which passes there |
| Any test crashes | A real bug | Run it alone under `gdb`; ask the owner if unsure |

## 3. Mutation checks

A guard is only tested if breaking it makes a test fail. For each line: `python3 -I tools/mutate.py <file> "<label>" "<old>" "<new>"`. Read what it prints: `caught by ...` or `CRASHED` is good; `SURVIVED` means no test noticed (the script still exits 0); `NOT APPLIED` means the text was not found once, so find the line again. Afterwards `git status` must be clean.

### 1.3 `WEPackageCheck` (exact text: from the assistant's sandbox, where all 29 of its mutations were caught)

- [ ] Climbing above the package root: `if (o == 0) // above the package root` -> `if (0) // above the package root`
- [ ] Backslash in a part name: `if (c == 0 || c == '\\' || n >= sizeof path - 1)` -> `if (c == 0 || n >= sizeof path - 1)`
- [ ] Dangling relationship id: `resolved = 0;` -> `;`
- [ ] Missing or repeated Id: `return visited == 1 && !f->badTarget && !f->badId ? 1 : -1;` -> `return 1;`
- [ ] Wrong root element: `rootOK = !root || LocalNameIs(bytes, &t, root);` -> `rootOK = 1;`
- [ ] VBA project in content types: `s->macroProject = 1;` -> `;`
- [ ] Two main documents: `if (package->officeDocuments > 1)` -> `if (package->officeDocuments > 9)`
- [ ] Enforced protection: `p->enforced = 1;` -> `;`
- [ ] Write protection: `p->writeProtected = 1;` -> `;`
- [ ] Refusal keeps no block index: `WEBlockIndexFree(&result->blocks);` (inside `Refuse`) -> remove the line

If clang-format rewrapped a line, use the new text.

### 1.5 `WEZipWriter` (exact text: 24 of its 25 sandbox mutations were caught; the 25th changed nothing a test could see)

- [ ] Record signature: `if (length < CentralSize || U32(b) != 0x02014b50)` -> `if (length < CentralSize)`
- [ ] Record length: `if (length != CentralSize + r->nameLength + r->extraLength + U16(b + 32))` -> `if (0)`
- [ ] Repeated name: `if (n == r->nameLength && memcmp(other + CentralSize, b + CentralSize, n) == 0)` -> `if (memcmp(other + CentralSize, b + CentralSize, n) == 0)`
- [ ] Entry limit: `if (w->count == MaxEntries)` -> `if (w->count > MaxEntries)`
- [ ] Flag bit 3 cleared: `(uint16_t)(r.flags & ~8u)` -> `r.flags`
- [ ] Encrypted copy refused: `(r.flags & 1) || (r.method != 0 && r.method != 8)` -> `(r.method != 0 && r.method != 8)`
- [ ] Stored size checked: `if (storedLength != r.compressedSize ||` -> `if (0 &&`
- [ ] New content keeps only the UTF-8 flag: `(uint16_t)(r.flags & 0x0800), 8,` -> `r.flags, 8,`
- [ ] New offset written: `Put32(c + 42, offset);` -> remove the line
- [ ] A failure is final: `writer->failure = status;` -> remove the line
- [ ] RDZipArchive: in `centralRecordForEntry:error:`, `_data.length - entry->centralOffset < entry->centralLength` -> `0`. **Expected to survive**: no test can make a record run past the end, as the reader refuses such files first. Note the result; it is a second line of defence

### 1.1, 1.2, 1.4 (pick the lines in the committed code)

- [ ] 1.1 `WEXMLScanner`: refusing a DOCTYPE, the depth limit, a mismatched end tag, a bad entity, text outside the root
- [ ] 1.2 raw zip access: the local-header check shared with `readEntry`, the size check, the reported method and flags
- [ ] 1.4 `WEBlockIndex`: Strict detection, the unusual-prefix check, the gap between blocks kept byte for byte, the end of `<w:body>`

## 4. Read through

- [ ] `WEPackageZip.m`: the parts read for the check are kept in an array until it returns, so their bytes stay valid under ARC and without it
- [ ] `WEZipRewrite.m`: every early return frees the writer, and the result takes over the writer's buffer (`freeWhenDone:YES`), so nothing leaks or is freed twice
- [ ] `WEPackageCheck.m` and `WEZipWriter.m`: no `malloc` result is used unchecked (the sandbox failed every allocation in turn: each gave `WEPackageRefusalOutOfMemory`, nothing leaked)
- [ ] Nothing in `src/Core/` breaks the Core rules in `PLAN.md` (no blocks, no `@(n)`, no subscripts, no `strong`/`weak`)

## 5. Provisional decisions to confirm with the owner

The owner said "defaults for now". These are the defaults, not final decisions. Ask before changing any of them, and record a confirmed one as a D-number in `PLAN.md` section 4.

- [ ] A template (`.dotx`) opens read-only
- [ ] `w:writeProtection` (a password to modify) opens read-only
- [ ] A main document using a relationship id that does not exist is refused as damaged
- [ ] A settings relationship whose part is missing is accepted (Word opens such files)
- [ ] No file size limit until Phase 0 measures one
- [ ] The rewritten zip: entries in their original order; unchanged ones keep their time, extra field and everything else; the changed part is deflated at the default level and dated at the save. **Open question:** the changed part also keeps its extra field, which can hold an older timestamp (the "UT" field some zip tools add; Word adds none). Ask whether to drop timestamp fields from the changed part

## 6. When everything above is ticked

- [ ] In `progress/phase-1.md`, change `[~]` to `[x]` for 1.1 to 1.5, drop their *Missing: ...* notes, update "Where it stands", and add a log entry with the test count
- [ ] In `PROGRESS.md`, update the phase 1 row (tasks done: 5 of 8)
- [ ] Commit: `docs: record tasks 1.1 to 1.5 as checked on Linux`
- [ ] Still not covered: running the Core tests **on the iPad** (`PLAN.md` risk table), which needs the owner
