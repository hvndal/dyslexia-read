#!/usr/bin/env python3
"""Rebuild and verify the bundled reader fonts for Dyslexia Read (iOS).

This script builds six of the bundled files: upstream static TrueType files (SIL OFL 1.1) plus their licence texts. The six
families added in 1.2 (ADDED below) are in the repository exactly as published; the script checks that they stay that way.
Lexend and Literata are installed byte for byte as published. Atkinson Hyperlegible is
the upstream "Atkinson Hyperlegible Next" v2.001 with ONLY its name table changed (family,
unique ID, full name and PostScript name drop the word "Next", ID 10 describes the change) so
the PostScript names the app asks for through UIFont(name:) stay AtkinsonHyperlegible-Regular and
-Bold. The build proves that every other table, and every head field except checksumAdjustment,
is byte-identical to upstream. Nothing is instanced, subset, merged or hinted again.

Run it in isolated mode so Python never imports code from the download cache:

    python3 -I tools/fonts/build_fonts.py                 # download, install, verify
    python3 -I tools/fonts/build_fonts.py --verify-only   # verify what is installed
    python3 -I tools/fonts/build_fonts.py --update-doc docs/FONTS.md

Requires only the standard library and fontTools (any 4.x). No network is used when
every file is already in the cache with the pinned sha256 (or with --offline).

Exit codes: 0 ok, 1 integrity/verification failure, 2 only content-coverage gaps.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.metadata
import re
import shutil
import socket
import sys
import urllib.request
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

from fontTools.ttLib import TTFont

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_DEST = REPO_ROOT / "DyslexiaRead" / "Resources" / "Fonts"
DEFAULT_CONTENT = REPO_ROOT / "Packages" / "DRCore" / "Sources" / "DRCore" / "Content"
# Global rule: downloads live on the D drive, never on the small root partition.
DEFAULT_CACHE = Path("/mnt/storage/Downloads/dyslexia-read-fonts")
RAW = "https://raw.githubusercontent.com/googlefonts/{repo}/{commit}/{path}"


# --------------------------------------------------------------------------- manifest

@dataclass(frozen=True)
class FontFile:
    filename: str      # installed file; also the expected PostScript name + ".ttf"
    style: str         # "Regular" or "Bold"
    weight: int        # expected OS/2 usWeightClass
    sha256: str        # sha256 of the INSTALLED file
    upstream: str = ""         # upstream file name when it is renamed on install (name table only)
    upstream_sha256: str = ""  # sha256 of that upstream file


@dataclass(frozen=True)
class Family:
    cache_dir: str
    display: str       # expected name ID 1
    stem: str          # used in OFL-<stem>.txt
    repo: str
    commit: str        # pinned upstream commit (full sha)
    ref_note: str      # human description of that commit
    ttf_dir: str       # path of the static TTFs inside the repo
    ofl_sha256: str
    files: tuple[FontFile, ...]
    renamed_from: str = ""     # upstream family name (name ID 1) when files are renamed on install


FAMILIES: tuple[Family, ...] = (
    Family(
        cache_dir="atkinson-next", display="Atkinson Hyperlegible", stem="AtkinsonHyperlegible",
        repo="atkinson-hyperlegible-next",
        commit="7925f50f649b3813257faf2f4c0b381011f434f1",
        ref_note="master HEAD (2025-02-21, 'Fix Cairo in CI'); TTFs last built in 5d633f80fc (2024-11-20)",
        ttf_dir="fonts/ttf",
        ofl_sha256="aca6a428580965d2297d1b718042dd427c2a9443ece3b0d02d758e161e0c4030",
        files=(
            FontFile("AtkinsonHyperlegible-Regular.ttf", "Regular", 400, "a692f1d5028c0360bb6331157d8a000d93143f56a2d8d28624cab88f82bf9b4a",
                     upstream="AtkinsonHyperlegibleNext-Regular.ttf",
                     upstream_sha256="88ed5c31a71584c7772963b02d04bef1eb7e3d2e9c8b9cb204339b1f82cf432c"),
            FontFile("AtkinsonHyperlegible-Bold.ttf", "Bold", 700, "25f59ff917899768d217a221dfba8c5b3eb692dc979b9d6cb10902371c8d4601",
                     upstream="AtkinsonHyperlegibleNext-Bold.ttf",
                     upstream_sha256="994414047df66bb4998d01c1cb1eeb4a2ddc4622d1aa56bbb8adbeca7645b041"),
        ),
        renamed_from="Atkinson Hyperlegible Next",
    ),
    Family(
        cache_dir="lexend", display="Lexend", stem="Lexend",
        repo="lexend",
        commit="7894f02b2e7eabc48595f1d4eff3b17b48c6e651",
        ref_note="master HEAD (2023-03-02); TTFs last changed in cd26b9c253 (2022-09-22)",
        ttf_dir="fonts/lexend/ttf",
        ofl_sha256="5da8505887d0fa7fe963445fd58852707fda34adfeb65af25c99d152bab285bd",
        files=(
            FontFile("Lexend-Regular.ttf", "Regular", 400,
                     "e2082c28389e9871d5d77ae9163d5c0c1c259fe39bdac91f73d56a600b61f60f"),
            FontFile("Lexend-Bold.ttf", "Bold", 700,
                     "4509838acc21f2c066e9874c9c5eb52b9b8cdac1771a9c1fe9e7e2cda41ce082"),
        ),
    ),
    Family(
        cache_dir="literata", display="Literata", stem="Literata",
        repo="literata",
        commit="0c2761b727a1b3a7cffd313c37f0f5163dfc7a63",
        ref_note="release tag 3.103 (2023-05-19, 'Built fonts 3.103')",
        ttf_dir="fonts/ttf",
        ofl_sha256="8742963604cd89dc81437811a850018fc03b2bfad686d7422c8235967c87614e",
        files=(
            FontFile("Literata-Regular.ttf", "Regular", 400,
                     "0390890de9bb9d5862a6ba4125b82c61792ccc3d66b63e73eee75c1a16fcd208"),
            FontFile("Literata-Bold.ttf", "Bold", 700,
                     "b6af95b3b443cdbce964aa06741596987f2f5c3ede46a2bc846e5addd99d061f"),
        ),
    ),
)

@dataclass(frozen=True)
class AddedFamily:
    """A family added in 1.2. The files are in the repository exactly as published: never subset, rename or change them
    (OpenDyslexic has a Reserved Font Name). They are only checked here, not downloaded."""
    display: str
    licence: str
    licence_sha256: str
    source: str
    files: tuple[FontFile, ...]


ADDED: tuple[AddedFamily, ...] = (
    AddedFamily("Inclusive Sans", "OFL-InclusiveSans.txt",
                "84048759136f41584eff64a65d823601a4f3348970a484ad4f403f379e3e6235",
                "Google Fonts v5", (
        FontFile("InclusiveSans-Regular.ttf", "Regular", 400, "7ac74fad49ddb77620e0b500d3292d06b57b3844e0d77a630a149820cb63ec06"),
        FontFile("InclusiveSans-Bold.ttf", "Bold", 700, "6eb9fc6ea10cf4910dd5c84b5892832ff9c6f8d01c9d3b122eb7a11ff7df047f"),
    )),
    AddedFamily("Luciole", "CC-BY-4.0-Luciole.txt",
                "22e26f983191926c0a9780999950eb694ae3336135c2e3c818649cbe58f346da",
                "https://www.luciole-vision.com, version 2.002", (
        FontFile("Luciole-Regular.ttf", "Regular", 400, "271b6265f16681c26b3fb169509585109a43fe321e56809191f2f22d632d9353"),
        FontFile("Luciole-Bold.ttf", "Bold", 700, "39852eea069d678d389cc621d9418c94172261d4af940a8e6602578e4e2284ed"),
    )),
    AddedFamily("Aleo", "OFL-Aleo.txt",
                "3f1cfc8f3d618734a6ce4c38a17c2f75ab9ff9526d079a364fdac8308460976c",
                "Google Fonts v16", (
        FontFile("Aleo-Regular.ttf", "Regular", 400, "a75cf818031567ae7927ce97cac3f3c6a4c2435a8b2a89e7406608d8c7efb88d"),
        FontFile("Aleo-Bold.ttf", "Bold", 700, "c9dbfca0d3b282081f64a18e7b799a44644b1572e4ccf3981be9fab5e2f8fd3f"),
    )),
    AddedFamily("OpenDyslexic", "OFL-OpenDyslexic.txt",
                "caafcccfb70fc72458fcbda812ec8f0a06cb300cbabb87eabbb30b946124394b",
                "https://forge.hackers.town/antijingoist/opendyslexic commit 48218028cc8b, version 0.990", (
        FontFile("OpenDyslexic-Regular.otf", "Regular", 400, "215f0b29780dbafa8c02f2f22118fb9e2ab6b27b6686e3f13c8754041a035f64"),
    )),
    AddedFamily("Comic Relief", "OFL-ComicRelief.txt",
                "5fe2ccfb810c966236ee8b1295b1c78083397df5cebb0a1b7206111fc47e9801",
                "Google Fonts v2", (
        FontFile("ComicRelief-Regular.ttf", "Regular", 400, "023f9064c4be987dc311efba9af8f4a956e84f6380f61113af612a7430abaabb"),
        FontFile("ComicRelief-Bold.ttf", "Bold", 700, "723569be8a5ffe305152d8e2a3f5b3a5319b38520c98be491380aa359b4e12cf"),
    )),
    AddedFamily("Courier Prime", "OFL-CourierPrime.txt",
                "a9d7a07ee335ba80a4eeff4fac895eda4b36865743a10242f0282f89f57c170f",
                "Google Fonts v11", (
        FontFile("CourierPrime-Regular.ttf", "Regular", 400, "b4da920fa50d874bce2cab0517e4732384a6eef8fe7e1e653d2befcb8aac1aa6"),
        FontFile("CourierPrime-Bold.ttf", "Bold", 700, "1170ca4279b38da20d390544636462ff1c76d744b15fe5db43568424d5690f8f"),
    )),
)

# The Atkinson Hyperlegible v1.006 files the bundle used before the switch to Next (unmodified upstream). Kept only so that
# coverage.py --with-previous can reproduce the before/after comparison from the cache.
PREVIOUS_ATKINSON_COMMIT = "1cb311624b2ddf88e9e37873999d165a8cd28b46"
PREVIOUS_ATKINSON_SHA256 = {
    "Regular": "7fb917c89019896d0b52ee84b7cbb3304c18cb90b19a62f5e32712bd23e97669",
    "Bold": "5a3b0c8cc8ca545155150b4512a1fa248298df121c50d6557e651e61fbdab92f",
}

# Coverage the app needs for any English text (hard requirement) ...
REQUIRED_SETS: dict[str, list[int]] = {
    "basic Latin U+0020-007E": list(range(0x20, 0x7F)),
    # Atkinson Hyperlegible Next dropped U+00AD (soft hyphen, invisible, nothing in the app inserts it) and
    # U+00B5 (micro sign, the Greek mu U+03BC is the proper letter); both are reported in INFO_SETS below.
    "Latin-1 supplement U+00A0-00FF except U+00AD and U+00B5":
        [c for c in range(0xA0, 0x100) if c not in (0xAD, 0xB5)],
    "curly quotes U+2018 U+2019 U+201C U+201D": [0x2018, 0x2019, 0x201C, 0x201D],
    "en dash U+2013, em dash U+2014": [0x2013, 0x2014],
    "ellipsis U+2026": [0x2026],
}
# ... and characters worth knowing about. Missing ones are reported, never fatal:
# CoreText substitutes a system font glyph for them at draw time.
INFO_SETS: dict[str, list[int]] = {
    "soft hyphen U+00AD, micro sign U+00B5": [0xAD, 0xB5],
    "Unicode hyphen/figure dash/bar U+2010-2012, U+2015": [0x2010, 0x2011, 0x2012, 0x2015],
    "thin/hair/en/em space U+2009 U+200A U+2002 U+2003": [0x2009, 0x200A, 0x2002, 0x2003],
    "primes and arrow U+2032 U+2033 U+2192": [0x2032, 0x2033, 0x2192],
    "Latin Extended-A U+0100-017F": list(range(0x100, 0x180)),
}


class FontBuildError(Exception):
    pass


# --------------------------------------------------------------------------- helpers

def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _prefer_ipv4() -> None:
    """Try IPv4 addresses before IPv6 (stable sort, IPv6 stays as a fallback).

    urllib connects to each resolved address in turn with the full timeout. On a network
    where IPv6 is black-holed (this dev box) that stalls for minutes, while curl copes
    through happy-eyeballs. Ordering IPv4 first gives the same result without extra deps.
    """
    real = socket.getaddrinfo
    if getattr(real, "_ipv4_first", False):
        return

    def ordered(*args, **kwargs):
        return sorted(real(*args, **kwargs), key=lambda r: r[0] != socket.AF_INET)

    ordered._ipv4_first = True  # type: ignore[attr-defined]
    socket.getaddrinfo = ordered


def fetch(url: str, dest: Path, sha256: str, offline: bool) -> str:
    """Put `url` at `dest` and prove it hashes to `sha256`. Returns 'cached' or 'downloaded'."""
    if dest.exists() and sha256_file(dest) == sha256:
        return "cached"
    if offline:
        raise FontBuildError(f"--offline and {dest} is missing or has the wrong sha256")
    _prefer_ipv4()
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    req = urllib.request.Request(url, headers={"User-Agent": "dyslexia-read-font-build"})
    with urllib.request.urlopen(req, timeout=30) as resp, open(part, "wb") as out:
        shutil.copyfileobj(resp, out)
    got = sha256_file(part)
    if got != sha256:
        part.unlink()
        raise FontBuildError(f"sha256 mismatch for {url}\n  expected {sha256}\n  got      {got}")
    part.replace(dest)
    return "downloaded"


def install(src: Path, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and sha256_file(dest) == sha256_file(src):
        return
    shutil.copyfile(src, dest)
    dest.chmod(0o644)


def name_records(font: TTFont, name_id: int) -> list[str]:
    return [r.toUnicode() for r in font["name"].names if r.nameID == name_id]


DESCRIPTION = ("{upstream} {version} as published by the Atkinson Hyperlegible Next Project Authors "
               "(SIL OFL 1.1). Only the name table differs from upstream: family (ID 1), unique ID (3), "
               "full name (4) and PostScript name (6) are renamed from {old} to {new} so that an app can "
               "keep stable font names; this description (ID 10) is added. Glyphs, metrics, hinting and "
               "layout tables are unchanged.")


def rebrand(src: Path, out: Path, fam: Family, ff: FontFile) -> None:
    """Write `out` = `src` with only the name table (and head.checksumAdjustment) changed, and prove it."""
    stem, old = ff.filename[:-4], ff.upstream[:-4]
    font = TTFont(str(src), recalcTimestamp=False, recalcBBoxes=False)
    names = font["name"]
    version = re.match(r"Version (\d+\.\d+)", (name_records(font, 5) or ["?"])[0])
    for rec in list(names.names):
        new = {1: fam.display, 3: rec.toUnicode().replace(old, stem), 4: f"{fam.display} {ff.style}", 6: stem}.get(rec.nameID)
        if new is not None:
            names.setName(new, rec.nameID, rec.platformID, rec.platEncID, rec.langID)
    names.setName(DESCRIPTION.format(upstream=fam.renamed_from, version=f"v{version.group(1)}" if version else "",
                                     old=old, new=stem), 10, 3, 1, 0x409)
    out.parent.mkdir(parents=True, exist_ok=True)
    font.save(str(out))
    a, b = TTFont(str(src), lazy=True), TTFont(str(out), lazy=True)
    if set(a.reader.tables) != set(b.reader.tables):
        raise FontBuildError(f"{ff.filename}: table list changed while renaming")
    for tag in a.reader.tables:
        if tag not in ("name", "head") and a.reader[tag] != b.reader[tag]:
            raise FontBuildError(f"{ff.filename}: table {tag!r} differs from upstream after renaming")
    ha, hb = a.reader["head"], b.reader["head"]
    if ha[:8] + ha[12:] != hb[:8] + hb[12:]:
        raise FontBuildError(f"{ff.filename}: head differs from upstream beyond checksumAdjustment")


def install_renamed(cached: Path, dest: Path, fam: Family, ff: FontFile, work: Path) -> str:
    if dest.exists() and sha256_file(dest) == ff.sha256:
        return "ok"
    tmp = work / ff.filename
    rebrand(cached, tmp, fam, ff)
    got = sha256_file(tmp)
    if got != ff.sha256:
        raise FontBuildError(
            f"renamed {ff.filename} hashes to {got}, pinned {ff.sha256}. Output was checked table-for-table, "
            f"so a different fontTools ({importlib.metadata.version('fontTools')}; pins made with 4.61.1) "
            f"serialising the name table differently is the likely cause. Review, then update the pin.")
    install(tmp, dest)
    return "renamed"


# --------------------------------------------------------------------------- verification

def verify_font(path: Path, fam: Family, ff: FontFile) -> tuple[list[str], dict]:
    """Return (problems, facts) for one installed TTF."""
    problems: list[str] = []
    stem = ff.filename[:-4]
    if sha256_file(path) != ff.sha256:
        problems.append(f"{path.name}: sha256 differs from the pinned upstream file")
    with open(path, "rb") as fh:
        magic = fh.read(4)
    if magic != b"\x00\x01\x00\x00":
        problems.append(f"{path.name}: not a TrueType sfnt (magic {magic!r}); iOS needs .ttf/.otf")
    font = TTFont(str(path))
    os2, head = font["OS/2"], font["head"]

    expected = {1: fam.display, 2: ff.style, 4: f"{fam.display} {ff.style}", 6: stem}
    for nid, want in expected.items():
        got = name_records(font, nid)
        if not got:
            problems.append(f"{path.name}: name ID {nid} missing")
        for g in got:
            if g != want:
                problems.append(f"{path.name}: name ID {nid} is {g!r}, expected {want!r}")
    for nid in (16, 17):   # typographic family/subfamily would break the 2-face grouping
        if name_records(font, nid):
            problems.append(f"{path.name}: unexpected name ID {nid}")

    is_bold = ff.style == "Bold"
    if os2.usWeightClass != ff.weight:
        problems.append(f"{path.name}: usWeightClass {os2.usWeightClass}, expected {ff.weight}")
    if bool(os2.fsSelection & 0x20) != is_bold:
        problems.append(f"{path.name}: fsSelection bold bit does not match style {ff.style}")
    if bool(os2.fsSelection & 0x40) == is_bold:
        problems.append(f"{path.name}: fsSelection regular bit does not match style {ff.style}")
    if os2.fsSelection & 0x01:
        problems.append(f"{path.name}: italic bit set")
    if bool(head.macStyle & 0x01) != is_bold or head.macStyle & 0x02:
        problems.append(f"{path.name}: head.macStyle {head.macStyle} does not match {ff.style}")
    if os2.fsType != 0:
        problems.append(f"{path.name}: OS/2 fsType {os2.fsType} restricts embedding (want 0)")
    if "fvar" in font:
        problems.append(f"{path.name}: still a variable font (fvar present)")
    if "glyf" not in font:
        problems.append(f"{path.name}: no glyf table")

    cmap = font.getBestCmap()
    for label, cps in REQUIRED_SETS.items():
        miss = [c for c in cps if c not in cmap]
        if miss:
            problems.append(f"{path.name}: missing required {label}: "
                            + " ".join(f"U+{c:04X}" for c in miss[:10]))
    info = {}
    for label, cps in INFO_SETS.items():
        info[label] = sum(1 for c in cps if c not in cmap), len(cps)

    version = (name_records(font, 5) or ["?"])[0]
    facts = {
        "stem": stem, "style": ff.style, "family": fam.display, "ps": name_records(font, 6),
        "weight": os2.usWeightClass, "fsSelection": os2.fsSelection, "macStyle": head.macStyle,
        "fsType": os2.fsType, "glyphs": len(font.getGlyphOrder()), "cmap": len(cmap),
        "version": version, "bytes": path.stat().st_size, "sha256": ff.sha256,
        "info": info, "cmap_set": set(cmap),
    }
    return problems, facts


def verify_licence(path: Path, want_sha: str) -> list[str]:
    problems = []
    if not path.exists():
        return [f"{path.name}: missing"]
    if sha256_file(path) != want_sha:
        problems.append(f"{path.name}: sha256 differs from the pinned upstream OFL.txt")
    text = path.read_text(encoding="utf-8")
    if not text.startswith("Copyright "):
        problems.append(f"{path.name}: does not start with a copyright line")
    if "SIL OPEN FONT LICENSE Version 1.1" not in text:
        problems.append(f"{path.name}: not the OFL 1.1 text")
    return problems


def verify_added(dest: Path) -> tuple[list[str], int]:
    """The families of 1.2: the pinned files, the PostScript names the app asks for, one weight each, allowed to be embedded."""
    problems: list[str] = []
    count = 0
    for fam in ADDED:
        licence = dest / fam.licence
        if not licence.exists() or sha256_file(licence) != fam.licence_sha256:
            problems.append(f"{fam.licence}: missing or changed")
        for ff in fam.files:
            path = dest / ff.filename
            if not path.exists() or sha256_file(path) != ff.sha256:
                problems.append(f"{ff.filename}: missing or changed")
                continue
            count += 1
            font = TTFont(str(path))
            if set(name_records(font, 6)) != {path.stem}:
                problems.append(f"{path.name}: the PostScript name is {name_records(font, 6)}, the app asks for {path.stem}")
            if font["OS/2"].usWeightClass != ff.weight:
                problems.append(f"{path.name}: usWeightClass {font['OS/2'].usWeightClass}, expected {ff.weight}")
            if font["OS/2"].fsType & 0x0002:
                problems.append(f"{path.name}: may not be embedded (fsType {font['OS/2'].fsType})")
            if "fvar" in font:
                problems.append(f"{path.name}: still a variable font (fvar present)")
    return problems, count


def verify_dest_dir(dest: Path) -> list[str]:
    """Everything under DyslexiaRead/ except *.md is bundled, so the folder must hold exactly our files."""
    expected = {ff.filename for f in FAMILIES for ff in f.files} | {f"OFL-{f.stem}.txt" for f in FAMILIES}
    expected |= {ff.filename for f in ADDED for ff in f.files} | {f.licence for f in ADDED}
    present = {p.name for p in dest.iterdir() if p.is_file()} if dest.exists() else set()
    out = [f"unexpected file in {dest}: {n} (it would be bundled into the app)"
           for n in sorted(present - expected) if not n.endswith(".md")]
    out += [f"missing from {dest}: {n}" for n in sorted(expected - present)]
    return out


# --------------------------------------------------------------------------- Swift content scan

_ESC = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", "\\": "\\", '"': '"', "'": "'"}


def swift_string_chars(src: str) -> list[str]:
    """Characters that appear inside Swift string literals (comments skipped, escapes decoded)."""
    out: list[str] = []
    i, n = 0, len(src)
    while i < n:
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
            continue
        if src.startswith("/*", i):
            depth, i = 1, i + 2
            while i < n and depth:
                if src.startswith("/*", i):
                    depth, i = depth + 1, i + 2
                elif src.startswith("*/", i):
                    depth, i = depth - 1, i + 2
                else:
                    i += 1
            continue
        c = src[i]
        if c not in '#"':
            i += 1
            continue
        h = 0
        while i + h < n and src[i + h] == "#":
            h += 1
        k = i + h
        if k >= n or src[k] != '"':
            i += 1
            continue
        hashes = "#" * h
        triple = src.startswith('"""', k)
        quote = '"""' if triple else '"'
        close = quote + hashes
        esc = "\\" + hashes
        i = k + len(quote)
        while i < n and not src.startswith(close, i):
            if src.startswith(esc, i) and i + len(esc) < n:
                e = src[i + len(esc)]
                i += len(esc) + 1
                if e == "u" and i < n and src[i] == "{":
                    j = src.index("}", i)
                    out.append(chr(int(src[i + 1:j], 16)))
                    i = j + 1
                elif e == "(":
                    depth = 1
                    while i < n and depth:
                        if src[i] == "(":
                            depth += 1
                        elif src[i] == ")":
                            depth -= 1
                        elif src[i] == '"':       # a string inside the interpolation
                            i += 1
                            while i < n and src[i] != '"':
                                i += 2 if src[i] == "\\" else 1
                        i += 1
                elif e in _ESC:
                    out.append(_ESC[e])
                # line continuation or unknown escape: contributes nothing
            else:
                out.append(src[i])
                i += 1
        i += len(close)
    return out


def selftest() -> None:
    sample = (
        '// "comment — ignored"\n'
        'let a = "plain \\u{2019}tis “quoted” \\(x + f("iné")) end"\n'
        '/* "block …" /* nested */ still comment */\n'
        'let b = """\n  multi – line\\n\n  """\n'
        'let c = #"raw \\n stays \\#u{00E9} ™"#\n'
    )
    got = "".join(swift_string_chars(sample))
    for ch in ("’", "“", "”", "–", "™", "é"):
        assert ch in got, f"selftest: expected {ch!r} in {got!r}"
    for ch in ("—", "…"):
        assert ch not in got, f"selftest: {ch!r} came from a comment, got {got!r}"
    assert "é" in got and "iné" not in got, "selftest: interpolation body must be skipped"


def scan_content(content_dir: Path, cmaps: dict[str, set[int]]) -> dict:
    files = sorted(content_dir.rglob("*.swift")) if content_dir.exists() else []
    chars: Counter = Counter()
    for f in files:
        chars.update(swift_string_chars(f.read_text(encoding="utf-8")))
    for ctl in ("\n", "\r", "\t", "\0"):
        chars.pop(ctl, None)
    missing = {stem: sorted(c for c in chars if ord(c) not in cm) for stem, cm in cmaps.items()}
    return {"files": [f.name for f in files], "chars": chars, "missing": missing,
            "non_ascii": sorted(c for c in chars if ord(c) > 0x7E)}


# --------------------------------------------------------------------------- reports

def fmt_cp(c: str) -> str:
    return f"U+{ord(c):04X} {c!r}"


def generated_sections(facts: list[dict], content: dict, dest: Path) -> dict[str, str]:
    total = sum(f["bytes"] for f in facts)
    fonts_rows = ["| File | Style | PostScript name | usWeightClass | Bytes | sha256 |",
                  "|---|---|---|---|---|---|"]
    for f in facts:
        fonts_rows.append(f"| `{f['stem']}.ttf` | {f['style']} | `{f['ps'][0]}` | {f['weight']} "
                          f"| {f['bytes']:,} | `{f['sha256']}` |")
    fonts_rows.append(f"| **Total (6 TTF)** | | | | **{total:,}** ({total / 1024:.1f} KiB) | |")

    src_rows = ["| Family | Version (name ID 5) | Upstream repo at pinned commit | Licence file | Licence sha256 | Changes |",
                "|---|---|---|---|---|---|"]
    urls = []
    for fam in FAMILIES:
        ver = next(f["version"] for f in facts if f["family"] == fam.display)
        changes = (f"name table only: renamed from \"{fam.renamed_from}\" (IDs 1, 3, 4, 6), ID 10 added"
                   if fam.renamed_from else "none, byte for byte upstream")
        src_rows.append(f"| {fam.display} | {ver} | "
                        f"[googlefonts/{fam.repo}](https://github.com/googlefonts/{fam.repo}/tree/{fam.commit}) "
                        f"`{fam.commit[:10]}` ({fam.ref_note}) | `OFL-{fam.stem}.txt` | `{fam.ofl_sha256}` | {changes} |")
        for ff in fam.files:
            src = ff.upstream or ff.filename
            note = f" (installed as `{ff.filename}`; upstream sha256 `{ff.upstream_sha256}`)" if ff.upstream else ""
            urls.append(f"- `{src}`: {RAW.format(repo=fam.repo, commit=fam.commit, path=fam.ttf_dir + '/' + src)}{note}")
        urls.append(f"- `OFL-{fam.stem}.txt`: {RAW.format(repo=fam.repo, commit=fam.commit, path='OFL.txt')}")

    ui = ["```yaml", "UIAppFonts:"] + [f"  - {f['stem']}.ttf" for f in facts] \
        + [f"  - {ff.filename}" for fam in ADDED for ff in fam.files] + ["```"]

    cov = ["| Font | Glyphs | cmap entries | Required sets | Gaps that fall back to a system font |",
           "|---|---|---|---|---|"]
    for f in facts:
        gaps = "; ".join(f"{label}: {m} of {t}" for label, (m, t) in f["info"].items() if m) or "none"
        cov.append(f"| `{f['stem']}` | {f['glyphs']} | {f['cmap']} | all present | {gaps} |")

    if not content["files"]:
        content_md = ("Skipped when this section was generated: no `.swift` files were present in "
                      "`Packages/DRCore/Sources/DRCore/Content/` yet. Re-run the script once they exist.")
    else:
        na = content["non_ascii"]
        lines = [f"Scanned {len(content['files'])} Swift file(s) ({', '.join(content['files'])}): "
                 f"{sum(content['chars'].values()):,} string-literal characters, "
                 f"{len(content['chars'])} distinct, {len(na)} outside printable ASCII"
                 + (f" ({' '.join(na)})." if na else ".")]
        for stem, miss in content["missing"].items():
            lines.append(f"- `{stem}`: " + (", ".join(fmt_cp(c) for c in miss) if miss else "covers every character"))
        content_md = "\n".join(lines)

    return {"fonts-table": "\n".join(fonts_rows), "sources": "\n".join(src_rows) + "\n\n"
            + "Download URLs (all pinned to a full commit sha):\n\n" + "\n".join(urls),
            "uiappfonts": "\n".join(ui), "coverage": "\n".join(cov), "content": content_md}


def update_doc(doc: Path, sections: dict[str, str]) -> None:
    text = doc.read_text(encoding="utf-8")
    for key, body in sections.items():
        begin, end = f"<!-- BEGIN GENERATED {key} -->", f"<!-- END GENERATED {key} -->"
        pat = re.compile(re.escape(begin) + r"\n.*?" + re.escape(end), re.S)   # body may be empty
        if not pat.search(text):
            raise FontBuildError(f"{doc}: marker pair for '{key}' not found")
        text = pat.sub(lambda m: begin + "\n" + body + "\n" + end, text)
    doc.write_text(text, encoding="utf-8")


# --------------------------------------------------------------------------- main

def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cache", type=Path, default=DEFAULT_CACHE, help="download cache (default on the D drive)")
    ap.add_argument("--dest", type=Path, default=DEFAULT_DEST, help="DyslexiaRead/Resources/Fonts")
    ap.add_argument("--content", type=Path, default=DEFAULT_CONTENT, help="DRCore Content folder to scan")
    ap.add_argument("--verify-only", action="store_true", help="do not download or copy; verify --dest only")
    ap.add_argument("--offline", action="store_true", help="never touch the network")
    ap.add_argument("--update-doc", type=Path, help="rewrite the GENERATED sections of this markdown file")
    args = ap.parse_args(argv)

    selftest()
    problems: list[str] = []
    facts: list[dict] = []

    if not args.verify_only:
        for fam in FAMILIES:
            for ff in fam.files:
                src_name, src_sha = ff.upstream or ff.filename, ff.upstream_sha256 or ff.sha256
                cached = args.cache / fam.cache_dir / src_name
                status = fetch(RAW.format(repo=fam.repo, commit=fam.commit, path=f"{fam.ttf_dir}/{src_name}"),
                               cached, src_sha, args.offline)
                if ff.upstream:
                    status += "+" + install_renamed(cached, args.dest / ff.filename, fam, ff,
                                                    args.cache / fam.cache_dir / "build")
                else:
                    install(cached, args.dest / ff.filename)
                print(f"[{status:18}] {ff.filename}" + (f"  (from {ff.upstream})" if ff.upstream else ""))
            cached = args.cache / fam.cache_dir / "OFL.txt"
            status = fetch(RAW.format(repo=fam.repo, commit=fam.commit, path="OFL.txt"), cached, fam.ofl_sha256, args.offline)
            install(cached, args.dest / f"OFL-{fam.stem}.txt")
            print(f"[{status:18}] OFL-{fam.stem}.txt")

    for fam in FAMILIES:
        for ff in fam.files:
            path = args.dest / ff.filename
            if not path.exists():
                problems.append(f"{path} is missing")
                continue
            p, facts_one = verify_font(path, fam, ff)
            problems += p
            facts.append(facts_one)
        problems += verify_licence(args.dest / f"OFL-{fam.stem}.txt", fam.ofl_sha256)
    added_problems, added_count = verify_added(args.dest)
    problems += added_problems + verify_dest_dir(args.dest)

    print()
    for f in facts:
        print(f"{f['stem']:32} ps={f['ps']} w={f['weight']} fsSel=0x{f['fsSelection']:04x} macStyle={f['macStyle']} "
              f"fsType={f['fsType']} glyphs={f['glyphs']} cmap={f['cmap']} {f['bytes']:>7,} B  v={f['version']}")
        gaps = [f"{l}: {m}/{t}" for l, (m, t) in f["info"].items() if m]
        print(f"{'':32} informational gaps -> {'; '.join(gaps) if gaps else 'none'}")
    print(f"total TTF bytes: {sum(f['bytes'] for f in facts):,}")

    cmaps = {f["stem"]: f["cmap_set"] for f in facts}
    content = scan_content(args.content, cmaps) if facts else {"files": [], "chars": Counter(), "missing": {}, "non_ascii": []}
    print()
    if not content["files"]:
        print(f"content scan: skipped, no .swift files under {args.content}")
    else:
        print(f"content scan: {len(content['files'])} files, {len(content['chars'])} distinct chars, "
              f"non-ASCII: {' '.join(content['non_ascii']) or 'none'}")
    content_gaps = {s: m for s, m in content["missing"].items() if m}
    for stem, miss in content_gaps.items():
        print(f"  {stem}: no glyph for {', '.join(fmt_cp(c) for c in miss)}")

    if args.update_doc and facts:
        update_doc(args.update_doc, generated_sections(facts, content, args.dest))
        print(f"updated generated sections in {args.update_doc}")

    print()
    if problems:
        print("VERIFY FAILED:")
        for p in problems:
            print("  -", p)
        return 1
    print(f"VERIFY OK: 6 fonts + 3 licences, names/weights/bits/fsType/coverage all as required; "
          f"{added_count} files of the {len(ADDED)} families added in 1.2 are unchanged")
    if content_gaps:
        print("CONTENT GAPS: some characters used in Content/*.swift have no glyph in the listed fonts")
        return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except FontBuildError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)
