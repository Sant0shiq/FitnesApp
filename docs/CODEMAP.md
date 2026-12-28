# CODEMAP — карта кода (генерируется, не править руками)

Обновить: `python scripts/codemap.py`. Формат: `Файл (строк)` — другие типы в файле; `+X` — extension X.
Всего Swift: 38797 строк. Сборка: XcodeGen (`project.yml`), новые файлы в этих папках подхватываются сами.

## App/
- FitnessAppApp.swift (33)
- RootTabView.swift (128) — AppTab

## Components/
- DayRing.swift (85) — DayRingMath
- DaySwitcher.swift (111)
- DeleteConfirmation.swift (34) — +View
- NutritionSummaryCard.swift (88) — NutritionValuesGrid
- PaceBadge.swift (42) — +PaceStatus
- RestTimerBar.swift (64)
- StatTile.swift (86) — ProgressBar, MacroRow
- Theme.swift (223) — MidnightBackground, GlassBackground, CardModifier, FormaPrimaryButtonStyle, FormaGlassButtonStyle, +ButtonStyle, AppAppearance, FormaColorScheme, +View

## Models/
- AppSchema.swift (149) — SchemaV1, SchemaV2, SchemaV3, SchemaV4, AppMigrationPlan
- DailyActivity.swift (20)
- Exercise.swift (32)
- Food.swift (61)
- Goals.swift (31)
- Meal.swift (61) — MealIngredient
- MealEntry.swift (78) — MealType
- NutritionValues.swift (21)
- Pantry.swift (36) — PantryItem, ShoppingItem
- ProgressPhoto.swift (42) — PhotoAngle
- Recovery.swift (79) — SleepEntry, MoodCheckIn, TrainingLimitation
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
- AICoach.swift (296) — AIProvider, AICoachConfig, CoachMessage, AICoachError, AICoachClient, CoachSummaryInput, CoachSummary
- ActivityWeek.swift (51) — ActivityDayStat
- AppDatabase.swift (213)
- AppShortcuts.swift (184) — ShortcutError, ShortcutTexts, AddWaterIntent, LogWeightIntent, CaloriesLeftIntent, OpenVoiceAssistantIntent, VoiceAssistantLauncher, FormaShortcuts
- BackupArchive.swift (408)
- BackupExport.swift (137)
- BackupImport.swift (117)
- BodyFatEstimator.swift (53)
- DailyReminders.swift (100)
- DataCleanup.swift (240)
- DataStore.swift (89) — SaveErrorPresenter
- DayRange.swift (47)
- DayTimeline.swift (91) — TimelineItem
- ExerciseHistory.swift (111) — ExerciseSession, ExerciseHistorySummary
- ExerciseSeeder.swift (34)
- ExerciseTechnique.swift (79) — MuscleGroupMap, TechniqueContent, TechniqueGuide
- ExerciseTechniqueCatalog.swift (115) — +ExerciseTechnique
- FoodCatalog2026.swift (405) — +FoodSeeder
- FoodCatalogExtra.swift (168) — +FoodSeeder
- FoodCatalogMore.swift (391) — +FoodSeeder
- FoodPhotoRecognizer.swift (171) — PhotoLabel, +CGImagePropertyOrientation
- FoodPortions.swift (173) — PortionPreset
- FoodSeeder.swift (103)
- Formatters.swift (71) — Fmt
- HandPortions.swift (77) — HandPortion, HandAmount
- HealthSync.swift (260) — HealthDayTotals, HealthVitals, HealthDataSource, HealthSyncError, HealthKitSource, HealthMath
- HeroAvatars.swift (126) — Hero, HeroFrame, HeroGlow, HeroChoice
- HomeAIService.swift (223) — HomeAIConfig, AIFoodGuess, HomeAIError, HomeAIClient
- HunterAlerts.swift (115)
- HunterAvatar.swift (107) — AvatarStyle
- HunterInputBuilder.swift (88)
- HunterSettings.swift (92)
- HunterSystem.swift (461) — HunterDayInput, HunterConfig, HunterQuestKind, HunterQuest, HunterRank, HunterEvent, HunterAchievement, HunterStats, HunterProfile
- HunterUrgent.swift (178) — UrgentTask, UrgentSlot
- HunterWeekly.swift (180) — HunterSideQuest, HunterBoss, HunterWeek
- KeychainStore.swift (48)
- Leaderboard.swift (334) — CompetitorProfile, NicknameRule, LeaderboardScore, LeaderboardEntry, LeaderboardPage, LeaderboardScope, LeaderboardPeriod, LeaderboardError, LeaderboardConfig, CompetitorStore, LeaderboardClient, CountryList, LeaderboardSync
- MealCopyService.swift (85) — MealRepeatSuggestion
- MealMenuService.swift (188) — MealMenuError, MealDraftIngredient
- NormAdjustmentAdvisor.swift (114) — NormSuggestion
- NotificationRouter.swift (34)
- NumberParser.swift (22)
- NutritionGoalsService.swift (90) — NutritionGoals
- NutritionHelpers.swift (33) — +NutritionValues, +Food, +Fmt
- NutritionNormCalculator.swift (170) — BodySex, ActivityLevel, BodyGoal, BodyProfile, NutritionNorm
- OpenFoodFacts.swift (154) — Barcode, BarcodeProduct, OpenFoodFactsParser, OpenFoodFactsClient
- PantryConsumption.swift (53)
- PenaltyAlarm.swift (103) — PenaltyAlarmMetadata
- PhoneWatchBridge.swift (65)
- ProgramBuilder.swift (172) — TrainingExperience, BuiltWorkout, +ProgramExercise, BuiltProgram
- ProgressInsights.swift (126) — ProgressInsight, ProgressInsightInput
- ProgressPhotoService.swift (105) — ProgressPhotoError
- ProgressReport.swift (181) — ReportWorkoutRow, ReportDayRow, ProgressReportInput, ProgressReportContent
- ProgressReportRenderer.swift (132)
- ProgressStreak.swift (89)
- ProgressSummary.swift (103) — WorkoutPeriodStats, WeekVolume, NutritionPeriodStats
- ProteinReminder.swift (101)
- RecipeCatalog.swift (227) — Recipe, RecipeCalorieRange
- RecipeShopping.swift (73) — RecipeGroceries
- RecoveryLog.swift (114)
- RestLiveActivity.swift (34)
- SetQuickEntry.swift (40) — +WorkoutService
- SettingsService.swift (29)
- ShoppingPlanner.swift (146) — MenuSelection, ShoppingNeed, ShoppingError
- SpeechRecognizer.swift (87)
- StoreBackup.swift (480)
- StoreValidator.swift (167)
- StrengthProgress.swift (114) — StrengthPoint, StrengthRow
- SupplementBarcode.swift (94)
- SupplementCatalog.swift (121)
- SupplementSeeder.swift (138) — +Supplement
- SupplementService.swift (103)
- TrainingFuel.swift (139) — FuelState, FuelCheck
- TrainingLimits.swift (55) — LimitationArea
- VoiceAssistantParser.swift (189) — VoiceCommand
- VoiceFoodParser.swift (223) — VoiceFoodRef, VoiceFoodItem
- VoiceWorkoutParser.swift (243) — VoiceExerciseRef, VoiceSetDraft, +WorkoutService
- WaistAnalytics.swift (76) — WaistPoint
- WatchCommandHandler.swift (98)
- WaterService.swift (47)
- WeekSummary.swift (130) — WeekDayStat
- WeeklyMenuPlanner.swift (279) — PlannedMeal, WeeklyMenu, BatchCooking
- WeightAnalytics.swift (156) — DailyWeight, TrendPoint, PaceStatus, ChartPeriod
- WeightReminder.swift (76)
- WidgetBridge.swift (42)
- WorkoutExerciseEditing.swift (142) — WorkoutEditError, +WorkoutService
- WorkoutHistory.swift (156) — SetSnapshot, PreviousResult, ProgressionAdvisor, +Fmt
- WorkoutPlanService.swift (155) — WorkoutPlanError, +WorkoutPrograms
- WorkoutPrograms.swift (104) — ExerciseDefinition, ProgramExercise, WorkoutProgram
- WorkoutService.swift (206)
- YogaFlows.swift (94) — YogaPose, YogaFlow, YogaStep

## Shared/
- RestActivityAttributes.swift (17)
- WatchMessages.swift (69) — WatchSnapshot, WatchSetDraft, WatchRequest, WatchReply, WatchWire
- WidgetSnapshot.swift (69)

## Tests/
- AICoachTests.swift (155)
- ActivityWeekTests.swift (63)
- AppAppearanceTests.swift (26)
- AppDatabaseTests.swift (94)
- BackupArchiveTests.swift (349)
- BackupImportTests.swift (267)
- BodyFatEstimatorTests.swift (42)
- DailyRemindersTests.swift (31)
- DataCleanupTests.swift (197)
- DataStoreTests.swift (70)
- DayRingMathTests.swift (32)
- DayTimelineTests.swift (68)
- ExerciseHistoryTests.swift (165)
- ExerciseTechniqueTests.swift (75)
- FoodCatalogTests.swift (80)
- FoodPhotoRecognizerTests.swift (83)
- FoodPortionsTests.swift (187)
- HandPortionsTests.swift (49)
- HealthSyncTests.swift (135)
- HeroAvatarsTests.swift (62)
- HomeAIServiceTests.swift (228) — StubURLProtocol
- HunterAvatarTests.swift (36)
- HunterSystemTests.swift (234)
- HunterUrgentTests.swift (145)
- LeaderboardTests.swift (126)
- MealCopyServiceTests.swift (116)
- MealMenuEditTests.swift (120)
- MealMenuServiceTests.swift (168)
- NormAdjustmentAdvisorTests.swift (81)
- NutritionGoalsServiceTests.swift (93)
- NutritionNormCalculatorTests.swift (75)
- OpenFoodFactsTests.swift (104)
- PantryConsumptionTests.swift (83)
- PenaltyAlarmTests.swift (26)
- ProgressPhotoServiceTests.swift (137)
- ProgressReportTests.swift (99)
- ProgressStreakTests.swift (118)
- ProgressSummaryTests.swift (149)
- ProgressionTipTests.swift (61)
- ProteinReminderTests.swift (41)
- RecipeCatalogTests.swift (62)
- RecoveryLogTests.swift (80)
- RestActivityTests.swift (24)
- SchemaV2MigrationTests.swift (109)
- SchemaV3MigrationTests.swift (69)
- SchemaV4MigrationTests.swift (104)
- SetQuickEntryTests.swift (99)
- ShoppingPlannerTests.swift (102)
- ShortcutTextsTests.swift (22)
- StoreBackupTests.swift (317)
- StoreRestoreTests.swift (431) — ForeignRecord
- StrengthProgressTests.swift (66)
- SupplementBarcodeTests.swift (67)
- SupplementCatalogTests.swift (115)
- TestStores.swift (42)
- TrackingPersistenceTests.swift (79)
- TrainingLimitsTests.swift (65)
- TrainingPlanBuilderTests.swift (153)
- VoiceAssistantParserTests.swift (115)
- VoiceFoodParserTests.swift (54)
- VoiceWorkoutParserTests.swift (122)
- WatchCommandHandlerTests.swift (95)
- WeekSummaryTests.swift (72)
- WeeklyMenuPlannerTests.swift (164)
- WeightSameDayTests.swift (125)
- WidgetSnapshotTests.swift (59)
- WorkoutExerciseEditingTests.swift (196)
- WorkoutPlanServiceTests.swift (179)
- WorkoutReliabilityTests.swift (326)
- WorkoutServiceTests.swift (561)
- YogaFlowsTests.swift (35)

## UITests/
- FitnessNavigationUITests.swift (323)

## ViewModels/
- BackupsViewModel.swift (161)
- DashboardViewModel.swift (40)
- FoodEditorViewModel.swift (133)
- FoodPortionViewModel.swift (117)
- IntakeEditorViewModel.swift (72)
- MealEntryFormViewModel.swift (199)
- NutritionDayViewModel.swift (27)
- RestTimerModel.swift (106)
- SupplementEditorViewModel.swift (57)
- SupplementsTodayViewModel.swift (34)
- WaistEditorViewModel.swift (103)
- WaistViewModel.swift (30)
- WaterDayViewModel.swift (38) — WaterDaySummary
- WeightEditorViewModel.swift (113)
- WeightViewModel.swift (67)
- WorkoutsOverviewViewModel.swift (32)

## Views/Coach/
- CoachChatView.swift (287) — CoachSettingsView

## Views/Common/
- ComingSoonView.swift (25)
- DatabaseErrorView.swift (42)
- ShareSheet.swift (20) — SharedFile

## Views/Dashboard/
- DashboardBlocks.swift (203) — KcalGauge, NutritionOverview, ActivityWeekCard
- DashboardView.swift (423) — FoodPickerRequest, DashboardDayContent
- VoiceAssistantView.swift (282)

## Views/More/
- BackupsView.swift (264) — ExportToFilesPicker
- DailyRemindersView.swift (139)
- DataCleanupView.swift (217)
- HealthSettingsView.swift (135)
- HomeAISettingsView.swift (91)
- MoreView.swift (109)
- NormQuestionnaireView.swift (139)
- SettingsView.swift (234) — NutritionGoalsView
- WeightReminderView.swift (68)

## Views/Nutrition/
- BarcodeScanView.swift (171) — BarcodeDraft, BarcodeScannerView
- FoodEditorView.swift (130)
- FoodPhotoView.swift (208) — FoodPhotoRow
- FoodPickerView.swift (219) — PickedFoodPhoto
- FoodPortionView.swift (142)
- MealEntryFormView.swift (159)
- MyMenuView.swift (414) — MealPortionView, MealEditorView, MealIngredientPicker
- NutritionRows.swift (49) — MealEntryRow, FoodRow
- NutritionView.swift (323) — AddFoodRequest, DayNutritionView, RepeatRequest
- RecipesView.swift (221) — RecipeRow, RecipeDetailView
- VoiceFoodView.swift (169)

## Views/Photos/
- CameraPicker.swift (54)
- PhotosView.swift (397) — PendingImage, PhotoThumbnail, NewPhotoView, PhotoDetailView

## Views/Progress/
- BodyFatView.swift (116)
- ProgressOverviewView.swift (301)
- StreakSection.swift (89)
- StrengthSection.swift (77)
- WeekSummarySection.swift (112)

## Views/Recovery/
- LimitationsView.swift (116) — LimitationEditor
- RecoveryView.swift (219)

## Views/Shopping/
- ShoppingView.swift (374) — AmountEditorRequest, AmountEditorView, WeekMenuPlanView
- WeeklyMenuView.swift (377) — MenuPantryCheckView, RecipePickSheet, +String

## Views/Supplements/
- IntakeEditorView.swift (76)
- SupplementBarcodeSection.swift (144) — SupplementBarcodeScanView
- SupplementCatalogView.swift (208) — SupplementSuggestionRow, CustomSupplementView
- SupplementEditorView.swift (75)
- SupplementHistoryView.swift (91) — IntakeDayGroup, IntakeRow
- SupplementsTodayCard.swift (45)
- SupplementsView.swift (242) — IntakeSheetRequest, SupplementsTodaySections, SupplementTodayRow

## Views/System/
- HeroAvatarViews.swift (163) — HeroPortraitView, HeroPickerView
- HunterAvatarView.swift (208) — +Color, Triangle, Torso, HunterAvatarEditor
- HunterSystemView.swift (589) — HunterTheme, HunterProfileReader, HunterCard, RankBadge
- LeaderboardView.swift (323) — LeaderboardContent, LeaderboardRow, CompetitorEditor

## Views/Waist/
- WaistChartView.swift (63)
- WaistEditorView.swift (142)
- WaistView.swift (198)

## Views/Water/
- WaterAmountView.swift (73)
- WaterGoalView.swift (58)
- WaterHistoryView.swift (62)
- WaterView.swift (194) — DayWaterView

## Views/Weight/
- NormHintSection.swift (80)
- WeightChartView.swift (56)
- WeightEditorView.swift (149)
- WeightView.swift (211)

## Views/Workouts/
- ExerciseHistoryView.swift (162) — ChartPoint, ExerciseHistoryLink
- ExercisePickerView.swift (162) — ExerciseGroup, NewExerciseView
- ExerciseTechniqueView.swift (203) — MuscleLegendRow, ExerciseTechniqueLink, SourcesView, SourceRow
- PlanEditorView.swift (185) — PlanExerciseRow
- ProgramBuilderView.swift (127)
- VoiceWorkoutView.swift (198)
- WorkoutDetailView.swift (84)
- WorkoutSessionView.swift (676) — WorkoutExerciseSection, PreviousResultView, SetHeaderRow, SetRowView
- WorkoutsView.swift (380) — WorkoutRoute, WorkoutHistoryRow
- YogaViews.swift (132) — YogaListView, YogaSessionView

## WatchApp/
- FormaWatchApp.swift (17)
- WatchHomeView.swift (107)
- WatchSession.swift (98)

## Widget/
- FormaWidget.swift (259) — FormaWidgetBundle, TodayEntry, TodayProvider, TodayWidget, WidgetColors, TodayWidgetView, +WidgetSnapshot, RestLiveActivityWidget, RestLockScreenView

## tools/xtool-probe/
- Package.swift (32)

## tools/xtool-probe/Sources/FormaProbe/
- FormaProbeApp.swift (65) — ProbeCounter, ProbeSample, ProbeRootView
- SwiftDataProbe.swift (39) — ProbeItem, ProbeChild, SwiftDataProbeView
