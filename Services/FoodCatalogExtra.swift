import Foundation

/// Дополнительные продукты встроенной базы (ноябрь 2026). Все значения — на 100 г.
/// Батончики и напитки — по типичным этикеткам; у конкретной упаковки цифры могут немного отличаться.
/// Готовые блюда и фастфуд помечены «(примерно)»: состав сильно зависит от рецепта.
/// При первом запуске после обновления добавляются только продукты с новыми названиями — без дублей.
extension FoodSeeder {
    static var extraItems: [Item] {
        sweets + drinks + dairy + meat + grains + produce + bakery + other + readyMeals
    }

    private static var sweets: [Item] {
        let category = "Сладости и снеки"
        return [
            Item(name: "Сникерс (батончик)", category: category, kcal: 488, protein: 8.6, fat: 23.9, carbs: 60.5, gramsPerPiece: 50),
            Item(name: "Марс (батончик)", category: category, kcal: 449, protein: 4.2, fat: 17.4, carbs: 69, gramsPerPiece: 50),
            Item(name: "Твикс (две палочки)", category: category, kcal: 495, protein: 4.5, fat: 24, carbs: 64, gramsPerPiece: 50),
            Item(name: "Баунти (батончик)", category: category, kcal: 487, protein: 3.7, fat: 25.7, carbs: 58.9, gramsPerPiece: 57),
            Item(name: "KitKat (батончик)", category: category, kcal: 518, protein: 6.2, fat: 26.6, carbs: 62.8, gramsPerPiece: 42),
            Item(name: "M&M's с арахисом (пачка)", category: category, kcal: 512, protein: 9.5, fat: 26, carbs: 58, gramsPerPiece: 45),
            Item(name: "Протеиновый батончик (примерно)", category: category, kcal: 360, protein: 30, fat: 10, carbs: 38, gramsPerPiece: 60),
            Item(name: "Шоколад молочный", category: category, kcal: 535, protein: 7.6, fat: 30, carbs: 59),
            Item(name: "Шоколад тёмный 70%", category: category, kcal: 580, protein: 8, fat: 42, carbs: 34),
            Item(name: "Печенье овсяное", category: category, kcal: 437, protein: 6.5, fat: 14.4, carbs: 71, gramsPerPiece: 15),
            Item(name: "Печенье сахарное", category: category, kcal: 417, protein: 7.5, fat: 11.8, carbs: 74, gramsPerPiece: 10),
            Item(name: "Вафли с начинкой", category: category, kcal: 520, protein: 4, fat: 30, carbs: 61),
            Item(name: "Пряник", category: category, kcal: 364, protein: 5.8, fat: 6.5, carbs: 71, gramsPerPiece: 40),
            Item(name: "Мороженое пломбир", category: category, kcal: 232, protein: 3.2, fat: 15, carbs: 21),
            Item(name: "Халва подсолнечная", category: category, kcal: 516, protein: 11.6, fat: 29.7, carbs: 54),
            Item(name: "Чак-чак (примерно)", category: category, kcal: 450, protein: 6, fat: 22, carbs: 58),
            Item(name: "Мёд", category: category, kcal: 304, protein: 0.3, fat: 0, carbs: 82),
            Item(name: "Сахар", category: category, kcal: 398, protein: 0, fat: 0, carbs: 99.8, gramsPerPiece: 5),
            Item(name: "Варенье", category: category, kcal: 263, protein: 0.3, fat: 0.2, carbs: 68),
            Item(name: "Чипсы картофельные", category: category, kcal: 536, protein: 6.6, fat: 34, carbs: 53),
            Item(name: "Арахис", category: category, kcal: 567, protein: 25.8, fat: 49, carbs: 16),
            Item(name: "Миндаль", category: category, kcal: 579, protein: 21, fat: 50, carbs: 22),
            Item(name: "Фисташки", category: category, kcal: 560, protein: 20, fat: 45, carbs: 28),
            Item(name: "Семечки подсолнечника", category: category, kcal: 584, protein: 21, fat: 51, carbs: 20),
            Item(name: "Изюм", category: category, kcal: 299, protein: 3.1, fat: 0.5, carbs: 79),
            Item(name: "Курага", category: category, kcal: 241, protein: 3.4, fat: 0.5, carbs: 63),
            Item(name: "Финики", category: category, kcal: 282, protein: 2.5, fat: 0.4, carbs: 75)
        ]
    }

    private static var drinks: [Item] {
        let category = "Напитки"
        return [
            Item(name: "Кока-кола", category: category, kcal: 42, protein: 0, fat: 0, carbs: 10.6),
            Item(name: "Кока-кола без сахара", category: category, kcal: 0, protein: 0, fat: 0, carbs: 0),
            Item(name: "Энергетик с сахаром", category: category, kcal: 46, protein: 0, fat: 0, carbs: 11),
            Item(name: "Сок апельсиновый", category: category, kcal: 45, protein: 0.7, fat: 0.2, carbs: 10.4),
            Item(name: "Чай с сахаром (примерно)", category: category, kcal: 20, protein: 0, fat: 0, carbs: 5),
            Item(name: "Кофе латте (примерно)", category: category, kcal: 55, protein: 3, fat: 2.5, carbs: 4.7),
            Item(name: "Капучино (примерно)", category: category, kcal: 45, protein: 2.5, fat: 2, carbs: 4),
            Item(name: "Компот (примерно)", category: category, kcal: 60, protein: 0.2, fat: 0, carbs: 15),
            Item(name: "Квас", category: category, kcal: 27, protein: 0.2, fat: 0, carbs: 5.2),
            Item(name: "Пиво светлое", category: category, kcal: 43, protein: 0.5, fat: 0, carbs: 3.6)
        ]
    }

    private static var dairy: [Item] {
        let category = "Молочные и яйца"
        return [
            Item(name: "Творог 9%", category: category, kcal: 159, protein: 16.7, fat: 9, carbs: 2),
            Item(name: "Сметана 20%", category: category, kcal: 206, protein: 2.8, fat: 20, carbs: 3.2),
            Item(name: "Масло сливочное 82%", category: category, kcal: 748, protein: 0.5, fat: 82.5, carbs: 0.8),
            Item(name: "Йогурт питьевой фруктовый", category: category, kcal: 80, protein: 2.8, fat: 1.5, carbs: 13),
            Item(name: "Брынза", category: category, kcal: 260, protein: 17.9, fat: 20.1, carbs: 0),
            Item(name: "Катык (примерно)", category: category, kcal: 60, protein: 3, fat: 3.2, carbs: 4),
            Item(name: "Сузьма (примерно)", category: category, kcal: 150, protein: 13, fat: 9, carbs: 4)
        ]
    }

    private static var meat: [Item] {
        let category = "Мясо и рыба"
        return [
            Item(name: "Свинина нежирная (сырая)", category: category, kcal: 142, protein: 19.4, fat: 7.1, carbs: 0),
            Item(name: "Баранина (сырая)", category: category, kcal: 209, protein: 15.6, fat: 16.3, carbs: 0),
            Item(name: "Куриное бедро без кожи (сырое)", category: category, kcal: 121, protein: 19.7, fat: 4.1, carbs: 0),
            Item(name: "Фарш говяжий (сырой)", category: category, kcal: 254, protein: 17.2, fat: 20, carbs: 0),
            Item(name: "Индейка, филе (сырое)", category: category, kcal: 115, protein: 24, fat: 1.5, carbs: 0),
            Item(name: "Лосось (сырой)", category: category, kcal: 208, protein: 20, fat: 13, carbs: 0),
            Item(name: "Тунец в собственном соку", category: category, kcal: 96, protein: 21, fat: 1, carbs: 0),
            Item(name: "Креветки варёные", category: category, kcal: 95, protein: 18.9, fat: 2.2, carbs: 0),
            Item(name: "Колбаса варёная", category: category, kcal: 257, protein: 12.8, fat: 22.2, carbs: 1.5),
            Item(name: "Колбаса копчёная", category: category, kcal: 450, protein: 24, fat: 40, carbs: 1),
            Item(name: "Сосиски", category: category, kcal: 266, protein: 11, fat: 24, carbs: 1.6, gramsPerPiece: 50)
        ]
    }

    private static var grains: [Item] {
        let category = "Крупы и гарниры"
        return [
            Item(name: "Макароны (сухие)", category: category, kcal: 350, protein: 12, fat: 1.5, carbs: 71),
            Item(name: "Булгур (сухой)", category: category, kcal: 342, protein: 12.3, fat: 1.3, carbs: 76),
            Item(name: "Перловка (сухая)", category: category, kcal: 320, protein: 9.3, fat: 1.1, carbs: 73.7),
            Item(name: "Пшено (сухое)", category: category, kcal: 342, protein: 11.5, fat: 3.3, carbs: 69.3),
            Item(name: "Чечевица (сухая)", category: category, kcal: 352, protein: 24.6, fat: 1.1, carbs: 63),
            Item(name: "Нут (сухой)", category: category, kcal: 364, protein: 19.3, fat: 6, carbs: 61),
            Item(name: "Фасоль (сухая)", category: category, kcal: 333, protein: 23.6, fat: 0.8, carbs: 60),
            Item(name: "Маш (сухой)", category: category, kcal: 347, protein: 23.9, fat: 1.2, carbs: 62.6),
            Item(name: "Картофель фри (примерно)", category: "Гарниры готовые", kcal: 312, protein: 3.4, fat: 15, carbs: 41)
        ]
    }

    private static var produce: [Item] {
        let category = "Овощи и фрукты"
        return [
            Item(name: "Апельсин", category: category, kcal: 43, protein: 0.9, fat: 0.1, carbs: 8.3, gramsPerPiece: 180),
            Item(name: "Мандарин", category: category, kcal: 38, protein: 0.8, fat: 0.2, carbs: 7.5, gramsPerPiece: 80),
            Item(name: "Груша", category: category, kcal: 47, protein: 0.4, fat: 0.3, carbs: 10.3, gramsPerPiece: 170),
            Item(name: "Персик", category: category, kcal: 45, protein: 0.9, fat: 0.1, carbs: 9.5, gramsPerPiece: 150),
            Item(name: "Хурма", category: category, kcal: 67, protein: 0.5, fat: 0.4, carbs: 15.3, gramsPerPiece: 200),
            Item(name: "Гранат", category: category, kcal: 72, protein: 0.7, fat: 0.6, carbs: 14.5),
            Item(name: "Виноград", category: category, kcal: 72, protein: 0.6, fat: 0.6, carbs: 15.4),
            Item(name: "Арбуз", category: category, kcal: 27, protein: 0.6, fat: 0.1, carbs: 5.8),
            Item(name: "Дыня", category: category, kcal: 35, protein: 0.6, fat: 0.3, carbs: 7.4),
            Item(name: "Клубника", category: category, kcal: 41, protein: 0.8, fat: 0.4, carbs: 7.5),
            Item(name: "Авокадо", category: category, kcal: 160, protein: 2, fat: 14.7, carbs: 1.8),
            Item(name: "Капуста белокочанная", category: category, kcal: 27, protein: 1.8, fat: 0.1, carbs: 4.7),
            Item(name: "Перец болгарский", category: category, kcal: 26, protein: 1.3, fat: 0.1, carbs: 5.3)
        ]
    }

    private static var bakery: [Item] {
        let category = "Хлеб и выпечка"
        return [
            Item(name: "Хлеб ржаной", category: category, kcal: 210, protein: 6.5, fat: 1.2, carbs: 43),
            Item(name: "Батон нарезной", category: category, kcal: 264, protein: 7.5, fat: 2.9, carbs: 51),
            Item(name: "Лаваш", category: category, kcal: 277, protein: 9.1, fat: 1.2, carbs: 56),
            Item(name: "Круассан", category: category, kcal: 406, protein: 8.2, fat: 21, carbs: 45.6, gramsPerPiece: 60)
        ]
    }

    private static var other: [Item] {
        let category = "Другое"
        return [
            Item(name: "Масло подсолнечное", category: category, kcal: 899, protein: 0, fat: 99.9, carbs: 0),
            Item(name: "Майонез", category: category, kcal: 624, protein: 0.3, fat: 67, carbs: 2.6),
            Item(name: "Кетчуп", category: category, kcal: 93, protein: 1.8, fat: 0.1, carbs: 22),
            Item(name: "Арахисовая паста", category: category, kcal: 588, protein: 25, fat: 50, carbs: 20)
        ]
    }

    /// Порции этих блюд — в `FoodPortions.presets`.
    private static var readyMeals: [Item] {
        let category = FoodPortions.readyMealCategory
        return [
            Item(name: "Шаурма с курицей (примерно)", category: category, kcal: 220, protein: 11, fat: 10, carbs: 21),
            Item(name: "Бургер (примерно)", category: category, kcal: 255, protein: 12.5, fat: 11, carbs: 26),
            Item(name: "Пицца (примерно)", category: category, kcal: 260, protein: 11, fat: 10, carbs: 31),
            Item(name: "Хот-дог (примерно)", category: category, kcal: 260, protein: 9, fat: 14, carbs: 24),
            Item(name: "Куриные наггетсы (примерно)", category: category, kcal: 290, protein: 15, fat: 18, carbs: 16),
            Item(name: "Пельмени варёные (примерно)", category: category, kcal: 248, protein: 11.9, fat: 12.4, carbs: 23),
            Item(name: "Чучвара (примерно)", category: category, kcal: 220, protein: 9, fat: 9, carbs: 25),
            Item(name: "Хоним (примерно)", category: category, kcal: 200, protein: 8, fat: 10, carbs: 20),
            Item(name: "Нарын (примерно)", category: category, kcal: 190, protein: 12, fat: 11, carbs: 11),
            Item(name: "Казан-кабоб (примерно)", category: category, kcal: 230, protein: 12, fat: 16, carbs: 9),
            Item(name: "Шашлык из баранины (примерно)", category: category, kcal: 250, protein: 19, fat: 19, carbs: 1),
            Item(name: "Шашлык куриный (примерно)", category: category, kcal: 180, protein: 22, fat: 9, carbs: 2),
            Item(name: "Сырники (примерно)", category: category, kcal: 220, protein: 15, fat: 10, carbs: 18),
            Item(name: "Блины (примерно)", category: category, kcal: 233, protein: 6.1, fat: 12.3, carbs: 26),
            Item(name: "Яичница из двух яиц (примерно)", category: category, kcal: 196, protein: 13.6, fat: 15.3, carbs: 0.9),
            Item(name: "Салат Цезарь (примерно)", category: category, kcal: 190, protein: 9, fat: 14, carbs: 7)
        ]
    }
}
