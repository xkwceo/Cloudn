// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI
import UIKit

// MARK: - 色彩：青瓷玻璃

/// 浅色 / 深色两套取值的动态颜色
private func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
}

/// 带透明度的动态颜色（玻璃层用）
private func dynamicAlpha(_ light: UInt32, _ lightAlpha: CGFloat, _ dark: UInt32, _ darkAlpha: CGFloat) -> Color {
    Color(UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(hex: dark, alpha: darkAlpha) : UIColor(hex: light, alpha: lightAlpha)
    })
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// 正文墨色（给 UIKit 视图用，取值与 Color.ink 一致）
    static let cloudnInk = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xEDF7F2) : UIColor(hex: 0x17352E) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    /// 页面底色
    static let paper = dynamic(0xDDEFE6, 0x0B1A1E)
    /// 卡片
    static let surface = dynamicAlpha(0xFFFFFF, 0.66, 0xFFFFFF, 0.14)
    /// 图标底、输入框底等弱填充
    static let fillMuted = dynamicAlpha(0xFFFFFF, 0.38, 0xFFFFFF, 0.07)
    /// 1pt 细线
    static let hairline = dynamicAlpha(0xFFFFFF, 0.70, 0xFFFFFF, 0.20)
    /// 卡片内分隔线（比外框更淡）
    static let divider = dynamicAlpha(0x5A756C, 0.22, 0xFFFFFF, 0.10)
    /// 进度条 / 进度环的底轨：比细线深一级，在卡片上看得出来；强调色进度对它仍有 3:1 以上
    static let track = dynamicAlpha(0x5A756C, 0.35, 0xFFFFFF, 0.18)
    static let ink = dynamic(0x17352E, 0xEDF7F2)
    static let ink2 = dynamic(0x3D5A52, 0xB7D2C8)
    /// 三级文字：对纸色、卡片底的对比度在两种外观下都不低于 4.5:1
    static let ink3 = dynamic(0x527068, 0x8FB0A4)
    /// 平台图标底（玻璃白）与强调青
    static let claySoft = dynamicAlpha(0xFFFFFF, 0.45, 0xFFFFFF, 0.09)
    static let clayInk = dynamic(0x0D7A6E, 0x5EEAD4)
    /// 主按钮渐变（青绿 → 蓝）
    static let brandGradient = LinearGradient(colors: [Color(hex: 0x0D9488), Color(hex: 0x0284C7)],
                                              startPoint: .leading, endPoint: .trailing)
    /// 滑动操作按钮的底色：系统在上面画白字，深浅色下都要够深（clayInk / ink2 在深色下偏浅，白字看不清）
    static let swipeDestructive = dynamic(0xC2410C, 0x9A4A2A)
    static let swipeNeutral = dynamic(0x66625A, 0x5A554C)
    static let swipePositive = dynamic(0x3F7D52, 0x3E7350)
    static let success = dynamic(0x16A34A, 0x4ADE80)
}

// MARK: - 字体

extension Font {
    /// 大标题：系统粗黑体（定版效果图），跟随动态字号
    static func serif(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .system(size: size, weight: .bold, design: .default)
    }

    static let pageTitle = Font.system(size: 29, weight: .bold)
    static let cardTitle = Font.system(size: 17, weight: .semibold)
    /// 链接、提取码、直链、哈希、分支名这类「原样照抄」的字符串。数字不用它：等宽字体排中文字距很松
    static let mono = Font.system(.footnote, design: .monospaced)
    static let monoSmall = Font.system(.caption, design: .monospaced)
    /// 大小、速度、时长、计数：系统字体 + 等宽数字（变化时不跳动），和中文排在一起字距正常
    static let figures = Font.footnote.monospacedDigit()
    static let figuresSmall = Font.caption.monospacedDigit()
}

enum Typeface {
    static let serifName = "NotoSerifSC-SemiBold"

    /// 导航栏标题用系统粗黑体，与页面大标题一致
    static func applyNavigationBarFonts() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 29, weight: .bold)]
        bar.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
    }
}

// MARK: - 图标

enum Icon: String {
    case link, arrowUp = "arrow-up", plus, paste, download, folder, file, video, image, music, archive, doc, text, cloud, star
    case save, user, gear, search, clock, check, checkCircle = "check-circle", chevronRight = "chevron-right", pause, play
    case close, trash, lock, refresh, pencil, folderPlus = "folder-plus", move, share, eye, warning, filter, branch, tag, more, magnet, sliders
}

extension Image {
    /// 应用内线性图标（模板渲染，跟随前景色）
    init(icon: Icon) { self.init("i.\(icon.rawValue)") }
}

/// 统一尺寸的线性图标
struct IconView: View {
    let icon: Icon
    var size: CGFloat = 20

    init(_ icon: Icon, size: CGFloat = 20) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Image(icon: icon).resizable().scaledToFit().frame(width: size, height: size)
    }
}

// MARK: - 平台标识

/// 平台图标资源名与类别（网盘暖灰底 / 视频平台陶土浅底）
struct PlatformMark: Equatable {
    let name: String
    let isVideo: Bool

    static func share(_ p: SharePlatform) -> PlatformMark { PlatformMark(name: p.rawValue, isVideo: false) }
    static func video(_ p: VideoPlatform) -> PlatformMark { PlatformMark(name: p.rawValue, isVideo: true) }
    static let github = PlatformMark(name: "github", isVideo: false)
    static let magnet = PlatformMark(name: "magnet", isVideo: false)

    static func account(_ kind: AccountKind) -> PlatformMark {
        PlatformMark(name: kind.rawValue, isVideo: !kind.isDrive)
    }

    /// 下载任务的来源文字（平台显示名）→ 平台标识，下载行显示真实 logo 用
    static func fromSource(_ source: String) -> PlatformMark? {
        if source == "GitHub" { return .github }
        if source == "磁力链接" { return .magnet }
        if let v = VideoPlatform.allCases.first(where: { $0.displayName == source }) { return .video(v) }
        if let d = SharePlatform.allCases.first(where: { $0.displayName == source }) { return .share(d) }
        return nil
    }

    /// 线性在 Platforms/p.*，实心在 PlatformsSolid/ps.*
    func asset(_ style: PlatformIconStyle) -> String { (style == .solid ? "ps." : "p.") + name }

    /// 品牌色（实心 logo 前景）；没登记的平台用青瓷青
    var brandColor: Color {
        switch name {
        case "douyin", "tiktok", "twitter", "threads": return dynamic(0x161823, 0xF2F5F4)
        case "kuaishou": return Color(hex: 0xFF4906)
        case "bilibili": return Color(hex: 0xFB7299)
        case "xiaohongshu": return Color(hex: 0xFF2442)
        case "youtube": return Color(hex: 0xFF0033)
        case "instagram": return Color(hex: 0xD62976)
        case "weibo": return Color(hex: 0xE6162D)
        case "zhihu": return Color(hex: 0x0066FF)
        case "pixiv": return Color(hex: 0x0096FA)
        case "reddit": return Color(hex: 0xFF4500)
        case "facebook": return Color(hex: 0x1877F2)
        case "twitch": return Color(hex: 0x9146FF)
        case "pinterest": return Color(hex: 0xE60023)
        case "quark": return Color(hex: 0x2563EB)
        case "baidu": return Color(hex: 0x306EFF)
        case "aliyun": return Color(hex: 0x6366F1)
        case "xunlei": return Color(hex: 0x3B82F6)
        case "uc": return Color(hex: 0xF97316)
        case "pan123": return Color(hex: 0x0EA5E9)
        case "pan115": return dynamic(0x334155, 0xCBD5E1)
        case "onedrive": return Color(hex: 0x0284C7)
        case "gdrive": return Color(hex: 0x16A34A)
        case "dropbox": return Color(hex: 0x0061FF)
        case "pikpak": return Color(hex: 0x7C3AED)
        case "cloud189": return Color(hex: 0xDC2626)
        case "c139": return Color(hex: 0x0891B2)
        case "github": return dynamic(0x1F2328, 0xF2F5F4)
        default: return Color(hex: 0x0F766E)
        }
    }
}

/// 平台图标方块
struct PlatformTile: View {
    let mark: PlatformMark
    var size: CGFloat = 36
    var dimmed = false
    var badge = false
    @AppStorage(PlatformIconStyle.key) private var style: PlatformIconStyle = .solid

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
            .fill(mark.isVideo ? Color.claySoft : Color.fillMuted)
            .overlay { RoundedRectangle(cornerRadius: size * 0.29, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1) }
            .frame(width: size, height: size)
            .overlay {
                // 实心图形视觉上更重，略缩一点与线性对齐
                Image(mark.asset(style))
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * (style == .solid ? 0.54 : 0.58), height: size * (style == .solid ? 0.54 : 0.58))
                    .foregroundStyle(mark.brandColor)
                    .opacity(dimmed ? 0.55 : 1)
            }
            .overlay(alignment: .bottomTrailing) {
                if badge {
                    Circle()
                        .fill(Color.success)
                        .frame(width: size * 0.34, height: size * 0.34)
                        .overlay { Image(icon: .check).resizable().scaledToFit().padding(size * 0.08).foregroundStyle(Color.surface) }
                        .overlay { Circle().stroke(Color.surface, lineWidth: 2) }
                        .offset(x: size * 0.08, y: size * 0.08)
                }
            }
            .accessibilityHidden(true)
    }
}

/// 行内小图标（标签、说明文字里）
struct PlatformGlyph: View {
    let mark: PlatformMark
    var size: CGFloat = 14
    @AppStorage(PlatformIconStyle.key) private var style: PlatformIconStyle = .solid

    var body: some View {
        Image(mark.asset(style)).resizable().scaledToFit().frame(width: size, height: size)
            .foregroundStyle(mark.brandColor).accessibilityHidden(true)
    }
}

typealias Glyph = Icon

extension Label where Title == Text, Icon == Image {
    /// 用线性图标集的 Label（菜单、按钮）
    init(_ title: String, glyph: Glyph) {
        self.init { Text(title) } icon: { Image(icon: glyph) }
    }
}

// MARK: - 卡片与列表

extension View {
    /// 卡片：玻璃拟态——半透明白 + 高光描边 + 柔影。
    /// 不用实时毛玻璃材质：每张卡一个 backdrop blur，切页/滚动时整屏重算，
    /// 真机表现为残影卡顿；半透明白底在渐变背景上视觉接近，渲染便宜得多
    func card(radius: CGFloat = 20, padding: CGFloat? = nil) -> some View {
        self
            .padding(padding ?? 0)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0.15)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1)
            }
            .shadow(color: Color(hex: 0x468273).opacity(0.12), radius: 8, y: 4)
    }

    /// List / Form 放到纸色底上
    func paperList() -> some View {
        self.scrollContentBackground(.hidden).background(GlassBackground())
    }

    /// 列表分组行：卡片底色 + 淡分隔线
    func paperRow() -> some View {
        self.listRowBackground(Color.surface).listRowSeparatorTint(Color.divider)
    }

    /// iPad 等宽屏上把主内容收窄并居中，避免一行拉得过长；iPhone 宽度不到上限，不受影响
    func readableWidth(_ maxWidth: CGFloat = 700) -> some View {
        self.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }

    /// 点按区域上下（左右）各扩出一截、外观与布局不变：小胶囊、文字按钮也有 44pt 高的点按区域
    func expandedHitArea(_ vertical: CGFloat, horizontal: CGFloat = 0) -> some View {
        self
            .padding(.vertical, vertical)
            .padding(.horizontal, horizontal)
            .contentShape(Rectangle())
            .padding(.vertical, -vertical)
            .padding(.horizontal, -horizontal)
    }

    /// 浮层阴影（菜单、操作栏、Toast）：浅色是淡淡的暖棕，深色底上暖棕看不出来，改用更深的黑影把浮层托起来
    func floatingShadow() -> some View {
        self.shadow(color: Color.floatingShadow, radius: 6, y: 3)
    }

    /// 底部悬浮栏纸色衬底：向上柔化过渡、向下铺满底部安全区，避免滚动列表与平台图标穿透到悬浮标签栏后面
    func bottomBarBackdrop() -> some View {
        self.background(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.paper.opacity(0), Color.paper], startPoint: .top, endPoint: .bottom)
                    .frame(height: 16)
                Color.paper
            }
            .padding(.top, -12)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }
}

private extension Color {
    static let floatingShadow = Color(UIColor {
        $0.userInterfaceStyle == .dark
            ? UIColor(white: 0, alpha: 0.45)
            : UIColor(red: 0.24, green: 0.18, blue: 0.12, alpha: 0.10)
    })
}

extension View {
    /// 确认框挂在触发它的那一行 / 那张卡片上：iOS 26 起确认框是指向来源视图的气泡，挂在整页上会跑到屏幕顶部
    func rowDialog<A: View>(_ title: String, isPresented: Binding<Bool>, message: String? = nil,
                            @ViewBuilder actions: () -> A) -> some View {
        let content = actions()
        return confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible) {
            content
        } message: {
            if let message { Text(message) }
        }
    }
}

/// 可选状态「正好是这一项」时为 true；关闭时清空
func presenting<T>(_ value: Binding<T?>, _ matches: @escaping (T) -> Bool) -> Binding<Bool> {
    Binding(get: { value.wrappedValue.map(matches) ?? false }, set: { if !$0 { value.wrappedValue = nil } })
}

/// 平时横排、辅助字号（AX1 以上）下改为竖排：免得按钮和文字被挤成一字一行
struct AdaptiveStack<Content: View>: View {
    var spacing: CGFloat?
    var rowAlignment: VerticalAlignment
    var columnAlignment: HorizontalAlignment
    let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    init(spacing: CGFloat? = nil, rowAlignment: VerticalAlignment = .center, columnAlignment: HorizontalAlignment = .leading,
         @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.rowAlignment = rowAlignment
        self.columnAlignment = columnAlignment
        self.content = content()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: columnAlignment, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: rowAlignment, spacing: spacing))
        layout { content }
    }
}

/// 卡片内行与行之间的分隔线（从图标右侧开始）
struct RowDivider: View {
    var leading: CGFloat = 62

    var body: some View {
        Rectangle().fill(Color.divider).frame(height: 1).padding(.leading, leading)
    }
}

/// 分组标题（小号次要色）
struct SectionLabel: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            Spacer()
            if let trailing { Text(trailing).font(.caption).foregroundStyle(Color.ink2) }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - 按钮

/// 主按钮（实心胶囊）/ 次按钮（细线胶囊）
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, dark }
    var kind: Kind = .primary
    var height: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(kind == .secondary ? .medium : .semibold))
            .padding(.horizontal, 20)
            .frame(minHeight: height)
            .modifier(OnAccentForeground(fallback: kind == .secondary ? Color.ink : (kind == .dark ? Color.paper : Color.white)))
            .background(background, in: Capsule())
            .overlay { if kind == .secondary { Capsule().strokeBorder(Color.hairline, lineWidth: 1) } }
            // 矮胶囊（30pt 的「登录」等）点按区域补到 44pt
            .expandedHitArea(max(0, (44 - height) / 2))
            .modifier(PressScale(pressed: configuration.isPressed, scale: 0.96))
            .opacity(configuration.isPressed ? 0.9 : 1)
            .modifier(DimWhenDisabled())
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }

    private var background: AnyShapeStyle {
        switch kind {
        case .primary: return AnyShapeStyle(Color.brandGradient)
        case .secondary: return AnyShapeStyle(Color.surface)
        case .dark: return AnyShapeStyle(Color.ink)
        }
    }
}

/// 当前强调色（浅色 / 深色各一份的动态 UIColor，由根视图注入）
private struct AccentTintKey: EnvironmentKey {
    static let defaultValue = UIColor(named: "AccentColor") ?? .systemOrange
}

extension EnvironmentValues {
    var accentTint: UIColor {
        get { self[AccentTintKey.self] }
        set { self[AccentTintKey.self] = newValue }
    }
}

/// fallback 为 nil 时用强调色底上的前景色（按对比度选白色或深墨色），否则用 fallback
struct OnAccentForeground: ViewModifier {
    let fallback: Color?
    @Environment(\.accentTint) private var accentTint
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.foregroundStyle(fallback ?? Self.readable(on: accentTint, dark: colorScheme == .dark))
    }

    /// 按当前浅色 / 深色显式取出强调色再按对比度选字色。
    /// 不能交给动态颜色自己解析：Color(uiColor:) 的动态回调拿到的常是浅色特征，
    /// 深色模式提亮的陶土色上就成了看不清的白字
    static func readable(on accent: UIColor, dark: Bool) -> Color {
        let resolved = accent.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        let onWhite = 1.05 / (l + 0.05), onDark = (l + 0.05) / 0.0575
        return onWhite >= onDark ? .white : Color(red: 0x16 / 255, green: 0x15 / 255, blue: 0x13 / 255)
    }
}

/// 文字按钮（分组标题旁的「全部」「清空」「多选」等）：强调色文字。
/// 强调色和正文墨色几乎一样时（墨黑主题）加粗，免得和普通文字分不开
struct TextLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TextLinkLabel(configuration: configuration)
    }
}

private struct TextLinkLabel: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accentTint) private var accentTint
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(.tint)
            .bold(Self.looksLikeInk(accentTint, dark: colorScheme == .dark))
            .expandedHitArea(12, horizontal: 8)
            .opacity(configuration.isPressed ? 0.5 : (isEnabled ? 1 : 0.45))
    }

    /// 强调色与正文墨色对比不到 1.6:1
    static func looksLikeInk(_ accent: UIColor, dark: Bool) -> Bool {
        let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        func luminance(_ color: UIColor) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            func lin(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        }
        let a = luminance(accent), b = luminance(.cloudnInk)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05) < 1.6
    }
}

/// 圆形图标按钮（细线）
struct CircleIconButtonStyle: ButtonStyle {
    var size: CGFloat = 36
    var filled = false
    /// 细线样式的图标颜色（默认墨色）
    var foreground: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size, height: size)
            .modifier(OnAccentForeground(fallback: filled ? nil : (foreground ?? Color.ink)))
            .background(filled ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.surface), in: Circle())
            .overlay { if !filled { Circle().strokeBorder(Color.hairline, lineWidth: 1) } }
            // 视觉上小一些，点按区域不小于 44pt
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .modifier(PressScale(pressed: configuration.isPressed, scale: 0.92))
            .modifier(DimWhenDisabled())
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 按下时略微缩小；打开了「减弱动态效果」就不缩放（按下变淡的反馈仍在）
private struct PressScale: ViewModifier {
    let pressed: Bool
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.scaleEffect(pressed && !reduceMotion ? scale : 1)
    }
}

/// 按钮不可用时统一变淡（各按钮样式共用，调用处不用再各自写透明度）
private struct DimWhenDisabled: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.opacity(isEnabled ? 1 : 0.45)
    }
}

/// 筛选胶囊
struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.footnote)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(minHeight: 32)
                .foregroundStyle(selected ? Color.white : Color.ink)
                .background(selected ? AnyShapeStyle(Color.brandGradient) : AnyShapeStyle(Color.surface), in: Capsule())
                .overlay { if !selected { Capsule().strokeBorder(Color.hairline, lineWidth: 1) } }
                .expandedHitArea(6)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: selected)
    }
}

// MARK: - 进度

/// 3pt 进度细线
struct ProgressLine: View {
    let value: Double?
    var tint: Color?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.track)
                if let value {
                    Capsule()
                        .fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
                        .frame(width: max(3, geo.size.width * min(1, max(0, value))))
                        .animation(.easeOut(duration: 0.4), value: value)
                } else {
                    IndeterminateBar(tint: tint)
                }
            }
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityValue(value.map { "\(Int($0 * 100))%" } ?? "进行中")
    }
}

private struct IndeterminateBar: View {
    var tint: Color?

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { context in
                // 1.1 秒从左滑到右，用缓动曲线算位置
                let p = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
                let eased = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
                Capsule()
                    .fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
                    .frame(width: geo.size.width * 0.3)
                    .offset(x: geo.size.width * (-0.3 + 1.3 * eased))
            }
        }
        .clipShape(Capsule())
    }
}

/// 圆环进度（下载按钮原地变成它）
struct ProgressRing: View {
    let value: Double?
    var size: CGFloat = 26
    var lineWidth: CGFloat = 2.4
    var paused = false
    /// 中间是否画暂停 / 继续符号（只表示「正在处理」时关掉）
    var glyph = true

    var body: some View {
        ZStack {
            Circle().stroke(Color.track, lineWidth: lineWidth)
            if let value {
                Circle()
                    .trim(from: 0, to: max(0.04, min(1, value)))
                    .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.4), value: value)
            } else {
                // 进度未知：按时间转，不用 repeatForever（放在列表里会带着整行漂移）
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    Circle()
                        .trim(from: 0, to: 0.25)
                        .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 1) * 360))
                }
            }
            if glyph {
                Image(icon: paused ? .play : .pause)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.36, height: size * 0.36)
                    .foregroundStyle(.tint)
            }
        }
        .frame(width: size, height: size)
    }
}


/// 设置 / 关于行图标：彩色渐变底 + 白色线条图标（2 号定版）
struct GradientIconTile: View {
    let icon: Icon
    var palette: Int = 0
    var size: CGFloat = 36

    private static let palettes: [(UInt32, UInt32)] = [
        (0x14B8A6, 0x38BDF8), (0x8B5CF6, 0xEC4899), (0xF59E0B, 0xF97316),
        (0x22C55E, 0x14B8A6), (0x3B82F6, 0x6366F1), (0x64748B, 0x334155)
    ]

    var body: some View {
        let pair = Self.palettes[abs(palette) % Self.palettes.count]
        RoundedRectangle(cornerRadius: size * 0.33, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: pair.0), Color(hex: pair.1)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay { IconView(icon, size: size * 0.56).foregroundStyle(Color.white) }
            .accessibilityHidden(true)
    }
}

/// 底部栏玻璃拟态：毛玻璃 + 半透明白，选中色走强调色（青瓷青）
enum TabBarStyle {
    static func apply() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        // 不用毛玻璃模糊：底部栏常驻，切页/滚动时 backdrop blur 一直重算
        appearance.backgroundColor = UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(hex: 0x10262E, alpha: 0.96) : UIColor(hex: 0xEDF7F3, alpha: 0.96) }
        appearance.shadowColor = UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.15) : UIColor(white: 1, alpha: 0.7) }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}

/// 玻璃拟态全局背景：青瓷粉蓝渐变 + 柔光色晕。
/// 色晕用径向渐变画，不用大半径 blur 滤镜：背景每页一份、切页时三页叠加，
/// blur 是真机残影卡顿的主因；径向渐变视觉接近且几乎零成本
struct GlassBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color(hex: 0x0B1A1E), Color(hex: 0x0E2A33), Color(hex: 0x1E1B33)]
                    : [Color(hex: 0xCDEEE2), Color(hex: 0xDBEFFB), Color(hex: 0xFBDCE8)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            glow(Color(hex: 0x5EEAD4), opacity: scheme == .dark ? 0.30 : 0.50)
                .offset(x: -140, y: -260)
            glow(Color(hex: 0xF9A8D4), opacity: scheme == .dark ? 0.24 : 0.42)
                .offset(x: 160, y: -60)
            glow(Color(hex: 0x93C5FD), opacity: scheme == .dark ? 0.24 : 0.42)
                .offset(x: -60, y: 300)
        }
        .ignoresSafeArea()
    }

    private func glow(_ color: Color, opacity: Double) -> some View {
        Ellipse()
            .fill(RadialGradient(colors: [color.opacity(opacity), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: 190))
            .frame(width: 380, height: 380)
    }
}
