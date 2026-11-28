import Testing
import Foundation
import CoreGraphics
@testable import PriTypeCore

// MARK: - ConfigurationManager Tests

@Suite("ConfigurationManager", .serialized)
struct ConfigurationManagerTests {
    
    @Test("Toggle exclusions persist, deduplicate, match exactly, and can be removed")
    func toggleExclusions() {
        let config = ConfigurationManager.shared
        let key = "com.pritype.toggleExcludedBundleIDs"
        let original = UserDefaults.standard.object(forKey: key)
        defer {
            if let original { UserDefaults.standard.set(original, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        config.toggleExcludedBundleIDs = ["com.microsoft.rdc.macos", "", "com.microsoft.rdc.macos"]
        #expect(config.toggleExcludedBundleIDs == ["com.microsoft.rdc.macos"])
        #expect(UserDefaults.standard.stringArray(forKey: key) == ["com.microsoft.rdc.macos"])
        #expect(config.isToggleExcluded(bundleID: "com.microsoft.rdc.macos"))
        #expect(!config.isToggleExcluded(bundleID: "com.microsoft.rdc.macos.beta"))
        #expect(!config.isToggleExcluded(bundleID: nil))
        config.toggleExcludedBundleIDs = []
        #expect(!config.isToggleExcluded(bundleID: "com.microsoft.rdc.macos"))
    }

    @Test("Excluded Hanja press and release pass through; Spotlight can consume the next press")
    func hanjaModifierExclusion() throws {
        let config = ConfigurationManager.shared
        let originalToggle = config.toggleKeyBinding
        let originalHanja = config.hanjaKeyBinding
        defer {
            config.toggleKeyBinding = originalToggle
            config.hanjaKeyBinding = originalHanja
        }
        config.toggleKeyBinding = .defaultToggle
        config.hanjaKeyBinding = .defaultHanja
        let handler = RightCommandSuppressor()
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 61, keyDown: true))
        event.flags = .maskAlternate
        let down = handler.handleEvent(type: .flagsChanged, event: event, isExcluded: { true })
        #expect(down?.takeUnretainedValue() === event)
        #expect(event.flags == .maskAlternate)
        event.flags = []
        let up = handler.handleEvent(type: .flagsChanged, event: event, isExcluded: { true })
        #expect(up?.takeUnretainedValue() === event)
        // Excluded presses must not leave the modifier down or start debounce.
        event.flags = .maskAlternate
        #expect(handler.handleEvent(type: .flagsChanged, event: event, isExcluded: { false }) == nil)
    }

    @Test("Excluded regular and combination Hanja bindings pass through unchanged")
    func hanjaRegularKeyExclusion() throws {
        let config = ConfigurationManager.shared
        let originalToggle = config.toggleKeyBinding
        let originalHanja = config.hanjaKeyBinding
        defer {
            config.toggleKeyBinding = originalToggle
            config.hanjaKeyBinding = originalHanja
        }
        config.toggleKeyBinding = .defaultToggle
        for modifiers: UInt64 in [0, CGEventFlags.maskControl.rawValue] {
            config.hanjaKeyBinding = KeyBinding(keyCode: 101, modifiers: modifiers, displayName: "F9")
            let handler = RightCommandSuppressor()
            let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 101, keyDown: true))
            event.flags = CGEventFlags(rawValue: modifiers)
            let result = handler.handleEvent(type: .keyDown, event: event, isExcluded: { true })
            #expect(result?.takeUnretainedValue() === event)
            #expect(event.flags.rawValue == modifiers)
            #expect(handler.handleEvent(type: .keyDown, event: event, isExcluded: { false }) == nil)
        }
    }

    // MARK: - Keyboard Layout Tests
    
    @Test("Default keyboard ID is Dubeolsik (2)")
    func defaultKeyboardId() {
        #expect(ConfigurationManager.shared.keyboardId == "2")
    }
    
    @Test("Keyboard ID persists to UserDefaults")
    func keyboardIdPersistence() {
        let original = ConfigurationManager.shared.keyboardId
        defer { ConfigurationManager.shared.keyboardId = original }
        
        ConfigurationManager.shared.keyboardId = "3"
        #expect(ConfigurationManager.shared.keyboardId == "3")
        
        let stored = UserDefaults.standard.string(forKey: "com.pritype.keyboardId")
        #expect(stored == "3")
    }
    
    // MARK: - Startup Input Mode Tests

    @Test("Start-in-English is off by default and persists to UserDefaults")
    func startInEnglishModePersistence() {
        let config = ConfigurationManager.shared
        let key = "com.pritype.startInEnglishMode"
        let original = UserDefaults.standard.object(forKey: key)
        defer {
            if let original {
                UserDefaults.standard.set(original, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(!config.startInEnglishMode)

        config.startInEnglishMode = true
        #expect(config.startInEnglishMode)
        #expect(UserDefaults.standard.bool(forKey: key))

        config.startInEnglishMode = false
        #expect(!config.startInEnglishMode)
    }

    // MARK: - Toggle Key Tests (Legacy)
    
    @Test("Default toggle key is rightCommand")
    func defaultToggleKey() {
        #expect(ConfigurationManager.shared.toggleKey == .rightCommand)
    }
    
    @Test("Toggle key persists correctly")
    func toggleKeyPersistence() {
        let original = ConfigurationManager.shared.toggleKey
        defer { ConfigurationManager.shared.toggleKey = original }
        
        ConfigurationManager.shared.toggleKey = .controlSpace
        #expect(ConfigurationManager.shared.toggleKey == .controlSpace)
    }
    
    // MARK: - KeyBinding Tests
    
    @Test("Default toggle key binding is Right Command")
    func defaultToggleKeyBinding() {
        let binding = KeyBinding.defaultToggle
        #expect(binding.keyCode == 54)
        #expect(binding.modifiers == 0)
        #expect(binding.isModifierOnly)
        #expect(binding.displayName == "우측 Command")
    }
    
    @Test("Default hanja key binding is Right Option")
    func defaultHanjaKeyBinding() {
        let binding = KeyBinding.defaultHanja
        #expect(binding.keyCode == 61)
        #expect(binding.modifiers == 0)
        #expect(binding.isModifierOnly)
        #expect(binding.displayName == "우측 Option")
    }
    
    @Test("KeyBinding Codable round-trip")
    func keyBindingCodable() throws {
        let original = KeyBinding(keyCode: 62, modifiers: 0, displayName: "우측 Control")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(KeyBinding.self, from: data)
        #expect(original == decoded)
    }
    
    @Test("KeyBinding displayName generation for modifier-only keys")
    func keyBindingDisplayNameModifierOnly() {
        #expect(KeyBinding.generateDisplayName(keyCode: 54, modifiers: 0) == "우측 Command")
        #expect(KeyBinding.generateDisplayName(keyCode: 61, modifiers: 0) == "우측 Option")
        #expect(KeyBinding.generateDisplayName(keyCode: 62, modifiers: 0) == "우측 Control")
        #expect(KeyBinding.generateDisplayName(keyCode: 59, modifiers: 0) == "좌측 Control")
        #expect(KeyBinding.generateDisplayName(keyCode: 57, modifiers: 0) == "Caps Lock")
    }
    
    @Test("KeyBinding displayName generation for regular keys")
    func keyBindingDisplayNameRegularKeys() {
        #expect(KeyBinding.generateDisplayName(keyCode: 0, modifiers: 0) == "A")
        #expect(KeyBinding.generateDisplayName(keyCode: 5, modifiers: 0) == "G")
        #expect(KeyBinding.generateDisplayName(keyCode: 49, modifiers: 0) == "Space")
        #expect(KeyBinding.generateDisplayName(keyCode: 122, modifiers: 0) == "F1")
        #expect(KeyBinding.generateDisplayName(keyCode: 18, modifiers: 0) == "1")
    }
    
    @Test("KeyBinding isModifierKey distinguishes modifier from regular keys")
    func keyBindingIsModifierKey() {
        let rightCmd = KeyBinding(keyCode: 54, modifiers: 0, displayName: "우측 Command")
        #expect(rightCmd.isModifierKey)
        
        let gKey = KeyBinding(keyCode: 5, modifiers: 0, displayName: "G")
        #expect(!gKey.isModifierKey)
        
        let f13 = KeyBinding(keyCode: 105, modifiers: 0, displayName: "F13")
        #expect(!f13.isModifierKey)
    }
    @Test("KeyBinding Equatable detects conflicts")
    func keyBindingConflictDetection() {
        let toggle = KeyBinding(keyCode: 54, modifiers: 0, displayName: "우측 Command")
        let hanja = KeyBinding(keyCode: 61, modifiers: 0, displayName: "우측 Option")
        let duplicate = KeyBinding(keyCode: 54, modifiers: 0, displayName: "우측 Command")
        
        #expect(toggle != hanja)
        #expect(toggle == duplicate)
    }
    
    @Test("Legacy ToggleKey migration to KeyBinding")
    func legacyToggleKeyMigration() {
        let rightCmd = ToggleKey.rightCommand.asKeyBinding
        #expect(rightCmd.keyCode == 54)
        #expect(rightCmd.isModifierOnly)
        
        let ctrlSpace = ToggleKey.controlSpace.asKeyBinding
        #expect(ctrlSpace.keyCode == 49)
        #expect(!ctrlSpace.isModifierOnly)
        #expect(ctrlSpace.modifiers != 0)
    }
    
    @Test("Toggle key binding persists correctly")
    func toggleKeyBindingPersistence() {
        let original = ConfigurationManager.shared.toggleKeyBinding
        defer { ConfigurationManager.shared.toggleKeyBinding = original }
        
        let newBinding = KeyBinding(keyCode: 62, modifiers: 0, displayName: "우측 Control")
        ConfigurationManager.shared.toggleKeyBinding = newBinding
        #expect(ConfigurationManager.shared.toggleKeyBinding == newBinding)
        #expect(!ConfigurationManager.shared.rightCommandAsToggle)
    }
    
    @Test("Hanja key binding persists correctly")
    func hanjaKeyBindingPersistence() {
        let original = ConfigurationManager.shared.hanjaKeyBinding
        defer { ConfigurationManager.shared.hanjaKeyBinding = original }
        
        let newBinding = KeyBinding(keyCode: 62, modifiers: 0, displayName: "우측 Control")
        ConfigurationManager.shared.hanjaKeyBinding = newBinding
        #expect(ConfigurationManager.shared.hanjaKeyBinding == newBinding)
    }
    
    @Test("Convenience properties reflect key bindings")
    func conveniencePropertiesReflectBindings() {
        let original = ConfigurationManager.shared.toggleKeyBinding
        defer { ConfigurationManager.shared.toggleKeyBinding = original }
        
        ConfigurationManager.shared.toggleKeyBinding = .defaultToggle
        #expect(ConfigurationManager.shared.rightCommandAsToggle)
        #expect(!ConfigurationManager.shared.controlSpaceAsToggle)
    }
    
    @Test("System double-space-period setting is readable")
    func systemDoubleSpacePeriodSettingIsReadable() {
        let value = ConfigurationManager.shared.doubleSpacePeriodEnabled
        #expect(value == true || value == false)
    }

}
