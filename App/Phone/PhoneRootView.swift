import SwiftUI

struct PhoneRootView: View {
    @Environment(\.scenePhase) private var scenePhase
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
                    if !model.isPaired {
                        steps
                        Text(Copy.safetyHelp)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(Copy.distanceHelp)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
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
        .task(id: scenePhase == .active && model.isPaired) {
            guard scenePhase == .active, model.isPaired else { return }
            await model.monitorScreen()
        }
    }

    private var headerDetail: String {
        if model.isPaired {
            return model.macName.isEmpty ? "已配对的 Mac mini" : model.macName
        }
        return "还没配对，先输入配对码"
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
                Text(headerDetail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.isPaired {
                Text("最近操作")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if model.busy {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ProgressView()
                    Text(model.status)
                        .font(model.isPaired ? .title3.weight(.semibold) : .body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(model.status)
                    .font(model.isPaired ? .title3.weight(.semibold) : .body)
                    .fixedSize(horizontal: false, vertical: true)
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
        let asleep = model.displayAsleep
        return VStack(alignment: .leading, spacing: 12) {
            if let asleep {
                Text(asleep ? Copy.phoneDisplayAsleep : Copy.phoneDisplayAwake)
                    .font(.subheadline)
            } else {
                Text(model.screenError ?? Copy.phoneReadingDisplay)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Button { model.controlScreen() } label: {
                Label(
                    asleep.map { $0 ? Copy.phoneWake : Copy.phoneLock } ?? Copy.phoneScreenUnavailable,
                    systemImage: asleep == true ? "sun.max" : LockSymbol.name
                )
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.busy || asleep == nil)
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
