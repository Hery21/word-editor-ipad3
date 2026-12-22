# Usage: mutate.py <file> <label> <old> <new>   (run from the repo root)
# Applies one edit, runs the Core tests, restores the file, and says whether a test noticed.
import re, subprocess, sys
path, label, old, new = sys.argv[1:5]
src = open(path).read()
if src.count(old) != 1:
    print(f"{label:36s} NOT APPLIED (pattern matched {src.count(old)} times)"); sys.exit(1)
open(path, "w").write(src.replace(old, new))
try:
    r = subprocess.run(["make", "test-core"], capture_output=True, text=True)
    text = r.stdout + r.stderr
finally:
    open(path, "w").write(src)
fails = [l for l in text.splitlines() if l.startswith("FAIL")]
summary = [l for l in text.splitlines() if "tests," in l]
if re.search(r"\.[mh]:\d+:\d+: error", text): print(f"{label:36s} DID NOT COMPILE")
elif fails: print(f"{label:36s} caught by {', '.join(f.split()[1] for f in fails[:2])}")
elif summary: print(f"{label:36s} SURVIVED  <-- no test noticed")
else: print(f"{label:36s} CRASHED the test run (counts as caught)")
