"""Brings new settings into the menu search, for this checkout and MSUF Suite next to it.

    python tools/search_words/new_settings.py --lua <lua51> [--index] FILE   lists every setting without search words
    python tools/search_words/new_settings.py --add FILE                     files the words and builds both word files

After a new or renamed setting: run the first command (with --index when this checkout's settings changed: it renews the
search index first), write the two word columns of FILE by hand or let an agent do it (the rules stand on top of the
file), run the second. Labels, help texts and translations are searchable by themselves; these are the words players use
instead of them. search_words_complete_smoke.lua and the Suite's suite_search_words_contract.lua are red until every
setting has its words, so none can be forgotten.
"""
import argparse
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SUITE = os.path.join(os.path.dirname(ROOT), "MSUF-Suite")
LOCALES = ("deDE", "enUS")
# Only fillers: the search drops them from a query anyway.
ENGLISH_STOP = set("a an the my me i im it its to of on in at for from with by is are was be and or but so if then that this "
                   "when how what which not no dont too".split())
FOLD = str.maketrans({"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss"})
RULES = """\
# Search words for new settings. Columns, separated by tabs: setting id, place > name (kind), German words, English words.
# Fill the last two columns of every line with 8 entries, comma separated, the most likely first. An entry is one word or
# a short phrase of at most four words, lower case. You are a player who does not know the official name: what do you see
# on the screen, what bothers you, what do you want to do? Mix what players call the thing ("raid fenster", "zahl auf dem
# symbol"), the wish or problem ("zu klein", "verdeckt das symbol"), slang, abbreviations, other names, and plain verbs
# ("verschieben", "leiser machen"). The entries must fit this setting and tell it from its neighbours. Do not repeat words
# of its own name or place, the search knows those. No filler, no whole sentences, no invented terms. Skip no line.
"""


def missing(lua):
    """id -> "place > name (kind)" of every setting without words, from the two tests that ask for them."""
    runs = [(ROOT, ["tools/tests/search_words_complete_smoke.lua", "."])]
    if os.path.isdir(SUITE):
        runs += [(SUITE, ["tools/tests/suite_search_words_contract.lua", ".", client]) for client in ("Mainline", "Forever")]
    found = {}
    for cwd, command in runs:
        run = subprocess.run([lua, *command], cwd=cwd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        rows = [line.split("\t") for line in run.stdout.splitlines() if line.startswith("no search words\t")]
        if run.returncode and not rows:
            sys.exit(f"{command[0]} failed:\n{run.stdout}{run.stderr}")
        found.update((row[1], row[2]) for row in rows)
    return found


def words(text, stop):
    parts = re.findall("[0-9a-z\u0080-\U0010ffff]+", text.lower().translate(FOLD))
    return " ".join(dict.fromkeys(word for word in parts if len(word) > 1 and word not in stop))


def add(path):
    with open(os.path.join(HERE, "locale_words.txt"), encoding="utf-8") as f:
        german = re.search(r"^deDE stop = (.*)$", f.read(), re.M).group(1).split()
    stops, files = {"deDE": set(german), "enUS": ENGLISH_STOP}, {}
    with open(path, encoding="utf-8-sig") as f:
        for number, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line or line.startswith("#"):
                continue
            row = line.split("\t")
            if len(row) != 4:
                sys.exit(f"{path}:{number}: expected four columns: {line[:80]}")
            suite = re.match(r"msufsuite\.|menu2\.(\w+\.)?suite", row[0])
            for locale, text in zip(LOCALES, row[2:]):
                own = words(text, stops[locale])
                if not own:
                    sys.exit(f"{path}:{number}: no {locale} words for {row[0]}")
                folder = os.path.join(SUITE, "tools", "search_words") if suite else HERE
                files.setdefault(os.path.join(folder, f"setting_words.{locale}.tsv"), []).append(f"{row[0]}\t{own}\n")
    for target, lines in files.items():
        with open(target, "a", encoding="utf-8", newline="\n") as f:
            f.writelines(lines)
        print(f"{target}: {len(lines)} settings added")
    for folder in dict.fromkeys(os.path.dirname(target) for target in files):
        subprocess.run([sys.executable, os.path.join(folder, "build_search_words.py")], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("file", help="the list to write, or with --add to read")
    parser.add_argument("--lua", default="lua", help="Lua 5.1")
    parser.add_argument("--index", action="store_true", help="renew this checkout's search index first")
    parser.add_argument("--add", action="store_true", help="file the words written in the list")
    args = parser.parse_args()
    if args.add:
        return add(args.file)
    if args.index:
        subprocess.run([sys.executable, "-B", os.path.join(ROOT, "tools", "menu_schema_coverage.py"),
                        "--write", "--refresh-indexes", "--lua", args.lua], cwd=ROOT, check=True)
    found = missing(args.lua)
    with open(args.file, "w", encoding="utf-8", newline="\n") as f:
        f.write(RULES + "".join(f"{key}\t{place}\t\t\n" for key, place in sorted(found.items())))
    print(f"{len(found)} settings without search words" + (f": fill {args.file}, then run --add" if found else ""))


if __name__ == "__main__":
    main()
