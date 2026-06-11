import json
import os
import re

ur_path = r'd:\KHIVISION\Web-App\src\locales\ur.json'

with open(ur_path, 'r', encoding='utf8') as f:
    ur_dict = json.load(f)

bad_patterns = ['&&', '||', '=', '<', '>', '?', ':', '{', '}', ';', '!', '(', ')']

cleaned = {}
for k, v in ur_dict.items():
    is_bad = False
    for p in bad_patterns:
        if p in k:
            is_bad = True
            break
    if not is_bad:
        cleaned[k] = v

with open(ur_path, 'w', encoding='utf8') as f:
    json.dump(cleaned, f, ensure_ascii=False, indent=2)

print(f"Cleaned ur.json. Removed {len(ur_dict) - len(cleaned)} bad keys.")
