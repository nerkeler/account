import SwiftUI

// 按住眼睛图标查看密码，松开恢复圆点隐藏。使用独立 HStack 布局避免文字与按钮重叠。
struct PeekHoldStyle: ButtonStyle {
    @Binding var peeking: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(peeking ? Theme.accent : .secondary)
            .frame(width: 24, height: 22)
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { _, pressed in peeking = pressed }
    }
}

struct PeekFieldCore: View {
    var placeholder: String = ""
    @Binding var text: String
    @State private var peeking = false

    var body: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                SecureField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .opacity(peeking && !text.isEmpty ? 0 : 1)
                if peeking && !text.isEmpty {
                    Text(text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .allowsHitTesting(false)
                }
            }
            Button {} label: {
                Image(systemName: peeking ? "eye.fill" : "eye")
                    .font(.system(size: 13))
            }
            .buttonStyle(PeekHoldStyle(peeking: $peeking))
            .help("按住查看密码，松开恢复隐藏")
            .accessibilityLabel("按住查看密码")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))
    }
}

// 统一纵向标签布局，避免中文长标签在系统 Form 左列被截断。
struct PeekSecureField: View {
    let title: String
    var hint: String? = nil
    var placeholder: String = ""
    @Binding var text: String
    var body: some View {
        LabeledField(title: title, hint: hint) {
            PeekFieldCore(placeholder: placeholder, text: $text)
        }
    }
}
