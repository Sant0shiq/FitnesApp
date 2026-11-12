# CODEMAP — карта кода (генерируется, не править руками)

Обновить: `python scripts/codemap.py`. Формат: `Файл (строк)` — другие типы в файле; `+X` — extension X.
Всего Swift: 9341 строк. Сборка: XcodeGen (`project.yml`), новые файлы в этих папках подхватываются сами.

## App/
- FitnessAppApp.swift (26)
- RootTabView.swift (87) — AppTab

## Components/
- DaySwitcher.swift (111)
- DeleteConfirmation.swift (34) — +View
- NutritionSummaryCard.swift (88) — NutritionValuesGrid
- PaceBadge.swift (42) — +PaceStatus
- RestTimerBar.swift (64)
- StatTile.swift (86) — ProgressBar, MacroRow
- Theme.swift (37) — CardModifier, +View

## Models/
- AppSchema.swift (41) — SchemaV1, AppMigrationPlan
- DailyActivity.swift (20)
- Exercise.swift (30)
- Food.swift (59)
- Goals.swift (31)
- Meal.swift (61) — MealIngredient
- MealEntry.swift (78) — MealType
- NutritionValues.swift (21)
- ProgressPhoto.swift (42) — PhotoAngle
- Supplement.swift (85) — SupplementIntake
- UserSettings.swift (26)
- WaistEntry.swift (25)
- WaterEntry.swift (30)
- WeightEntry.swift (21)
- Workout.swift (43)
- WorkoutExercise.swift (59)
- WorkoutSet.swift (22)

## Services/
- AppDatabase.swift (97)
- DayRange.swift (47)
- ExerciseSeeder.swift (34)
- FoodSeeder.swift (98)
- Formatters.swift (64) — Fmt
- NumberParser.swift (22)
- NutritionHelpers.swift (33) — +NutritionValues, +Food, +Fmt
- SettingsService.swift (18)
- StoreBackup.swift (288)
- SupplementSeeder.swift (52)
- SupplementService.swift (50)
- WaistAnalytics.swift (76) — WaistPoint
- WaterService.swift (43)
- WeightAnalytics.swift (156) — DailyWeight, TrendPoint, PaceStatus, ChartPeriod
- WorkoutHistory.swift (92) — SetSnapshot, PreviousResult, ProgressionAdvisor, +Fmt
- WorkoutPrograms.swift (104) — ExerciseDefinition, ProgramExercise, WorkoutProgram
- WorkoutService.swift (182)

## Tests/
- AppDatabaseTests.swift (80)
- StoreBackupTests.swift (227)
- StoreRestoreTests.swift (230)
- TrackingPersistenceTests.swift (84)
- WorkoutReliabilityTests.swift (332)
- WorkoutServiceTests.swift (568)

## UITests/
- FitnessNavigationUITests.swift (145)

## ViewModels/
- BackupsViewModel.swift (66)
- DashboardViewModel.swift (43)
- FoodEditorViewModel.swift (109)
- FoodPortionViewModel.swift (85)
- IntakeEditorViewModel.swift (70)
- MealEntryFormViewModel.swift (182)
- NutritionDayViewModel.swift (27)
- RestTimerModel.swift (99)
- SupplementEditorViewModel.swift (57)
- SupplementsTodayViewModel.swift (34)
- WaistEditorViewModel.swift (101)
- WaistViewModel.swift (30)
- WaterDayViewModel.swift (38) — WaterDaySummary
- WeightEditorViewModel.swift (80)
- WeightViewModel.swift (67)
- WorkoutsOverviewViewModel.swift (30)

## Views/Common/
- ComingSoonView.swift (25)
- DatabaseErrorView.swift (42)

## Views/Dashboard/
- DashboardView.swift (285)

## Views/More/
- BackupsView.swift (131)
- MoreView.swift (78)

## Views/Nutrition/
- FoodEditorView.swift (104)
- FoodPickerView.swift (162)
- FoodPortionView.swift (118)
- MealEntryFormView.swift (150)
- NutritionRows.swift (49) — MealEntryRow, FoodRow
- NutritionView.swift (242) — AddFoodRequest, DayNutritionView

## Views/Supplements/
- IntakeEditorView.swift (74)
- SupplementHistoryView.swift (90) — IntakeDayGroup, IntakeRow
- SupplementSettingsView.swift (103) — SupplementEditorView
- SupplementsTodayCard.swift (45)
- SupplementsView.swift (183) — IntakeSheetRequest, SupplementTodayRow

## Views/Waist/
- WaistChartView.swift (63)
- WaistEditorView.swift (140)
- WaistView.swift (196)

## Views/Water/
- WaterAmountView.swift (72)
- WaterGoalView.swift (56)
- WaterHistoryView.swift (61)
- WaterView.swift (193) — DayWaterView

## Views/Weight/
- WeightChartView.swift (56)
- WeightEditorView.swift (111)
- WeightView.swift (207)

## Views/Workouts/
- WorkoutDetailView.swift (82)
- WorkoutSessionView.swift (462) — WorkoutExerciseSection, PreviousResultView, SetHeaderRow, SetRowView
- WorkoutsView.swift (252) — WorkoutRoute, WorkoutHistoryRow
