import SwiftUI
import PhotosUI
import UIKit

/// 104：她说朋友圈不像微信——是颜色的问题。整页改用跟着手机系统走的那套颜色（白天白底、夜里黑底），
/// 名字用微信那种蓝，字用系统字体；不再跟 App 的纸色和宋体走。
enum WX {
    static let background = Color(uiColor: .systemBackground)
    static let card = Color(uiColor: .secondarySystemBackground)
    static let text = Color(uiColor: .label)
    static let secondary = Color(uiColor: .secondaryLabel)
    static let separator = Color(uiColor: .separator)
    /// 微信里名字和链接的蓝；夜里换成亮一点的
    static let link = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.49, green: 0.58, blue: 0.75, alpha: 1) : UIColor(red: 0.34, green: 0.42, blue: 0.58, alpha: 1) })
    static let name = Font.system(size: 16, weight: .semibold)
    static let title = Font.system(size: 20, weight: .semibold)
    static let caption = Font.system(size: 13)
}

/// A small, shared timeline. Only the user's own words expose editing controls.
struct MomentsView: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: MomentsStore
    let line: ChatLine
    @State private var sheet: MomentSheet?
    @State private var deletion: MomentDeletion?
    @StateObject private var drafts: MomentsDraftStore
    /// 118：照网页那版加搜索和「谁发的」筛选，只在已经拉下来的动态里找
    @State private var query = ""
    @State private var authorFilter: String?
    /// 118 间距（DESIGN.md）：上面一块到搜索框 22，搜索框到筛选行 18；筛选项间隔 14、最窄 64
    private static let toolsTop: CGFloat = 22
    private static let searchToFilters: CGFloat = 18
    private static let filterSpacing: CGFloat = 14
    private static let filterMinWidth: CGFloat = 64
    private static let authors: [(String?, String)] = [(nil, "全部"), ("ke", "柯"), ("user", "佳佳")]

    private var shown: [RemoteMoment] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.moments.filter { m in
            (authorFilter == nil || (authorFilter == "user") == (m.author == "user")) &&
            (q.isEmpty || m.content.localizedCaseInsensitiveContains(q)
                || m.comments.contains { $0.content.localizedCaseInsensitiveContains(q) })
        }
    }

    init(store: MomentsStore, line: ChatLine) {
        self.store = store
        self.line = line
        _drafts = StateObject(wrappedValue: MomentsDraftStore(scope: line.rawValue))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: theme.metric.gapXL) {
                    VStack(spacing: 0) {
                        cover
                        if !store.moments.isEmpty {
                            tools
                                .padding(.horizontal, theme.metric.pagePadding)
                                .padding(.top, Self.toolsTop)
                        }
                    }
                    if let error = store.error {
                        MomentErrorBanner(message: error) { Task { await store.load() } }
                            .padding(.horizontal, theme.metric.pagePadding)
                    }
                    if store.loading && store.moments.isEmpty {
                        ProgressView("正在翻开朋友圈")
                            .padding(theme.metric.gapXL)
                            .accessibilityIdentifier("moments-loading")
                    } else if store.moments.isEmpty && store.error == nil {
                        VStack(spacing: theme.metric.gapM) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(theme.font.unavailableIcon)
                            Text("把今天的小事，留在这里。")
                                .font(WX.name)
                            Button("发第一条动态") { sheet = .compose }
                                .frame(minHeight: theme.metric.touchTarget)
                                .accessibilityIdentifier("moments-first-post")
                        }
                        .foregroundStyle(WX.secondary)
                        .padding(theme.metric.gapXL)
                        .accessibilityIdentifier("moments-empty")
                    }
                    if !store.moments.isEmpty && shown.isEmpty {
                        Text(query.isEmpty ? "这里还没有这样的片刻。" : "没找到「\(query)」，换个词试试。")
                            .font(WX.caption).foregroundStyle(WX.secondary)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("moments-filter-empty")
                    }
                    LazyVStack(spacing: theme.metric.gapXL) {
                        ForEach(shown) { moment in
                            MomentRow(moment: moment, line: line, saving: store.saving,
                                      like: { Task { await store.like(moment) } },
                                      comment: { openTextSheet(.comment(moment)) },
                                      // 11-29 她：「朋友圈没办法评论柯的评论」——点柯那条评论就回他（写在同一条动态下，柯会接着回）
                                      replyToKe: { openTextSheet(.reply(moment, $0)) },
                                      edit: { openTextSheet(.editMoment(moment)) },
                                      delete: { deletion = .moment(moment) },
                                      editComment: { openTextSheet(.editComment($0)) },
                                      deleteComment: { deletion = .comment($0) },
                                      preview: { sheet = .images(moment.photoURLs, $0) })
                        }
                    }
                    .padding(.horizontal, theme.metric.pagePadding)
                    .padding(.bottom, theme.metric.gapXL)
                }
                .frame(maxWidth: MomentsTheme.maximumWidth)
                .frame(maxWidth: .infinity)
            }
            .background(WX.background.ignoresSafeArea())
            .scrollIndicators(.hidden)
            .refreshable { await store.load() }
            .navigationTitle("朋友圈")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // 136：还是微信的样子，只是字「返回」换成左上一个小箭头，跟「柯的」别的页一样（读屏照样念「返回」）
                    Button { dismiss() } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("返回")
                        .accessibilityIdentifier("moments-close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { sheet = .compose } label: {
                        Label("发动态", systemImage: "square.and.pencil")
                    }
                    .disabled(store.saving)
                    .accessibilityIdentifier("moments-compose")
                }
            }
            .sheet(item: $sheet) { item in
                switch item {
                case .compose:
                    MomentComposer(store: store, drafts: drafts, line: line)
                        .environmentObject(theme)
                case .comment(let moment):
                    textEditor(for: item, title: "评论\(moment.author == "user" ? "佳佳" : "柯")的动态", action: "发送") {
                        await store.comment(on: moment, content: $0)
                    }
                case .editMoment(let moment):
                    textEditor(for: item, title: "编辑动态", action: "保存") {
                        await store.edit(moment, content: $0)
                    }
                case .reply(let moment, _):
                    // 存成「回复柯：…」，时间线里画成「佳佳 回复 柯：…」，柯在后台也看得出是在回他
                    textEditor(for: item, title: "回复柯", action: "发送") {
                        await store.comment(on: moment, content: MomentReply.prefix + $0)
                    }
                case .editComment(let comment):
                    textEditor(for: item, title: "编辑评论", action: "保存") {
                        await store.editComment(comment, content: $0)
                    }
                case .images(let urls, let index):
                    MomentImagePreview(urls: urls, start: index, line: line).environmentObject(theme)
                }
            }
            .confirmationDialog("要删除这段话吗？", isPresented: Binding(
                get: { deletion != nil },
                set: { if !$0 { deletion = nil } }
            ), titleVisibility: .visible, presenting: deletion) { target in
                Button("删除", role: .destructive) {
                    Task {
                        switch target {
                        case .moment(let moment): _ = await store.delete(moment)
                        case .comment(let comment): _ = await store.deleteComment(comment)
                        }
                    }
                }
                Button("保留", role: .cancel) { deletion = nil }
            }
        }
        .tint(WX.link)
        .foregroundStyle(WX.text)
        .font(theme.font.body)
        .task(id: scenePhase == .active && sheet == nil) {
            guard scenePhase == .active, sheet == nil else { return }
            while !Task.isCancelled {
                await store.load()
                do { try await Task.sleep(nanoseconds: store.pollInterval) }
                catch { return }
            }
        }
        .accessibilityIdentifier("moments-screen")
    }

    private var cover: some View {
        VStack(alignment: .trailing, spacing: theme.metric.gapS) {
            LinearGradient(colors: [WX.card, WX.card, WX.background],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: MomentsTheme.coverHeight)
                .overlay(alignment: .topTrailing) {
                    Image("KeMoonCamellia")
                        .resizable().scaledToFit()
                        .frame(width: MomentsTheme.coverArtworkSize, height: MomentsTheme.coverArtworkSize)
                        .accessibilityHidden(true)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: theme.metric.gapS) {
                        Text("我们的日常").font(WX.title)
                        Text("有话想说，就留在这里。")
                            .font(WX.caption)
                            .foregroundStyle(WX.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, theme.metric.gapXL)
                    .padding(.vertical, theme.metric.gapM)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WX.background.opacity(MomentsTheme.coverCaptionOpacity))
                }
                .clipped()
            HStack(alignment: .bottom, spacing: theme.metric.gapM) {
                Text("佳佳").font(WX.name)
                    .padding(.bottom, theme.metric.gapS)
                MomentAvatar(author: "user", size: MomentsTheme.profileAvatarSize)
            }
            .padding(.horizontal, theme.metric.pagePadding)
            .padding(.top, MomentsTheme.profileOverlap)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("moments-cover")
    }

    /// 搜索框 + 「全部 / 柯 / 佳佳」
    private var tools: some View {
        VStack(alignment: .leading, spacing: Self.searchToFilters) {
            HStack(spacing: theme.metric.gapS) {
                Image(systemName: "magnifyingglass").foregroundStyle(WX.secondary)
                TextField("搜日常里的片刻", text: $query)
                    .font(.system(size: 15)).submitLabel(.search)
                    .accessibilityIdentifier("moments-search")
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(WX.secondary)
                            .frame(minWidth: theme.metric.touchTarget, minHeight: theme.metric.touchTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清空搜索")
                }
            }
            .padding(.horizontal, theme.metric.gapM)
            .frame(minHeight: theme.metric.touchTarget)
            .background(WX.card, in: RoundedRectangle(cornerRadius: theme.metric.radiusChip))
            HStack(spacing: Self.filterSpacing) {
                ForEach(Self.authors, id: \.1) { value, label in
                    let on = authorFilter == value
                    Button { authorFilter = value } label: {
                        Text(label).font(WX.caption)
                            .foregroundStyle(on ? WX.text : WX.secondary)
                            .padding(.horizontal, theme.metric.gapM)
                            .frame(minWidth: Self.filterMinWidth, minHeight: theme.metric.touchTarget)
                            .background(on ? WX.card : Color.clear, in: RoundedRectangle(cornerRadius: theme.metric.radiusChip))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("moments-filter-\(value ?? "all")")
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("按谁发的筛选")
        }
    }

    private func openTextSheet(_ item: MomentSheet) {
        if drafts.textDrafts[item.id] == nil {
            switch item {
            case .editMoment(let moment): drafts.textDrafts[item.id] = moment.content
            case .editComment(let comment): drafts.textDrafts[item.id] = comment.content
            default: drafts.textDrafts[item.id] = ""
            }
        }
        sheet = item
    }

    private func textEditor(for item: MomentSheet, title: String, action: String,
                            submit: @escaping (String) async -> Bool) -> some View {
        MomentTextEditor(store: store, drafts: drafts, title: title, action: action,
                         text: Binding(get: { drafts.textDrafts[item.id] ?? "" }, set: { drafts.textDrafts[item.id] = $0 })) { value in
            if await submit(value) {
                drafts.textDrafts[item.id] = nil
                return true
            }
            return false
        }
        .environmentObject(theme)
    }
}

private enum MomentSheet: Identifiable {
    case compose, comment(RemoteMoment), reply(RemoteMoment, RemoteMomentComment)
    case editMoment(RemoteMoment), editComment(RemoteMomentComment), images([String], Int)
    var id: String {
        switch self {
        case .compose: return "compose"
        case .comment(let moment): return "comment-\(moment.id)"
        case .reply(let moment, let comment): return "reply-\(moment.id)-\(comment.id)"
        case .editMoment(let moment): return "edit-\(moment.id)"
        case .editComment(let comment): return "edit-comment-\(comment.id)"
        case .images(let urls, let index): return "images-\(urls.joined(separator: "|"))-\(index)"
        }
    }
}

/// 她回柯的评论时存成「回复柯：…」（后端没有单独的回复对象字段）
enum MomentReply {
    static let prefix = "回复柯："
    static func isReply(_ comment: RemoteMomentComment) -> Bool {
        comment.author == "user" && comment.content.hasPrefix(prefix)
    }
    static func body(_ comment: RemoteMomentComment) -> String {
        isReply(comment) ? String(comment.content.dropFirst(prefix.count)) : comment.content
    }
}

private enum MomentDeletion {
    case moment(RemoteMoment), comment(RemoteMomentComment)
}

private struct MomentAvatar: View {
    @EnvironmentObject private var theme: Theme
    let author: String
    let size: CGFloat
    var body: some View {
        ZStack {
            WX.card
            Image("CamelliaMoonlight").resizable().scaledToFill()
            Text(author == "user" ? "佳" : "柯")
                .font(WX.name)
                .foregroundStyle(WX.text)
                .padding(theme.metric.gapXS)
                .background(WX.card, in: Circle())
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: theme.metric.radiusChip))
        .overlay(RoundedRectangle(cornerRadius: theme.metric.radiusChip)
            .stroke(WX.separator, lineWidth: theme.metric.glassStrokeWidth))
        .accessibilityHidden(true)
    }
}

private struct MomentRow: View {
    @EnvironmentObject private var theme: Theme
    let moment: RemoteMoment
    let line: ChatLine
    let saving: Bool
    let like: () -> Void
    let comment: () -> Void
    let replyToKe: (RemoteMomentComment) -> Void
    let edit: () -> Void
    let delete: () -> Void
    let editComment: (RemoteMomentComment) -> Void
    let deleteComment: (RemoteMomentComment) -> Void
    let preview: (Int) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: theme.metric.gapM) {
            MomentAvatar(author: moment.author, size: MomentsTheme.avatarSize)
            VStack(alignment: .leading, spacing: theme.metric.gapM) {
                HStack(alignment: .firstTextBaseline) {
                    Text(moment.author == "user" ? "佳佳" : "柯")
                        .font(theme.font.sectionTitle)
                        .foregroundStyle(WX.link)
                    Spacer(minLength: theme.metric.gapS)
                    if moment.author == "user" {
                        Menu {
                            Button("编辑动态", systemImage: "pencil", action: edit)
                            Button("删除动态", systemImage: "trash", role: .destructive, action: delete)
                        } label: {
                            Image(systemName: "ellipsis")
                                .frame(minWidth: theme.metric.touchTarget, minHeight: theme.metric.touchTarget)
                        }
                        .disabled(saving)
                        .accessibilityLabel("这条动态的菜单")
                        .accessibilityIdentifier("moment-menu-\(moment.id)")
                    }
                }
                if !moment.content.isEmpty {
                    // 11-29：柯「截图」我们的聊天发的朋友圈——配文照常写，[聊天截图] 后面一行一句画成聊天气泡
                    let parts = moment.content.components(separatedBy: "[聊天截图]")
                    let caption = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    if !caption.isEmpty {
                        Text(caption)
                            .font(theme.font.body)
                            .lineSpacing(theme.metric.gapXS)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("moment-content-\(moment.id)")
                    }
                    if parts.count > 1 { ChatShotCard(text: parts[1]) }
                }
                if !moment.photoURLs.isEmpty {
                    MomentPhotoGrid(momentID: moment.id, urls: moment.photoURLs, line: line, preview: preview)
                }
                HStack(spacing: theme.metric.gapS) {
                    Text(MomentDate.label(moment.created_at))
                        .font(theme.font.caption)
                        .foregroundStyle(WX.secondary)
                    // 12-24 像微信：自己的动态，时间旁边直接一个蓝色「删除」
                    if moment.author == "user" {
                        Button("删除", action: delete)
                            .font(theme.font.caption)
                            .foregroundStyle(WX.link)
                            .frame(minHeight: theme.metric.touchTarget)
                            .accessibilityLabel("删除这条动态")
                            .accessibilityIdentifier("moment-delete-\(moment.id)")
                    }
                    Spacer(minLength: theme.metric.gapXS)
                    Button(action: like) {
                        Label(moment.user_liked != 0 ? "已赞" : "赞", systemImage: moment.user_liked != 0 ? "heart.fill" : "heart")
                            .frame(minHeight: theme.metric.touchTarget)
                    }
                    .accessibilityLabel(moment.user_liked != 0 ? "取消赞" : "赞")
                    .accessibilityValue(moment.user_liked != 0 ? "已赞" : "未赞")
                    .accessibilityIdentifier("moment-like-\(moment.id)")
                    Button(action: comment) {
                        Label("评论", systemImage: "bubble.right")
                            .frame(minHeight: theme.metric.touchTarget)
                    }
                    .accessibilityIdentifier("moment-comment-\(moment.id)")
                }
                .font(theme.font.caption)
                .disabled(saving)
                if moment.user_liked != 0 || moment.ai_liked != 0 || !moment.comments.isEmpty {
                    responses
                }
                Divider().overlay(WX.separator)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("moment-\(moment.id)")
    }

    private var responses: some View {
        VStack(alignment: .leading, spacing: theme.metric.gapXS) {
            if moment.user_liked != 0 || moment.ai_liked != 0 {
                Label(likeNames, systemImage: "heart")
                    .font(theme.font.caption)
                    .foregroundStyle(WX.link)
                    .accessibilityIdentifier("moment-likes-\(moment.id)")
            }
            if (moment.user_liked != 0 || moment.ai_liked != 0) && !moment.comments.isEmpty {
                Divider().overlay(WX.separator)
            }
            // 12-24 像微信：点柯的评论就回他；点自己的评论弹出编辑 / 删除
            ForEach(moment.comments) { item in
                Group {
                    if item.author == "user" {
                        Menu {
                            Button("编辑评论", systemImage: "pencil") { editComment(item) }
                            Button("删除评论", systemImage: "trash", role: .destructive) { deleteComment(item) }
                        } label: { commentLine(item) }
                        .accessibilityLabel("我的评论：\(MomentReply.body(item))")
                        .accessibilityHint("可以编辑或删除")
                        .accessibilityIdentifier("moment-comment-menu-\(item.id)")
                    } else {
                        Button { replyToKe(item) } label: { commentLine(item) }
                            .accessibilityLabel("柯：\(item.content)")
                            .accessibilityHint("回复柯的这条评论")
                            .accessibilityIdentifier("moment-reply-ke-\(item.id)")
                    }
                }
                .buttonStyle(.plain)
                .disabled(saving)
            }
        }
        .padding(theme.metric.gapM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WX.card, in: RoundedRectangle(cornerRadius: theme.metric.radiusChip))
    }

    private func commentLine(_ item: RemoteMomentComment) -> some View {
        let words: Text = MomentReply.isReply(item)
            ? Text("佳佳").foregroundColor(WX.link) + Text(" 回复 ") + Text("柯").foregroundColor(WX.link)
                + Text("：") + Text(MomentReply.body(item))
            : Text(item.author == "user" ? "佳佳" : "柯").foregroundColor(WX.link) + Text("：") + Text(item.content)
        return words
            .font(theme.font.caption)
            .foregroundStyle(WX.text)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, theme.metric.gapXS)
            .contentShape(Rectangle())
    }

    private var likeNames: String {
        [moment.user_liked != 0 ? "佳佳" : nil, moment.ai_liked != 0 ? "柯" : nil]
            .compactMap { $0 }.joined(separator: "、")
    }
}

private struct MomentComposer: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: MomentsStore
    @ObservedObject var drafts: MomentsDraftStore
    let line: ChatLine
    @State private var picked: [PhotosPickerItem] = []
    @State private var photoLoading = false
    @State private var submitting = false
    @State private var uploadProgress: (done: Int, total: Int)?
    @State private var imageError: String?
    private var busy: Bool { submitting || photoLoading || store.saving }
    private var hasContent: Bool { !drafts.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !drafts.photos.isEmpty }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: MomentsTheme.gridSpacing), count: MomentsTheme.gridColumns)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metric.gapL) {
                    TextEditor(text: $drafts.text)
                        .font(theme.font.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: MomentsTheme.editorHeight)
                        .accessibilityLabel("动态正文")
                        .accessibilityIdentifier("moment-draft-text")
                        .disabled(busy)
                        .overlay(alignment: .topLeading) {
                            if drafts.text.isEmpty {
                                Text("这一刻的想法…")
                                    .font(theme.font.body).foregroundStyle(WX.secondary)
                                    .padding(.top, theme.metric.gapS).padding(.leading, theme.metric.gapXS)
                                    .allowsHitTesting(false)
                            }
                        }
                    LazyVGrid(columns: columns, alignment: .leading, spacing: MomentsTheme.gridSpacing) {
                        ForEach(Array(drafts.photos.enumerated()), id: \.element.id) { index, photo in
                            draftThumbnail(photo, index: index)
                        }
                        if drafts.remainingPhotoSlots > 0 {
                            PhotosPicker(selection: $picked, maxSelectionCount: drafts.remainingPhotoSlots,
                                         selectionBehavior: .ordered, matching: .images) {
                                WX.card
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay { Image(systemName: "plus").font(WX.title).foregroundStyle(WX.secondary) }
                            }
                            .disabled(busy)
                            .accessibilityLabel(drafts.photos.isEmpty ? "选照片" : "再加照片，还能选\(drafts.remainingPhotoSlots)张")
                            .accessibilityIdentifier("moment-add-image")
                        }
                    }
                    if photoLoading { ProgressView("正在准备照片") }
                    if submitting {
                        if let uploadProgress {
                            ProgressView("正在上传照片 \(uploadProgress.done)/\(uploadProgress.total)")
                        } else { ProgressView("正在发布") }
                    }
                    if let message = imageError ?? drafts.persistenceError ?? store.error {
                        Text(message).font(theme.font.caption)
                            .foregroundStyle(WX.secondary)
                            .accessibilityIdentifier("moment-editor-error")
                    }
                }
                .padding(theme.metric.pagePadding)
            }
            .background(WX.background.ignoresSafeArea())
            .navigationTitle("发动态")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后再写") { dismiss() }.disabled(busy)
                        .accessibilityIdentifier("moment-draft-close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("发布") { Task { await publish() } }
                        .disabled(busy || !hasContent)
                        .accessibilityIdentifier("moment-publish")
                }
            }
        }
        .tint(WX.link)
        .foregroundStyle(WX.text)
        .interactiveDismissDisabled(busy)
        .task(id: picked) { await preparePhotos() }
    }

    private func draftThumbnail(_ photo: MomentDraftPhoto, index: Int) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = UIImage(data: photo.data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else { WX.card }
            }
            .clipped()
            .overlay(alignment: .topTrailing) {
                Button { drafts.removePhoto(photo.id); imageError = nil } label: {
                    Image(systemName: "xmark")
                        .font(theme.font.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: MomentsTheme.thumbRemoveSize, height: MomentsTheme.thumbRemoveSize)
                        .background(MomentsTheme.thumbRemoveScrim, in: Circle())
                        .frame(minWidth: theme.metric.touchTarget, minHeight: theme.metric.touchTarget, alignment: .topTrailing)
                        .padding(theme.metric.gapXS)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityLabel("移除第\(index + 1)张照片")
                .accessibilityIdentifier(index == 0 ? "moment-remove-image" : "moment-remove-image-\(index)")
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("已选照片\(index + 1)")
            .accessibilityIdentifier(index == 0 ? "moment-draft-image" : "moment-draft-image-\(index)")
    }

    @MainActor private func preparePhotos() async {
        guard !picked.isEmpty else { return }
        let items = picked
        photoLoading = true; imageError = nil
        defer { photoLoading = false; picked = [] }
        var ready: [Data] = []
        var failed = 0
        for item in items {
            do {
                if let data = try await item.loadTransferable(type: Data.self),
                   let source = UIImage(data: data), let jpeg = source.chatUploadJPEGData() {
                    ready.append(jpeg)
                } else { failed += 1 }
            } catch is CancellationError { return
            } catch { failed += 1 }
        }
        if Task.isCancelled { return }
        drafts.addPhotos(ready)
        if failed > 0 { imageError = "有\(failed)张照片没有读取出来，可以再选一次。" }
    }

    @MainActor private func publish() async {
        guard !busy, hasContent else { return }
        submitting = true; imageError = nil
        defer { submitting = false; uploadProgress = nil }
        let pending = drafts.photos.filter { $0.uploadedURL.isEmpty }
        if !pending.isEmpty {
            let client = APIClient(baseURL: line.apiBaseURL)
            uploadProgress = (drafts.photos.count - pending.count, drafts.photos.count)
            // 一张一张传，传好的记在草稿里；断了重试只补没传完的
            for photo in pending {
                do {
                    let attachment = try await client.uploadAttachment(
                        data: photo.data, fileName: "朋友圈-\(UUID().uuidString).jpg", mimeType: "image/jpeg")
                    drafts.markUploaded(photo.id, url: attachment.url)
                    uploadProgress = (drafts.photos.filter { !$0.uploadedURL.isEmpty }.count, drafts.photos.count)
                } catch {
                    imageError = "照片上传失败：\(error.localizedDescription) 草稿还在，点发布可以接着传。"
                    return
                }
            }
        }
        uploadProgress = nil
        guard drafts.allPhotosUploaded else { return }
        if await store.publish(content: drafts.text, images: drafts.photos.map(\.uploadedURL)) {
            drafts.clearPost()
            dismiss()
        }
    }
}

private struct MomentTextEditor: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: MomentsStore
    @ObservedObject var drafts: MomentsDraftStore
    let title: String
    let action: String
    @Binding var text: String
    let submit: (String) async -> Bool
    @State private var submitting = false
    private var busy: Bool { submitting || store.saving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metric.gapM) {
                    TextEditor(text: $text)
                        .font(theme.font.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: MomentsTheme.editorHeight)
                        .padding(theme.metric.gapS)
                        .background(WX.card, in: RoundedRectangle(cornerRadius: theme.metric.radiusCard))
                        .disabled(busy)
                        .accessibilityLabel(title)
                        .accessibilityIdentifier("moment-editor-text")
                    if busy { ProgressView("正在保存") }
                    if let error = drafts.persistenceError ?? store.error {
                        Text(error).font(theme.font.caption)
                            .foregroundStyle(WX.secondary)
                            .accessibilityIdentifier("moment-editor-error")
                    }
                }.padding(theme.metric.pagePadding)
            }
            .background(WX.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后再写") { dismiss() }.disabled(busy)
                        .accessibilityIdentifier("moment-editor-close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action) {
                        guard !busy else { return }
                        submitting = true
                        Task { @MainActor in
                            if await submit(text) { dismiss() }
                            submitting = false
                        }
                    }
                    .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("moment-editor-save")
                }
            }
        }
        .foregroundStyle(WX.text)
        .tint(WX.link)
        .interactiveDismissDisabled(busy)
    }
}

/// 12-24 微信九宫格：一张按原比例、最多占三分之二宽；四张排成两行两列；其余每行三张方格
private struct MomentPhotoGrid: View {
    let momentID: Int
    let urls: [String]
    let line: ChatLine
    let preview: (Int) -> Void
    private var perRow: Int { urls.count == 4 ? 2 : MomentsTheme.gridColumns }

    var body: some View {
        if urls.count == 1 {
            MomentRemoteImage(url: urls[0], line: line, fill: false, preview: { preview(0) })
                .frame(maxHeight: MomentsTheme.singleImageMaxHeight, alignment: .leading)
                .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                    width * MomentsTheme.singleImageWidthRatio
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("moment-image-\(momentID)")
        } else {
            Grid(horizontalSpacing: MomentsTheme.gridSpacing, verticalSpacing: MomentsTheme.gridSpacing) {
                ForEach(Array(stride(from: 0, to: urls.count, by: perRow)), id: \.self) { start in
                    GridRow {
                        ForEach(0..<MomentsTheme.gridColumns, id: \.self) { column in
                            let index = start + column
                            if column < perRow, index < urls.count {
                                MomentRemoteImage(url: urls[index], line: line, fill: true, preview: { preview(index) })
                                    .aspectRatio(1, contentMode: .fit)
                                    .clipped()
                                    .accessibilityLabel("查看第\(index + 1)张照片，共\(urls.count)张")
                                    .accessibilityIdentifier(index == 0 ? "moment-image-\(momentID)" : "moment-image-\(momentID)-\(index)")
                            } else {
                                Color.clear.aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct MomentRemoteImage: View {
    @EnvironmentObject private var theme: Theme
    let url: String
    let line: ChatLine
    var fill = false
    var preview: (() -> Void)? = nil
    @State private var image: UIImage?
    @State private var failed = false
    @State private var retry = 0

    var body: some View {
        Group {
            if let image {
                if let preview {
                    Button(action: preview) { picture(image) }
                        .accessibilityLabel("查看动态照片")
                } else {
                    picture(image).accessibilityLabel("动态照片")
                }
            } else if failed {
                Button { retry += 1 } label: {
                    VStack(spacing: theme.metric.gapS) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(theme.font.attachmentIcon)
                        if !fill { Text("图片未加载，点此重试").font(theme.font.caption) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(WX.card)
                }
                .accessibilityLabel("图片未加载，点此重试")
                .accessibilityIdentifier("moment-image-retry")
            } else {
                ZStack { WX.card; ProgressView() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(minHeight: fill ? nil : MomentsTheme.draftImageHeight)
                    .accessibilityLabel("正在载入照片")
            }
        }
        .buttonStyle(.plain)
        .task(id: "\(url)-\(retry)") {
            image = nil; failed = false
            do {
                let data = try await APIClient(baseURL: line.apiBaseURL).fetchMomentImageData(at: url)
                try Task.checkCancellation()
                guard let decoded = UIImage(data: data) else { failed = true; return }
                image = decoded
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch { failed = true }
        }
    }

    @ViewBuilder private func picture(_ image: UIImage) -> some View {
        if fill {
            // 方格里铺满、多出来的裁掉，跟微信一样
            Color.clear
                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipped()
                .contentShape(Rectangle())
        } else {
            Image(uiImage: image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// 点开大图：左右滑翻这条动态的每一张
private struct MomentImagePreview: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.dismiss) private var dismiss
    let urls: [String]
    let line: ChatLine
    @State private var index: Int

    init(urls: [String], start: Int, line: ChatLine) {
        self.urls = urls; self.line = line
        _index = State(initialValue: min(max(start, 0), max(urls.count - 1, 0)))
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $index) {
                ForEach(Array(urls.enumerated()), id: \.offset) { offset, url in
                    MomentRemoteImage(url: url, line: line)
                        .padding(theme.metric.pagePadding)
                        .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .always : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .background(WX.background.ignoresSafeArea())
            .navigationTitle(urls.count > 1 ? "\(index + 1)/\(urls.count)" : "照片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("收起") { dismiss() }
                        .accessibilityIdentifier("moment-image-close")
                }
            }
            .accessibilityIdentifier("moment-image-preview")
        }.tint(WX.link)
    }
}

private struct MomentErrorBanner: View {
    @EnvironmentObject private var theme: Theme
    let message: String
    let retry: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: theme.metric.gapS) {
            Label(message, systemImage: "wifi.exclamationmark")
                .font(theme.font.caption)
            Button("重新载入", action: retry)
                .frame(minHeight: theme.metric.touchTarget)
                .accessibilityIdentifier("moments-retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.metric.gapM)
        .background(WX.card, in: RoundedRectangle(cornerRadius: theme.metric.radiusCard))
        .accessibilityIdentifier("moments-error")
    }
}

private enum MomentDate {
    static func label(_ value: String) -> String {
        guard let date = CompanionDate.parse(value) else { return value }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = .current
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "今天 HH:mm" : "M月d日 HH:mm"
        return formatter.string(from: date)
    }
}


/// 11-29 柯截的一段聊天：像一张聊天截图——她的在右边粉泡泡，柯的在左边白泡泡
private struct ChatShotCard: View {
    let text: String
    private var lines: [(me: Bool, text: String)] {
        text.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            for (prefix, isHer) in [("她：", true), ("她:", true), ("我：", false), ("我:", false)] where line.hasPrefix(prefix) {
                return (isHer, String(line.dropFirst(prefix.count)))
            }
            return nil
        }
    }
    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                HStack {
                    if l.me { Spacer(minLength: 40) }
                    Text(l.text).font(KeFont.body(14)).foregroundStyle(KeColor.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(l.me ? KeColor.accent.opacity(0.35) : Color.white))
                        .fixedSize(horizontal: false, vertical: true)
                    if !l.me { Spacer(minLength: 40) }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(KeColor.accentSoft))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("柯截的一段聊天")
    }
}
