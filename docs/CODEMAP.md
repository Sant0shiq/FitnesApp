# CODEMAP — карта кода (генерируется, не править руками)

Обновить: `python scripts/codemap.py`. Формат: `Файл (строк)` — другие типы в файле; `+X` — extension X.
Всего Swift: 18310 строк. Сборка: XcodeGen (`project.yml`), новые файлы в этих папках подхватываются сами.

## App/
- FitnessAppApp.swift (26)
- RootTabView.swift (97) — AppTab

## Components/
- DaySwitcher.swift (111)
- DeleteConfirmation.swift (34) — +View
- NutritionSummaryCard.swift (88) — NutritionValuesGrid
- PaceBadge.swift (42) — +PaceStatus
- RestTimerBar.swift (64)
- StatTile.swift (86) — ProgressBar, MacroRow
- Theme.swift (37) — CardModifier, +View

## Models/
- AppSchema.swift (80) — SchemaV1, SchemaV2, AppMigrationPlan
- DailyActivity.swift (20)
- Exercise.swift (32)
- Food.swift (61)
- Goals.swift (31)
- Meal.swift (61) — MealIngredient
- MealEntry.swift (78) — MealType
- NutritionValues.swift (21)
- ProgressPhoto.swift (42) — PhotoAngle
- SchemaV1Models.swift (205) — +SchemaV1
- Supplement.swift (85) — SupplementIntake
- UserSettings.swift (34)
- WaistEntry.swift (25)
- WaterEntry.swift (30)
- WeightEntry.swift (21)
- Workout.swift (43)
- WorkoutExercise.swift (59)
- WorkoutPlan.swift (59) — WorkoutPlanExercise
- WorkoutSet.swift (22)

## Services/
- AppDatabase.swift (207)
- BackupArchive.swift (408)
- BackupExport.swift (137)
- BackupImport.swift (117)
- DataStore.swift (89) — SaveErrorPresenter
- DayRange.swift (47)
- ExerciseHistory.swift (111) — ExerciseSession, ExerciseHistorySummary
- ExerciseSeeder.swift (34)
- FoodCatalogExtra.swift (168) — +FoodSeeder
- FoodPhotoRecognizer.swift (152) — PhotoLabel, +CGImagePropertyOrientation
- FoodPortions.swift (112) — PortionPreset
- FoodSeeder.swift (101)
- Formatters.swift (64) — Fmt
- HomeAIService.swift (223) — HomeAIConfig, AIFoodGuess, HomeAIError, HomeAIClient
- MealCopyService.swift (84) — MealRepeatSuggestion
- MealMenuService.swift (186) — MealMenuError, MealDraftIngredient
- NumberParser.swift (22)
- NutritionGoalsService.swift (90) — NutritionGoals
- NutritionHelpers.swift (33) — +NutritionValues, +Food, +Fmt
- NutritionNormCalculator.swift (170) — BodySex, ActivityLevel, BodyGoal, BodyProfile, NutritionNorm
- ProgressPhotoService.swift (105) — ProgressPhotoError
- ProgressSummary.swift (103) — WorkoutPeriodStats, WeekVolume, NutritionPeriodStats
- SetQuickEntry.swift (40) — +WorkoutService
- SettingsService.swift (29)
- StoreBackup.swift (441)
- StoreValidator.swift (167)
- SupplementSeeder.swift (52)
- SupplementService.swift (55)
- WaistAnalytics.swift (76) — WaistPoint
- WaterService.swift (47)
- WeightAnalytics.swift (156) — DailyWeight, TrendPoint, PaceStatus, ChartPeriod
- WorkoutExerciseEditing.swift (142) — WorkoutEditError, +WorkoutService
- WorkoutHistory.swift (92) — SetSnapshot, PreviousResult, ProgressionAdvisor, +Fmt
- WorkoutPrograms.swift (104) — ExerciseDefinition, ProgramExercise, WorkoutProgram
- WorkoutService.swift (166)

## Tests/
- AppDatabaseTests.swift (87)
- BackupArchiveTests.swift (349)
- BackupImportTests.swift (267)
- DataStoreTests.swift (70)
- ExerciseHistoryTests.swift (165)
- FoodCatalogTests.swift (72)
- FoodPhotoRecognizerTests.swift (82)
- FoodPortionsTests.swift (140)
- HomeAIServiceTests.swift (228) — StubURLProtocol
- MealCopyServiceTests.swift (116)
- MealMenuEditTests.swift (120)
- MealMenuServiceTests.swift (168)
- NutritionGoalsServiceTests.swift (93)
- NutritionNormCalculatorTests.swift (75)
- ProgressPhotoServiceTests.swift (137)
- ProgressSummaryTests.swift (149)
- SchemaV2MigrationTests.swift (109)
- SetQuickEntryTests.swift (99)
- StoreBackupTests.swift (317)
- StoreRestoreTests.swift (431) — ForeignRecord
- TestStores.swift (42)
- TrackingPersistenceTests.swift (79)
- WeightSameDayTests.swift (125)
- WorkoutExerciseEditingTests.swift (196)
- WorkoutReliabilityTests.swift (326)
- WorkoutServiceTests.swift (561)

## UITests/
- FitnessNavigationUITests.swift (195)

## ViewModels/
- BackupsViewModel.swift (161)
- DashboardViewModel.swift (43)
- FoodEditorViewModel.swift (111)
- FoodPortionViewModel.swift (104)
- IntakeEditorViewModel.swift (72)
- MealEntryFormViewModel.swift (198)
- NutritionDayViewModel.swift (27)
- RestTimerModel.swift (99)
- SupplementEditorViewModel.swift (57)
- SupplementsTodayViewModel.swift (34)
- WaistEditorViewModel.swift (103)
- WaistViewModel.swift (30)
- WaterDayViewModel.swift (38) — WaterDaySummary
- WeightEditorViewModel.swift (113)
- WeightViewModel.swift (67)
- WorkoutsOverviewViewModel.swift (30)

## Views/Common/
- ComingSoonView.swift (25)
- DatabaseErrorView.swift (42)

## Views/Dashboard/
- DashboardView.swift (318)

## Views/More/
- BackupsView.swift (263) — ExportToFilesPicker
- HomeAISettingsView.swift (90)
- MoreView.swift (78)
- NormQuestionnaireView.swift (138)
- SettingsView.swift (155) — NutritionGoalsView

## Views/Nutrition/
- FoodEditorView.swift (105)
- FoodPhotoView.swift (207) — FoodPhotoRow
- FoodPickerView.swift (200) — PickedFoodPhoto
- FoodPortionView.swift (123)
- MealEntryFormView.swift (158)
- MyMenuView.swift (410) — MealPortionView, MealEditorView, MealIngredientPicker
- NutritionRows.swift (49) — MealEntryRow, FoodRow
- NutritionView.swift (322) — AddFoodRequest, DayNutritionView, RepeatRequest

## Views/Photos/
- PhotosView.swift (368) — PendingImage, PhotoThumbnail, NewPhotoView, PhotoDetailView

## Views/Progress/
- ProgressOverviewView.swift (169)

## Views/Supplements/
- IntakeEditorView.swift (75)
- SupplementHistoryView.swift (90) — IntakeDayGroup, IntakeRow
- SupplementSettingsView.swift (104) — SupplementEditorView
- SupplementsTodayCard.swift (45)
- SupplementsView.swift (183) — IntakeSheetRequest, SupplementTodayRow

## Views/Waist/
- WaistChartView.swift (63)
- WaistEditorView.swift (141)
- WaistView.swift (197)

## Views/Water/
- WaterAmountView.swift (72)
- WaterGoalView.swift (57)
- WaterHistoryView.swift (61)
- WaterView.swift (193) — DayWaterView

## Views/Weight/
- WeightChartView.swift (56)
- WeightEditorView.swift (148)
- WeightView.swift (208)

## Views/Workouts/
- ExerciseHistoryView.swift (161) — ChartPoint, ExerciseHistoryLink
- ExercisePickerView.swift (160) — ExerciseGroup, NewExerciseView
- WorkoutDetailView.swift (83)
- WorkoutSessionView.swift (578) — WorkoutExerciseSection, PreviousResultView, SetHeaderRow, SetRowView
- WorkoutsView.swift (270) — WorkoutRoute, WorkoutHistoryRow

## tools/xtool-probe/
- Package.swift (32)

## tools/xtool-probe/Sources/FormaProbe/
- FormaProbeApp.swift (65) — ProbeCounter, ProbeSample, ProbeRootView
- SwiftDataProbe.swift (39) — ProbeItem, ProbeChild, SwiftDataProbeView
