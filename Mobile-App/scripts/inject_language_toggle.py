import os
import re

files_to_modify = [
    "case_detail.dart",
    "user_report_screen.dart",
    "hospital_tracking_screen.dart",
    "driver_tracking_screen.dart",
    "department_tracking_screen.dart"
]

base_dir = r"d:\KHIVISION\Mobile-App\lib\screens"
import_stmt = "import 'package:incident_reporting_app/widgets/language_toggle_button.dart';\n"

for file in files_to_modify:
    path = os.path.join(base_dir, file.replace('/', '\\'))
    if not os.path.exists(path):
        continue
        
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()

    original_content = content

    # Add import
    if "language_toggle_button.dart" not in content:
        imports = list(re.finditer(r"^import\s+.*?;", content, re.MULTILINE))
        if imports:
            idx = imports[-1].end()
            content = content[:idx] + "\n" + import_stmt + content[idx:]
        else:
            content = import_stmt + content

    # Inject actions
    # We will look for `appBar: AppBar(` or `AppBar _buildAppBar() {\n    return AppBar(` and inject `actions: const [LanguageToggleButton()],`
    
    if file == "case_detail.dart":
        content = content.replace(
            "appBar: AppBar(",
            "appBar: AppBar(\n        actions: const [LanguageToggleButton()],"
        )
    elif file == "user_report_screen.dart":
        content = content.replace(
            "centerTitle: true,",
            "centerTitle: true,\n        actions: const [LanguageToggleButton()],"
        )
    elif file == "hospital_tracking_screen.dart":
        content = content.replace(
            "actions: [",
            "actions: [\n        const LanguageToggleButton(),"
        )
    elif file == "driver_tracking_screen.dart":
        content = content.replace(
            "actions: const [],",
            "actions: const [LanguageToggleButton()],"
        )
    elif file == "department_tracking_screen.dart":
        content = content.replace(
            "actions: [",
            "actions: [\n        const LanguageToggleButton(),"
        )

    if content != original_content:
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        print(f"Modified {file}")
