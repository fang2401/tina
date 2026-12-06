#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 Vorssaint

"""Check agent entry points, tracked Markdown links, and Swift source headers."""

import os
import re
import subprocess
import sys
import unicodedata
from functools import lru_cache
from html import unescape
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
# Covers Tina’s single-line inline links and reference definitions. Fenced
# examples, code spans and comments are skipped. No network requests are made.
DESTINATION = r"(?:<(?P<angled>[^>]+)>|(?P<plain>[^\s()]+))"
TITLE = r"(?:[ \t]+['\"][^\n]*?['\"])?"
MARKUP = re.compile(
    r"(?P<comment><!--.*?(?:-->|$))"
    r"|(?<!`)(?P<ticks>`+)(?!`).*?(?<!`)(?P=ticks)(?!`)"
    r"|(?<!\\)\[[^\[\]]+\]\(" + DESTINATION + TITLE + r"\)"
    r"|<(?:a|img|source)\b[^>]*?\b(?:href|src)=[\"'](?P<html_path>[^\"']+)[\"']"
)
REFERENCE = re.compile(r"^ {0,3}\[[^\[\]]+\]:[ \t]*" + DESTINATION + TITLE + r"\s*$")
HEADING = re.compile(r"^ {0,3}#{1,6}[ \t]+(.+?)\s*$")
UNDERLINE = re.compile(r"^ {0,3}(?:=+|-+)\s*$")
HTML_ANCHOR = re.compile(r"<a\b[^>]*\b(?:id|name)=[\"']([^\"']+)[\"']")
LICENSE = re.compile(r"// SPDX-License-Identifier: (?:MIT|GPL-3\.0-or-later)")
COPYRIGHT = re.compile(r"// Copyright \(C\) \d{4}(?:-\d{4})? \S.*")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")


def visible_lines(text):
    fence = None
    in_comment = False
    for line_number, line in enumerate(text.splitlines(), 1):
        if in_comment:
            _, end, line = line.partition("-->")
            if not end:
                continue
            in_comment = False
        marker = FENCE.match(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = None
            continue
        if marker:
            fence = marker[1]
            continue

        comments = [match for match in MARKUP.finditer(line) if match["comment"]]
        for match in reversed(comments):
            line = line[:match.start()] + line[match.end():]
        if comments:
            in_comment = not comments[-1]["comment"].endswith("-->")
        yield line_number, line


@lru_cache(maxsize=None)
def markdown_anchors(document):
    anchors = set()
    headings = set()
    previous = ""
    previous_number = 0
    for line_number, line in visible_lines(document.read_text(encoding="utf-8")):
        anchors.update(HTML_ANCHOR.findall(line))
        match = HEADING.match(line)
        heading = match[1] if match else None
        if UNDERLINE.fullmatch(line) and line_number == previous_number + 1 and previous:
            heading = previous
        # A separate heading or block marker cannot start an underlined heading.
        previous = "" if heading or line.lstrip().startswith(("#", "<", ">", "- ", "* ", "+ ", "|")) else line.strip()
        previous_number = line_number
        if not heading:
            continue
        title = re.sub(r"\s+#+$", "", heading)
        title = re.sub(r"!?\[([^\[\]]+)\]\([^)]*\)", r"\1", title)
        title = unescape(re.sub(r"<[^>]+>", "", title)).lower()
        # Keep word characters, combining marks, spaces and hyphens. Strip
        # common emphasis markers first so underscores within words survive.
        title = re.sub(r"(?<!\w)(_+)([^_]+)\1(?!\w)", r"\2", title)
        slug = "".join(
            "-" if char == " " else char
            for char in title
            if char in "-_ " or unicodedata.category(char)[0] in "LMN"
        )
        anchor = slug
        suffix = 1
        while anchor in headings:
            anchor = f"{slug}-{suffix}"
            suffix += 1
        headings.add(anchor)
    return anchors | headings


def check_links(document, text, tracked, root):
    for line_number, line in visible_lines(text):
        reference = REFERENCE.match(line)
        matches = (reference,) if reference else MARKUP.finditer(line)
        for match in matches:
            target = match["angled"] or match["plain"] or match.groupdict().get("html_path")
            if not target:
                continue
            url = urlsplit(target)
            if url.scheme or url.netloc:
                continue
            path = (document.parent / unquote(url.path)).resolve() if url.path else document
            location = f"{document.relative_to(root)}:{line_number}"
            if path not in tracked or not path.exists():
                yield f"{location}: broken local link {target}"
            elif url.fragment and path.suffix.lower() == ".md" and path.is_file():
                if unquote(url.fragment) not in markdown_anchors(path):
                    yield f"{location}: unknown Markdown anchor {target}"


def tracked_paths(root):
    paths = subprocess.check_output(["git", "ls-files", "-z"], cwd=root)
    return {root / os.fsdecode(name) for name in paths.split(b"\0") if name}


def check_swift_headers(root, sources):
    for source in sorted(sources):
        with source.open(encoding="utf-8") as stream:
            license_line = stream.readline().rstrip()
            copyright_line = stream.readline().rstrip()
        if not LICENSE.fullmatch(license_line) or not COPYRIGHT.fullmatch(copyright_line):
            yield f"{source.relative_to(root)}: expected app SPDX and copyright headers on lines 1–2"


def check_documents(root, files):
    skills = root / ".agents/skills"
    claude = root / ".claude/skills"
    canonical = sorted(skill for skill in skills.glob("*/SKILL.md") if skill.is_file())
    if not canonical:
        yield "No canonical skill found under .agents/skills/<name>/SKILL.md"

    expected = {skill.parent.name for skill in canonical}
    for skill in canonical:
        entry = claude / skill.parent.name
        target = os.path.relpath(skill.parent, claude)
        if not entry.is_symlink() or os.readlink(entry) != target:
            yield f"{entry.relative_to(root)} must be a relative symlink to {target}"
    if claude.is_dir():
        for entry in sorted(claude.iterdir()):
            if not entry.name.startswith(".") and entry.name not in expected:
                yield f"{entry.relative_to(root)} has no canonical skill"

    required = {root / "AGENTS.md", root / "CLAUDE.md"}
    documents = sorted(required | {path for path in files if path.suffix.lower() == ".md"})
    tracked = {root}
    for file in files:
        tracked.add(file.resolve())
        tracked.update(parent for parent in file.parents if parent.is_relative_to(root))
    for document in documents:
        if not document.is_file():
            yield f"Missing {document.relative_to(root)}"
            continue
        text = document.read_text(encoding="utf-8")
        if document == root / "CLAUDE.md" and "@AGENTS.md" not in text.splitlines():
            yield "CLAUDE.md must import @AGENTS.md"
        yield from check_links(document, text, tracked, root)


def main():
    files = tracked_paths(ROOT)
    sources = {path for path in files if path.is_relative_to(ROOT / "Sources/Tina")
               and path.suffix == ".swift" and path.exists()}
    errors = [*check_documents(ROOT, files), *check_swift_headers(ROOT, sources)]
    for error in errors:
        print(f"Repository contracts: {error}", file=sys.stderr)
    if errors:
        return 1
    print("✓ Repository contracts: agent entry points, local Markdown links and app source headers")
    return 0


if __name__ == "__main__":
    sys.exit(main())
