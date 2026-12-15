"""Convert pinned Mole protection tables into static data. No shell code is executed."""
import re
import sys
from pathlib import Path

text = Path(sys.argv[1], "lib/core/app_protection_data.sh").read_text()
output = """// Adapted from tw93/Mole, lib/core/app_protection_data.sh, GPL-3.0.
// See NOTICE. Generated using Scripts/import-protection.py.
enum MoleProtection {
"""
for source, target in [
    ("SYSTEM_CRITICAL_BUNDLES", "critical"),
    ("OFFICIAL_UNINSTALLER_RULES", "uninstallers"),
    ("DATA_PROTECTED_BUNDLES", "sensitive")
]:
    body = text.split("readonly " + source + "=(", 1)[1].split("\n)", 1)[0]
    entries = re.findall(r'^\s+"([^"]+)"', body, re.MULTILINE)
    assert entries and len(entries) == sum(1 for line in body.splitlines() if line.strip() and not line.strip().startswith('#'))
    output += f"    static let {target} = [\n"
    for item in entries:
        assert not ('\\' in item or '"' in item)
        output += f'        "{item}",\n'
    output += "    ]\n"
Path("Sources/IsleCore/MoleProtection.swift").write_text(output + "}\n")
