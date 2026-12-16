#!/usr/bin/env python3
"""Configure manual code signing strictly on the Runner target's Release build.

Passing PROVISIONING_PROFILE_SPECIFIER or PRODUCT_BUNDLE_IDENTIFIER as top-level
xcodebuild arguments overrides every target in the workspace (including CocoaPods
frameworks and SwiftPM packages), which causes signing failures and bundle ID
collisions. This script scopes manual CI signing exclusively to Runner/Release
in ios/Runner.xcodeproj/project.pbxproj on ephemeral CI runners.
"""

from __future__ import annotations

import argparse
import pathlib
import re
import sys


def _pbx_quote(value: str) -> str:
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def _find_balanced_block(text: str, open_brace_idx: int) -> int:
    depth = 0
    in_string = False
    escaped = False
    for idx in range(open_brace_idx, len(text)):
        ch = text[idx]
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
                return idx
    raise ValueError("Unbalanced braces while parsing project.pbxproj")


def _upsert_build_setting(block: str, key: str, value: str, indent: str = "\t\t\t\t") -> str:
    quoted_key = f'"{key}"' if any(c in key for c in "[]* ") else key
    quoted_val = value if re.fullmatch(r"[A-Za-z0-9_.]+", value) else _pbx_quote(value)
    line = f"{indent}{quoted_key} = {quoted_val};"

    pattern = re.compile(
        rf"^[ \t]*(?:\"{re.escape(key)}\"|{re.escape(key)})[ \t]*=[^;]*;[ \t]*$",
        re.MULTILINE,
    )
    if pattern.search(block):
        return pattern.sub(lambda _: line, block, count=1)

    close_idx = block.rfind("}")
    if close_idx == -1:
        raise ValueError("Malformed buildSettings block")
    line_start = block.rfind("\n", 0, close_idx)
    insert_at = line_start + 1 if line_start != -1 else close_idx
    return f"{block[:insert_at]}{line}\n{block[insert_at:]}"


def configure_signing(
    pbxproj_path: pathlib.Path,
    *,
    team_id: str,
    bundle_id: str,
    sign_identity: str,
    profile_uuid: str,
    target_name: str = "Runner",
    config_name: str = "Release",
) -> None:
    text = pbxproj_path.read_text(encoding="utf-8")

    # 1. Locate Runner PBXNativeTarget and its buildConfigurationList ID.
    native_target_re = re.compile(
        r"([0-9A-F]{24})\s*/\*\s*" + re.escape(target_name) + r"\s*\*/\s*=\s*\{",
    )
    target_id = None
    config_list_id = None
    for match in native_target_re.finditer(text):
        end = _find_balanced_block(text, match.end() - 1)
        body = text[match.start() : end + 1]
        if (
            "isa = PBXNativeTarget;" in body
            and f"name = {target_name};" in body
        ):
            target_id = match.group(1)
            cl_match = re.search(r"buildConfigurationList\s*=\s*([0-9A-F]{24})\b", body)
            if cl_match:
                config_list_id = cl_match.group(1)
            break

    if not target_id or not config_list_id:
        raise RuntimeError(
            f"Could not find PBXNativeTarget '{target_name}' in {pbxproj_path}",
        )

    # 2. Locate the Release XCBuildConfiguration ID in that XCConfigurationList.
    cl_re = re.compile(rf"{config_list_id}\s*(?:/\*[^*]*\*/\s*)?=\s*\{{")
    cl_match = cl_re.search(text)
    if not cl_match:
        raise RuntimeError(f"Could not find XCConfigurationList {config_list_id}")
    cl_end = _find_balanced_block(text, cl_match.end() - 1)
    cl_body = text[cl_match.start() : cl_end + 1]

    cfg_match = re.search(
        rf"([0-9A-F]{{24}})\s*/\*\s*{re.escape(config_name)}\s*\*/",
        cl_body,
    )
    if not cfg_match:
        raise RuntimeError(
            f"Could not find '{config_name}' config in list {config_list_id}",
        )
    release_cfg_id = cfg_match.group(1)

    # 3. Update buildSettings inside that exact XCBuildConfiguration only.
    cfg_re = re.compile(rf"{release_cfg_id}\s*(?:/\*[^*]*\*/\s*)?=\s*\{{")
    cfg_block_match = cfg_re.search(text)
    if not cfg_block_match:
        raise RuntimeError(f"Could not find XCBuildConfiguration {release_cfg_id}")
    cfg_end = _find_balanced_block(text, cfg_block_match.end() - 1)
    cfg_body = text[cfg_block_match.start() : cfg_end + 1]

    bs_match = re.search(r"buildSettings\s*=\s*\{", cfg_body)
    if not bs_match:
        raise RuntimeError(f"Missing buildSettings in {release_cfg_id}")
    bs_start = cfg_block_match.start() + bs_match.end() - 1
    bs_end = _find_balanced_block(text, bs_start)
    bs_block = text[bs_start : bs_end + 1]

    updates = {
        "CODE_SIGN_STYLE": "Manual",
        "CODE_SIGN_IDENTITY": sign_identity,
        "CODE_SIGN_IDENTITY[sdk=iphoneos*]": sign_identity,
        "DEVELOPMENT_TEAM": team_id,
        "PRODUCT_BUNDLE_IDENTIFIER": bundle_id,
        "PROVISIONING_PROFILE_SPECIFIER": profile_uuid,
    }
    for key, val in updates.items():
        bs_block = _upsert_build_setting(bs_block, key, val)

    text = text[:bs_start] + bs_block + text[bs_end + 1 :]

    # 4. Also mark ProvisioningStyle = Manual in TargetAttributes for Runner.
    ta_match = re.search(r"TargetAttributes\s*=\s*\{", text)
    if ta_match:
        ta_start = ta_match.end() - 1
        ta_end = _find_balanced_block(text, ta_start)
        ta_block = text[ta_start : ta_end + 1]
        entry_match = re.search(rf"{target_id}\s*=\s*\{{", ta_block)
        if entry_match:
            e_start = ta_start + entry_match.end() - 1
            e_end = _find_balanced_block(text, e_start)
            e_block = text[e_start : e_end + 1]
            e_block = _upsert_build_setting(
                e_block, "ProvisioningStyle", "Manual", indent="\t\t\t\t\t\t"
            )
            text = text[:e_start] + e_block + text[e_end + 1 :]

    pbxproj_path.write_text(text, encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pbxproj", required=True, type=pathlib.Path)
    parser.add_argument("--team-id", required=True)
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--sign-identity", required=True)
    parser.add_argument("--profile-uuid", required=True)
    args = parser.parse_args()

    configure_signing(
        args.pbxproj,
        team_id=args.team_id,
        bundle_id=args.bundle_id,
        sign_identity=args.sign_identity,
        profile_uuid=args.profile_uuid,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
