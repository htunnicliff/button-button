import SwiftUI

/// Shows the store's latest toast as a capsule at the bottom of the content, then hides it.
struct ToastHost: ViewModifier {
    @Environment(KeyboardStore.self) private var store

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let toast = store.toast {
                Label(toast.message, systemImage: toast.systemImage)
                    .symbolRenderingMode(.multicolor)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: .capsule)
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
                    .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(2.2))
                        if store.toast?.id == toast.id { store.toast = nil }
                    }
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.25), value: store.toast)
    }
}

extension View {
    func toastHost() -> some View { modifier(ToastHost()) }
}
