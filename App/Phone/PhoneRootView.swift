import SwiftUI

struct PhoneRootView: View {
    @StateObject private var model = PhoneModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    statusCard
                    if model.isPaired {
                        pairedActions
                    } else {
                        pairCard
                    }
                    steps
                    Text(Copy.safetyHelp)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(Copy.distanceHelp)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(Text(Copy.appName))
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { model.start() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: LockSymbol.name)
                .font(.system(size: 42))
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.appName)
                    .font(.title2.weight(.semibold))
                Text(model.macName.isEmpty ? "手表控制中心的锁屏按钮" : model.macName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.busy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(model.status)
                }
            } else {
                Text(model.status)
            }
            if !model.watchStatus.isEmpty {
                Text(model.watchStatus)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var pairCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.codeField)
                .font(.headline)
            TextField("", text: $model.code, prompt: Text(Copy.codeField))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: model.code) { _, newValue in
                    let digits = String(newValue.filter { $0 >= "0" && $0 <= "9" }.prefix(6))
                    if digits != newValue { model.code = digits }
                }
            Button { model.pair() } label: { Text(Copy.pairButton) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.busy || model.code.count != 6)
        }
    }

    private var pairedActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.pairedOK)
                .font(.headline)
            Button { model.lock() } label: { Text(Copy.phoneLock) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.busy)
            Text(Copy.phoneLockHelp)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button(role: .destructive) { model.forget() } label: { Text(Copy.forgetLocal) }
                .disabled(model.busy)
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Copy.stepsTitle)
                .font(.headline)
            ForEach(Array(Copy.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.headline)
                        .frame(width: 24, height: 24)
                        .background(Color(.tertiarySystemFill), in: Circle())
                    Text(step)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

@main
struct LockMiniPhoneApp: App {
    var body: some Scene {
        WindowGroup {
            PhoneRootView()
        }
    }
}
