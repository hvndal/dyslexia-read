#!/usr/bin/env python3
"""Public iTunes Search API probe for the ASO research (no login, no keys).

Usage (run from the repository root):
  python3 tools/aso/itunes_probe.py names  --terms "Lino,Sela" --countries us,ca,gb,au,de --out tools/aso/data/names_x.json
  python3 tools/aso/itunes_probe.py competitors --out tools/aso/data/competitors.json
  python3 tools/aso/itunes_probe.py summarize-names tools/aso/data/names_us.json

The API allows about 20 calls a minute per IP, so calls are spaced out. Only compact fields are stored.
Collision metrics (computed here, not by hand):
  exact  : normalized app name (lowercase letters and digits only) equals the brand, or the app name starts with the
           brand followed by a separator (space, colon, dash) -- "Lino" and "Lino: Notes" both count.
  near   : the brand is a whole word inside a longer app name, or the normalized names have a similarity ratio >= 0.80
           (difflib), or the developer name equals the brand.
"""
import argparse
import difflib
import json
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

API = "https://itunes.apple.com/search"
UA = "aso-research/1.0 (generic client)"
DELAY = 3.6  # seconds between calls, stays under 20 per minute

KEEP = ("trackId", "trackName", "sellerName", "artistName", "price", "formattedPrice", "userRatingCount",
        "averageUserRating", "userRatingCountForCurrentVersion", "primaryGenreName", "genres", "bundleId",
        "trackViewUrl", "releaseDate", "currentVersionReleaseDate", "contentAdvisoryRating", "languageCodesISO2A")


def norm(s: str) -> str:
    s = unicodedata.normalize("NFKD", s)
    s = "".join(c for c in s if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]", "", s.lower())


def words(s: str):
    s = unicodedata.normalize("NFKD", s)
    s = "".join(c for c in s if not unicodedata.combining(c))
    return re.findall(r"[a-z0-9]+", s.lower())


def fetch(term: str, country: str, limit: int = 25, entity: str = "software", retries: int = 4):
    q = urllib.parse.urlencode({"term": term, "entity": entity, "country": country, "limit": limit})
    url = f"{API}?{q}"
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=30) as r:
                data = json.loads(r.read().decode("utf-8"))
            return data
        except urllib.error.HTTPError as e:
            wait = 20 * (attempt + 1)
            print(f"  HTTP {e.code} for {term}/{country}, waiting {wait}s", file=sys.stderr)
            time.sleep(wait)
        except Exception as e:  # network hiccup
            wait = 8 * (attempt + 1)
            print(f"  error {e!r} for {term}/{country}, waiting {wait}s", file=sys.stderr)
            time.sleep(wait)
    return {"resultCount": -1, "results": []}


def compact(item: dict) -> dict:
    out = {k: item[k] for k in KEEP if k in item}
    return out


def collisions(brand: str, results: list) -> dict:
    b = norm(brand)
    exact, near = [], []
    for it in results:
        name = it.get("trackName", "")
        n = norm(name)
        ws = words(name)
        starts = bool(ws) and ws[0] == b
        first_chunk = norm(re.split(r"[:\-–—|]", name)[0])
        if n == b or first_chunk == b or starts:
            exact.append({"name": name, "seller": it.get("sellerName"), "ratings": it.get("userRatingCount", 0)})
            continue
        ratio = difflib.SequenceMatcher(None, b, n[: max(len(b) + 3, 6)]).ratio()
        ratio_first = difflib.SequenceMatcher(None, b, first_chunk).ratio()
        seller_eq = norm(it.get("sellerName", "")) == b
        if b in ws or ratio_first >= 0.80 or seller_eq or (len(b) >= 5 and b in n):
            near.append({"name": name, "seller": it.get("sellerName"), "ratings": it.get("userRatingCount", 0),
                         "why": "word" if b in ws else ("developer" if seller_eq else ("substring" if b in n else f"sim{ratio_first:.2f}"))})
    return {"exact": exact, "near": near}


def cmd_names(a):
    terms = [t.strip() for t in a.terms.split(",") if t.strip()]
    countries = [c.strip() for c in a.countries.split(",") if c.strip()]
    out = {}
    first = True
    for t in terms:
        out[t] = {}
        for c in countries:
            if not first:
                time.sleep(DELAY)
            first = False
            data = fetch(t, c)
            res = [compact(x) for x in data.get("results", [])]
            out[t][c] = {"resultCount": data.get("resultCount"), "top": res, "collisions": collisions(t, res)}
            col = out[t][c]["collisions"]
            print(f"{t:<14} {c}  results={data.get('resultCount'):>3}  exact={len(col['exact'])}  near={len(col['near'])}",
                  flush=True)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"fetched": time.strftime("%Y-%m-%d"), "terms": out}, f, ensure_ascii=False, indent=1)
    print("wrote", a.out)


COMP_TERMS = ["dyslexia reader", "text to speech reader", "ebook reader accessible", "dyslexia font", "sensitive eyes reader"]


def cmd_competitors(a):
    countries = [c.strip() for c in a.countries.split(",") if c.strip()]
    terms = [t.strip() for t in a.terms.split(",") if t.strip()] if getattr(a, "terms", None) else COMP_TERMS
    out = {}
    first = True
    for t in terms:
        out[t] = {}
        for c in countries:
            if not first:
                time.sleep(DELAY)
            first = False
            data = fetch(t, c)
            res = [compact(x) for x in data.get("results", [])]
            out[t][c] = {"resultCount": data.get("resultCount"), "top": res}
            print(f"{t:<26} {c} n={len(res)}", flush=True)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"fetched": time.strftime("%Y-%m-%d"), "terms": out}, f, ensure_ascii=False, indent=1)
    print("wrote", a.out)


def cmd_local(a):
    """Probe local-language search terms in their own storefronts: --pairs "de:Legasthenie,fr:dyslexie"."""
    pairs = []
    for chunk in a.pairs.split(","):
        chunk = chunk.strip()
        if ":" in chunk:
            c, t = chunk.split(":", 1)
            pairs.append((c.strip(), t.strip()))
    out = {}
    first = True
    for c, t in pairs:
        if not first:
            time.sleep(DELAY)
        first = False
        data = fetch(t, c)
        res = [compact(x) for x in data.get("results", [])]
        out[f"{c}:{t}"] = {"country": c, "term": t, "resultCount": data.get("resultCount"), "top": res}
        print(f"{c} {t:<22} n={len(res)}", flush=True)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump({"fetched": time.strftime("%Y-%m-%d"), "pairs": out}, f, ensure_ascii=False, indent=1)
    print("wrote", a.out)


def cmd_summ(a):
    d = json.load(open(a.file, encoding="utf-8"))
    for t, per in d["terms"].items():
        row = []
        for c, v in per.items():
            col = v["collisions"]
            row.append(f"{c}:{len(col['exact'])}/{len(col['near'])}")
        print(f"{t:<14} exact/near  " + "  ".join(row))


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    n = sub.add_parser("names")
    n.add_argument("--terms", required=True)
    n.add_argument("--countries", default="us")
    n.add_argument("--out", required=True)
    n.set_defaults(fn=cmd_names)
    c = sub.add_parser("competitors")
    c.add_argument("--countries", default="us")
    c.add_argument("--terms", default="", help="comma separated search terms (default: built-in COMP_TERMS)")
    c.add_argument("--out", required=True)
    c.set_defaults(fn=cmd_competitors)
    lo = sub.add_parser("local")
    lo.add_argument("--pairs", required=True, help="country:term pairs, comma separated, e.g. de:Legasthenie,fr:dyslexie")
    lo.add_argument("--out", required=True)
    lo.set_defaults(fn=cmd_local)
    s = sub.add_parser("summarize-names")
    s.add_argument("file")
    s.set_defaults(fn=cmd_summ)
    a = p.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
