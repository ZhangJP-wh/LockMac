import AppKit
import SwiftUI

struct MacRootView: View {
    @ObservedObject private var model = MacAppModel.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if model.probing {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(Copy.checkingMac)
                    }
                } else if model.snapshot?.decision != .allow {
                    refusal
                } else {
                    pairSection
                    distanceSection
                    permissionSection
                    notes
                }
            }
            .padding(24)
            .frame(maxWidth: 520, alignment: .leading)
        }
        .frame(minWidth: 440, minHeight: 620)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { model.refreshTrust() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: LockSymbol.name)
                .font(.system(size: 46))
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.appName)
                    .font(.title2.weight(.semibold))
                Text(model.computerName)
                    .foregroundStyle(.secondary)
                if !model.modelLine.isEmpty {
                    Text(model.modelLine)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var refusal: some View {
        Text(refusalText)
            .font(.body)
            .foregroundStyle(.primary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }

    private var refusalText: String {
        switch model.snapshot?.decision {
        case .refuseNotebook: return Copy.refuseNotebook
        case .refuseOther: return Copy.refuseOther
        case .unknown: return Copy.unknownMachine
        case .allow, .none: return Copy.unknownMachine
        }
    }

    private var pairSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.sectionPair)
                .font(.headline)
            Text(model.bluetoothOn ? (model.paired ? Copy.pairedMac : Copy.bluetoothReady) : Copy.bluetoothNotReady)
                .foregroundStyle(.secondary)
            if let code = model.code {
                Text(model.spaced(code))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .textSelection(.enabled)
                    .accessibilityLabel("配对码 \(code)")
                Text("10 分钟内有效。用完即废。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if !model.paired {
                Text(Copy.waitingCode)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button {
                    model.generateCode()
                } label: {
                    Text(model.code == nil ? Copy.generateCode : Copy.newCode)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.bluetoothOn)
                if model.code != nil {
                    Button { model.copyCode() } label: { Text(Copy.copyCode) }
                }
                if model.paired {
                    Button(role: .destructive) { model.unpair() } label: { Text(Copy.unpair) }
                }
            }
            if !model.copiedHint.isEmpty {
                Text(model.copiedHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !model.lastResult.isEmpty {
                Text(model.lastResult)
                    .font(.callout)
            }
        }
    }

    private var distanceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Copy.sectionDistance)
                .font(.headline)
            Picker(selection: Binding(
                get: { model.preset },
                set: { model.setPreset($0) }
            )) {
                Text(Copy.presetNear).tag(ProximityPreset.near)
                Text(Copy.presetRoom).tag(ProximityPreset.room)
                Text(Copy.presetFar).tag(ProximityPreset.farther)
            } label: {
                Text(Copy.sectionDistance)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(model.distanceHelp)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(Copy.distanceHelp)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Copy.sectionPermission)
                .font(.headline)
            Label {
                Text(model.trusted ? Copy.accessibilityOK : Copy.accessibilityMissing)
            } icon: {
                Image(systemName: model.trusted ? "checkmark.circle.fill" : "exclamationmark.circle")
            }
            .foregroundStyle(model.trusted ? Color.primary : Color.orange)
            HStack {
                Button { model.openAccessibility() } label: { Text(Copy.openAccessibility) }
                Button { model.lockLocally() } label: { Text(Copy.tryLock) }
            }
            Toggle(isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            )) {
                Text(Copy.launchAtLogin)
            }
            if model.launchNeedsApproval {
                Text("系统还要你在「系统设置 → 通用 → 登录项」里允许。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Copy.shortcutHelp)
            Text(Copy.safetyHelp)
            Text(Copy.vpnHelp)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

struct MacStatusMenu: View {
    @ObservedObject private var model = MacAppModel.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(model.menuStatus)
        Button {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        } label: {
            Text(Copy.menuOpen)
        }
        Button { model.lockLocally() } label: { Text(Copy.tryLock) }
        Divider()
        Button { NSApp.terminate(nil) } label: { Text(Copy.menuQuit) }
    }
}
