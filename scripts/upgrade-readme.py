#!/usr/bin/env python3
"""Upgrade Rime recipe repository README.md files from /plum/ v1 to /plum/ 2.0 (rime-cli).

Dry-run by default (prints unified diffs and a summary). Pass -w/--write to apply changes.
"""

from __future__ import annotations

import argparse
import difflib
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

SIGNPOST_LINE = (
    "安裝後按需將方案加入方案列表並重新部署。更多用法，請參閱 "
    "[東風破](https://github.com/rime/plum)、"
    "[配方文檔](https://github.com/rime/home/wiki/Recipes)。"
    "更多配方見 [rime.im/recipes](https://rime.im/recipes/)。"
)

RECIPE_HEADER_RE = re.compile(
    r"^(配方[：:])\s*℞\s*(?:\*\*`([^`]+)`\*\*|\*\*([^*]+)\*\*|`([^`]+)`)\s*$",
    re.MULTILINE,
)

V1_INSTALL_LINE_RE = re.compile(
    r"^\[東風破\]\(https?://github\.com/rime/plum\)\s*安裝口令[：:]\s*`bash\s+rime-install\s+([^`]+)`\s*$"
)

V2_INSTALL_MARKER_RE = re.compile(r"^\s*rime\s+install\s+", re.MULTILINE)

INSTALL_H2_RE = re.compile(r"^##\s+安裝\s*$")
ANY_H2_RE = re.compile(r"^##\s+")
ANY_H3_RE = re.compile(r"^###\s+")
LINK_REF_DEF_RE = re.compile(r"^\[[^\]]+\]:\s+\S+")

# Pure boilerplate required-dependency lead-in from the original v1 template.
# Intentionally does NOT match optional / reverse-lookup notes such as
# "拼音反查、五筆拼音混合輸入依賴於" or "若要使用帶聲調輔碼的方案，可選配" or "構建時依賴".
REQUIRED_DEP_LEAD_RE = re.compile(r"^本方案依賴.*$")
BULLET_ITEM_RE = re.compile(r"^\s*[-*]\s+")

INLINE_LICENSE_RE = re.compile(
    r"^授權條款[：:]\s*見\s*(\[[^\]]+\]\([^)]+\))\s*$"
)
LICENSE_H2_RE = re.compile(r"^##\s+授權條款\s*$", re.MULTILINE)

RESIDUAL_V1_PATTERNS = [
    ("rime-install", re.compile(r"rime-install")),
    ("git.io", re.compile(r"git\.io")),
    ("legacy-colon-param", re.compile(r":(?:customize|add|set|use_\w+):")),
]


@dataclass
class UpgradeResult:
    path: Path
    status: str  # UPDATED, UNCHANGED, SKIPPED, MANUAL
    recipe: str | None = None
    original: str = ""
    updated: str = ""
    notes: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)


def render_install_block(recipe: str) -> list[str]:
    return [
        "使用 [東風破 /plum/](https://github.com/rime/plum) 安裝：",
        "",
        "```sh",
        f"rime install {recipe} --frontend auto",
        "```",
        "",
        SIGNPOST_LINE,
    ]


def infer_recipe_from_git(repo_dir: Path) -> str | None:
    try:
        out = subprocess.check_output(
            ["git", "-C", str(repo_dir), "remote", "get-url", "origin"],
            stderr=subprocess.DEVNULL,
            text=True,
        ).strip()
    except (OSError, subprocess.CalledProcessError):
        return None
    m = re.search(r"github\.com[:/]([^/]+)/([^/]+?)(?:\.git)?$", out)
    if not m:
        return None
    owner, repo = m.group(1), m.group(2)
    if owner == "rime" and repo.startswith("rime-"):
        return repo[len("rime-") :]
    return f"{owner}/{repo}"


def extract_recipe_id(text: str, readme_path: Path, override: str | None) -> str | None:
    if override:
        return override
    m = RECIPE_HEADER_RE.search(text)
    if m:
        return (m.group(2) or m.group(3) or m.group(4) or "").strip()
    for line in text.splitlines():
        im = V1_INSTALL_LINE_RE.match(line.strip())
        if im:
            tokens = im.group(1).split()
            if len(tokens) == 1:
                return tokens[0]
    return infer_recipe_from_git(readme_path.parent)


def strip_required_dep_blocks(lines: list[str]) -> tuple[list[str], int]:
    """Remove boilerplate '本方案依賴...' + following bullet list blocks."""
    out: list[str] = []
    i = 0
    removed = 0
    n = len(lines)
    while i < n:
        if REQUIRED_DEP_LEAD_RE.match(lines[i].strip()):
            j = i + 1
            while j < n and lines[j].strip() == "":
                j += 1
            bullet_start = j
            while j < n and BULLET_ITEM_RE.match(lines[j]):
                j += 1
            if j > bullet_start:
                # Consume following blank lines after removed block
                while j < n and lines[j].strip() == "":
                    j += 1
                removed += 1
                i = j
                continue
        out.append(lines[i])
        i += 1
    return out, removed


def trim_edge_blank_lines(lines: list[str]) -> list[str]:
    start = 0
    end = len(lines)
    while start < end and lines[start].strip() == "":
        start += 1
    while end > start and lines[end - 1].strip() == "":
        end -= 1
    return lines[start:end]


def collapse_blank_lines(lines: list[str]) -> list[str]:
    result: list[str] = []
    prev_blank = False
    for line in lines:
        is_blank = line.strip() == ""
        if is_blank and prev_blank:
            continue
        result.append("" if is_blank else line)
        prev_blank = is_blank
    return trim_edge_blank_lines(result)


def find_trailing_link_refs(lines: list[str]) -> int:
    """Return index where trailing Markdown link reference definitions begin."""
    idx = len(lines)
    while idx > 0 and lines[idx - 1].strip() == "":
        idx -= 1
    ref_start = idx
    found_ref = False
    while ref_start > 0:
        prev = lines[ref_start - 1].strip()
        if LINK_REF_DEF_RE.match(prev):
            found_ref = True
            ref_start -= 1
        elif prev == "" and found_ref:
            # Check if another ref definition precedes the blank line
            k = ref_start - 2
            while k >= 0 and lines[k].strip() == "":
                k -= 1
            if k >= 0 and LINK_REF_DEF_RE.match(lines[k].strip()):
                ref_start -= 1
            else:
                break
        else:
            break
    return ref_start if found_ref else len(lines)


def scan_residual_v1(text: str) -> list[str]:
    warnings: list[str] = []
    for lineno, line in enumerate(text.splitlines(), start=1):
        for label, pat in RESIDUAL_V1_PATTERNS:
            if pat.search(line):
                snippet = line.strip()
                if len(snippet) > 90:
                    snippet = snippet[:87] + "..."
                warnings.append(f"L{lineno} [{label}]: {snippet}")
    return warnings


def upgrade_readme(
    readme_path: Path,
    *,
    drop_deps: bool = True,
    keep_license_inline: bool = False,
    recipe_override: str | None = None,
) -> UpgradeResult:
    with readme_path.open("r", encoding="utf-8", newline="") as fh:
        raw_original = fh.read()
    newline = "\r\n" if "\r\n" in raw_original else "\n"
    original = raw_original.replace("\r\n", "\n")
    had_trailing_nl = original.endswith("\n")

    recipe = extract_recipe_id(original, readme_path, recipe_override)
    has_v1_marker = any(
        k in original for k in ("rime-install", "東風破", "配方：", "配方:")
    )
    if not has_v1_marker:
        return UpgradeResult(
            path=readme_path,
            status="SKIPPED",
            recipe=recipe,
            original=original,
            updated=original,
            notes=["不含 plum/配方 標記，已跳過"],
        )

    lines = original.splitlines()
    notes: list[str] = []

    # Locate `## 安裝`
    install_idx = next(
        (i for i, line in enumerate(lines) if INSTALL_H2_RE.match(line)), None
    )
    if install_idx is None:
        residual = scan_residual_v1(original)
        if residual:
            return UpgradeResult(
                path=readme_path,
                status="MANUAL",
                recipe=recipe,
                original=original,
                updated=original,
                notes=["未找到標準 `## 安裝` 章節（可能使用自訂標題如 `## 自動安裝`）"],
                warnings=residual,
            )
        return UpgradeResult(
            path=readme_path,
            status="SKIPPED",
            recipe=recipe,
            original=original,
            updated=original,
            notes=["未找到 `## 安裝` 且無殘留 v1 命令，已跳過"],
        )

    if not recipe:
        return UpgradeResult(
            path=readme_path,
            status="MANUAL",
            recipe=None,
            original=original,
            updated=original,
            notes=["無法推導配方標識，請以 --recipe 手動指定"],
            warnings=scan_residual_v1(original),
        )

    # Locate end of `## 安裝` section (next `## ` or trailing link ref definitions or EOF)
    section_end = len(lines)
    for i in range(install_idx + 1, len(lines)):
        if ANY_H2_RE.match(lines[i]):
            section_end = i
            break
    trailing_ref_idx = find_trailing_link_refs(lines)
    if section_end == len(lines) and trailing_ref_idx < section_end:
        section_end = trailing_ref_idx

    # Within `## 安裝`, separate preamble (before first `### `) from subsections
    sub_idx = next(
        (
            i
            for i in range(install_idx + 1, section_end)
            if ANY_H3_RE.match(lines[i])
        ),
        section_end,
    )

    preamble = lines[install_idx + 1 : sub_idx]
    subsections = lines[sub_idx:section_end]

    # Check if already upgraded in preamble
    preamble_text = "\n".join(preamble)
    already_v2 = bool(V2_INSTALL_MARKER_RE.search(preamble_text))

    # Extract trailing inline license line (either in preamble or end of subsections)
    extracted_license_link: str | None = None
    has_license_h2 = bool(LICENSE_H2_RE.search(original))
    if not keep_license_inline and not has_license_h2:
        if subsections:
            for k in range(len(subsections) - 1, -1, -1):
                if subsections[k].strip() == "":
                    continue
                lm = INLINE_LICENSE_RE.match(subsections[k].strip())
                if lm:
                    extracted_license_link = lm.group(1)
                    subsections = subsections[:k]
                break
        else:
            for k in range(len(preamble) - 1, -1, -1):
                if preamble[k].strip() == "":
                    continue
                lm = INLINE_LICENSE_RE.match(preamble[k].strip())
                if lm:
                    extracted_license_link = lm.group(1)
                    preamble = preamble[:k]
                break

    # Remove pure boilerplate required-dependency blocks in preamble
    removed_deps = 0
    if drop_deps and not already_v2:
        preamble, removed_deps = strip_required_dep_blocks(preamble)
        if removed_deps:
            notes.append(f"已移除 {removed_deps} 處舊版必選依賴列表")

    # Replace v1 install command line in preamble
    new_preamble: list[str] = []
    replaced_v1_cmd = False
    for line in preamble:
        vm = V1_INSTALL_LINE_RE.match(line.strip()) if not already_v2 else None
        if vm:
            extra_pkgs = [t for t in vm.group(1).split() if t != recipe]
            if extra_pkgs:
                notes.append(f"原口令另含參數: {' '.join(extra_pkgs)}")
            if new_preamble and new_preamble[-1].strip() != "":
                new_preamble.append("")
            new_preamble.extend(render_install_block(recipe))
            new_preamble.append("")
            replaced_v1_cmd = True
        else:
            new_preamble.append(line)

    # Edge case: `## 安裝` only had required-dep list and no v1 install command line
    # (e.g. lotem/rime-combo-jyutping)
    if not already_v2 and not replaced_v1_cmd and removed_deps > 0:
        new_preamble = render_install_block(recipe) + ([""] + new_preamble if new_preamble else [])
        replaced_v1_cmd = True
        notes.append("原 `## 安裝` 缺安裝口令，已補入 2.0 安裝說明")

    # Reassemble document
    before_install = lines[:install_idx]
    after_install = lines[section_end:]

    # Normalize header badge & http://rime.im only in before_install (plus full text safe normalization)
    norm_before: list[str] = []
    for line in before_install:
        line = line.replace("[Rime](http://rime.im)", "[Rime](https://rime.im)")
        hm = RECIPE_HEADER_RE.match(line)
        if hm:
            rid = (hm.group(2) or hm.group(3) or hm.group(4) or "").strip()
            line = f"配方：℞ **`{rid}`**"
        norm_before.append(line)

    # Assemble `## 安裝` body cleanly (never rewrite interior lines of subsections / after_install)
    clean_preamble = collapse_blank_lines(new_preamble)
    clean_subsections = trim_edge_blank_lines(subsections)
    clean_after = trim_edge_blank_lines(after_install)

    rebuilt: list[str] = list(norm_before)
    while rebuilt and rebuilt[-1].strip() == "":
        rebuilt.pop()
    if rebuilt:
        rebuilt.append("")
    rebuilt.append("## 安裝")
    if clean_preamble:
        rebuilt.append("")
        rebuilt.extend(clean_preamble)
    if clean_subsections:
        rebuilt.append("")
        rebuilt.extend(clean_subsections)
    if extracted_license_link:
        rebuilt.append("")
        rebuilt.append("## 授權條款")
        rebuilt.append("")
        rebuilt.append(f"見 {extracted_license_link}")
    if clean_after:
        rebuilt.append("")
        rebuilt.extend(clean_after)

    updated = "\n".join(rebuilt) + ("\n" if had_trailing_nl or rebuilt else "")
    raw_updated = updated.replace("\n", newline) if newline != "\n" else updated

    # Check if there were extra lines preserved in preamble (informational)
    if replaced_v1_cmd:
        v2_lines_set = set(render_install_block(recipe))
        extra_preamble = [
            l.strip()
            for l in clean_preamble
            if l.strip() and l.strip() not in v2_lines_set
        ]
        if extra_preamble:
            notes.append(f"保留 `## 安裝` 內額外說明 ({len(extra_preamble)} 行)")

    warnings = scan_residual_v1(updated)
    if not replaced_v1_cmd and not already_v2 and warnings:
        return UpgradeResult(
            path=readme_path,
            status="MANUAL",
            recipe=recipe,
            original=raw_original,
            updated=raw_original,
            notes=["`## 安裝` 結構非常規（未自動改寫，請人工檢查）"],
            warnings=warnings,
        )

    if raw_updated == raw_original:
        status = "MANUAL" if warnings else "UNCHANGED"
    else:
        status = "UPDATED"

    return UpgradeResult(
        path=readme_path,
        status=status,
        recipe=recipe,
        original=raw_original,
        updated=raw_updated,
        notes=notes,
        warnings=warnings,
    )


def resolve_targets(raw_paths: list[str]) -> list[Path]:
    targets: list[Path] = []
    seen: set[Path] = set()
    for raw in raw_paths:
        p = Path(raw).expanduser()
        if p.is_dir():
            cand = p / "README.md"
        else:
            cand = p
        if not cand.is_file():
            print(f"[SKIP] 找不到檔案: {cand}", file=sys.stderr)
            continue
        resolved = cand.resolve()
        if resolved not in seen:
            seen.add(resolved)
            targets.append(cand)
    return targets


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="將 /plum/ v1 配方倉庫 README.md 批量升級爲 /plum/ 2.0 (rime-cli) 風格（默認白跑預覽 diff）。"
    )
    parser.add_argument(
        "paths",
        nargs="+",
        metavar="PATH",
        help="配方倉庫目錄或 README.md 檔案路徑（可傳入多個）",
    )
    parser.add_argument(
        "-w",
        "--write",
        action="store_true",
        help="將改動寫回檔案（不指定時僅預覽 diff）",
    )
    parser.add_argument(
        "--keep-deps",
        action="store_true",
        help="保留 `## 安裝` 中原有的「本方案依賴於」列表（默認移除）",
    )
    parser.add_argument(
        "--keep-license-inline",
        action="store_true",
        help="保留行內「授權條款：見 [LICENSE](LICENSE)」（默認升爲 `## 授權條款`）",
    )
    parser.add_argument(
        "--recipe",
        help="手動指定配方標識（僅在傳入單個目標時可用）",
    )
    parser.add_argument(
        "-q",
        "--quiet",
        action="store_true",
        help="不顯示詳細 diff，僅輸出彙總",
    )

    args = parser.parse_args(argv)
    targets = resolve_targets(args.paths)
    if not targets:
        return 1
    if args.recipe and len(targets) != 1:
        parser.error("--recipe 僅支持單個目標")

    results: list[UpgradeResult] = []
    for target in targets:
        res = upgrade_readme(
            target,
            drop_deps=not args.keep_deps,
            keep_license_inline=args.keep_license_inline,
            recipe_override=args.recipe,
        )
        results.append(res)

        if res.status == "UPDATED":
            if not args.quiet:
                diff = difflib.unified_diff(
                    res.original.replace("\r\n", "\n").splitlines(keepends=True),
                    res.updated.replace("\r\n", "\n").splitlines(keepends=True),
                    fromfile=f"a/{res.path}",
                    tofile=f"b/{res.path}",
                )
                sys.stdout.writelines(diff)
            if args.write:
                with res.path.open("w", encoding="utf-8", newline="") as fh:
                    fh.write(res.updated)

    # Print summary
    mode = "已寫入" if args.write else "預覽模式（加 -w/--write 實際寫入）"
    print(f"\n=== 彙總 ({mode}) ===")
    counts: dict[str, int] = {"UPDATED": 0, "UNCHANGED": 0, "MANUAL": 0, "SKIPPED": 0}
    for res in results:
        counts[res.status] = counts.get(res.status, 0) + 1
        tag = res.status
        if res.status == "UPDATED" and res.warnings:
            tag = "UPDATED+WARN"
        detail_parts = []
        if res.recipe:
            detail_parts.append(f"℞ {res.recipe}")
        if res.notes:
            detail_parts.extend(res.notes)
        detail = f" ({'; '.join(detail_parts)})" if detail_parts else ""
        print(f"  [{tag:<12}] {res.path}{detail}")
        for w in res.warnings:
            print(f"      ! 需人工複核 {w}")

    print(
        f"\n合計: {len(results)} 份 | "
        f"可升級 {counts['UPDATED']} | "
        f"無變動 {counts['UNCHANGED']} | "
        f"需人工處理 {counts['MANUAL']} | "
        f"已跳過 {counts['SKIPPED']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
