#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 Vorssaint

"""Check Tina's agent entry points and simple inline Markdown links offline."""

import os
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
GUIDES = (
    ROOT / "AGENTS.md",
    ROOT / "CLAUDE.md",
    ROOT / "Tests/AGENTS.md",
    ROOT / "docs/AGENT-GUIDE.md",
    ROOT / "docs/AGENT-RESEARCH.md",
    ROOT / "docs/AGENT-RESEARCH-SURVEY.md",
    ROOT / "docs/AGENT-WALKTHROUGHS.md",
    ROOT / "docs/AI-CONTRIBUTIONS.md",
    ROOT / "docs/DEVELOPMENT.md",
)
# Check single-line inline Markdown links and skip literal examples.
MARKUP = re.compile(
    r"(?P<comment><!--.*?(?:-->|$))"
    r"|(?<!`)(?P<ticks>`+)(?!`).*?(?<!`)(?P=ticks)(?!`)"
    r"|(?<!\\)\[[^\[\]]+\]\((?:<(?P<angled>[^>]+)>|(?P<plain>[^\s()]+))"
    r"(?:[ \t]+['\"][^\n]*?['\"])?\)"
)
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")


def check_links(document, text):
    fence = None
    in_comment = False
    for line_number, line in enumerate(text.splitlines(), 1):
        if in_comment:
            _, end, line = line.partition("-->")
            if not end:
                continue
            in_comment = False
        else:
            marker = FENCE.match(line)
            if fence:
                if marker and marker[1].startswith(fence) and not marker[2].strip():
                    fence = None
                continue
            if marker:
                fence = marker[1]
                continue

        for match in MARKUP.finditer(line):
            if match["comment"]:
                in_comment = not match["comment"].endswith("-->")
            target = match["angled"] or match["plain"]
            if not target:
                continue
            url = urlsplit(target)
            if url.scheme or url.netloc or not url.path:
                continue
            if not (document.parent / unquote(url.path)).exists():
                yield f"{document.relative_to(ROOT)}:{line_number}: broken local link {target}"


def check_documents():
    skills = ROOT / ".agents/skills"
    claude = ROOT / ".claude/skills"
    canonical = sorted(skill for skill in skills.glob("*/SKILL.md") if skill.is_file())
    if not canonical:
        yield "No canonical skill found under .agents/skills/<name>/SKILL.md"

    expected = {skill.parent.name for skill in canonical}
    for skill in canonical:
        entry = claude / skill.parent.name
        target = os.path.relpath(skill.parent, claude)
        if not entry.is_symlink() or os.readlink(entry) != target:
            yield f"{entry.relative_to(ROOT)} must be a relative symlink to {target}"
    if claude.is_dir():
        for entry in sorted(claude.iterdir()):
            if not entry.name.startswith(".") and entry.name not in expected:
                yield f"{entry.relative_to(ROOT)} has no canonical skill"

    for document in [*GUIDES, *canonical]:
        if not document.is_file():
            yield f"Missing {document.relative_to(ROOT)}"
            continue
        text = document.read_text(encoding="utf-8")
        if document == ROOT / "CLAUDE.md" and "@AGENTS.md" not in text.splitlines():
            yield "CLAUDE.md must import @AGENTS.md"
        yield from check_links(document, text)


def main():
    errors = list(check_documents())
    for error in errors:
        print(f"Agent docs: {error}", file=sys.stderr)
    if errors:
        return 1
    print("✓ Agent docs: entry points, skill links and local Markdown paths")
    return 0


if __name__ == "__main__":
    sys.exit(main())
