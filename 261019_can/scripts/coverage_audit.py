#!/usr/bin/env python3
"""Preserve raw DUT coverage holes; never silently exclude or round them away."""
import html
import json
import re
import sys
from pathlib import Path
report = Path(sys.argv[1] if len(sys.argv)>1 else 'build/report_all')
rtl_names = {'tq_gen','sync','bit_timing','can_bit_timing','rx_distuffer',
             'rx_crc15','rx_frame','can_rx','can_tx','can_controller'}
modules = {}
for path in report.glob('mod*.html'):
    source = path.read_text()
    title = re.search(r'<title>.*?Module :: (.*?)</title>', source)
    if not title or title.group(1) not in rtl_names:
        continue
    name = title.group(1)
    pre = re.findall(r'<pre class="code">(.*?)</pre>', source, re.S)
    missing = []
    if pre:
        text = html.unescape(re.sub(r'<[^>]*>', '', pre[0]))
        for line in text.splitlines():
            match = re.match(r'(\d+)\s+0/\d+\s*(?:==>)?\s*(.*)', line)
            if match:
                missing.append({'line': int(match.group(1)), 'source': match.group(2)})
    modules[name] = {'uncovered_lines': missing}
result = {
    'all_reachable_coverage_proven_closed': False,
    'exclusions_applied': False,
    'note': 'Simulation cannot prove every missing branch unreachable. Review these holes before declaring closure.',
    'modules': modules,
}
# Separate top-level designs are intentionally not forced into one instance DB.
# Record source-line witnesses from the valid, separate module-unit report.
unit_report = report.parent / 'report_unit'
unit_covered = {}
for path in unit_report.glob('mod*.html'):
    source = path.read_text()
    title = re.search(r'<title>.*?Module :: (.*?)</title>', source)
    pre = re.findall(r'<pre class="code">(.*?)</pre>', source, re.S)
    if not title or not pre:
        continue
    text = html.unescape(re.sub(r'<[^>]*>', '', pre[0]))
    for line in text.splitlines():
        match = re.match(r'(\d+)\s+(\d+)/(\d+)', line)
        if match and int(match.group(2)) == int(match.group(3)):
            unit_covered[(title.group(1), int(match.group(1)))] = str(path)
for name, entry in modules.items():
    for line in entry['uncovered_lines']:
        witness = unit_covered.get((name, line['line']))
        line['unit_test_witness'] = witness
out = report / 'coverage_remaining.json'
out.write_text(json.dumps(result, indent=2)+'\n')
print('Coverage audit:', sum(len(x['uncovered_lines']) for x in modules.values()),
      'uncovered RTL source lines remain; see', out)
