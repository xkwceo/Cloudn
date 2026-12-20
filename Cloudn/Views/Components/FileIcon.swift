// Cloudn · SPDX-License-Identifier: AGPL-3.0-or-later
import CloudnKit
import SwiftUI

struct FileIcon: View {
    let name: String
    var isDirectory = false
    var size: CGFloat = 38

    var body: some View {
        let style = Self.style(FileNames.kind(of: name, isDirectory: isDirectory))
        GradientIconTile(icon: style.icon, palette: style.palette, size: size)
    }

    /// 彩色渐变底 + 白色线条图标（2 号定版），按文件类型配色
    static func style(_ kind: FileNames.Kind) -> (icon: Icon, palette: Int) {
        switch kind {
        case .folder: return (.folder, 2)
        case .video: return (.play, 0)
        case .audio: return (.music, 1)
        case .image: return (.image, 1)
        case .archive: return (.archive, 4)
        case .document: return (.doc, 3)
        case .text: return (.text, 5)
        case .apk: return (.archive, 4)
        case .other: return (.file, 5)
        }
    }
}
