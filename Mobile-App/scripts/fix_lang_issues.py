# fix_lang_issues.py
import re
import os

FILES = [
    r"d:\KHIVISION\Mobile-App\lib\screens\case_detail.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\department_screen.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\admin_dashboard.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\super_admin_screen.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\hospital_screen.dart",
    r"d:\KHIVISION\Mobile-App\lib\widgets\incident_card.dart",
]

def fix_file(filepath):
    print(f"Fixing file: {os.path.basename(filepath)}")
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()

    # 1. Convert HelpScreen from StatelessWidget to StatefulWidget in case_detail.dart
    if "class HelpScreen extends StatelessWidget" in content:
        print("  Converting HelpScreen to StatefulWidget...")
        # Replace StatelessWidget definition
        old_help = """class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const Color kRed      = Color(0xFFB71C1C);
  static const Color kGreyLight= Color(0xFFF5F5F5);
  static const Color kGreyDark = Color(0xFF616161);
  static const Color kWhite    = Colors.white;"""
        
        new_help = """class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  LanguageProvider get lang => context.watch<LanguageProvider>();

  static const Color kRed      = Color(0xFFB71C1C);
  static const Color kGreyLight= Color(0xFFF5F5F5);
  static const Color kGreyDark = Color(0xFF616161);
  static const Color kWhite    = Colors.white;"""

        content = content.replace(old_help, new_help)
        content = content.replace("class HelpScreen extends StatelessWidget {", "class HelpScreen extends StatefulWidget {")
        
    # 2. Add getter 'LanguageProvider get lang => context.watch<LanguageProvider>();' to all State classes
    state_classes = [
        "_CaseDetailScreenState",
        "_DepartmentDashboardState",
        "_AdminDashboardState",
        "_SuperAdminScreenState",
        "_MainHospitalScreenState",
        "_IncidentCardState",
        "_HelpScreenState"
    ]
    
    for state_class in state_classes:
        pat = r"(class\s+" + state_class + r"\s+extends\s+State<[^>]+>\s*(?:with\s+[a-zA-Z0-9_]+)?\s*\{)"
        match = re.search(pat, content)
        if match:
            # Check if getter is already there
            getter_str = "\n  LanguageProvider get lang => context.watch<LanguageProvider>();"
            if "LanguageProvider get lang" not in content[match.start():match.start()+200]:
                print(f"  Adding lang getter to {state_class}...")
                content = content[:match.end()] + getter_str + content[match.end():]

    # 3. Remove local 'final lang = ...' declarations inside State class methods
    # e.g., "final lang = context.watch<LanguageProvider>();" or "final lang = LanguageProvider();"
    content = re.sub(r"\s*final\s+lang\s*=\s*context\.watch<LanguageProvider>\(\);\s*", "\n", content)
    content = re.sub(r"\s*final\s+lang\s*=\s*LanguageProvider\(\);\s*", "\n", content)
    content = re.sub(r"\s*final\s+lang\s*=\s*context\.read<LanguageProvider>\(\);\s*", "\n", content)

    # 4. Save the modified file
    with open(filepath, 'w', encoding='utf8') as f:
        f.write(content)
    print("  Done!")

def main():
    for f in FILES:
        if os.path.exists(f):
            fix_file(f)
        else:
            print(f"File not found: {f}")

if __name__ == '__main__':
    main()
