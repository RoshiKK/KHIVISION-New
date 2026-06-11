#!/usr/bin/env python3
"""Wrap hardcoded UI strings with lang.tr() and ensure ur.json has entries."""

import json
import os
import re

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UR_JSON = os.path.join(BASE, "assets", "ur.json")

TARGET_FILES = [
    os.path.join(BASE, "lib", "screens", "auth", "login_screen.dart"),
    os.path.join(BASE, "lib", "screens", "auth", "register_screen.dart"),
    os.path.join(BASE, "lib", "screens", "citizen_dashboard.dart"),
    os.path.join(BASE, "lib", "screens", "admin_dashboard.dart"),
    os.path.join(BASE, "lib", "screens", "driver_screen.dart"),
    os.path.join(BASE, "lib", "screens", "department_screen.dart"),
    os.path.join(BASE, "lib", "screens", "hospital_screen.dart"),
]

# New Urdu translations for strings not yet in ur.json
NEW_TRANSLATIONS = {
    "Welcome": "خوش آمدید",
    "Please enter a valid email address": "براہ کرم درست ای میل ایڈریس درج کریں",
    "Invalid email format (e.g. user@example.com)": "غلط ای میل فارمیٹ (مثلاً user@example.com)",
    "Login failed. Please try again.": "لاگ ان ناکام۔ براہ کرم دوبارہ کوشش کریں۔",
    "Registration failed:": "رجسٹریشن ناکام:",
    "Registration error:": "رجسٹریشن خرابی:",
    "Error:": "خرابی:",
    "Error loading data:": "ڈیٹا لوڈ کرنے میں خرابی:",
    "Error loading analytics:": "تجزیات لوڈ کرنے میں خرابی:",
    "Unknown error": "نامعلوم خرابی",
    "cases": "کیسز",
    "min": "منٹ",
    "min ago": "منٹ پہلے",
    "hours ago": "گھنٹے پہلے",
    "Unknown time": "نامعلوم وقت",
    "Just now": "ابھی ابھی",
    "No drivers": "کوئی ڈرائیور نہیں",
    "away": "دور",
    "incidents awaiting review": "حادثات جائزے کے منتظر",
    "incidents awaiting driver assignment": "حادثات ڈرائیور تفویض کے منتظر",
    "Approve this": "اسے منظور کریں",
    "incident?": "حادثہ؟",
    "NEW INCIDENT REPORTED": "نیا حادثہ رپورٹ ہوا",
    "NEW PATIENT REQUEST": "نیا مریض درخواست",
    "Assign bed and admit this patient?": "بیڈ تفویض کریں اور اس مریض کو داخل کریں؟",
    "Confirm patient discharge?": "مریض کی ڈسچارج کی تصدیق کریں؟",
    "Request from": "درخواست از",
    "minutes": "منٹ",
    "Hospital Analytics": "ہسپتال کے تجزیات",
    "You have 2 minutes to accept or reject this assignment": "اس تفویض کو قبول یا مسترد کرنے کے لیے آپ کے پاس 2 منٹ ہیں",
    "Assignment expired — incident has been reassigned": "تفویض ختم — حادثہ دوبارہ تفویض کر دیا گیا",
    "RESPONSE DISTANCES": "جوابی فاصلے",
    "Export Data": "ڈیٹا ایکسپورٹ کریں",
    "Active": "فعال",
    "INCIDENT": "حادثہ",
    "INC": "حادثہ",
    "Case:": "کیس:",
    "Patient admitted successfully!": "مریض کامیابی سے داخل ہو گیا!",
    "Edhi Foundation": "ایدھی فاؤنڈیشن",
    "Chippa Ambulance": "چھیپا ایمبولینس",
    "Manually report an incident received via phone call. A driver from your foundation will be automatically assigned based on proximity.": "فون کال کے ذریعے موصول ہونے والے حادثے کی دستی رپورٹ کریں۔ آپ کی فاؤنڈیشن کا ڈرائیور قربت کی بنیاد پر خودکار طور پر تفویض کیا جائے گا۔",
    "Driver settings will be available in the next update.": "ڈرائیور کی ترتیبات اگلی اپ ڈیٹ میں دستیاب ہوں گی۔",
    "Add a Description": "تفصیل شامل کریں",
    "INCOMING PATIENT DETAILS": "آنے والے مریض کی تفصیلات",
    "Hospital Accepted!": "ہسپتال نے قبول کر لیا!",
    "Waiting for hospital approval...": "ہسپتال کی منظوری کا انتظار...",
    "Waiting for responder...": "جواب دہندہ کا انتظار...",
    "Waiting for driver location...": "ڈرائیور کے مقام کا انتظار...",
    "Send a request to this hospital? They will need to accept before you proceed.": "اس ہسپتال کو درخواست بھیجیں؟ آگے بڑھنے سے پہلے انہیں قبول کرنا ہوگا۔",
    "NEW CASE": "نیا کیس",
    "NEW INCIDENT APPROVED": "نیا حادثہ منظور ہوا",
    "NEAREST": "قریب ترین",
    "Occupancy Rate": "قبضے کی شرح",
    "Manage Department:": "محکمہ نظم کریں:",
    "Manage Hospital:": "ہسپتال نظم کریں:",
    "Manage Admin:": "ایڈمن نظم کریں:",
    "Manage User:": "صارف نظم کریں:",
    "Manage Driver:": "ڈرائیور نظم کریں:",
    "User Details -": "صارف کی تفصیلات -",
    "Driver Details -": "ڈرائیور کی تفصیلات -",
    "Department Details -": "محکمہ کی تفصیلات -",
    "Hospital Details -": "ہسپتال کی تفصیلات -",
    "Admin Details -": "ایڈمن کی تفصیلات -",
    "updated successfully": "کامیابی سے اپ ڈیٹ ہو گیا",
    "Email:": "ای میل:",
    "Contact:": "رابطہ:",
    "License:": "لائسنس:",
    "Manager:": "مینیجر:",
    "Role:": "کردار:",
    "Last:": "آخری:",
    "Driver:": "ڈرائیور:",
    "Hospital:": "ہسپتال:",
    "Distance:": "فاصلہ:",
    "ETA:": "متوقع وقت:",
    "ETA": "متوقع وقت",
    "to": "تک",
    "Rank": "درجہ",
    "selected": "منتخب",
    "Patient #": "مریض #",
    "Patient admitted to": "مریض داخل ہوا",
    "No active drivers found in": "میں کوئی فعال ڈرائیور نہیں ملا",
    "Nearest:": "قریب ترین:",
    "You are closest! Priority claim window:": "آپ سب سے قریب ہیں! ترجیحی دعویٰ کی مدت:",
    "Waiting for": "انتظار",
    "to respond...": "جواب کا...",
    "The ambulance has arrived at Jinnah Hospital.": "ایمبولینس جناح ہسپتال پہنچ گئی ہے۔",
    "Accept patient from": "مریض قبول کریں از",
    "Select a driver for incident": "حادثے کے لیے ڈرائیور منتخب کریں",
    "Request sent to": "درخواست بھیجی گئی",
    "Priority claim window:": "ترجیحی دعویٰ کی مدت:",
    "(OPTIONAL)": "(اختیاری)",
    "Ride to scene started": "منظر مقام تک سفر شروع",
    "Marked as arrived at scene": "منظر مقام پر پہنچنے کے طور پر نشان زد",
    "Transport started": "منتقلی شروع",
    "Patient delivered!": "مریض پہنچا دیا گیا!",
    "Status updated": "حیثیت اپ ڈیٹ",
    "Awaiting your response": "آپ کے جواب کا انتظار",
    "Ready to start ride": "سفر شروع کرنے کے لیے تیار",
    "En Route to Scene": "منظر مقام کی طرف روانہ",
    "Arrived at scene": "منظر مقام پر پہنچ گئے",
    "Transporting patient": "مریض منتقل کیا جا رہا ہے",
    "Patient delivered": "مریض پہنچا دیا گیا",
    "Mission complete": "مشن مکمل",
    "Driver assigned — awaiting acceptance": "ڈرائیور تفویض — قبولیت کا انتظار",
    "Driver accepted — heading to scene": "ڈرائیور نے قبول کیا — منظر مقام کی طرف",
    "Driver arrived at scene": "ڈرائیور منظر مقام پر پہنچ گیا",
    "Transporting patient to hospital": "مریض ہسپتال منتقل کیا جا رہا ہے",
    "Patient delivered to hospital": "مریض ہسپتال پہنچا دیا گیا",
    "Incident completed": "حادثہ مکمل",
    "Status:": "حیثیت:",
    "departments": "محکمے",
    "hospitals": "ہسپتال",
    "total users": "کل صارفین",
    "User": "صارف",
    "Admin": "ایڈمن",
    "Department": "محکمہ",
    "Invalid date": "غلط تاریخ",
    "m ago": "منٹ پہلے",
    "h ago": "گھنٹے پہلے",
    "d ago": "دن پہلے",
}

PROVIDER_IMPORT = "import 'package:incident_reporting_app/provider/language_provider.dart';"
PUB_IMPORT = "import 'package:provider/provider.dart';"


def load_ur_dict():
    with open(UR_JSON, encoding="utf8") as f:
        d = json.load(f)
    d.update(NEW_TRANSLATIONS)
    return d


def save_ur_dict(d):
    with open(UR_JSON, "w", encoding="utf8") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)


def ensure_imports(content):
    if "language_provider.dart" not in content:
        lines = content.split("\n")
        last_import = 0
        for i, line in enumerate(lines):
            if line.strip().startswith("import "):
                last_import = i
        lines.insert(last_import + 1, PROVIDER_IMPORT)
        content = "\n".join(lines)
    if "package:provider/provider.dart" not in content:
        lines = content.split("\n")
        last_import = 0
        for i, line in enumerate(lines):
            if line.strip().startswith("import "):
                last_import = i
        lines.insert(last_import + 1, PUB_IMPORT)
        content = "\n".join(lines)
    return content


def ensure_lang_in_build_methods(content):
    """Inject lang variable into build methods that use tr but lack lang."""
    lines = content.split("\n")
    out = []
    i = 0
    while i < len(lines):
        line = lines[i]
        out.append(line)
        if re.search(r"\bWidget build\s*\(", line):
            # find opening brace
            j = i
            while j < len(lines) and "{" not in lines[j]:
                j += 1
            if j < len(lines):
                block = "\n".join(lines[i : min(i + 40, len(lines))])
                if "final lang = context.watch<LanguageProvider>()" not in block:
                    out.append("    final lang = context.watch<LanguageProvider>();")
        i += 1
    return "\n".join(out)


def already_translated(content, pos):
    start = max(0, pos - 120)
    chunk = content[start:pos]
    return "lang.tr(" in chunk or ".tr(" in chunk


def should_skip_string(s):
    if not s or len(s.strip()) <= 1:
        return True
    if s.startswith("$") or "${" in s:
        return True
    if s.endswith(".png") or s.endswith(".jpeg") or s.endswith(".json"):
        return True
    if s.startswith("/") or s.startswith("http"):
        return True
    if re.fullmatch(r"[\d\s\W]+", s):
        return True
    if s in {"?", "—", "✅", "❌", "🚨", "🚑", "⏱️", "⏰"}:
        return True
    return False


def wrap_known_strings(content, ur_dict):
    keys = sorted(ur_dict.keys(), key=len, reverse=True)

    def wrap_text(match):
        prefix = match.group(1) or ""
        quote = match.group(2)
        s = match.group(3)
        if should_skip_string(s):
            return match.group(0)
        if already_translated(content, match.start()):
            return match.group(0)
        if s not in ur_dict:
            return match.group(0)
        return f"{prefix}Text(lang.tr({quote}{s}{quote})"

    content = re.sub(
        r"(const\s+)?Text\(\s*(['\"])([^'\"\\]+)\2",
        wrap_text,
        content,
    )

    for field in [
        "labelText",
        "hintText",
        "helperText",
        "tooltip",
        "title",
        "emptyMessage",
        "emptyTitle",
    ]:
        def field_replacer(match):
            field_name = match.group(1)
            quote = match.group(2)
            s = match.group(3)
            if should_skip_string(s) or s not in ur_dict:
                return match.group(0)
            if already_translated(content, match.start()):
                return match.group(0)
            return f"{field_name}: lang.tr({quote}{s}{quote})"

        content = re.sub(
            rf"\b({field}):\s*(['\"])([^'\"\\]+)\2",
            field_replacer,
            content,
        )

    # Validator / helper return strings
    def return_replacer(match):
        s = match.group(1)
        if should_skip_string(s) or s not in ur_dict:
            return match.group(0)
        if already_translated(content, match.start()):
            return match.group(0)
        return f"return lang.tr('{s}')"

    content = re.sub(r"return\s+'([^'\\]+)'", return_replacer, content)

    # PopupMenuItem child Text
    content = re.sub(
        r"PopupMenuItem\([^)]*child:\s*(const\s+)?Text\(\s*(['\"])([^'\"\\]+)\2",
        lambda m: m.group(0).replace(
            f"Text({m.group(2)}{m.group(3)}{m.group(2)})",
            f"Text(lang.tr({m.group(2)}{m.group(3)}{m.group(2)})",
        )
        if m.group(3) in ur_dict and not should_skip_string(m.group(3))
        else m.group(0),
        content,
    )

    # SnackBar simple messages with tr for known prefix keys
    for key in ["Registration failed:", "Registration error:", "Error:", "Error loading data:"]:
        if key in ur_dict:
            content = content.replace(
                f"Text('{key}",
                f"Text('${{lang.tr('{key}')}}",
            )
            content = content.replace(
                f'Text("{key}',
                f'Text("${{lang.tr(\'{key}\')}}',
            )

    # Welcome message pattern
    if "Welcome" in ur_dict:
        content = re.sub(
            r"Text\('Welcome \$\{([^}]+)\}'\)",
            r"Text('${lang.tr('Welcome')} ${\1}')",
            content,
        )

    # Good Morning/Afternoon/Evening in helper methods - wrap returns
    for greeting in ["Good Morning", "Good Afternoon", "Good Evening"]:
        if greeting in ur_dict:
            content = content.replace(
                f"return '{greeting}';",
                f"return lang.tr('{greeting}');",
            )

    return content


def normalize_existing_tr_calls(content):
    """Convert context.watch<LanguageProvider>().tr to lang.tr where lang exists."""
    content = re.sub(
        r"context\.watch<LanguageProvider>\(\)\.tr\(",
        "lang.tr(",
        content,
    )
    content = re.sub(
        r"context\.read<LanguageProvider>\(\)\.tr\(",
        "lang.tr(",
        content,
    )
    return content


def process_file(filepath, ur_dict):
    with open(filepath, encoding="utf8") as f:
        original = f.read()

    content = original
    content = ensure_imports(content)
    content = ensure_lang_in_build_methods(content)
    content = wrap_known_strings(content, ur_dict)
    content = normalize_existing_tr_calls(content)

    if content != original:
        with open(filepath, "w", encoding="utf8") as f:
            f.write(content)
        return True
    return False


def main():
    ur_dict = load_ur_dict()
    save_ur_dict(ur_dict)
    print(f"ur.json: {len(ur_dict)} entries")

    changed = 0
    for fp in TARGET_FILES:
        if not os.path.exists(fp):
            print(f"SKIP (missing): {fp}")
            continue
        if process_file(fp, ur_dict):
            print(f"UPDATED: {os.path.basename(fp)}")
            changed += 1
        else:
            print(f"OK: {os.path.basename(fp)}")

    print(f"Done. {changed} files modified.")


if __name__ == "__main__":
    main()
