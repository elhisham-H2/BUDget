import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case english = "English"
    case arabic = "Arabic"

    var id: String { rawValue }

    var nativeDisplayName: String {
        switch self {
        case .english: return "English"
        case .arabic: return "العربية"
        }
    }

    var flagEmoji: String {
        switch self {
        case .english: return "🇨🇦"
        case .arabic: return "🇴🇲"
        }
    }

    var localeIdentifier: String {
        switch self {
        case .english: return "en"
        case .arabic: return "ar"
        }
    }

    var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    var layoutDirection: LayoutDirection {
        switch self {
        case .english: return .leftToRight
        case .arabic: return .rightToLeft
        }
    }
}

enum AppAppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case auto = "Auto (System)"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var iconName: String {
        switch self {
        case .auto: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }
}

enum H2L10n {
    nonisolated(unsafe) static var currentLanguage: AppLanguage = .english

    static func t(_ key: String, language: AppLanguage? = nil) -> String {
        let lang = language ?? currentLanguage
        guard lang == .arabic else { return key }
        return arabicMap[key] ?? key
    }

    private static let arabicMap: [String: String] = [
        // Tabs
        "Home": "الرئيسية",
        "Plan": "الخطة",
        "Activity": "النشاط",
        "Wallet": "المحفظة",
        "Dashboard": "لوحة التحكم",
        "Plan & Family": "الخطة والعائلة",
        "Plan & Workspace": "الخطة والعمل",
        "Ledger & Map": "السجل والخريطة",
        "Wallet & Budgets": "المحفظة والميزانيات",
        "Wealth": "الثروة",
        "Next Bills": "الفواتير القادمة",
        "Edit Plan": "تعديل الخطة",
        "Show Cards, Goals & Breakdown": "عرض البطاقات والأهداف والتحليل",
        "Hide Cards, Goals & Breakdown": "إخفاء البطاقات والأهداف والتحليل",
        "Quick Preferences": "الإعدادات السريعة",
        "Advanced Tools, Sync & Info": "أدوات متقدمة والمزامنة",
        "Advanced Tools, Storage & Info": "أدوات متقدمة والتخزين",

        // Workspace Modes & Roles
        "Personal": "شخصي",
        "Family": "عائلي",
        "Business": "أعمال",
        "Owner": "المالك",
        "Spouse / Partner": "الزوج / الشريك",
        "Kid / Teen": "طفل / مراهق",
        "Roommate": "شريك سكن",
        "Boss / Executive": "المدير التنفيذي",
        "Finance Manager": "مدير مالي",
        "Employee": "موظف",

        // Appearance & Language
        "Auto (System)": "تلقائي (النظام)",
        "Light": "فاتح",
        "Dark": "داكن",
        "Appearance": "المظهر",
        "Theme Mode": "وضع المظهر",
        "Follows iPhone Light/Dark automatically": "يتبع وضع الآيفون الفاتح/الداكن تلقائياً",
        "Language": "اللغة",
        "App Language": "لغة التطبيق",
        "Workspace Mode": "وضع مساحة العمل",

        // Dashboard
        "Good Morning": "صباح الخير",
        "Good Afternoon": "مساء الخير",
        "Good Evening": "مساء النور",
        "TOTAL NET BALANCE": "صافي الرصيد الإجمالي",
        "ALLOWANCE BALANCE": "رصيد المصروف الشهري",
        "BUSINESS NET PROFIT": "صافي أرباح الشركة",
        "EMPLOYEE EXPENSE PORTAL": "بوابة مصروفات الموظف",
        "In the green": "في المسار السليم",
        "Deficit": "عجز",
        "Safe today": "الحد الآمن اليوم",
        "Income": "الدخل",
        "Expenses": "المصروفات",
        "Log Entry": "تسجيل عملية",
        "AI Coach": "المدرب الذكي",
        "Wallet, Apple Pay & Banks": "المحفظة، Apple Pay والبنوك",
        "Manage & Connect": "إدارة وربط",
        "Monthly Budget Health": "صحة الميزانية الشهرية",
        "Savings Goals": "أهداف الادخار",
        "Spending Breakdown": "توزيع المصروفات",
        "Recent Transactions": "أحدث العمليات",
        "See All": "عرض الكل",
        "Monthly Budget Blueprint": "مخطط الميزانية الشهري",
        "Family & Shared Bill Splits": "العائلة وتقسيم الفواتير",
        "Business Command & Approvals": "إدارة الأعمال والموافقات",
        "Upcoming Bills": "الفواتير القادمة",
        "Mark Paid": "تحديد كمدفوع",
        "Paid": "مدفوع",

        // Plan, Family & Business
        "Budget Plan": "خطة الميزانية",
        "Family & Splits": "العائلة والتقسيم",
        "Business Ops": "إدارة الأعمال",
        "Blueprint": "المخطط",
        "Business Workspace": "مساحة عمل الشركة",
        "Role Preview": "معاينة الدور",
        "Exit View": "خروج من المعاينة",
        "Team Members": "أعضاء الفريق",
        "Add Team Member": "إضافة عضو فريق",
        "Expense Claims": "مطالبات المصروفات",
        "Approval Queue": "قائمة الموافقات",
        "Submit Claim": "تقديم مطالبة",
        "Approve": "موافقة",
        "Reject": "رفض",
        "Approved": "مقبولة",
        "Pending": "قيد المراجعة",
        "Rejected": "مرفوضة",
        "Client Invoices": "فواتير العملاء",
        "New Invoice": "فاتورة جديدة",
        "Mark Invoice Paid": "تأكيد استلام الدفعة",
        "VAT / Tax Reserve": "احتياطي الضريبة",
        "Net Profit": "صافي الربح",
        "Revenue": "الإيرادات",
        "Team Spend": "إنفاق الفريق",
        "Pending Claims": "مطالبات معلقة",
        "Outstanding Receivables": "مستحقات قيد التحصيل",
        "Spending Cap": "سقف الإنفاق",
        "Restricted Employee View": "وضع الموظف المقيد",
        "Company profits, bank balances & admin approvals are hidden in Employee mode.": "أرباح الشركة وأرصدة البنوك وصلاحيات الموافقة مخفية في وضع الموظف.",

        // Settings & Auth
        "Command Center": "مركز التحكم",
        "Account & Personalization": "الحساب والتخصيص",
        "Save Profile Preferences": "حفظ تفضيلات الحساب",
        "Switch Account / Sign Out": "تبديل الحساب / تسجيل الخروج",
        "Done": "تم",
        "Cancel": "إلغاء",
        "Save": "حفظ",
        "Delete": "حذف",
        "Edit": "تعديل",
        "Create Account": "إنشاء حساب",
        "Create Fresh Account": "إنشاء حساب جديد",
        "Welcome to BUDget": "مرحباً بك في BUDget",
        "Create a private account to track budgets, bills, cards, and goals. All financial data stays stored locally on your device.": "أنشئ حساباً خاصاً لتتبع الميزانيات والفواتير والبطاقات والأهداف. تبقى جميع بياناتك المالية محفوظة محلياً على جهازك.",
        "SAVED PROFILES": "الحسابات المحفوظة",
        "Sign In to Vault": "تسجيل الدخول للمحفظة",
        "Sign In to Existing Account": "تسجيل الدخول لحساب حالي",
        "Sign In to Account": "تسجيل الدخول للحساب",
        "Existing Account Sign In": "تسجيل الدخول لحساب حالي",
        "Saved Local Accounts": "الحسابات المحلية المحفوظة",
        "Restore Account from Backup": "استعادة حساب من نسخة احتياطية",
        "Import Account Backup (.json)": "استيراد نسخة الحساب (.json)",
        "Username or Email": "اسم المستخدم أو البريد الإلكتروني",
        "Password / PIN (optional if none set)": "كلمة المرور / الرمز (اختياري)",
        "Incorrect password or PIN.": "كلمة المرور أو الرمز غير صحيح.",
        "Enter your username or email.": "أدخل اسم المستخدم أو البريد الإلكتروني.",
        "Sign In with Username / Email": "الدخول باسم المستخدم / البريد",
        "Hide Username Login": "إخفاء نموذج الدخول",
        "Privacy Mode (Hide Amounts)": "وضع الخصوصية (إخفاء الأرقام)",
        "Require Face ID / Touch ID": "طلب بصمة الوجه / الإصبع",
        "Use Face ID": "استخدام بصمة الوجه",
        "Use Touch ID": "استخدام بصمة الإصبع",
        "Use Optic ID": "استخدام بصمة العين",
        "Use Passcode": "استخدام رمز الدخول",
        "Switch Account": "تبديل الحساب",
        "Delete Account": "حذف الحساب",
        "Delete Account?": "حذف الحساب؟",
        "Auto-Tag GPS on Purchases": "تحديد الموقع تلقائياً للمشتريات",
        "Bill Due Reminders": "تذكير بمواعيد الفواتير",
        "On-Device SQLite Storage • Widgets & Live Activities": "تخزين SQLite على الجهاز • الويدجت والأنشطة الحية",
        "Local Storage & Widgets": "التخزين المحلي والويدجت"
    ]
}

extension String {
    var h2Localized: String {
        H2L10n.t(self)
    }
}
