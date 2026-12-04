import Foundation

/// Продукты базы, добавленные в декабре 2026: кофе и чай, узбекская и домашняя кухня, супы, каши,
/// салаты, фастфуд, молочное, фрукты, овощи, сладости. Все значения — на 100 г (напитки — на 100 мл).
/// У продуктов, которые едят не на вес, задана обычная порция: коса (касушка), пиала, чашка, стакан,
/// порция, кусок или штука. Значения средние, по типичным таблицам и этикеткам; блюда помечены «(примерно)».
/// При обновлении добавляются только продукты с новыми названиями — без дублей и без правки уже сохранённых.
extension FoodSeeder {
    static var items2026: [Item] {
        coffeeAndTea + drinks2026 + uzbekDishes + soups + porridges + homeDishes + salads
            + fastFood + dairy2026 + meatFish2026 + bakery2026 + fruits2026 + vegetables2026
            + nuts2026 + sweets2026 + sauces2026
    }

    // MARK: - Кофе и чай

    private static var coffeeAndTea: [Item] {
        let category = "Напитки"
        let cup = PortionPreset(unit: .cup, grams: 200)
        let piala = PortionPreset(unit: .piala, grams: 150)
        return [
            Item(name: "Кофе растворимый без сахара", category: category, kcal: 2, protein: 0.2, fat: 0, carbs: 0.3, portion: cup),
            Item(name: "Кофе растворимый с сахаром (1 ч. л.)", category: category, kcal: 12, protein: 0.2, fat: 0, carbs: 2.8, portion: cup),
            Item(name: "Кофе растворимый с сахаром (2 ч. л.)", category: category, kcal: 22, protein: 0.2, fat: 0, carbs: 5.3, portion: cup),
            Item(name: "Кофе растворимый с молоком без сахара", category: category, kcal: 14, protein: 0.8, fat: 0.6, carbs: 1.2, portion: cup),
            Item(name: "Кофе растворимый с молоком и сахаром", category: category, kcal: 32, protein: 0.8, fat: 0.6, carbs: 5.7, portion: cup),
            Item(name: "Кофе 3в1 (пакетик)", category: category, kcal: 480, protein: 3, fat: 15, carbs: 82, gramsPerPiece: 18),
            Item(name: "Кофе чёрный молотый без сахара", category: category, kcal: 2, protein: 0.1, fat: 0, carbs: 0, portion: cup),
            Item(name: "Эспрессо", category: category, kcal: 9, protein: 0.1, fat: 0.2, carbs: 1.7, portion: PortionPreset(unit: .cup, grams: 40)),
            Item(name: "Американо без сахара", category: category, kcal: 2, protein: 0.1, fat: 0, carbs: 0.3, portion: PortionPreset(unit: .cup, grams: 250)),
            Item(name: "Флэт уайт (примерно)", category: category, kcal: 60, protein: 3.3, fat: 3.2, carbs: 4.8, portion: PortionPreset(unit: .cup, grams: 180)),
            Item(name: "Раф кофе (примерно)", category: category, kcal: 110, protein: 2.3, fat: 7, carbs: 9.5, portion: PortionPreset(unit: .cup, grams: 300)),
            Item(name: "Мокко (примерно)", category: category, kcal: 80, protein: 2.8, fat: 3.2, carbs: 10.5, portion: PortionPreset(unit: .cup, grams: 300)),
            Item(name: "Какао на молоке (примерно)", category: category, kcal: 75, protein: 3.2, fat: 2.8, carbs: 9.5, portion: cup),
            Item(name: "Чай чёрный без сахара", category: category, kcal: 1, protein: 0, fat: 0, carbs: 0.3, portion: piala),
            Item(name: "Чай зелёный без сахара", category: category, kcal: 1, protein: 0, fat: 0, carbs: 0.2, portion: piala),
            Item(name: "Чай с молоком без сахара", category: category, kcal: 12, protein: 0.6, fat: 0.5, carbs: 1, portion: piala),
            Item(name: "Чай с молоком и сахаром", category: category, kcal: 30, protein: 0.6, fat: 0.5, carbs: 5.5, portion: piala),
            Item(name: "Чай с лимоном и сахаром", category: category, kcal: 22, protein: 0, fat: 0, carbs: 5.5, portion: cup),
            Item(name: "Ширчой (примерно)", category: category, kcal: 75, protein: 2.6, fat: 4.5, carbs: 5.5, portion: PortionPreset(unit: .bowl, grams: 300)),
            Item(name: "Холодный чай (бутылка)", category: category, kcal: 32, protein: 0, fat: 0, carbs: 8, portion: PortionPreset(unit: .glass, grams: 250))
        ]
    }

    // MARK: - Напитки

    private static var drinks2026: [Item] {
        let category = "Напитки"
        let glass = PortionPreset(unit: .glass, grams: 250)
        return [
            Item(name: "Вода", category: category, kcal: 0, protein: 0, fat: 0, carbs: 0, portion: glass),
            Item(name: "Минеральная вода", category: category, kcal: 0, protein: 0, fat: 0, carbs: 0, portion: glass),
            Item(name: "Пепси", category: category, kcal: 43, protein: 0, fat: 0, carbs: 11, portion: glass),
            Item(name: "Фанта", category: category, kcal: 39, protein: 0, fat: 0, carbs: 9.7, portion: glass),
            Item(name: "Спрайт", category: category, kcal: 34, protein: 0, fat: 0, carbs: 8.4, portion: glass),
            Item(name: "Лимонад (примерно)", category: category, kcal: 40, protein: 0, fat: 0, carbs: 10, portion: glass),
            Item(name: "Сок яблочный", category: category, kcal: 46, protein: 0.1, fat: 0.1, carbs: 11.3, portion: glass),
            Item(name: "Сок томатный", category: category, kcal: 20, protein: 0.9, fat: 0.1, carbs: 3.8, portion: glass),
            Item(name: "Сок мультифрукт", category: category, kcal: 48, protein: 0.3, fat: 0.1, carbs: 11.5, portion: glass),
            Item(name: "Морс ягодный (примерно)", category: category, kcal: 40, protein: 0.1, fat: 0, carbs: 10, portion: glass),
            Item(name: "Айран", category: category, kcal: 27, protein: 1.3, fat: 1.5, carbs: 2, portion: glass),
            Item(name: "Молочный коктейль (примерно)", category: category, kcal: 110, protein: 3.2, fat: 4, carbs: 16, portion: PortionPreset(unit: .glass, grams: 300)),
            Item(name: "Протеиновый коктейль на воде (примерно)", category: category, kcal: 40, protein: 8, fat: 0.6, carbs: 1, portion: PortionPreset(unit: .glass, grams: 300)),
            Item(name: "Протеиновый коктейль на молоке (примерно)", category: category, kcal: 78, protein: 9.5, fat: 2.3, carbs: 4.6, portion: PortionPreset(unit: .glass, grams: 300)),
            Item(name: "Смузи фруктовый (примерно)", category: category, kcal: 55, protein: 0.8, fat: 0.3, carbs: 12.5, portion: PortionPreset(unit: .glass, grams: 300)),
            Item(name: "Энергетик без сахара", category: category, kcal: 3, protein: 0, fat: 0, carbs: 0.5, portion: PortionPreset(unit: .glass, grams: 450)),
            Item(name: "Изотоник (примерно)", category: category, kcal: 25, protein: 0, fat: 0, carbs: 6, portion: PortionPreset(unit: .glass, grams: 500)),
            Item(name: "Вино красное сухое", category: category, kcal: 68, protein: 0.2, fat: 0, carbs: 0.3, portion: PortionPreset(unit: .glass, grams: 150)),
            Item(name: "Пиво безалкогольное", category: category, kcal: 26, protein: 0.3, fat: 0, carbs: 5.5, portion: PortionPreset(unit: .glass, grams: 500))
        ]
    }

    // MARK: - Узбекская кухня

    private static var uzbekDishes: [Item] {
        let category = FoodPortions.readyMealCategory
        let bowl = PortionPreset(unit: .bowl, grams: 400)
        let plate = PortionPreset(unit: .portion, grams: 300)
        return [
            Item(name: "Плов с курицей (примерно)", category: category, kcal: 165, protein: 8, fat: 6.5, carbs: 19, portion: plate),
            Item(name: "Плов праздничный с нутом и изюмом (примерно)", category: category, kcal: 200, protein: 6, fat: 9.5, carbs: 23, portion: plate),
            Item(name: "Шивит оши (примерно)", category: category, kcal: 150, protein: 6.5, fat: 5.5, carbs: 19, portion: PortionPreset(unit: .portion, grams: 350)),
            Item(name: "Ковурма лагман (примерно)", category: category, kcal: 175, protein: 8, fat: 8, carbs: 18, portion: PortionPreset(unit: .portion, grams: 350)),
            Item(name: "Кукси (примерно)", category: category, kcal: 95, protein: 4.5, fat: 3.5, carbs: 11.5, portion: bowl),
            Item(name: "Мошхурда (примерно)", category: category, kcal: 85, protein: 4.5, fat: 2.8, carbs: 10.5, portion: bowl),
            Item(name: "Угра оши (примерно)", category: category, kcal: 80, protein: 4, fat: 3, carbs: 9.5, portion: bowl),
            Item(name: "Чучвара в бульоне (примерно)", category: category, kcal: 95, protein: 4.5, fat: 4, carbs: 10, portion: bowl),
            Item(name: "Шурпа из баранины (примерно)", category: category, kcal: 90, protein: 5, fat: 5, carbs: 6.5, portion: bowl),
            Item(name: "Мастава с курицей (примерно)", category: category, kcal: 70, protein: 4, fat: 2.2, carbs: 8.5, portion: bowl),
            Item(name: "Жаркоп (примерно)", category: category, kcal: 160, protein: 9, fat: 10, carbs: 9, portion: plate),
            Item(name: "Тандыр гушт (примерно)", category: category, kcal: 250, protein: 22, fat: 18, carbs: 0, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Шашлык из говядины (примерно)", category: category, kcal: 220, protein: 25, fat: 13, carbs: 0.5, portion: PortionPreset(unit: .piece, grams: 120, defaultCount: 2)),
            Item(name: "Люля-кебаб (примерно)", category: category, kcal: 265, protein: 17, fat: 21, carbs: 2.5, portion: PortionPreset(unit: .piece, grams: 100, defaultCount: 2)),
            Item(name: "Шашлык из печени (примерно)", category: category, kcal: 210, protein: 18, fat: 14, carbs: 3, portion: PortionPreset(unit: .piece, grams: 100, defaultCount: 2)),
            Item(name: "Манты с тыквой (примерно)", category: category, kcal: 150, protein: 3.5, fat: 5, carbs: 23, portion: PortionPreset(unit: .piece, grams: 45, defaultCount: 5)),
            Item(name: "Самса с тыквой (примерно)", category: category, kcal: 270, protein: 4.5, fat: 13, carbs: 34, portion: PortionPreset(unit: .piece, grams: 110, defaultCount: 2)),
            Item(name: "Самса с картошкой (примерно)", category: category, kcal: 285, protein: 5, fat: 14, carbs: 35, portion: PortionPreset(unit: .piece, grams: 110, defaultCount: 2)),
            Item(name: "Самса с курицей (примерно)", category: category, kcal: 290, protein: 11, fat: 15, carbs: 28, portion: PortionPreset(unit: .piece, grams: 110, defaultCount: 2)),
            Item(name: "Самса слоёная с говядиной (примерно)", category: category, kcal: 360, protein: 10, fat: 22, carbs: 30, portion: PortionPreset(unit: .piece, grams: 120, defaultCount: 2)),
            Item(name: "Гумма (примерно)", category: category, kcal: 300, protein: 8, fat: 16, carbs: 31, portion: PortionPreset(unit: .piece, grams: 100)),
            Item(name: "Хасып (примерно)", category: category, kcal: 280, protein: 12, fat: 22, carbs: 8, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Ханум (примерно)", category: category, kcal: 200, protein: 7.5, fat: 8, carbs: 25, portion: PortionPreset(unit: .portion, grams: 250)),
            Item(name: "Куриный шашлык в лаваше (примерно)", category: category, kcal: 220, protein: 14, fat: 9, carbs: 21, portion: PortionPreset(unit: .piece, grams: 300)),
            Item(name: "Сумаляк (примерно)", category: category, kcal: 210, protein: 4.5, fat: 0.8, carbs: 46, portion: PortionPreset(unit: .piala, grams: 150)),
            Item(name: "Халвайтар (примерно)", category: category, kcal: 330, protein: 4, fat: 17, carbs: 40, portion: PortionPreset(unit: .piala, grams: 100))
        ]
    }

    // MARK: - Супы

    private static var soups: [Item] {
        let category = FoodPortions.readyMealCategory
        let bowl = PortionPreset(unit: .bowl, grams: 350)
        return [
            Item(name: "Щи из свежей капусты (примерно)", category: category, kcal: 45, protein: 2, fat: 2.4, carbs: 3.8, portion: bowl),
            Item(name: "Солянка мясная (примерно)", category: category, kcal: 75, protein: 4.5, fat: 5, carbs: 3, portion: bowl),
            Item(name: "Окрошка на кефире (примерно)", category: category, kcal: 60, protein: 3.5, fat: 2.8, carbs: 5, portion: bowl),
            Item(name: "Рассольник (примерно)", category: category, kcal: 50, protein: 2, fat: 2.5, carbs: 5, portion: bowl),
            Item(name: "Гороховый суп с копчёностями (примерно)", category: category, kcal: 75, protein: 4.5, fat: 3, carbs: 8, portion: bowl),
            Item(name: "Чечевичный суп (примерно)", category: category, kcal: 65, protein: 4, fat: 1.8, carbs: 8.5, portion: bowl),
            Item(name: "Уха (примерно)", category: category, kcal: 45, protein: 4.5, fat: 1.5, carbs: 3.5, portion: bowl),
            Item(name: "Куриный бульон", category: category, kcal: 20, protein: 2.5, fat: 1, carbs: 0.3, portion: bowl),
            Item(name: "Суп-пюре грибной (примерно)", category: category, kcal: 65, protein: 1.8, fat: 4, carbs: 5.5, portion: PortionPreset(unit: .bowl, grams: 300)),
            Item(name: "Суп-пюре тыквенный (примерно)", category: category, kcal: 55, protein: 1, fat: 3, carbs: 6, portion: PortionPreset(unit: .bowl, grams: 300)),
            Item(name: "Фрикадельковый суп (примерно)", category: category, kcal: 55, protein: 3.5, fat: 2.8, carbs: 4.5, portion: bowl),
            Item(name: "Суп овощной (примерно)", category: category, kcal: 35, protein: 1, fat: 1.5, carbs: 4.5, portion: bowl),
            Item(name: "Лапша быстрого приготовления (пачка)", category: category, kcal: 450, protein: 9, fat: 19, carbs: 60, gramsPerPiece: 70)
        ]
    }

    // MARK: - Каши и завтраки

    private static var porridges: [Item] {
        let category = "Гарниры готовые"
        let plate = PortionPreset(unit: .portion, grams: 250)
        return [
            Item(name: "Каша овсяная на воде (примерно)", category: category, kcal: 88, protein: 3, fat: 1.7, carbs: 15, portion: plate),
            Item(name: "Каша овсяная на молоке (примерно)", category: category, kcal: 102, protein: 3.2, fat: 4.1, carbs: 14.2, portion: plate),
            Item(name: "Каша манная на молоке (примерно)", category: category, kcal: 98, protein: 3, fat: 3.2, carbs: 15.3, portion: plate),
            Item(name: "Каша рисовая на молоке (примерно)", category: category, kcal: 97, protein: 2.9, fat: 3, carbs: 15, portion: plate),
            Item(name: "Каша гречневая на молоке (примерно)", category: category, kcal: 110, protein: 4.2, fat: 3.5, carbs: 16, portion: plate),
            Item(name: "Каша пшённая на молоке (примерно)", category: category, kcal: 110, protein: 3.6, fat: 3.5, carbs: 16, portion: plate),
            Item(name: "Мюсли с молоком (примерно)", category: category, kcal: 140, protein: 4.5, fat: 4, carbs: 21, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Хлопья кукурузные", category: "Крупы и гарниры", kcal: 370, protein: 7, fat: 1, carbs: 84),
            Item(name: "Гранола", category: "Крупы и гарниры", kcal: 450, protein: 10, fat: 18, carbs: 62),
            Item(name: "Булгур варёный (примерно)", category: category, kcal: 110, protein: 3.5, fat: 0.6, carbs: 22, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Перловка варёная (примерно)", category: category, kcal: 110, protein: 3, fat: 0.4, carbs: 23, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Пшено варёное (примерно)", category: category, kcal: 110, protein: 3.3, fat: 1, carbs: 21, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Рис с овощами (примерно)", category: category, kcal: 120, protein: 2.5, fat: 3, carbs: 21, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Овощи тушёные (примерно)", category: category, kcal: 55, protein: 1.5, fat: 2.5, carbs: 7, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Фасоль тушёная (примерно)", category: category, kcal: 110, protein: 6, fat: 2.5, carbs: 15, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Бутерброд с сыром (примерно)", category: category, kcal: 300, protein: 12, fat: 14, carbs: 32, gramsPerPiece: 60),
            Item(name: "Бутерброд с колбасой (примерно)", category: category, kcal: 310, protein: 10, fat: 17, carbs: 30, gramsPerPiece: 60),
            Item(name: "Бутерброд с маслом (примерно)", category: category, kcal: 360, protein: 6, fat: 19, carbs: 41, gramsPerPiece: 40),
            Item(name: "Яйцо варёное", category: "Молочные и яйца", kcal: 155, protein: 12.6, fat: 10.6, carbs: 1.1, gramsPerPiece: 50),
            Item(name: "Яйцо жареное (глазунья, 1 шт)", category: "Молочные и яйца", kcal: 196, protein: 13.6, fat: 15.3, carbs: 0.9, gramsPerPiece: 50)
        ]
    }

    // MARK: - Домашние блюда

    private static var homeDishes: [Item] {
        let category = FoodPortions.readyMealCategory
        let plate = PortionPreset(unit: .portion, grams: 250)
        return [
            Item(name: "Куриная грудка варёная", category: category, kcal: 137, protein: 29.8, fat: 1.8, carbs: 0.5, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Куриная грудка жареная (примерно)", category: category, kcal: 180, protein: 28, fat: 7, carbs: 1, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Курица запечённая с кожей (примерно)", category: category, kcal: 210, protein: 25, fat: 12, carbs: 0, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Куриные крылья запечённые (примерно)", category: category, kcal: 240, protein: 20, fat: 17, carbs: 1, portion: PortionPreset(unit: .piece, grams: 40, defaultCount: 5)),
            Item(name: "Куриные бёдра запечённые (примерно)", category: category, kcal: 200, protein: 22, fat: 12, carbs: 0, portion: PortionPreset(unit: .piece, grams: 110, defaultCount: 2)),
            Item(name: "Гуляш из говядины (примерно)", category: category, kcal: 145, protein: 14, fat: 8.5, carbs: 3.5, portion: plate),
            Item(name: "Бефстроганов (примерно)", category: category, kcal: 190, protein: 15, fat: 13, carbs: 4, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Тефтели в соусе (примерно)", category: category, kcal: 165, protein: 9, fat: 10, carbs: 9, portion: PortionPreset(unit: .piece, grams: 60, defaultCount: 4)),
            Item(name: "Голубцы (примерно)", category: category, kcal: 110, protein: 6, fat: 6, carbs: 8, portion: PortionPreset(unit: .piece, grams: 120, defaultCount: 2)),
            Item(name: "Перец фаршированный (примерно)", category: category, kcal: 105, protein: 5.5, fat: 5.5, carbs: 8.5, portion: PortionPreset(unit: .piece, grams: 150, defaultCount: 2)),
            Item(name: "Котлета куриная (примерно)", category: category, kcal: 190, protein: 16, fat: 11, carbs: 7, portion: PortionPreset(unit: .piece, grams: 80, defaultCount: 2)),
            Item(name: "Отбивная свиная (примерно)", category: category, kcal: 270, protein: 20, fat: 20, carbs: 4, portion: PortionPreset(unit: .piece, grams: 150)),
            Item(name: "Стейк из говядины (примерно)", category: category, kcal: 230, protein: 26, fat: 14, carbs: 0, portion: PortionPreset(unit: .piece, grams: 200)),
            Item(name: "Печень жареная (примерно)", category: category, kcal: 200, protein: 22, fat: 10, carbs: 5, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Рыба жареная (примерно)", category: category, kcal: 190, protein: 18, fat: 11, carbs: 4.5, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Рыба запечённая (примерно)", category: category, kcal: 120, protein: 20, fat: 4, carbs: 0.5, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Макароны по-флотски (примерно)", category: category, kcal: 210, protein: 9, fat: 9, carbs: 23, portion: plate),
            Item(name: "Спагетти болоньезе (примерно)", category: category, kcal: 160, protein: 8, fat: 5.5, carbs: 20, portion: PortionPreset(unit: .portion, grams: 300)),
            Item(name: "Паста карбонара (примерно)", category: category, kcal: 250, protein: 10, fat: 12, carbs: 26, portion: PortionPreset(unit: .portion, grams: 300)),
            Item(name: "Лазанья (примерно)", category: category, kcal: 170, protein: 9, fat: 9, carbs: 14, portion: PortionPreset(unit: .portion, grams: 250)),
            Item(name: "Вареники с картошкой (примерно)", category: category, kcal: 150, protein: 4, fat: 3.5, carbs: 26, portion: PortionPreset(unit: .portion, grams: 250)),
            Item(name: "Вареники с творогом (примерно)", category: category, kcal: 190, protein: 10, fat: 4.5, carbs: 28, portion: PortionPreset(unit: .portion, grams: 250)),
            Item(name: "Драники (примерно)", category: category, kcal: 210, protein: 4, fat: 12, carbs: 22, portion: PortionPreset(unit: .piece, grams: 70, defaultCount: 3)),
            Item(name: "Оладьи (примерно)", category: category, kcal: 270, protein: 6.5, fat: 11, carbs: 37, portion: PortionPreset(unit: .piece, grams: 40, defaultCount: 4)),
            Item(name: "Блины с мясом (примерно)", category: category, kcal: 230, protein: 11, fat: 12, carbs: 20, portion: PortionPreset(unit: .piece, grams: 90, defaultCount: 2)),
            Item(name: "Блины с творогом (примерно)", category: category, kcal: 210, protein: 10, fat: 9, carbs: 23, portion: PortionPreset(unit: .piece, grams: 90, defaultCount: 2)),
            Item(name: "Запеканка творожная (примерно)", category: category, kcal: 190, protein: 13, fat: 7, carbs: 18, portion: PortionPreset(unit: .slice, grams: 150)),
            Item(name: "Омлет из двух яиц (примерно)", category: category, kcal: 180, protein: 11, fat: 14, carbs: 2, portion: PortionPreset(unit: .portion, grams: 130)),
            Item(name: "Картофель отварной (примерно)", category: category, kcal: 82, protein: 2, fat: 0.4, carbs: 17, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Картофель запечённый (примерно)", category: category, kcal: 110, protein: 2.5, fat: 3, carbs: 18, portion: PortionPreset(unit: .portion, grams: 200)),
            Item(name: "Курица с рисом (примерно)", category: category, kcal: 150, protein: 12, fat: 4, carbs: 17, portion: PortionPreset(unit: .portion, grams: 300)),
            Item(name: "Гречка с мясом (примерно)", category: category, kcal: 155, protein: 10, fat: 6, carbs: 16, portion: PortionPreset(unit: .portion, grams: 300))
        ]
    }

    // MARK: - Салаты

    private static var salads: [Item] {
        let category = FoodPortions.readyMealCategory
        let plate = PortionPreset(unit: .portion, grams: 150)
        return [
            Item(name: "Салат из огурцов и помидоров с маслом (примерно)", category: category, kcal: 60, protein: 0.8, fat: 5, carbs: 3.5, portion: plate),
            Item(name: "Салат из огурцов и помидоров со сметаной (примерно)", category: category, kcal: 45, protein: 1, fat: 3, carbs: 3.5, portion: plate),
            Item(name: "Винегрет (примерно)", category: category, kcal: 90, protein: 1.5, fat: 5.5, carbs: 9, portion: plate),
            Item(name: "Сельдь под шубой (примерно)", category: category, kcal: 190, protein: 5, fat: 16, carbs: 7, portion: plate),
            Item(name: "Салат греческий (примерно)", category: category, kcal: 110, protein: 3, fat: 9.5, carbs: 3.5, portion: plate),
            Item(name: "Салат мимоза (примерно)", category: category, kcal: 210, protein: 7, fat: 18, carbs: 4.5, portion: plate),
            Item(name: "Салат крабовый (примерно)", category: category, kcal: 180, protein: 5, fat: 13, carbs: 10, portion: plate),
            Item(name: "Салат из капусты с морковью (примерно)", category: category, kcal: 50, protein: 1.3, fat: 3, carbs: 5, portion: plate),
            Item(name: "Салат Ташкент (примерно)", category: category, kcal: 170, protein: 9, fat: 13, carbs: 4.5, portion: plate),
            Item(name: "Салат из редьки (примерно)", category: category, kcal: 70, protein: 1.5, fat: 5, carbs: 5, portion: plate)
        ]
    }

    // MARK: - Фастфуд

    private static var fastFood: [Item] {
        let category = FoodPortions.readyMealCategory
        return [
            Item(name: "Чизбургер (примерно)", category: category, kcal: 260, protein: 13, fat: 12, carbs: 26, portion: PortionPreset(unit: .piece, grams: 115)),
            Item(name: "Двойной чизбургер (примерно)", category: category, kcal: 265, protein: 16, fat: 14, carbs: 19, portion: PortionPreset(unit: .piece, grams: 170)),
            Item(name: "Твистер (примерно)", category: category, kcal: 240, protein: 10, fat: 11, carbs: 25, portion: PortionPreset(unit: .piece, grams: 200)),
            Item(name: "Куриные крылья острые фастфуд (примерно)", category: category, kcal: 290, protein: 20, fat: 19, carbs: 10, portion: PortionPreset(unit: .piece, grams: 30, defaultCount: 6)),
            Item(name: "Куриные стрипсы (примерно)", category: category, kcal: 260, protein: 18, fat: 14, carbs: 15, portion: PortionPreset(unit: .piece, grams: 35, defaultCount: 4)),
            Item(name: "Картофель по-деревенски (примерно)", category: category, kcal: 210, protein: 3, fat: 11, carbs: 25, portion: PortionPreset(unit: .portion, grams: 150)),
            Item(name: "Донер в лаваше (примерно)", category: category, kcal: 230, protein: 12, fat: 11, carbs: 21, portion: PortionPreset(unit: .piece, grams: 350)),
            Item(name: "Шаурма с говядиной (примерно)", category: category, kcal: 245, protein: 12, fat: 13, carbs: 20, portion: PortionPreset(unit: .piece, grams: 350)),
            Item(name: "Лаваш с курицей и сыром (примерно)", category: category, kcal: 240, protein: 13, fat: 11, carbs: 22, portion: PortionPreset(unit: .piece, grams: 300)),
            Item(name: "Пицца Маргарита (примерно)", category: category, kcal: 245, protein: 10.5, fat: 9, carbs: 30, portion: PortionPreset(unit: .slice, grams: 110, defaultCount: 2)),
            Item(name: "Пицца Пепперони (примерно)", category: category, kcal: 280, protein: 12, fat: 12.5, carbs: 30, portion: PortionPreset(unit: .slice, grams: 110, defaultCount: 2)),
            Item(name: "Суши ролл Филадельфия (примерно)", category: category, kcal: 180, protein: 7, fat: 7, carbs: 22, portion: PortionPreset(unit: .piece, grams: 30, defaultCount: 8)),
            Item(name: "Суши ролл Калифорния (примерно)", category: category, kcal: 175, protein: 6, fat: 6, carbs: 24, portion: PortionPreset(unit: .piece, grams: 30, defaultCount: 8)),
            Item(name: "Чебурек (примерно)", category: category, kcal: 290, protein: 8.5, fat: 17, carbs: 26, portion: PortionPreset(unit: .piece, grams: 130)),
            Item(name: "Беляш (примерно)", category: category, kcal: 290, protein: 10, fat: 16, carbs: 27, portion: PortionPreset(unit: .piece, grams: 110)),
            Item(name: "Пирожок с картошкой жареный (примерно)", category: category, kcal: 230, protein: 5, fat: 9, carbs: 32, portion: PortionPreset(unit: .piece, grams: 80, defaultCount: 2)),
            Item(name: "Пирожок с мясом жареный (примерно)", category: category, kcal: 260, protein: 9, fat: 12, carbs: 29, portion: PortionPreset(unit: .piece, grams: 80, defaultCount: 2)),
            Item(name: "Сэндвич с курицей (примерно)", category: category, kcal: 230, protein: 13, fat: 9, carbs: 24, portion: PortionPreset(unit: .piece, grams: 180))
        ]
    }

    // MARK: - Молочное

    private static var dairy2026: [Item] {
        let category = "Молочные и яйца"
        return [
            Item(name: "Молоко 1,5%", category: category, kcal: 44, protein: 2.8, fat: 1.5, carbs: 4.7, portion: PortionPreset(unit: .glass, grams: 250)),
            Item(name: "Молоко 3,2%", category: category, kcal: 59, protein: 2.9, fat: 3.2, carbs: 4.7, portion: PortionPreset(unit: .glass, grams: 250)),
            Item(name: "Кефир 1%", category: category, kcal: 40, protein: 3, fat: 1, carbs: 4, portion: PortionPreset(unit: .glass, grams: 250)),
            Item(name: "Ряженка 4%", category: category, kcal: 76, protein: 2.9, fat: 4, carbs: 4.2, portion: PortionPreset(unit: .glass, grams: 250)),
            Item(name: "Йогурт натуральный без сахара", category: category, kcal: 60, protein: 4.3, fat: 2.5, carbs: 5),
            Item(name: "Творог обезжиренный", category: category, kcal: 79, protein: 16.5, fat: 0.6, carbs: 1.8),
            Item(name: "Творожный сырок глазированный", category: category, kcal: 410, protein: 8.5, fat: 27, carbs: 32, gramsPerPiece: 45),
            Item(name: "Сыр плавленый", category: category, kcal: 260, protein: 12, fat: 21, carbs: 6),
            Item(name: "Моцарелла", category: category, kcal: 240, protein: 18, fat: 17, carbs: 2.5),
            Item(name: "Сыр российский", category: category, kcal: 360, protein: 23, fat: 29, carbs: 0.3),
            Item(name: "Сливки 10%", category: category, kcal: 118, protein: 3, fat: 10, carbs: 4, portion: PortionPreset(unit: .spoon, grams: 15)),
            Item(name: "Каймак (примерно)", category: category, kcal: 520, protein: 2.5, fat: 55, carbs: 3, portion: PortionPreset(unit: .spoon, grams: 20)),
            Item(name: "Курт (примерно)", category: category, kcal: 330, protein: 30, fat: 18, carbs: 8, gramsPerPiece: 10)
        ]
    }

    // MARK: - Мясо и рыба

    private static var meatFish2026: [Item] {
        let category = "Мясо и рыба"
        return [
            Item(name: "Куриное филе бедра (сырое)", category: category, kcal: 185, protein: 18, fat: 12.5, carbs: 0),
            Item(name: "Курица целая (сырая)", category: category, kcal: 190, protein: 16, fat: 14, carbs: 0),
            Item(name: "Говяжья печень (сырая)", category: category, kcal: 127, protein: 17.9, fat: 3.7, carbs: 5.3),
            Item(name: "Куриная печень (сырая)", category: category, kcal: 136, protein: 19.1, fat: 6.3, carbs: 0.6),
            Item(name: "Фарш куриный (сырой)", category: category, kcal: 143, protein: 17.4, fat: 8.1, carbs: 0),
            Item(name: "Скумбрия (сырая)", category: category, kcal: 191, protein: 18, fat: 13.2, carbs: 0),
            Item(name: "Сельдь солёная", category: category, kcal: 217, protein: 19.8, fat: 15.4, carbs: 0),
            Item(name: "Минтай (сырой)", category: category, kcal: 72, protein: 15.9, fat: 0.9, carbs: 0),
            Item(name: "Крабовые палочки", category: category, kcal: 88, protein: 6, fat: 1, carbs: 13.5, gramsPerPiece: 17),
            Item(name: "Ветчина", category: category, kcal: 180, protein: 15, fat: 13, carbs: 1.5),
            Item(name: "Казы (примерно)", category: category, kcal: 450, protein: 15, fat: 43, carbs: 0)
        ]
    }

    // MARK: - Хлеб и выпечка

    private static var bakery2026: [Item] {
        let category = "Хлеб и выпечка"
        return [
            Item(name: "Патыр (примерно)", category: category, kcal: 330, protein: 8, fat: 10, carbs: 52),
            Item(name: "Хлеб цельнозерновой", category: category, kcal: 245, protein: 9, fat: 3.5, carbs: 43, gramsPerPiece: 30),
            Item(name: "Хлебцы", category: category, kcal: 340, protein: 11, fat: 3, carbs: 66, gramsPerPiece: 10),
            Item(name: "Булочка сдобная", category: category, kcal: 340, protein: 7.5, fat: 9, carbs: 56, gramsPerPiece: 80),
            Item(name: "Пончик (примерно)", category: category, kcal: 400, protein: 6, fat: 21, carbs: 47, gramsPerPiece: 60),
            Item(name: "Сухари", category: category, kcal: 390, protein: 11, fat: 4, carbs: 75),
            Item(name: "Сушки", category: category, kcal: 340, protein: 11, fat: 1.5, carbs: 70, gramsPerPiece: 8)
        ]
    }

    // MARK: - Фрукты и ягоды

    private static var fruits2026: [Item] {
        let category = "Овощи и фрукты"
        return [
            Item(name: "Киви", category: category, kcal: 47, protein: 0.8, fat: 0.4, carbs: 8.1, gramsPerPiece: 75),
            Item(name: "Абрикос", category: category, kcal: 44, protein: 0.9, fat: 0.1, carbs: 9, gramsPerPiece: 35),
            Item(name: "Слива", category: category, kcal: 42, protein: 0.8, fat: 0.3, carbs: 9.6, gramsPerPiece: 30),
            Item(name: "Черешня", category: category, kcal: 52, protein: 1.1, fat: 0.4, carbs: 10.6),
            Item(name: "Вишня", category: category, kcal: 52, protein: 0.8, fat: 0.2, carbs: 10.6),
            Item(name: "Инжир", category: category, kcal: 74, protein: 0.7, fat: 0.2, carbs: 13.7, gramsPerPiece: 50),
            Item(name: "Лимон", category: category, kcal: 34, protein: 0.9, fat: 0.1, carbs: 3),
            Item(name: "Ананас", category: category, kcal: 52, protein: 0.4, fat: 0.2, carbs: 11.5),
            Item(name: "Манго", category: category, kcal: 67, protein: 0.5, fat: 0.3, carbs: 11.5, gramsPerPiece: 300),
            Item(name: "Грейпфрут", category: category, kcal: 35, protein: 0.7, fat: 0.2, carbs: 6.5, gramsPerPiece: 350),
            Item(name: "Айва", category: category, kcal: 40, protein: 0.6, fat: 0.5, carbs: 9.6, gramsPerPiece: 250),
            Item(name: "Малина", category: category, kcal: 46, protein: 0.8, fat: 0.5, carbs: 8.3),
            Item(name: "Черника", category: category, kcal: 44, protein: 1.1, fat: 0.4, carbs: 7.6),
            Item(name: "Чернослив", category: category, kcal: 256, protein: 2.3, fat: 0.7, carbs: 57.5)
        ]
    }

    // MARK: - Овощи и зелень

    private static var vegetables2026: [Item] {
        let category = "Овощи и фрукты"
        return [
            Item(name: "Кабачок", category: category, kcal: 24, protein: 0.6, fat: 0.3, carbs: 4.6),
            Item(name: "Баклажан", category: category, kcal: 24, protein: 1.2, fat: 0.1, carbs: 4.5),
            Item(name: "Брокколи", category: category, kcal: 34, protein: 2.8, fat: 0.4, carbs: 5.2),
            Item(name: "Цветная капуста", category: category, kcal: 30, protein: 2.5, fat: 0.3, carbs: 4.2),
            Item(name: "Шпинат", category: category, kcal: 23, protein: 2.9, fat: 0.3, carbs: 2),
            Item(name: "Зелень (укроп, петрушка, кинза)", category: category, kcal: 45, protein: 3.5, fat: 0.6, carbs: 6),
            Item(name: "Редис", category: category, kcal: 20, protein: 1.2, fat: 0.1, carbs: 3.4),
            Item(name: "Редька", category: category, kcal: 36, protein: 1.9, fat: 0.2, carbs: 6.7),
            Item(name: "Свёкла", category: category, kcal: 42, protein: 1.5, fat: 0.1, carbs: 8.8),
            Item(name: "Тыква", category: category, kcal: 22, protein: 1, fat: 0.1, carbs: 4.4),
            Item(name: "Кукуруза консервированная", category: category, kcal: 58, protein: 2.2, fat: 0.4, carbs: 11.2, portion: PortionPreset(unit: .spoon, grams: 20)),
            Item(name: "Горошек зелёный консервированный", category: category, kcal: 55, protein: 3.6, fat: 0.1, carbs: 9.8, portion: PortionPreset(unit: .spoon, grams: 20)),
            Item(name: "Огурцы солёные", category: category, kcal: 13, protein: 0.8, fat: 0.1, carbs: 1.7, gramsPerPiece: 80),
            Item(name: "Грибы шампиньоны", category: category, kcal: 27, protein: 4.3, fat: 1, carbs: 0.1),
            Item(name: "Чеснок", category: category, kcal: 143, protein: 6.5, fat: 0.5, carbs: 30, gramsPerPiece: 5),
            Item(name: "Салат листовой", category: category, kcal: 14, protein: 1.2, fat: 0.3, carbs: 1.3),
            Item(name: "Оливки", category: category, kcal: 166, protein: 1.8, fat: 16.5, carbs: 5, gramsPerPiece: 4)
        ]
    }

    // MARK: - Орехи и семечки

    private static var nuts2026: [Item] {
        let category = "Сладости и снеки"
        return [
            Item(name: "Кешью", category: category, kcal: 600, protein: 18.5, fat: 48.5, carbs: 22.5),
            Item(name: "Фундук", category: category, kcal: 651, protein: 15, fat: 61.5, carbs: 9.4),
            Item(name: "Семечки тыквенные", category: category, kcal: 556, protein: 24.5, fat: 45.8, carbs: 4.7),
            Item(name: "Попкорн солёный", category: category, kcal: 410, protein: 7, fat: 20, carbs: 52),
            Item(name: "Сухарики", category: category, kcal: 420, protein: 10, fat: 15, carbs: 62),
            Item(name: "Абрикосовые косточки сладкие (примерно)", category: category, kcal: 520, protein: 25, fat: 45, carbs: 3)
        ]
    }

    // MARK: - Сладости

    private static var sweets2026: [Item] {
        let category = "Сладости и снеки"
        return [
            Item(name: "Торт Наполеон (примерно)", category: category, kcal: 380, protein: 5.5, fat: 23, carbs: 38, portion: PortionPreset(unit: .slice, grams: 120)),
            Item(name: "Торт Медовик (примерно)", category: category, kcal: 420, protein: 6, fat: 21, carbs: 52, portion: PortionPreset(unit: .slice, grams: 120)),
            Item(name: "Торт шоколадный (примерно)", category: category, kcal: 400, protein: 5, fat: 22, carbs: 46, portion: PortionPreset(unit: .slice, grams: 120)),
            Item(name: "Чизкейк (примерно)", category: category, kcal: 320, protein: 6, fat: 22, carbs: 25, portion: PortionPreset(unit: .slice, grams: 120)),
            Item(name: "Пахлава (примерно)", category: category, kcal: 430, protein: 6, fat: 24, carbs: 48, gramsPerPiece: 40),
            Item(name: "Пирожное эклер (примерно)", category: category, kcal: 360, protein: 5, fat: 21, carbs: 38, gramsPerPiece: 60),
            Item(name: "Кекс (примерно)", category: category, kcal: 380, protein: 5.5, fat: 18, carbs: 50, gramsPerPiece: 70),
            Item(name: "Зефир", category: category, kcal: 320, protein: 0.8, fat: 0.1, carbs: 79, gramsPerPiece: 35),
            Item(name: "Мармелад", category: category, kcal: 320, protein: 0.1, fat: 0, carbs: 79),
            Item(name: "Конфета шоколадная", category: category, kcal: 540, protein: 5, fat: 31, carbs: 60, gramsPerPiece: 12),
            Item(name: "Карамель (конфета)", category: category, kcal: 380, protein: 0, fat: 0.5, carbs: 95, gramsPerPiece: 6),
            Item(name: "Наватт (кристаллический сахар)", category: category, kcal: 390, protein: 0, fat: 0, carbs: 98),
            Item(name: "Парварда (примерно)", category: category, kcal: 380, protein: 0.5, fat: 0.5, carbs: 94, gramsPerPiece: 8),
            Item(name: "Нишалда (примерно)", category: category, kcal: 300, protein: 2, fat: 0, carbs: 74, portion: PortionPreset(unit: .spoon, grams: 25)),
            Item(name: "Мороженое эскимо", category: category, kcal: 300, protein: 3.5, fat: 20, carbs: 26, gramsPerPiece: 70),
            Item(name: "Сгущёнка", category: category, kcal: 320, protein: 7.2, fat: 8.5, carbs: 56, portion: PortionPreset(unit: .spoon, grams: 20)),
            Item(name: "Нутелла", category: category, kcal: 540, protein: 6.3, fat: 31, carbs: 57, portion: PortionPreset(unit: .spoon, grams: 20)),
            Item(name: "Сахар (1 ч. л.)", category: category, kcal: 399, protein: 0, fat: 0, carbs: 99.8, gramsPerPiece: 5),
            Item(name: "Мёд (1 ч. л.)", category: category, kcal: 329, protein: 0.8, fat: 0, carbs: 80.3, gramsPerPiece: 8)
        ]
    }

    // MARK: - Соусы и масло

    private static var sauces2026: [Item] {
        let category = "Другое"
        let spoon = PortionPreset(unit: .spoon, grams: 15)
        return [
            Item(name: "Соевый соус", category: category, kcal: 53, protein: 6, fat: 0, carbs: 7, portion: spoon),
            Item(name: "Горчица", category: category, kcal: 140, protein: 6, fat: 9, carbs: 6, portion: spoon),
            Item(name: "Сметанный соус (примерно)", category: category, kcal: 170, protein: 2, fat: 16, carbs: 5, portion: spoon),
            Item(name: "Соус чесночный (примерно)", category: category, kcal: 330, protein: 1, fat: 34, carbs: 5, portion: spoon),
            Item(name: "Соус барбекю", category: category, kcal: 170, protein: 1, fat: 0.5, carbs: 40, portion: spoon),
            Item(name: "Масло оливковое", category: category, kcal: 898, protein: 0, fat: 99.8, carbs: 0, portion: PortionPreset(unit: .spoon, grams: 10)),
            Item(name: "Масло хлопковое", category: category, kcal: 899, protein: 0, fat: 99.9, carbs: 0, portion: PortionPreset(unit: .spoon, grams: 10)),
            Item(name: "Гейнер (примерно)", category: category, kcal: 390, protein: 20, fat: 3, carbs: 70, gramsPerPiece: 100),
            Item(name: "Казеиновый протеин", category: category, kcal: 370, protein: 75, fat: 2, carbs: 8, gramsPerPiece: 30)
        ]
    }
}
