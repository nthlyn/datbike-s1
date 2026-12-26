import PhotosUI
import SwiftUI

/// Chi tiết một chuyến: bản đồ, số đo, ảnh và ghi chú.
struct TripDetail: View {
    let log: TripLog
    let trip: Trip
    let onClose: () -> Void

    @State private var points: [GeoPoint] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var isAddingPhotos = false
    @State private var openPhoto: OpenPhoto?
    @FocusState private var typing: Bool

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                TripMap(points: points)
                    .clipShape(.rect(bottomLeadingRadius: 26, bottomTrailingRadius: 26))
                    .ignoresSafeArea(edges: .top)
                    // Đang gõ thì thu bản đồ lại, nhường chỗ cho ô chữ.
                    .frame(height: screen.size.height * (typing ? 0.14 : 0.42))
                    .overlay(alignment: .top) { buttons.padding(.top, 4) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        heading
                        figures
                        numbers
                        memories
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(swipeBack)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .animation(.smooth(duration: 0.25), value: typing)
        .task(id: trip.id) {
            let storage = log.storage, id = trip.id
            let track = await Task.detached { storage.track(of: id).map(\.point) }.value
            // Chuyến mẫu không có file đường đi, chỉ có hình đã bỏ bớt điểm.
            points = track.isEmpty ? trip.outline : track
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await add(items) }
        }
        .fullScreenCover(item: $openPhoto) { photo in
            PhotoViewer(url: log.storage.photo(photo.name)) {
                log.removePhoto(photo.name, from: trip.id)
            }
        }
    }

    // MARK: Bản đồ

    private var buttons: some View {
        HStack {
            roundButton("chevron.left", label: "Quay lại", color: Theme.ink, action: onClose)
            Spacer()
            roundButton("trash", label: "Xóa chuyến", color: Theme.danger) {
                typing = false
                onClose()
                log.remove(trip.id)
            }
        }
        .padding(.horizontal, 13)
    }

    private func roundButton(
        _ icon: String, label: String, color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .glassEffect(.regular.tint(Theme.glass).interactive(), in: .circle)
                .padding(3)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Vuốt sang phải để quay lại, như các app khác.
    private var swipeBack: some Gesture {
        DragGesture(minimumDistance: 20).onEnded { value in
            let move = value.translation
            if move.width > 80, abs(move.height) < move.width * 0.6 { onClose() }
        }
    }

    // MARK: Số đo

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                TextField(
                    "Tên chuyến", text: text(\.name),
                    prompt: Text(Wording.usualTripTitle(trip)).foregroundStyle(Theme.ink))
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .submitLabel(.done)
                    .focused($typing)
                    .accessibilityLabel("Tên chuyến")
                Image(systemName: "pencil")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.sub)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 36)
            Text("\(Wording.tripDay(trip)) · \(Wording.clock(trip.start)) đến \(Wording.clock(trip.end ?? trip.start))")
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
            if trip.id == log.sample?.id {
                Text("Chuyến mẫu của xe demo")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.warning)
            }
        }
    }

    private var figures: some View {
        HStack(alignment: .top) {
            figure(Wording.kilometers(trip.kilometers), "quãng đường")
            figure(Wording.speed(trip.averageSpeed), "trung bình")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.ink)
            Text(label).font(.system(size: 14)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var numbers: some View {
        VStack(spacing: 0) {
            row("Thời gian chạy", trip.hours > 0 ? Wording.hours(trip.hours) : "Không rõ")
            CardSeparator()
            row("Nhanh nhất", "\(Int(trip.topSpeed.rounded())) km/h")
            if let start = trip.startPercent {
                CardSeparator()
                // Chưa nối xe thì pin lúc tới là số app ước tính.
                let about = trip.endOdometer == nil ? "khoảng " : ""
                row("Pin", trip.endPercent.map { "\(start)% còn \(about)\($0)%" } ?? "\(start)% lúc đi")
            }
            if let from = trip.startOdometer, let to = trip.endOdometer {
                CardSeparator()
                row("Đồng hồ xe", "\(Wording.number(Int(from))) đến \(Wording.number(Int(to)))")
                CardSeparator()
                row("Xe báo so với GPS", Wording.odometerGap(to - from, gps: trip.kilometers))
            }
        }
        .card()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(Theme.sub)
            Spacer(minLength: 0)
            Text(value).fontWeight(.semibold).foregroundStyle(Theme.ink)
        }
        .font(.system(size: 15))
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }

    // MARK: Kỷ niệm

    private var memories: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Kỷ niệm")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if isAddingPhotos { ProgressView().controlSize(.small).tint(Theme.sub) }
                if typing {
                    Button { typing = false } label: { Self.link("Xong") }.buttonStyle(.plain)
                } else {
                    PhotosPicker(selection: $picked, maxSelectionCount: 20, matching: .images) { Self.link("Thêm ảnh") }
                        .buttonStyle(.plain)
                        .disabled(isAddingPhotos)
                }
            }
            if !trip.photos.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(Array(trip.photos.enumerated()), id: \.element) { index, name in
                        Button { openPhoto = OpenPhoto(name: name) } label: {
                            PhotoTile(url: log.storage.photo(name))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ảnh \(index + 1)")
                    }
                }
            }
            TextField(
                "Ghi chú", text: text(\.note),
                prompt: Text("Ghi chú của chuyến này").foregroundStyle(Theme.sub.opacity(0.8)), axis: .vertical)
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink)
                .focused($typing)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Theme.background, in: .rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).stroke(Theme.line) }
                .accessibilityLabel("Ghi chú")
        }
        .padding(.top, 2)
        .padding(.bottom, 8)
        .card()
    }

    /// PhotosPicker dựng nhãn ngoài luồng chính, nên phần này không được gắn với luồng chính.
    nonisolated private static func link(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(Theme.accent)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }

    /// Gõ tới đâu lưu tới đó.
    private func text(_ path: WritableKeyPath<Trip, String>) -> Binding<String> {
        Binding {
            trip[keyPath: path]
        } set: { value in
            guard var latest = log.trip(trip.id) else { return }
            latest[keyPath: path] = value
            log.update(latest)
        }
    }

    private func add(_ items: [PhotosPickerItem]) async {
        isAddingPhotos = true
        defer { isAddingPhotos = false }
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                log.say(Toast(text: "Có ảnh không thêm được"))
                continue
            }
            await log.addPhoto(data, to: trip.id)
        }
    }
}

private struct OpenPhoto: Identifiable {
    let name: String
    var id: String { name }
}

private struct PhotoTile: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        Color.white.opacity(0.07)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .clipShape(.rect(cornerRadius: 16))
            .contentShape(.rect(cornerRadius: 16))
            .task {
                let url = url
                image = await Task.detached { Photo.load(url, longestSide: 500) }.value
            }
    }
}

private struct PhotoViewer: View {
    let url: URL
    let onDelete: () -> Void

    @State private var image: UIImage?
    @State private var isAsking = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Ảnh")
            }
            HStack {
                button("xmark", label: "Đóng ảnh", color: Theme.ink) { dismiss() }
                Spacer()
                button("trash", label: "Xóa ảnh", color: Theme.danger) { isAsking = true }
                    .confirmationDialog("Xóa ảnh này khỏi chuyến?", isPresented: $isAsking, titleVisibility: .visible) {
                        Button("Xóa ảnh", role: .destructive) {
                            dismiss()
                            onDelete()
                        }
                        Button("Thôi", role: .cancel) {}
                    }
            }
            .padding(.horizontal, 10)
        }
        .preferredColorScheme(.dark)
        .task {
            let url = url
            image = await Task.detached { Photo.load(url, longestSide: 2048) }.value
        }
    }

    private func button(_ icon: String, label: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
