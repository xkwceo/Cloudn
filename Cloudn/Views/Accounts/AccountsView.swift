// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

struct AccountsView: View {
    @Environment(AppModel.self) private var app
    @State private var loginKind: AccountKind?
    @State private var manualKind: AccountKind?
    @State private var passwordKind: AccountKind?
    @State private var drivePlatform: SharePlatform?
    @State private var listKind: AccountKind?
    /// 在账号列表里点了「添加账号」：等列表收起（onDismiss）后再弹登录页
    @State private var addAfterList: AccountKind?
    @State private var logoutKind: AccountKind?
    @State private var exporting = false
    @State private var importing = false
    @State private var importData: ImportData?
    /// 容量：先显示上次缓存的，后台取到新的再替换（取失败保留旧值），避免进页面时整块消失再出现
    @State private var quotas: [String: CachedQuota] = CachedQuota.load()
    /// 上次取容量的时间与当时的账号：切回本页时 10 分钟内不重复请求
    @State private var quotaLoaded: (at: Date, key: String)?

    /// 顺序与显示由「排序与显示」决定（PlatformLayout）；不再折叠，没显示的从末尾的「更多」进去开
    @AppStorage("accounts.driveOrder") private var driveOrder = ""
    @AppStorage("accounts.videoOrder") private var videoOrder = ""
    @AppStorage("accounts.drivePinned") private var drivePinned = ""
    @AppStorage("accounts.videoPinned") private var videoPinned = ""
    @AppStorage("accounts.drivePinnedSet") private var drivePinnedSet = false
    @AppStorage("accounts.videoPinnedSet") private var videoPinnedSet = false
    @State private var layoutGroup: PlatformLayout.Group?
    @State private var showAllVideos = false
    @State private var showAllDrives = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private func hasAccount(_ kind: AccountKind) -> Bool { app.accounts.accounts[kind] != nil }

    private var allDrives: [AccountKind] { PlatformLayout.ordered(AccountKind.allCases.filter(\.isDrive), by: driveOrder) }
    private var videoKinds: [AccountKind] { PlatformLayout.ordered(AccountKind.allCases.filter { !$0.isDrive }, by: videoOrder) }

    private var shownDrives: [AccountKind] {
        drivePinnedSet ? allDrives.filter { PlatformLayout.split(drivePinned).contains($0.rawValue) }
            : PlatformLayout.defaultPinned(allDrives, drives: true, hidden: app.settings.hiddenDrives, hasAccount: hasAccount)
    }

    private var shownVideos: [AccountKind] {
        videoPinnedSet ? videoKinds.filter { PlatformLayout.split(videoPinned).contains($0.rawValue) }
            : PlatformLayout.defaultPinned(videoKinds, drives: false, hidden: [], hasAccount: hasAccount)
    }

    /// 账号有变（登录、退出、续期）时重新取容量
    private var accountsKey: String {
        app.accounts.accounts.sorted { $0.key.rawValue < $1.key.rawValue }
            .map { "\($0.key.rawValue)@\($0.value.updatedAt.timeIntervalSince1970)" }.joined(separator: ",")
    }


    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerRow
                    profileCard
                    if app.accounts.accounts.isEmpty { loginIntro }
                    accountGridSection(
                        title: "视频平台账号", total: videoKinds.count,
                        kinds: showAllVideos ? videoKinds : Array(shownVideos.prefix(8)),
                        expanded: showAllVideos,
                        toggle: { withAnimation(.snappy) { showAllVideos.toggle() } },
                        layout: { layoutGroup = .videos })
                    accountGridSection(
                        title: "网盘账号", total: allDrives.count,
                        kinds: showAllDrives ? allDrives : Array(shownDrives.prefix(4)),
                        expanded: showAllDrives,
                        toggle: { withAnimation(.snappy) { showAllDrives.toggle() } },
                        layout: { layoutGroup = .drives })
                    NavigationLink { SettingsView() } label: {
                        HStack(spacing: 12) {
                            GradientIconTile(icon: .sliders, palette: 0, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("设置").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                                Text("下载与外观设置").font(.caption).foregroundStyle(Color.ink2)
                            }
                            Spacer()
                            IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3)
                        }
                        .padding(14)
                        .card(radius: 20)
                        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    VStack(spacing: 0) {
                        Button { exporting = true } label: { linkRow(.share, "导出登录凭据（加密备份）", palette: 1) }
                            .disabled(app.accounts.accounts.isEmpty)
                            .opacity(app.accounts.accounts.isEmpty ? 0.4 : 1)
                        RowDivider(leading: 52)
                        Button { importing = true } label: { linkRow(.save, "从备份导入", palette: 3) }
                    }
                    .buttonStyle(.plain)
                    .card()
                    HStack(alignment: .top, spacing: 8) {
                        IconView(.lock, size: 14)
                        Text("登录凭据只保存在本机钥匙串，只用于向对应平台发起请求。")
                    }
                    .font(.caption)
                    .foregroundStyle(Color.ink3)
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .readableWidth()
            }
            .background(GlassBackground())
            .onChange(of: loggedKinds) { old, new in
                // 自定义过显示哪些：新登录的平台自动显示，免得登录完找不到
                let added = new.subtracting(old)
                guard !added.isEmpty else { return }
                if drivePinnedSet { drivePinned = (PlatformLayout.split(drivePinned) + added.filter(\.isDrive).map(\.rawValue)).joined(separator: ",") }
                if videoPinnedSet { videoPinned = (PlatformLayout.split(videoPinned) + added.filter { !$0.isDrive }.map(\.rawValue)).joined(separator: ",") }
            }
            .task(id: accountsKey) { await refreshStatus() }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $layoutGroup) { PlatformLayoutView(group: $0) }
            .sheet(isPresented: $exporting) { AuthExportView() }
            .sheet(item: $importData) { AuthImportView(data: $0.data) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .json]) { result in
                guard case .success(let url) = result else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    importData = ImportData(data: data)
                } else {
                    app.show("无法读取所选文件", error: true)
                }
            }
            // 登录页没登成就关掉：撤销「添加账号」标记，免得之后别处重新登录被当成附加账号、主账号不更新
            .sheet(item: $loginKind, onDismiss: clearPendingAdd) { kind in
                if let provider = kind.oauth {
                    OAuthLoginView(kind: kind, provider: provider)
                } else {
                    WebLoginView(kind: kind)
                }
            }
            .sheet(item: $manualKind, onDismiss: clearPendingAdd) { kind in
                if kind == .webdav { WebDAVLoginView() } else { ManualCookieView(kind: kind) }
            }
            .sheet(item: $passwordKind, onDismiss: clearPendingAdd) { kind in
                PasswordLoginView(kind: kind)
            }
            .navigationDestination(item: $drivePlatform) { MyDriveView(platform: $0) }
            // 同一时刻只能展示一个 sheet：列表完全收起后再弹登录页（固定延时在慢设备上会赶在收起之前，登录页弹不出来）
            .sheet(item: $listKind, onDismiss: {
                guard let add = addAfterList else { return }
                addAfterList = nil
                app.accounts.pendingAdd = add
                startLogin(add)
            }) { kind in
                AccountListView(kind: kind) { add in
                    addAfterList = add
                    listKind = nil
                }
            }
        }
    }

    /// 标题行：我的 + 右上调节滑杆玻璃圆钮
    private var headerRow: some View {
        HStack {
            Text("我的").font(.pageTitle).foregroundStyle(Color.ink)
            Spacer()
            NavigationLink { SettingsView() } label: {
                IconView(.sliders, size: 20)
                    .foregroundStyle(Color(hex: 0x0D9488))
                    .frame(width: 40, height: 40)
                    .background(Color.surface, in: Circle())
                    .overlay { Circle().strokeBorder(Color.hairline, lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
        }
    }

    /// 账号小格子区（效果图 4 列）：标题 + 「全部 N 个 ›」展开/收起
    private func accountGridSection(title: String, total: Int, kinds: [AccountKind],
                                    expanded: Bool, toggle: @escaping () -> Void,
                                    layout: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(title: title)
                Button(expanded ? "收起" : "全部 \(total) 个 ›", action: toggle)
                    .font(.subheadline).buttonStyle(TextLinkButtonStyle())
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 2 : 4),
                      spacing: 10) {
                ForEach(kinds) { accountCell($0) }
            }
            if expanded {
                Button("排序与显示…", action: layout)
                    .font(.footnote).buttonStyle(TextLinkButtonStyle())
            }
        }
    }

    /// 账号小格：真实 logo + 名字 + 登录绿点/未登录灰点；点按登录或进详情，长按全部操作
    private func accountCell(_ kind: AccountKind) -> some View {
        let account = app.accounts.accounts[kind]
        let expired = app.accounts.isExpired(kind)
        return Menu {
            accountMenu(kind)
        } label: {
            VStack(spacing: 6) {
                PlatformGlyph(mark: .account(kind), size: 30)
                    .frame(height: 36)
                    .opacity(account == nil ? 0.75 : 1)
                Text(shortName(kind))
                    .font(.caption.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .padding(.horizontal, 2)
            .card(radius: 18)
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(account == nil ? Color.ink3.opacity(0.45)
                          : (expired ? Color.clayInk : Color.success))
                    .frame(width: 8, height: 8)
                    .overlay { Circle().stroke(Color.white, lineWidth: 1.5) }
                    .padding(8)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
        } primaryAction: {
            if account == nil || expired {
                app.accounts.pendingAdd = nil
                startLogin(kind)
            } else if let platform = kind.drivePlatform, app.resolvers.manager(for: platform) != nil {
                drivePlatform = platform
            } else {
                listKind = kind
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(kind.displayName)，\(account == nil ? "未登录，点按登录" : (expired ? "登录已失效，点按重新登录" : "已登录 \(account?.nickname ?? "")"))")
        .modifier(LogoutDialog(kind: kind, logoutKind: $logoutKind))
    }

    /// 格子里用短名：夸克 / 百度 / 阿里 / 迅雷（全名在详情与读屏里）
    private func shortName(_ kind: AccountKind) -> String {
        var name = kind.displayName
        for suffix in ["网盘", "云盘", "云端硬盘"] where name.hasSuffix(suffix) && name.count > suffix.count {
            name = String(name.dropLast(suffix.count))
            break
        }
        return name == "Google " ? "Google" : name
    }

    private var loggedKinds: Set<AccountKind> { Set(app.accounts.accounts.keys) }

    /// 一个账号都没登录时：说清不登录也能用，登录了能多做什么
    private var loginIntro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("不登录也能解析大部分公开链接").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            Text("登录网盘后可下载大文件、转存到自己的网盘；登录视频平台可获取更高清晰度和需要登录才能看的内容。凭据只保存在本机。")
                .font(.footnote)
                .foregroundStyle(Color.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    /// 个人卡：新 logo + 支持平台数
    private var profileCard: some View {
        HStack(spacing: 14) {
            Image("Logo")
                .resizable()
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1) }
            VStack(alignment: .leading, spacing: 3) {
                Text("Vortex").font(.title3.weight(.bold)).foregroundStyle(Color.ink)
                Text("支持平台 \(VideoPlatform.allCases.count + SharePlatform.allCases.count)+ · 一站解析下载")
                    .font(.caption).foregroundStyle(Color.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
        .accessibilityElement(children: .combine)
    }

    private func linkRow(_ icon: Icon, _ title: String, palette: Int = 0) -> some View {
        HStack(spacing: 12) {
            GradientIconTile(icon: icon, palette: palette, size: 34)
            Text(title).foregroundStyle(Color.ink)
            Spacer()
            IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func accountMenu(_ kind: AccountKind) -> some View {
        if app.accounts.accounts[kind] == nil {
            loginOptions(kind)
            Divider()
            Button { layoutGroup = kind.isDrive ? .drives : .videos } label: { Label("排序与显示…", systemImage: "arrow.up.arrow.down") }
        } else {
            if let account = app.accounts.accounts[kind] {
                let count = app.accounts.count(for: kind)
                let quota = kind.drivePlatform.flatMap { quotas[$0.rawValue] }
                    .flatMap { $0.owner == account.nickname ? $0.quota : nil }
                Button {} label: {
                    Label(quota.map { "\(account.nickname) · \(ByteFormat.string($0.used)) / \(ByteFormat.string($0.total))" }
                          ?? (account.nickname + (count > 1 ? " 等 \(count) 个账号" : "")), glyph: .user)
                }
                .disabled(true)
            }
            if let platform = kind.drivePlatform, app.resolvers.manager(for: platform) != nil {
                Button { drivePlatform = platform } label: { Label("我的网盘", glyph: .cloud) }
            }
            Button { listKind = kind } label: { Label("账号管理 / 添加账号", glyph: .user) }
            Button { layoutGroup = kind.isDrive ? .drives : .videos } label: { Label("排序与显示…", systemImage: "arrow.up.arrow.down") }
            Button { Task { await checkNow(kind) } } label: { Label("检查登录状态", glyph: .check) }
            Menu { loginOptions(kind) } label: { Label("重新登录", glyph: .refresh) }
            Button(role: .destructive) { logoutKind = kind } label: { Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right") }
        }
    }

    /// 进入本页时：取容量（10 分钟内不重复），取到容量的网盘即视为登录有效；
    /// 其余已登录的平台按 6 小时一次的频率检测登录态
    private func refreshStatus() async {
        let key = accountsKey
        if let loaded = quotaLoaded, loaded.key == key, Date().timeIntervalSince(loaded.at) < 600 {
            // 容量不重取
        } else {
            let fresh = await loadQuotas()
            quotaLoaded = (Date(), key)
            for kind in AccountKind.allCases {
                if let platform = kind.drivePlatform, fresh.contains(platform) { app.accounts.recordHealth(kind, valid: true) }
            }
        }
        await app.accounts.checkHealth(AccountKind.allCases, resolvers: app.resolvers)
    }

    private func checkNow(_ kind: AccountKind) async {
        let result = await app.accounts.checkHealth([kind], resolvers: app.resolvers, force: true)[kind]
        switch result {
        case .valid: app.show("\(kind.displayName)登录有效")
        case .expired: app.show("\(kind.displayName)登录已失效，请重新登录", error: true)
        case .unreachable: app.show("连不上\(kind.displayName)，请检查网络后再试", error: true)
        case nil: break
        }
    }

    /// 已登录网盘的容量（并发取）；返回这次取到的平台。取不到的保留上次的值，退出登录的去掉
    @discardableResult
    private func loadQuotas() async -> Set<SharePlatform> {
        let targets = AccountKind.allCases.compactMap { kind -> (SharePlatform, String, DriveManager)? in
            guard kind.isDrive, let account = app.accounts.accounts[kind], let platform = kind.drivePlatform,
                  let manager = app.resolvers.manager(for: platform) else { return nil }
            return (platform, account.nickname, manager)
        }
        var result = quotas.filter { key, _ in targets.contains { $0.0.rawValue == key } }
        var fresh = Set<SharePlatform>()
        await withTaskGroup(of: (SharePlatform, String, DriveQuota?).self) { group in
            for (platform, owner, manager) in targets {
                group.addTask { (platform, owner, await manager.quota()) }
            }
            for await (platform, owner, quota) in group {
                guard let quota else { continue }
                result[platform.rawValue] = CachedQuota(used: quota.used, total: quota.total, owner: owner)
                fresh.insert(platform)
            }
        }
        if result != quotas {
            quotas = result
            CachedQuota.save(result)
        }
        return fresh
    }

    @ViewBuilder
    private func loginOptions(_ kind: AccountKind) -> some View {
        if kind == .webdav {
            Button { app.accounts.pendingAdd = nil; manualKind = kind } label: { Label("连接服务器", glyph: .link) }
        } else {
            if let provider = kind.passwordLogin {
                Button { app.accounts.pendingAdd = nil; passwordKind = kind } label: {
                    Label(provider.supportsSMS ? "账号密码 / 短信登录" : "账号密码登录", glyph: .user)
                }
            }
            if kind.supportsWebLogin {
                Button { app.accounts.pendingAdd = nil; loginKind = kind } label: { Label("网页登录", glyph: .link) }
            }
            Button { app.accounts.pendingAdd = nil; manualKind = kind } label: { Label("手动粘贴凭据", glyph: .paste) }
        }
    }

    private func clearPendingAdd() {
        app.accounts.pendingAdd = nil
    }


    /// 首选方式：网页登录 → 应用内账号密码 → 手动粘贴
    private func startLogin(_ kind: AccountKind) {
        if kind == .webdav { manualKind = kind; return }
        if kind.oauth != nil { loginKind = kind; return }
        if kind.prefersPasswordLogin { passwordKind = kind; return }
        if kind.supportsWebLogin { loginKind = kind } else if kind.passwordLogin != nil { passwordKind = kind } else { manualKind = kind }
    }
}

/// 按平台选首选的登录方式：网页登录 → 应用内账号密码 → 手动粘贴。供其他页面就地弹出登录，不必跳到「我的」
/// 登录方式选择（效果图）：大 logo + 平台名 + 三种方式卡
struct LoginMethodView: View {
    let kind: AccountKind
    let onPick: (LoginRoute) -> Void
    @Environment(\.dismiss) private var dismiss

    enum LoginRoute { case web, password, manual }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    PlatformTile(mark: .account(kind), size: 96)
                        .padding(.top, 12)
                    VStack(spacing: 5) {
                        Text("登录\(kind.displayName)")
                            .font(.pageTitle).foregroundStyle(Color.ink)
                        Text(kind.benefit)
                            .font(.subheadline).foregroundStyle(Color.ink2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(spacing: 10) {
                        if kind.supportsWebLogin {
                            methodCard(.web, .cloud, 0, "网页登录", "在应用内打开官方登录页", recommended: !kind.prefersPasswordLogin)
                        }
                        if kind.passwordLogin != nil {
                            methodCard(.password, .lock, 3, "账号密码 / 短信验证码", "用账号密码或短信直接登录",
                                       recommended: kind.prefersPasswordLogin)
                        }
                        methodCard(.manual, .text, 1, "手动粘贴凭据", "从浏览器复制 Cookie 粘贴", recommended: false)
                    }
                    HStack(alignment: .top, spacing: 8) {
                        IconView(.lock, size: 15).foregroundStyle(Color.ink3)
                        Text("凭据只存本机钥匙串，只发给\(kind.displayName)，不经过第三方服务器。")
                            .font(.footnote).foregroundStyle(Color.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 2)
                    Button("暂不登录") { dismiss() }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(TextLinkButtonStyle())
                        .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
                .readableWidth()
            }
            .background(GlassBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { IconView(.close, size: 14).foregroundStyle(Color.ink) }
                        .accessibilityLabel("关闭")
                }
            }
        }
    }

    private func methodCard(_ route: LoginRoute, _ icon: Icon, _ palette: Int,
                            _ title: String, _ detail: String, recommended: Bool) -> some View {
        Button { onPick(route) } label: {
            HStack(spacing: 12) {
                GradientIconTile(icon: icon, palette: palette, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        if recommended {
                            Text("推荐").font(.caption2.weight(.bold)).foregroundStyle(Color.white)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Color.brandGradient, in: Capsule())
                        }
                    }
                    Text(detail).font(.caption).foregroundStyle(Color.ink2)
                }
                Spacer(minLength: 0)
                IconView(.chevronRight, size: 13).foregroundStyle(Color.ink3)
            }
            .padding(14)
            .card(radius: 20)
            .overlay {
                if recommended {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(hex: 0x0D9488).opacity(0.5), lineWidth: 1.5)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct LoginSheet: View {
    let kind: AccountKind
    @State private var route: LoginMethodView.LoginRoute?

    var body: some View {
        if kind == .webdav {
            WebDAVLoginView()
        } else if let provider = kind.oauth {
            OAuthLoginView(kind: kind, provider: provider)
        } else if let route {
            switch route {
            case .web: WebLoginView(kind: kind)
            case .password: PasswordLoginView(kind: kind)
            case .manual: ManualCookieView(kind: kind)
            }
        } else {
            LoginMethodView(kind: kind) { route = $0 }
        }
    }
}

/// 退出登录确认，挂在对应平台的卡片 / 行上
private struct LogoutDialog: ViewModifier {
    let kind: AccountKind
    @Binding var logoutKind: AccountKind?
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        // 退出会删掉该平台的全部账号（含附加账号），有多个时把数量说清楚
        let count = app.accounts.count(for: kind)
        return content.rowDialog("退出\(kind.displayName)？", isPresented: presenting($logoutKind) { $0 == kind },
                                 message: count > 1 ? "将删除本机保存的 \(count) 个\(kind.displayName)账号的登录凭据" : "将删除本机保存的登录凭据") {
            Button("退出登录", role: .destructive) { Task { await app.accounts.logout(kind) } }
        }
    }
}

/// 手动粘贴 Cookie（网页登录走不通时的兜底）
struct ManualCookieView: View {
    let kind: AccountKind
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var cookie = ""
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField(kind.manualPlaceholder, text: $cookie, axis: .vertical)
                            .lineLimit(4...10)
                            .font(.mono)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } footer: {
                        Text(kind.manualHint)
                    }
                    if let error {
                        Section { Text(error).foregroundStyle(Color.clayInk) }
                    }
                }
                .listRowBackground(Color.surface)
            }
            .paperList()
            .navigationTitle("\(kind.displayName)凭据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { Spinner() } else {
                        Button("保存") {
                            guard !saving else { return }
                            saving = true
                            error = nil
                            let value = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
                            Task {
                                defer { saving = false }
                                if let name = await app.accounts.login(kind, cookie: value) {
                                    app.show("已登录：\(name)")
                                    dismiss()
                                } else {
                                    error = "凭据无效或已过期，请重新复制"
                                }
                            }
                        }
                        .disabled(cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        // 校验途中不让下滑关掉（结果回来时页面已不在）
        .interactiveDismissDisabled(saving)
    }
}

struct ImportData: Identifiable {
    let id = UUID()
    let data: Data
}

extension AccountKind {
    /// 对应的网盘平台（视频账号为 nil）
    var drivePlatform: SharePlatform? { SharePlatform.allCases.first { $0.accountKind == self } }
}

/// 网盘容量缓存（按平台，记下属于哪个账号，换账号后不显示旧的）
struct CachedQuota: Codable, Equatable {
    var used: Int64
    var total: Int64
    var owner: String

    var quota: DriveQuota { DriveQuota(used: used, total: total) }

    private static let key = "accounts.quotaCache"

    static func load() -> [String: CachedQuota] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([String: CachedQuota].self, from: data)) ?? [:]
    }

    static func save(_ value: [String: CachedQuota]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
