// Read-only intake for wordcraft-ipad3 (WordEditor). Edits nothing, runs nothing, commits nothing.
// It copies the files below into the report JSON so the assistant can write real plans from them.
const files = [
  'progress/phase-0.md',
  'progress/phase-1.md',
  'tests/Makefile',
  'tests/core/RDTest.h',
  'tests/core/RDTest.m',
  'tests/core/RDTestMain.m',
  'tests/core/WEUndoLogTests.m',
  'src/Core/WEUndoLog.h',
  'src/Core/WEUndoLog.m',
  'tools/commit.sh',
  '.clang-format',
  '.gitattributes',
  'Makefile',
]

export default {
  name: 'wordcraft-ipad3 intake (read-only)',
  steps: [
    { type: 'note', text: 'Read-only: copies files into the report. Nothing in the repo changes.' },
    ...files.map((file) => ({ type: 'snapshot', title: `snapshot ${file}`, file, maxLines: 600 })),
  ],
}
