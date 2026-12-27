import AppKit
import SwiftUI
import VelaCore

struct DesignerSidebar: View {
    @ObservedObject var model: DesignerModel
    @Binding var category: DesignerCategory
    @Binding var showModifiedOnly: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 8) {
                searchField
                modifiedOnlyToggle
            }
            .padding(12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    sectionHeader("Configuration")
                    ForEach(DesignerCategory.configurationCategories) { item in
                        sidebarRow(
                            for: item,
                            title: item.title,
                            symbol: item.symbol,
                            fieldCount: nil,
                            modifiedCount: 0
                        )
                    }

                    sectionHeader("Design")
                    ForEach(model.designSections) { section in
                        let item = DesignerCategory(section: section)
                        sidebarRow(
                            for: item,
                            title: section.title,
                            symbol: section.symbol,
                            fieldCount: LauncherDesignEditing.fields(in: section).count,
                            modifiedCount: model.modifiedFieldCount(in: section)
                        )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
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

    private var searchField: some View {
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
    }

    private var modifiedOnlyToggle: some View {
        Button {
            showModifiedOnly.toggle()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: showModifiedOnly
                    ? "line.3.horizontal.decrease.circle.fill"
                    : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 11.5, weight: .medium))
                Text("Modified only")
                    .font(.system(size: 11.5, weight: showModifiedOnly ? .semibold : .regular))
                Spacer(minLength: 4)
                if model.modifiedDesignFieldCount > 0 {
                    Text("\(model.modifiedDesignFieldCount)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(showModifiedOnly ? Color.white : Color.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(
                                showModifiedOnly ? Color.accentColor : Color.orange.opacity(0.16)
                            )
                        )
                }
            }
            .foregroundStyle(showModifiedOnly ? Color.accentColor : Color.primary)
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        showModifiedOnly
                            ? Color.accentColor.opacity(0.13)
                            : Color.primary.opacity(0.045)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Show only design fields that differ from Vela's defaults")
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 9)
            .padding(.top, 10)
            .padding(.bottom, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sidebarRow(
        for item: DesignerCategory,
        title: String,
        symbol: String,
        fieldCount: Int?,
        modifiedCount: Int
    ) -> some View {
        let isDesignCategory = item.section(in: model.designSections) != nil
        let isSelected = category == item && (isDesignCategory || !showModifiedOnly)
        return Button {
            category = item
            if !isDesignCategory {
                showModifiedOnly = false
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 17)
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if modifiedCount > 0 {
                    Text("\(modifiedCount)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(isSelected ? Color.white : Color.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(
                                isSelected ? Color.white.opacity(0.22) : Color.orange.opacity(0.16)
                            )
                        )
                        .help(
                            "\(modifiedCount) modified field\(modifiedCount == 1 ? "" : "s")"
                        )
                }
                if let fieldCount {
                    Text("\(fieldCount)")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundStyle(
                            isSelected ? Color.white.opacity(0.75) : Color.secondary.opacity(0.7)
                        )
                }
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 9)
            .frame(height: 31)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
