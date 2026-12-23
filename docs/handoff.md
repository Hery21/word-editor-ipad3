# Handoff

**Draft, Dec 23 2026.** Finished and dated when version 1.0 is tagged (PLAN.md task 6.7).

For whoever picks this project up next, person or agent, starting with no memory of it. It says where things are and how to work; it does not repeat the plan.

## Read in this order

1. [PROGRESS.md](../PROGRESS.md): where things stand, then the current phase's file in `progress/`
2. [PLAN.md](../PLAN.md): section 1 (what and why), section 4 (decisions D1 to D21), sections 11 and 12 (traps and working rules)
3. [progress/owner-checks.md](../progress/owner-checks.md) and [docs/device-checklist.md](device-checklist.md): what only the owner can check on the iPad
4. [progress/linux-agent-checklist.md](../progress/linux-agent-checklist.md): checks written on Windows and still waiting for the Linux PC

## Where things are

| Path | What |
|---|---|
| `src/Core/` | All document logic: Foundation and zlib only, no UIKit (D5). Tested on the PC |
| `src/UI/` | Screens, text view, bars. Seen on the iPad only |
| `tests/core/` | Core tests (`RDTest`), with `tests/Makefile` for the PC run |
| `tools/` | PC tools, including `mutate.py` (break a guard on purpose, a test must fail) |
| `docs/` | User guide, device checklist, Word reference, this file |
| `progress/` | One file per phase, owner checks, the Linux checklist |
| `.phase-runner/plans/` | Plans run on Windows with the runner (see "How work is done") |
| `samples/` | The owner's real documents. Never committed |

Outside the repo, on the owner's PC only: `../IPAD3-BUILD-CONTEXT.md` (build and install recipe), `../reader-ipad3` (Vidya, where the build files and `RD` classes came from), Theos in `~/theos`.

## Build, test, install (Linux PC)

| Command | Does |
|---|---|
| `make check` | Format check, Core tests on the PC, iPad build. Must pass before a commit (PLAN.md section 12) |
| `make format` | Formats the code with Theos's `clang-format` |
| `make test-core` | Core tests only |
| `make wecheck`, then `tests/build/wecheck [-o folder] file.docx...` | Open, save and compare a document on the PC |
| `./deploy.sh` | Builds and installs on the iPad over USB |
| `DEVICE_TESTS=1 ./deploy.sh` | Builds the Core tests into the app; opening it runs them and writes `core-tests.txt` |
| `./push-doc.sh file.docx` / `./pull-docs.sh` | Documents to the iPad's Inbox / from its Outbox |
| `idevicesyslog --syslog-relay -m 'WE '` | The app's log lines |

The iPad needs **Carbon run again after every reboot**, or the app will not open.

## Memory rules, learned the hard way

The app build compiles every file in `src/` with `-fobjc-arc`, so `src/Core` and `src/UI` must not call `release`, `autorelease` or `[super dealloc]`. The tests are built with `-fno-objc-arc` and manage memory by hand. Plan 08 got this wrong in `WEListLabels.m`; plan 09 fixed it. The other Core rules (no blocks, no literals like `@(n)`, no subscripts, `@synthesize`, `retain` not `strong`) are in PLAN.md section 11.

## Files the app writes for the PC

In `/var/mobile/Media/WordEditor/`, where the USB tools can reach them (PLAN.md 6.6): `Inbox/` and `Outbox/`, `core-tests.txt` (device tests), `memory.txt` (memory every 30 seconds, task 6.2), and the diagnostic files `open.txt`, `edit.txt`, `tap.txt` and `save.txt`.

## How work is done

- The owner develops on **Windows** without the build tools. Changes come as plan files (`NN-name.plan.mjs`), run with `run-plan.ps1`: it commits the plan, dry-runs it, then runs it with `--no-verify`, which skips every `make` step.
- Each plan adds a section to `progress/linux-agent-checklist.md`. An **agent on the Linux PC** works through those sections: `make check`, reading the code, fixing what fails.
- Plans and progress files say plainly what was built, what passed on Linux and what was seen on the iPad (PLAN.md section 9). Keep it that way.
- Work happens on `wip/phase-5`. `main` and `wip/phase-1` each hold a commit that is not on it; ask the owner before merging or deleting either.

## Known limits of version 1.0

What the app does not do is in [docs/user-guide.md](user-guide.md) ("What cannot be edited") and PLAN.md section 1. Pages, PDF and printing are Phase 7; editing tables is Phase 8; both are planned but not started.

## Before tagging v1.0

- [ ] Every Phase 6 task ticked in `progress/phase-6.md`, and its "done when": a week of normal use with no lost or damaged document
- [ ] `docs/device-checklist.md` walked
- [ ] The Linux checklist has no open item
- [ ] This file: drop "Draft", add the date and the commit tagged
