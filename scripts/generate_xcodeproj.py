#!/usr/bin/env python3
"""Write LockMini.xcodeproj. Run from the repository root."""

from __future__ import annotations

import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORE = [
    "Core/Sources/LockMiniCore/Wire.swift",
    "Core/Sources/LockMiniCore/Proximity.swift",
    "Core/Sources/LockMiniCore/MacFamily.swift",
]
SHARED_ALL = [
    "App/Shared/LockSymbol.swift",
    "App/Shared/AppCopy.swift",
]
SHARED_CLIENT = [
    "App/Shared/PairingStore.swift",
    "App/Shared/OutcomeCopy.swift",
    "App/Shared/LockMiniClient.swift",
]
MAC_SOURCES = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "App/Mac").glob("*.swift"))
PHONE_SOURCES = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "App/Phone").glob("*.swift"))
WATCH_SOURCES = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "App/Watch").glob("*.swift"))
WIDGET_SOURCES = [
    "App/WatchWidget/LockMiniWidgetBundle.swift",
    "App/WatchWidget/LockMacIntent.swift",
]


class Ids:
    def __init__(self) -> None:
        self.n = 0

    def next(self) -> str:
        self.n += 1
        return f"E{self.n:023X}"


IDS = Ids()
OBJECTS: dict[str, tuple[str, dict]] = {}


def add(isa: str, **fields) -> str:
    oid = IDS.next()
    OBJECTS[oid] = (isa, fields)
    return oid


def q(value: str) -> str:
    if value in {"YES", "NO"}:
        return value
    if re.fullmatch(r"[A-Za-z0-9_./$]+", value):
        if re.fullmatch(r"\d+(\.\d+)+", value):
            return f'"{value}"'
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def emit(value, indent: int) -> str:
    pad = "\t" * indent
    if isinstance(value, dict):
        lines = ["{"]
        for key, item in value.items():
            lines.append(f"{pad}\t{q(str(key))} = {emit(item, indent + 1)};")
        lines.append(f"{pad}}}")
        return "\n".join(lines)
    if isinstance(value, list):
        if not value:
            return "(\n" + pad + ")"
        lines = ["("]
        for item in value:
            lines.append(f"{pad}\t{emit(item, indent + 1)},")
        lines.append(f"{pad})")
        return "\n".join(lines)
    if isinstance(value, bool):
        return "YES" if value else "NO"
    return q(str(value))


def file_ref(path: str, kind: str) -> str:
    return add(
        "PBXFileReference",
        lastKnownFileType=kind,
        path=path,
        sourceTree="<group>",
    )


def group(name: str, children: list[str], path: str | None = None) -> str:
    fields = {"children": children, "sourceTree": "<group>"}
    if path:
        fields["name"] = name
        fields["path"] = path
    else:
        fields["name"] = name
    return add("PBXGroup", **fields)


def build_file(file_id: str, attrs: list[str] | None = None) -> str:
    fields = {"fileRef": file_id}
    if attrs:
        fields["settings"] = {"ATTRIBUTES": attrs}
    return add("PBXBuildFile", **fields)


def sources_phase(files: list[str]) -> str:
    return add("PBXSourcesBuildPhase", buildActionMask=2147483647, files=files, runOnlyForDeploymentPostprocessing=0)


def resources_phase(files: list[str]) -> str:
    return add("PBXResourcesBuildPhase", buildActionMask=2147483647, files=files, runOnlyForDeploymentPostprocessing=0)


def frameworks_phase() -> str:
    return add("PBXFrameworksBuildPhase", buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)


def copy_phase(name: str, dst: str, spec: int, files: list[str]) -> str:
    return add(
        "PBXCopyFilesBuildPhase",
        buildActionMask=2147483647,
        dstPath=dst,
        dstSubfolderSpec=spec,
        files=files,
        name=name,
        runOnlyForDeploymentPostprocessing=0,
    )


def config_list(configs: list[str]) -> str:
    return add("XCConfigurationList", buildConfigurations=configs, defaultConfigurationIsVisible=0, defaultConfigurationName="Release")


def native_target(name: str, product_name: str, product_type: str, product_ref: str, phases: list[str], deps: list[str], configs: str) -> str:
    return add(
        "PBXNativeTarget",
        buildConfigurationList=configs,
        buildPhases=phases,
        buildRules=[],
        dependencies=deps,
        name=name,
        productName=product_name,
        productReference=product_ref,
        productType=product_type,
    )


COMMON_DEBUG = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO",
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_TESTABILITY": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu11",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "IPHONEOS_DEPLOYMENT_TARGET": "18.0",
    "MACOSX_DEPLOYMENT_TARGET": "14.0",
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
    "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": "5.0",
    "WATCHOS_DEPLOYMENT_TARGET": "26.0",
}

COMMON_RELEASE = {
    **{k: v for k, v in COMMON_DEBUG.items() if k not in {
        "DEBUG_INFORMATION_FORMAT", "ENABLE_TESTABILITY", "GCC_OPTIMIZATION_LEVEL",
        "GCC_PREPROCESSOR_DEFINITIONS", "MTL_ENABLE_DEBUG_INFO", "ONLY_ACTIVE_ARCH",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS", "SWIFT_OPTIMIZATION_LEVEL",
    }},
    "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
    "ENABLE_NS_ASSERTIONS": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "SWIFT_OPTIMIZATION_LEVEL": "-O",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
}


def xcconfig(name: str, settings: dict) -> str:
    return add("XCBuildConfiguration", name=name, buildSettings=settings)


def base_target_settings(product: str, bundle: str, info: str, extra: dict) -> dict:
    settings = {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "ENABLE_PREVIEWS": "YES",
        "GENERATE_INFOPLIST_FILE": "YES",
        "INFOPLIST_FILE": info,
        "INFOPLIST_KEY_ITSAppUsesNonExemptEncryption": "NO",
        "MARKETING_VERSION": "1.0.0",
        "PRODUCT_BUNDLE_IDENTIFIER": bundle,
        "PRODUCT_NAME": product,
        "SWIFT_EMIT_LOC_STRINGS": "YES",
        "SWIFT_STRICT_CONCURRENCY": "minimal",
        "SWIFT_VERSION": "5.0",
    }
    settings.update(extra)
    return settings


def write_scheme(name: str, target_id: str, product: str) -> None:
    folder = ROOT / "LockMini.xcodeproj" / "xcshareddata" / "xcschemes"
    folder.mkdir(parents=True, exist_ok=True)
    xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{target_id}"
               BuildableName = "{product}"
               BlueprintName = "{name}"
               ReferencedContainer = "container:LockMini.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableReference
         BuildableIdentifier = "primary"
         BlueprintIdentifier = "{target_id}"
         BuildableName = "{product}"
         BlueprintName = "{name}"
         ReferencedContainer = "container:LockMini.xcodeproj">
      </BuildableReference>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableReference
         BuildableIdentifier = "primary"
         BlueprintIdentifier = "{target_id}"
         BuildableName = "{product}"
         BlueprintName = "{name}"
         ReferencedContainer = "container:LockMini.xcodeproj">
      </BuildableReference>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (folder / f"{name}.xcscheme").write_text(xml, encoding="utf-8")


def main() -> None:
    swift_refs = {}
    for path in sorted(set(CORE + SHARED_ALL + SHARED_CLIENT + MAC_SOURCES + PHONE_SOURCES + WATCH_SOURCES + WIDGET_SOURCES)):
        if not (ROOT / path).is_file():
            raise SystemExit(f"missing {path}")
        swift_refs[path] = file_ref(os.path.basename(path), "sourcecode.swift")

    def refs_for(paths: list[str]) -> list[str]:
        return [build_file(swift_refs[path]) for path in paths]

    privacy = file_ref("PrivacyInfo.xcprivacy", "text.plist.xml")
    mac_assets = file_ref("Assets.xcassets", "folder.assetcatalog")
    phone_assets = file_ref("Assets.xcassets", "folder.assetcatalog")
    watch_assets = file_ref("Assets.xcassets", "folder.assetcatalog")
    mac_info = file_ref("Info.plist", "text.plist.xml")
    phone_info = file_ref("Info.plist", "text.plist.xml")
    watch_info = file_ref("Info.plist", "text.plist.xml")
    widget_info = file_ref("Info.plist", "text.plist.xml")
    watch_ent = file_ref("LockMiniWatch.entitlements", "text.plist.entitlements")
    widget_ent = file_ref("LockMiniWatchWidget.entitlements", "text.plist.entitlements")

    mac_product = add(
        "PBXFileReference",
        explicitFileType="wrapper.application",
        includeInIndex=0,
        path="LockMini.app",
        sourceTree="BUILT_PRODUCTS_DIR",
    )
    phone_product = add(
        "PBXFileReference",
        explicitFileType="wrapper.application",
        includeInIndex=0,
        path="LockMini.app",
        sourceTree="BUILT_PRODUCTS_DIR",
    )
    watch_product = add(
        "PBXFileReference",
        explicitFileType="wrapper.application",
        includeInIndex=0,
        path="LockMiniWatch.app",
        sourceTree="BUILT_PRODUCTS_DIR",
    )
    widget_product = add(
        "PBXFileReference",
        explicitFileType="wrapper.app-extension",
        includeInIndex=0,
        path="LockMiniWatchWidget.appex",
        sourceTree="BUILT_PRODUCTS_DIR",
    )

    mac_sources = sources_phase(refs_for(MAC_SOURCES + SHARED_ALL + CORE))
    phone_sources = sources_phase(refs_for(PHONE_SOURCES + SHARED_ALL + SHARED_CLIENT + CORE))
    watch_sources = sources_phase(refs_for(WATCH_SOURCES + ["App/WatchWidget/LockMacIntent.swift"] + SHARED_ALL + SHARED_CLIENT + CORE))
    widget_sources = sources_phase(refs_for(WIDGET_SOURCES + SHARED_ALL + SHARED_CLIENT + CORE))

    mac_resources = resources_phase([build_file(mac_assets), build_file(privacy)])
    phone_resources = resources_phase([build_file(phone_assets), build_file(privacy)])
    watch_resources = resources_phase([build_file(watch_assets), build_file(privacy)])
    widget_resources = resources_phase([build_file(privacy)])

    mac_frameworks = frameworks_phase()
    phone_frameworks = frameworks_phase()
    watch_frameworks = frameworks_phase()
    widget_frameworks = frameworks_phase()

    embed_widget = copy_phase(
        "Embed App Extensions",
        "",
        13,
        [build_file(widget_product, ["CodeSignOnCopy", "RemoveHeadersOnCopy"])],
    )
    embed_watch = copy_phase(
        "Embed Watch Content",
        "$(CONTENTS_FOLDER_PATH)/Watch",
        16,
        [build_file(watch_product, ["CodeSignOnCopy", "RemoveHeadersOnCopy"])],
    )

    # Targets are created after dependency objects, which need the target ids.
    # Create targets first with placeholder dependency lists, then patch them.
    widget_target = native_target(
        "LockMiniWatchWidget",
        "LockMiniWatchWidget",
        "com.apple.product-type.app-extension",
        widget_product,
        [widget_sources, widget_frameworks, widget_resources],
        [],
        "CONFIG",
    )
    watch_target = native_target(
        "LockMiniWatch",
        "LockMiniWatch",
        "com.apple.product-type.application",
        watch_product,
        [watch_sources, watch_frameworks, watch_resources, embed_widget],
        [],
        "CONFIG",
    )
    phone_target = native_target(
        "LockMini",
        "LockMini",
        "com.apple.product-type.application",
        phone_product,
        [phone_sources, phone_frameworks, phone_resources, embed_watch],
        [],
        "CONFIG",
    )
    mac_target = native_target(
        "LockMiniMac",
        "LockMini",
        "com.apple.product-type.application",
        mac_product,
        [mac_sources, mac_frameworks, mac_resources],
        [],
        "CONFIG",
    )

    project_id = add(
        "PBXProject",
        attributes={
            "BuildIndependentTargetsInParallel": "YES",
            "LastUpgradeCheck": "2600",
            "TargetAttributes": {},
        },
        buildConfigurationList="CONFIG",
        compatibilityVersion="Xcode 14.0",
        developmentRegion="zh-Hans",
        hasScannedForEncodings=0,
        knownRegions=["Base", "zh-Hans"],
        mainGroup="GROUP",
        productRefGroup="PRODUCTS",
        projectDirPath="",
        projectRoot="",
        targets=[mac_target, phone_target, watch_target, widget_target],
    )

    def proxy(target: str, name: str) -> str:
        return add(
            "PBXContainerItemProxy",
            containerPortal=project_id,
            proxyType=1,
            remoteGlobalIDString=target,
            remoteInfo=name,
        )

    phone_dep = add("PBXTargetDependency", target=watch_target, targetProxy=proxy(watch_target, "LockMiniWatch"))
    watch_dep = add("PBXTargetDependency", target=widget_target, targetProxy=proxy(widget_target, "LockMiniWatchWidget"))
    OBJECTS[phone_target][1]["dependencies"] = [phone_dep]
    OBJECTS[watch_target][1]["dependencies"] = [watch_dep]

    def target_configs(debug: dict, release: dict) -> str:
        return config_list([
            xcconfig("Debug", debug),
            xcconfig("Release", release),
        ])

    mac_extra = {
        "CODE_SIGN_IDENTITY": "Apple Development",
        "ENABLE_APP_SANDBOX": "NO",
        "ENABLE_HARDENED_RUNTIME": "YES",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks"],
        "SDKROOT": "macosx",
        "SUPPORTED_PLATFORMS": "macosx",
    }
    phone_extra = {
        "ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES": "YES",
        "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
        "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
        "INFOPLIST_KEY_UISupportedInterfaceOrientations": "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        "SDKROOT": "iphoneos",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
        "TARGETED_DEVICE_FAMILY": "1",
    }
    watch_extra = {
        "ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES": "YES",
        "CODE_SIGN_ENTITLEMENTS": "App/Watch/LockMiniWatch.entitlements",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        "SDKROOT": "watchos",
        "SKIP_INSTALL": "YES",
        "SUPPORTED_PLATFORMS": "watchos watchsimulator",
        "TARGETED_DEVICE_FAMILY": "4",
    }
    widget_extra = {
        "ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES": "YES",
        "CODE_SIGN_ENTITLEMENTS": "App/WatchWidget/LockMiniWatchWidget.entitlements",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
        "SDKROOT": "watchos",
        "SKIP_INSTALL": "YES",
        "SUPPORTED_PLATFORMS": "watchos watchsimulator",
        "TARGETED_DEVICE_FAMILY": "4",
    }

    def pair(product, bundle, info, extra):
        debug = base_target_settings(product, bundle, info, extra)
        release = dict(debug)
        return target_configs(debug, release)

    OBJECTS[mac_target][1]["buildConfigurationList"] = pair("LockMini", "wh.zhangjp.lockmini.mac", "App/Mac/Info.plist", mac_extra)
    OBJECTS[phone_target][1]["buildConfigurationList"] = pair("LockMini", "wh.zhangjp.lockmini", "App/Phone/Info.plist", phone_extra)
    OBJECTS[watch_target][1]["buildConfigurationList"] = pair("LockMiniWatch", "wh.zhangjp.lockmini.watchkitapp", "App/Watch/Info.plist", watch_extra)
    OBJECTS[widget_target][1]["buildConfigurationList"] = pair("LockMiniWatchWidget", "wh.zhangjp.lockmini.watchkitapp.widgets", "App/WatchWidget/Info.plist", widget_extra)

    project_configs = config_list([
        xcconfig("Debug", COMMON_DEBUG),
        xcconfig("Release", COMMON_RELEASE),
    ])
    OBJECTS[project_id][1]["buildConfigurationList"] = project_configs

    def subgroup(folder: str, filenames: list[str], extra: list[str] | None = None) -> str:
        children = []
        for filename in filenames:
            # file refs were created with basename only; find the one whose path matches.
            children.append(filename)
        if extra:
            children.extend(extra)
        return group(os.path.basename(folder), children, os.path.basename(folder))

    def refs_named(paths: list[str]) -> list[str]:
        return [swift_refs[path] for path in paths]

    core_group = group("LockMiniCore", refs_named(CORE), "LockMiniCore")
    shared_group = group("Shared", refs_named(SHARED_ALL + SHARED_CLIENT) + [privacy], "Shared")
    mac_group = group("Mac", refs_named(MAC_SOURCES) + [mac_assets, mac_info], "Mac")
    phone_group = group("Phone", refs_named(PHONE_SOURCES) + [phone_assets, phone_info], "Phone")
    watch_group = group("Watch", refs_named(WATCH_SOURCES) + [watch_assets, watch_info, watch_ent], "Watch")
    widget_group = group("WatchWidget", refs_named(WIDGET_SOURCES) + [widget_info, widget_ent], "WatchWidget")
    app_group = group("App", [shared_group, mac_group, phone_group, watch_group, widget_group], "App")
    core_root = group("Core", [core_group], "Core")
    products = group("Products", [mac_product, phone_product, watch_product, widget_product])
    main = group("LockMini", [app_group, core_root, products])
    OBJECTS[project_id][1]["mainGroup"] = main
    OBJECTS[project_id][1]["productRefGroup"] = products

    # File references inside groups use basenames, so parent groups must supply the directory.
    # Core group path LockMiniCore sits under Core/, and files live in Core/Sources/LockMiniCore.
    # Point the core group at that directory.
    OBJECTS[core_group][1]["path"] = "Sources/LockMiniCore"
    OBJECTS[core_root][1]["path"] = "Core"

    sections: dict[str, list[tuple[str, dict]]] = {}
    for oid, (isa, fields) in OBJECTS.items():
        sections.setdefault(isa, []).append((oid, fields))

    lines = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
        "",
    ]
    for isa in sorted(sections):
        lines.append(f"/* Begin {isa} section */")
        for oid, fields in sections[isa]:
            lines.append(f"\t\t{oid} = {emit(dict(isa=isa, **fields), 2)};")
        lines.append(f"/* End {isa} section */")
        lines.append("")
    lines.append("\t};")
    lines.append(f"\trootObject = {project_id};")
    lines.append("}")
    lines.append("")

    proj_dir = ROOT / "LockMini.xcodeproj"
    proj_dir.mkdir(exist_ok=True)
    text = "\n".join(lines)
    (proj_dir / "project.pbxproj").write_text(text, encoding="utf-8")
    write_scheme("LockMiniMac", mac_target, "LockMini.app")
    write_scheme("LockMini", phone_target, "LockMini.app")
    write_scheme("LockMiniWatch", watch_target, "LockMiniWatch.app")

    if text.count("{") != text.count("}"):
        raise SystemExit("unbalanced braces")

    def resolve(gid: str, prefix: Path) -> None:
        isa, fields = OBJECTS[gid]
        path = fields.get("path")
        here = prefix / path if path else prefix
        for child in fields.get("children", []):
            child_isa, child_fields = OBJECTS[child]
            if child_isa == "PBXGroup":
                resolve(child, here)
            elif child_isa == "PBXFileReference" and child_fields.get("sourceTree") == "<group>":
                full = here / child_fields["path"]
                if not full.exists():
                    raise SystemExit(f"project references missing file: {full}")

    resolve(main, ROOT)
    print(f"wrote project with {len(OBJECTS)} objects")


if __name__ == "__main__":
    main()
