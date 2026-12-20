// Vortex · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 解析页：输入框停在底部（单手够得着，随键盘上移），上面是收藏与最近记录
struct ResolveView: View {
    @Environment(AppModel.self) private var app
    @State private var input = ""
    @State private var pwd = ""
    @State private var editingPwd = false
    @FocusState private var pwdFocused: Bool
    @State private var confirmClearHistory = false
    @State private var working = false
    @State private var workTask: Task<Void, Never>?
    /// 当前这次解析的编号：被新的解析顶掉的旧任务结束时不再收起进度环
    @State private var workID: UUID?
    /// 主页 / 播放列表这类翻页解析的实时进度（已获取多少个）；用户可提前停止、用已拿到的部分
    @State private var collectProgress: CollectionProgress?
    @State private var collectSnapshot: CollectionProgress.Snapshot?
    @State private var collectStopping = false
    @State private var shareModel: ShareBrowserModel?
    @State private var videoResult: VideoParseResult?
    @State private var githubLink: GitHubLink?
    @State private var torrentTarget: TorrentTarget?
    @State private var importingTorrent = false
    @State private var showBookmarks = false
    @State private var showAllPlatforms = false
    /// 在收藏面板里点的那一条：面板收起后再打开，免得结果页 / 批量进度页在面板退场途中弹出而被系统丢掉
    @State private var bookmarkToOpen: String?
    /// 网页嗅探打开的地址
    @State private var sniffTarget: SniffTarget?
    /// 平台解析失败后，询问是否改用网页嗅探
    @State private var sniffOffer: SniffOffer?
    @State private var batchJob: BatchJob?
    /// 解析失败后就地登录的平台；登录成功回来后重新解析 loginRetry 里的链接
    @State private var loginKind: AccountKind?
    @State private var loginRetry: LoginRetry?
    /// 剪贴板里有链接、且这一条还没处理过
    @State private var clipboardOffer = false
    /// 已处理（粘贴或关掉）过的剪贴板版本，同一条内容只提示一次；应用自己复制的内容也记在这里（见 Clipboard.copy）
    @AppStorage(Clipboard.handledChangeKey) private var handledChange = -1
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    /// 收藏卡片宽度随字号放大（最宽 260），大字号下标题不会只剩一个字
    @ScaledMetric(relativeTo: .subheadline) private var bookmarkWidth: CGFloat = 124

    init() {}

    #if DEBUG
    /// 截图模式：输入框里预先填好内容，停在识别结果上
    init(demoInput: String) { _input = State(initialValue: demoInput) }
    #endif

    private var trimmed: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// 输入识别（几十条正则）：body 里十几处要用，同一段输入只算一次
    private var detection: InputDetection { Self.detection(for: input) }
    private var detected: DetectedInput? { detection.detected }
    private var isXunleiKouling: Bool { detection.xunlei }
    private var isQuarkKouling: Bool { detection.quark }
    /// 识别不出链接、但像中文口令（迅雷，或要经第三方解析的夸克 / UC）
    private var isKouling: Bool { isXunleiKouling || isQuarkKouling }
    /// 夸克 / UC 口令要发给第三方服务解析：没开总是允许时先问
    @State private var askingKoulingConsent = false
    private var canSubmit: Bool { detected != nil || isKouling }
    /// 一次粘贴了多个视频链接：批量解析下载（只有识别成视频时才找）
    private var batchLinks: [String] { detection.batchLinks }

    @MainActor private static var detectionMemo: (text: String, value: InputDetection)?

    @MainActor private static func detection(for text: String) -> InputDetection {
        if let memo = detectionMemo, memo.text == text { return memo.value }
        let value = InputDetection(text)
        detectionMemo = (text, value)
        return value
    }

    /// 文本里所有能识别的视频 / 图集链接（按作品去重：同一作品的不同写法只留第一个，保持顺序）
    static func videoLinks(in text: String) -> [String] {
        guard text.count < 200_000, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let urls = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> String? in
            guard let url = match.url?.absoluteString, url.hasPrefix("http") else { return nil }
            return url
        }
        return VideoLinkParser.uniqueLinks(urls)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerSection
                    composerBlock
                    platformSection
                    if !activeDownloads.isEmpty { downloadingSection }
                    if !app.batchJobs.isEmpty { batchSection }
                    if !app.bookmarks.bookmarks.isEmpty { bookmarkSection }
                    if !app.bookmarks.history.isEmpty { historySection }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.immediately)
            // 不挂整页点按手势：会吞掉系统 PasteButton 的点按（剪贴板卡粘贴失效）；
            // 收键盘靠下滑滚动，输入框内也有完成键
            .background(GlassBackground())
            .liftsToast()
            // 顶部已有 Vortex 大标题，导航栏不再叠一个「解析」
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $shareModel) { ShareBrowserView(model: $0) }
            // 离开分享页（返回或换了一个分享）：清掉预览 / 复制直链留下的临时转存
            .onChange(of: shareModel) { old, new in
                if let old, old != new { old.releaseAllTemporary() }
            }
            .navigationDestination(item: $videoResult) { VideoResultView(result: $0) }
            .navigationDestination(item: $githubLink) { link in
                switch link {
                case .account(let owner): GitHubAccountView(owner: owner)
                case .repository(let owner, let repo, let sub): GitHubRepoView(owner: owner, repo: repo, subPath: sub)
                case .file: EmptyView()
                }
            }
            .navigationDestination(item: $torrentTarget) { TorrentView(target: $0) }
            .documentPicker(isPresented: $importingTorrent, types: [.torrent, .data]) { urls in
                if let url = urls.first {
                    app.openTorrentFile(url)
                    try? FileManager.default.removeItem(at: url)
                }
            }
            .fullScreenCover(item: $sniffTarget) { SnifferView(url: $0.url) }
            .sheet(item: $batchJob) { BatchView(job: $0) }
            .alert("使用第三方服务解析口令？", isPresented: $askingKoulingConsent) {
                Button("取消", role: .cancel) {}
                Button("仅这一次") { resolveKouling(consented: true) }
                Button("总是允许") {
                    app.settings.allowCommandService = true
                    resolveKouling(consented: true)
                }
            } message: {
                Text("夸克 / UC 口令需发给第三方「\(QuarkKouling.serviceName)」服务换取分享 ID，只发送口令文字，不含账号信息。可在「设置 › 解析」中更改。")
            }
            .alert(sniffOffer?.message ?? "", isPresented: Binding(get: { sniffOffer != nil }, set: { if !$0 { sniffOffer = nil } })) {
                // 需要登录时「去登录」排第一，嗅探是备选；其他失败首选嗅探，另给「重试」
                if let kind = sniffOffer?.loginKind {
                    Button("去登录") {
                        loginRetry = LoginRetry(text: sniffOffer?.text ?? "", kind: kind,
                                                stamp: app.accounts.list(kind).first?.updatedAt)
                        loginKind = kind
                    }
                    Button("网页嗅探") { if let offer = sniffOffer { sniffTarget = SniffTarget(url: offer.url) } }
                } else {
                    Button("网页嗅探") { if let offer = sniffOffer { sniffTarget = SniffTarget(url: offer.url) } }
                    Button("重试") { if let text = sniffOffer?.text, !text.isEmpty { open(text: text) } }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text(sniffOffer?.loginKind.map { "登录\($0.displayName)后可重新解析，也可以用网页嗅探：在网页里播放后抓取视频。" }
                     ?? "可以重试，或用网页嗅探：在网页里播放后抓取视频。")
            }
            .sheet(item: $loginKind, onDismiss: {
                // 真的登录了（主账号是新保存的）才重新解析刚才失败的链接；取消登录不重试
                defer { loginRetry = nil }
                guard let retry = loginRetry, !retry.text.isEmpty,
                      let account = app.accounts.list(retry.kind).first, account.updatedAt != retry.stamp else { return }
                open(text: retry.text)
            }) { LoginSheet(kind: $0) }
            .sheet(isPresented: $showAllPlatforms) { AllPlatformsView() }
            .sheet(isPresented: $showBookmarks, onDismiss: {
                guard let text = bookmarkToOpen else { return }
                bookmarkToOpen = nil
                open(text: text)
            }) {
                BookmarksView { bookmark in
                    bookmarkToOpen = bookmark.text
                    showBookmarks = false
                }
                .presentationDetents([.medium, .large])
            }
        }
        .sensoryFeedback(.selection, trigger: detectionKey) { _, new in !new.isEmpty }
        // 作品解析成功、进入结果页时
        .sensoryFeedback(.success, trigger: videoResult?.id) { _, new in new != nil }
        .onAppear(perform: consumePending)
        .onChange(of: app.pendingInput) { _, _ in consumePending() }
        .onChange(of: app.pendingTorrent) { _, _ in consumePending() }
        .task { await checkClipboard() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await checkClipboard() }
        }
    }

    /// 识别结果变化时触发一次轻触感
    private var detectionKey: String {
        switch detected {
        case .share(let s): return "s." + s.platform.rawValue
        case .video(let v): return "v." + v.platform.rawValue
        case .github: return "g"
        case .direct: return "d"
        case .magnet: return "m"
        case nil: return isKouling ? "k" : ""
        }
    }

    // MARK: 头部与支持平台

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Vortex").font(.pageTitle).foregroundStyle(Color.ink)
            Text("全球链接 · 一站解析").font(.subheadline).foregroundStyle(Color.ink2)
        }
        .accessibilityElement(children: .combine)
    }

    /// 支持平台 65+：8 个常用视频平台玻璃按钮（真实 logo 实心品牌色），点按去登录或看全部平台
    private var platformSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: "支持平台 \(VideoPlatform.allCases.count + SharePlatform.allCases.count)+")
                Button("全部平台") { showAllPlatforms = true }
                    .font(.subheadline).buttonStyle(TextLinkButtonStyle())
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(Self.featuredPlatforms, id: \.rawValue) { platform in
                    Button {
                        if let kind = platform.accountKind {
                            loginRetry = nil
                            loginKind = kind
                        } else {
                            showAllPlatforms = true
                        }
                    } label: {
                        VStack(spacing: 6) {
                            PlatformGlyph(mark: .video(platform), size: 30)
                                .frame(height: 36)
                            Text(platform == .twitter ? "X" : platform.displayName)
                                .font(.caption.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 2)
                        .card(radius: 18)
                        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(platform.accountKind == nil ? "\(platform.displayName)，查看全部平台" : "\(platform.displayName)，登录账号")
                }
            }
        }
    }

    private static let featuredPlatforms: [VideoPlatform] = [
        .douyin, .kuaishou, .bilibili, .xiaohongshu, .youtube, .tiktok, .instagram, .twitter
    ]

    /// 链接框 + 框外大按钮（效果图顺序：标题 → 链接框 → 立即解析）
    private var composerBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsClipboardCard {
                clipboardCard.transition(.move(edge: .top).combined(with: .opacity))
            }
            composer
            parseButton
            if isFirstRun {
                Text("在其他 App 里点「分享」→ Vortex 也能直接打开")
                    .font(.caption).foregroundStyle(Color.ink3)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: clipboardOffer)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: detectionKey)
    }

    private var activeDownloads: [DownloadItem] {
        app.downloads.items.filter { $0.status.isActive || $0.status == .paused }
    }

    /// 正在下载（效果图行：平台方块 + 名称 + 百分比/速度 + 进度条 + 暂停钮）
    private var downloadingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: "正在下载")
                Button("全部") { app.selectedTab = .downloads }
                    .font(.subheadline).buttonStyle(TextLinkButtonStyle())
            }
            VStack(spacing: 10) {
                ForEach(Array(activeDownloads.prefix(2))) { item in
                    HStack(spacing: 12) {
                        if let mark = PlatformMark.fromSource(item.request.source) {
                            PlatformTile(mark: mark, size: 40)
                        } else {
                            FileIcon(name: item.displayName, isDirectory: false)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.displayName).font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
                            Text(downloadDetail(item)).font(.caption).foregroundStyle(Color.ink2).lineLimit(1)
                            ProgressLine(value: item.fraction)
                        }
                        Button {
                            if item.status.isActive { app.downloads.pause(item) } else { app.downloads.resume(item) }
                        } label: {
                            IconView(item.status.isActive ? .pause : .play, size: 15)
                                .frame(width: 36, height: 36)
                                .background(Color.surface, in: Circle())
                                .overlay { Circle().strokeBorder(Color.hairline, lineWidth: 1) }
                                .foregroundStyle(Color.ink)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.status.isActive ? "暂停下载" : "继续下载")
                    }
                    .padding(14)
                    .card(radius: 20)
                }
            }
        }
    }

    private func downloadDetail(_ item: DownloadItem) -> String {
        var parts: [String] = []
        if let fraction = item.fraction { parts.append("\(Int(fraction * 100))%") }
        if item.status == .running { parts.append(ByteFormat.speed(item.speed)) }
        else if item.status == .paused { parts.append("已暂停") }
        else if item.status == .queued { parts.append("排队中") }
        if item.totalBytes > 0 { parts.append(ByteFormat.string(item.totalBytes)) }
        return parts.joined(separator: " · ")
    }

    /// 链接框外的大按钮：能解析时提交，解析中点按取消，没内容时点按聚焦输入框
    private var parseButton: some View {
        Button {
            if working {
                cancelWork()
            } else if canSubmit {
                submit()
            } else {
                focused = true
            }
        } label: {
            Text(working ? "正在解析…点按取消" : "立即解析")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(kind: .primary, height: 52))
        .opacity(!working && !canSubmit ? 0.55 : 1)
        .accessibilityLabel(working ? "正在解析，点按取消" : (canSubmit ? submitLabel : "立即解析，先粘贴链接"))
    }

    // MARK: 输入框

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !trimmed.isEmpty {
                detectionRow.transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            HStack(alignment: .top, spacing: 10) {
                IconView(.link, size: 18)
                    .foregroundStyle(Color.ink3)
                    .frame(height: 34)
                TextField("把分享链接粘贴到这里，自动识别平台", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.body)
                    .padding(.vertical, 6)
                    .focused($focused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onChange(of: input) { old, new in
                        if handleReturnKey(old: old, new: new) { return }
                        // 认出要用隐藏浏览器的链接：趁用户点「解析」前先把网页进程拉起来（已在解析时不用）
                        if !working, case .video(let link) = detected, HeadlessWebExtractor.needsWebPage(link) { HeadlessWebExtractor.prewarm() }
                        // 只有链接本身变了才清掉手改的提取码
                        if old.filter({ $0 != "\n" }) != new.filter({ $0 != "\n" }) { pwd = "" }
                    }
            }
            // 粘贴 / 更多来源 / 清空等控件单独一行，提示文字整行显示不截断
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                trailingControl
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            LinearGradient(colors: colorScheme == .dark
                               ? [Color(hex: 0x0C2E2A), Color(hex: 0x0B2A3D)]
                               : [Color(hex: 0xECFDF5), Color(hex: 0xE0F2FE)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(0.92),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color(hex: 0x5EEAD4).opacity(focused || canSubmit ? 1 : 0.75),
                              lineWidth: focused || canSubmit ? 1.5 : 1)
        }
        .shadow(color: Color(hex: 0x5EEAD4).opacity(0.30), radius: 6, y: 3)
    }

    @ViewBuilder
    private var trailingControl: some View {
        if working {
            // 转圈中间画 ×：点按是取消，不是暂停
            Button { cancelWork() } label: {
                ZStack {
                    ProgressRing(value: nil, size: 30, glyph: false)
                    IconView(.close, size: 10).foregroundStyle(.tint)
                }
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .accessibilityLabel("正在解析，点按取消")
        } else if trimmed.isEmpty {
            // 输入框为空：一键粘贴（系统粘贴控件，不弹授权提示）。上方已有剪贴板卡片时不重复
            if !showsClipboardCard {
                // 辅助字号下只显示图标，免得把输入框挤得只剩一个字
                if typeSize.isAccessibilitySize {
                    composerPasteButton.labelStyle(.iconOnly)
                } else {
                    composerPasteButton.labelStyle(.titleOnly)
                }
            }
            Menu {
                Button { showBookmarks = true } label: { Label { Text("从收藏打开") } icon: { Image(icon: .star) } }
                Button { importingTorrent = true } label: { Label { Text("打开种子文件") } icon: { Image(icon: .magnet) } }
                Button { focused = true } label: { Label { Text("手动输入") } icon: { Image(icon: .pencil) } }
            } label: {
                IconView(.plus, size: 18)
                    .frame(width: 34, height: 34)
                    .foregroundStyle(Color.ink2)
            }
            .accessibilityLabel("更多来源")
        } else {
            HStack(spacing: 2) {
                Button {
                    input = ""
                    focused = true
                } label: {
                    IconView(.close, size: 14).frame(width: 34, height: 34).contentShape(Rectangle().inset(by: -5)).foregroundStyle(Color.ink3)
                }
                .accessibilityLabel("清空")
                Button(action: submit) { IconView(.arrowUp, size: 17) }
                    .buttonStyle(CircleIconButtonStyle(size: 34, filled: canSubmit))
                    .disabled(!canSubmit)
                    .accessibilityLabel(submitLabel)
            }
        }
    }

    private var composerPasteButton: some View {
        PasteLinkButton(action: { text in
            markClipboardHandled()
            open(text: text)
        }, onFailure: {
            app.show("没能从剪贴板取到链接，请长按输入框粘贴", error: true)
        })
        .buttonBorderShape(.capsule)
        .tint(Self.pasteTint)
        .controlSize(.small)
    }

    /// 多行输入框里回车会插入换行：只敲了一个回车时当作「前往」——能解析就解析，否则收起键盘。粘贴进来的多行文案不受影响
    private func handleReturnKey(old: String, new: String) -> Bool {
        guard new.count == old.count + 1, new.filter({ $0 == "\n" }).count == old.filter({ $0 == "\n" }).count + 1 else { return false }
        input = old
        if canSubmit { submit() } else { focused = false }
        return true
    }

    private var submitLabel: String {
        if case .direct = detected { return "加入下载" }
        if case .github(.file) = detected { return "加入下载" }
        return "开始解析"
    }

    /// 识别结果：平台 + 说明；网盘分享可就地改提取码
    @ViewBuilder
    private var detectionRow: some View {
        if working, let snapshot = collectSnapshot, snapshot.fetched > 0 {
            collectProgressRow(snapshot)
        } else {
            plainDetectionRow
        }
    }

    /// 翻页解析中：已获取数（接口给了总数时带上），右侧「停止」用已拿到的部分出结果
    private func collectProgressRow(_ snapshot: CollectionProgress.Snapshot) -> some View {
        HStack(spacing: 8) {
            if let mark = detectedMark {
                PlatformGlyph(mark: mark, size: 15).foregroundStyle(Color.ink2)
            }
            Group {
                if let total = snapshot.total {
                    Text("正在获取 \(snapshot.fetched) / \(total)")
                } else {
                    Text("正在获取，已获取 \(snapshot.fetched) 个")
                }
            }
            .font(.footnote)
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(Color.ink2)
            .lineLimit(1)
            Spacer(minLength: 0)
            if collectStopping {
                Text("正在停止…").font(.footnote).foregroundStyle(Color.ink3)
            } else {
                Button("停止") {
                    collectProgress?.requestStop()
                    collectStopping = true
                }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(TextLinkButtonStyle())
                    .accessibilityLabel("停止加载，使用已获取的 \(snapshot.fetched) 个")
            }
        }
        .padding(.trailing, 8)
        .accessibilityElement(children: .combine)
    }

    private var plainDetectionRow: some View {
        HStack(spacing: 8) {
            if let mark = detectedMark {
                PlatformGlyph(mark: mark, size: 15).foregroundStyle(Color.ink2)
            } else {
                IconView(canSubmit ? .download : .warning, size: 15).foregroundStyle(Color.ink3)
            }
            Text(working ? detectionText + " · 正在解析…" : detectionText).font(.footnote).foregroundStyle(Color.ink2).lineLimit(1)
            Spacer(minLength: 0)
            if case .share(let share) = detected {
                pwdToken(recognized: share.pwd)
            }
        }
        .padding(.trailing, 8)
    }

    private func pwdToken(recognized: String?) -> some View {
        let value = pwd.isEmpty ? (recognized ?? "") : pwd
        return Group {
            if editingPwd {
                TextField("提取码", text: $pwd)
                    .font(.mono)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .frame(width: 90)
                    .focused($pwdFocused)
                    .submitLabel(.done)
                    .onSubmit { editingPwd = false }
                    // 点了「加提取码」就直接进入输入，不用再点一次
                    .onAppear { pwdFocused = true }
            } else {
                Button { pwd = value; editingPwd = true } label: {
                    if value.isEmpty {
                        Text("加提取码").font(.caption).foregroundStyle(Color.ink2)
                    } else {
                        // 带上「提取码」三个字，不然像一个随手贴的标签
                        HStack(spacing: 4) {
                            Text("提取码").font(.caption).foregroundStyle(Color.ink2)
                            Text(value).font(.mono).foregroundStyle(Color.clayInk)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(value.isEmpty ? "添加提取码" : "提取码 \(value)，点按修改")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(value.isEmpty && !editingPwd ? Color.fillMuted : Color.claySoft, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .expandedHitArea(9)
    }

    private var detectedMark: PlatformMark? {
        switch detected {
        case .share(let s): return .share(s.platform)
        case .video(let v): return .video(v.platform)
        case .github: return .github
        case .magnet: return .magnet
        case .direct, nil: return isKouling ? .share(isXunleiKouling && !QuarkKouling.mentionsQuarkOrUC(input) ? .xunlei : .quark) : nil
        }
    }

    private var detectionText: String {
        switch detected {
        case .share(let s): return s.platform.displayName
        case .video(let v):
            let count = batchLinks.count
            if count > 1 { return "识别到 \(count) 个视频链接 · 批量下载" }
            return v.platform.displayName + (input.count > v.url.count + 8 ? " · 已从文案里取出链接" : "")
        case .github(.file): return "GitHub 文件 · 直接下载"
        case .github(.account(let owner)): return "GitHub · \(owner) 的仓库"
        case .github: return "GitHub 仓库"
        case .direct: return "链接 · 直接下载或网页嗅探"
        case .magnet(let m): return m.displayName.isEmpty ? "磁力链接" : "磁力链接 · " + m.displayName
        case nil:
            guard isKouling else { return "没有识别到链接" }
            if QuarkKouling.mentionsQuarkOrUC(input) || !isXunleiKouling { return "夸克 / UC 口令" }
            return isQuarkKouling ? "迅雷 / 夸克口令" : "迅雷口令"
        }
    }

    // MARK: 首次使用

    /// 还没有任何收藏、最近记录与批量任务
    private var isFirstRun: Bool {
        app.batchJobs.isEmpty && app.bookmarks.bookmarks.isEmpty && app.bookmarks.history.isEmpty
    }

    // MARK: 剪贴板

    private var showsClipboardCard: Bool { clipboardOffer && trimmed.isEmpty && app.settings.clipboardHint }

    private var clipboardCard: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.fillMuted)
                .frame(width: 38, height: 38)
                .overlay { IconView(.paste, size: 20).foregroundStyle(Color.ink) }
            VStack(alignment: .leading, spacing: 2) {
                Text("剪贴板里有一个链接").font(.subheadline)
                Text("粘贴后自动识别并打开").font(.caption).foregroundStyle(Color.ink2)
            }
            Spacer(minLength: 0)
            // 系统粘贴控件：读取剪贴板不弹授权提示
            PasteLinkButton(action: { text in
                markClipboardHandled()
                open(text: text)
            }, onFailure: {
                app.show("没能从剪贴板取到链接，请长按输入框粘贴", error: true)
            })
            .labelStyle(.titleOnly)
            .buttonBorderShape(.capsule)
            // 系统粘贴按钮的文字固定是白色：深色模式下墨色是浅色，换成深暖灰，否则看不清（对比度不足时系统也会拒绝粘贴）
            .tint(Self.pasteTint)
            .controlSize(.small)
            Button { markClipboardHandled() } label: {
                IconView(.close, size: 12).frame(width: 36, height: 44).contentShape(Rectangle()).foregroundStyle(Color.ink3)
            }
            .accessibilityLabel("忽略")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .card()
    }

    private static let pasteTint = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x57524A) : UIColor(hex: 0x1F1E1B) })

    private func markClipboardHandled() {
        handledChange = UIPasteboard.general.changeCount
        clipboardOffer = false
    }

    private func checkClipboard() async {
        // 只探测「有没有链接」，不读取内容，不会触发系统的粘贴提示；处理过的同一份内容不再提示
        let board = UIPasteboard.general
        guard app.settings.clipboardHint, board.hasStrings, board.changeCount != handledChange else {
            clipboardOffer = false
            return
        }
        let pattern: PartialKeyPath<UIPasteboard.DetectedValues> = \.probableWebURL
        clipboardOffer = (try? await board.detectedPatterns(for: [pattern]))?.contains(pattern) ?? false
    }

    // MARK: 批量任务

    /// 批量下载任务：关掉进度页后从这里回去查看进度、继续或重试失败的
    private var batchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(title: "批量任务")
                if app.batchJobs.contains(where: { $0.finished && $0.failedCount == 0 }) {
                    Button("清除已完成") { withAnimation { app.batchJobs.removeAll { $0.finished && $0.failedCount == 0 } } }
                        .font(.subheadline)
                        .buttonStyle(TextLinkButtonStyle())
                }
            }
            VStack(spacing: 0) {
                let jobs = Array(app.batchJobs.reversed())
                ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                    BatchJobRow(job: job) { batchJob = job }
                        .contextMenu {
                            if job.running {
                                Button { job.cancel() } label: { Label { Text("停止") } icon: { Image(icon: .close) } }
                            } else if job.failedCount > 0 {
                                Button { job.retryFailed(app: app) } label: { Label { Text("重试失败的") } icon: { Image(icon: .refresh) } }
                            } else if !job.finished {
                                Button { job.start(app: app) } label: { Label { Text("继续") } icon: { Image(icon: .play) } }
                            }
                            if !job.running {
                                Button(role: .destructive) { withAnimation { app.batchJobs.removeAll { $0.id == job.id } } } label: {
                                    Label { Text("移除") } icon: { Image(icon: .trash) }
                                }
                            }
                        }
                    if index < jobs.count - 1 { RowDivider() }
                }
            }
            .card()
        }
    }

    // MARK: 收藏与最近

    private var bookmarkSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: "收藏")
                Button("全部") { showBookmarks = true }.font(.subheadline).buttonStyle(TextLinkButtonStyle())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(app.bookmarks.bookmarks.prefix(12)) { b in
                        Button { open(text: b.text) } label: {
                            VStack(alignment: .leading, spacing: 14) {
                                markView(for: b.text, size: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.title).font(.subheadline.weight(.medium)).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                                        .foregroundStyle(Color.ink)
                                    Text(b.source).font(.caption).foregroundStyle(Color.ink2).lineLimit(1)
                                }
                            }
                            .frame(width: min(bookmarkWidth, 260), alignment: .leading)
                            .padding(12)
                            .card()
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) { app.bookmarks.remove([b.id]) } label: {
                                Label { Text("取消收藏") } icon: { Image(icon: .trash) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(title: "最近解析")
                Button("清空") { confirmClearHistory = true }
                    .font(.subheadline)
                    .buttonStyle(TextLinkButtonStyle())
                    .rowDialog("清空最近记录？", isPresented: $confirmClearHistory, message: "收藏不受影响") {
                        Button("清空", role: .destructive) { withAnimation { app.bookmarks.clearHistory() } }
                    }
            }
            VStack(spacing: 0) {
                let items = Array(app.bookmarks.history.prefix(10))
                ForEach(Array(items.enumerated()), id: \.element.id) { index, h in
                    HistoryRow(item: h, progress: downloadProgress(for: h.text)) { open(text: h.text) }
                        .contextMenu {
                            Button { Clipboard.copy(h.text) } label: { Label { Text("复制链接") } icon: { Image(icon: .link) } }
                            Button {
                                app.bookmarks.add(title: h.title, text: h.text, source: h.source)
                                app.show("已收藏")
                            } label: {
                                Label { Text("收藏") } icon: { Image(icon: .star) }
                            }
                            Button(role: .destructive) { withAnimation { app.bookmarks.removeHistory(h.id) } } label: {
                                Label { Text("删除这条记录") } icon: { Image(icon: .trash) }
                            }
                        }
                    if index < items.count - 1 { RowDivider() }
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private func markView(for text: String, size: CGFloat) -> some View {
        if let mark = Self.mark(for: text) {
            PlatformGlyph(mark: mark, size: size).foregroundStyle(mark.isVideo ? Color.clayInk : Color.ink)
        } else {
            IconView(.link, size: size).foregroundStyle(Color.ink)
        }
    }

    /// 链接识别要跑几十条正则：按文本缓存，最近记录与收藏重绘时不再重复识别
    @MainActor private static var markCache: [String: PlatformMark?] = [:]

    @MainActor static func mark(for text: String) -> PlatformMark? {
        if let hit = markCache[text] { return hit }
        let mark: PlatformMark? = switch DetectedInput.detect(text) {
        case .share(let s): .share(s.platform)
        case .video(let v): .video(v.platform)
        case .github: .github
        default: nil
        }
        if markCache.count > 500 { markCache.removeAll() }
        markCache[text] = mark
        return mark
    }

    /// 某条记录对应分享的下载情况：(已完成, 总数)。读的是只在数量变化时更新的汇总，不随进度重绘
    private func downloadProgress(for text: String) -> (done: Int, total: Int)? {
        guard let share = Self.share(for: text),
              let key = app.downloads.shareKey(platform: share.platform, shareURL: share.url),
              let p = app.downloads.shareProgress[key] else { return nil }
        return (p.done, p.total)
    }

    /// 最近记录对应的分享链接：同样按文本缓存，输入框每敲一个字整页重绘时不再逐条跑正则
    @MainActor private static var shareCache: [String: ParsedShare?] = [:]

    @MainActor private static func share(for text: String) -> ParsedShare? {
        if let hit = shareCache[text] { return hit }
        let share = ShareLinkParser.parse(text)
        if shareCache.count > 500 { shareCache.removeAll() }
        shareCache[text] = share
        return share
    }

    // MARK: 动作

    private func consumePending() {
        if let t = app.pendingTorrent {
            app.pendingTorrent = nil
            torrentTarget = t
            return
        }
        guard let text = app.pendingInput else { return }
        app.pendingInput = nil
        // 分享扩展会顺手把链接放进剪贴板：已经打开了，就别再提示「剪贴板里有一个链接」
        markClipboardHandled()
        open(text: text)
    }

    private func open(text: String) {
        // 防御：pasteboard 缓存之类的 file:// 路径不是链接，绝不填进链接框
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !(trimmedText.lowercased().hasPrefix("file://") && !trimmedText.contains(where: \.isWhitespace)) else {
            app.show("没能从剪贴板取到链接，请长按输入框粘贴", error: true)
            return
        }
        input = text
        pwd = ""
        submit()
    }

    private func cancelWork() {
        workTask?.cancel()
        workTask = nil
        workID = nil
        working = false
        collectProgress = nil
        collectSnapshot = nil
        collectStopping = false
    }

    /// 解析失败时要不要给「去登录」：平台支持登录，且报错提到登录、还没登录或登录已失效
    private func loginSuggestion(for platform: VideoPlatform, message: String) -> AccountKind? {
        guard let kind = platform.accountKind else { return nil }
        let mentionsLogin = message.contains("登录") || message.localizedCaseInsensitiveContains("login")
        return mentionsLogin || !app.accounts.isLoggedIn(kind) || app.accounts.isExpired(kind) ? kind : nil
    }

    private func submit() {
        focused = false
        editingPwd = false
        guard let detected else {
            if isKouling { resolveKouling() }
            return
        }
        // 新的一次解析顶掉还没完成的上一次：免得旧结果晚到，又推出一页
        cancelWork()
        let links = batchLinks
        if case .video = detected, links.count > 1 {
            batchJob = app.startBatch(title: "批量下载 \(links.count) 个", entries: links.map { (title: "", url: $0) })
            input = ""
            return
        }
        switch detected {
        case .share(let share):
            guard share.platform.isResolvable else {
                app.show("暂不支持解析\(share.platform.displayName)", error: true)
                return
            }
            let effectivePwd = pwd.isEmpty ? share.pwd : pwd
            // 收藏/历史里保存的文本要带上手填的提取码，下次点开能直接解析
            var source = trimmed
            if let p = effectivePwd, !p.isEmpty, ShareLinkParser.parse(source)?.pwd != p { source += " 提取码：\(p)" }
            shareModel = ShareBrowserModel(app: app, share: share, pwd: effectivePwd, sourceText: source)
        case .video(let link):
            let text = input
            let progress = CollectionProgress()
            collectProgress = progress
            collectSnapshot = nil
            collectStopping = false
            run {
                // 翻页解析每拿到一页报一次进度：只留最新一条，显示在识别行
                let watcher = Task { @MainActor in
                    for await snapshot in progress.updates where collectProgress === progress {
                        withAnimation(.snappy) { collectSnapshot = snapshot }
                    }
                }
                defer {
                    watcher.cancel()
                    progress.finish()
                    if collectProgress === progress {
                        collectProgress = nil
                        collectSnapshot = nil
                        collectStopping = false
                    }
                }
                do {
                    let result = try await CollectionProgress.$current.withValue(progress) { try await parseVideo(link) }
                    try Task.checkCancellation()
                    guard !result.medias.isEmpty || !result.entries.isEmpty else { throw CloudnError("没有解析到可下载的媒体") }
                    app.bookmarks.record(title: result.title.isEmpty ? result.platform.displayName : result.title,
                                         text: text, source: result.platform.displayName)
                    videoResult = result
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // 专门的解析失败时，退一步用网页嗅探试试（短链展开到不支持的页面时，嗅探展开后的地址）；
                    // 需要登录 / 登录已失效的平台，同时给出「去登录」
                    guard !Task.isCancelled else { throw error }
                    let message = error.localizedDescription
                    let sniffURL = (error as? VideoParseError)?.sniffURL ?? link.url
                    sniffOffer = SniffOffer(url: sniffURL, message: message, text: text,
                                            loginKind: loginSuggestion(for: link.platform, message: message))
                }
            }
        case .github(let link):
            if case .file(let url, let name) = link {
                app.downloadGitHubFile(url: url, name: name)
                input = ""
            } else {
                app.bookmarks.record(title: trimmed, text: input, source: "GitHub")
                githubLink = link
            }
        case .magnet(let magnet):
            torrentTarget = TorrentTarget(magnet: magnet)
        case .direct(let url):
            if Self.mayBeWebPage(url) {
                run {
                    if try await Self.isWebPage(url) {
                        sniffTarget = SniffTarget(url: url)
                    } else {
                        enqueueDirect(url)
                    }
                }
            } else {
                enqueueDirect(url)
            }
        }
    }

    private func parseVideo(_ link: DetectedVideoLink) async throws -> VideoParseResult {
        #if DEBUG
        // 截图模式：解析中 / 解析失败等状态用演示结果（见 ScreenshotMode.swift）
        if let demo = try await ScreenshotMode.parse(link) { return demo }
        #endif
        let key = ParseCache.key(for: link, accounts: app.accounts)
        if let cached = ParseCache.shared.result(for: key) {
            Log.info("解析\(link.platform.displayName)：用 10 分钟内的上次结果")
            return cached
        }
        let result = try await app.videoService.parse(link)
        // 什么都没解析到的结果按失败处理，不缓存
        if !result.medias.isEmpty || !result.entries.isEmpty { ParseCache.shared.store(result, for: key) }
        return result
    }

    /// 地址没有文件扩展名，或扩展名是网页类（html / php …），可能是网页而不是文件
    private static func mayBeWebPage(_ url: String) -> Bool {
        guard let u = URL(string: url) else { return false }
        let ext = u.pathExtension.lowercased()
        return ext.isEmpty || ["html", "htm", "shtml", "php", "asp", "aspx", "jsp", "do", "action"].contains(ext)
    }

    /// 取开头一小段看是不是 HTML
    private static func isWebPage(_ url: String) async throws -> Bool {
        let head = try await HTTPClient.fetchPrefix(url, headers: [("User-Agent", VideoHTTP.uaIPhone)], limit: 2048)
        let text = String(decoding: head.data, as: UTF8.self).lowercased()
        return text.contains("<html") || text.contains("<!doctype html") || text.contains("<head")
    }

    private func enqueueDirect(_ url: String) {
        let name = URL(string: url).map { u -> String in
            let last = u.lastPathComponent.removingPercentEncoding ?? u.lastPathComponent
            return last.isEmpty || last == "/" ? (u.host ?? "download") : last
        } ?? "download"
        let kind: DownloadKind = url.lowercased().contains(".m3u8") ? .hls : .file
        app.downloads.enqueue(DownloadRequest(url: url, headers: ["User-Agent": VideoHTTP.uaChrome],
                                              fileName: kind == .hls ? (name as NSString).deletingPathExtension + ".mp4" : name,
                                              kind: kind, source: "直链"))
        app.show("已加入下载")
        input = ""
    }

    /// 后台执行一次解析；发送键变成可取消的进度环
    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        workTask?.cancel()
        working = true
        let id = UUID()
        workID = id
        workTask = Task { @MainActor in
            // 只有自己仍是当前这次解析时才收起进度环：被顶掉的旧任务晚结束，不能把新任务的进度环关掉
            defer {
                if workID == id {
                    working = false
                    workTask = nil
                    workID = nil
                }
            }
            do {
                try await operation()
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { app.show(error.localizedDescription, error: true) }
            }
        }
    }

    /// 中文口令：带夸克 / UC 标记的直接按夸克口令解析；否则先问迅雷，迅雷没有对应分享再按夸克 / UC 口令解析。
    /// 夸克 / UC 口令只能经第三方「星海」服务换取分享 ID（只发口令文字），没开「总是允许」时先征得同意
    private func resolveKouling(consented: Bool = false) {
        let text = input
        let quarkFirst = QuarkKouling.mentionsQuarkOrUC(text)
        let tryXunlei = !quarkFirst && XunleiKouling.looksLikeKouling(text)
        let canQuark = QuarkKouling.extract(text) != nil
        let allowed = app.settings.allowCommandService || consented
        run {
            var lastError: Error?
            if tryXunlei {
                do {
                    let url = try await XunleiKouling.resolve(text)
                    try Task.checkCancellation()
                    guard let share = ShareLinkParser.parse(url) else { throw CloudnError("口令对应的链接无法识别") }
                    shareModel = ShareBrowserModel(app: app, share: share, pwd: share.pwd, sourceText: url)
                    return
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    lastError = error
                }
            }
            guard canQuark else { throw lastError ?? CloudnError("无法识别该口令") }
            guard allowed else {
                askingKoulingConsent = true
                return
            }
            let url = try await QuarkKouling.resolve(text)
            try Task.checkCancellation()
            guard let share = ShareLinkParser.parse(url) else { throw CloudnError("口令对应的链接无法识别") }
            shareModel = ShareBrowserModel(app: app, share: share, pwd: share.pwd, sourceText: url)
        }
    }
}

/// 最近记录的一行：平台图标、标题、来源、下载情况
private struct HistoryRow: View {
    let item: Bookmark
    let progress: (done: Int, total: Int)?
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let mark = ResolveView.mark(for: item.text) {
                    PlatformTile(mark: mark, size: 36)
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.fillMuted).frame(width: 36, height: 36)
                        .overlay { IconView(.link, size: 18).foregroundStyle(Color.ink) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.body).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).foregroundStyle(Color.ink)
                    Text("\(item.source) · \(item.createdAt.formatted(.relative(presentation: .named)))")
                        .font(.caption).foregroundStyle(Color.ink2).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                }
                Spacer(minLength: 0)
                trailing
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var trailing: some View {
        if let progress {
            if progress.done == progress.total {
                IconView(.check, size: 18).foregroundStyle(Color.success).accessibilityLabel("已下载")
            } else {
                HStack(spacing: 5) {
                    ZStack {
                        Circle().stroke(Color.track, lineWidth: 2)
                        Circle().trim(from: 0, to: Double(progress.done) / Double(max(1, progress.total)))
                            .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 15, height: 15)
                    Text("\(progress.done)/\(progress.total)").font(.figuresSmall).foregroundStyle(.tint)
                }
            }
        } else {
            IconView(.chevronRight, size: 14).foregroundStyle(Color.ink3)
        }
    }
}

/// 批量任务的一行：标题、进度、失败数；点开回到进度页
private struct BatchJobRow: View {
    let job: BatchJob
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    if job.running {
                        ProgressRing(value: Double(job.doneCount + job.failedCount) / Double(max(1, job.items.count)), size: 22)
                    } else if job.failedCount > 0 {
                        IconView(.warning, size: 18).foregroundStyle(Color.clayInk)
                    } else if job.finished {
                        IconView(.checkCircle, size: 18).foregroundStyle(Color.success)
                    } else {
                        IconView(.clock, size: 18).foregroundStyle(Color.ink3)
                    }
                }
                .frame(width: 36, height: 36)
                .background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.title).font(.body).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).foregroundStyle(Color.ink)
                    Text(detail).font(.caption).foregroundStyle(job.failedCount > 0 ? Color.clayInk : Color.ink2)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
                Spacer(minLength: 0)
                IconView(.chevronRight, size: 14).foregroundStyle(Color.ink3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(job.title)，\(detail)")
    }

    private var detail: String {
        var text = "\(job.doneCount) / \(job.items.count) 已加入下载"
        if job.failedCount > 0 { text += " · \(job.failedCount) 个失败" }
        if job.running { text += " · 解析中…" } else if !job.finished { text += " · 已停止" }
        return text
    }
}

/// 一段输入的识别结果
private struct InputDetection {
    let detected: DetectedInput?
    /// 识别不出链接时：像迅雷口令 / 能取出夸克（UC）口令
    let xunlei: Bool
    let quark: Bool
    /// 识别成视频时，文本里所有视频链接（去重）
    let batchLinks: [String]

    @MainActor init(_ text: String) {
        let detected = DetectedInput.detect(text)
        self.detected = detected
        xunlei = detected == nil && XunleiKouling.looksLikeKouling(text)
        quark = detected == nil && QuarkKouling.extract(text) != nil
        if case .video = detected { batchLinks = ResolveView.videoLinks(in: text) } else { batchLinks = [] }
    }
}

/// 网页嗅探要打开的地址
private struct SniffTarget: Identifiable {
    let url: String
    var id: String { url }
}

/// 「去登录」之后要重新解析的链接；stamp 是登录前主账号的保存时间，用来判断是否真的重新登录了
private struct LoginRetry {
    let text: String
    let kind: AccountKind
    let stamp: Date?
}

/// 解析失败后的嗅探提议
private struct SniffOffer {
    let url: String
    let message: String
    /// 原始输入：登录后重新解析用
    var text = ""
    /// 可以就地登录的平台（需要登录 / 登录已失效时）
    var loginKind: AccountKind?
}

/// 系统粘贴按钮（链接版）。
/// Apple 文档：supportedContentTypes 是 exact UTI，PasteButton 只交付
/// 「最偏好的一种类型」的 provider（init(supportedContentTypes:payloadAction:)）。
/// 旧写法列了 [.plainText, .utf8PlainText, .text, .url] 再逐个 loadItem 猜类型，
/// 交付的 provider 只剩一种表示，loadItem 请求其它类型/父类型取不到，
/// 返回形态还可能是 NSAttributedString，旧清洗没处理，于是全平台都落空 toast；
/// 而 .url 优先时 loadItem(public.url) 又会把富文本剪贴板强制成
/// file:///var/mobile/Library/Caches/com.apple.Pasteboard/… 缓存路径（1.4.5 回归）。
/// 现写法：supportedContentTypes 只列 [.plainText, .url] 两种 exact 类型，
/// 回调里对每个 provider 依次用官方 loadObject(NSString/NSURL)（系统负责
/// 类型强制转换）、按 registeredTypeIdentifiers 的 exact identifier loadItem、
/// loadDataRepresentation 兜底，返回形态全处理（NSString/String/NSURL/URL/
/// Data/NSAttributedString），逐个候选清洗，file:// 一律丢弃继续试。
/// 仍是系统控件，用户点按才读取，不自动读剪贴板、不弹授权提示
private struct PasteLinkButton: View {
    let action: (String) -> Void
    let onFailure: () -> Void

    var body: some View {
        PasteButton(supportedContentTypes: [.plainText, .url]) { providers in
            Self.loadText(from: providers) { text in
                DispatchQueue.main.async {
                    if let text { action(text) } else { onFailure() }
                }
            }
        }
    }

    /// 逐个 provider、逐种取法尝试，拿到可用内容就停，全部落空才失败
    private static func loadText(from providers: [NSItemProvider], completion: @escaping (String?) -> Void) {
        func attempt(providerIndex: Int, step: Int) {
            guard providerIndex < providers.count else { completion(nil); return }
            let provider = providers[providerIndex]
            let next = { attempt(providerIndex: providerIndex, step: step + 1) }
            let finish: (String?) -> Void = { text in
                if let text { completion(text) } else { next() }
            }
            switch step {
            case 0:
                // 官方对象加载：NSString 的 readableTypeIdentifiers 含
                // public.utf8-plain-text / public.plain-text，系统做强制转换
                guard provider.canLoadObject(ofClass: NSString.self) else { next(); return }
                _ = provider.loadObject(ofClass: NSString.self) { string, _ in
                    finish(string.flatMap { usablePlainText($0 as String) })
                }
            case 1:
                guard provider.canLoadObject(ofClass: NSURL.self) else { next(); return }
                _ = provider.loadObject(ofClass: NSURL.self) { url, _ in
                    finish(url.flatMap { usableURL($0 as URL) })
                }
            case 2:
                // 按 provider 实际注册的 exact identifier 逐个 loadItem，
                // 文本/URL 类型优先，不请求父类型猜测
                let ids = provider.registeredTypeIdentifiers.sorted { rank($0) < rank($1) }
                loadItems(provider: provider, ids: ids, index: 0, finish: finish)
            case 3:
                let ids = provider.registeredTypeIdentifiers
                    .filter { isTextOrURLType($0) }
                    .sorted { rank($0) < rank($1) }
                loadData(provider: provider, ids: ids, index: 0, finish: finish)
            default:
                attempt(providerIndex: providerIndex + 1, step: 0)
            }
        }
        attempt(providerIndex: 0, step: 0)
    }

    private static func loadItems(provider: NSItemProvider, ids: [String], index: Int,
                                  finish: @escaping (String?) -> Void) {
        guard index < ids.count else { finish(nil); return }
        provider.loadItem(forTypeIdentifier: ids[index], options: nil) { item, _ in
            if let text = usableText(from: item) {
                finish(text)
            } else {
                loadItems(provider: provider, ids: ids, index: index + 1, finish: finish)
            }
        }
    }

    private static func loadData(provider: NSItemProvider, ids: [String], index: Int,
                                 finish: @escaping (String?) -> Void) {
        guard index < ids.count else { finish(nil); return }
        _ = provider.loadDataRepresentation(forTypeIdentifier: ids[index]) { data, _ in
            if let data, let text = usableText(from: data as NSData) {
                finish(text)
            } else {
                loadData(provider: provider, ids: ids, index: index + 1, finish: finish)
            }
        }
    }

    private static func isTextOrURLType(_ id: String) -> Bool {
        guard let type = UTType(id) else { return false }
        return type.conforms(to: .plainText) || type.conforms(to: .text) || type.conforms(to: .url)
    }

    /// 文本类排前面，URL 其次，其它最后
    private static func rank(_ id: String) -> Int {
        guard let type = UTType(id) else { return 3 }
        if type.conforms(to: .plainText) { return 0 }
        if type.conforms(to: .url) { return 1 }
        if type.conforms(to: .text) { return 2 }
        return 3
    }

    /// 把取到的载荷清洗成可用文本：URL 只认 http/https/magnet；
    /// 纯文本保留原文（分享文案、口令靠识别逻辑提取），但整段就是
    /// file:// 路径的丢弃，绝不填进链接框
    private static func usableText(from item: NSSecureCoding?) -> String? {
        switch item {
        case let attributed as NSAttributedString:
            return usablePlainText(attributed.string)
        case let url as NSURL:
            return usableURL(url as URL)
        case let string as NSString:
            return usablePlainText(string as String)
        case let data as NSData:
            let data = data as Data
            if let string = String(data: data, encoding: .utf8),
               let text = usablePlainText(string) {
                return text
            }
            // public.url 的 data 表示是 URL 的字节形式
            if let url = URL(dataRepresentation: data, relativeTo: nil) {
                return usableURL(url)
            }
            return nil
        default:
            return nil
        }
    }

    private static func usableURL(_ url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(),
              ["http", "https", "magnet"].contains(scheme) else { return nil }
        return url.absoluteString
    }

    private static func usablePlainText(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // 整段是一个 file:// 路径（pasteboard 缓存等）：不是链接，丢弃
        if trimmed.lowercased().hasPrefix("file://"), !trimmed.contains(where: \.isWhitespace) { return nil }
        return string
    }
}
