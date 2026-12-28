// Сгенерировано tools/technique/generate.js из tools/technique/catalog.json. Не править вручную.

import Foundation

extension ExerciseTechnique {
    static let catalog: [String: ExerciseTechnique] = [
        "bench_press": ExerciseTechnique(
            primaryMuscles: ["Грудные"],
            secondaryMuscles: ["Трицепс", "Передние дельты"],
            cues: ["Лопатки сведены и прижаты к скамье, стопы стоят на полу.", "Гриф опускается к низу груди, локти примерно 45° к корпусу.", "Выжимай вверх до прямых рук, запястья над локтями."]
        ),
        "lat_pulldown": ExerciseTechnique(
            primaryMuscles: ["Широчайшие и верх спины"],
            secondaryMuscles: ["Бицепс", "Предплечья"],
            cues: ["Сядь, бёдра под валиками, хват чуть шире плеч.", "Грудь вперёд, тяни локтями вниз к рёбрам, гриф к верху груди.", "Не раскачивайся корпусом, вверх отпускай медленно."]
        ),
        "incline_db_press": ExerciseTechnique(
            primaryMuscles: ["Грудные"],
            secondaryMuscles: ["Передние дельты", "Трицепс"],
            cues: ["Скамья 30–45°, лопатки сведены.", "Гантели опускаются к верху груди, запястья над локтями.", "Выжимай вверх, не стукая гантели друг о друга."]
        ),
        "horizontal_row": ExerciseTechnique(
            primaryMuscles: ["Широчайшие и верх спины"],
            secondaryMuscles: ["Бицепс", "Задние дельты", "Трапеции"],
            cues: ["Спина ровная, колени чуть согнуты.", "Тяни рукоять к животу, в конце сведи лопатки.", "Возвращай руки вперёд медленно, не сутулясь."]
        ),
        "lateral_raise": ExerciseTechnique(
            primaryMuscles: ["Дельты"],
            secondaryMuscles: ["Трапеции"],
            cues: ["Локти чуть согнуты, корпус неподвижен.", "Поднимай руки в стороны до уровня плеч.", "Без рывка и раскачки, вниз медленнее, чем вверх."]
        ),
        "rear_delt": ExerciseTechnique(
            primaryMuscles: ["Задние дельты"],
            secondaryMuscles: ["Широчайшие и верх спины", "Трапеции"],
            cues: ["Наклонись вперёд, спина ровная.", "Разводи руки в стороны за счёт задней части плеч.", "Не своди лопатки до упора и не дёргай вес."]
        ),
        "abs": ExerciseTechnique(
            primaryMuscles: ["Пресс"],
            secondaryMuscles: ["Косые мышцы живота"],
            cues: ["Поясница прижата к полу.", "Скручивайся, поднимая грудь к тазу.", "Руками шею не тяни, дыши ровно."]
        ),
        "squat_or_leg_press": ExerciseTechnique(
            primaryMuscles: ["Квадрицепсы", "Ягодицы"],
            secondaryMuscles: ["Задняя поверхность бедра", "Приводящие мышцы бедра", "Поясница"],
            cues: ["Гриф на верхе спины, не на шее, стопы на ширине плеч.", "Таз назад, колени идут по линии носков, грудь поднята.", "Опускайся до параллели бёдер с полом, пятки не отрываются."]
        ),
        "romanian_deadlift": ExerciseTechnique(
            primaryMuscles: ["Задняя поверхность бедра", "Ягодицы"],
            secondaryMuscles: ["Поясница", "Предплечья"],
            cues: ["Спина ровная, колени чуть согнуты.", "Уводи таз назад, гриф скользит по ногам.", "Опускайся до натяжения задней поверхности бедра и вставай за счёт ягодиц."]
        ),
        "leg_curl": ExerciseTechnique(
            primaryMuscles: ["Задняя поверхность бедра"],
            secondaryMuscles: ["Икры"],
            cues: ["Таз прижат к тренажёру.", "Сгибай ноги до упора, без рывка поясницей.", "Разгибай медленно, не бросая вес."]
        ),
        "leg_extension": ExerciseTechnique(
            primaryMuscles: ["Квадрицепсы"],
            secondaryMuscles: [],
            cues: ["Спина прижата к спинке, валик над стопами.", "Разгибай ноги до прямых, на секунду задержись.", "Опускай подконтрольно."]
        ),
        "calves": ExerciseTechnique(
            primaryMuscles: ["Икры"],
            secondaryMuscles: [],
            cues: ["Носки на краю платформы, ноги почти прямые.", "Поднимайся на носки до упора.", "Внизу опусти пятки ниже платформы, почувствуй растяжение."]
        ),
        "biceps": ExerciseTechnique(
            primaryMuscles: ["Бицепс"],
            secondaryMuscles: ["Предплечья"],
            cues: ["Локти прижаты к корпусу.", "Сгибай руки без раскачки корпусом.", "Опускай медленно до почти прямых рук."]
        ),
        "triceps": ExerciseTechnique(
            primaryMuscles: ["Трицепс"],
            secondaryMuscles: [],
            cues: ["Локти неподвижно у корпуса.", "Разгибай руки вниз до конца.", "Вверх возвращай медленно, плечи не поднимай."]
        ),
        "pullup_or_pulldown": ExerciseTechnique(
            primaryMuscles: ["Широчайшие и верх спины"],
            secondaryMuscles: ["Бицепс", "Предплечья", "Трапеции"],
            cues: ["Хват чуть шире плеч, начинай из виса.", "Тянись грудью к перекладине, локти вниз.", "Без раскачки, опускайся до прямых рук."]
        ),
        "incline_press": ExerciseTechnique(
            primaryMuscles: ["Грудные"],
            secondaryMuscles: ["Передние дельты", "Трицепс"],
            cues: ["Скамья 30–45°, лопатки сведены.", "Гриф опускается к верху груди.", "Выжимай вверх, поясница остаётся на скамье."]
        ),
        "chest_supported_row": ExerciseTechnique(
            primaryMuscles: ["Широчайшие и верх спины"],
            secondaryMuscles: ["Трапеции", "Задние дельты", "Бицепс"],
            cues: ["Грудь лежит на упоре.", "Тяни локтями назад, сведи лопатки.", "Опускай вес медленно, грудь не отрывай."]
        ),
        "seated_db_press": ExerciseTechnique(
            primaryMuscles: ["Дельты"],
            secondaryMuscles: ["Трицепс", "Трапеции"],
            cues: ["Спина прижата к спинке, гантели у плеч.", "Выжимай вверх над головой.", "Не прогибай поясницу, опускай до уровня ушей."]
        )
    ]

    static let groups: [String: MuscleGroupMap] = [
        "Грудь": MuscleGroupMap(imageName: "muscles_group_chest", primaryMuscles: ["Грудные"], secondaryMuscles: ["Трицепс", "Передние дельты"]),
        "Спина": MuscleGroupMap(imageName: "muscles_group_back", primaryMuscles: ["Широчайшие и верх спины"], secondaryMuscles: ["Поясница", "Бицепс", "Трапеции"]),
        "Ноги": MuscleGroupMap(imageName: "muscles_group_legs", primaryMuscles: ["Квадрицепсы", "Ягодицы", "Задняя поверхность бедра"], secondaryMuscles: ["Икры", "Приводящие мышцы бедра"]),
        "Плечи": MuscleGroupMap(imageName: "muscles_group_shoulders", primaryMuscles: ["Дельты"], secondaryMuscles: ["Трапеции", "Трицепс"]),
        "Руки": MuscleGroupMap(imageName: "muscles_group_arms", primaryMuscles: ["Бицепс", "Трицепс"], secondaryMuscles: ["Предплечья"]),
        "Пресс": MuscleGroupMap(imageName: "muscles_group_abs", primaryMuscles: ["Пресс"], secondaryMuscles: ["Косые мышцы живота"])
    ]

    /// Сколько кадров героя нарисовано для упражнения (hero_<id>_<key>_1…N).
    static let heroFrames: [String: [String: Int]] = [
        "hero1": ["bench_press": 3, "lat_pulldown": 3, "incline_db_press": 3, "horizontal_row": 3, "lateral_raise": 3, "rear_delt": 3, "abs": 3, "squat_or_leg_press": 3, "romanian_deadlift": 3, "leg_curl": 3, "leg_extension": 3, "calves": 3, "biceps": 3, "triceps": 3, "pullup_or_pulldown": 3, "incline_press": 2, "chest_supported_row": 3, "seated_db_press": 3],
        "hero2": ["bench_press": 3, "lat_pulldown": 3, "incline_db_press": 3, "horizontal_row": 3, "lateral_raise": 3, "rear_delt": 3, "abs": 3, "squat_or_leg_press": 3, "romanian_deadlift": 3, "leg_curl": 3, "leg_extension": 3, "calves": 3, "biceps": 3, "triceps": 3, "pullup_or_pulldown": 3, "incline_press": 2, "chest_supported_row": 3, "seated_db_press": 3],
        "hero3": ["bench_press": 3, "lat_pulldown": 3, "incline_db_press": 3, "horizontal_row": 3, "lateral_raise": 3, "rear_delt": 3, "abs": 2, "squat_or_leg_press": 3, "romanian_deadlift": 3, "leg_curl": 3, "leg_extension": 3, "calves": 3, "biceps": 3, "triceps": 3, "pullup_or_pulldown": 3, "incline_press": 2, "chest_supported_row": 3, "seated_db_press": 3],
        "hero4": ["bench_press": 3, "lat_pulldown": 2, "incline_db_press": 3, "horizontal_row": 3, "lateral_raise": 3, "rear_delt": 3, "abs": 2, "squat_or_leg_press": 3, "romanian_deadlift": 3, "leg_curl": 3, "leg_extension": 3, "calves": 3, "biceps": 3, "triceps": 3, "pullup_or_pulldown": 3, "incline_press": 2, "chest_supported_row": 3, "seated_db_press": 3],
        "hero5": ["bench_press": 3, "lat_pulldown": 2, "incline_db_press": 3, "horizontal_row": 3, "lateral_raise": 3, "rear_delt": 3, "abs": 2, "squat_or_leg_press": 3, "romanian_deadlift": 3, "leg_curl": 3, "leg_extension": 3, "calves": 3, "biceps": 3, "triceps": 3, "pullup_or_pulldown": 3, "incline_press": 2, "chest_supported_row": 3, "seated_db_press": 3],
        "hero6": ["bench_press": 3, "lat_pulldown": 3, "incline_db_press": 3, "horizontal_row": 3, "lateral_raise": 3, "rear_delt": 3, "abs": 2, "squat_or_leg_press": 3, "romanian_deadlift": 3, "leg_curl": 3, "leg_extension": 3, "calves": 3, "biceps": 3, "triceps": 3, "pullup_or_pulldown": 3, "incline_press": 2, "chest_supported_row": 3, "seated_db_press": 3]
    ]
}
