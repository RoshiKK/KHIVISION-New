import os
import re

def fix_const_popup(filepath):
    if not os.path.exists(filepath):
        return
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()

    # We just replace `const PopupMenuItem` with `PopupMenuItem`
    # We will let the dart formatter or linter complain about missing consts if needed,
    # but to fix the hard ERROR, we just remove the invalid `const`.
    # Alternatively, just remove `const ` before `PopupMenuItem`
    new_content = re.sub(r'const PopupMenuItem', 'PopupMenuItem', content)
    
    # We should also replace const _buildMenuItem or something if they use context
    # In this specific case, the errors were exactly const_eval_method_invocation
    
    if new_content != content:
        with open(filepath, 'w', encoding='utf8') as f:
            f.write(new_content)
        print(f"Fixed const PopupMenuItem in {filepath}")

def add_import(filepath):
    if not os.path.exists(filepath):
        return
    with open(filepath, 'r', encoding='utf8') as f:
        content = f.read()
    
    if "import 'package:incident_reporting_app/provider/auth_provider.dart';" not in content:
        # insert it after the first import
        content = re.sub(
            r"(import '.*';\n)", 
            r"\1import 'package:incident_reporting_app/provider/auth_provider.dart';\n", 
            content, 
            count=1
        )
        with open(filepath, 'w', encoding='utf8') as f:
            f.write(content)
        print(f"Added auth_provider import to {filepath}")

base_dir = r"d:\KHIVISION\Mobile-App\lib\screens"

fix_const_popup(os.path.join(base_dir, "admin_dashboard.dart"))
fix_const_popup(os.path.join(base_dir, "department_screen.dart"))
fix_const_popup(os.path.join(base_dir, "hospital_screen.dart"))
fix_const_popup(os.path.join(base_dir, "super_admin_screen.dart"))

add_import(os.path.join(base_dir, "driver_screen.dart"))
