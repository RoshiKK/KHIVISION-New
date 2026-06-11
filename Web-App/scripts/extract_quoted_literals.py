import os
import re
import json

paths = [
    r'd:\KHIVISION\Web-App\src\pages',
    r'd:\KHIVISION\Web-App\src\components'
]

with open(r'd:\KHIVISION\Web-App\src\locales\ur.json', 'r', encoding='utf8') as f:
    ur_dict = json.load(f)

# Find all TSX files
tsx_files = []
for p in paths:
    for root, dirs, files in os.walk(p):
        for f in files:
            if f.endswith('.tsx'):
                tsx_files.append(os.path.join(root, f))

# Find double/single quoted strings that contain spaces and starting with letters (potential UI texts)
str_pat1 = re.compile(r'"([a-zA-Z][a-zA-Z0-9\s.,!?\'"#%\(\)\-\/🚨⚠️]{3,})"')
str_pat2 = re.compile(r"'([a-zA-Z][a-zA-Z0-9\s.,!?\"#%\(\)\-\/🚨⚠️]{3,})'")

quoted_strings = set()
for filepath in tsx_files:
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()
    
    # Exclude lines that are imports or comments
    lines = content.split('\n')
    for line in lines:
        if line.strip().startswith('import ') or line.strip().startswith('//'):
            continue
        # Also skip lines with i18n or t(
        if 'i18n.t(' in line or 't(' in line:
            continue
        
        for m in str_pat1.finditer(line):
            quoted_strings.add(m.group(1).strip())
        for m in str_pat2.finditer(line):
            quoted_strings.add(m.group(1).strip())

untranslated = []
for s in sorted(quoted_strings):
    if s not in ur_dict and not s.startswith('/') and not s.endswith('.png') and not s.endswith('.jpg'):
        # Ignore obvious code identifiers or routes
        if ' ' in s or s[0].isupper():
            untranslated.append(s)

print(f"Total unique quoted strings found: {len(quoted_strings)}")
print(f"Untranslated count: {len(untranslated)}")
print("\nUntranslated Quoted Strings:")
for u in untranslated:
    print(repr(u))
