import SwiftUI

@main
struct KernelApp: App {
  var body: some Scene {
    WindowGroup {
      AppRoot()
        .preferredColorScheme(.dark)
    }
  }
}

/// Splash first, then the game (menus, run, dialogs).
struct AppRoot: View {
  @State private var showSplash = true

  var body: some View {
    ZStack {
      if showSplash {
        SplashView { withAnimation(.easeOut(duration: 0.35)) { showSplash = false } }
          .transition(.opacity)
      } else {
        KernelRootView()
          .transition(.opacity)
      }
    }
    .background(Neon.bg.ignoresSafeArea())
    .statusBarHidden()
  }
}
