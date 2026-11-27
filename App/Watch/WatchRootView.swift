import SwiftUI

struct WatchRootView: View {
    @StateObject private var model = WatchModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: LockSymbol.name)
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
                Text(Copy.watchName)
                    .font(.headline)
                Text(model.status)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                if model.busy {
                    ProgressView()
                }
                if model.isPaired {
                    Button { model.lock() } label: { Text(Copy.lockButton) }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.busy)
                    Text("离得远不会锁。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    TextField("", text: $model.code, prompt: Text(Copy.codeField))
                        .onChange(of: model.code) { _, newValue in
                            let digits = String(newValue.filter { $0 >= "0" && $0 <= "9" }.prefix(6))
                            if digits != newValue { model.code = digits }
                        }
                    Button { model.pair() } label: { Text(Copy.pairButton) }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.busy || model.code.count != 6)
                }
            }
            .padding(.horizontal, 6)
        }
        .onAppear { model.start() }
    }
}

@main
struct LockMiniWatchApp: App {
    init() {
        WatchSync.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
        }
    }
}
