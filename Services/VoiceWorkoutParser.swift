import Foundation
import SwiftData

/// Упражнение текущей тренировки, к которому можно отнести сказанное.
struct VoiceExerciseRef: Equatable {
    let key: String
    let name: String
}

/// Распознанные подходы одной части фразы: «жим 80 на 8», «3 подхода по 10».
struct VoiceSetDraft: Equatable {
    /// Упражнение; nil — не удалось понять, к какому упражнению относится.
    var exercise: VoiceExerciseRef?
    /// Вес, кг; nil — вес не назван (останется прежний, например 0 для подтягиваний).
    var weight: Double?
    var reps: Int
    /// Сколько одинаковых подходов записать.
    var count: Int
    /// Часть фразы, из которой это получено.
    var phrase: String
}

/// Разбор голосовой фразы о подходах. Без AI и интернета: правила и словарь.
/// Ничего не записывает: экран показывает результат, пользователь подтверждает.
enum VoiceWorkoutParser {
    static let maxCount = 10
    static let maxReps = 200
    static let maxWeight = 1000.0

    static let units: [String: Double] = [
        "ноль": 0, "один": 1, "одна": 1, "одно": 1, "одну": 1, "два": 2, "две": 2, "три": 3, "четыре": 4,
        "пять": 5, "шесть": 6, "семь": 7, "восемь": 8, "девять": 9
    ]
    static let teens: [String: Double] = [
        "десять": 10, "одиннадцать": 11, "двенадцать": 12, "тринадцать": 13, "четырнадцать": 14, "пятнадцать": 15,
        "шестнадцать": 16, "семнадцать": 17, "восемнадцать": 18, "девятнадцать": 19
    ]
    static let tens: [String: Double] = [
        "двадцать": 20, "тридцать": 30, "сорок": 40, "пятьдесят": 50, "шестьдесят": 60, "семьдесят": 70,
        "восемьдесят": 80, "девяносто": 90
    ]
    static let hundreds: [String: Double] = ["сто": 100, "двести": 200, "триста": 300]

    /// Слова, которые не относятся к названию упражнения.
    static let stopWords: Set<String> = [
        "на", "по", "с", "со", "и", "я", "в", "раз", "раза", "кг", "кило", "килограмм", "килограмма", "килограммов",
        "вес", "весом", "подход", "подхода", "подходов", "подходы", "повтор", "повтора", "повторов", "повторения",
        "повторений", "сделал", "сделала", "сделали", "выполнил", "выполнила", "еще", "ещё", "потом", "затем",
        "x", "х", "плюс", "свой", "своим", "собственным", "без", "веса"
    ]

    // MARK: - Разбор

    static func parse(_ text: String, exercises: [VoiceExerciseRef], current: VoiceExerciseRef?) -> [VoiceSetDraft] {
        var result: [VoiceSetDraft] = []
        var lastExercise = current
        for segment in segments(text) {
            let tokens = tokenize(segment)
            let named = bestExercise(for: tokens.compactMap { $0.number == nil ? $0.word : nil }, in: exercises)
            guard var draft = numbers(in: tokens) else { continue }
            draft.exercise = named ?? lastExercise
            draft.phrase = segment
            if let exercise = draft.exercise { lastExercise = exercise }
            result.append(draft)
        }
        return result
    }

    /// Делит фразу на части по запятым, «потом», «затем», «и».
    static func segments(_ text: String) -> [String] {
        var t = " " + normalize(text).replacingOccurrences(of: #"(\d)[.,](\d)"#, with: "$1#$2", options: .regularExpression) + " "
        for separator in [",", ".", ";", " потом ", " затем ", " и ещё ", " и еще ", " и "] {
            t = t.replacingOccurrences(of: separator, with: "|")
        }
        return t.split(separator: "|")
            .map { $0.replacingOccurrences(of: "#", with: ".").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "ё", with: "е")
            // «80х8», «80 x 8», «80×8» — то же, что «80 на 8».
            .replacingOccurrences(of: #"(\d)\s*[xх×*]\s*(\d)"#, with: "$1 на $2", options: .regularExpression)
            .replacingOccurrences(of: #"(\d)(кг|раз)"#, with: "$1 $2", options: .regularExpression)
    }

    struct Token: Equatable {
        let word: String
        let number: Double?
    }

    /// Слова и числа; числа словами складываются: «восемьдесят пять» → 85.
    static func tokenize(_ segment: String) -> [Token] {
        let raw = segment.split { $0 == " " || $0 == "\t" }.map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "!?:«»\"()")) }
        var tokens: [Token] = []
        var pending: Double?
        var pendingWord = ""
        func flush() {
            if let value = pending { tokens.append(Token(word: pendingWord, number: value)) }
            pending = nil
            pendingWord = ""
        }
        for word in raw where !word.isEmpty {
            if let value = Double(word) {
                flush()
                tokens.append(Token(word: word, number: value))
                continue
            }
            // «раз» здесь всегда «повторы», а не число один.
            let value: Double? = units[word] ?? teens[word] ?? tens[word] ?? hundreds[word]
            if let value {
                if let current = pending, canAppend(value, to: current) {
                    pending = current + value
                    pendingWord += " " + word
                } else {
                    flush()
                    pending = value
                    pendingWord = word
                }
            } else {
                flush()
                tokens.append(Token(word: word, number: nil))
            }
        }
        flush()
        return tokens
    }

    /// «сто» + «двадцать» + «пять», но не «пять» + «восемь».
    private static func canAppend(_ value: Double, to current: Double) -> Bool {
        if current.truncatingRemainder(dividingBy: 100) == 0 && current >= 100 { return value < 100 }
        if current.truncatingRemainder(dividingBy: 10) == 0 && current >= 20 { return value < 10 }
        return false
    }

    /// Вес, повторы и число подходов из чисел части фразы. nil — повторов нет.
    static func numbers(in tokens: [Token]) -> VoiceSetDraft? {
        var weight: Double?
        var reps: Int?
        var count: Int?
        var leftovers: [Double] = []
        var index = 0
        func word(_ i: Int) -> String { tokens.indices.contains(i) ? tokens[i].word : "" }
        while index < tokens.count {
            guard let value = tokens[index].number else { index += 1; continue }
            let next = word(index + 1)
            let previous = word(index - 1)
            if next.hasPrefix("подход") {
                count = Int(value)
                index += 2
            } else if ["кг", "кило"].contains(next) || next.hasPrefix("килограмм") || previous == "весом" || previous == "вес" {
                weight = value
                index += ["кг", "кило"].contains(next) || next.hasPrefix("килограмм") ? 2 : 1
            } else if next == "раз" || next == "раза" || next.hasPrefix("повтор") {
                reps = Int(value)
                index += 2
            } else if next == "на", tokens.indices.contains(index + 2), let second = tokens[index + 2].number {
                weight = value
                reps = Int(second)
                index += 3
            } else if next == "по", count == nil, tokens.indices.contains(index + 2), let second = tokens[index + 2].number,
                      !["кг", "кило"].contains(word(index + 3)), !word(index + 3).hasPrefix("килограмм") {
                // «3 по 10» — три подхода по десять повторов.
                count = Int(value)
                reps = Int(second)
                index += 3
            } else if previous == "по" && reps == nil && count != nil {
                reps = Int(value)
                index += 1
            } else {
                leftovers.append(value)
                index += 1
            }
        }
        if reps == nil, weight == nil, leftovers.count >= 2 {
            weight = leftovers[0]
            reps = Int(leftovers[1])
        } else if reps == nil, let first = leftovers.first {
            reps = Int(first)
        } else if weight == nil, let first = leftovers.first {
            weight = first
        }
        guard let reps, reps > 0, reps <= maxReps else { return nil }
        if let weight, weight < 0 || weight > maxWeight { return nil }
        let sets = min(max(count ?? 1, 1), maxCount)
        return VoiceSetDraft(exercise: nil, weight: weight, reps: reps, count: sets, phrase: "")
    }

    /// Упражнение, название которого лучше всего совпадает со словами фразы.
    static func bestExercise(for words: [String], in exercises: [VoiceExerciseRef]) -> VoiceExerciseRef? {
        let query = words.filter { $0.count >= 3 && !stopWords.contains($0) }.map(VoiceFoodParser.stem)
        guard !query.isEmpty else { return nil }
        var best: (VoiceExerciseRef, Int)?
        for exercise in exercises {
            let nameStems = VoiceFoodParser.words(exercise.name).filter { $0.count >= 3 }.map(VoiceFoodParser.stem)
            let score = query.filter { q in nameStems.contains { $0.hasPrefix(q) || q.hasPrefix($0) } }.count
            if score > 0, score > (best?.1 ?? 0) { best = (exercise, score) }
        }
        return best?.0
    }

    /// «80 кг × 8 · 3 подхода» для строки подтверждения.
    static func summary(_ draft: VoiceSetDraft) -> String {
        var text = draft.weight.map { "\(Fmt.compact($0)) кг × \(draft.reps)" } ?? "\(draft.reps) повт."
        if draft.count > 1 { text += " · подходов: \(draft.count)" }
        return text
    }
}

extension WorkoutService {
    /// Записывает подтверждённые голосом подходы: заполняет первый невыполненный подход упражнения
    /// и отмечает его выполненным; если свободных нет — добавляет новый. Всё одним сохранением.
    /// Возвращает число записанных подходов.
    @discardableResult
    static func logVoiceSets(_ drafts: [VoiceSetDraft], in workout: Workout, context: ModelContext, now: Date = .now) throws -> Int {
        guard !workout.isFinished else { return 0 }
        let items = workout.orderedExercises
        return try commit(context, action: "log voice sets") {
            var logged = 0
            for draft in drafts {
                guard let key = draft.exercise?.key, let item = items.first(where: { $0.exerciseKey == key }) else { continue }
                for _ in 0..<min(max(draft.count, 1), VoiceWorkoutParser.maxCount) {
                    let set: WorkoutSet
                    if let free = item.orderedSets.first(where: { !$0.isCompleted }) {
                        set = free
                    } else {
                        set = WorkoutSet(setNumber: (item.orderedSets.last?.setNumber ?? 0) + 1)
                        context.insert(set)
                        set.workoutExercise = item
                    }
                    if let weight = draft.weight { set.weight = weight }
                    set.reps = draft.reps
                    set.isCompleted = true
                    set.completedAt = now
                    logged += 1
                }
            }
            return logged
        }
    }
}
