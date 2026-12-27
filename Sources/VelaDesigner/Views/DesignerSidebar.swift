import AppKit
import SwiftUI
import VelaCore

struct DesignerSidebar: View {
    @ObservedObject var model: DesignerModel
    @Binding var category: DesignerCategory

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Filter design fields", text: $model.fieldFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !model.fieldFilter.isEmpty {
                    Button {
                        model.fieldFilter = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .padding(12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(DesignerCategory.allCases) { item in
                        Button {
                            category = item
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: item.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(width: 17)
                                Text(item.title)
                                    .font(.system(size: 12.5, weight: category == item ? .semibold : .regular))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if let count = fieldCount(for: item) {
                                    Text("\(count)")
                                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .foregroundStyle(category == item ? Color.white : Color.primary)
                            .padding(.horizontal, 9)
                            .frame(height: 31)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(category == item ? Color.accentColor : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
            }

            VStack(alignment: .leading, spacing: 5) {
                Label("Real-renderer preview", systemImage: "eye")
                    .font(.system(size: 11, weight: .semibold))
                Text("The preview uses the same LauncherPanelView and design values as Vela.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.025))
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func fieldCount(for category: DesignerCategory) -> Int? {
        guard category.designRoot != nil else { return nil }
        return category.fields(in: model.designFields).count
    }
}
