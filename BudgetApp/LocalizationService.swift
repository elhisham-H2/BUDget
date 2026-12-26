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
        "Local Storage & Widgets": "التخزين المحلي والويدجت",

        // BUDget Cloud (same wording as the web app)
        "BUDget Cloud": "سحابة BUDget",
        "Connect to BUDget Cloud": "الاتصال بسحابة BUDget",
        "Optional. Your profile keeps working on this device without it.": "اختياري. يستمر ملفك في العمل على هذا الجهاز بدونها.",
        "Sync": "المزامنة",
        "Sync this budget": "مزامنة هذه الميزانية",
        "Copies your budget to the cloud, then keeps this device, the web and Android the same.": "ينسخ ميزانيتك إلى السحابة، ثم يبقي هذا الجهاز والويب وأندرويد متطابقة.",
        "This cloud account already has a budget. The two will be combined, so similar items may appear twice.": "يحتوي هذا الحساب السحابي على ميزانية بالفعل. سيتم دمج الميزانيتين، وقد تظهر العناصر المتشابهة مرتين.",
        "In the cloud but not on this device": "في السحابة وليس على هذا الجهاز",
        "Will change here to match the cloud": "سيتغير هنا ليطابق السحابة",
        "Upload and sync": "رفع ومزامنة",
        "Upload and sync this budget?": "رفع هذه الميزانية ومزامنتها؟",
        "Can't sync until fixed (check the name and amount)": "لا يمكن مزامنته حتى يتم إصلاحه (تحقق من الاسم والمبلغ)",
        "Transfers from other apps (only in card balances here)": "تحويلات من تطبيقات أخرى (تظهر هنا في أرصدة البطاقات فقط)",
        "The cloud didn't accept a change, so it may have been undone here. Check your latest edits.": "لم تقبل السحابة أحد التغييرات، وربما تم التراجع عنه هنا. تحقق من آخر تعديلاتك.",
        "Changes sync with the BUDget web and Android apps while this app is open. If two devices change the same thing, the last one to reach the cloud is kept.": "تتم مزامنة التغييرات مع تطبيقي BUDget على الويب وأندرويد أثناء فتح هذا التطبيق. إذا غيّر جهازان الشيء نفسه، يُحتفظ بآخر تغيير يصل إلى السحابة.",
        "Connecting…": "جارٍ الاتصال…",
        "Up to date": "محدّث",
        "Changes waiting to sync": "تغييرات بانتظار المزامنة",
        "Offline. Changes will sync when you're back online.": "غير متصل. ستتم مزامنة التغييرات عند عودة الاتصال.",
        "Sync is paused because a lot was deleted on this device.": "توقفت المزامنة مؤقتاً لأنه تم حذف الكثير على هذا الجهاز.",
        "Deleted items": "العناصر المحذوفة",
        "Bring them back": "استعادتها",
        "Delete them everywhere": "حذفها من كل مكان",
        "Delete them everywhere?": "حذفها من كل مكان؟",
        "They'll be removed from your other devices too.": "ستتم إزالتها من أجهزتك الأخرى أيضاً.",
        "Stop syncing and sign out?": "إيقاف المزامنة وتسجيل الخروج؟",
        "Sign out": "تسجيل الخروج",
        "Your budget stays on this device and in the cloud. Changes still waiting to sync won't reach the cloud.": "تبقى ميزانيتك على هذا الجهاز وفي السحابة. لن تصل التغييرات التي لم تتم مزامنتها إلى السحابة.",
        "Sign in again to keep syncing.": "سجّل الدخول مرة أخرى لمتابعة المزامنة.",
        "This cloud account has no budget anymore. Your budget is safe on this device.": "لم يعد هذا الحساب السحابي يحتوي على ميزانية. ميزانيتك محفوظة على هذا الجهاز.",
        "Syncing stopped because this profile's currency doesn't match the cloud.": "توقفت المزامنة لأن عملة هذا الملف لا تطابق السحابة.",
        "Syncing is paused. Only personal budgets sync.": "المزامنة متوقفة مؤقتاً. تتم مزامنة الميزانيات الشخصية فقط.",
        "Update BUDget to keep syncing.": "حدّث BUDget لمتابعة المزامنة.",
        "Syncing stopped. Open BUDget again to retry.": "توقفت المزامنة. افتح BUDget مرة أخرى لإعادة المحاولة.",
        "The currency can't change while this budget syncs.": "لا يمكن تغيير العملة أثناء مزامنة هذه الميزانية.",
        // Halal investing & the interest-free coach
        "Invest": "الاستثمار",
        "Can I Afford This?": "هل يمكنني تحمل هذا؟",
        "Enter amount (e.g. 125)": "أدخل المبلغ (مثل 125)",
        "Overall": "الإجمالي",
        "New Goal": "هدف جديد",
        "Balance owed": "الرصيد المستحق",
        "Cash balance": "الرصيد النقدي",
        "Credit limit": "حد الائتمان",
        "Interest rate (APR %)": "نسبة الفائدة السنوية (%)",
        "Payment due day": "يوم استحقاق الدفع",
        "Cashback (%)": "الاسترداد النقدي (%)",
        "Saving": "الادخار",
        "Interest-free": "بلا فوائد",
        "Insights": "التحليلات",
        "Section": "القسم",
        "Invest & save": "الاستثمار والادخار",
        "See all": "عرض الكل",
        "Other assets not listed under Invest": "أصول أخرى غير مدرجة في الاستثمار",
        "Total invested": "إجمالي الاستثمارات",
        "Accounts": "الحسابات",
        "Gold": "الذهب",
        "Add": "إضافة",
        "Left": "المتبقي",
        "Over by": "تجاوز بمقدار",
        "Name (optional)": "الاسم (اختياري)",
        "Type": "النوع",
        "Saved on this device and in your backups. It doesn't sync to the web or Android.": "محفوظ على هذا الجهاز وفي نسخك الاحتياطية. لا تتم مزامنته مع الويب أو أندرويد.",
        "Investment accounts": "حسابات الاستثمار",
        "Investment account": "حساب استثمار",
        "Investment accounts and gold": "حسابات الاستثمار والذهب",
        "Add your 401(k), IRA or Roth IRA to track how much room you have left.": "أضف حساب 401(k) أو IRA أو Roth IRA لمتابعة المساحة المتبقية لك.",
        "Add your TFSA, FHSA or RRSP to track how much room you have left.": "أضف حساب TFSA أو FHSA أو RRSP لمتابعة المساحة المتبقية لك.",
        "Contribution room": "مساحة المساهمة",
        "Uses the general yearly limit unless you enter your own. Check your exact room with the CRA or IRS before adding money.": "يستخدم الحد السنوي العام ما لم تُدخل حدك الخاص. تحقق من مساحتك الدقيقة لدى CRA أو IRS قبل إضافة المال.",
        "Price of 1 gram of 24K gold": "سعر غرام الذهب عيار 24",
        "Buying gold the halal way": "شراء الذهب بالطريقة الحلال",
        "Pay the full price right away. Don't buy with instalments, borrowed money or a credit card balance you'll carry.": "ادفع الثمن كاملاً فوراً. لا تشترِ بالتقسيط أو بمال مقترض أو برصيد بطاقة ائتمان لن تسدده.",
        "Take the gold the same day, or get proof that specific gold is set aside in your name.": "استلم الذهب في اليوم نفسه، أو احصل على إثبات بأن ذهباً محدداً مخصص باسمك.",
        "Avoid gold futures, margin trading and accounts that only track the price.": "تجنب عقود الذهب الآجلة والتداول بالهامش والحسابات التي تتبع السعر فقط.",
        "When swapping gold for gold, the pure weight must match.": "عند مبادلة ذهب بذهب، يجب أن يتساوى الوزن الصافي.",
        "Compare the dealer's price with the market price, and ask about storage and selling fees.": "قارن سعر البائع بسعر السوق، واسأل عن رسوم التخزين والبيع.",
        "Gold can lose value and pays no income, so many people keep it as only part of their savings.": "قد تنخفض قيمة الذهب وهو لا يدر دخلاً، لذلك يجعله كثيرون جزءاً فقط من مدخراتهم.",
        "General information, not financial, tax or religious advice. Prices can fall. Ask a qualified adviser or scholar about your situation.": "معلومات عامة وليست نصيحة مالية أو ضريبية أو فتوى. قد تنخفض الأسعار. اسأل مستشاراً مؤهلاً أو عالماً عن حالتك.",
        "Halal funds to look into": "صناديق حلال للاطلاع عليها",
        "The regular S&P 500 includes banks, alcohol and companies with a lot of debt. A Sharia version leaves those out.": "يشمل مؤشر S&P 500 العادي البنوك والكحول وشركات كثيرة الديون. النسخة المتوافقة مع الشريعة تستبعدها.",
        "S&P 500 companies that pass a Sharia screen. US-listed.": "شركات من S&P 500 تجتاز الفحص الشرعي. مدرج في أمريكا.",
        "Large and mid-size US companies that pass a Sharia screen. US-listed.": "شركات أمريكية كبيرة ومتوسطة تجتاز الفحص الشرعي. مدرج في أمريكا.",
        "Screened companies from many countries. Canadian-listed.": "شركات مفحوصة من دول عديدة. مدرج في كندا.",
        "Sukuk, which pay a share of income from real assets instead of bond interest. US-listed.": "صكوك تدفع حصة من دخل أصول حقيقية بدلاً من فوائد السندات. مدرج في أمريكا.",
        "Examples, not recommendations. Before buying, check the fund's current Sharia certificate, fees and holdings.": "أمثلة وليست توصيات. قبل الشراء، تحقق من الشهادة الشرعية الحالية للصندوق ورسومه ومكوناته.",
        "First, the main business must be halal: no banking, insurance, alcohol, pork, gambling, tobacco, weapons or adult content. Then enter these from the company's yearly report, all in the same unit.": "أولاً، يجب أن يكون النشاط الأساسي حلالاً: لا بنوك أو تأمين أو كحول أو لحم خنزير أو قمار أو تبغ أو أسلحة أو محتوى إباحي. ثم أدخل هذه الأرقام من التقرير السنوي للشركة بالوحدة نفسها.",
        "Market value": "القيمة السوقية",
        "Debt with interest": "ديون بفائدة",
        "Cash earning interest": "نقد يدر فائدة",
        "Total revenue": "إجمالي الإيرادات",
        "Non-halal income": "دخل غير حلال",
        "Debt under 30%": "الديون أقل من 30%",
        "Interest-earning cash under 30%": "النقد بفائدة أقل من 30%",
        "Non-halal income under 5%": "الدخل غير الحلال أقل من 5%",
        "Passes the number checks": "يجتاز فحص الأرقام",
        "Doesn't pass": "لا يجتاز",
        "Pass": "ناجح",
        "Fail": "غير ناجح",
        "Uses the AAOIFI limits. Other scholars and funds use slightly different ones.": "يستخدم حدود أيوفي (AAOIFI). يستخدم علماء وصناديق أخرى حدوداً مختلفة قليلاً.",
        "Check if a stock is halal": "تحقق مما إذا كان السهم حلالاً",
        "What regular investing could do": "ما قد يحققه الاستثمار المنتظم",
        "Added every month": "يضاف كل شهر",
        "Years": "السنوات",
        "Growth per year": "النمو السنوي",
        "You put in": "ما تدفعه",
        "Could become": "قد يصبح",
        "An example that starts from your accounts. Real returns go up and down, and you could get back less than you put in.": "مثال يبدأ من حساباتك. العوائد الحقيقية ترتفع وتنخفض، وقد تسترد أقل مما دفعت.",
        "Zakat estimate": "تقدير الزكاة",
        "Cash on debit cards": "النقد في بطاقات الخصم",
        "Other zakatable money": "أموال زكوية أخرى",
        "Debts due now": "ديون مستحقة الآن",
        "Nisab (85 g of gold)": "النصاب (85 غراماً من الذهب)",
        "Zakat (2.5%)": "الزكاة (2.5%)",
        "Below nisab, so nothing is due": "أقل من النصاب، فلا شيء مستحق",
        "Enter today's gold price above to work out nisab.": "أدخل سعر الذهب اليوم أعلاه لحساب النصاب.",
        "Zakat is due once you've held at least nisab for a lunar year. Scholars differ on retirement accounts, jewellery and silver nisab.": "تجب الزكاة بعد ملك النصاب سنة قمرية. يختلف العلماء في حسابات التقاعد والحلي ونصاب الفضة.",
        "Purify dividends": "تطهير الأرباح",
        "Dividends you received": "الأرباح التي استلمتها",
        "Non-halal share (%)": "النسبة غير الحلال (%)",
        "Give to charity": "أعطِ للخير",
        "Halal funds publish their non-halal share. Give that part away without counting it as zakat.": "تنشر الصناديق الحلال نسبتها غير الحلال. تخلص من هذا الجزء دون احتسابه من الزكاة.",
        "Balance now": "الرصيد الآن",
        "Added this year": "المضاف هذا العام",
        "Your own limit (optional)": "حدك الخاص (اختياري)",
        "Delete account": "حذف الحساب",
        "Your room can differ because of unused room, income, age or work. Enter your own limit if you know it.": "قد تختلف مساحتك بسبب مساحة غير مستخدمة أو الدخل أو العمر أو العمل. أدخل حدك الخاص إن كنت تعرفه.",
        "Name, such as 10 g bar": "الاسم، مثل سبيكة 10 غرامات",
        "Weight": "الوزن",
        "Unit": "الوحدة",
        "Grams": "غرامات",
        "Troy ounces": "أونصات",
        "Purity": "العيار",
        "Count only gold you own outright. The value leaves out dealer fees.": "احسب فقط الذهب الذي تملكه بالكامل. القيمة لا تشمل رسوم البائع.",
        "Delete gold": "حذف الذهب",
        "Other investment account": "حساب استثمار آخر",
        "Traditional IRA": "IRA التقليدي",
        "Canada. Growth and withdrawals are tax-free. Unused room carries forward.": "كندا. النمو والسحب معفيان من الضريبة. تنتقل المساحة غير المستخدمة إلى السنوات التالية.",
        "Canada, for a first home. Contributions are deductible and a qualifying withdrawal is tax-free. $40,000 lifetime limit.": "كندا، للمنزل الأول. المساهمات قابلة للخصم والسحب المؤهل معفى من الضريبة. الحد مدى الحياة 40,000 دولار.",
        "Canada, for retirement. Your room is 18% of last year's earned income, up to the yearly limit.": "كندا، للتقاعد. مساحتك 18% من دخل العمل في العام الماضي، حتى الحد السنوي.",
        "Canada, for a child's education. $50,000 lifetime limit per child, plus government grants.": "كندا، لتعليم الطفل. الحد مدى الحياة 50,000 دولار لكل طفل، إضافة إلى المنح الحكومية.",
        "US, through work, before tax. Ask your plan for a halal fund, and check whether your employer adds money.": "أمريكا، عبر العمل، قبل الضريبة. اسأل عن صندوق حلال في خطتك، وتحقق مما إذا كان صاحب العمل يضيف مالاً.",
        "US, through work, after tax. Shares its limit with a traditional 401(k).": "أمريكا، عبر العمل، بعد الضريبة. يتشارك الحد مع 401(k) التقليدي.",
        "US. Contributions may be deductible. Shares its limit with a Roth IRA.": "أمريكا. قد تكون المساهمات قابلة للخصم. يتشارك الحد مع Roth IRA.",
        "US. Paid after tax, and qualified withdrawals are tax-free. High incomes can't contribute the full amount.": "أمريكا. يُدفع بعد الضريبة، والسحب المؤهل معفى منها. لا يستطيع أصحاب الدخل المرتفع المساهمة بالمبلغ الكامل.",
        "Any other account, such as a regular brokerage account.": "أي حساب آخر، مثل حساب وساطة عادي.",
        "Interest-free coach": "مدرب بلا فوائد",
        "days without a recorded interest charge": "يوماً بلا رسوم فائدة مسجلة",
        "Interest paid this year": "الفائدة المدفوعة هذا العام",
        "Possible interest a month": "الفائدة المحتملة شهرياً",
        "Your debit card cash covers your credit cards.": "النقد في بطاقات الخصم يغطي بطاقاتك الائتمانية.",
        "To clear your credit cards you need another": "لتسديد بطاقاتك الائتمانية تحتاج إلى",
        "Add your credit cards in Wallet, and loans or lines of credit in Plan, to see what to pay first.": "أضف بطاقاتك الائتمانية في المحفظة، والقروض أو خطوط الائتمان في الخطة، لترى ما تسدده أولاً.",
        "Credit cards": "البطاقات الائتمانية",
        "Paid off": "مسددة",
        "Due today": "مستحقة اليوم",
        "Days left": "الأيام المتبقية",
        "Pay in full by": "سدد بالكامل قبل",
        "Interest in 30 days if you don't": "الفائدة خلال 30 يوماً إن لم تسدد",
        "Remind me 3 days before each due date": "ذكرني قبل كل موعد استحقاق بثلاثة أيام",
        "Turn on notifications for BUDget in the Settings app first.": "فعّل إشعارات BUDget في تطبيق الإعدادات أولاً.",
        "Paying at least the statement balance by the due date usually means no interest on purchases. Paying the full balance shown here covers it.": "سداد رصيد كشف الحساب على الأقل قبل موعد الاستحقاق يعني عادةً عدم وجود فائدة على المشتريات. سداد الرصيد الكامل المعروض هنا يغطيه.",
        "Loans and lines of credit": "القروض وخطوط الائتمان",
        "Interest-free. Just keep your payments on time.": "بلا فوائد. فقط حافظ على السداد في موعده.",
        "Interest a month": "الفائدة شهرياً",
        "Put extra money here first. It has the highest rate.": "ضع المال الإضافي هنا أولاً. له أعلى نسبة.",
        "Your payment doesn't cover the interest, so this debt is growing.": "دفعتك لا تغطي الفائدة، لذلك يزداد هذا الدين.",
        "Loans and lines of credit usually charge interest every day, with no free period. Each early payment lowers the cost. Check for prepayment fees first.": "عادةً تُحتسب الفائدة على القروض وخطوط الائتمان يومياً دون فترة مجانية. كل دفعة مبكرة تخفض التكلفة. تحقق أولاً من رسوم السداد المبكر.",
        "Ways to avoid interest": "طرق لتجنب الفائدة",
        "Turn on automatic payment of the full statement balance, not the minimum.": "فعّل السداد التلقائي لرصيد كشف الحساب كاملاً، وليس الحد الأدنى.",
        "Treat your credit card like a debit card: only spend cash you already have.": "تعامل مع بطاقتك الائتمانية كبطاقة خصم: أنفق فقط المال الذي تملكه.",
        "Never take cash out on a credit card. Interest starts that day.": "لا تسحب نقداً ببطاقة ائتمان أبداً. تبدأ الفائدة في اليوم نفسه.",
        "Build a small emergency fund so a surprise bill doesn't go on credit.": "كوّن صندوق طوارئ صغيراً حتى لا تُدفع فاتورة مفاجئة بالائتمان.",
        "Can't pay in full? Pay as much as you can now, stop using the card, and ask your bank about a lower rate or hardship plan.": "لا تستطيع السداد كاملاً؟ ادفع أكثر ما يمكنك الآن، وتوقف عن استخدام البطاقة، واسأل البنك عن نسبة أقل أو خطة تعثر.",
        "Need to borrow? Ask about a qard hasan (interest-free loan) from family, a mosque or a community fund.": "تحتاج إلى الاقتراض؟ اسأل عن قرض حسن من العائلة أو المسجد أو صندوق مجتمعي.",
        "For a home or car, compare halal financing, such as murabaha or shared ownership, and have a scholar check the contract.": "لمنزل أو سيارة، قارن التمويل الحلال مثل المرابحة أو المشاركة، واطلب من عالم مراجعة العقد.",
        "Pay your card in full": "سدد بطاقتك بالكامل",
        "is due in about 3 days. Pay the full balance to avoid interest.": "تستحق خلال 3 أيام تقريباً. سدد الرصيد كاملاً لتجنب الفائدة.",
        "Halal income check": "فحص الدخل الحلال",
        "Interest you received this year": "الفائدة التي استلمتها هذا العام",
        "Still to give away": "المتبقي للتخلص منه",
        "I gave it to charity": "أعطيته للخير",
        "You've given away this year's interest.": "لقد تخلصت من فائدة هذا العام.",
        "No interest income found this year.": "لم يُعثر على دخل من الفائدة هذا العام.",
        "Looks for the word \"interest\" in your income. Many scholars advise giving interest away without counting it as charity or zakat.": "يبحث عن كلمة «فائدة» في دخلك. ينصح كثير من العلماء بالتخلص من الفائدة دون احتسابها صدقة أو زكاة.",
        "Keeping income and savings halal": "الحفاظ على دخل وادخار حلال",
        "Earn from honest work, trade, rent or profit sharing, and avoid interest, gambling and harmful products.": "اكسب من العمل الشريف أو التجارة أو الإيجار أو المشاركة في الربح، وتجنب الفائدة والقمار والمنتجات الضارة.",
        "Ask your bank for a no-interest account, or use a profit-sharing account checked by scholars.": "اطلب من بنكك حساباً بلا فائدة، أو استخدم حساب مشاركة في الربح راجعه علماء.",
        "Regular savings accounts, GICs, CDs and bonds pay interest. Sukuk and halal funds are common alternatives.": "حسابات الادخار العادية وشهادات GIC وCD والسندات تدفع فائدة. الصكوك والصناديق الحلال بدائل شائعة.",
        "Set money aside for saving and charity on payday, before you spend.": "خصص مالاً للادخار والصدقة يوم استلام الراتب، قبل أن تنفق.",
        "Emergency fund": "صندوق الطوارئ",
        "Hajj or Umrah": "الحج أو العمرة",
        "Home deposit": "دفعة المنزل",
        "Zakat and charity": "الزكاة والصدقة",
        "Buy gold": "شراء الذهب",
        "Enter a full email address, such as name@example.com.": "أدخل عنوان بريد إلكتروني كاملاً، مثل name@example.com.",

        "Signed in as": "تم تسجيل الدخول باسم",
        "Sign out of BUDget Cloud": "تسجيل الخروج من سحابة BUDget",
        "Only personal budgets can be uploaded. Family and business budgets stay on this device.": "يمكن رفع الميزانيات الشخصية فقط. تبقى ميزانيات العائلة والأعمال على هذا الجهاز.",
        "On this device only": "على هذا الجهاز فقط",
        "Family and business data": "بيانات العائلة والأعمال",
        "Bank connections": "الاتصالات البنكية",
        "Card and ID vault": "خزنة البطاقات والهويات",
        "Receipts and locations": "الإيصالات والمواقع",
        "Passwords and PINs": "كلمات المرور والرموز السرية",
        "See what will upload": "عرض ما سيتم رفعه",
        "Checking the cloud…": "جارٍ فحص السحابة…",
        "Uploading…": "جارٍ الرفع…",
        "Upload finished": "اكتمل الرفع",
        "Items added": "العناصر المضافة",
        "Check again": "إعادة الفحص",
        "Profile": "الملف الشخصي",
        "Already in the cloud": "موجود في السحابة",
        "Skipped or changed to fit": "تم تخطيه أو تعديله",
        "This cloud account uses a different currency, so this budget can't be added to it. Sign out and use another account.": "يستخدم هذا الحساب السحابي عملة مختلفة، لذا لا يمكن إضافة هذه الميزانية إليه. سجّل الخروج واستخدم حساباً آخر.",
        "Backup saved": "تم حفظ النسخة الاحتياطية",
        "Save a backup first": "احفظ نسخة احتياطية أولاً",
        "The backup wasn't saved. Try again.": "لم يتم حفظ النسخة الاحتياطية. حاول مرة أخرى.",
        "Items to add": "العناصر المراد إضافتها",
        "Not uploaded": "لم يتم رفعه",
        "Changed to fit": "تم تعديله",
        "The cloud didn't accept this. Check again to see what's there now.": "لم تقبل السحابة هذا. أعد الفحص لمعرفة الموجود الآن.",
        "Categories": "الفئات",
        "Transactions": "المعاملات",
        "Bills": "الفواتير",
        "Income sources": "مصادر الدخل",
        "Debts": "الديون",
        "Cards": "البطاقات",
        "Use the same account as the BUDget web app. It's separate from this profile's password.": "استخدم حساب تطبيق BUDget على الويب نفسه. وهو منفصل عن كلمة مرور هذا الملف.",
        "Email": "البريد الإلكتروني",
        "Password": "كلمة المرور",
        "Sign in": "تسجيل الدخول",
        "Create account": "إنشاء حساب",
        "I already have an account": "لدي حساب بالفعل",
        "Create a new account": "إنشاء حساب جديد",
        "Forgot password?": "نسيت كلمة المرور؟",
        "If that email has an account, a reset link is on its way.": "إذا كان لهذا البريد حساب، فسيصلك رابط لإعادة التعيين.",
        "That email or password isn't right.": "البريد أو كلمة المرور غير صحيحة.",
        "That email already has an account. Sign in instead.": "لهذا البريد حساب بالفعل. سجّل الدخول.",
        "Use at least 10 characters.": "استخدم 10 أحرف على الأقل.",
        "No connection. Check your internet and try again.": "لا يوجد اتصال. تحقق من الإنترنت وحاول مجدداً.",
        "Too many tries. Wait a few minutes.": "محاولات كثيرة. انتظر بضع دقائق.",
        "Something went wrong. Try again.": "حدث خطأ. حاول مجدداً."
    ]
}

extension String {
    var h2Localized: String {
        H2L10n.t(self)
    }
}
