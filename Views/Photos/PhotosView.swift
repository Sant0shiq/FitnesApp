import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Выбранная в галерее картинка, ожидающая подтверждения ракурса и даты.
private struct PendingImage: Identifiable {
    let id = UUID()
    let data: Data
}

/// Экран «Фото прогресса»: сравнение «было/стало», сетка по ракурсам, съёмка камерой (с контуром прошлого фото) и добавление из галереи.
struct PhotosView: View {
    @Query(sort: \ProgressPhoto.date, order: .reverse) private var photos: [ProgressPhoto]

    @State private var angle: PhotoAngle = .front
    @State private var pickerItem: PhotosPickerItem?
    @State private var pendingImage: PendingImage?
    @State private var opened: ProgressPhoto?
    @State private var errorText: String?
    @State private var showCamera = false
    @State private var ghost: UIImage?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    private var anglePhotos: [ProgressPhoto] {
        photos.filter { $0.angle == angle }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Ракурс", selection: $angle) {
                    ForEach(PhotoAngle.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                if let pair = ProgressPhotoService.comparison(in: photos, angle: angle) {
                    comparisonCard(before: pair.before, after: pair.after)
                }

                if anglePhotos.isEmpty {
                    Text("Фото «\(angle.title.lowercased())» пока нет. Снимайте в одном месте и при одном свете — так прогресс виден лучше.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(anglePhotos) { photo in
                            gridCell(photo)
                        }
                    }
                }

                Text("Фото хранятся только на этом iPhone и в ваших резервных копиях. Никуда не отправляются.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .background(MidnightBackground())
        .navigationTitle("Фото")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                HStack {
                    if CameraPicker.isAvailable {
                        Button {
                            openCamera()
                        } label: {
                            Label("Снять камерой", systemImage: "camera")
                        }
                        .accessibilityIdentifier("camera-photo")
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Добавить фото", systemImage: "plus")
                    }
                    .accessibilityIdentifier("add-photo")
                }
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await loadPicked(item) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(ghost: ghost) { data in
                showCamera = false
                pendingImage = PendingImage(data: data)
            } onCancel: {
                showCamera = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $pendingImage) { pending in
            NewPhotoView(imageData: pending.data, initialAngle: angle)
        }
        .navigationDestination(item: $opened) { photo in
            PhotoDetailView(photo: photo)
        }
        .alert("Не удалось сохранить", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    /// Камера с контуром последнего фото выбранного ракурса.
    private func openCamera() {
        ghost = anglePhotos.first.flatMap { ProgressPhotoService.thumbnail(from: $0.imageData, side: 1200) }
        showCamera = true
    }

    private func loadPicked(_ item: PhotosPickerItem) async {
        do {
            let data = try await item.loadTransferable(type: Data.self)
            pickerItem = nil
            if let data {
                pendingImage = PendingImage(data: data)
            } else {
                errorText = "Не удалось загрузить фото из галереи."
            }
        } catch {
            pickerItem = nil
            errorText = "Не удалось загрузить фото из галереи."
        }
    }

    private func comparisonCard(before: ProgressPhoto, after: ProgressPhoto) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Сравнение")
                .font(.headline)
            HStack(alignment: .top, spacing: 12) {
                comparisonSide(before)
                comparisonSide(after)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 16)
    }

    private func comparisonSide(_ photo: ProgressPhoto) -> some View {
        Button {
            opened = photo
        } label: {
            VStack(spacing: 4) {
                PhotoThumbnail(photo: photo, side: 400, fill: false)
                    .frame(maxWidth: .infinity)
                Text(Fmt.shortDate(photo.date))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                if photo.isBaseline {
                    Text("исходное")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func gridCell(_ photo: ProgressPhoto) -> some View {
        Button {
            opened = photo
        } label: {
            VStack(spacing: 4) {
                PhotoThumbnail(photo: photo, side: 300, fill: true)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(alignment: .topTrailing) {
                        if photo.isBaseline {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(Theme.accent)
                                .padding(5)
                                .background(.ultraThinMaterial, in: Circle())
                                .padding(4)
                        }
                    }
                Text(Fmt.shortDate(photo.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("photo-cell")
    }
}

/// Миниатюра: декодируется вне основного потока отрисовки, пока показывается индикатор.
private struct PhotoThumbnail: View {
    let photo: ProgressPhoto
    let side: CGFloat
    var fill: Bool = false

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Color(.tertiarySystemFill)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay { ProgressView() }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .task(id: photo.persistentModelID) {
            image = ProgressPhotoService.thumbnail(from: photo.imageData, side: side)
        }
    }
}

/// Добавление фото: ракурс и дата перед сохранением.
struct NewPhotoView: View {
    let imageData: Data

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var angle: PhotoAngle
    @State private var date = Date.now
    @State private var preview: UIImage?
    @State private var isSaving = false
    @State private var errorText: String?

    init(imageData: Data, initialAngle: PhotoAngle) {
        self.imageData = imageData
        _angle = State(initialValue: initialAngle)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: 300)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }
                }
                Section {
                    Picker("Ракурс", selection: $angle) {
                        ForEach(PhotoAngle.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Дата", selection: $date, in: ...Date.now, displayedComponents: .date)
                }
            }
            .midnightList()
            .navigationTitle("Новое фото")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }
                        .disabled(isSaving)
                }
            }
            .task {
                if preview == nil {
                    preview = UIImage(data: imageData)
                }
            }
            .alert("Не удалось сохранить", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        do {
            try ProgressPhotoService.add(imageData: imageData, angle: angle, date: date, in: context)
            dismiss()
        } catch let error as ProgressPhotoError {
            errorText = error.errorDescription
            isSaving = false
        } catch {
            errorText = "Фото не сохранено. Попробуйте ещё раз."
            isSaving = false
        }
    }
}

/// Просмотр фото: исходное/удаление.
struct PhotoDetailView: View {
    let photo: ProgressPhoto

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var image: UIImage?
    @State private var confirmDelete = false
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 240)
                }
                VStack(spacing: 2) {
                    Text(Fmt.longDay(photo.date).capitalized)
                        .font(.headline)
                    Text(photo.angle.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if photo.isBaseline {
                    Label("Исходное фото", systemImage: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
        .navigationTitle(photo.angle.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if !photo.isBaseline {
                        Button {
                            makeBaseline()
                        } label: {
                            Label("Сделать исходным", systemImage: "star")
                        }
                        .accessibilityIdentifier("set-baseline")
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                    .accessibilityIdentifier("delete-photo")
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .task(id: photo.persistentModelID) {
            image = UIImage(data: photo.imageData)
        }
        .confirmationDialog("Удалить фото?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { deletePhoto() }
        } message: {
            Text("Фото будет удалено с iPhone. В уже сделанных резервных копиях оно останется.")
        }
        .alert("Не удалось сохранить", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func makeBaseline() {
        do {
            try ProgressPhotoService.setBaseline(photo, in: context)
        } catch {
            errorText = "Не удалось отметить фото как исходное. Попробуйте ещё раз."
        }
    }

    private func deletePhoto() {
        do {
            try ProgressPhotoService.delete(photo, in: context)
            dismiss()
        } catch {
            errorText = "Не удалось удалить фото. Попробуйте ещё раз."
        }
    }
}
