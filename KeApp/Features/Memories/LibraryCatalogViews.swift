import SwiftUI

private extension LibraryFile {
    var icon: String {
        switch self {
        case .medicine: "pills"
        case .health: "heart.text.square"
        case .promises: "bookmark"
        case .likes: "heart"
        case .shifts: "clock"
        case .dates: "calendar"
        }
    }
}

private extension LibrarySubject {
    var icon: String {
        switch self {
        case .health: "heart"
        case .daily: "cup.and.saucer"
        case .together: "link"
        case .story: "text.book.closed"
        case .taste: "leaf"
        case .unfiled: "tray"
        }
    }
}

private let mainLayers: [LibraryLayer] = [.fixed, .state, .event]
private let mainSubjects = LibrarySubject.allCases.filter { $0 != .unfiled }

struct LibraryCatalog: View {
    @EnvironmentObject private var library: MemoryLibraryStore
    @EnvironmentObject private var theme: Theme
    @State private var selected: LibraryLayer = .state

    private var rows: [LibraryCard] { library.display.active }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink(value: LibraryRoute.results(nil, nil, nil)) {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                        Text("搜索全部记忆").font(.callout)
                        Spacer()
                        Text("\(rows.count) 条").monospacedDigit().font(.subheadline)
                    }
                    .foregroundStyle(theme.libraryMuted).padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(theme.pageAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }.accessibilityIdentifier("library-all")
                Text("常用").font(ImpressionStyle.heading).padding(.top, 20).padding(.bottom, 4)
                ForEach([LibraryFile.medicine, .health, .promises], id: \.self) { file in
                    NavigationLink(value: LibraryRoute.results(nil, nil, file)) {
                        line(file.rawValue, file.icon, rows.filter { $0.files.contains(file) }.count)
                    }
                    Divider()
                }
                HStack(spacing: 8) {
                    ForEach([LibraryFile.likes, .shifts, .dates], id: \.self) { file in
                        NavigationLink(value: LibraryRoute.results(nil, nil, file)) {
                            Label(file.rawValue, systemImage: file.icon)
                                .font(.subheadline).foregroundStyle(theme.libraryInk)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                    }
                }.padding(.top, 4)
                HStack {
                    Text("分层目录").font(ImpressionStyle.heading)
                    Spacer()
                    NavigationLink(value: LibraryRoute.grid) {
                        Label("看总表", systemImage: "tablecells").font(.subheadline)
                            .frame(minHeight: 44).foregroundStyle(theme.libraryInk)
                    }
                }.padding(.top, 8)
                HStack(spacing: 8) {
                    ForEach(mainLayers, id: \.self) { layer in
                        let chosen = selected == layer
                        Button {
                            selected = layer
                        } label: {
                            HStack(spacing: 4) {
                                Text(layer.rawValue).font(.callout.weight(.medium))
                                Text("\(rows.filter { $0.layer == layer }.count)").font(KeFont.number(18, .body))
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(theme.pageAccent.opacity(chosen ? 0.18 : 0.05), in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(chosen ? theme.libraryInk : theme.libraryMuted)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.libraryInk.opacity(chosen ? 0.45 : 0)))
                        }
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                HStack {
                    Text(selected == .state ? "会变化的事，按最后更新排" : selected == .event ? "发生过的事，按时间排" : "相对固定的资料与经历")
                        .foregroundStyle(theme.libraryMuted)
                    Spacer()
                    NavigationLink(value: LibraryRoute.results(selected, nil, nil)) {
                        Text("全部\(selected.rawValue) ›").frame(minHeight: 44).foregroundStyle(theme.libraryInk)
                    }
                }.font(.footnote)
                ForEach(mainSubjects, id: \.self) { topic in
                    let n = rows.filter { $0.subject == topic && $0.layer == selected }.count
                    NavigationLink(value: LibraryRoute.results(selected, topic, nil)) {
                        line(topic.rawValue, topic.icon, n)
                    }.disabled(n == 0)
                    Divider()
                }
                let waiting = rows.filter { $0.layer == .hold }.count
                if waiting > 0 {
                    NavigationLink(value: LibraryRoute.results(.hold, nil, nil)) {
                        line("暂不分层", "tray", waiting)
                    }
                }
                Text("按原文自动归类。常用入口可重叠，目录每条只计一次。")
                    .font(.footnote).foregroundStyle(theme.libraryMuted).padding(.top, 12)
                if library.display.locked > 0 {
                    Label("亲密时刻已收起，点右上角的锁展开。", systemImage: "lock")
                        .font(.footnote).foregroundStyle(theme.libraryMuted).padding(.top, 8)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, theme.metric.gapL).padding(.top, 8).padding(.bottom, 24)
        }
        .refreshable { await library.refresh() }
    }

    private func line(_ title: String, _ icon: String, _ count: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 24).foregroundStyle(theme.libraryInk).accessibilityHidden(true)
            Text(title).font(.body)
            Spacer()
            Text("\(count)").font(KeFont.number(18, .body)).foregroundStyle(theme.libraryMuted)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.libraryMuted)
        }
        .frame(minHeight: 48).contentShape(Rectangle())
    }
}

struct LibraryTable: View {
    @EnvironmentObject private var library: MemoryLibraryStore
    @EnvironmentObject private var theme: Theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("点数字查看对应记忆").font(.subheadline).foregroundStyle(theme.libraryMuted)
                    .padding(.bottom, 16)
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow {
                        Text("主题").gridColumnAlignment(.leading)
                        ForEach(mainLayers, id: \.self) { Text($0.rawValue) }
                        Text("合计")
                    }.foregroundStyle(theme.libraryMuted)
                    ForEach(mainSubjects, id: \.self) { topic in
                        Divider()
                        row(topic)
                    }
                    Divider()
                    row(nil)
                }.font(.subheadline)
                let count = library.display.active.filter { $0.layer == .hold }.count
                if count > 0 {
                    NavigationLink(value: LibraryRoute.results(.hold, nil, nil)) {
                        Text("另有 \(count) 条暂不分层 ›").frame(minHeight: 44)
                    }.foregroundStyle(theme.libraryInk)
                }
            }.padding(theme.metric.gapL)
        }
    }

    private func row(_ topic: LibrarySubject?) -> some View {
        let subset = library.display.active.filter { $0.layer != .hold && (topic == nil || $0.subject == topic) }
        return GridRow {
            Text(topic?.rawValue ?? "合计").frame(minWidth: 84, alignment: .leading)
            ForEach(mainLayers, id: \.self) { layer in
                cell(subset.filter { $0.layer == layer }.count, layer, topic)
            }
            if topic == nil {
                Text("\(subset.count)").monospacedDigit().bold()
            } else {
                cell(subset.count, nil, topic)
            }
        }
    }

    private func cell(_ n: Int, _ layer: LibraryLayer?, _ topic: LibrarySubject?) -> some View {
        NavigationLink(value: LibraryRoute.results(layer, topic, nil)) {
            Text("\(n)").monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(n == 0 ? theme.libraryMuted : theme.libraryInk)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(n == 0)
            .accessibilityLabel("\(topic?.rawValue ?? "全部") \(layer?.rawValue ?? "已分层") \(n) 条")
    }
}
