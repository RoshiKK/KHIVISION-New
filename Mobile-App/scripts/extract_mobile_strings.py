import os
import re
import json

base_dir = r"d:\KHIVISION\Mobile-App\lib\screens"
ur_json_path = r"d:\KHIVISION\Mobile-App\assets\ur.json"

with open(ur_json_path, 'r', encoding='utf8') as f:
    ur_dict = json.load(f)

dart_files = []
for root, dirs, files in os.walk(base_dir):
    for f in files:
        if f.endswith('.dart'):
            dart_files.append(os.path.join(root, f))

# We want to match: Text('...') or Text("...") or Text(context.watch<LanguageProvider>().tr('...'))
# But also look for raw Text('...') that do not have LanguageProvider.
# Let's match any Text('...') or Text("...") in the file.
text_pat1 = re.compile(r"\bText\(\s*'([^'\\]+)'")
text_pat2 = re.compile(r'\bText\(\s*"([^"\\]+)"')

# Also search for standard UI fields: labelText, hintText, tooltip, etc.
field_pat1 = re.compile(r"\b(labelText|hintText|helperText|tooltip|title|emptyMessage|emptyTitle):\s*'([^'\\]+)'")
field_pat2 = re.compile(r'\b(labelText|hintText|helperText|tooltip|title|emptyMessage|emptyTitle):\s*"([^"\\]+)"')

found_strings = set()

for filepath in dart_files:
    # Skip backup/extracted folders
    if 'screens_backup' in filepath:
        continue
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()
    
    # Text('...')
    for m in text_pat1.finditer(content):
        found_strings.add(m.group(1).strip())
    # Text("...")
    for m in text_pat2.finditer(content):
        found_strings.add(m.group(1).strip())
        
    # fields
    for m in field_pat1.finditer(content):
        found_strings.add(m.group(2).strip())
    for m in field_pat2.finditer(content):
        found_strings.add(m.group(2).strip())

untranslated = []
for s in sorted(found_strings):
    if s not in ur_dict and len(s) > 1:
        # Ignore variables/paths/etc.
        if not s.startswith('/') and not s.endswith('.png') and not s.endswith('.json'):
            untranslated.append(s)

print(f"Total unique strings found: {len(found_strings)}")
print(f"Untranslated count: {len(untranslated)}")
print("\nUntranslated Strings in Mobile-App:")
for u in untranslated:
    print(repr(u))
