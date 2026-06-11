#!/usr/bin/env python3
"""Second pass: fix lang scope, const errors, and greeting helpers."""

import os
import re

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FILES = [
    os.path.join(BASE, "lib", "screens", "auth", "login_screen.dart"),
    os.path.join(BASE, "lib", "screens", "auth", "register_screen.dart"),
    os.path.join(BASE, "lib", "screens", "citizen_dashboard.dart"),
    os.path.join(BASE, "lib", "screens", "admin_dashboard.dart"),
    os.path.join(BASE, "lib", "screens", "driver_screen.dart"),
    os.path.join(BASE, "lib", "screens", "department_screen.dart"),
    os.path.join(BASE, "lib", "screens", "hospital_screen.dart"),
]

TR_HELPER = "  String _tr(String key) => context.read<LanguageProvider>().tr(key);\n"


def add_tr_helper(content):
    if "_tr(String key)" in content:
        return content
    m = re.search(r"(class _\w+State extends State<\w+>[^\{]*\{)", content)
    if not m:
        return content
    insert_at = m.end()
    return content[:insert_at] + "\n" + TR_HELPER + content[insert_at:]


def fix_greeting_methods(content):
    content = re.sub(
        r"String _getGreeting\(\) \{[\s\S]*?final lang = LanguageProvider\(\);[\s\S]*?\}",
        """String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }""",
        content,
    )
    content = re.sub(
        r"String _getGreeting\(\) \{[\s\S]*?final hour = DateTime\.now\(\)\.hour;[\s\S]*?return lang\.tr\('Good Evening'\);[\s\S]*?\}",
        """String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }""",
        content,
    )
    # hospital uses `h` variable
    content = re.sub(
        r"if \(h < 12\) return lang\.tr\('Good Morning'\);[\s\S]*?return lang\.tr\('Good Evening'\);",
        """if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';""",
        content,
    )
    return content


def fix_time_ago(content):
    content = content.replace(
        "if (difference.inMinutes < 1) return lang.tr('Just now');",
        "if (difference.inMinutes < 1) return _tr('Just now');",
    )
    return content


def process(content):
    content = add_tr_helper(content)
    content = fix_greeting_methods(content)
    content = fix_time_ago(content)

    # Replace lang.tr with _tr
    content = content.replace("lang.tr(", "_tr(")

    # Remove invalid const on translated widgets
    content = re.sub(r"\bconst Text\(_tr\(", "Text(_tr(", content)
    content = re.sub(r"child: const Text\(_tr\(", "child: Text(_tr(", content)
    content = re.sub(r"content: const Text\(_tr\(", "content: Text(_tr(", content)
    content = re.sub(r"title: const Text\(_tr\(", "title: Text(_tr(", content)

    # Ensure build watches language changes
    content = re.sub(
        r"Widget build\(BuildContext context\) \{\n    final lang = context\.watch<LanguageProvider>\(\);",
        "Widget build(BuildContext context) {\n    context.watch<LanguageProvider>();",
        content,
    )

    # Remove other redundant lang watch lines in helper methods
    content = re.sub(
        r"\n    final lang = context\.watch<LanguageProvider>\(\);\n",
        "\n    context.watch<LanguageProvider>();\n",
        content,
    )

    # Fix greeting call sites
    content = content.replace("_tr(_getGreeting())", "_tr(_getGreeting())")  # already ok

    return content


def main():
    for fp in FILES:
        with open(fp, encoding="utf8") as f:
            original = f.read()
        updated = process(original)
        if updated != original:
            with open(fp, "w", encoding="utf8") as f:
                f.write(updated)
            print(f"Fixed: {os.path.basename(fp)}")
        else:
            print(f"No change: {os.path.basename(fp)}")


if __name__ == "__main__":
    main()
