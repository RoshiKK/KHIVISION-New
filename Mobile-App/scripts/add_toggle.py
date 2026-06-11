import re
import os

files = [
    r'd:\KHIVISION\Mobile-App\lib\screens\department_screen.dart',
    r'd:\KHIVISION\Mobile-App\lib\screens\hospital_screen.dart',
    r'd:\KHIVISION\Mobile-App\lib\screens\super_admin_screen.dart',
]

toggle_code = r'''
          // Language Toggle
          GestureDetector(
            onTap: () {
              context.read<LanguageProvider>().setLanguage(context.read<LanguageProvider>().isUrdu ? 'en' : 'ur');
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: white.withOpacity(0.3)),
              ),
              child: Text(
                context.watch<LanguageProvider>().isUrdu ? 'English' : 'اردو',
                style: const TextStyle(
                  color: white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
'''

pattern = re.compile(r'(\s*Text\(_getFormattedDate\(\),\s*style: TextStyle\(color: white\.withOpacity\(0\.8\), fontSize: 12\)\),\s*],\s*\),\s*\),)((\s*// Alert indicator)?\s*if\s*\(hasAlerts\))')

for f in files:
    if os.path.exists(f):
        with open(f, 'r', encoding='utf8') as file:
            content = file.read()
        
        if 'Language Toggle' not in content:
            new_content = pattern.sub(r'\1' + toggle_code + r'\2', content)
            if new_content != content:
                with open(f, 'w', encoding='utf8') as file:
                    file.write(new_content)
                print(f"Updated {f}")
            else:
                print(f"Pattern not found in {f}")
        else:
            print(f"Already updated {f}")
    else:
        print(f"File not found: {f}")
