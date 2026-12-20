// Vortex · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

/// 全部平台：视频平台与网盘全列出来（真实 logo 实心品牌色），可搜索、可按分类切换。
/// 点有账号的平台去登录（已登录则显示状态），没有账号的平台点按给出说明。
struct AllPlatformsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var category: Category = .all
    @State private var loginKind: AccountKind?

    enum Category: String, CaseIterable, Identifiable {
        case all = "全部", video = "视频平台", drive = "网盘"
        var id: String { rawValue }
    }

    private var videos: [VideoPlatform] {
        VideoPlatform.allCases.filter { query.isEmpty || $0.displayName.localizedCaseInsensitiveContains(query) }
    }

    private var drives: [SharePlatform] {
        SharePlatform.allCases.filter { query.isEmpty || $0.displayName.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("全部平台").font(.pageTitle).foregroundStyle(Color.ink)
                        Text("支持平台 \(VideoPlatform.allCases.count + SharePlatform.allCases.count)+ · 点任意平台查看登录状态")
                            .font(.subheadline).foregroundStyle(Color.ink2)
                    }
                    HStack(spacing: 9) {
                        IconView(.search, size: 17).foregroundStyle(Color(hex: 0x0D9488))
                        TextField("搜索平台", text: $query)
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
                    HStack(spacing: 8) {
                        ForEach(Category.allCases) { item in
                            FilterChip(title: item.rawValue, selected: category == item) { category = item }
                        }
                        Spacer(minLength: 0)
                    }
                    if category != .drive, !videos.isEmpty {
                        section(title: "视频平台", count: videos.count) {
                            ForEach(videos) { platform in
                                cell(mark: .video(platform), name: platform.displayName,
                                     loggedIn: platform.accountKind.map { app.accounts.isLoggedIn($0) }) {
                                    if let kind = platform.accountKind {
                                        loginKind = kind
                                    } else {
                                        app.show("粘贴\(platform.displayName)分享链接即可解析，无需登录")
                                    }
                                }
                            }
                        }
                    }
                    if category != .video, !drives.isEmpty {
                        section(title: "网盘", count: drives.count) {
                            ForEach(drives) { platform in
                                cell(mark: .share(platform), name: platform.displayName,
                                     loggedIn: platform.accountKind.map { app.accounts.isLoggedIn($0) }) {
                                    if let kind = platform.accountKind {
                                        loginKind = kind
                                    } else {
                                        app.show("粘贴\(platform.displayName)分享链接即可解析")
                                    }
                                }
                            }
                        }
                    }
                    Text("另外还支持 GitHub、磁力链接、种子文件和任意下载直链")
                        .font(.caption).foregroundStyle(Color.ink3)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .readableWidth()
            }
            .background(GlassBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .sheet(item: $loginKind) { LoginSheet(kind: $0) }
        }
    }

    private func section<Content: View>(title: String, count: Int, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: title, trailing: "\(count) 个")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                content()
            }
        }
    }

    private func cell(mark: PlatformMark, name: String, loggedIn: Bool?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                PlatformGlyph(mark: mark, size: 30)
                    .frame(height: 36)
                Text(name).font(.caption.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .padding(.horizontal, 2)
            .card(radius: 18)
            .overlay(alignment: .topTrailing) {
                if let loggedIn {
                    Circle()
                        .fill(loggedIn ? Color.success : Color.ink3.opacity(0.35))
                        .frame(width: 8, height: 8)
                        .overlay { Circle().stroke(Color.white, lineWidth: 1.5) }
                        .padding(8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(loggedIn == true ? "\(name)，已登录" : name)
    }
}
