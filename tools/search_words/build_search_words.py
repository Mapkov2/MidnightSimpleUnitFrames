"""Writes MSUF_Menu2_Search_Words.lua (search-only words for the word ranking) from the lists in this folder.

    python tools/search_words/build_search_words.py [--root <checkout>] [--check]

Sources (UTF-8, one entry per line, "#" starts a comment line):
  synonyms.txt              "query word = row word or phrase[:weight], ..."
  setting_words.tsv         "setting id<TAB>words, ..." (English; unit frame ids as "menu2.uf_*.<path>")
  locale_words.txt          "<locale> stop|intent|weak = word word ..." (written as the search normalises text)
  setting_words.<locale>.tsv  everyday words of that language: "id,id,...<TAB>word word ...", every id that shares the
                            words in one line; "<area>.*" names every setting of an area

Each language file becomes one block that only a menu in that language keeps after load
(Data.LOCALE_SETTING_IDS, LOCALE_SETTING_WORDS, LOCALE_SETTING_DISTINCT; the enUS words also serve enGB). No language
file, no block: the ranking works on the words of setting_words.tsv alone.

The setting lists are written the way the ranking searches them, so that a menu copies nothing: one text with the ids
of each list ("id,id", a comma after every id but the last) and one with the lists in the same order, every word
between two spaces, a list closed by "|" and going on in the next line after "+". A third text names each of their
words once, so the menu's vocabulary need not read them all. Lines stay within 160 characters (a long language list
goes on in a new line with the same key), the file is written with CRLF. --check fails when the written file would
differ (use it in a gate).
"""
import argparse
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TARGET = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_Words.lua"
LIMIT = 160
ALSO = {"enUS": ("enGB",)}
LOCALE_FILE = re.compile(r"setting_words\.([a-z]{2}[A-Z]{2})\.tsv$")


def read_lines(name, sep):
    out = []
    with open(os.path.join(HERE, name), encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\r\n")
            if not line.strip() or line.startswith("#"):
                continue
            if sep not in line:
                sys.exit(f"{name}: no '{sep.strip() or 'TAB'}' in: {line[:60]}")
            if "]]" in line:
                sys.exit(f"{name}: ']]' would end the Lua string: {line[:60]}")
            out.append(line)
    return out


def wrap(head, items, more="", end=""):
    """Lines "<head>item item ..." of at most LIMIT characters; `more` closes a line that goes on, `end` the last."""
    lines, cur = [], []
    for item in items:
        if cur and len(head + " ".join(cur + [item]) + more) > LIMIT:
            lines.append(head + " ".join(cur) + more)
            cur = []
        cur.append(item)
    lines.append(head + " ".join(cur) + end)
    for line in lines:
        if len(line) > LIMIT:
            sys.exit(f"one word is too long for a {LIMIT}-character line: {line[:60]}")
    return lines


def setting_lines(name):
    """The id lines, the word lines and the distinct words of a setting list; settings with the same words share one."""
    lists, seen = {}, set()
    for line in read_lines(name, "\t"):
        keys, words = line.split("\t", 1)
        # The words as the index writes them (Rank's NewText): letters and digits between single spaces.
        words = tuple(dict.fromkeys(re.findall("[0-9A-Za-z\u0080-\U0010ffff]+", words)))
        if any("\u3000" <= c <= "\u9fff" for word in words for c in word):
            sys.exit(f"{name}: Chinese and Japanese words need the character pairs of Rank.Spaced: {line[:60]}")
        if not words:
            sys.exit(f"{name}: no words in: {line[:60]}")
        for key in keys.split(","):
            if key in seen or "." not in key:
                sys.exit(f"{name}: {key} is " + ("listed twice" if key in seen else "no setting id"))
            seen.add(key)
            lists.setdefault(words, []).append(key)
    ids, out = [], []
    for words, keys in lists.items():
        line = ""
        for key in keys:
            if line and len(line) + len(key) + 1 > LIMIT:
                ids.append(line)
                line = ""
            line += key + ","
        ids.append(line[:-1])
        out += wrap(" ", words, " +", " |")
    return ids, out, wrap("", sorted({word for words in lists for word in words}))


def locale_lines(name):
    out = []
    for line in read_lines(name, " = "):
        key, words = line.split(" = ", 1)
        out += wrap(key + " = ", words.split())
    return out


def build():
    syn = read_lines("synonyms.txt", "=")
    for line in syn:
        if len(line) > LIMIT:
            sys.exit(f"synonyms.txt: line over {LIMIT} characters: {line[:60]}")
    ids, words, distinct = setting_lines("setting_words.tsv")
    loc = locale_lines("locale_words.txt")
    out = [
        "local addonName, MSUF = ...", "MSUF = MSUF or {}", "",
        "local M = MSUF.MSUF2 or {}", "MSUF.MSUF2 = M", "local Data = M.SearchData or {}", "M.SearchData = Data", "",
        "-- Generated by tools/search_words/build_search_words.py from the lists next to it; edit those, not this file.",
        "-- Search-only words for the word ranking (MSUF_Menu2_Search_Rank.lua). Nothing here is shown in the menu.", "",
        "-- Everyday words for what the menu names: \"query word = row word or phrase[:weight], ...\". Weight 0.9 when left out.",
        "Data.RANK_SYNONYMS = [[", *syn, "]]", "",
        "-- Words players use for a setting that its label does not say, written per setting, never from test queries.",
        "-- SETTING_IDS names the settings of each word list, SETTING_WORDS holds the lists in the same order (\"|\" ends one,",
        "-- \"+\" goes on in the next line). \"menu2.uf_*.<path>\" stands for every unit frame, \"<area>.*\" for a whole area.",
        "-- SETTING_DISTINCT names each of these words once.",
        "Data.SETTING_IDS = [[", *ids, "]]", "Data.SETTING_WORDS = [[", *words, "]]",
        "Data.SETTING_DISTINCT = [[", *distinct, "]]", "",
        "-- Question/filler (stop), switch (intent) and too common (weak) words per menu language:",
        "-- \"<locale> stop|intent|weak = words\".",
        "Data.RANK_LOCALE_WORDS = [[", *loc, "]]",
    ]
    out += ["", "-- Words per setting in the menu's own language; a menu keeps only its block after load.",
            "local locale = MSUF.LOCALE or GetLocale()"]
    files = sorted(glob.glob(os.path.join(HERE, "setting_words.*.tsv")))
    for path in files:
        locale = LOCALE_FILE.search(os.path.basename(path)).group(1)
        own_ids, own_words, own_distinct = setting_lines(os.path.basename(path))
        out += ["if " + " or ".join(f'locale == "{name}"' for name in (locale, *ALSO.get(locale, ()))) + " then",
                "    Data.LOCALE_SETTING_WORDS_LOCALE = locale",
                "    Data.LOCALE_SETTING_IDS = [[", *own_ids, "]]",
                "    Data.LOCALE_SETTING_WORDS = [[", *own_words, "]]",
                "    Data.LOCALE_SETTING_DISTINCT = [[", *own_distinct, "]]", "end"]
    text = "\r\n".join(out) + "\r\n"
    return text, len(syn), len(words), len(files)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(HERE)))
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    text, nsyn, nwords, nloc = build()
    target = os.path.join(args.root, TARGET)
    data = text.encode("utf-8")
    if args.check:
        with open(target, "rb") as f:
            if f.read() != data:
                sys.exit(f"{TARGET} is out of date: run python tools/search_words/build_search_words.py")
        print(f"{TARGET} up to date")
        return
    with open(target, "wb") as f:
        f.write(data)
    print(f"{TARGET}: {nsyn} synonym lines, {nwords} setting lines, {nloc} language blocks, {len(data)} bytes")


if __name__ == "__main__":
    main()
