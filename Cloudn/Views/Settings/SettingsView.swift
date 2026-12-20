// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var cacheCleared = false
    @State private var pickingFolder = false
    @State private var logCleared = false
    @State private var checking = false
    @State private var showingLayout = false
    /// 诊断日志文件：进入页面时查一次，不在每次刷新界面（拨动开关）时访问磁盘
    @State private var logFile: URL?

    var body: some View {
        @Bindable var settings = app.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                settingsGroup("下载", footer: "切到后台后普通文件由系统继续下载，m3u8 与分轨视频回到前台后继续。文件在「文件」App →「我的 iPhone」→ Vortex 中。") {
                    iconRow(.download, 0) {
                        AdaptiveStepper(title: "同时下载数", value: "\(settings.maxConcurrentTasks)",
                                        number: $settings.maxConcurrentTasks, range: 1...5)
                    }
                    divider
                    iconRow(.refresh, 1) {
                        AdaptiveStepper(title: "失败自动重试", value: "\(settings.retryCount) 次",
                                        number: $settings.retryCount, range: 0...10)
                    }
                    divider
                    iconRow(.clock, 2) {
                        // 不在 Form 里时 Picker 默认只居中显示选中值、标题不显示，
                        // 必须自己排标题 + 右侧菜单值，与其他行左对齐
                        HStack {
                            Text("下载限速").foregroundStyle(Color.ink)
                            Spacer()
                            Picker("下载限速", selection: $settings.speedLimitKB) {
                                ForEach(SpeedLimitOption.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .foregroundStyle(Color.ink2)
                        }
                    }
                    divider
                    NavigationLink { PlatformConnectionsView() } label: {
                        navRow(.link, 4, "连接数（按平台）")
                    }
                    .buttonStyle(.plain)
                    divider
                    toggleRow(.image, 1, "下载完成后保存到相册", isOn: $settings.autoSaveToPhotos)
                    divider
                    toggleRow(.checkCircle, 3, "下载完成通知", isOn: $settings.notifyOnFinish)
                    divider
                    toggleRow(.eye, 4, "锁屏与灵动岛显示进度", isOn: $settings.liveActivity)
                }

                settingsGroup("解析", footer: "夸克免转存：先直接取链，失败再临时转存；关闭则总是先转存，下载后自动删除。多账号下载：同一网盘登录多个账号时，批量下载按文件轮换账号；多源分片会让大文件同时用各账号的直链下载。夸克 / UC 口令需发给第三方「\(QuarkKouling.serviceName)」换取分享 ID（只发口令文字），关闭后每次使用前询问。磁力附加公共 Tracker 能更快找到节点；BT 只下载不上传，切到后台约半分钟后暂停。") {
                    toggleRow(.paste, 4, "回到应用时提示剪贴板链接", isOn: $settings.clipboardHint)
                    divider
                    toggleRow(.cloud, 0, "夸克免转存下载", isOn: $settings.directFirst)
                    divider
                    toggleRow(.user, 1, "多账号下载", isOn: $settings.multiAccountDownload)
                    if settings.multiAccountDownload {
                        divider
                        toggleRow(.branch, 2, "单文件多源分片（实验性）", isOn: $settings.multiSourceDownload)
                    }
                    divider
                    toggleRow(.text, 3, "夸克 / UC 中文口令解析", isOn: $settings.allowCommandService)
                    divider
                    toggleRow(.pencil, 5, "抖音按「昵称_抖音号_发布时间」命名", isOn: $settings.authorStyledNames)
                    divider
                    toggleRow(.magnet, 1, "磁力附加公共 Tracker", isOn: $settings.useExtraTrackers)
                }

                settingsGroup("下载位置", footer: "选择「文件」App 中的文件夹（如 iCloud 云盘）后，下载完成的文件会移过去并保留目录层级。若选好后点「打开」没反应，是当前签名方式不允许访问外部文件夹：可在下载页多选文件，用文件夹按钮保存到「文件」。") {
                    iconRow(.folder, 2) {
                        LabeledContent("完成后保存到", value: app.settings.exportFolder?.lastPathComponent ?? "应用下载目录")
                            .foregroundStyle(Color.ink)
                    }
                    divider
                    Button { pickingFolder = true } label: { navRow(.folderPlus, 3, "选择文件夹…") }
                        .buttonStyle(.plain)
                    if app.settings.exportFolderBookmark != nil {
                        divider
                        Button { app.settings.setExportFolder(nil) } label: {
                            navRow(.refresh, 5, "恢复为应用下载目录", destructive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }

                settingsGroup("外观与更新", footer: "从 GitHub Releases（\(UpdateChecker.repository)）检查，每天最多自动检查一次；也可将软件源添加到 SideStore / AltStore 自动接收更新。") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            GradientIconTile(icon: .eye, palette: 2, size: 34)
                            Text("外观").foregroundStyle(Color.ink)
                            Spacer()
                        }
                        Picker("主题", selection: $settings.appearance) {
                            ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    divider
                    AccentPicker().padding(.horizontal, 14).padding(.vertical, 10)
                    divider
                    PlatformIconStylePicker().padding(.horizontal, 14).padding(.vertical, 10)
                    divider
                    Button { showingLayout = true } label: { navRow(.move, 4, "「我的」页排序与显示") }
                        .buttonStyle(.plain)
                    divider
                    Button { checkUpdate() } label: {
                        HStack(spacing: 12) {
                            GradientIconTile(icon: .refresh, palette: 3, size: 34)
                            Text("检查更新").foregroundStyle(Color.ink)
                            Spacer()
                            if checking { Spinner(size: 18) }
                            else { Text("当前 \(AppModel.currentVersion)").font(.figures).foregroundStyle(Color.ink2) }
                        }
                        .padding(.horizontal, 14).frame(minHeight: 54).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(checking)
                    divider
                    toggleRow(.clock, 0, "自动检查更新", isOn: $settings.autoCheckUpdates)
                    divider
                    toggleRow(.tag, 1, "接受预发布版更新", isOn: $settings.acceptPrerelease)
                    divider
                    Menu {
                        Button("添加到 SideStore") { addSideloadSource(scheme: "sidestore://source?url=", name: "SideStore") }
                        Button("添加到 AltStore") { addSideloadSource(scheme: "altstore://source?url=", name: "AltStore") }
                        Button("复制软件源地址") {
                            Clipboard.copy(sourceURLString())
                            app.show("已复制软件源地址")
                        }
                    } label: {
                        navRow(.share, 4, "添加侧载软件源")
                    }
                    divider
                    NavigationLink { AboutView() } label: { navRow(.eye, 5, "关于 Vortex") }
                        .buttonStyle(.plain)
                }

                settingsGroup("网络与 GitHub", footer: "GitHub 访问慢时可选下载镜像，或设置网络代理。") {
                    NavigationLink { GitHubSettingsView() } label: { navRow(.lock, 5, "GitHub Token 与下载镜像") }
                        .buttonStyle(.plain)
                    divider
                    NavigationLink { NetworkProxyView() } label: {
                        HStack(spacing: 12) {
                            GradientIconTile(icon: .link, palette: 4, size: 34)
                            Text("网络代理").foregroundStyle(Color.ink)
                            Spacer()
                            Text(settings.proxy.map { "\($0.kind.title) \($0.host):\($0.port)" } ?? "跟随系统")
                                .font(.caption).foregroundStyle(Color.ink2).lineLimit(1)
                            IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3)
                        }
                        .padding(.horizontal, 14).frame(minHeight: 54).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                settingsGroup("诊断与存储") {
                    if let logFile {
                        ShareLink(item: logFile) { navRow(.share, 0, "导出诊断日志") }
                            .buttonStyle(.plain)
                        divider
                    }
                    Button {
                        Log.clear()
                        logCleared = true
                    } label: { navRow(.trash, 5, logCleared ? "已清空日志" : "清空日志") }
                        .buttonStyle(.plain)
                        .disabled(logCleared)
                    divider
                    Button {
                        let path = app.downloads.engine.downloadsDirectory.path
                        if let url = URL(string: "shareddocuments://" + path) { UIApplication.shared.open(url) }
                    } label: { navRow(.folder, 2, "打开下载目录") }
                        .buttonStyle(.plain)
                    divider
                    Button {
                        ImageLoader.shared.clear()
                        cacheCleared = true
                    } label: { navRow(.trash, 1, cacheCleared ? "已清除图片缓存" : "清除图片缓存") }
                        .buttonStyle(.plain)
                        .disabled(cacheCleared)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .background(GlassBackground())
        .navigationTitle("设置")
        .sheet(isPresented: $showingLayout) { PlatformLayoutView() }
        .navigationBarTitleDisplayMode(.inline)
        .documentPicker(isPresented: $pickingFolder, types: [.folder], asCopy: false) { urls in
            if let url = urls.first { app.settings.setExportFolder(url) }
        }
        .task {
            if let log = Log.fileURL, FileManager.default.fileExists(atPath: log.path) { logFile = log }
        }
    }

    // MARK: 分组玻璃卡与行

    private func settingsGroup<Content: View>(_ title: String, footer: String? = nil,
                                              @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: title)
            VStack(spacing: 0) { content() }
                .card(radius: 22)
            if let footer {
                Text(footer).font(.caption).foregroundStyle(Color.ink3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    private var divider: some View { RowDivider(leading: 60) }

    private func iconRow<Content: View>(_ icon: Icon, _ palette: Int, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            GradientIconTile(icon: icon, palette: palette, size: 34)
            content()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
    }

    private func toggleRow(_ icon: Icon, _ palette: Int, _ title: String, isOn: Binding<Bool>) -> some View {
        iconRow(icon, palette) {
            Toggle(title, isOn: isOn).foregroundStyle(Color.ink)
        }
    }

    private func navRow(_ icon: Icon, _ palette: Int, _ title: String, destructive: Bool = false) -> some View {
        HStack(spacing: 12) {
            GradientIconTile(icon: icon, palette: palette, size: 34)
            Text(title).foregroundStyle(destructive ? Color.clayInk : Color.ink)
            Spacer()
            IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

extension SettingsView {
    private static let rawSourceURL = "https://raw.githubusercontent.com/\(UpdateChecker.repository)/main/altstore.json"

    private func sourceURLString() -> String {
        GitHubMirror.apply(Self.rawSourceURL, prefix: app.settings.githubMirror)
    }

    private func addSideloadSource(scheme: String, name: String) {
        guard let encoded = sourceURLString().addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: scheme + encoded) else { return }
        UIApplication.shared.open(url) { opened in
            if !opened { app.show("没有找到 \(name)，请先安装它或复制软件源地址手动添加", error: true) }
        }
    }

    private func checkUpdate() {
        checking = true
        Task {
            defer { checking = false }
            do {
                app.settings.lastUpdateCheck = Date()
                if let release = try await UpdateChecker.check(current: AppModel.currentVersion, includePrerelease: app.settings.acceptPrerelease) {
                    app.availableUpdate = release
                } else {
                    app.show("已是最新版本")
                }
            } catch {
                app.show(error.localizedDescription, error: true)
            }
        }
    }
}

/// 新版本提示：版本对比、更新说明、下载（GitHub / 网盘）或交给侧载工具直接安装
/// 步进器：辅助字号下标题与数值在上、加减键在下，免得标题被挤成一字一行
private struct AdaptiveStepper: View {
    let title: String
    let value: String
    @Binding var number: Int
    let range: ClosedRange<Int>
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                Text(value).foregroundStyle(Color.ink2)
                Stepper(title, value: $number, in: range).labelsHidden()
            }
            .accessibilityElement(children: .combine)
        } else {
            Stepper(value: $number, in: range) {
                LabeledContent(title, value: value)
            }
        }
    }
}

struct UpdateSheet: View {
    let release: AppRelease
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var busy: String?

    private var shares: [ParsedShare] { UpdatePackage.shares(in: release.notes) }

    /// 侧载工具的「从链接安装」：把 IPA 地址交给它自己下载安装
    private static let installers: [(name: String, scheme: String)] = [
        ("TrollStore", "apple-magnifier://install?url="), ("SideStore", "sidestore://install?url="), ("AltStore", "altstore://install?url=")
    ]

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section { summary }
                    if !release.notes.isEmpty {
                        Section("更新说明") {
                            MarkdownText(source: release.notes)
                                .textSelection(.enabled)
                                .padding(.vertical, 4)
                        }
                    }
                    if !release.ipaURL.isEmpty || !shares.isEmpty {
                        Section {
                            if !release.ipaURL.isEmpty { installMenu }
                            ForEach(shares, id: \.url) { share in
                                Button {
                                    guard busy == nil else { return }
                                    busy = share.url
                                    Task {
                                        await app.startUpdateDownload(share)
                                        busy = nil
                                        dismiss()
                                    }
                                } label: {
                                    HStack {
                                        Label("网盘下载 · \(share.platform.displayName)", glyph: .cloud)
                                        Spacer()
                                        if busy == share.url { Spinner(size: 16) }
                                    }
                                }
                                .disabled(busy != nil)
                            }
                        } header: {
                            Text("其他方式")
                        } footer: {
                            Text("下载后在下载页长按安装包，用「分享」交给 TrollStore、SideStore 等工具安装。GitHub 慢时可改用网盘下载。")
                        }
                    }
                    Section {
                        if let url = URL(string: release.pageURL) {
                            Button { openURL(url) } label: { Label("前往发布页", glyph: .share) }
                        }
                        Button("忽略此版本") {
                            app.settings.skippedVersion = release.tag
                            dismiss()
                        }
                        .foregroundStyle(Color.clayInk)
                    }
                }
                .listRowBackground(Color.surface)
            }
            .paperList()
            .safeAreaInset(edge: .bottom) {
                if !release.ipaURL.isEmpty {
                    VStack(spacing: 8) {
                        Button(action: downloadFromGitHub) {
                            Label(release.ipaSize > 0 ? "下载更新 · \(ByteFormat.string(release.ipaSize))" : "下载更新", glyph: .download)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(kind: .primary, height: 50))
                        .floatingShadow()
                        HStack(spacing: 10) {
                            installMenu
                                .frame(maxWidth: .infinity)
                                .buttonStyle(PillButtonStyle(kind: .secondary, height: 42))
                            Button { dismiss() } label: { Text("以后再说").frame(maxWidth: .infinity) }
                                .buttonStyle(PillButtonStyle(kind: .secondary, height: 42))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
                    .bottomBarBackdrop()
                }
            }
            .navigationTitle("发现新版本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("稍后") { dismiss() } }
            }
        }
    }

    /// 1.0.0 → 1.1.0，发布日期与安装包大小
    private var summary: some View {
        VStack(spacing: 10) {
            Image("Logo")
                .resizable()
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                .shadow(color: Color(hex: 0x0284C7).opacity(0.3), radius: 16, y: 7)
            Text("Vortex 新版")
                .font(.system(size: 24, weight: .bold)).foregroundStyle(Color.ink)
            HStack(spacing: 8) {
                Text("\(AppModel.currentVersion) → \(release.tag)")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0x0D9488))
                if release.isPrerelease {
                    Text("预发布")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.claySoft, in: Capsule())
                        .foregroundStyle(Color.clayInk)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Color.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.hairline, lineWidth: 1) }
            let details = [Self.dateText(release.publishedAt).map { "发布于 \($0)" },
                           release.ipaSize > 0 ? "安装包 \(ByteFormat.string(release.ipaSize))" : nil].compactMap { $0 }
            if !details.isEmpty {
                Text(details.joined(separator: " · ")).font(.footnote).foregroundStyle(Color.ink3)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    /// 交给侧载工具从链接直接安装
    private var installMenu: some View {
        Menu {
            ForEach(Self.installers, id: \.name) { installer in
                Button("用 \(installer.name) 安装") { install(with: installer) }
            }
        } label: {
            Label("用侧载工具直接安装", glyph: .share)
        }
    }

    private func downloadFromGitHub() {
        let name = URL(string: release.ipaURL)?.lastPathComponent ?? "Vortex.ipa"
        app.downloadGitHubFile(url: release.ipaURL, name: name.isEmpty ? "Vortex.ipa" : name, size: release.ipaSize > 0 ? release.ipaSize : -1)
        app.selectedTab = .downloads
        dismiss()
    }

    private func install(with installer: (name: String, scheme: String)) {
        let ipa = GitHubMirror.apply(release.ipaURL, prefix: app.settings.githubMirror)
        guard let encoded = ipa.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: installer.scheme + encoded) else { return }
        UIApplication.shared.open(url) { opened in
            if !opened { app.show("没有找到 \(installer.name)，请先安装它，或改用「下载更新」", error: true) }
        }
    }

    static func dateText(_ iso: String) -> String? {
        guard let date = ISO8601DateFormatter().date(from: iso) else { return nil }
        return date.formatted(.dateTime.year().month().day())
    }
}

struct AboutView: View {
    @Environment(AppModel.self) private var app
    @State private var checking = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 12) {
                    Image("Logo")
                        .resizable()
                        .frame(width: 104, height: 104)
                        .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                        .shadow(color: Color(hex: 0x3B82F6).opacity(0.35), radius: 18, y: 10)
                    Text("Vortex").font(.system(size: 32, weight: .bold)).foregroundStyle(Color.ink)
                    Text("版本 \(version)").font(.caption.weight(.bold)).foregroundStyle(Color(hex: 0x0D9488))
                        .padding(.horizontal, 13).padding(.vertical, 5)
                        .background(Color.surface, in: Capsule())
                        .overlay { Capsule().strokeBorder(Color.hairline, lineWidth: 1) }
                    Text("粘贴分享链接，浏览并高速下载\n网盘文件与短视频")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.ink2)
                }
                .padding(.top, 26)

                VStack(spacing: 0) {
                    featureRow(.cloud, 0, "支持平台 \(VideoPlatform.allCases.count + SharePlatform.allCases.count)+",
                               "视频 \(VideoPlatform.allCases.count) · 网盘 \(SharePlatform.allCases.count)，一站解析")
                    RowDivider(leading: 60)
                    featureRow(.download, 1, "高速下载", "多连接分片 · 断点续传 · m3u8 · 音视频合轨")
                    RowDivider(leading: 60)
                    featureRow(.lock, 3, "本地解析", "凭据只保存在本机钥匙串")
                    RowDivider(leading: 60)
                    Button { checkUpdate() } label: {
                        HStack(spacing: 12) {
                            GradientIconTile(icon: .refresh, palette: 3, size: 34)
                            Text("检查更新").foregroundStyle(Color.ink)
                            Spacer()
                            if checking { Spinner(size: 18) }
                            else { IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3) }
                        }
                        .padding(.horizontal, 14).frame(minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(checking)
                }
                .card(radius: 22)

                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(title: "支持的网盘")
                    Text(SharePlatform.allCases.filter(\.isResolvable).map(\.displayName).joined(separator: "、"))
                        .font(.caption).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    SectionLabel(title: "支持的视频平台")
                    Text(VideoPlatform.allCases.map(\.displayName).joined(separator: "、"))
                        .font(.caption).foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(radius: 22)

                Text("本应用仅供学习与技术交流。\n请只解析你有权访问的内容，并遵守各平台服务条款与当地法律法规。")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.ink3)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .background(GlassBackground())
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func featureRow(_ icon: Icon, _ palette: Int, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            GradientIconTile(icon: icon, palette: palette, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                Text(detail).font(.caption).foregroundStyle(Color.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
    }

    private func checkUpdate() {
        checking = true
        Task {
            defer { checking = false }
            do {
                app.settings.lastUpdateCheck = Date()
                if let release = try await UpdateChecker.check(current: AppModel.currentVersion, includePrerelease: app.settings.acceptPrerelease) {
                    app.availableUpdate = release
                } else {
                    app.show("已是最新版本")
                }
            } catch {
                app.show(error.localizedDescription, error: true)
            }
        }
    }
}

/// 平台图标风格：线性 / 实心，各带一排预览，点哪排选哪个
struct PlatformIconStylePicker: View {
    @Environment(AppModel.self) private var app
    private let samples: [PlatformMark] = [.share(.quark), .share(.baidu), .share(.xunlei), .share(.pan115), .video(.bilibili), .video(.douyin), .github]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("平台图标")
            ForEach(PlatformIconStyle.allCases) { style in
                let on = app.settings.platformIconStyle == style
                Button {
                    withAnimation(.snappy) { app.settings.platformIconStyle = style }
                } label: {
                    HStack(spacing: 12) {
                        SelectMark(on: on, size: 20)
                        Text(style.title).font(.subheadline).foregroundStyle(Color.ink).frame(width: 34, alignment: .leading)
                        HStack(spacing: 10) {
                            ForEach(samples, id: \.name) { mark in
                                Image(mark.asset(style))
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 18, height: 18)
                                    .foregroundStyle(mark.brandColor)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(style.title)平台图标")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: app.settings.platformIconStyle)
    }
}

