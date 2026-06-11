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

found_strings = set()

# Regex pattern for text in TSX: e.g. >Text Here< or label="Text"
tag_text_pat = re.compile(r'>\s*([a-zA-Z][a-zA-Z0-9\s.,!?\'"#%\(\)\-\/🚨⚠️]+?)\s*<')
attr_text_pat = re.compile(r'\b(label|placeholder|title|labelText|hintText|helperText)="([a-zA-Z][a-zA-Z0-9\s.,!?\'"#%\(\)\-\/🚨⚠️]+?)"')

for filepath in tsx_files:
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()
    
    # 1. Matches inside tags
    for m in tag_text_pat.finditer(content):
        s = m.group(1).strip()
        if len(s) > 1 and not s.startswith('{') and not s.endswith('}'):
            found_strings.add(s)
            
    # 2. Matches in attributes
    for m in attr_text_pat.finditer(content):
        s = m.group(2).strip()
        found_strings.add(s)

# Also let's find strings in the file that look like literal UI messages or alert titles, but for now we focus on these
untranslated = []
for s in sorted(found_strings):
    if s not in ur_dict:
        untranslated.append(s)

print(f"Total unique strings found: {len(found_strings)}")
print(f"Untranslated count: {len(untranslated)}")
print("\nTop 50 Untranslated Strings:")
for u in untranslated[:50]:
    print(repr(u))
