# translate_all.py
# An automated robust script to inject translation infrastructure and localizations
# into KHIVISION Mobile-App screens.

import os
import re
import json

# Target files
TARGET_FILES = [
    r"d:\KHIVISION\Mobile-App\lib\screens\case_detail.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\department_screen.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\admin_dashboard.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\super_admin_screen.dart",
    r"d:\KHIVISION\Mobile-App\lib\screens\hospital_screen.dart",
    r"d:\KHIVISION\Mobile-App\lib\widgets\incident_card.dart",
]

URDU_JSON_PATH = r"d:\KHIVISION\Mobile-App\assets\ur.json"

# Additional translations to inject into ur.json
NEW_TRANSLATIONS = {
    # Case Details
    "Case Details": "کیس کی تفصیلات",
    "Case Detail": "کیس کی تفصیل",
    "INCIDENT DETAILS": "حادثے کی تفصیلات",
    "INCIDENT LOCATION": "حادثے کی جگہ",
    "CASE JOURNEY": "کیس کا سفر",
    "EMERGENCY NUMBERS": "ہنگامی نمبر",
    "HOW TO REPORT PROPERLY": "صحیح طریقے سے رپورٹ کیسے کریں",
    "SAFETY GUIDELINES": "حفاظتی رہنما اصول",
    "FREQUENTLY ASKED QUESTIONS": "اکثر پوچھے جانے والے سوالات",
    "Location unavailable": "مقام دستیاب نہیں",
    "Open in Google Maps": "گوگل میپس میں کھولیں",
    "Incident Reported": "حادثہ رپورٹ کیا گیا",
    "Awaiting Validation": "تصدیق کے منتظر",
    "Admin Approved": "ایڈمن سے منظور شدہ",
    "Responder Assigned": "جواب دہندہ مقرر کر دیا گیا",
    "En Route to Location": "راستے میں ہے",
    "Responder Arrived": "پہنچ گیا ہے",
    "Patient Picked Up": "مریض کو اٹھا لیا گیا",
    "Transporting to Hospital": "ہسپتال منتقل کیا جا رہا ہے",
    "Delivered to Hospital": "ہسپتال پہنچا دیا گیا",
    "Hospital Admitted": "ہسپتال میں داخل کر دیا گیا",
    "You will be notified once the patient reaches the hospital.": "مریض ہسپتال پہنچنے پر آپ کو مطلع کر دیا جائے گا۔",
    "Emergency Rescue": "ہنگامی ریسکیو",
    "Take clear photos of the incident scene from multiple angles.": "مختلف زاویوں سے حادثے کے منظر کی واضح تصاویر لیں۔",
    "Ensure GPS is Active": "یقینی بنائیں کہ جی پی ایس فعال ہے",
    "Allow location access so responders can find you quickly.": "مقام تک رسائی کی اجازت دیں تاکہ جواب دہندگان آپ کو جلدی تلاش کر سکیں۔",
    "Provide a brief description of what happened for faster response.": "تیز تر جواب کے لیے کیا ہوا اس کی مختصر تفصیل فراہم کریں۔",
    "How do I submit an incident report?": "میں حادثے کی رپورٹ کیسے جمع کرواؤں؟",
    "Tap \"Report Incident\" on the dashboard, allow location access, capture photos, and tap Submit.": "ڈیش بورڈ پر \"حادثہ رپورٹ کریں\" پر ٹیپ کریں، مقام تک رسائی کی اجازت دیں، تصاویر کھینچیں اور جمع کروائیں پر ٹیپ کریں۔",
    "Can I track my case?": "کیا میں اپنے کیس کو ٹریک کر سکتا ہوں؟",
    "Yes. Tap on any case in \"My Cases\" to view the full journey timeline and map.": "جی ہاں۔ اپنے کیس کا مکمل سفر اور نقشہ دیکھنے کے لیے \"میرے کیسز\" میں کسی بھی کیس پر ٹیپ کریں۔",
    "What happens after I submit?": "میرے جمع کروانے کے بعد کیا ہوتا ہے؟",
    "Your report is reviewed by our team. A driver and hospital will be assigned and you will be notified.": "آپ کی رپورٹ کا ہماری ٹیم جائزہ لیتی ہے۔ ایک ڈرائیور اور ہسپتال تفویض کیا جائے گا اور آپ کو مطلع کیا جائے گا۔",
    "What if my location is wrong?": "اگر میرا مقام غلط ہو تو کیا ہوگا؟",
    "Tap the Refresh button on the reporting screen to re-fetch your GPS location.": "اپنا جی پی ایس مقام دوبارہ حاصل کرنے کے لیے رپورٹنگ اسکرین پر ریفریش بٹن کو دبائیں۔",
    "Do not put yourself in danger while reporting. Stay at a safe distance.": "رپورٹ کرتے وقت اپنے آپ کو خطرے میں نہ ڈالیں۔ محفوظ فاصلے پر رہیں۔",
    "Ensure the area is clear for emergency vehicles to arrive.": "یقینی بنائیں کہ ہنگامی گاڑیوں کے پہنچنے کے لیے جگہ صاف ہے۔",
    "Police": "پولیس",
    "Fire Brigade": "فائر بریگیڈ",
    "Ambulance": "ایمبولینس",
    "Rescue": "ریسکیو",

    # Admin / Super Admin / Department Dashboards
    "Admin Control Center": "ایڈمن کنٹرول سینٹر",
    "Incident Management System": "انسیڈنٹ مینجمنٹ سسٹم",
    "DASHBOARD OVERVIEW": "ڈیش بورڈ کا جائزہ",
    "DECISION ANALYTICS (LIFETIME)": "فیصلے کے تجزیات (لائف ٹائم)",
    "DEPARTMENT WORKLOAD": "محکمہ کا کام",
    "DETAILED REPORT": "تفصیلی رپورٹ",
    "EFFICIENCY METRICS (AVG MIN)": "کارکردگی کی پیمائش (اوسط منٹ)",
    "EMERGENCY CONTACTS": "ہنگامی رابطے",
    "INFORMATION": "معلومات",
    "JOURNEY PROGRESS": "سفر کی پیشرفت",
    "JOURNEY TIMELINE": "سفر کی ٹائم لائن",
    "LIVE DRIVER MAP": "براہ راست ڈرائیور کا نقشہ",
    "LOCATION / ADDRESS": "مقام / پتہ",
    "OPERATIONAL INSIGHTS": "آپریشنل بصیرت",
    "PENDING REQUEST": "زیر التواء درخواست",
    "PERFORMANCE DETAILS": "کارکردگی کی تفصیلات",
    "PERFORMANCE METRICS": "کارکردگی کے میٹرکس",
    "PRIORITY ACCESS": "ترجیحی رسائی",
    "PROCESSING SUMMARY": "پروسیسنگ کا خلاصہ",
    "QUICK ACTIONS": "فوری اقدامات",
    "RECENT ACTIVITY": "حالیہ سرگرمی",
    "REQUEST": "درخواست",
    "SHORT DESCRIPTION": "مختصر تفصیل",
    "SUBMIT EMERGENCY REPORT": "ہنگامی رپورٹ جمع کروائیں",
    "Save Changes": "تبدیلیاں محفوظ کریں",
    "Search incidents...": "کیسز تلاش کریں...",
    "Search patients...": "مریض تلاش کریں...",
    "Search users...": "صارفین تلاش کریں...",
    "Select Closest Driver": "قریب ترین ڈرائیور منتخب کریں",
    "Select a hospital to route to": "منتقل کرنے کے لیے ہسپتال منتخب کریں",
    "Send Request": "درخواست بھیجیں",
    "Efficiency (Avg Min)": "کارکردگی (اوسط منٹ)",
    "TRIAGE EFFICIENCY (AVG MIN)": "ٹرائیج کی کارکردگی (اوسط منٹ)",
    "BED AVAILABILITY": "بیڈز کی دستیابی",
    "COMMON CASES": "عام کیسز",
    "ACCIDENT CATEGORIES": "حادثات کے زمرے",
    "AI CONFIDENCE ANALYSIS": "اے آئی اعتماد کا تجزیہ",
    "ALL DRIVERS": "تمام ڈرائیورز",
    "ASSIGNED": "تفویض شدہ",
    "ASSIGNMENT CONFIRMED": "تفویض کی تصدیق ہو گئی",
    "Actions": "اقدامات",
    "Total": "کل",
    "Pending": "زیر التواء",
    "Approved": "منظور شدہ",
    "Done": "ہو گیا",
    "Rejected": "مسترد شدہ",
    "Avg Triage": "اوسط ٹرائیج",
    "Overview": "جائزہ",
    "Users": "صارفین",
    "Drivers": "ڈرائیورز",
    "Entities": "ادارے",
    "Quick Stats": "فوری اعدادوشمار",
    "Super Admin Control": "سپر ایڈمن کنٹرول",
    "Complete System Management": "مکمل سسٹم مینجمنٹ",
    "Department Dashboard": "محکمہ ڈیش بورڈ",
    "HOSPITAL OVERVIEW": "اسپتال کا جائزہ",
    "Accept Patient": "مریض قبول کریں",
    "Additional Details": "اضافی تفصیلات",
    "Admit Patient": "مریض کو داخل کریں",
    "All Admins": "تمام ایڈمنز",
    "All Departments": "تمام محکمہ جات",
    "All Drivers": "تمام ڈرائیورز",
    "All Hospitals": "تمام ہسپتال",
    "All Incidents": "تمام حادثات",
    "All Roles Overview": "تمام کرداروں کا جائزہ",
    "All Users": "تمام صارفین",
    "Ambulance Service": "ایمبولینس سروس",
    "Any extra information? (e.g., number of people, specific location)": "کوئی اضافی معلومات؟ (مثلاً لوگوں کی تعداد، مخصوص مقام)",
    "Approve": "منظور کریں",
    "Approve All": "سب منظور کریں",
    "Approve Incident": "حادثہ منظور کریں",
    "Assign": "تفویض کریں",
    "Assign Department": "محکمہ تفویض کریں",
    "Assign Driver": "ڈرائیور تفویض کریں",
    "Assign Drivers": "ڈرائیورز تفویض کریں",
    "Available": "دستیاب",
    "Busy": "مصروف",
    "Bypass admin approval": "ایڈمن کی منظوری کو نظرانداز کریں",
    "CANCEL": "منسوخ کریں",
    "CHHIPA DRIVER": "چھیپا ڈرائیور",
    "CREATE EMERGENCY": "ایمرجنسی بنائیں",
    "CURRENT": "موجودہ",
    "Cancel Request": "درخواست منسوخ کریں",
    "Capture Clear Photos": "واضح تصاویر کھینچیں",
    "Case Resolved": "کیس حل ہو گیا",
    "Clear Selection": "انتخاب صاف کریں",
    "Clear manual driver assignment": "دستی ڈرائیور تفویض صاف کریں",
    "Confirm Hospital": "ہسپتال کی تصدیق کریں",
    "Contact Name": "رابطہ کار کا نام",
    "Contact our support team": "ہماری سپورٹ ٹیم سے رابطہ کریں",
    "Critical": "انتہائی تشویشناک",
    "Current Location": "موجودہ مقام",
    "DISMISS": "خارج کریں",
    "Data refreshed successfully": "ڈیٹا کامیابی سے تازہ کر دیا گیا",
    "Decision Analytics (Lifetime)": "فیصلے کے تجزیات (لائف ٹائم)",
    "Department": "محکمہ",
    "Department Analytics": "محکمہ کے تجزیات",
    "Department Load": "محکمہ کا کام",
    "Department Name": "محکمہ کا نام",
    "Department Ops": "محکمہ کے آپریشنز",
    "Department settings will be available in the next update.": "محکمہ کی ترتیبات اگلی اپ ڈیٹ میں دستیاب ہوں گی۔",
    "Detailed Analytics": "تفصیلی تجزیات",
    "Details": "تفصیلات",
    "Direct Emergency Report": "براہ راست ہنگامی رپورٹ",
    "Discharge Patient": "مریض کو ڈسچارج کریں",
    "Driving License": "ڈرائیونگ لائسنس",
    "EDHI DRIVER": "ایدھی ڈرائیور",
    "Emergency Protocol": "ہنگامی پروٹوکول",
    "Ensure GPS is Active": "یقینی بنائیں کہ جی پی ایس فعال ہے",
    "Enter reason...": "وجہ درج کریں...",
    "Error loading analytics": "تجزیات لوڈ کرنے میں خرابی",
    "Go to Analytics": "تجزیات پر جائیں",
    "Help & Emergency Contacts": "مدد اور ہنگامی رابطے",
    "Help & Support": "مدد اور سپورٹ",
    "High Priority Alert": "اعلی ترجیحی الرٹ",
    "High System Activity": "سسٹم کی اعلی سرگرمی",
    "Hospital Name": "ہسپتال کا نام",
    "Hospital Rejected": "ہسپتال نے مسترد کر دیا",
    "Hospital settings will be available in the next update.": "ہسپتال کی ترتیبات اگلی اپ ڈیٹ میں دستیاب ہوں گی۔",
    "Incident Statistics": "حادثے کے اعداد و شمار",
    "Incident Tracking": "حادثہ ٹریکنگ",
    "Incoming Patient Request": "آنے والے مریض کی درخواست",
    "Just now": "ابھی ابھی",
    "Keep the Area Clear": "علاقہ صاف رکھیں",
    "LIVE": "براہ راست",
    "Live Driver Map": "براہ راست ڈرائیور نقشہ",
    "Live Driver Tracking": "براہ راست ڈرائیور ٹریکنگ",
    "Location updates every 10 seconds": "مقام ہر 10 سیکنڈ میں اپ ڈیٹ ہوتا ہے",
    "Login Failed": "لاگ ان ناکام رہا",
    "MAP LEGEND": "نقشہ لیجنڈ",
    "MY CASES": "میرے کیسز",
    "Manage": "نظم کریں",
    "Manager Name": "مینیجر کا نام",
    "My Statistics": "میرے اعداد و شمار",
    "Nearest Hospitals": "قریبی ہسپتال",
    "Need more help?": "مزید مدد کی ضرورت ہے؟",
    "New entries will appear here": "نئی اندراجات یہاں ظاہر ہوں گی",
    "No admitted patients": "کوئی داخل شدہ مریض نہیں",
    "No discharged patients": "کوئی ڈسچارج شدہ مریض نہیں",
    "No drivers available": "کوئی ڈرائیور دستیاب نہیں",
    "No incoming patients": "کوئی آنے والا مریض نہیں",
    "No new notifications": "کوئی نئی اطلاعات نہیں",
    "No recent activity recorded": "کوئی حالیہ سرگرمی ریکارڈ نہیں کی گئی",
    "Open in Google Maps": "گوگل میپس میں کھولیں",
    "Optional": "اختیاری",
    "Patient Arriving!": "مریض پہنچ رہا ہے!",
    "Performance Metrics": "کارکردگی کے میٹرکس",
    "Phone": "فون",
    "Please proceed to the hospital immediately.": "براہ کرم فوری طور پر ہسپتال جائیں۔",
    "Please provide a reason:": "براہ کرم ایک وجہ فراہم کریں:",
    "Prepare to Admit Patient": "مریض کو داخل کرنے کی تیاری کریں",
    "REJECT": "مسترد کریں",
    "RESPOND": "جواب دیں",
    "Real-time ambulance locations": "ایمبولینس کے ریئل ٹائم مقامات",
    "Recent System Activity": "حالیہ سسٹمز کی سرگرمی",
    "Refresh": "تازہ کریں",
    "Refresh Drivers": "ڈرائیورز تازہ کریں",
    "Refresh location": "مقام تازہ کریں",
    "Reject All": "سب مسترد کریں",
    "Rejection Reason": "مسترد کرنے کی وجہ",
    "Stable": "مستحکم",
    "Start Transport": "منتقلی شروع کریں",
    "Stay Safe": "محفوظ رہیں",
    "System Analytics": "سسٹم تجزیات",
    "System Notifications": "سسٹم اطلاعات",
    "System Performance": "سسٹم کی کارکردگی",
    "System Settings": "سسٹم کی ترتیبات",
    "System settings will be available in the next update.": "سسٹم کی ترتیبات اگلی اپ ڈیٹ میں دستیاب ہوں گی۔",
    "System settings would be configured here": "سسٹم کی ترتیبات یہاں کنفیگر کی جائیں گی",
    "Tap + to report a new incident": "نیا حادثہ رپورٹ کرنے کے لیے + دبائیں",
    "Tap on a driver marker to assign them to this emergency.": "اس ہنگامی صورتحال کے لیے ڈرائیور تفویض کرنے کے لیے ان کے مارکر پر ٹیپ کریں۔",
    "Top Categories": "اعلی زمرہ جات",
    "Try Another Hospital": "کوئی دوسرا ہسپتال آزمائیں",
    "Updated just now": "ابھی ابھی اپ ڈیٹ ہوا",
    "Urgent": "فوری",
    "Urgent Assignments Needed": "فوری تفویض کی ضرورت ہے",
    "User Statistics": "صارف کے اعدادوشمار",
    "VIEW": "دیکھیں",
    "VIEW CASE": "کیس دیکھیں",
    "VIEW INCIDENT": "حادثہ دیکھیں",
    "View Details": "تفصیلات دیکھیں",
    "View Summary": "خلاصہ دیکھیں",
    "Waiting for Hospital": "ہسپتال کا انتظار",
    "Welcome Roshik": "خوش آمدید روشک",
    "YOU": "آپ",
    "You will be notified once the patient reaches the hospital.": "مریض ہسپتال پہنچنے پر آپ کو مطلع کر دیا جائے گا۔",
    "admin rejected": "ایڈمن نے مسترد کر دیا",
    "e.g. Near Star Gate, Shahrah-e-Faisal": "مثلاً اسٹار گیٹ، شاہراہ فیصل کے قریب",
    "e.g. Traffic accident, elderly person collapsed...": "مثلاً ٹریفک حادثہ، بزرگ شخص گر گیا...",
    "incl. in-progress": "بشمول جاری",
    "just now": "ابھی ابھی",
    "Category": "زمرہ",
    "Priority": "ترجیح",
    "Date": "تاریخ",
    "Location": "مقام",
    "Description": "تفصیل",
    "Incident": "واقعہ",
    "Hospital": "ہسپتال",
    "Driver": "ڈرائیور",
    "Reported": "رپورٹ کیا گیا",
    "Assigned Driver": "تفویض شدہ ڈرائیور",
    "No photos available": "کوئی تصویر دستیاب نہیں",
    "Timeline": "ٹائم لائن",
    "Created": "بنایا گیا",
    "Updated": "اپ ڈیٹ کیا گیا",
    "Status": "حیثیت",
    "Photos": "تصاویر",
}

def inject_imports(content):
    provider_import = "import 'package:incident_reporting_app/provider/language_provider.dart';"
    pub_provider = "import 'package:provider/provider.dart';"
    
    lines = content.split('\n')
    has_lang = False
    has_provider = False
    last_import_idx = -1
    
    for idx, line in enumerate(lines):
        if 'language_provider.dart' in line:
            has_lang = True
        if 'package:provider/provider.dart' in line:
            has_provider = True
        if line.strip().startswith('import '):
            last_import_idx = idx
            
    if not has_lang and last_import_idx != -1:
        lines.insert(last_import_idx + 1, provider_import)
        last_import_idx += 1
    if not has_provider and last_import_idx != -1:
        lines.insert(last_import_idx + 1, pub_provider)
        
    return '\n'.join(lines)

def inject_lang_declaration(content):
    # Safe line-by-line check to inject "final lang = context.watch<LanguageProvider>();"
    lines = content.split('\n')
    inside_build = False
    modified_lines = []
    
    for line in lines:
        modified_lines.append(line)
        if 'Widget build(' in line and 'context' in line:
            inside_build = True
            continue
        if inside_build:
            if '{' in line:
                # Look ahead to see if 'lang =' is already defined
                found_watch = False
                for future_line in lines[lines.index(line):lines.index(line)+5]:
                    if 'LanguageProvider' in future_line or 'context.watch<' in future_line or 'final lang =' in future_line:
                        found_watch = True
                        break
                if not found_watch:
                    modified_lines.append("    final lang = context.watch<LanguageProvider>();")
                inside_build = False
                
    return '\n'.join(modified_lines)

def translate_strings(content):
    # This matches Text('KNOWN_STRING') / Text("KNOWN_STRING") or standard labels
    
    # 1. Matches Text('...')
    def text_replacer1(match):
        full = match.group(0)
        str_val = match.group(1)
        if str_val in NEW_TRANSLATIONS:
            if 'lang.tr' in full or 'tr(' in full:
                return full
            if full.strip().startswith('const '):
                return f"Text(lang.tr('{str_val}')"
            return f"Text(lang.tr('{str_val}')"
        return full

    content = re.sub(r"\b(?:const\s+)?Text\(\s*'([^'\\]+)'", text_replacer1, content)
    content = re.sub(r'\b(?:const\s+)?Text\(\s*"([^"\\]+)"', lambda m: f"Text(lang.tr('{m.group(1)}')" if m.group(1) in NEW_TRANSLATIONS else m.group(0), content)

    # 2. Match simple fields: labelText, hintText, tooltip, label, helperText
    for field in ['labelText', 'hintText', 'helperText', 'tooltip', 'label', 'emptyMessage', 'emptyTitle']:
        content = re.sub(rf"\b{field}:\s*'([^'\\]+)'", lambda m: f"{field}: lang.tr('{m.group(1)}')" if m.group(1) in NEW_TRANSLATIONS else m.group(0), content)
        content = re.sub(rf'\b{field}:\s*"([^"\\]+)"', lambda m: f"{field}: lang.tr('{m.group(1)}')" if m.group(1) in NEW_TRANSLATIONS else m.group(0), content)
        
    return content

def main():
    print("Starting robust translation injection...")
    
    # Update ur.json first
    with open(URDU_JSON_PATH, 'r', encoding='utf8') as f:
        ur_dict = json.load(f)
        
    ur_dict.update(NEW_TRANSLATIONS)
    
    with open(URDU_JSON_PATH, 'w', encoding='utf8') as f:
        json.dump(ur_dict, f, ensure_ascii=False, indent=2)
        
    print(f"Updated ur.json with new entries.")

    for filepath in TARGET_FILES:
        if not os.path.exists(filepath):
            print(f"File not found: {filepath}")
            continue
            
        print(f"Processing: {os.path.basename(filepath)}")
        with open(filepath, 'r', encoding='utf8') as f:
            content = f.read()
            
        original = content
        
        # Apply translation workflow
        content = inject_imports(content)
        content = inject_lang_declaration(content)
        content = translate_strings(content)
        
        if content != original:
            with open(filepath, 'w', encoding='utf8') as f:
                f.write(content)
            print(f"Translated and updated {os.path.basename(filepath)}!")
        else:
            print(f"No modifications made to {os.path.basename(filepath)}.")

if __name__ == '__main__':
    main()
