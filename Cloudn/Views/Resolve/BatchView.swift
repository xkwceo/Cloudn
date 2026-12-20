// Vortex · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

/// 批量解析进度（效果图）：任务进度卡 + 逐条状态行卡
struct BatchView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let job: BatchJob
    /// 失败的那条改用网页嗅探
    @State private var sniffing: SniffLink?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("批量解析").font(.pageTitle).foregroundStyle(Color.ink)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("任务进度").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                            Spacer()
                            Text("已获取 \(job.doneCount)/\(job.items.count)")
                                .font(.subheadline.weight(.bold)).foregroundStyle(Color(hex: 0x0D9488))
                                .monospacedDigit()
                        }
                        ProgressLine(value: Double(job.doneCount + job.failedCount) / Double(max(1, job.items.count)))
                        Text(summary).font(.caption).foregroundStyle(Color.ink2)
                    }
                    .padding(16)
                    .card(radius: 22)

                    VStack(spacing: 10) {
                        ForEach(job.items) { item in row(item) }
                    }
                    Text("逐条按最高画质加入下载，离开此页也会继续。")
                        .font(.caption).foregroundStyle(Color.ink3)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .readableWidth()
            }
            .background(GlassBackground())
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    if job.finished && job.doneCount > 0 {
                        Button {
                            app.selectedTab = .downloads
                            dismiss()
                        } label: {
                            Label { Text("查看下载") } icon: { Image(icon: .download) }
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(kind: .primary, height: 48))
                        .floatingShadow()
                    }
                    if job.running {
                        Button { job.cancel() } label: { Text("停止任务").frame(maxWidth: .infinity) }
                            .buttonStyle(PillButtonStyle(kind: .secondary, height: 48))
                    } else if job.failedCount > 0 {
                        Button { job.retryFailed(app: app) } label: { Text("重试失败的").frame(maxWidth: .infinity) }
                            .buttonStyle(PillButtonStyle(kind: .secondary, height: 48))
                    } else if !job.finished {
                        Button { job.start(app: app) } label: { Text("继续").frame(maxWidth: .infinity) }
                            .buttonStyle(PillButtonStyle(kind: .secondary, height: 48))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 8)
                .readableWidth()
                .bottomBarBackdrop()
            }
            .fullScreenCover(item: $sniffing) { SnifferView(url: $0.url) }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func row(_ item: BatchJob.Item) -> some View {
        HStack(spacing: 12) {
            stateTile(item.state)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title.isEmpty ? item.url : item.title)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(2)
                if let detail = detail(item.state) {
                    Text(detail).font(.caption).foregroundStyle(stateColor(item.state)).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if case .failed = item.state {
                Button("网页嗅探") { sniffing = SniffLink(url: item.url) }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(TextLinkButtonStyle())
            }
        }
        .padding(14)
        .card(radius: 20)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        let total = job.items.count
        var text = "\(job.doneCount) / \(total) 已加入下载"
        if job.failedCount > 0 { text += " · \(job.failedCount) 个失败" }
        if job.running { text += " · 解析中…" }
        return text
    }

    @ViewBuilder
    private func stateTile(_ state: BatchJob.State) -> some View {
        switch state {
        case .waiting: GradientIconTile(icon: .clock, palette: 5, size: 40)
        case .parsing:
            ZStack {
                GradientIconTile(icon: .link, palette: 0, size: 40)
                Spinner(size: 16)
            }
        case .added: GradientIconTile(icon: .check, palette: 0, size: 40)
        case .failed: GradientIconTile(icon: .warning, palette: 4, size: 40)
        }
    }

    private func detail(_ state: BatchJob.State) -> String? {
        switch state {
        case .waiting: return "等待中"
        case .parsing: return "解析中…"
        case .added(let n): return n > 1 ? "已加入下载 · \(n) 个文件" : "已加入下载"
        case .failed(let message): return message
        }
    }

    private func stateColor(_ state: BatchJob.State) -> Color {
        if case .failed = state { return Color.clayInk }
        return Color.ink3
    }
}

/// 要用网页嗅探打开的作品链接
private struct SniffLink: Identifiable {
    let url: String
    var id: String { url }
}
