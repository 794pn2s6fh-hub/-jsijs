#!/usr/bin/env python3
"""Attach the watchOS app target as an embedded companion of the iOS target.

Xcode 26+ expects the watchOS companion app bundle in the iOS app's PlugIns
folder. This script adds a cross-project target dependency and an Embed Watch
Companion copy phase with dstSubfolderSpec=13 (PlugIns).
"""
from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IOS_PROJECT = ROOT / "Facet.xcodeproj" / "project.pbxproj"
WATCH_PROJECT = ROOT / "FacetWatch" / "FacetWatch.xcodeproj" / "project.pbxproj"
WATCH_PROJECT_REL = "FacetWatch/FacetWatch.xcodeproj"


def oid(label: str) -> str:
    return hashlib.md5(("FacetEmbedWatch:" + label).encode()).hexdigest().upper()[:24]


def section_insert(text: str, section: str, block: str) -> str:
    end = f"/* End {section} section */"
    if end not in text:
        raise RuntimeError(f"Missing PBX section: {section}")
    return text.replace(end, block + "\n" + end, 1)


def object_block(text: str, object_id: str, comment: str | None = None) -> tuple[int, int, str]:
    comment_part = rf"\s*/\* {re.escape(comment)} \*/" if comment else r"(?:\s*/\*.*?\*/)?"
    pattern = rf"(?m)^\s*{re.escape(object_id)}{comment_part}\s*=\s*\{{"
    match = re.search(pattern, text)
    if not match:
        raise RuntimeError(f"Could not find project object {comment or object_id} ({object_id})")
    open_brace = text.find("{", match.start())
    depth = 0
    in_string = False
    escaped = False
    for i in range(open_brace, len(text)):
        ch = text[i]
        if in_string:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_string = False
            continue
        if ch == '"':
            in_string = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                end = i + 1
                if end < len(text) and text[end] == ";":
                    end += 1
                return match.start(), end, text[match.start():end]
    raise RuntimeError(f"Unbalanced object {object_id}")


def ensure_code_sign_on_copy(text: str, build_file_id: str) -> tuple[str, bool]:
    """Ensure the embedded Watch app PBXBuildFile signs the nested app on copy."""
    start, end, block = object_block(text, build_file_id, "Facet Watch App.app in Embed Watch Companion")
    if "CodeSignOnCopy" in block:
        return text, False

    attributes = re.search(r"\bATTRIBUTES\s*=\s*\((.*?)\)", block, re.S)
    if attributes:
        values = attributes.group(1).strip()
        replacement = "CodeSignOnCopy" + (f", {values}" if values else "")
        block = block[:attributes.start(1)] + replacement + block[attributes.end(1):]
    elif re.search(r"\bsettings\s*=\s*\{", block):
        block = re.sub(
            r"\bsettings\s*=\s*\{",
            "settings = { ATTRIBUTES = (CodeSignOnCopy, );",
            block,
            count=1,
        )
    else:
        close = block.rfind("}")
        if close < 0:
            raise RuntimeError("Malformed Watch embed PBXBuildFile; cannot add CodeSignOnCopy.")
        block = block[:close] + " settings = { ATTRIBUTES = (CodeSignOnCopy, ); }; " + block[close:]

    if "CodeSignOnCopy" not in block:
        raise RuntimeError("Could not add CodeSignOnCopy to the Watch companion PBXBuildFile.")
    return text[:start] + block + text[end:], True


def main() -> None:
    if not IOS_PROJECT.is_file() or not WATCH_PROJECT.is_file():
        raise SystemExit("Expected Facet.xcodeproj and FacetWatch/FacetWatch.xcodeproj. Run from the repository root.")

    ios = IOS_PROJECT.read_text()
    watch = WATCH_PROJECT.read_text()

    # Resolve the actual target and product UUIDs from the generated watch project.
    watch_target_match = re.search(
        r'(?ms)^\s*([A-F0-9]{24})\s*/\* FacetWatch \*/\s*=\s*\{\s*isa = PBXNativeTarget;.*?productType = "com\.apple\.product-type\.application";',
        watch,
    )
    if not watch_target_match:
        raise SystemExit("FacetWatch target (watchOS application) was not found in FacetWatch.xcodeproj.")
    watch_target_id = watch_target_match.group(1)

    product_match = re.search(
        r'(?m)^\s*([A-F0-9]{24})\s*/\* Facet Watch App\.app \*/\s*=\s*\{isa = PBXFileReference; explicitFileType = "wrapper\.application";.*?path = "Facet Watch App\.app";',
        watch,
    )
    if not product_match:
        raise SystemExit("Facet Watch App.app product reference was not found. Check PRODUCT_NAME in the watch project.")
    watch_product_id = product_match.group(1)

    # Resolve iOS app target, PBXProject and root group.
    ios_target_match = re.search(
        r'(?ms)^\s*([A-F0-9]{24})\s*/\* Facet \*/\s*=\s*\{\s*isa = PBXNativeTarget;.*?productType = "com\.apple\.product-type\.application";',
        ios,
    )
    project_match = re.search(r'(?m)^\s*([A-F0-9]{24})\s*/\* Project object \*/\s*=\s*\{\s*isa = PBXProject;', ios)
    if not ios_target_match or not project_match:
        raise SystemExit("Could not find the Facet iOS target or PBXProject in Facet.xcodeproj.")
    ios_target_id = ios_target_match.group(1)
    project_id = project_match.group(1)
    project_start, project_end, project_text = object_block(ios, project_id, "Project object")
    root_group_match = re.search(r'(?m)^\s*mainGroup = ([A-F0-9]{24});', project_text)
    if not root_group_match:
        raise SystemExit("Could not resolve the root PBXGroup.")
    root_group_id = root_group_match.group(1)

    embed_build_file_id = oid("watch-embed-build-file")
    if "Embed Watch Companion" in ios and "FacetWatch.xcodeproj" in ios:
        ios, repaired = ensure_code_sign_on_copy(ios, embed_build_file_id)
        IOS_PROJECT.write_text(ios)
        if repaired:
            print("Repaired existing Watch embed build file: added CodeSignOnCopy.")
        else:
            print("Watch companion target is already integrated with CodeSignOnCopy.")
        return

    project_ref_id = oid("watch-project-file-ref")
    products_group_id = oid("watch-products-group")
    product_proxy_id = oid("watch-product-container-proxy")
    product_reference_id = oid("watch-product-reference-proxy")
    target_proxy_id = oid("watch-target-container-proxy")
    target_dependency_id = oid("watch-target-dependency")
    embed_phase_id = oid("watch-embed-copy-phase")

    # Add the external project file reference.
    ios = section_insert(
        ios,
        "PBXFileReference",
        f'\t\t{project_ref_id} /* FacetWatch.xcodeproj */ = {{isa = PBXFileReference; lastKnownFileType = "wrapper.pb-project"; path = "{WATCH_PROJECT_REL}"; sourceTree = "<group>"; }};',
    )

    # Product proxy for the remote watch app target.
    ios = section_insert(
        ios,
        "PBXContainerItemProxy",
        f'''\t\t{product_proxy_id} /* Facet Watch App product proxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_ref_id} /* FacetWatch.xcodeproj */;
\t\t\tproxyType = 2;
\t\t\tremoteGlobalIDString = {watch_product_id};
\t\t\tremoteInfo = "Facet Watch App";
\t\t}};'''
        + f'''\n\t\t{target_proxy_id} /* FacetWatch target proxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_ref_id} /* FacetWatch.xcodeproj */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {watch_target_id};
\t\t\tremoteInfo = FacetWatch;
\t\t}};''',
    )

    reference_proxy_block = f'\t\t{product_reference_id} /* Facet Watch App.app */ = {{isa = PBXReferenceProxy; fileType = "wrapper.application"; path = "Facet Watch App.app"; remoteRef = {product_proxy_id} /* Facet Watch App product proxy */; sourceTree = BUILT_PRODUCTS_DIR; }};'
    if "/* Begin PBXReferenceProxy section */" in ios:
        ios = section_insert(ios, "PBXReferenceProxy", reference_proxy_block)
    else:
        marker = "/* Begin PBXResourcesBuildPhase section */"
        ios = ios.replace(marker, "/* Begin PBXReferenceProxy section */\n" + reference_proxy_block + "\n/* End PBXReferenceProxy section */\n" + marker, 1)

    ios = section_insert(
        ios,
        "PBXBuildFile",
        f'\t\t{embed_build_file_id} /* Facet Watch App.app in Embed Watch Companion */ = {{isa = PBXBuildFile; fileRef = {product_reference_id} /* Facet Watch App.app */; settings = {{ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }}; }};',
    )

    # Embed in PlugIns/ (dstSubfolderSpec 13), which is required by Xcode 26+.
    ios = section_insert(
        ios,
        "PBXCopyFilesBuildPhase",
        f'''\t\t{embed_phase_id} /* Embed Watch Companion */ = {{
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\t{embed_build_file_id} /* Facet Watch App.app in Embed Watch Companion */,
\t\t\t);
\t\t\tname = "Embed Watch Companion";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};''',
    )

    ios = section_insert(
        ios,
        "PBXTargetDependency",
        f'\t\t{target_dependency_id} /* PBXTargetDependency: FacetWatch */ = {{isa = PBXTargetDependency; targetProxy = {target_proxy_id} /* FacetWatch target proxy */; }};',
    )

    # Add the Watch copy phase and dependency to the iOS Facet target.
    target_start, target_end, target_text = object_block(ios, ios_target_id, "Facet")
    target_text = re.sub(
        r'(buildPhases = \(.*?)(\n\s*\);)',
        lambda m: m.group(1) + f"\n\t\t\t\t{embed_phase_id} /* Embed Watch Companion */," + m.group(2),
        target_text,
        count=1,
        flags=re.S,
    )
    target_text = re.sub(
        r'(dependencies = \(.*?)(\n\s*\);)',
        lambda m: m.group(1) + f"\n\t\t\t\t{target_dependency_id} /* PBXTargetDependency: FacetWatch */," + m.group(2),
        target_text,
        count=1,
        flags=re.S,
    )
    ios = ios[:target_start] + target_text + ios[target_end:]

    # Add the external project reference and Products group to the navigator.
    ios = section_insert(
        ios,
        "PBXGroup",
        f'\t\t{products_group_id} /* FacetWatch Products */ = {{isa = PBXGroup; children = ( {product_reference_id} /* Facet Watch App.app */, ); name = "FacetWatch Products"; sourceTree = "<group>"; }};',
    )
    root_start, root_end, root_text = object_block(ios, root_group_id)
    children_match = re.search(r'(children = \()(.*?)(\);)', root_text, re.S)
    if not children_match:
        raise RuntimeError("Could not find root group children tuple.")
    root_text = root_text[:children_match.start()] + children_match.group(1) + children_match.group(2) + f"\n\t\t\t\t{project_ref_id} /* FacetWatch.xcodeproj */,\n\t\t\t\t{products_group_id} /* FacetWatch Products */," + children_match.group(3) + root_text[children_match.end():]
    ios = ios[:root_start] + root_text + ios[root_end:]

    # Register the project reference with Xcode's cross-project dependency graph.
    project_start, project_end, project_text = object_block(ios, project_id, "Project object")
    project_text = re.sub(
        r'(mainGroup = [A-F0-9]{24};)',
        r'\1\n\t\t\tprojectReferences = (\n\t\t\t\t{ ProductGroup = ' + products_group_id + '; ProjectRef = ' + project_ref_id + '; },\n\t\t\t);',
        project_text,
        count=1,
    )
    ios = ios[:project_start] + project_text + ios[project_end:]

    # Keep CodeSignOnCopy explicit and verified for the nested Watch app bundle.
    ios, _ = ensure_code_sign_on_copy(ios, embed_build_file_id)
    IOS_PROJECT.write_text(ios)
    print("Integrated watch target:")
    print(f"  iOS app target: {ios_target_id}")
    print(f"  Watch app target: {watch_target_id}")
    print(f"  Embedded product: PlugIns/Facet Watch App.app")
    print(f"  Copy phase destination: PlugIns (dstSubfolderSpec=13)")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"integrate_watch_project: {exc}", file=sys.stderr)
        raise SystemExit(1)
