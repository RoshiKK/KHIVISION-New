/**
 * translate_app.js
 * 
 * Extracts ALL unique UI strings from lib/screens Dart files,
 * replaces static Text('...') with tr()-wrapped versions,
 * and produces a comprehensive ur.json dictionary.
 */

const fs = require('fs');
const path = require('path');

// ─── CONFIG ──────────────────────────────────────────────────────────────────
const SCREENS_DIR = path.join(__dirname, 'lib', 'screens');
const URDU_JSON   = path.join(__dirname, 'assets', 'ur.json');

// URDU TRANSLATIONS — comprehensive dictionary
const URDU_DICT = {
  // ── Auth / Login / Register ────────────────────────────────────────────────
  "Login": "لاگ ان",
  "Register": "رجسٹر کریں",
  "Email": "ای میل",
  "Password": "پاس ورڈ",
  "Forgot Password?": "پاس ورڈ بھول گئے؟",
  "Sign In": "سائن ان",
  "Don't have an account?": "اکاؤنٹ نہیں ہے؟",
  "Already have an account?": "پہلے سے اکاؤنٹ ہے؟",
  "Create Account": "اکاؤنٹ بنائیں",
  "Full Name": "پورا نام",
  "Phone Number (11 digits)": "فون نمبر (11 ہندسے)",
  "CNIC Number (13 digits)": "شناختی کارڈ نمبر (13 ہندسے)",
  "Select Your Role": "اپنا کردار منتخب کریں",
  "Citizen": "شہری",
  "Driver": "ڈرائیور",
  "Driver Information": "ڈرائیور کی معلومات",
  "Ambulance Service *": "ایمبولینس سروس *",
  "Select Ambulance Service": "ایمبولینس سروس منتخب کریں",
  "Driving License Number *": "ڈرائیونگ لائسنس نمبر *",
  "Vehicle Registration Number *": "گاڑی رجسٹریشن نمبر *",
  "Years of Driving Experience *": "ڈرائیونگ کا تجربہ (سال) *",
  "Emergency Contact Number *": "ہنگامی رابطہ نمبر *",
  "Blood Group (Optional)": "بلڈ گروپ (اختیاری)",
  "Select Blood Group": "بلڈ گروپ منتخب کریں",
  "Registration successful! Please login to continue.": "رجسٹریشن کامیاب! جاری رہنے کے لیے لاگ ان کریں۔",

  // ── Citizen Dashboard ──────────────────────────────────────────────────────
  "Citizen Dashboard": "شہری ڈیش بورڈ",
  "Good Morning": "صبح بخیر",
  "Good Afternoon": "نماز ظہر مبارک",
  "Good Evening": "شام بخیر",
  "Total Cases": "کل کیسز",
  "Active": "فعال",
  "Resolved": "حل شدہ",
  "My Cases": "میرے کیسز",
  "Help": "مدد",
  "Report": "رپورٹ",
  "Track": "ٹریک کریں",
  "All": "سب",
  "Pending": "زیر التواء",
  "In Progress": "جاری",
  "No cases found": "کوئی کیس نہیں ملا",
  "No cases yet": "ابھی تک کوئی کیس نہیں",
  "Report an Incident": "حادثہ رپورٹ کریں",
  "Tap below to report your first incident": "پہلا حادثہ رپورٹ کرنے کے لیے نیچے دبائیں",
  "Report Incident": "حادثہ رپورٹ کریں",
  "View All": "سب دیکھیں",
  "List": "فہرست",
  "Grid": "گرڈ",
  "Search cases...": "کیسز تلاش کریں...",
  "Filter": "فلٹر",
  "Logout": "لاگ آؤٹ",
  "Logout?": "لاگ آؤٹ کریں؟",
  "Are you sure you want to logout?": "کیا آپ واقعی لاگ آؤٹ کرنا چاہتے ہیں؟",
  "Cancel": "منسوخ",
  "Confirm": "تصدیق کریں",
  "Tracking": "ٹریکنگ",
  "Driver Location": "ڈرائیور کی جگہ",
  "Driver is on the way": "ڈرائیور راستے میں ہے",
  "Incident Location": "حادثے کی جگہ",
  "Close": "بند کریں",
  "Stop Tracking": "ٹریکنگ بند کریں",
  "Live Tracking": "براہ راست ٹریکنگ",
  "Case Details": "کیس کی تفصیلات",
  "Status": "حیثیت",
  "Category": "زمرہ",
  "Priority": "ترجیح",
  "Date": "تاریخ",
  "Location": "مقام",
  "Description": "تفصیل",
  "AI Score": "اے آئی اسکور",
  "AI Verified": "اے آئی سے تصدیق شدہ",
  "Not Verified": "غیر تصدیق شدہ",
  "High": "زیادہ",
  "Medium": "درمیانہ",
  "Low": "کم",
  "Unknown": "نامعلوم",
  "No location": "کوئی مقام نہیں",
  "No description provided": "کوئی تفصیل فراہم نہیں",
  "Track Driver": "ڈرائیور ٹریک کریں",
  "No driver assigned yet": "ابھی تک کوئی ڈرائیور مقرر نہیں",
  "Loading...": "لوڈ ہو رہا ہے...",
  "Error": "خرابی",
  "Retry": "دوبارہ کوشش کریں",

  // ── Driver Dashboard ───────────────────────────────────────────────────────
  "Driver Dashboard": "ڈرائیور ڈیش بورڈ",
  "My Stats": "میرے اعداد و شمار",
  "Settings": "ترتیبات",
  "Assigned Incidents": "مقرر کردہ حادثات",
  "Completed": "مکمل",
  "Pending Incidents": "زیر التواء حادثات",
  "Active Incidents": "فعال حادثات",
  "Incident Details": "حادثے کی تفصیلات",
  "Accept": "قبول کریں",
  "Reject": "رد کریں",
  "Complete": "مکمل کریں",
  "Mark as Complete": "مکمل کے طور پر نشان زد کریں",
  "No active incidents": "کوئی فعال حادثہ نہیں",
  "No pending incidents": "کوئی زیر التواء حادثہ نہیں",
  "No completed incidents": "کوئی مکمل شدہ حادثہ نہیں",
  "NEW INCIDENT ASSIGNED TO YOU": "نیا حادثہ آپ کو مقرر کیا گیا",
  "Respond": "جواب دیں",
  "Dismiss": "برخاست کریں",
  "Time": "وقت",
  "Distance": "فاصلہ",
  "Address": "پتہ",
  "Navigate": "نیویگیٹ کریں",
  "Call": "کال کریں",
  "Map": "نقشہ",
  "Today": "آج",
  "This Week": "اس ہفتے",
  "This Month": "اس مہینے",
  "Total Completed": "کل مکمل",
  "Average Response": "اوسط جواب",
  "Driver Stats": "ڈرائیور اعداد و شمار",
  "Performance": "کارکردگی",
  "Recent Activity": "حالیہ سرگرمی",
  "No stats available": "کوئی اعداد و شمار دستیاب نہیں",
  "Online": "آن لائن",
  "Offline": "آف لائن",
  "Go Online": "آن لائن ہوں",
  "Go Offline": "آف لائن ہوں",
  "Are you sure you want to reject this incident?": "کیا آپ واقعی اس حادثے کو رد کرنا چاہتے ہیں؟",
  "Are you sure you want to mark this incident as complete?": "کیا آپ واقعی اس حادثے کو مکمل کے طور پر نشان زد کرنا چاہتے ہیں؟",

  // ── Report Screen ─────────────────────────────────────────────────────────
  "Report Emergency": "ایمرجنسی رپورٹ کریں",
  "Photo Evidence": "تصویری ثبوت",
  "Required": "ضروری",
  "Tap to add photo": "تصویر شامل کرنے کے لیے ٹیپ کریں",
  "Camera opens instantly": "کیمرہ فوری طور پر کھلتا ہے",
  "Camera": "کیمرہ",
  "Gallery": "گیلری",
  "Photo added": "تصویر شامل کی گئی",
  "Add Description (Optional)": "تفصیل شامل کریں (اختیاری)",
  "Describe the incident...": "حادثے کی تفصیل بتائیں...",
  "Submit Report": "رپورٹ جمع کروائیں",
  "Report Submitted!": "رپورٹ جمع ہو گئی!",
  "Admin have been notified. Track progress on your dashboard.": "ایڈمن کو اطلاع دی گئی ہے۔ اپنے ڈیش بورڈ پر پیشرفت ٹریک کریں۔",
  "Go to Dashboard": "ڈیش بورڈ پر جائیں",
  "Cancel Report?": "رپورٹ منسوخ کریں؟",
  "All information will be lost. Are you sure?": "تمام معلومات ضائع ہو جائیں گی۔ کیا آپ یقین رکھتے ہیں؟",
  "Continue": "جاری رکھیں",
  "AI IS VERIFYING YOUR IMAGE": "اے آئی آپ کی تصویر کی تصدیق کر رہا ہے",
  "Analyzing accident severity...": "حادثے کی شدت کا تجزیہ ہو رہا ہے...",
  "Getting location...": "مقام تلاش ہو رہا ہے...",
  "Fetching address...": "پتہ حاصل ہو رہا ہے...",
  "Your Location": "آپ کا مقام",
  "Location services disabled": "مقام کی خدمات غیر فعال ہیں",
  "Enable in settings": "ترتیبات میں فعال کریں",
  "Permission denied": "اجازت نہیں دی گئی",
  "Grant location permission": "مقام کی اجازت دیں",
  "Location timeout": "مقام ٹائم آؤٹ",
  "Tap to retry": "دوبارہ کوشش کریں",

  // ── Help Screen ─────────────────────────────────────────────────────────
  "Emergency Contacts": "ہنگامی رابطے",
  "Frequently Asked Questions": "اکثر پوچھے جانے والے سوالات",
  "Safety Guidelines": "حفاظتی رہنما اصول",
  "Contact Support": "سپورٹ سے رابطہ کریں",
  "Call Now": "ابھی کال کریں",
  "Police": "پولیس",
  "Fire Brigade": "فائر بریگیڈ",
  "Ambulance": "ایمبولینس",
  "Rescue": "ریسکیو",
  "Send Email": "ای میل بھیجیں",
  "Chat Support": "چیٹ سپورٹ",

  // ── Case Detail ───────────────────────────────────────────────────────────
  "Case Detail": "کیس کی تفصیل",
  "Accident": "حادثہ",
  "Flood": "سیلاب",
  "Fire": "آگ",
  "Medical": "طبی",
  "Other": "دیگر",
  "Assigned Driver": "مقرر کردہ ڈرائیور",
  "Photos": "تصاویر",
  "No photos available": "کوئی تصویر دستیاب نہیں",
  "Timeline": "ٹائم لائن",
  "Created": "بنایا گیا",
  "Updated": "اپ ڈیٹ کیا گیا",

  // ── Splash / Onboarding ───────────────────────────────────────────────────
  "Welcome to KHIVISION": "کھی ویژن میں خوش آمدید",
  "Report incidents quickly and safely": "تیزی اور محفوظ طریقے سے حادثات رپورٹ کریں",
  "Get Started": "شروع کریں",
  "Skip": "چھوڑیں",
  "Next": "اگلا",

  // ── Misc / Shared ─────────────────────────────────────────────────────────
  "Search...": "تلاش کریں...",
  "No results found": "کوئی نتیجہ نہیں ملا",
  "Yes": "ہاں",
  "No": "نہیں",
  "Save": "محفوظ کریں",
  "Edit": "ترمیم کریں",
  "Delete": "حذف کریں",
  "Submit": "جمع کروائیں",
  "OK": "ٹھیک ہے",
  "Back": "واپس",
  "Done": "ہو گیا",
  "Error loading data": "ڈیٹا لوڈ کرنے میں خرابی",
  "Please try again": "براہ کرم دوبارہ کوشش کریں",
  "Network error": "نیٹ ورک خرابی",
  "Something went wrong": "کچھ غلط ہو گیا",
  "Success": "کامیابی",
  "Failed": "ناکام",
  "Confirm Logout": "لاگ آؤٹ کی تصدیق کریں",
  "e.g., ABC-123": "مثلاً: ABC-123",
  "Enter your name": "اپنا نام درج کریں",
  "Enter your email": "اپنا ای میل درج کریں",
  "Enter a valid email": "درست ای میل درج کریں",
  "Enter password": "پاس ورڈ درج کریں",
  "Minimum 6 characters required": "کم از کم 6 حروف درکار ہیں",
  "Enter CNIC": "شناختی کارڈ نمبر درج کریں",
  "CNIC must be exactly 13 digits": "شناختی کارڈ بالکل 13 ہندسوں کا ہونا چاہیے",
  "Enter phone number": "فون نمبر درج کریں",
  "Phone must be exactly 11 digits": "فون بالکل 11 ہندسوں کا ہونا چاہیے",
  "Phone must start with 03": "فون 03 سے شروع ہونا چاہیے",
  "Enter 11 digits starting with 03": "03 سے شروع ہونے والے 11 ہندسے درج کریں",
  "Ambulance service is required": "ایمبولینس سروس ضروری ہے",
  "License number is required": "لائسنس نمبر ضروری ہے",
  "Vehicle registration is required": "گاڑی رجسٹریشن ضروری ہے",
  "Years of experience is required": "تجربے کے سال ضروری ہیں",
  "Enter valid experience (minimum 1 year)": "درست تجربہ درج کریں (کم از کم 1 سال)",
  "Emergency contact is required": "ہنگامی رابطہ ضروری ہے",
  "Contact must be exactly 11 digits": "رابطہ بالکل 11 ہندسوں کا ہونا چاہیے",
  "Contact must start with 03": "رابطہ 03 سے شروع ہونا چاہیے",
  "unknown": "نامعلوم",
  "active": "فعال",
  "pending": "زیر التواء",
  "resolved": "حل شدہ",
  "in_progress": "جاری",
  "high": "زیادہ",
  "medium": "درمیانہ",
  "low": "کم",
  "Tab 1": "ٹیب 1",
  "Incidents": "حادثات",
  "Completed Incidents": "مکمل شدہ حادثات",
  "Photo Evidence Required": "تصویری ثبوت ضروری ہے",
  "Please take a photo of the incident": "براہ کرم حادثے کی تصویر لیں",
  "Please wait for location": "براہ کرم مقام کا انتظار کریں",
  "Rejected": "رد شدہ",
  "in progress": "جاری",
  "completed": "مکمل",
  "rejected": "رد شدہ",
  "mins": "منٹ",
  "km": "کلومیٹر",
  "No address": "کوئی پتہ نہیں",
  "View on Map": "نقشے پر دیکھیں",
  "Citizen": "شہری",
  "Role": "کردار",
  "Name": "نام",
  "Contact": "رابطہ",
  "Profile": "پروفائل",
  "Account": "اکاؤنٹ",
  "Language": "زبان",
  "English": "انگریزی",
  "Urdu": "اردو",
  "Recent Incidents": "حالیہ حادثات",
  "Live Map": "لائیو نقشہ",
  "Response Time": "جواب کا وقت",
  "Total Incidents": "کل حادثات",
  "Verified": "تصدیق شدہ",
  "Unverified": "غیر تصدیق شدہ",
  "Loading map...": "نقشہ لوڈ ہو رہا ہے...",
  "Location found": "مقام مل گیا",
  "Location unavailable": "مقام دستیاب نہیں",
  "No description": "کوئی تفصیل نہیں",
  "Report Submitted": "رپورٹ جمع ہو گئی",
  "Registration error": "رجسٹریشن خرابی",
  "Registration failed": "رجسٹریشن ناکام",
  "Unknown role": "نامعلوم کردار",
  "Create Account": "اکاؤنٹ بنائیں",
  "Fill in your details to get started": "شروع کرنے کے لیے اپنی تفصیلات پُر کریں",
  "Welcome": "خوش آمدید",
  "KHIVISION": "کھی ویژن",
  "Admin Control Center": "ایڈمن کنٹرول سینٹر",
  "Incident Management System": "انسیڈنٹ مینجمنٹ سسٹم",
  "Analytics": "تجزیات",
  "Export Data": "ڈیٹا ایکسپورٹ کریں",
  "Total": "کل",
  "Approved": "منظور شدہ",
  "Done": "ہو گیا",
  "Rejected": "مسترد شدہ",
  "Avg Triage": "اوسط ٹرائیج",
  "Processed": "عملدرآمد شدہ",
  "Active Now": "اب فعال",
  "System Overview": "سسٹم کا جائزہ",
  "Admin Dashboard": "ایڈمن ڈیش بورڈ",
  "Overview": "جائزہ",
  "Users": "صارفین",
  "Drivers": "ڈرائیورز",
  "Entities": "ادارے",
  "Quick Stats": "فوری اعدادوشمار",
  "Super Admin Control": "سپر ایڈمن کنٹرول",
  "Complete System Management": "مکمل سسٹم مینجمنٹ",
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
  "just now": "ابھی ابھی",};

// ─── HELPERS ──────────────────────────────────────────────────────────────────

function readDart(filePath) {
  return fs.readFileSync(filePath, 'utf8');
}

function writeDart(filePath, content) {
  fs.writeFileSync(filePath, content, 'utf8');
}

function getAllDartFiles(dir) {
  let results = [];
  const list = fs.readdirSync(dir);
  for (const file of list) {
    const fullPath = path.join(dir, file);
    const stat = fs.statSync(fullPath);
    if (stat.isDirectory()) {
      results = results.concat(getAllDartFiles(fullPath));
    } else if (file.endsWith('.dart')) {
      results.push(fullPath);
    }
  }
  return results;
}

// Ensure LanguageProvider is imported
function ensureImports(content, filePath) {
  const providerImport = "import 'package:incident_reporting_app/provider/language_provider.dart';";
  const providerImport2 = "import 'package:provider/provider.dart';";
  
  let modified = content;

  if (!modified.includes('language_provider.dart')) {
    // Insert after the last existing import
    const lastImportIdx = modified.lastIndexOf("import '");
    if (lastImportIdx !== -1) {
      const lineEnd = modified.indexOf('\n', lastImportIdx);
      modified = modified.slice(0, lineEnd + 1) + providerImport + '\n' + modified.slice(lineEnd + 1);
    }
  }

  if (!modified.includes("package:provider/provider.dart")) {
    const lastImportIdx = modified.lastIndexOf("import '");
    if (lastImportIdx !== -1) {
      const lineEnd = modified.indexOf('\n', lastImportIdx);
      modified = modified.slice(0, lineEnd + 1) + providerImport2 + '\n' + modified.slice(lineEnd + 1);
    }
  }

  return modified;
}

// ─── REPLACE LOGIC ───────────────────────────────────────────────────────────

/**
 * Replace simple static Text('...') / Text("...") with translated versions
 * Also handle const Text('...') -> Text(...)
 * Only replaces strings that exist in our URDU_DICT
 */
function translateContent(content) {
  let modified = content;

  // Replace `const Text('KNOWN_STRING')` → `Text(context.watch<LanguageProvider>().tr('KNOWN_STRING'))`
  modified = modified.replace(/\bconst\s+Text\(\s*'([^'\\]+)'\s*,/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `Text(context.watch<LanguageProvider>().tr('${str}'),`;
    }
    return match;
  });

  // Replace `const Text('KNOWN_STRING')` with no trailing comma
  modified = modified.replace(/\bconst\s+Text\(\s*'([^'\\]+)'\s*\)/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `Text(context.watch<LanguageProvider>().tr('${str}'))`;
    }
    return match;
  });

  // Replace `Text('KNOWN_STRING',` (non-const)
  modified = modified.replace(/(?<!const\s)\bText\(\s*'([^'\\]+)'\s*,/g, (match, str) => {
    if (URDU_DICT[str] !== undefined && !match.includes('context.watch')) {
      return `Text(context.watch<LanguageProvider>().tr('${str}'),`;
    }
    return match;
  });

  // Replace `Text('KNOWN_STRING')` (non-const, standalone)
  modified = modified.replace(/(?<!const\s)\bText\(\s*'([^'\\]+)'\s*\)/g, (match, str) => {
    if (URDU_DICT[str] !== undefined && !match.includes('context.watch')) {
      return `Text(context.watch<LanguageProvider>().tr('${str}'))`;
    }
    return match;
  });

  // labelText / hintText / helperText
  for (const field of ['labelText', 'hintText', 'helperText', 'emptyMessage', 'emptyTitle']) {
    const regex = new RegExp(`${field}:\\s*'([^'\\\\]+)'`, 'g');
    modified = modified.replace(regex, (match, str) => {
      if (URDU_DICT[str] !== undefined) {
        return `${field}: context.watch<LanguageProvider>().tr('${str}')`;
      }
      return match;
    });

    // also const version
    const regexConst = new RegExp(`${field}:\\s*const\\s+Text\\('([^'\\\\]+)'\\)`, 'g');
    modified = modified.replace(regexConst, (match, str) => {
      if (URDU_DICT[str] !== undefined) {
        return `${field}: Text(context.watch<LanguageProvider>().tr('${str}'))`;
      }
      return match;
    });
  }

  // AppBar title: const Text('...') 
  modified = modified.replace(/title:\s*const\s+Text\(\s*'([^'\\]+)'\s*\)/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `title: Text(context.watch<LanguageProvider>().tr('${str}'))`;
    }
    return match;
  });

  // BottomNavigationBarItem label:
  modified = modified.replace(/label:\s*'([^'\\]+)'/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `label: context.watch<LanguageProvider>().tr('${str}')`;
    }
    return match;
  });

  // SnackBar content: Text/const Text
  modified = modified.replace(/content:\s*const\s+Text\(\s*'([^'\\]+)'\s*\)/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `content: Text(context.watch<LanguageProvider>().tr('${str}'))`;
    }
    return match;
  });

  // tooltip: '...'
  modified = modified.replace(/tooltip:\s*'([^'\\]+)'/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `tooltip: context.watch<LanguageProvider>().tr('${str}')`;
    }
    return match;
  });

  // double-quote versions of Text("...")
  modified = modified.replace(/\bconst\s+Text\(\s*"([^"\\]+)"\s*\)/g, (match, str) => {
    if (URDU_DICT[str] !== undefined) {
      return `Text(context.watch<LanguageProvider>().tr('${str}'))`;
    }
    return match;
  });

  modified = modified.replace(/(?<!const\s)\bText\(\s*"([^"\\]+)"\s*\)/g, (match, str) => {
    if (URDU_DICT[str] !== undefined && !match.includes('context.watch')) {
      return `Text(context.watch<LanguageProvider>().tr('${str}'))`;
    }
    return match;
  });

  return modified;
}

// ─── MAIN ─────────────────────────────────────────────────────────────────────

function main() {
  console.log('🚀 Starting translation script...');
  console.log(`📁 Scanning: ${SCREENS_DIR}`);

  const files = getAllDartFiles(SCREENS_DIR);
  console.log(`📄 Found ${files.length} Dart files\n`);

  let totalChanges = 0;

  for (const filePath of files) {
    const relPath = path.relative(__dirname, filePath);
    const original = readDart(filePath);
    let modified = original;

    // Step 1: Inject imports
    modified = ensureImports(modified, filePath);

    // Step 2: Translate all Text() and string fields
    modified = translateContent(modified);

    if (modified !== original) {
      writeDart(filePath, modified);
      console.log(`✅ ${relPath}`);
      totalChanges++;
    } else {
      console.log(`⏭️  ${relPath} (no changes)`);
    }
  }

  // Step 3: Write comprehensive ur.json
  const existingUrdu = JSON.parse(fs.readFileSync(URDU_JSON, 'utf8'));
  const merged = { ...existingUrdu, ...URDU_DICT };
  fs.writeFileSync(URDU_JSON, JSON.stringify(merged, null, 2), 'utf8');
  console.log(`\n📚 ur.json updated with ${Object.keys(merged).length} translations`);

  console.log(`\n🎉 Done! Modified ${totalChanges}/${files.length} files.`);
}

main();
