// Fix on wip/phase-5: WEListLabels.m (plan 08) used manual memory calls, but the app builds Core with -fobjc-arc.
// Windows:  powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\Downloads\run-plan.ps1" 09-arc-fix.plan.mjs
// Linux:    the agent follows the "Plan 08" and "Plan 09" sections of progress/linux-agent-checklist.md.
export default {
  name: '09 · Phase 6 · ARC fix for WEListLabels',
  commitTypes: ['feat', 'fix', 'perf', 'refactor', 'test', 'build', 'docs'],
  steps: [
    {"type":"note","text":"Fix: the app builds src/Core with -fobjc-arc (Makefile), so WEListLabels.m must not call release, autorelease or [super dealloc]."},
    {"type":"expect","file":"src/Core/WEListLabels.m","contains":"    [super dealloc];"},
    {"type":"replace","title":"WEListLabels: NewTable under ARC","file":"src/Core/WEListLabels.m","find":"    return [[[NSMapTable alloc]\n        initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality\n              valueOptions:NSPointerFunctionsStrongMemory\n                  capacity:0] autorelease];","with":"    return [[NSMapTable alloc]\n        initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality\n              valueOptions:NSPointerFunctionsStrongMemory\n                  capacity:0];"},
    {"type":"replace","title":"WEListLabels: no dealloc under ARC","file":"src/Core/WEListLabels.m","find":"- (void)dealloc {\n    [_document release];\n    [_styles release];\n    [_numbering release];\n    [_lists release];\n    [super dealloc];\n}\n\n","with":""},
    {"type":"run","title":"make check (Linux only)","cmd":"make format && make check"},
    {"type":"commit","files":["src/Core/WEListLabels.m"],"message":"fix: WEListLabels follows ARC like the rest of Core"},
    {"type":"replace","title":"Linux checklist: correct the plan 08 memory line","file":"progress/linux-agent-checklist.md","find":"- [ ] `WEListLabels.m` is Core: manual retain and release like the rest of Core (`dealloc` releases, `NewTable` autoreleased), no UIKit","with":"- [ ] `WEListLabels.m` is Core: ARC like the rest of Core (the app builds every `src/` file with `-fobjc-arc`; plan 09 took out the release calls plan 08 had), no UIKit. `tests/core/WEListLabelsTests.m` stays manual like the other tests (`-fno-objc-arc`)"},
    {"type":"append","title":"Linux checklist: plan 09","file":"progress/linux-agent-checklist.md","skipIfContains":"## Plan 09","text":"\n## Plan 09: ARC fix for WEListLabels. Written Dec 23 2026 on Windows, not built\n\n- [ ] `grep -n \"release\\]\\|autorelease\\]\\|dealloc\" src/Core/WEListLabels.m` finds nothing\n- [ ] `make check` passes (covers plans 08 and 09 together)\n- [ ] `tests/Makefile`: the host Core tests pick up `tests/core/WEListLabelsTests.m` and `src/Core/WEListLabels.m` (the app Makefile uses wildcards; check the test one does too)\n"},
    {"type":"replace","title":"phase-6 log","file":"progress/phase-6.md","find":"Newest first.\n\n","with":"Newest first.\n\n- **Dec 23 2026:** Fix to 6.4: `WEListLabels.m` called release and `[super dealloc]`, which the app build (`-fobjc-arc`) refuses. Taken out. Still **not built on Linux**.\n"},
    {"type":"replace","title":"PROGRESS: Now","file":"PROGRESS.md","find":"- **Current phase:** 5, [progress/phase-5.md](progress/phase-5.md), on branch `wip/phase-5` (holds all earlier work)","with":"- **Current phase:** 6, [progress/phase-6.md](progress/phase-6.md), on branch `wip/phase-5` (holds all earlier work)"},
    {"type":"commit","files":["progress/linux-agent-checklist.md","progress/phase-6.md","PROGRESS.md"],"message":"docs: record the ARC fix and point PROGRESS at Phase 6"},
  ],
}
