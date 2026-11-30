import Foundation

/// Vial features: the layout stored in firmware, unlocking, tap dance, combos, key overrides and QMK settings.
extension KeyboardStore {
    private var vialClient: VialClient? { client.map(VialClient.init) }

    /// Reads the layout Vial keeps in the keyboard's firmware and remembers it.
    func loadDefinitionFromFirmware() async {
        guard let vialClient, let device = connected else { return }
        do {
            let data = try await vialClient.definition()
            let parsed = try KeyboardDefinition.parse(data)
            Log.layouts.info("Read \(parsed.name, privacy: .public) from Vial firmware (\(data.count, privacy: .public) bytes)")
            try? definitionLibrary.save(data, vendorID: device.vendorID, productID: device.productID)
            definitionLibrary.setSource(DefinitionSource.firmware.tag, vendorID: device.vendorID, productID: device.productID)
            applyDefinition(parsed, source: .firmware)
        } catch {
            Log.layouts.error("Vial layout read failed: \(error.localizedDescription, privacy: .public)")
            showToast(String(localized: "Couldn't read the layout stored in the keyboard"), systemImage: "exclamationmark.triangle.fill")
        }
    }

    /// Reads unlock status, tap dances, combos, key overrides and settings.
    func readVial() async {
        guard let vialClient, var state = vial else { return }
        state.unlock = try? await vialClient.unlockStatus()
        if let counts = try? await vialClient.entryCounts() {
            var tapDances: [VialTapDance] = []
            for index in 0..<counts.tapDance {
                tapDances.append((try? await vialClient.tapDance(index)) ?? VialTapDance())
            }
            var combos: [VialCombo] = []
            for index in 0..<counts.combos {
                combos.append((try? await vialClient.combo(index)) ?? VialCombo())
            }
            var overrides: [VialKeyOverride] = []
            for index in 0..<counts.keyOverrides {
                overrides.append((try? await vialClient.keyOverride(index)) ?? VialKeyOverride())
            }
            state.tapDances = tapDances
            state.combos = combos
            state.keyOverrides = overrides
        }
        if let supported = try? await vialClient.supportedSettings() {
            let ids = Set(supported)
            state.settings = VialSetting.known.filter { ids.contains($0.id) }
            for setting in state.settings {
                if let value = try? await vialClient.setting(setting.id, size: setting.size) {
                    state.settingValues[setting.id] = value
                }
            }
        }
        vial = state
    }

    // MARK: Unlocking

    /// Asks the person to hold the unlock keys; runs `action` once the keyboard is unlocked.
    func requestUnlock(then action: (() -> Void)? = nil) {
        actionAfterUnlock = action
        isUnlockSheetPresented = true
    }

    /// Polls the keyboard while the unlock sheet is open. Vial counts down while the keys stay held.
    func runUnlock() async {
        guard let vialClient else { return }
        do {
            try await vialClient.startUnlock()
            var total: Int?
            while isUnlockSheetPresented, !Task.isCancelled {
                let poll = try await vialClient.pollUnlock()
                if poll.unlocked {
                    Log.extensions.info("Vial keyboard unlocked")
                    vial?.unlock?.unlocked = true
                    unlockProgress = nil
                    isUnlockSheetPresented = false
                    showToast(String(localized: "Keyboard unlocked"), systemImage: "lock.open.fill")
                    let action = actionAfterUnlock
                    actionAfterUnlock = nil
                    action?()
                    return
                }
                if total == nil || poll.remaining > (total ?? 0) { total = poll.remaining }
                unlockProgress = (poll.remaining, max(total ?? poll.remaining, 1))
                try await Task.sleep(for: .milliseconds(100))
            }
        } catch {
            isUnlockSheetPresented = false
            errorMessage = error.localizedDescription
        }
        unlockProgress = nil
    }

    func cancelUnlock() {
        isUnlockSheetPresented = false
        actionAfterUnlock = nil
        unlockProgress = nil
    }

    func lockKeyboard() async {
        guard let vialClient else { return }
        try? await vialClient.lock()
        vial?.unlock = try? await vialClient.unlockStatus()
    }

    // MARK: Editing

    func saveTapDance(_ index: Int, _ value: VialTapDance) async {
        guard let vialClient else { return }
        do {
            try await vialClient.setTapDance(index, value)
            vial?.tapDances[index] = value
            showToast(String(localized: "Tap dance TD\(index) saved"), systemImage: "checkmark.circle.fill")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveCombo(_ index: Int, _ value: VialCombo) async {
        guard let vialClient else { return }
        do {
            try await vialClient.setCombo(index, value)
            vial?.combos[index] = value
            showToast(String(localized: "Combo \(index + 1) saved"), systemImage: "checkmark.circle.fill")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveKeyOverride(_ index: Int, _ value: VialKeyOverride) async {
        guard let vialClient else { return }
        do {
            try await vialClient.setKeyOverride(index, value)
            vial?.keyOverrides[index] = value
            showToast(String(localized: "Key override \(index + 1) saved"), systemImage: "checkmark.circle.fill")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveSetting(_ setting: VialSetting, value: Int) async {
        guard let vialClient else { return }
        do {
            try await vialClient.setSetting(setting.id, size: setting.size, value: value)
            vial?.settingValues[setting.id] = value
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
