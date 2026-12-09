import SwiftUI

public struct DaylightNativeVerticalScrollBounce: ViewModifier {
    public func body(content: Content) -> some View {
        content.scrollBounceBehavior(.always, axes: .vertical)
    }
}

public extension View {
    func daylightNativeVerticalScrollBounce() -> some View {
        modifier(DaylightNativeVerticalScrollBounce())
    }
}
