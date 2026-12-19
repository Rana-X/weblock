#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "xcodeproj"

ROOT = File.expand_path("..", __dir__)
PROJECT_PATH = File.join(ROOT, "KeywordBlocker.xcodeproj")
PROJECT_NAME = "KeywordBlocker"
APP_TARGET_NAME = "KeywordBlockerApp"
EXTENSION_TARGET_NAME = "KeywordBlockerExtension"
TEST_TARGET_NAME = "KeywordBlockerTests"
DEPLOYMENT_TARGET = "17.0"
APP_BUNDLE_ID = "com.ranax.weblock.BlockerExtension"
EXTENSION_BUNDLE_ID = "#{APP_BUNDLE_ID}.ContentBlocker"
TEST_BUNDLE_ID = "#{APP_BUNDLE_ID}.Tests"
APP_TARGET_DEVICE_FAMILY = "1"
# Team from the local "Apple Development" certificate (OU field).
DEVELOPMENT_TEAM = "PN9G8W86X6"
# Live App Store app (checked 2026-12-01): "WebLock Focus Blocker" 1.0.1,
# bundle com.ranax.weblock.BlockerExtension. This build ships as an update to it.
# 1.2.0 (build 9) = first Screen Time release (Family Controls Distribution approved).
MARKETING_VERSION = "1.2.0"
BUILD_NUMBER = "9"
EXTENSION_TARGET_DEVICE_FAMILY = "1,2"

# --- Variants (one codebase, compile-time switch) ---
# `SCREEN_TIME` Swift condition = FamilyControls / ManagedSettings build.
# Release            = Safari-only (ships now; no Family Controls entitlement, no FamilyControls import).
# Release-ScreenTime = full Screen Time build (ship after Apple approves Family Controls Distribution).
# Debug              = Screen Time (Simulator / dev device). Safari-only Debug: add
#                      SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG on the xcodebuild command line.
SCREEN_TIME_CONFIG = "Release-ScreenTime"
APP_ENTITLEMENTS_SCREEN_TIME = "KeywordBlockerApp/KeywordBlockerApp.entitlements"
APP_ENTITLEMENTS_SAFARI = "KeywordBlockerApp/KeywordBlockerApp-Safari.entitlements"
VARIANT_SETTINGS = {
    "Debug" => { conditions: "DEBUG SCREEN_TIME", entitlements: APP_ENTITLEMENTS_SCREEN_TIME },
    "Release" => { conditions: "", entitlements: APP_ENTITLEMENTS_SAFARI },
    SCREEN_TIME_CONFIG => { conditions: "SCREEN_TIME", entitlements: APP_ENTITLEMENTS_SCREEN_TIME },
}.freeze

def ensure_group(parent, name)
    parent.children.find { |child| child.isa == "PBXGroup" && child.path == name } ||
        parent.new_group(name, name)
end

def file_reference(project, relative_path)
    parts = relative_path.split("/")
    group = project.main_group

    parts[0...-1].each do |part|
        group = ensure_group(group, part)
    end

    group.files.find { |file| file.path == parts.last } || group.new_file(parts.last)
end

def add_sources(project, target, paths)
    paths.each do |path|
        target.add_file_references([file_reference(project, path)])
    end
end

def add_resources(project, target, paths)
    paths.each do |path|
        target.resources_build_phase.add_file_reference(file_reference(project, path), true)
    end
end

def register_support_files(project, paths)
    paths.each do |path|
        file_reference(project, path)
    end
end

def configure_project(project)
    project.root_object.attributes["LastUpgradeCheck"] = "1600"
    project.root_object.attributes["ORGANIZATIONNAME"] = "Codex"

    project.build_configuration_list.build_configurations.each do |config|
        settings = config.build_settings
        settings["CLANG_ENABLE_MODULES"] = "YES"
        settings["DEVELOPMENT_TEAM"] = DEVELOPMENT_TEAM
        settings["IPHONEOS_DEPLOYMENT_TARGET"] = DEPLOYMENT_TARGET
        settings["SDKROOT"] = "iphoneos"
        settings["SUPPORTED_PLATFORMS"] = "iphoneos iphonesimulator"
        settings["SWIFT_VERSION"] = "5.0"
        settings["TARGETED_DEVICE_FAMILY"] = "1"
        variant = VARIANT_SETTINGS.fetch(config.name)
        settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = variant[:conditions]
    end
end

def configure_target(
    target,
    bundle_id:,
    info_plist:,
    entitlements: nil,
    extension_target: false,
    targeted_device_family: APP_TARGET_DEVICE_FAMILY,
    app_target: false
)
    target.build_configurations.each do |config|
        settings = config.build_settings
        settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = "AppIcon" if app_target
        settings["ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME"] = "AccentColor" if app_target
        settings["CODE_SIGN_STYLE"] = "Automatic"
        settings["CURRENT_PROJECT_VERSION"] = BUILD_NUMBER
        settings["DEVELOPMENT_TEAM"] = DEVELOPMENT_TEAM
        settings["GENERATE_INFOPLIST_FILE"] = "NO"
        settings["INFOPLIST_FILE"] = info_plist
        settings["IPHONEOS_DEPLOYMENT_TARGET"] = DEPLOYMENT_TARGET
        settings["LD_RUNPATH_SEARCH_PATHS"] = extension_target ? "$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks" : "$(inherited) @executable_path/Frameworks"
        settings["MARKETING_VERSION"] = MARKETING_VERSION
        settings["PRODUCT_BUNDLE_IDENTIFIER"] = bundle_id
        settings["PRODUCT_NAME"] = "$(TARGET_NAME)"
        settings["SDKROOT"] = "iphoneos"
        settings["SUPPORTED_PLATFORMS"] = "iphoneos iphonesimulator"
        settings["SWIFT_VERSION"] = "5.0"
        settings["TARGETED_DEVICE_FAMILY"] = targeted_device_family
        settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = VARIANT_SETTINGS.fetch(config.name)[:conditions]

        if entitlements
            settings["CODE_SIGN_ENTITLEMENTS"] = entitlements
        end

        # App target: entitlements follow the variant (Safari-only Release has no Family Controls).
        if app_target
            settings["CODE_SIGN_ENTITLEMENTS"] = VARIANT_SETTINGS.fetch(config.name)[:entitlements]
        end

        if extension_target
            settings["APPLICATION_EXTENSION_API_ONLY"] = "YES"
            settings["SKIP_INSTALL"] = "YES"
        end
    end
end

def configure_test_target(target)
    target.build_configurations.each do |config|
        settings = config.build_settings
        settings["BUNDLE_LOADER"] = "$(TEST_HOST)"
        settings["CODE_SIGN_STYLE"] = "Automatic"
        settings["CURRENT_PROJECT_VERSION"] = BUILD_NUMBER
        settings["DEVELOPMENT_TEAM"] = DEVELOPMENT_TEAM
        settings["GENERATE_INFOPLIST_FILE"] = "YES"
        settings["IPHONEOS_DEPLOYMENT_TARGET"] = DEPLOYMENT_TARGET
        settings["LD_RUNPATH_SEARCH_PATHS"] = "$(inherited) @executable_path/Frameworks @loader_path/Frameworks"
        settings["MARKETING_VERSION"] = MARKETING_VERSION
        settings["PRODUCT_BUNDLE_IDENTIFIER"] = TEST_BUNDLE_ID
        settings["PRODUCT_NAME"] = "$(TARGET_NAME)"
        settings["SDKROOT"] = "iphoneos"
        settings["SUPPORTED_PLATFORMS"] = "iphoneos iphonesimulator"
        settings["SWIFT_VERSION"] = "5.0"
        settings["TARGETED_DEVICE_FAMILY"] = "1"
        settings["TEST_HOST"] = "$(BUILT_PRODUCTS_DIR)/#{APP_TARGET_NAME}.app/#{APP_TARGET_NAME}"
        settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = VARIANT_SETTINGS.fetch(config.name)[:conditions]
    end
end

def enable_capabilities(project, target, family_controls: false)
    attributes = project.root_object.attributes["TargetAttributes"] ||= {}
    attributes[target.uuid] ||= {}
    attributes[target.uuid]["DevelopmentTeam"] = DEVELOPMENT_TEAM
    attributes[target.uuid]["ProvisioningStyle"] = "Automatic"
    capabilities = {
        "com.apple.ApplicationGroups.iOS" => { "enabled" => 1 },
    }
    capabilities["com.apple.FamilyControls"] = { "enabled" => 1 } if family_controls
    attributes[target.uuid]["SystemCapabilities"] = capabilities
end

def remove_default_frameworks(project, target)
    target.frameworks_build_phase.files.each(&:remove_from_project)
end

def save_scheme(project, name, app_target, test_target, archive_configuration)
    scheme = Xcodeproj::XCScheme.new
    scheme.add_build_target(app_target)
    scheme.set_launch_target(app_target)
    scheme.add_test_target(test_target)
    scheme.launch_action.build_configuration = "Debug"
    scheme.test_action.build_configuration = "Debug"
    scheme.analyze_action.build_configuration = "Debug"
    scheme.profile_action.build_configuration = archive_configuration
    scheme.archive_action.build_configuration = archive_configuration
    scheme.save_as(project.path, name, true)
end

FileUtils.rm_rf(PROJECT_PATH)
project = Xcodeproj::Project.new(PROJECT_PATH)
# Must exist before targets are created so every target gets it too.
project.add_build_configuration(SCREEN_TIME_CONFIG, :release)
configure_project(project)

shared_sources = [
    "KeywordBlockerShared/AppConfiguration.swift",
    "KeywordBlockerShared/BlockInputNormalizer.swift",
    "KeywordBlockerShared/BlockSettings.swift",
    "KeywordBlockerShared/ContentBlockerRule.swift",
    "KeywordBlockerShared/BlockRuleCompiler.swift",
    "KeywordBlockerShared/ContentBlockerRules.swift",
    "KeywordBlockerShared/ReloadMetadata.swift",
    "KeywordBlockerShared/StorageService.swift",
    "KeywordBlockerShared/DomainListEditor.swift",
    "KeywordBlockerShared/TapUnlock.swift",
    "KeywordBlockerShared/SafariBlockerStatus.swift",
    "KeywordBlockerShared/ExtensionRunRecord.swift",
    "KeywordBlockerShared/SafariDiagnostics.swift",
    "KeywordBlockerShared/ReloadPolicy.swift",
    "KeywordBlockerShared/ReloadCoalescer.swift",
]

# Vault code + lockout + unlock window: app only (the Safari extension never needs them).
vault_sources = [
    "KeywordBlockerShared/TrustedClock.swift",
    "KeywordBlockerShared/VaultCode.swift",
    "KeywordBlockerShared/VaultLock.swift",
    "KeywordBlockerShared/SecureStore.swift",
    "KeywordBlockerShared/UnlockWindow.swift",
]

app_sources = [
    "KeywordBlockerApp/App/KeywordBlockerApp.swift",
    "KeywordBlockerApp/App/BlockerReloadService.swift",
    "KeywordBlockerApp/App/BlockerViewModel.swift",
    "KeywordBlockerApp/App/ContentView.swift",
    "KeywordBlockerApp/App/ScreenTimeService.swift",
    "KeywordBlockerApp/App/OnboardingView.swift",
    "KeywordBlockerApp/App/HomeView.swift",
    "KeywordBlockerApp/App/TapUnlockView.swift",
    "KeywordBlockerApp/App/VaultUnlockView.swift",
    "KeywordBlockerApp/App/RelockNotifier.swift",
    "KeywordBlockerApp/App/SettingsView.swift",
    "KeywordBlockerApp/App/Theme.swift",
    "KeywordBlockerApp/App/AppVariant.swift",
]

extension_sources = [
    "KeywordBlockerExtension/ContentBlockerRequestHandler.swift",
]

test_sources = [
    "KeywordBlockerCoreTests/BlockRuleCompilerTests.swift",
    "KeywordBlockerCoreTests/DomainListEditorTests.swift",
    "KeywordBlockerCoreTests/StorageServiceTests.swift",
    "KeywordBlockerCoreTests/TapUnlockTests.swift",
    "KeywordBlockerCoreTests/ContentBlockerJSONTests.swift",
    "KeywordBlockerCoreTests/SafariBlockerStatusTests.swift",
    "KeywordBlockerCoreTests/WebKitRuleCompileTests.swift",
    "KeywordBlockerCoreTests/SafariDiagnosticsTests.swift",
    "KeywordBlockerCoreTests/SafariReloadTests.swift",
    "KeywordBlockerCoreTests/BundledFallbackListTests.swift",
    "KeywordBlockerCoreTests/ReloadPolicyTests.swift",
    "KeywordBlockerCoreTests/ReloadCoalescerTests.swift",
    "KeywordBlockerCoreTests/VaultLockTests.swift",
    "KeywordBlockerCoreTests/VaultViewModelTests.swift",
]

support_files = [
    "KeywordBlockerApp/Info.plist",
    "KeywordBlockerApp/KeywordBlockerApp.entitlements",
    "KeywordBlockerApp/KeywordBlockerApp-Safari.entitlements",
    "KeywordBlockerApp/Assets.xcassets",
    "KeywordBlockerExtension/Info.plist",
    "KeywordBlockerExtension/KeywordBlockerExtension.entitlements",
    "KeywordBlockerApp/PrivacyInfo.xcprivacy",
    "KeywordBlockerExtension/PrivacyInfo.xcprivacy",
]

app_resources = [
    "KeywordBlockerApp/PrivacyInfo.xcprivacy",
    "KeywordBlockerApp/Assets.xcassets",
]

register_support_files(project, support_files)

app_target = project.new_target(:application, APP_TARGET_NAME, :ios, DEPLOYMENT_TARGET)
extension_target = project.new_target(:app_extension, EXTENSION_TARGET_NAME, :ios, DEPLOYMENT_TARGET)
test_target = project.new_target(:unit_test_bundle, TEST_TARGET_NAME, :ios, DEPLOYMENT_TARGET)

[app_target, extension_target, test_target].each do |target|
    remove_default_frameworks(project, target)
end

frameworks_group = project.main_group.children.find { |child| child.display_name == "Frameworks" }
frameworks_group&.remove_from_project

configure_target(
    app_target,
    bundle_id: APP_BUNDLE_ID,
    info_plist: "KeywordBlockerApp/Info.plist",
    entitlements: "KeywordBlockerApp/KeywordBlockerApp.entitlements",
    targeted_device_family: APP_TARGET_DEVICE_FAMILY,
    app_target: true
)

configure_target(
    extension_target,
    bundle_id: EXTENSION_BUNDLE_ID,
    info_plist: "KeywordBlockerExtension/Info.plist",
    entitlements: "KeywordBlockerExtension/KeywordBlockerExtension.entitlements",
    extension_target: true,
    targeted_device_family: EXTENSION_TARGET_DEVICE_FAMILY
)

configure_test_target(test_target)

add_sources(project, app_target, shared_sources + vault_sources + app_sources)
add_sources(project, extension_target, shared_sources + extension_sources)
add_sources(project, test_target, test_sources)
add_resources(project, app_target, app_resources)
# blockerList.json: static fallback (21 defaults) the extension returns if anything fails.
# Kept in sync with BlockRuleCompiler by BundledFallbackListTests.
add_resources(project, extension_target, [
    "KeywordBlockerExtension/PrivacyInfo.xcprivacy",
    "KeywordBlockerExtension/blockerList.json",
])

app_target.add_dependency(extension_target)
test_target.add_dependency(app_target)

embed_phase = app_target.copy_files_build_phases.find { |phase| phase.name == "Embed App Extensions" } ||
    app_target.new_copy_files_build_phase("Embed App Extensions")
embed_phase.symbol_dst_subfolder_spec = :plug_ins
embed_phase.add_file_reference(extension_target.product_reference, true)

enable_capabilities(project, app_target, family_controls: true)
enable_capabilities(project, extension_target)

project.save

# Shared schemes. Archive of the default scheme = Safari-only Release.
# After Family Controls (Distribution) approval: archive "KeywordBlockerApp-ScreenTime".
save_scheme(project, APP_TARGET_NAME, app_target, test_target, "Release")
save_scheme(project, "#{APP_TARGET_NAME}-ScreenTime", app_target, test_target, SCREEN_TIME_CONFIG)

puts "Generated #{PROJECT_NAME}.xcodeproj"
