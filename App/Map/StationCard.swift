import SwiftUI

struct StationCard: View {
    @Bindable var model: AppModel
    let station: Station
    let onDirections: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let draft = model.draft {
                editor(draft)
            } else {
                summary
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Theme.glass), in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            header(kind: station.kind, title: station.title)
            Text(station.subtitle)
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
        }
        HStack(spacing: 7) {
            Button("Chỉ đường", action: onDirections)
                .buttonStyle(PillButtonStyle(look: .main))
            Button("Sửa", action: model.startEditing)
                .buttonStyle(PillButtonStyle())
                .frame(maxWidth: 120)
        }
    }

    private func header(kind: StationKind, title: String) -> some View {
        HStack(spacing: 9) {
            KindBadge(kind: kind)
            Text(title)
                .font(.system(size: 16.5, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private func editor(_ draft: Station) -> some View {
        header(kind: draft.kind, title: draft.title)
        field("Tên", text: draftBinding(\.name))
        field("Ghi chú", example: "Ví dụ: quán nước mía 7k/h", text: draftBinding(\.note))
        HStack(spacing: 6) {
            ForEach(StationKind.allCases, id: \.self) { kind in
                kindButton(kind, selected: draft.kind == kind)
            }
        }
        HStack(spacing: 7) {
            Button("Xong", action: model.finishEditing)
                .buttonStyle(PillButtonStyle(look: .main))
            Button("Xóa trạm", action: model.removeSelected)
                .buttonStyle(PillButtonStyle(look: .danger))
                .frame(maxWidth: 130)
        }
    }

    private func field(_ label: String, example: String = "", text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(Theme.sub)
                .frame(width: 52, alignment: .leading)
                .accessibilityHidden(true)
            TextField(label, text: text, prompt: Text(example).foregroundStyle(Theme.sub.opacity(0.7)))
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink)
                .submitLabel(.done)
                .accessibilityLabel(label)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Theme.background, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(Theme.line) }
    }

    private func kindButton(_ kind: StationKind, selected: Bool) -> some View {
        Button {
            model.draft?.kind = kind
        } label: {
            VStack(spacing: 2) {
                Image(kind.iconName)
                    .resizable()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(Color(hex: kind.colors.main))
                    .accessibilityHidden(true)
                Text(kind.label)
                    .font(.system(size: 14))
                    .foregroundStyle(selected ? Theme.ink : Theme.sub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.white.opacity(selected ? 0.14 : 0.07), in: .rect(cornerRadius: 16))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 16).stroke(Color(hex: kind.colors.main), lineWidth: 1.5)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func draftBinding(_ path: WritableKeyPath<Station, String>) -> Binding<String> {
        Binding {
            model.draft?[keyPath: path] ?? ""
        } set: {
            model.draft?[keyPath: path] = $0
        }
    }
}
