#!/usr/bin/env python3
"""VCS may return zero for UVM errors; enforce a nonzero regression exit."""
import re
import subprocess
import sys
from pathlib import Path
args = sys.argv[1:]
status = subprocess.call(args)
if status:
    sys.exit(status)
log = Path(args[args.index('-l') + 1]).read_text()
if not (re.search(r'SCB_SUMMARY.*PASS=[1-9][0-9]* FAIL=0', log) or
        re.search(r'FAULT_SUMMARY.*checks=[1-9][0-9]* FAIL=0', log) or
        re.search(r'UNIT_SUMMARY checks=[1-9][0-9]* FAIL=0', log)):
    sys.exit('Missing passing verification summary')
for level in (() if 'UNIT_SUMMARY' in log else ('UVM_ERROR', 'UVM_FATAL')):
    if not re.search(level + r'\s*:\s*0\b', log):
        sys.exit('Nonzero or missing ' + level + ' summary')
print('CHECKED: verification passed')
