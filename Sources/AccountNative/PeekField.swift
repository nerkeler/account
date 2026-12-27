import SwiftUI

// 按住眼睛图标查看密码，松开恢复圆点隐藏。预览覆盖在原输入框上方，不切换视图、不抢焦点。
struct PeekHoldStyle: ButtonStyle {
    @Binding var peeking: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(peeking ? Color.accentColor : .secondary)
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { _, pressed in peeking = pressed }
    }
}

struct PeekFieldCore: View {
    var placeholder: String = ""
    @Binding var text: String
    @State private var peeking = false
    var body: some View {
        SecureField(placeholder, text: $text)
            .overlay(alignment: .leading) {
                if peeking && !text.isEmpty {
                    Text(text).lineLimit(1)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .trailing) {
                Button {} label: { Image(systemName: peeking ? "eye.fill" : "eye") }
                    .buttonStyle(PeekHoldStyle(peeking: $peeking))
                    .padding(.trailing, 3)
                    .help("按住查看密码，松开恢复隐藏")
                    .accessibilityLabel("按住查看密码")
            }
    }
}

// Form 中使用：保持与「服务器 / 账号」等行一致的左标签两列布局。
struct PeekSecureField: View {
    let title: String
    @Binding var text: String
    var body: some View {
        LabeledContent(title) { PeekFieldCore(text: $text) }
    }
}
