// The one Linux check for everything built on Windows (plans 01 to 06). Edits nothing and commits nothing: it runs
// the checks and stops at the first failure. What to do around it: progress/linux-agent-checklist.md.
// Linux only:  export THEOS=~/theos
//              node .phase-runner/run.mjs .phase-runner/plans/99-linux-verify.plan.mjs
// Do not pass --no-verify: this plan is nothing but checks.
export default {
  name: '99 · Linux check of everything built on Windows',
  steps: [
    { type: 'note', text: 'Checks only. Follow progress/linux-agent-checklist.md alongside.' },
    {
      type: 'expect', title: 'the checklist is here', file: 'progress/linux-agent-checklist.md',
      contains: '## 2. Automatic checks: one plan',
    },
    { type: 'expect', title: '1.1 is in', file: 'src/Core/WEXMLScanner.m', exists: true },
    { type: 'expect', title: '1.2 is in', file: 'src/Core/RDZipArchive.h', contains: 'rawDataForEntry' },
    { type: 'expect', title: '1.3 is in', file: 'src/Core/WEPackageZip.m', exists: true },
    { type: 'expect', title: '1.4 is in', file: 'src/Core/WEBlockIndex.m', exists: true },
    { type: 'expect', title: '1.5 is in', file: 'src/Core/WEZipRewrite.m', exists: true },
    {
      type: 'run', title: 'on Linux, with THEOS set (export THEOS=~/theos)',
      cmd: 'test "$(uname)" = Linux && test -x "$THEOS/toolchain/linux/iphone/bin/clang" && test -x "$THEOS/toolchain/linux/iphone/bin/clang-format"',
    },
    { type: 'run', title: 'GNUstep is installed', cmd: 'gnustep-config --variable=GNUSTEP_MAKEFILES' },
    { type: 'run', title: 'make format (review the diff afterwards: checklist section 2)', cmd: 'make format' },
    { type: 'run', title: 'what make format changed', cmd: 'git diff --stat', tail: 30 },
    { type: 'run', title: 'make format-check', cmd: 'make format-check', tail: 20 },
    {
      type: 'run', title: 'make test-core', cmd: 'make test-core 2>&1', tail: 40, failOn: /^FAIL /m,
      capture: { name: 'tests', regex: /(\d+) tests, 0 failed/ },
    },
    { type: 'run', title: 'make (the iPad build)', cmd: 'make 2>&1', tail: 20 },
    {
      type: 'note',
      text: 'Automatic checks passed ({{tests}} tests). Continue with section 3 of progress/linux-agent-checklist.md.',
    },
  ],
}
