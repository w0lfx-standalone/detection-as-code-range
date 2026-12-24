#!/usr/bin/env python3
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

xml_path = Path("results.xml")
if not xml_path.exists():
    print("missing results.xml", file=sys.stderr)
    sys.exit(1)

root = ET.parse(xml_path).getroot()
cases = list(root.iter("testcase"))

passed = 0
rows = []
for tc in cases:
    name = tc.attrib.get("name", "unknown")
    failed = tc.find("failure") is not None or tc.find("error") is not None
    status = "fail" if failed else "pass"
    if not failed:
        passed += 1
    rows.append((name, status))

total = len(rows)
pct = int((passed / total) * 100) if total else 0

lines = [f"detection coverage: {passed}/{total} ({pct}%)", ""]
lines.append("| test | status |")
lines.append("| :--- | :--- |")
for name, status in rows:
    lines.append(f"| `{name}` | {status} |")

report = "\n".join(lines) + "\n"
Path("coverage.md").write_text(report)
print("\n" + report)
