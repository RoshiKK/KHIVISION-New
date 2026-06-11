import json
import re

ur_json_path = r"d:\KHIVISION\Mobile-App\assets\ur.json"
translate_js_path = r"d:\KHIVISION\Mobile-App\translate_app.js"

with open(ur_json_path, 'r', encoding='utf8') as f:
    ur_dict = json.load(f)

new_translations = {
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
    "Recent System Activity": "حالیہ سسٹم کی سرگرمی",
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
    "just now": "ابھی ابھی"
}

# 1. Update ur.json
ur_dict.update(new_translations)
with open(ur_json_path, 'w', encoding='utf8') as f:
    json.dump(ur_dict, f, ensure_ascii=False, indent=2)
print("Updated ur.json!")

# 2. Update translate_app.js
with open(translate_js_path, 'r', encoding='utf8') as f:
    js_content = f.read()

# We need to insert these translations into URDU_DICT in the JS file.
# Since URDU_DICT is a JS object literal, let's reconstruct or merge it.
# We will locate the URDU_DICT structure.
# Let's find "const URDU_DICT = {" and the closing "};"
dict_match = re.search(r'const URDU_DICT = \{([\s\S]*?)\};', js_content)
if dict_match:
    original_dict_str = dict_match.group(1)
    
    # We will append the new entries inside the dict string
    new_entries_str = ""
    for k, v in new_translations.items():
        # Avoid duplicating keys
        escaped_k = k.replace('"', '\\"')
        escaped_v = v.replace('"', '\\"')
        if f'"{escaped_k}":' not in original_dict_str and f"'{escaped_k}':" not in original_dict_str:
            new_entries_str += f'\n  "{escaped_k}": "{escaped_v}",'
            
    updated_dict_str = original_dict_str + new_entries_str
    js_content = js_content.replace(original_dict_str, updated_dict_str)
    
    with open(translate_js_path, 'w', encoding='utf8') as f:
        f.write(js_content)
    print("Updated translate_app.js!")
