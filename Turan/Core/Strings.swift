import Foundation

/// Языки игры; title — название языка на нём самом.
enum Lang: String, CaseIterable {
    case ru, uz, en
    var title: String { switch self { case .ru: return "Русский"; case .uz: return "O‘zbekcha"; case .en: return "English" } }
    /// Язык по умолчанию — по языку телефона, пока игрок не выбрал сам.
    static func forDevice(_ code: String) -> Lang {
        switch code { case "ru", "be", "kk", "ky", "tg": return .ru; case "uz": return .uz; default: return .en }
    }
}

private extension String { func `let`(_ f: (String) -> String) -> String { f(self) } }

/// Все строки в одном месте (перенесены из Strings.kt).
enum S {
    static var lang = Lang.en
    private static func t<T>(_ ru: T, _ uz: T, _ en: T) -> T { switch lang { case .ru: return ru; case .uz: return uz; case .en: return en } }

    static var TITLE: String { t("Сокровища Турана", "Turon xazinalari", "Treasures of Turan") }
    static var SUBTITLE: String { t(
            "Три в ряд на Шёлковом пути", "Ipak yo‘li bo‘ylab «uchtasi bir qatorda»", "A match-3 journey on the Silk Road"
        ) }
    private static let citiesRu = ["Термез", "Коканд", "Шахрисабз", "Хива", "Бухара", "Самарканд"]
    private static let citiesUz = ["Termiz", "Qo‘qon", "Shahrisabz", "Xiva", "Buxoro", "Samarqand"]
    private static let citiesEn = ["Termez", "Kokand", "Shahrisabz", "Khiva", "Bukhara", "Samarkand"]
    static var cities: [String] { t(citiesRu, citiesUz, citiesEn) }
    private static let artifactsRu = [
        "Золотой браслет с грифонами", "Риштанский ляган", "Сюзане",
        "Резная колонна", "Чеканный кумган", "Астролябия Улугбека"
    ]
    private static let artifactsUz = [
        "Grifonli oltin bilaguzuk", "Rishton lagani", "So‘zana",
        "O‘ymakor ustun", "Naqshinkor qumg‘on", "Ulug‘bek usturlobi"
    ]
    private static let artifactsEn = [
        "Golden griffin bracelet", "Rishtan lagan dish", "Suzani embroidery",
        "Carved column", "Chased copper ewer", "Ulugh Beg’s astrolabe"
    ]
    static var artifacts: [String] { t(artifactsRu, artifactsUz, artifactsEn) }
    private static let praiseRu = ["Отлично!", "Великолепно!", "Невероятно!"]
    private static let praiseUz = ["A’lo!", "Ajoyib!", "Ofarin!"]
    private static let praiseEn = ["Great!", "Superb!", "Incredible!"]
    static var praise: [String] { t(praiseRu, praiseUz, praiseEn) }
    static func tool(_ tool: Tool) -> String { switch tool {
        case .hammer: return t("Молоток", "Bolg‘a", "Hammer")
        case .ketmen: return t("Кетмень", "Ketmon", "Ketmen hoe")
        case .hourglass: return t("Часы", "Qum soat", "Hourglass")
        case .swap: return t("Обмен", "Almashtirish", "Swap")
        } }
    static func aim(_ tool: Tool) -> String { tool == .swap ? t("Обмен: выберите две фишки", "Almashtirish: ikkita donani tanlang", "Swap: pick two tiles") : t("Молоток: выберите фишку", "Bolg‘a: donani tanlang", "Hammer: pick a tile") }
    static func note(_ n: Note) -> String { switch n.kind {
        case .stuck: return t(
            "Замок и лёд не двигаются: соберите с этой фишкой тройку",
            "Qulf va muz siljimaydi: shu dona bilan uchlik yig‘ing",
            "Locks and ice don’t move: match three with this tile"
        )
        case .noMoves: return t("Ходов нет — перемешиваем", "Yurish qolmadi — donalar aralashtiriladi", "No moves left — shuffling")
        case .nothingBelow: return t("Под осколками нет фишек", "Bo‘laklar ostida dona yo‘q", "No tiles under the shards")
        case .notThis: return t(
            "Осколки и находки трогать нельзя", "Bo‘lak va topilmalarga tegib bo‘lmaydi", "Shards and finds can’t be touched"
        )
        case .sameTiles: return t("Эти фишки одинаковые", "Bu donalar bir xil", "These tiles are the same")
        case .shardIn: return t("Осколок на месте! +500", "Bo‘lak joyiga tushdi! +500", "Shard in place! +500")
        case .toolFound: return tool(n.tool!).let {
            t("Найден инструмент: \($0)", "Ish quroli topildi: \($0)", "Tool found: \($0)")
        }
        case .timeAdded: return t("+30 с", "+30 soniya", "+30 s")
        } }
    static var TIME_HINT: String { t("Таймер пойдёт с первого хода", "Vaqt birinchi yurishdan boshlanadi", "Timer starts with your first move") }
    static func score(_ n: Int) -> String { t("Очки: \(n)", "Ball: \(n)", "Score: \(n)") }
    static func level(_ city: Int, _ number: Int) -> String { "\(cities[city]) · \(number)" }
    static var PAUSE: String { t("Пауза", "Tanaffus", "Pause") }
    static var CONTINUE: String { t("Продолжить", "Davom etish", "Continue") }
    static var RESTART: String { t("Начать заново", "Qaytadan boshlash", "Restart") }
    static var TIME_UP: String { t("Время вышло", "Vaqt tugadi", "Time’s up") }
    static var TIME_UP_TEXT: String { t(
            "Можно один раз за уровень добавить 60 секунд.",
            "Har bir bosqichda bir marta 60 soniya qo‘shish mumkin.",
            "You can add 60 seconds once per level."
        ) }
    static var LOST: String { t("Уровень не пройден", "Bosqich o‘tilmadi", "Level failed") }
    static var RETRY: String { t("Ещё раз", "Yana bir bor", "Try again") }
    static var WON: String { t("Уровень пройден!", "Bosqich o‘tildi!", "Level complete!") }
    static func cityDone(_ city: Int) -> String { cities[city].let {
        t("\($0): артефакт собран!", "\($0): artefakt yig‘ildi!", "\($0): artifact restored!")
    } }
    static func wonText(_ points: Int, _ bonus: Int, _ total: Int) -> String { t(
        "За уровень: \(points)\nв том числе за остаток времени: \(bonus)\nВсего очков: \(total)",
        "Bosqich uchun: \(points)\nshundan qolgan vaqt uchun: \(bonus)\nJami ball: \(total)",
        "This level: \(points)\nincluding time bonus: \(bonus)\nTotal score: \(total)"
    ) }
    // ---------- сюжет (RU — из html/js/strings.js), по порядку глав ----------
    private static let infoRu = [
        "Термез стоит на Амударье, а его история насчитывает около 2500 лет. В кушанскую эпоху, в первые века нашей эры, здесь процветали буддийские монастыри Каратепа и Фаязтепа. Город охранял переправу через реку на торговых путях.",
        "В XVIII–XIX веках Коканд был столицей Кокандского ханства. Около 1870 года здесь построили дворец Худояр-хана, где было семь дворов и более сотни комнат. Над его отделкой работали мастера из Риштана — старинного центра керамики.",
        "Шахрисабзу, древнему Кешу, больше двух тысяч лет. В 1336 году в селении Ходжа-Ильгар близ Кеша родился Амир Темур. С 1380 года по его приказу в городе строили дворец Ак-Сарай — до наших дней дошли остатки огромного входного портала. Исторический центр города внесён в список Всемирного наследия ЮНЕСКО в 2000 году.",
        "Внутренний город Хивы, Ичан-Кала, окружён кирпичными стенами высотой около 10 метров. Здесь караваны отдыхали в последний раз перед переходом через пустыню в Иран. В 1990 году Ичан-Кала вошла в список Всемирного наследия ЮНЕСКО.",
        "Бухаре, стоящей на Шёлковом пути, больше двух тысяч лет. Мавзолей Исмаила Самани — шедевр архитектуры X века. Минарет Калян высотой около 46 метров построен в 1127 году. Исторический центр города входит в список Всемирного наследия ЮНЕСКО.",
        "Самарканду больше двух с половиной тысяч лет; он стоит в долине Зарафшана на перекрёстке торговых путей. Расцвет города пришёлся на эпоху Тимуридов, XIV–XV века. В 1420-х годах Улугбек построил здесь обсерваторию, остатки которой сохранились. Площадь Регистан с тремя медресе — главный символ города."
    ]
    private static let infoUz = [
        "Termiz Amudaryo bo‘yida joylashgan, uning tarixi taxminan 2500 yilga borib taqaladi. Kushonlar davrida, milodning dastlabki asrlarida bu yerda Qoratepa va Fayoztepa budda ibodatxonalari gullab-yashnagan. Shahar savdo yo‘llaridagi daryo kechuvini qo‘riqlagan.",
        "XVIII–XIX asrlarda Qo‘qon shahri Qo‘qon xonligining poytaxti bo‘lgan. Taxminan 1870-yilda bu yerda yettita hovli va yuzdan ortiq xonasi bor Xudoyorxon o‘rdasi qurilgan. Uni bezashda qadimiy kulolchilik markazi — Rishton ustalari ishlagan.",
        "Qadimgi Kesh — Shahrisabz ikki ming yildan ortiq tarixga ega. 1336-yilda Kesh yaqinidagi Xo‘ja Ilg‘or qishlog‘ida Amir Temur tug‘ilgan. 1380-yildan boshlab uning buyrug‘i bilan shaharda Oqsaroy qurilgan — ulkan peshtoqining qoldiqlari bizgacha yetib kelgan. Shaharning tarixiy markazi 2000-yilda YUNESKO Butunjahon merosi ro‘yxatiga kiritilgan.",
        "Xivaning ichki shahri — Ichan qal’a balandligi taxminan 10 metr bo‘lgan g‘isht devorlar bilan o‘ralgan. Karvonlar sahro orqali Eronga yo‘l olishdan oldin so‘nggi marta shu yerda dam olgan. 1990-yilda Ichan qal’a YUNESKO Butunjahon merosi ro‘yxatiga kiritilgan.",
        "Ipak yo‘lidagi Buxoro ikki ming yildan ortiq tarixga ega. Ismoil Somoniy maqbarasi — X asr me’morchiligining durdonasi. Balandligi taxminan 46 metr bo‘lgan Minorai Kalon 1127-yilda qurilgan. Shaharning tarixiy markazi YUNESKO Butunjahon merosi ro‘yxatida.",
        "Samarqand ikki yarim ming yildan ortiq tarixga ega; u Zarafshon vodiysida, savdo yo‘llari chorrahasida joylashgan. Shahar Temuriylar davrida, XIV–XV asrlarda gullab-yashnagan. 1420-yillarda Ulug‘bek bu yerda rasadxona qurgan, uning qoldiqlari saqlanib qolgan. Uch madrasali Registon maydoni — shaharning bosh ramzi."
    ]
    private static let infoEn = [
        "Termez stands on the Amu Darya, and its history goes back about 2,500 years. In the Kushan era, in the first centuries AD, the Buddhist monasteries of Kara Tepe and Fayaz Tepe flourished here. The city guarded a river crossing on the trade routes.",
        "In the 18th and 19th centuries Kokand was the capital of the Kokand Khanate. Around 1870 the palace of Khudayar Khan was built here, with seven courtyards and more than a hundred rooms. It was decorated by craftsmen from Rishtan, an old centre of ceramics.",
        "Shahrisabz, ancient Kesh, is more than two thousand years old. In 1336 Amir Temur was born in the village of Khoja Ilgar near Kesh. From 1380 the Ak-Saray palace was built in the city on his orders; the remains of its huge entrance portal survive today. The historic centre was added to the UNESCO World Heritage List in 2000.",
        "Itchan Kala, the inner town of Khiva, is surrounded by brick walls about 10 metres high. Caravans took their last rest here before crossing the desert to Iran. Itchan Kala joined the UNESCO World Heritage List in 1990.",
        "Bukhara, a city on the Silk Road, is more than two thousand years old. The mausoleum of Ismail Samani is a masterpiece of 10th-century architecture. The Kalyan Minaret, about 46 metres high, was built in 1127. The historic centre is on the UNESCO World Heritage List.",
        "Samarkand is more than two and a half thousand years old; it stands in the Zarafshan valley at a crossroads of trade routes. The city flourished under the Timurids in the 14th and 15th centuries. In the 1420s Ulugh Beg built an observatory here, and its remains survive. Registan Square with its three madrasas is the city’s main symbol."
    ]
    static var info: [String] { t(infoRu, infoUz, infoEn) }
    private static let storyRu = [
        "Старый лодочник у переправы рассказывает о золотом браслете с двумя грифонами. Его части разбросаны по всему городу — с них и начинается путь каравана.",
        "Гончар из Риштана хранит секрет бирюзовой глазури. Принесите ему все черепки лягана: часть из них торговцы заперли под замками.",
        "Вышивальщицы берегли узор великого сюзане. Соберите его лоскутки, но берегитесь: с гор спустился холод, и часть сокровищ скована льдом.",
        "Резчик по дереву ждал караван всю зиму. Ночи в пустыне холодные: лёд и замки берегут части резной колонны.",
        "Мастер-чеканщик узнал работу своих предков. Он поможет восстановить кумган, если вы соберёте все его части.",
        "Старый звездочёт ждёт караван у Регистана. Астролябия — последняя драгоценность сокровищницы, а её части спрятаны по всему городу."
    ]
    private static let storyUz = [
        "Kechuvdagi keksa qayiqchi ikki grifonli oltin bilaguzuk haqida hikoya qiladi. Uning bo‘laklari butun shahar bo‘ylab sochilgan — karvon yo‘li shulardan boshlanadi.",
        "Rishtonlik kulol feruza rangli sirlash sirini saqlaydi. Unga laganning barcha siniqlarini olib boring: ularning bir qismini savdogarlar qulflab qo‘ygan.",
        "Kashtachilar buyuk so‘zana naqshini asrab kelishgan. Uning parchalarini yig‘ing, ammo ehtiyot bo‘ling: tog‘dan sovuq tushdi va xazinaning bir qismi muz ostida qoldi.",
        "Yog‘och o‘ymakori karvonni qish bo‘yi kutdi. Sahroda tunlar sovuq: muz va qulflar o‘ymakor ustun bo‘laklarini qo‘riqlaydi.",
        "Usta misgar ajdodlari ishini tanib qoldi. Barcha bo‘laklarni yig‘sangiz, u qumg‘onni tiklashga yordam beradi.",
        "Keksa munajjim karvonni Registonda kutmoqda. Usturlob — xazinaning so‘nggi boyligi, uning bo‘laklari butun shaharga yashirilgan."
    ]
    private static let storyEn = [
        "An old boatman at the crossing tells of a golden bracelet with two griffins. Its pieces are scattered all over the city, and the caravan’s journey begins with them.",
        "A potter from Rishtan keeps the secret of the turquoise glaze. Bring him every shard of the lagan dish: merchants have locked some of them away.",
        "Embroiderers guarded the pattern of the great suzani. Gather its pieces, but beware: the cold has come down from the mountains and some treasures are frozen in ice.",
        "The woodcarver has waited for the caravan all winter. Desert nights are cold: ice and locks guard the pieces of the carved column.",
        "A master coppersmith recognises the work of his ancestors. He will help restore the ewer if you gather all its pieces.",
        "An old stargazer awaits the caravan at the Registan. The astrolabe is the last jewel of the treasury, and its pieces are hidden all over the city."
    ]
    static var story: [String] { t(storyRu, storyUz, storyEn) }
    private static let doneRu = [
        "Грифоны снова смотрят друг на друга. Караван идёт на северо-восток, в Коканд.",
        "Ляган сияет бирюзой. Теперь путь лежит через горы на юго-запад, в Шахрисабз.",
        "Последний стежок сделан. Караван держит путь на северо-запад, в Хиву.",
        "Колонна встала на своё каменное основание. Впереди дорога через пески на юго-восток, в Бухару.",
        "Кумган блестит как новый. Остался последний переход — вверх по Зарафшану, в Самарканд.",
        "Астролябия снова указывает путь по звёздам. Все шесть сокровищ собраны: сокровищница караванщика восстановлена!"
    ]
    private static let doneUz = [
        "Grifonlar yana bir-biriga boqib turibdi. Karvon shimoli-sharqqa, Qo‘qonga yo‘l oladi.",
        "Lagan feruza rangda tovlanmoqda. Endi yo‘l tog‘lar osha janubi-g‘arbga, Shahrisabzga.",
        "So‘nggi chok tikildi. Karvon shimoli-g‘arbga, Xivaga yo‘l oladi.",
        "Ustun o‘zining tosh poydevoriga o‘rnatildi. Oldinda qumlar orqali janubi-sharqqa, Buxoroga yo‘l.",
        "Qumg‘on yangidek yarqiramoqda. So‘nggi manzil qoldi — Zarafshon bo‘ylab yuqoriga, Samarqandga.",
        "Usturlob yana yulduzlar bo‘yicha yo‘l ko‘rsatmoqda. Olti xazinaning hammasi yig‘ildi: karvonboshi xazinasi tiklandi!"
    ]
    private static let doneEn = [
        "The griffins face each other once more. The caravan heads north-east to Kokand.",
        "The lagan shines turquoise. Now the road leads south-west across the mountains to Shahrisabz.",
        "The last stitch is made. The caravan sets out north-west to Khiva.",
        "The column stands on its stone base again. Ahead lies the road across the sands, south-east to Bukhara.",
        "The ewer gleams like new. One last stage remains: up the Zarafshan to Samarkand.",
        "The astrolabe shows the way by the stars again. All six treasures are gathered: the caravan master’s treasury is restored!"
    ]
    static var doneText: [String] { t(doneRu, doneUz, doneEn) }
    static var PROLOGUE: String { t(
            "Старая сокровищница опустела: шесть драгоценных вещей разбиты, а их части разошлись по городам Шёлкового пути. Молодой караванщик отправляется в дорогу, чтобы собрать их и вернуть домой.",
            "Qadimiy xazina bo‘shab qoldi: oltita qimmatbaho buyum parchalanib, bo‘laklari Ipak yo‘li shaharlariga tarqalib ketdi. Yosh karvonboshi ularni yig‘ib, uyga qaytarish uchun yo‘lga chiqadi.",
            "The old treasury stands empty: six precious things are broken, and their pieces have scattered across the cities of the Silk Road. A young caravan master sets out to gather them and bring them home."
        ) }
    static var REWARD_TITLE: String { t("Небесный конь", "Samoviy tulpor", "The Heavenly Horse") }
    static var REWARD_TEXT: String { t(
            "За восстановленную сокровищницу вам вручают золотого небесного коня из Ферганы.\nВ древнем Китае «небесными» называли ферганских скакунов: император У-ди так мечтал о них, что в конце II века до н. э. посылал за ними войска.",
            "Xazinani tiklaganingiz uchun sizga Farg‘onaning oltin samoviy tulpori topshiriladi.\nQadimgi Xitoyda Farg‘ona otlarini «samoviy» deb atashgan: imperator U-di ularni shu qadar orzu qilganki, miloddan avvalgi II asr oxirida ular uchun qo‘shin yuborgan.",
            "For restoring the treasury you receive the golden heavenly horse of Fergana.\nIn ancient China the horses of Fergana were called “heavenly”: Emperor Wu longed for them so much that in the late 2nd century BC he sent armies to get them."
        ) }
    // ---------- карты ----------
    static var MENU_TEXT: String { t(
            "Опусти осколки на дно поля и собери все сокровища.",
            "Bo‘laklarni maydon tubiga tushiring va barcha xazinalarni yig‘ing.",
            "Drop the shards to the bottom and gather all the treasures."
        ) }
    static var ROAD: String { t("В путь", "Yo‘lga", "Set out") }
    static func continueRoad(_ city: Int) -> String { cities[city].let { t("В путь: \($0)", "Yo‘lga: \($0)", "Set out: \($0)") } }
    static func roadTo(_ from: Int, _ to: Int) -> String { "\(cities[from]) → \(cities[to])".let { t("Дорога: \($0)", "Yo‘l: \($0)", "Road: \($0)") } }
    static func continueGame(_ city: Int) -> String { cities[city].let { t("К карте: \($0)", "Xaritaga: \($0)", "To the map: \($0)") } }
    static var ALL_CHAPTERS: String { t("Все главы", "Barcha boblar", "All chapters") }
    static func chapterTitle(_ city: Int) -> String { cities[city].let {
        t("\($0) · глава \(city + 1)", "\($0) · \(city + 1)-bob", "\($0) · chapter \(city + 1)")
    } }
    static func playLevel(_ number: Int) -> String { t("Играть · уровень \(number)", "O‘ynash · \(number)-bosqich", "Play · level \(number)") }
    static func chapterText(_ lives: Int, _ score: Int, _ city: Int, _ have: Int, _ total: Int, _ stars: Int) -> String { t(
        "♥ \(lives) из 3   ·   Всего очков: \(score)   ·   ★ \(stars) из 30\n\(artifacts[city]): собрано \(have) из \(total)",
        "♥ \(lives) / 3   ·   Jami ball: \(score)   ·   ★ \(stars) / 30\n\(artifacts[city]): \(have) / \(total) yig‘ildi",
        "♥ \(lives) of 3   ·   Total score: \(score)   ·   ★ \(stars) of 30\n\(artifacts[city]): \(have) of \(total) collected"
    ) }
    static var ABOUT: String { t("О городе", "Shahar haqida", "About the city") }
    static var ENTER_CITY: String { t("К карте главы", "Bob xaritasiga", "To the chapter map") }
    static var REWARD: String { t("Награда", "Mukofot", "Reward") }
    static var TO_MAP: String { t("На карту", "Xaritaga", "To the map") }
    static func minusLife(_ text: String) -> String { t("\(text) (−1 жизнь)", "\(text) (−1 jon)", "\(text) (−1 life)") }
    // ---------- звёзды и подсказки ----------
    static var STARS_HINT: String { t(
            "Три звезды — если осталась половина времени и больше.",
            "Uch yulduz — vaqtning kamida yarmi qolsa.",
            "Finish with half the time left to earn three stars."
        ) }
    static var GOT_IT: String { t("Понятно", "Tushunarli", "Got it") }
    static func tipTitle(_ tip: Tip) -> String { switch tip {
        case .start: return t("Как играть", "Qanday o‘ynaladi", "How to play")
        case .tools: return t("Инструменты", "Ish qurollari", "Tools")
        case .special: return t("Особая фишка!", "Maxsus dona!", "Special tile!")
        case .sun: return t("Солнце заряжено!", "Quyosh quvvatga to‘ldi!", "The sun is charged!")
        case .lock: return t("Замки", "Qulflar", "Locks")
        case .ice: return t("Лёд", "Muz", "Ice")
        } }
    static func tipText(_ tip: Tip) -> String { switch tip {
        case .start: return t(
            "Меняйте соседние фишки местами и собирайте три одинаковые в ряд.\n\nГлавная цель — такие осколки: убирайте фишки под ними, чтобы осколки опустились на самое дно поля.",
            "Yonma-yon donalarning o‘rnini almashtirib, uchta bir xilini qatorga tering.\n\nAsosiy maqsad — mana shunday bo‘laklar: ular maydon tubiga tushishi uchun ostidagi donalarni yo‘qoting.",
            "Swap neighbouring tiles to line up three of a kind.\n\nYour goal is shards like this one: clear the tiles beneath them until they reach the very bottom of the board."
        )
        case .tools: return t(
            "Кнопки внизу помогут в трудный момент:\n• молоток бьёт по одной фишке\n• кетмень — по фишке под каждым осколком\n• часы добавляют 30 секунд\n• обмен меняет местами любые две фишки\n\nЗапас небольшой. Новые инструменты лежат на поле: опускайте их на дно, как осколки.",
            "Pastdagi tugmalar qiyin paytda yordam beradi:\n• bolg‘a bitta donani uradi\n• ketmon har bir bo‘lak ostidagi donani uradi\n• qum soat 30 soniya qo‘shadi\n• almashtirish istalgan ikki donaning o‘rnini almashtiradi\n\nZaxira oz. Yangi qurollar maydonda yotadi: ularni ham bo‘laklar kabi tubiga tushiring.",
            "The buttons below help in a tight spot:\n• the hammer hits one tile\n• the ketmen hoe hits the tile under each shard\n• the hourglass adds 30 seconds\n• swap exchanges any two tiles\n\nSupplies are limited. New tools lie on the board: drop them to the bottom, just like shards."
        )
        case .special: return t(
            "Она появляется, если собрать больше трёх:\n• 4 в ряд — стрелки, убирают ряд или колонку\n• уголок или крест — звезда, взрывает всё вокруг\n• 5 в ряд — пиала, убирает все фишки одного вида\n\nСдвиньте её на соседнюю клетку — и она сработает.",
            "U uchtadan ko‘p dona yig‘ilganda paydo bo‘ladi:\n• qatorda 4 ta — strelkalar, qator yoki ustunni tozalaydi\n• burchak yoki xoch — yulduz, atrofini portlatadi\n• qatorda 5 ta — piyola, bir turdagi barcha donalarni yo‘qotadi\n\nUni qo‘shni katakka suring — shunda u ishga tushadi.",
            "You get one by matching more than three:\n• 4 in a row: arrows that clear a row or column\n• an L, T or cross: a star that blasts everything around it\n• 5 in a row: a bowl that clears every tile of one kind\n\nMove it to a neighbouring cell to set it off."
        )
        case .sun: return t(
            "Его заряжают особые фишки. Нажмите на солнце внизу слева — оно ударит сразу по 8 фишкам.",
            "Uni maxsus donalar quvvatlaydi. Pastda chapdagi quyoshni bosing — u birdaniga 8 ta donani uradi.",
            "Special tiles charge it. Tap the sun at the bottom left and it will strike 8 tiles at once."
        )
        case .lock: return t(
            "Фишку под замком нельзя сдвинуть. Соберите с ней тройку — замок откроется, а следующая тройка уберёт фишку.",
            "Qulflangan donani surib bo‘lmaydi. U bilan uchlik yig‘ing — qulf ochiladi, keyingi uchlik esa donani yo‘qotadi.",
            "A locked tile can’t be moved. Match three with it to open the lock; the next match clears the tile."
        )
        case .ice: return t(
            "Фишку во льду нельзя сдвинуть. Две тройки с ней разобьют лёд, третья уберёт фишку.",
            "Muzdagi donani surib bo‘lmaydi. U bilan yig‘ilgan ikkita uchlik muzni sindiradi, uchinchisi donani yo‘qotadi.",
            "A frozen tile can’t be moved. Two matches with it break the ice, and a third clears the tile."
        )
        } }
    // ---------- жизни ----------
    static func livesTitle(_ n: Int) -> String { t("Жизни: \(n) из 3", "Jonlar: \(n) / 3", "Lives: \(n) of 3") }
    static func nextLife(_ time: String) -> String { t("Следующая жизнь через \(time)", "Keyingi jon \(time) dan so‘ng", "Next life in \(time)") }
    static var LIVES_FULL: String { t("Все жизни на месте.", "Barcha jonlar joyida.", "All lives are full.") }
    static var AD_LIFE: String { t("Жизнь за просмотр рекламы", "Reklama ko‘rib jon olish", "Watch an ad for a life") }
    static var FREE_LIFE: String { t("Получить жизнь", "Jon olish", "Get a life") }
    static var AD_LOADING: String { t("Реклама загружается…", "Reklama yuklanmoqda…", "Loading the ad…") }
    static var BUY_LIFE: String { t("Купить жизнь за 5000 очков", "5000 ballga jon sotib olish", "Buy a life for 5000 points") }
    static var NO_NET: String { t("Нет интернета: реклама недоступна.", "Internet yo‘q: reklama ishlamaydi.", "No internet: ads unavailable.") }
    static var NOT_ENOUGH: String { t(
            "Очков не хватает — дождитесь восстановления.",
            "Ball yetarli emas — jon tiklanishini kuting.",
            "Not enough points — wait for a life to return."
        ) }
    static var PLAY: String { t("Играть", "O‘ynash", "Play") }
    static var CLOSE: String { t("Закрыть", "Yopish", "Close") }
    static var ADD_TIME: String { t("+60 с", "+60 soniya", "+60 s") }
    static var ADD_TIME_AD: String { t("+60 с за просмотр рекламы", "Reklama ko‘rib +60 soniya", "Watch an ad for +60 s") }
    static var GIVE_UP: String { t("Сдаться (−1 жизнь)", "Taslim bo‘lish (−1 jon)", "Give up (−1 life)") }
    static var LOST_TEXT: String { t(
            "Время вышло. Минус одна жизнь.\nОчки и находки этого уровня не засчитаны.",
            "Vaqt tugadi. Bitta jon kamaydi.\nBu bosqichdagi ball va topilmalar hisobga olinmadi.",
            "Time’s up. You lose one life.\nPoints and finds from this level don’t count."
        ) }
    static func collected(_ have: Int, _ total: Int) -> String { t("\(have) из \(total)", "\(have) / \(total)", "\(have) of \(total)") }
    static func sound(_ on: Bool) -> String { on ? t("Звуки: вкл", "Tovush: yoqilgan", "Sound: on") : t("Звуки: выкл", "Tovush: o‘chirilgan", "Sound: off") }
    static func music(_ on: Bool) -> String { on ? t("Музыка: вкл", "Musiqa: yoqilgan", "Music: on") : t("Музыка: выкл", "Musiqa: o‘chirilgan", "Music: off") }
    // ---------- Premium ----------
    static var PREMIUM_TEXT: String { t(
            "Покупается один раз:\n• без баннера и рекламы между городами\n• +60 с и новая жизнь без просмотра рекламы\n+60 с — по-прежнему один раз за уровень.",
            "Bir marta sotib olinadi:\n• bannersiz va shaharlar orasida reklamasiz\n• +60 soniya va yangi jon — reklama ko‘rmasdan\n+60 soniya avvalgidek har bir bosqichda bir marta.",
            "A one-time purchase:\n• no banner and no ads between cities\n• +60 s and a new life without watching ads\n+60 s is still once per level."
        ) }
    static var PREMIUM_ACTIVE: String { t("Premium куплен. Спасибо!", "Premium sotib olingan. Rahmat!", "Premium is active. Thank you!") }
    static func buy(_ price: String) -> String { t("Купить — \(price)", "Sotib olish — \(price)", "Buy — \(price)") }
    static var STORE_WAIT: String { t("Нет связи с App Store", "App Store bilan aloqa yo‘q", "The App Store is unavailable") }
    static var RESTORE: String { t("Восстановить покупку", "Xaridni tiklash", "Restore purchase") }
    // ---------- поделиться ----------
    static var SHARE: String { t("Поделиться", "Ulashish", "Share") }
    static func shareLevel(_ city: Int, _ number: Int) -> String { cities[city].let {
        t("\($0), уровень \(number) пройден!", "\($0), \(number)-bosqich o‘tildi!", "\($0), level \(number) complete!")
    } }
    static func totalScore(_ total: Int) -> String { t("Всего очков: \(total)", "Jami ball: \(total)", "Total score: \(total)") }
    static var SHARE_ALL: String { t("Все шесть сокровищ собраны!", "Olti xazinaning hammasi yig‘ildi!", "All six treasures are gathered!") }
    // ---------- настройки ----------
    static var VOLUME: String { t("Громкость", "Ovoz balandligi", "Volume") }
    static func musicLevel(_ percent: Int) -> String { t("Музыка: \(percent)%", "Musiqa: \(percent)%", "Music: \(percent)%") }
    static func soundLevel(_ percent: Int) -> String { t("Звуки: \(percent)%", "Tovushlar: \(percent)%", "Sounds: \(percent)%") }
    static func vibration(_ on: Bool) -> String { on ? t("Вибрация: вкл", "Tebranish: yoqilgan", "Vibration: on") : t("Вибрация: выкл", "Tebranish: o‘chirilgan", "Vibration: off") }
    static var SETTINGS: String { t("Настройки", "Sozlamalar", "Settings") }
    static var PRIVACY_POLICY: String { t("Политика конфиденциальности", "Maxfiylik siyosati", "Privacy policy") }
    static var PRIVACY_OPTIONS: String { t("Настройки приватности", "Maxfiylik sozlamalari", "Privacy settings") }
    static var OUR_SITE: String { t("Другие наши игры", "Boshqa o‘yinlarimiz", "More of our games") }
    static var TERMS: String { t("Условия использования", "Foydalanish shartlari", "Terms of use") }
    static var PENDING: String { t("Покупка ждёт подтверждения.", "Xarid tasdiqlanishini kutmoqda.", "The purchase is waiting for approval.") }
    static var NOT_BOUGHT: String { t("Покупок не найдено.", "Xaridlar topilmadi.", "No purchases found.") }
}
