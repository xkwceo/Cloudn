// Vortex · SPDX-License-Identifier: AGPL-3.0-or-later
import SwiftUI
import UIKit

/// 收藏与历史（效果图）：搜索 + 收藏/最近解析分段 + 玻璃行卡
struct BookmarksView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let onOpen: (Bookmark) -> Void
    @State private var renaming: Bookmark?
    @State private var newTitle = ""
    @State private var query = ""
    @State private var tab: Tab = .favorites
    @State private var confirmClearHistory = false

    enum Tab: String, CaseIterable, Identifiable {
        case favorites = "收藏", history = "最近解析"
        var id: String { rawValue }
    }

    private var items: [Bookmark] {
        let all = tab == .favorites ? app.bookmarks.bookmarks : app.bookmarks.history
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.source.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("收藏与历史").font(.pageTitle).foregroundStyle(Color.ink)
                    HStack(spacing: 9) {
                        IconView(.search, size: 17).foregroundStyle(Color(hex: 0x0D9488))
                        TextField("搜索收藏和历史", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: { IconView(.close, size: 12).foregroundStyle(Color.ink3) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("清空搜索")
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1) }

                    HStack(spacing: 6) {
                        ForEach(Tab.allCases) { item in
                            Button { withAnimation(.snappy(duration: 0.25)) { tab = item } } label: {
                                Text(item.rawValue)
                                    .font(.subheadline.weight(tab == item ? .bold : .medium))
                                    .foregroundStyle(tab == item ? Color.white : Color.ink2)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(tab == item ? AnyShapeStyle(Color.brandGradient) : AnyShapeStyle(Color.clear),
                                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(tab == item ? .isSelected : [])
                        }
                    }
                    .padding(5)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1) }

                    HStack {
                        SectionLabel(title: tab == .favorites ? "我的收藏" : "最近解析")
                        if tab == .history && !app.bookmarks.history.isEmpty {
                            Button("清空") { confirmClearHistory = true }
                                .font(.subheadline).buttonStyle(TextLinkButtonStyle())
                                .rowDialog("清空最近记录？", isPresented: $confirmClearHistory, message: "收藏不受影响") {
                                    Button("清空", role: .destructive) { withAnimation { app.bookmarks.clearHistory() } }
                                }
                        }
                    }

                    if items.isEmpty {
                        EmptyStateCard(icon: tab == .favorites ? .star : .clock,
                                       title: query.isEmpty ? (tab == .favorites ? "还没有收藏" : "还没有最近记录") : "没有匹配的结果",
                                       detail: query.isEmpty
                                           ? (tab == .favorites ? "在分享页点右上角的星标收藏" : "解析过的链接会出现在这里")
                                           : "换个关键词试试")
                    } else {
                        VStack(spacing: 10) {
                            ForEach(items) { b in row(b) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .readableWidth()
            }
            .background(GlassBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
            .alert("重命名", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("名称", text: $newTitle)
                Button("取消", role: .cancel) {}
                Button("保存") {
                    let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let r = renaming, !title.isEmpty { app.bookmarks.rename(r.id, title: title) }
                }
                .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func row(_ b: Bookmark) -> some View {
        Button { onOpen(b) } label: {
            HStack(spacing: 12) {
                if let mark = ResolveView.mark(for: b.text) {
                    PlatformTile(mark: mark, size: 40)
                } else {
                    GradientIconTile(icon: tab == .favorites ? .star : .clock,
                                     palette: tab == .favorites ? 2 : 0, size: 40)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(2)
                    Text("\(b.source) · \(b.createdAt.formatted(.relative(presentation: .named)))")
                        .font(.caption).foregroundStyle(Color.ink3).lineLimit(1)
                }
                Spacer(minLength: 0)
                IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3)
            }
            .padding(14)
            .card(radius: 20)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { Clipboard.copy(b.text); app.show("已复制链接") } label: { Label("复制链接", glyph: .link) }
            if tab == .history {
                Button {
                    app.bookmarks.add(title: b.title, text: b.text, source: b.source)
                    app.show("已收藏")
                } label: { Label("收藏", glyph: .star) }
            } else {
                Button { newTitle = b.title; renaming = b } label: { Label("重命名", glyph: .pencil) }
            }
            Button(role: .destructive) {
                if tab == .favorites { app.bookmarks.remove([b.id]) }
                else { withAnimation { app.bookmarks.removeHistory(b.id) } }
            } label: { Label("删除", glyph: .trash) }
        }
    }
}
