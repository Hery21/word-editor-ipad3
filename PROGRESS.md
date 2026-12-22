# Progress

**Start here in a new session.** This page says where we are. Then open only the current phase's file.

## Now

- **Current phase:** 0, [progress/phase-0.md](progress/phase-0.md)
- **Waiting for:** the owner to open the speed test app on the iPad (no access to the iPad as of Dec 22 2026)
- **Next step:** read the results and choose plan A, B or C (task 0.5)
- **Done without the iPad:** Phases 1 and 2 (branch `wip/phase-2`). Phase 3 needs the iPad: the plan A, B or C choice shapes the screen, and nothing on a screen can be checked from the PC.

**Things only the owner can check:** [progress/owner-checks.md](progress/owner-checks.md)

## Phases

| Phase | State | Tasks done | File |
|---|---|---|---|
| 0. Setup and speed test | **Waiting for the iPad** | 1 of 5 | [phase-0](progress/phase-0.md) |
| 1. Safe file core | Built; waiting for the real Word check | 8 of 8 | [phase-1](progress/phase-1.md) |
| 2. Document model | Built; waiting for the real Word check | 8 of 8 | [phase-2](progress/phase-2.md) |
| 3. Viewer app | Not started | 0 of 8 | [phase-3](progress/phase-3.md) |
| 4. Text editing | Not started | 0 of 9 | [phase-4](progress/phase-4.md) |
| 5. Formatting | Not started | 0 of 9 | [phase-5](progress/phase-5.md) |
| 6. Hardening, **version 1.0** | Not started | 0 of 7 | [phase-6](progress/phase-6.md) |
| 7. Pages and PDF | Not started | 0 of 4 | [phase-7](progress/phase-7.md) |
| 8. Tables | Not started | 0 of 3 | [phase-8](progress/phase-8.md) |
| 9. Optional extras | Only if wanted | - | [phase-9](progress/phase-9.md) |

## How to keep this up to date

At the end of every session:

1. In the phase file: tick finished tasks, update "Where it stands", add one entry at the top of its log.
2. Here: update **Now** and the phase's row.
3. A changed decision goes in `PLAN.md` section 4 with a new D-number.

Boxes: `[x]` done and checked, `[~]` started or built but not confirmed, `[ ]` not started. Tick a task that needs the iPad only after it was **seen working on the iPad**.

What each task means is in `PLAN.md` section 8. The files here only track state, so nothing is written twice.

## Word readings

The Word IPA files are not needed. What we read from them is in `ANALYSIS.md` (conclusions) and [docs/word-reference.md](docs/word-reference.md) (details, sorted by phase).

## Outside this repo

These exist only on the owner's PC, next to this folder. A session elsewhere does not have them:

- `../IPAD3-BUILD-CONTEXT.md`: how to build for and install on the iPad
- `../reader-ipad3`: Vidya, the app we copy code and patterns from
- Theos in `~/theos`, and the real test documents (private, never committed)
