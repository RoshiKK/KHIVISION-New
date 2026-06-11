import os
import json
import re

with open(r'd:\KHIVISION\Web-App\src\locales\ur.json', 'r', encoding='utf8') as f:
    ur_dict = json.load(f)

keys = [k for k in ur_dict.keys() if len(k) > 1 and not k.isnumeric() and k.lower() != 'ok']
keys = sorted(keys, key=len, reverse=True) 

paths = [
    r'd:\KHIVISION\Web-App\src\pages',
    r'd:\KHIVISION\Web-App\src\components'
]

tsx_files = []
for p in paths:
    for root, dirs, files in os.walk(p):
        for f in files:
            if f.endswith('.tsx'):
                tsx_files.append(os.path.join(root, f))

changed_files = 0

for filepath in tsx_files:
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()
        
    original = content
    
    for key in keys:
        if key not in original: continue
        
        escaped_key = re.escape(key)
        
        # 1. Text inside tags: >Key<
        content = re.sub(r'>\s*' + escaped_key + r'\s*<', f'>{{i18n.t("{key}")}}<', content)
        
        # 2. String attributes: label="Key" or placeholder="Key" or title="Key"
        content = re.sub(r'(label|placeholder|title)=\"' + escaped_key + r'\"', r'\1={i18n.t("' + key + '")}', content)
    
    if content != original:
        depth = filepath.count(os.sep) - r'd:\KHIVISION\Web-App\src'.count(os.sep)
        import_path = '../' * (depth - 1) + 'i18n' if depth > 1 else './i18n'
        
        if 'import i18n from' not in content:
            content = f'import i18n from "{import_path}";\n' + content
            
        with open(filepath, 'w', encoding='utf8') as f:
            f.write(content)
        changed_files += 1

print(f'Modified {changed_files} files.')
