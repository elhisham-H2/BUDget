package ca.sheridancollege.budget.core

/** The same list as shared/themes.json. A test checks it. Change that file first. */
class Accent(val id: String, val name: String, val ar: String, val primary: String, val highlight: String, val deep: String, val only: String? = null)
class IconChoice(val id: String, val name: String, val ar: String, val group: String)

val ACCENTS = listOf(
    Accent("royalPurple", "Royal Purple", "بنفسجي ملكي", "7C3AED", "C084FC", "3B137D"),
    Accent("amethystNeon", "Amethyst Glow", "جمشت", "A855F7", "E879F9", "58198B"),
    Accent("midnightViolet", "Midnight Violet", "نيلي", "6366F1", "818CF8", "2B297A"),
    Accent("emeraldObsidian", "Obsidian Emerald", "زمردي", "0B8F66", "34D399", "064E3B"),
    Accent("teal", "Deep Teal", "فيروزي", "0F857B", "2DD4BF", "134E4A"),
    Accent("ocean", "Ocean Blue", "أزرق المحيط", "0B74C4", "38BDF8", "0C3F66"),
    Accent("rose", "Rose Pink", "وردي", "DB2777", "F472B6", "6F1239"),
    Accent("ruby", "Ruby Red", "ياقوتي", "D42B2B", "F87171", "6B1717"),
    Accent("sunset", "Sunset Orange", "برتقالي", "C2500C", "FB923C", "6B2A0B"),
    Accent("gold", "Gold", "ذهبي", "9A6B08", "FACC15", "543A06"),
    Accent("plainBlack", "Plain Black", "أسود سادة", "52525B", "E4E4E7", "27272A", "dark"),
    Accent("plainWhite", "Plain White", "أبيض سادة", "27272A", "D4D4D8", "18181B", "light"),
)
val ICON_CHOICES = listOf(
    IconChoice("classic", "Royal Purple", "بنفسجي ملكي", "colour"),
    IconChoice("amethyst", "Amethyst Glow", "جمشت", "colour"),
    IconChoice("midnight", "Midnight Violet", "نيلي", "colour"),
    IconChoice("emerald", "Obsidian Emerald", "زمردي", "colour"),
    IconChoice("teal", "Deep Teal", "فيروزي", "colour"),
    IconChoice("ocean", "Ocean Blue", "أزرق المحيط", "colour"),
    IconChoice("rose", "Rose Pink", "وردي", "colour"),
    IconChoice("ruby", "Ruby Red", "ياقوتي", "colour"),
    IconChoice("sunset", "Sunset Orange", "برتقالي", "colour"),
    IconChoice("gold", "Gold", "ذهبي", "colour"),
    IconChoice("black", "Plain Black", "أسود سادة", "colour"),
    IconChoice("white", "Plain White", "أبيض سادة", "colour"),
    IconChoice("ramadan", "Ramadan", "رمضان", "holiday"),
    IconChoice("eid", "Eid", "العيد", "holiday"),
    IconChoice("christmas", "Christmas", "الكريسماس", "holiday"),
    IconChoice("easter", "Easter", "عيد الفصح", "holiday"),
    IconChoice("hanukkah", "Hanukkah", "حانوكا", "holiday"),
    IconChoice("roshhashanah", "Rosh Hashanah", "رأس السنة العبرية", "holiday"),
    IconChoice("diwali", "Diwali", "ديوالي", "holiday"),
    IconChoice("holi", "Holi", "هولي", "holiday"),
    IconChoice("vaisakhi", "Vaisakhi", "فايساخي", "holiday"),
    IconChoice("vesak", "Vesak", "فيساك", "holiday"),
    IconChoice("mahavir", "Mahavir Jayanti", "ماهافير جايانتي", "holiday"),
    IconChoice("nowruz", "Nowruz", "نوروز", "holiday"),
    IconChoice("lunarnewyear", "Lunar New Year", "رأس السنة القمرية", "holiday"),
    IconChoice("solstice", "Winter Solstice", "الانقلاب الشتوي", "holiday"),
    IconChoice("kwanzaa", "Kwanzaa", "كوانزا", "holiday"),
    IconChoice("newyear", "New Year", "رأس السنة", "holiday"),
)
