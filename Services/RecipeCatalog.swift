import Foundation

/// Рецепт из встроенного каталога. КБЖУ — на одну порцию, приблизительно.
struct Recipe: Identifiable, Hashable {
    let id: String
    let title: String
    let emoji: String
    let mealTypes: [MealType]
    let minutes: Int
    /// Вес одной порции, г.
    let servingGrams: Double
    let kcal: Double
    let protein: Double
    let fat: Double
    let carbs: Double
    let ingredients: [String]
    let steps: [String]

    var nutrition: NutritionValues {
        NutritionValues(kcal: kcal, protein: protein, fat: fat, carbs: carbs)
    }

    /// КБЖУ на несколько порций (0,5; 1; 1,5…).
    func nutrition(servings: Double) -> NutritionValues {
        NutritionValues(kcal: kcal * servings, protein: protein * servings, fat: fat * servings, carbs: carbs * servings)
    }
}

/// Диапазон калорий для фильтра.
enum RecipeCalorieRange: String, CaseIterable, Identifiable {
    case upTo300, from300to500, from500to700, over700

    var id: String { rawValue }

    var title: String {
        switch self {
        case .upTo300: return "до 300"
        case .from300to500: return "300–500"
        case .from500to700: return "500–700"
        case .over700: return "700+"
        }
    }

    func contains(_ kcal: Double) -> Bool {
        switch self {
        case .upTo300: return kcal < 300
        case .from300to500: return kcal >= 300 && kcal < 500
        case .from500to700: return kcal >= 500 && kcal < 700
        case .over700: return kcal >= 700
        }
    }
}

/// Встроенные рецепты: простые, из обычных продуктов, с упором на белок.
/// Описаны в коде, база данных не меняется. Значения приблизительные.
enum RecipeCatalog {
    static func filtered(_ recipes: [Recipe] = all, mealType: MealType?, range: RecipeCalorieRange?, query: String) -> [Recipe] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return recipes.filter { recipe in
            (mealType.map { recipe.mealTypes.contains($0) } ?? true)
                && (range.map { $0.contains(recipe.kcal) } ?? true)
                && (text.isEmpty || recipe.title.localizedCaseInsensitiveContains(text)
                    || recipe.ingredients.contains { $0.localizedCaseInsensitiveContains(text) })
        }
    }

    static let all: [Recipe] = breakfasts + mains + soups + snacks

    private static let breakfasts: [Recipe] = [
        Recipe(id: "omelet-veg", title: "Омлет с овощами", emoji: "🍳", mealTypes: [.breakfast], minutes: 10, servingGrams: 250,
               kcal: 290, protein: 21, fat: 20, carbs: 7,
               ingredients: ["Яйца — 3 шт", "Молоко — 50 мл", "Помидор — 1 шт", "Перец болгарский — ½ шт", "Зелень, соль"],
               steps: ["Взбей яйца с молоком и солью.", "Обжарь нарезанные овощи 2–3 минуты.", "Залей яйцами, накрой крышкой и готовь 5 минут на слабом огне."]),
        Recipe(id: "oat-banana", title: "Овсянка с бананом и орехами", emoji: "🥣", mealTypes: [.breakfast], minutes: 10, servingGrams: 300,
               kcal: 420, protein: 13, fat: 13, carbs: 63,
               ingredients: ["Овсяные хлопья — 60 г", "Молоко 2,5% — 200 мл", "Банан — ½ шт", "Грецкие орехи — 10 г"],
               steps: ["Свари хлопья на молоке 5–7 минут.", "Добавь нарезанный банан и орехи."]),
        Recipe(id: "cottage-berries", title: "Творог с ягодами и мёдом", emoji: "🫐", mealTypes: [.breakfast, .snack], minutes: 3, servingGrams: 230,
               kcal: 260, protein: 34, fat: 10, carbs: 14,
               ingredients: ["Творог 5% — 200 г", "Ягоды — 50 г", "Мёд — 1 ч. л."],
               steps: ["Смешай творог с ягодами, полей мёдом."]),
        Recipe(id: "syrniki-oven", title: "Сырники в духовке", emoji: "🥞", mealTypes: [.breakfast], minutes: 30, servingGrams: 200,
               kcal: 330, protein: 30, fat: 9, carbs: 31,
               ingredients: ["Творог 5% — 400 г", "Яйцо — 1 шт", "Овсяная мука — 40 г", "Сахар или подсластитель по вкусу"],
               steps: ["Смешай творог, яйцо и муку.", "Сформируй сырники, выложи на пергамент.", "Запекай 20 минут при 180 °C. Это 2 порции."]),
        Recipe(id: "egg-toast", title: "Тост с яйцом и авокадо", emoji: "🥑", mealTypes: [.breakfast], minutes: 10, servingGrams: 180,
               kcal: 360, protein: 15, fat: 21, carbs: 28,
               ingredients: ["Хлеб цельнозерновой — 2 ломтика", "Авокадо — ½ шт", "Яйцо — 1 шт", "Соль, перец"],
               steps: ["Подсуши хлеб.", "Разомни авокадо с солью и намажь.", "Сверху — яйцо пашот или глазунья."]),
        Recipe(id: "greek-yogurt-bowl", title: "Греческий йогурт с гранолой", emoji: "🍓", mealTypes: [.breakfast, .snack], minutes: 3, servingGrams: 220,
               kcal: 300, protein: 21, fat: 9, carbs: 34,
               ingredients: ["Греческий йогурт 2% — 170 г", "Гранола — 30 г", "Клубника — 50 г"],
               steps: ["Выложи йогурт, сверху гранолу и ягоды."]),
        Recipe(id: "buckwheat-milk", title: "Гречка с молоком", emoji: "🥛", mealTypes: [.breakfast], minutes: 20, servingGrams: 300,
               kcal: 330, protein: 13, fat: 7, carbs: 53,
               ingredients: ["Гречка — 60 г", "Молоко 2,5% — 200 мл"],
               steps: ["Отвари гречку.", "Залей тёплым молоком."]),
        Recipe(id: "shakshuka", title: "Шакшука", emoji: "🍅", mealTypes: [.breakfast, .dinner], minutes: 20, servingGrams: 320,
               kcal: 310, protein: 18, fat: 20, carbs: 14,
               ingredients: ["Яйца — 3 шт", "Помидоры — 3 шт", "Лук — ½ шт", "Перец болгарский — 1 шт", "Масло — 1 ч. л.", "Специи"],
               steps: ["Обжарь лук и перец.", "Добавь нарезанные помидоры, туши 10 минут.", "Сделай углубления, вбей яйца, готовь под крышкой 5 минут."])
    ]

    private static let mains: [Recipe] = [
        Recipe(id: "chicken-rice", title: "Куриная грудка с рисом и овощами", emoji: "🍗", mealTypes: [.lunch, .dinner], minutes: 30, servingGrams: 400,
               kcal: 520, protein: 45, fat: 9, carbs: 62,
               ingredients: ["Куриная грудка — 180 г", "Рис — 70 г (сухой)", "Овощи — 150 г", "Масло — 1 ч. л.", "Специи"],
               steps: ["Отвари рис.", "Обжарь грудку со специями по 5–6 минут с каждой стороны.", "Овощи потуши или запеки."]),
        Recipe(id: "plov-light", title: "Плов облегчённый с курицей", emoji: "🍚", mealTypes: [.lunch, .dinner], minutes: 60, servingGrams: 350,
               kcal: 540, protein: 33, fat: 15, carbs: 66,
               ingredients: ["Куриное филе бедра — 500 г", "Рис девзира — 400 г", "Морковь — 400 г", "Лук — 1 шт", "Масло — 40 мл", "Зира, чеснок"],
               steps: ["Обжарь лук и курицу.", "Добавь морковь соломкой, затем воду и зиру — зирвак 15 минут.", "Выложи промытый рис, залей водой на 1,5 см, готовь до впитывания.", "Воткни чеснок, накрой и томи 20 минут. Это 4 порции."]),
        Recipe(id: "lagman-home", title: "Лагман домашний", emoji: "🍜", mealTypes: [.lunch], minutes: 50, servingGrams: 450,
               kcal: 560, protein: 32, fat: 18, carbs: 66,
               ingredients: ["Говядина — 400 г", "Лапша — 300 г", "Перец, помидоры, лук, редька — по 1 шт", "Чеснок, специи", "Масло — 2 ст. л."],
               steps: ["Обжарь мясо, затем овощи.", "Добавь томат, специи и воду, туши 25 минут.", "Отвари лапшу, залей соусом. Это 4 порции."]),
        Recipe(id: "turkey-bulgur", title: "Индейка с булгуром", emoji: "🦃", mealTypes: [.lunch, .dinner], minutes: 25, servingGrams: 380,
               kcal: 480, protein: 42, fat: 10, carbs: 52,
               ingredients: ["Филе индейки — 170 г", "Булгур — 70 г", "Огурец и помидор", "Лимонный сок, зелень"],
               steps: ["Отвари булгур.", "Обжарь индейку кусочками.", "Подавай с салатом из огурца и помидора."]),
        Recipe(id: "salmon-potato", title: "Лосось с картофелем", emoji: "🐟", mealTypes: [.dinner], minutes: 30, servingGrams: 350,
               kcal: 560, protein: 36, fat: 26, carbs: 42,
               ingredients: ["Лосось — 150 г", "Картофель — 250 г", "Лимон, укроп", "Масло — 1 ч. л."],
               steps: ["Запеки картофель дольками 25 минут при 200 °C.", "Последние 12 минут запекай рядом лосось с лимоном."]),
        Recipe(id: "beef-buckwheat", title: "Гречка с говядиной", emoji: "🥩", mealTypes: [.lunch, .dinner], minutes: 40, servingGrams: 380,
               kcal: 540, protein: 38, fat: 18, carbs: 54,
               ingredients: ["Говядина постная — 150 г", "Гречка — 70 г", "Лук, морковь", "Масло — 1 ч. л."],
               steps: ["Обжарь говядину с луком и морковью, потуши 20 минут.", "Смешай с отварной гречкой."]),
        Recipe(id: "chicken-pasta", title: "Паста с курицей и брокколи", emoji: "🍝", mealTypes: [.lunch, .dinner], minutes: 25, servingGrams: 380,
               kcal: 590, protein: 44, fat: 14, carbs: 70,
               ingredients: ["Макароны — 80 г (сухие)", "Куриная грудка — 150 г", "Брокколи — 120 г", "Сыр твёрдый — 15 г", "Чеснок"],
               steps: ["Отвари макароны и брокколи.", "Обжарь курицу с чесноком.", "Смешай, посыпь сыром."]),
        Recipe(id: "dimlama-light", title: "Димлама с говядиной", emoji: "🥘", mealTypes: [.lunch, .dinner], minutes: 90, servingGrams: 450,
               kcal: 430, protein: 30, fat: 17, carbs: 38,
               ingredients: ["Говядина — 500 г", "Картофель — 4 шт", "Капуста — ¼ кочана", "Морковь, лук, перец, помидоры", "Зира, соль"],
               steps: ["Выложи слоями мясо, лук, морковь, картофель, перец, помидоры и капусту.", "Посоли, добавь зиру, накрой плотно.", "Томи на слабом огне 1–1,5 часа без воды. Это 4 порции."]),
        Recipe(id: "kebab-chicken", title: "Куриный шашлык с овощами", emoji: "🍢", mealTypes: [.dinner], minutes: 40, servingGrams: 350,
               kcal: 380, protein: 46, fat: 12, carbs: 18,
               ingredients: ["Куриное филе — 200 г", "Йогурт — 2 ст. л.", "Перец, лук, помидоры черри", "Специи"],
               steps: ["Замаринуй курицу в йогурте со специями на 30 минут.", "Нанижи с овощами, запекай 15–20 минут при 220 °C или на гриле."]),
        Recipe(id: "stuffed-pepper", title: "Перец, фаршированный индейкой", emoji: "🫑", mealTypes: [.lunch, .dinner], minutes: 60, servingGrams: 400,
               kcal: 420, protein: 34, fat: 14, carbs: 38,
               ingredients: ["Перец болгарский — 2 шт", "Фарш индейки — 150 г", "Рис — 30 г", "Томатный соус — 100 г"],
               steps: ["Смешай фарш с отварным рисом.", "Начини перцы, залей соусом.", "Туши 40 минут под крышкой."]),
        Recipe(id: "tuna-salad-bowl", title: "Боул с тунцом", emoji: "🥗", mealTypes: [.lunch], minutes: 15, servingGrams: 350,
               kcal: 470, protein: 35, fat: 14, carbs: 50,
               ingredients: ["Тунец в собственном соку — 1 банка", "Рис — 60 г (сухой)", "Огурец, кукуруза, салат", "Соевый соус — 1 ст. л."],
               steps: ["Отвари рис.", "Выложи в миску рис, тунец и овощи, полей соевым соусом."]),
        Recipe(id: "chicken-wrap", title: "Ролл с курицей в лаваше", emoji: "🌯", mealTypes: [.lunch, .snack], minutes: 15, servingGrams: 280,
               kcal: 450, protein: 36, fat: 13, carbs: 45,
               ingredients: ["Лаваш — 1 шт", "Куриная грудка — 120 г", "Овощи, салат", "Йогуртовый соус — 2 ст. л."],
               steps: ["Обжарь курицу полосками.", "Заверни в лаваш с овощами и соусом."]),
        Recipe(id: "fish-baked-veg", title: "Белая рыба с овощами в духовке", emoji: "🐠", mealTypes: [.dinner], minutes: 30, servingGrams: 380,
               kcal: 280, protein: 36, fat: 7, carbs: 18,
               ingredients: ["Треска или минтай — 200 г", "Кабачок, перец, помидор", "Масло — 1 ч. л.", "Лимон, специи"],
               steps: ["Выложи рыбу и овощи на противень, сбрызни маслом и лимоном.", "Запекай 20 минут при 200 °C."]),
        Recipe(id: "liver-onion", title: "Куриная печень с луком", emoji: "🍖", mealTypes: [.dinner], minutes: 20, servingGrams: 250,
               kcal: 330, protein: 40, fat: 15, carbs: 9,
               ingredients: ["Куриная печень — 200 г", "Лук — 1 шт", "Сметана 15% — 1 ст. л.", "Масло — 1 ч. л."],
               steps: ["Обжарь лук до мягкости.", "Добавь печень, жарь 5–7 минут.", "Влей сметану и прогрей минуту."])
    ]

    private static let soups: [Recipe] = [
        Recipe(id: "mastava-home", title: "Мастава", emoji: "🍲", mealTypes: [.lunch], minutes: 60, servingGrams: 450,
               kcal: 360, protein: 20, fat: 12, carbs: 42,
               ingredients: ["Говядина — 300 г", "Рис — 100 г", "Картофель — 2 шт", "Морковь, лук, помидор", "Катык для подачи"],
               steps: ["Обжарь мясо с луком и морковью.", "Залей водой, вари 30 минут.", "Добавь картофель и рис, вари ещё 20 минут. Подавай с катыком. Это 4 порции."]),
        Recipe(id: "lentil-soup", title: "Чечевичный суп", emoji: "🥣", mealTypes: [.lunch, .dinner], minutes: 35, servingGrams: 400,
               kcal: 280, protein: 16, fat: 6, carbs: 40,
               ingredients: ["Красная чечевица — 150 г", "Морковь, лук", "Томатная паста — 1 ст. л.", "Зира, лимон"],
               steps: ["Обжарь лук и морковь.", "Добавь чечевицу, пасту, воду; вари 20 минут.", "Пробей блендером, подавай с лимоном. Это 3 порции."]),
        Recipe(id: "chicken-noodle", title: "Куриный суп с лапшой", emoji: "🍜", mealTypes: [.lunch], minutes: 45, servingGrams: 400,
               kcal: 260, protein: 22, fat: 7, carbs: 26,
               ingredients: ["Курица — 400 г", "Лапша — 80 г", "Картофель — 2 шт", "Морковь, лук, зелень"],
               steps: ["Свари бульон из курицы 30 минут.", "Добавь овощи, через 10 минут — лапшу.", "Вари до готовности лапши. Это 4 порции."]),
        Recipe(id: "borsch-light", title: "Борщ на говядине", emoji: "🥬", mealTypes: [.lunch], minutes: 90, servingGrams: 400,
               kcal: 240, protein: 15, fat: 9, carbs: 24,
               ingredients: ["Говядина — 400 г", "Свёкла — 1 шт", "Капуста — 300 г", "Картофель — 2 шт", "Морковь, лук, томат"],
               steps: ["Свари бульон 1 час.", "Добавь картофель и капусту.", "Отдельно потуши свёклу с морковью, луком и томатом, добавь в суп. Это 6 порций."])
    ]

    private static let snacks: [Recipe] = [
        Recipe(id: "protein-shake-banana", title: "Протеиновый коктейль с бананом", emoji: "🥤", mealTypes: [.snack], minutes: 3, servingGrams: 400,
               kcal: 330, protein: 31, fat: 6, carbs: 37,
               ingredients: ["Протеин — 30 г", "Молоко 1,5% — 250 мл", "Банан — ½ шт"],
               steps: ["Взбей всё в блендере или шейкере."]),
        Recipe(id: "kefir-oat", title: "Кефир с отрубями и ягодами", emoji: "🥛", mealTypes: [.snack], minutes: 3, servingGrams: 300,
               kcal: 190, protein: 10, fat: 3, carbs: 29,
               ingredients: ["Кефир 1% — 250 мл", "Овсяные отруби — 15 г", "Ягоды — 30 г"],
               steps: ["Смешай и дай постоять 5 минут."]),
        Recipe(id: "eggs-veg-snack", title: "Два яйца с овощами", emoji: "🥚", mealTypes: [.snack, .breakfast], minutes: 10, servingGrams: 250,
               kcal: 190, protein: 14, fat: 11, carbs: 8,
               ingredients: ["Яйца — 2 шт", "Огурец — 1 шт", "Помидор — 1 шт"],
               steps: ["Свари яйца вкрутую 9 минут.", "Подавай с нарезанными овощами."]),
        Recipe(id: "suzma-veg", title: "Сузьма с зеленью и лепёшкой", emoji: "🫓", mealTypes: [.snack], minutes: 5, servingGrams: 200,
               kcal: 320, protein: 14, fat: 12, carbs: 40,
               ingredients: ["Сузьма — 100 г", "Зелень, чеснок", "Лепёшка — 60 г"],
               steps: ["Смешай сузьму с зеленью и чесноком.", "Подавай с лепёшкой."]),
        Recipe(id: "apple-peanut", title: "Яблоко с арахисовой пастой", emoji: "🍎", mealTypes: [.snack], minutes: 2, servingGrams: 180,
               kcal: 210, protein: 5, fat: 11, carbs: 24,
               ingredients: ["Яблоко — 1 шт", "Арахисовая паста — 1 ст. л."],
               steps: ["Нарежь яблоко дольками, макай в пасту."]),
        Recipe(id: "cottage-pancake", title: "Творожный пудинг в кружке", emoji: "🍮", mealTypes: [.snack], minutes: 5, servingGrams: 200,
               kcal: 230, protein: 28, fat: 7, carbs: 13,
               ingredients: ["Творог обезжиренный — 150 г", "Яйцо — 1 шт", "Ваниль, подсластитель"],
               steps: ["Смешай всё в кружке.", "Готовь в микроволновке 2–3 минуты."]),
        Recipe(id: "nuts-dried-fruit", title: "Орехи и сухофрукты", emoji: "🥜", mealTypes: [.snack], minutes: 1, servingGrams: 50,
               kcal: 250, protein: 6, fat: 16, carbs: 21,
               ingredients: ["Миндаль — 20 г", "Курага — 15 г", "Изюм — 15 г"],
               steps: ["Отмерь порцию заранее, чтобы не съесть лишнего."])
    ]
}

extension RecipeCatalog {
    /// Запись дневника для рецепта: название, вес и КБЖУ на выбранное число порций.
    static func entry(for recipe: Recipe, servings: Double, day: Date, mealType: MealType, now: Date = .now) -> MealEntry {
        let servings = max(0.5, servings)
        return MealEntry(
            date: DayRange.entryDate(for: day, now: now),
            mealType: mealType,
            name: recipe.title,
            grams: (recipe.servingGrams * servings).rounded(),
            nutrition: recipe.nutrition(servings: servings)
        )
    }
}
