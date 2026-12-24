"""Build the small on-demand UI catalog from native controls in the audited keymap."""
from collections import Counter, defaultdict
import csv
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from urllib.parse import unquote

CLIENTS = ("Mainline", "Forever", "Vanilla", "TBC", "Mists")
UNIT_SCOPES = ("player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena")
GROUP_SCOPES = ("party", "raid", "mythicraid")
ENABLED_SCOPES = {"Unit frames": ("all frames", *UNIT_SCOPES), "Party/Raid": (*GROUP_SCOPES, "priority"),
                  "Aura lists": (*UNIT_SCOPES, *GROUP_SCOPES)}


# Per-frame castbar detail cards each have an independent presence switch and preview handle.
CASTBAR_PARTS = {"icon": "Castbar icon", "text": "Castbar text", "target": "Cast target text", "time": "Castbar time"}


def castbar_part(control):
    if ".unit.castbar." not in control:
        return None
    suffix = control.split(".unit.castbar.", 1)[1]
    if suffix == "portrait_cast_icon" or suffix.startswith(("feature.msuf2_castbar_icon", "detail.msuf2_castbar_icon_")):
        return CASTBAR_PARTS["icon"]
    if suffix == "show_target_name" or suffix.startswith("detail.msuf2_castbar_target_name_"):
        return CASTBAR_PARTS["target"]
    if suffix.startswith(("feature.msuf2_castbar_text", "spell_text_", "show_spell_rank", "detail.msuf2_castbar_spell_")):
        return CASTBAR_PARTS["text"]
    if suffix.startswith(("feature.msuf2_castbar_time", "detail.msuf2_castbar_time_")):
        return CASTBAR_PARTS["time"]


# These scoped controls live in lazily built Colors sections and have no indexed exact target.
COLOR_CONTROL_SECTIONS = {
    "menu2.opt.colors.advanced.font.text.mode.hp.text": "colors_font",
    "menu2.opt.colors.advanced.font.text.mode.power.text": "colors_font",
    "menu2.opt.colors.advanced.bar.gradient.scope.selector": "colors_bar_gradients",
}


def native_targets(indexes):
    result = {}
    for classic, rows in indexes:
        for page, _, _, setting, _, _, _, identity, section, _, contracts, _ in rows:
            kind, _, control = (identity.split("\x1f", 2) + ["", ""])[:3]
            if kind == "id" and control:
                result[classic, page, unquote(control)] = (setting, section, contracts)
    return result


def preparation(contracts, key):
    # Same specificity as Search.ResolveExactPreparation: exact key, wildcard,
    # then a single unambiguous keyless view.
    ranks = defaultdict(set)
    for contract in contracts.split("|"):
        if contract:
            kind, value, setting = contract.split("=", 2)
            rank = 3 if key and setting == key else 2 if setting == "*" else 0 if key else 1
            if rank:
                ranks[rank].add((kind, value))
    best = ranks[max(ranks)] if ranks else set()
    return next(iter(best)) if len(best) == 1 else ("", "")


def binding_facts(keymap):
    """Only exactly declared single-key writers can alias a visible widget."""
    signatures, owners = {}, {}
    with keymap.with_name("control-map.tsv").open(encoding="utf-8-sig", newline="") as stream:
        for record in csv.DictReader(stream, delimiter="\t"):
            keys = json.loads(record["saved_keys"])
            flag = {"opt_fonts": "fontOverride", "opt_bars": "hlOverride"}.get(record["page"])
            if flag and not record["control_id"].endswith(".scope.overrides.reset"):
                for key in keys:
                    if key.endswith("." + flag):
                        owners[record["client"], record["control_id"], key.split(".", 1)[0]] = key
            if len(keys) == 1 and not keys[0].startswith("^") and json.loads(record["setters"]) and record["kind"] not in ("button", "dragrow"):
                signatures[record["client"], record["control_id"]] = (keys[0], record["writes"], record["setters"])
    return signatures, owners


def native_slot_views(reference):
    root = Path(__file__).resolve().parents[1]
    lua = os.environ.get("MSUF_LUA") or shutil.which("lua5.1") or shutil.which("lua")
    if not lua:
        raise RuntimeError("The editor aura projection requires Lua 5.1 (MSUF_LUA).")
    slots, types, textures = {}, defaultdict(set), {}
    for client in CLIENTS:
        command = [lua, str(root / "tools/editor_aura_slot_views.lua"), str(reference or root), client]
        result = subprocess.run(command, capture_output=True, check=True, text=True, encoding="utf-8")
        if not result.stdout.strip():
            raise ValueError(f"No native aura views for {client}. Supply --reference with the audited native menu checkout.")
        for line in result.stdout.splitlines():
            control, slot, tool, section, aura_type = line.split("\t")
            view = slot + "_" + tool
            identity = client, control, slot
            assert slots.setdefault(identity, (view, section)) == (view, section), line
            types[client, control, view].add(aura_type)
        command = [lua, str(root / "tools/editor_texture_slot_views.lua"), str(root), client, str(reference or root)]
        result = subprocess.run(command, capture_output=True, check=True, text=True, encoding="utf-8")
        if not result.stdout.strip():
            raise ValueError(f"No native texture views for {client}. Supply --reference with the audited native menu checkout.")
        for line in result.stdout.splitlines():
            control, key, view = line.split("\t")
            assert textures.setdefault((client, control, key), view) == view, line
    return slots, types, textures


def read_controls(keymap, targets, slots, textures):
    """Retain distinct actions on the same saved value; e.g. a color and its alpha slider."""
    controls = defaultdict(dict)
    with keymap.open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream, delimiter="\t"):
            key = row["saved_key"]
            editor, tab, part, group = (row[field] for field in ("editor", "editor_tab", "part", "group"))
            if (editor, tab) == ("Party/Raid", "character / priority"):
                tab = "priority"
            if editor == "Unit frames" and key == tab + ".barTexture":
                continue  # The single-frame renderer reads only the shared texture.
            for binding in json.loads(row["bindings_json"]):
                client, control, page = (binding[field] for field in ("client", "controlId", "pageKey"))
                # Editable unit/group fill modes have native Power rows. The legacy
                # Bars page repeats them and disables both on Shared.
                if control in ("menu2.opt.bars.global.power.chunked.fill", "menu2.opt.bars.global.power.smooth.fill"):
                    continue
                classic = client not in ("Mainline", "Forever")
                exact, section, contracts = targets.get((classic, page, control), ("", "", ""))
                if not section and page == "opt_colors":
                    section = COLOR_CONTROL_SECTIONS.get(control, "")
                prepare, value = preparation(contracts, key)
                if not prepare and key != exact:
                    prepare, value = preparation(contracts, exact)
                if page.startswith("uf_") and ".unit.texture_layer." in control and key.startswith(page[3:] + ".texLayer"):
                    value = textures.get((client, control, key))
                    if not value:
                        continue
                    prepare, section = "unitTextureLayer", "texture_layer"
                    exact = key
                # The same native widget factory serves Custom 1, 2 and 3. The
                # search index keeps one representative; the audit records each
                # physical container written by that widget.
                container = re.fullmatch(r"auras3\.customContainers\.perUnit\.([a-z]+)\.items\.([1-4])\..+", key)
                if container and page == "uf_" + container[1] and ".auras.custom-container." in control:
                    native = slots.get((client, control, "custom" + container[2]))
                    if not native:
                        continue
                    prepare, (value, section) = "unitAuraWorkspace", native
                elif (prepare == "unitAuraWorkspace" and value.startswith("custom1_") and container and container[2] != "4"
                        and page == "uf_" + container[1] and ".custom-container.custom1." not in control):
                    value = "custom" + container[2] + value[len("custom1"):]
                    section = section.replace("custom_1_", f"custom_{container[2]}_")

                primary = row["primary_control"] == control
                kind, scope = binding["kind"], binding["scope"]
                label = binding["label"]
                label = label if label and label != "nil" else control
                # The scope-enable flag written alongside a value is a companion.
                # Place a lane texture under its lane and use its real setting key.
                leaf = key.rsplit(".", 1)[-1].lower()
                companion = "override" in leaf and "override" not in control.lower()
                tail = control.rsplit(".", 1)[-1].replace("-", "")
                direction = re.search(r"\.gradient\.(health|power)\.direction\.(\w+)$", control)
                if direction:
                    tail = ("power" if direction[1] == "power" else "") + "gradientdir" + direction[2]
                if control.endswith(".highlight.priority.order.order"):
                    tail = "hlprioorder"
                # Lane visibility also enables the aura sensor. Its visible row belongs to the lane.
                lane = re.search(r"\.lane\.(buff|debuff)\.layout\.visible$", control)
                lane_field = "showBuffs" if lane and lane[1] == "buff" else "showDebuffs"
                score = ((bool(lane and not key.endswith("." + lane_field)), exact != key), companion or ((direction or tail == "hlprioorder") and leaf != tail) or False,
                         not primary, leaf != tail, key.startswith("^"), key.count("."), key)
                desc = (key, control, page, section, prepare, value, kind, scope, label)
                by_place = controls[client, control, prepare, value]
                place = (editor, tab)
                if control == "menu2.uf_pet.unit.basics.use_player_class_color":
                    # The keymap homes the saved key on Colors; 7.0 also showed it beside the Pet's Health Color Scheme.
                    place, part, group = ("Unit frames", "pet"), "Health", "colors"
                if control.endswith(".global.gradient.health.strength"):
                    # Moving the health shade freezes inherited power directions;
                    # those companion writes are never the value of the slider.
                    if leaf != "gradientstrength":
                        continue
                    if key == "general.gradientStrength":
                        place = ("Unit frames", "all frames")
                        by_place[place] = (score, "Health", "look", desc)
                        continue
                if place not in by_place or score < by_place[place][0]:
                    by_place[place] = (score, part, group, desc)
    return controls


# Names are the existing 7.0 section titles. "All frames" also exposes the
# full appearance pages, with unit-specific trackers and independent timers
# visibly identified by their native groups.
GLOBAL_SECTIONS = {
    "bars_textures": "Textures", "bars_temp_max_health": "Maximum Health Loss",
    "bars_slanted": "Slanted Bars", "bars_rounded": "Rounded Texture",
    "bars_highlight": "Highlight Borders", "bars_outline": "Frame Outline",
    "bars_power": "Bar Animation + Text Accuracy", "bars_absorb": "Absorb",
    "castbar_textures": "Textures & Outline", "castbar_behavior": "Shake & Fill Direction",
    "castbar_filters": "Filtering & Feedback", "castbar_empowered": "Empowered Casts",
    "castbar_gcd": "Player", "castbar_focus_kick": "Focus Kick",
    "castbar_interrupt_ready": "Interrupt Ready", "castbar_name_shortening": "Name Shortening",
    "fonts_global_font": "Global Font", "fonts_text_style": "Text Style",
    "fonts_name_shortening": "Name Shortening", "fonts_name_power_colors": "Text Colors",
}
TIMER_LABELS = {"breath": "Breath", "fatigue": "Fatigue", "feign": "Feign Death", "battle": "Battleground", "countdown": "Countdown"}


def appearance_row(places):
    origin = min(places.values(), key=lambda entry: entry[0])
    page = origin[3][2]
    control = origin[3][1]
    if page == "opt_colors" and origin[3][3] == "colors_appearance":
        return "Health", "Bar Colors", origin[3], origin[2]
    if page not in ("opt_bars", "opt_castbar", "opt_fonts") or control.endswith(".scope.override.enabled"):
        return None  # Turning an override on or off needs a particular unit/group.
    if control.endswith(".scope.overrides.reset"):
        # Both native Reset buttons clear every scope, whatever scope was selected.
        key, control, page, section, prepare, value, kind, scope, label = origin[3]
        fonts = page == "opt_fonts"
        label = "Reset all font overrides" if fonts else "Reset all bar overrides"
        return ("Name and texts" if fonts else "Health"), "Overrides", (key, control, page, section, prepare, value, kind, scope, label), "Overrides"
    native = places.get(("Unit frames", "all frames"))
    if not native:
        # A class-resource option, Focus Kick or a timer can be a named area of
        # a global appearance page. Never bind a unit-selected Bars/Fonts key
        # to a widget whose editor selector is set to the shared scope.
        options = [entry for entry in places.values() if page == "opt_castbar" or entry[3][0].startswith(("general.", "bars."))]
        if not options:
            return None
        native = min(options, key=lambda entry: entry[0])
    _, _, old_group, desc = native
    key, control, page, section, prepare, value, kind, scope, label = desc
    if not section and ".global.gradient." in control:
        section = "bars_textures"
    group = GLOBAL_SECTIONS.get(section, old_group)
    if page == "opt_fonts":
        part = "Name and texts"
        if section == "fonts_global_font" and key == "general.fontKey":
            label = "Global Font"
    elif page == "opt_bars":
        part = "Absorb and heal prediction" if section == "bars_absorb" else "Health"
        if section in ("bars_rounded", "bars_slanted"):
            part = "Frame shape"
        if section == "bars_absorb":
            group = {"negative": "Heal absorb", "positive": "Absorb", "heal": "Heal prediction"}.get(value, group)
        if ".gradient." in control and ".direction." in control:
            group = "Power gradient" if ".power." in control else "Health gradient"
            label = control.rsplit(".", 1)[-1].title()
    elif section == "timer_bars":
        part, group = "Timer bars", TIMER_LABELS.get(value, value or "Other timer bars")
    elif section == "castbar_gcd":
        part = "GCD bar"
    elif section in ("castbar_focus_kick", "castbar_interrupt_ready") or any(token in key.lower() for token in ("latency", "interrupt")):
        part = "Interrupt and latency"
    elif "tick" in key.lower():
        part = "Channel ticks"
    else:
        part = "Castbar"
    return part, group, (key, control, page, section, prepare, value, kind, scope, label), old_group


def collect_scopes(controls, flags):
    scopes = defaultdict(dict)
    for (client, identity, prepare, value), places in sorted(controls.items()):
        # A custom sort dropdown owns the frame's ordering rule and may also
        # initialize its priority spell list. Keep the actual unit control on
        # its native page when both settings appear in the audited write set.
        local_page = re.match(r"menu2\.uf_([a-z]+)\.", identity)
        if local_page and prepare == "unitAuraWorkspace" and value.startswith("custom"):
            home = ("Unit frames", local_page[1])
            if home in places:
                places = {home: places[home]}
        best = min(places.values(), key=lambda entry: entry[0])
        key, _, page, _, _, _, kind, _, _ = best[3]
        # Multiple physical destinations are aliases of one action. Only legacy
        # selectors can change the active scope on one native settings widget.
        scoped = page in ("opt_bars", "opt_fonts") or page.startswith("gf_") and page != "gf_priority"
        if page.startswith("gf_") and scoped:
            # Group aura widgets can also change the selected group's renderer.
            # Their compound action belongs to the group, even when a shared
            # option happens to be the first declared physical write.
            group_homes = {p: v for p, v in places.items() if p[0] == "Party/Raid"}
            places = group_homes or places
        scoped_action = page == "opt_bars" and (".gradient." in identity and ".direction." in identity
                                                or identity.endswith(".highlight.priority.order.order"))
        # A group page's button or drag row acts on the group its page shows, as its other controls do: it belongs
        # to every group tab the audit names. One home for all of them put each on the tab whose key sorts first.
        # The spell tiles keep their one home: the editor draws their grid itself, as one row of every group tab.
        group_action = page.startswith("gf_") and ".spell.tile.slot." not in identity
        if scoped and (kind not in ("button", "dragrow") or scoped_action or group_action):
            direct = {p: v for p, v in places.items() if not v[0][2]}
            # Prefer concrete selectors over their generic declaration/pattern.
            chosen = direct or places
            # This one native scope toggle writes a different physical flag for
            # each unit and group. The audit's primary witness can be another
            # setter that also turns the flag on as a side effect.
            if scoped_action or identity.endswith((".scope.override.enabled", ".global.gradient.health.strength")):
                chosen = places
            concrete = {p: v for p, v in chosen.items() if p[1] != "selected group kind"}
            chosen = concrete or chosen
        else:
            place = min(places, key=lambda p: (places[p][0], p))
            chosen = {place: places[place]}
        for editor in ("Party/Raid", "Aura lists"):
            symbolic = places.get((editor, "selected group kind"))
            if symbolic:
                # These native setters resolve the selected group only when invoked.
                # Preserve the pattern when no concrete per-kind witness was recorded.
                chosen = dict(chosen)
                chosen.pop((editor, "selected group kind"), None)
                for tab in GROUP_SCOPES:
                    if tab != "mythicraid" or client == "Mainline":
                        chosen.setdefault((editor, tab), places.get((editor, tab), symbolic))
        fixed_group = re.search(r"\.group-workspace\.scope\.(party|raid|mythicraid)\.", identity)
        if fixed_group:
            home = ("Party/Raid", fixed_group[1])
            own = places.get(home) or places.get(("Party/Raid", "selected group kind"))
            chosen = {home: own} if own and (prepare != "groupAuraWorkspace" or value.startswith(fixed_group[1] + "_")) else {}
        if page in ("opt_bars", "opt_fonts") and identity.endswith(".scope.overrides.reset"):
            chosen = {}  # One global action, added below under its proper scope.
        for place, (_, part, group, desc) in chosen.items():
            if desc[3] == "party_targets" and place[0] == "Party/Raid" and place[1] != "party":
                continue
            # Shape masters and their presets can write every frame as a side effect.
            # Only Cut direction actually reads and writes the selected profile scope.
            if (page == "opt_bars" and desc[3] in ("bars_rounded", "bars_slanted")
                    and not identity.endswith(".slanted.direction") and place != ("Unit frames", "all frames")):
                continue
            key = desc[0]
            if part == "Castbar" and place[0] == "Unit frames" and place[1] != "all frames":
                part = castbar_part(identity) or part
                if part in CASTBAR_PARTS.values() and desc[8] == "Enable":
                    desc = (*desc[:8], part)
            if place[0] == "Party/Raid" and identity in ("menu2.gf_layout.group.field.powersmoothfill", "menu2.gf_layout.group.field.powerchunkedfill"):
                field = "powerSmoothFill" if identity.endswith(".powersmoothfill") else "powerChunkedFill"
                key = "gf_" + place[1] + "." + field
                desc = (key, *desc[1:])
            if scoped_action and page == "opt_bars" and ".direction." in identity:
                # The arrow schema declares the entire pad's write set.
                lane, direction = identity.split(".gradient.", 1)[1].split(".direction.")
                group = "Power gradient" if lane == "power" else "Health gradient"
                part = "Power" if lane == "power" else "Health"
                desc = (key, desc[1], page, desc[3] or "bars_textures", *desc[4:8], direction.title())
            mode = flags(key, group)
            geometry = mode.split('"')[1] if mode else ""
            if prepare == "unitTextureLayer":
                group = "Texture " + value.split("_", 1)[0]
                if ".gradient_direction." in identity:
                    desc = (*desc[:8], identity.rsplit(".", 1)[1].title())
            scopes[place][client, identity, prepare, value] = (part, group, desc + (geometry,))
        appearance = appearance_row(places)
        if appearance:
            part, group, desc, original_group = appearance
            mode = flags(desc[0], original_group)
            geometry = mode.split('"')[1] if mode else ""
            scopes["Unit frames", "all frames"][client, identity, prepare, value] = (part, group, desc + (geometry,))
    return scopes


def visible_rows(place, rows, signatures, owners):
    families = defaultdict(list)
    for variant, entry in rows.items():
        client, control, prepare, value = variant
        part, group, desc = entry
        key, _, page, _, _, _, kind, _, label, _ = desc
        signature = signatures.get((client, control))
        if signature and signature[0] == key:
            # Require the same actual setter and write contract, e.g. the shared
            # aura animation switch repeated on each unit and container page.
            family = (client, key, kind, label, signature[1], signature[2])
        else:
            family = variant
        preferred = page == "uf_" + place[1] if place[1] != "all frames" else not page.startswith("uf_")
        rank = (not preferred, page != "auras3_styling", control, prepare, value)
        families[family].append((rank, variant, part, group, desc))
    result = {}
    for family in families.values():
        _, variant, part, group, desc = min(family)
        aliases = sorted({item[1][1] for item in family} - {variant[1]})
        assert all("|" not in identity for identity in aliases)
        flag = owners.get((*variant[:2], place[1]), "")
        if place[0] != "Unit frames" or not desc[0].startswith(place[1] + ".") or desc[0] == flag:
            flag = ""
        signature = signatures.get(variant[:2])
        simple = desc[6] in ("toggle", "slider", "dropdown", "segment", "textinput")
        exact = bool(simple and signature and signature[0] == desc[0] and json.loads(signature[1])
                     and all(not writes["menuState"] and not writes["patterns"] and writes["keys"] == [desc[0]]
                             for writes in json.loads(signature[1])))
        result[variant] = part, group, desc + ("|".join(aliases), flag, "1" if exact else "")
    return result


def add_factory_defaults(scopes):
    """Project exact native defaults into cold row data; native Reset rechecks them when clicked."""
    root = Path(__file__).resolve().parents[1]
    lua = os.environ.get("MSUF_LUA") or shutil.which("lua5.1") or shutil.which("lua")
    if not lua:
        raise RuntimeError("The editor factory projection requires Lua 5.1 (MSUF_LUA).")
    for client in CLIENTS:
        keys = set()
        for (_, tab), entries in scopes.items():
            for (flavor, *_), (_, _, desc) in entries.items():
                key = desc[0]
                root_matches = key.startswith(("general.", "bars.", "auras3.shared.")) if tab == "all frames" else key.startswith(tab + ".")
                # The two locale-dependent font defaults are intentionally resolved only by their native menus.
                if (flavor == client and desc[-1] and root_matches and not desc[9]
                        and key not in ("general.fontKey", "general.menuFontKey")):
                    keys.add(key)
        result = subprocess.run([lua, str(root / "tools/editor_factory_defaults.lua"), str(root), client],
                                input="\n".join(sorted(keys)) + "\n", capture_output=True, check=True, text=True, encoding="utf-8")
        defaults = dict(line.split("\t", 1) for line in result.stdout.splitlines())
        for entries in scopes.values():
            for variant, (part, group, desc) in list(entries.items()):
                if variant[0] == client and desc[-1] and desc[0] in defaults:
                    entries[variant] = part, group, (*desc[:-1], defaults[desc[0]])


def add_page_rows(scopes):
    """List a unit's row on the tab of the 7.0 page it came from too, when the catalog files it under another unit's tab.

    The catalog files a row under the unit whose key it writes: Target's inline text rows write Target of Target's record and Focus
    Target's Enable button turns Focus on. The 7.0 pages of Target and Focus Target held them, so those tabs list them as well. A row
    of All frames is a shared setting and stays on All frames only.
    """
    copies = []
    for (editor, tab), entries in scopes.items():
        if editor != "Unit frames" or tab == "all frames":
            continue
        for variant, entry in entries.items():
            home = re.fullmatch(r"uf_([a-z]+)", entry[2][2])
            if home and home[1] != tab and (editor, home[1]) in scopes:
                copies.append(((editor, home[1]), variant, entry))
    for place, variant, entry in copies:
        scopes[place].setdefault(variant, entry)


def segment(place, member):
    """Where a row sits in a tab's reading order: the tabs that hold it for the same clients, then that client mask as text."""
    mask = member[place]
    return tuple(sorted(other for other, clients in member.items() if clients == mask)), str(mask)


def scope_blocks(scopes, slot_types):
    # Store each native row once, shared across clients and tabs. Keep the
    # bytes in blocks: a closed editor allocates no per-setting Lua tables.
    masks = defaultdict(dict)
    for (editor, tab), entries in sorted(scopes.items()):
        variants = defaultdict(int)
        for (client, _, _, _), (part, group, fields) in entries.items():
            key, control, _, _, prepare, view = fields[:6]
            if prepare == "unitAuraWorkspace" and view.startswith("custom") and ".items." in key:
                slot = re.search(r"\.items\.([1-4])(?:\.|$)", key)
                assert slot and view.startswith("custom" + slot[1] + "_"), (key, control, view)
                allowed = slot_types.get((client, control, view), set())
                if len(allowed) == 1:
                    fields = (*fields[:5], view + "|" + next(iter(allowed)), *fields[6:])
            variants[part, group, fields] |= 1 << CLIENTS.index(client)
        for (part, group, fields), mask in variants.items():
            fields = list(fields)
            for i in (0, 1, 2, 7):
                assert "~" not in fields[i]
                fields[i] = fields[i].replace(tab, "~")
            fields = (part, group, *fields)
            # Scope reads exactly this shape; the part, group, key, control, page and kind are never empty.
            assert len(fields) == 15 and all(fields[i] for i in (0, 1, 2, 3, 4, 8)), fields
            assert all("\t" not in s and "\n" not in s and "\r" not in s and "]=]" not in s and "]==]" not in s for s in fields), fields
            masks["\t".join(fields)][editor, tab] = mask
    # table.sort is not stable: the order Scope reads a tab's rows in decides where rows with the same label and
    # control land, so every tab keeps the order it has always read them in: by segment, then row. A block is a run
    # of rows with the same tabs and clients that stays unbroken in every segment it is part of.
    order = defaultdict(list)
    for line in sorted(masks):
        for place in masks[line]:
            order[place, segment(place, masks[line])].append(line)
    after = {(place, a): b for (place, _), lines in order.items() for a, b in zip(lines, lines[1:])}
    blocks = []
    for line in sorted(masks, key=lambda line: (sorted(masks[line].items()), line)):
        member = masks[line]
        if not blocks or blocks[-1][0] != member or any(after.get((place, blocks[-1][1][-1])) != line for place in member):
            blocks.append((member, []))
        blocks[-1][1].append(line)
    reads = defaultdict(list)
    for index, (member, lines) in enumerate(blocks, 1):
        for place, mask in member.items():
            reads[place].append((segment(place, member), lines[0], index, mask))
    visits = defaultdict(dict)
    for (editor, tab), entries in reads.items():
        visits[editor][tab] = [number for *_, index, mask in sorted(entries) for number in (index, mask)]
    return [lines for _, lines in blocks], visits


DICT_ALPHABET = "".join(
    chr(c) for c in range(33, 127) if chr(c) not in ("\\", '"', "'", "`", "@", "[", "]", "%", "~")
)


def compress_blocks(raw_blocks, priority_indices=None):
    """Losslessly dictionary-compress tab-separated catalog blocks for lower Lua heap RAM."""
    for rows in raw_blocks:
        for line in rows:
            assert "`" not in line and "@" not in line, f"reserved token char in catalog row: {line}"

    n_alpha = len(DICT_ALPHABET)
    parsed = []
    for rows in raw_blocks:
        block_rows = []
        for line in rows:
            cols = line.split("\t")
            assert len(cols) == 15 and cols[0] != "" and cols[1] != ""
            block_rows.append(cols)
        parsed.append(block_rows)

    # Collapse repeated partId/groupId runs within each block before counting tokens.
    collapsed = []
    for rows in parsed:
        block_rows = []
        prev_p = prev_g = None
        for cols in rows:
            row = list(cols)
            if row[0] == prev_p:
                row[0] = ""
                if row[1] == prev_g:
                    row[1] = ""
                else:
                    prev_g = row[1]
            else:
                prev_p, prev_g = row[0], row[1]
            block_rows.append(row)
        collapsed.append(block_rows)

    field_counts = Counter()
    for rows in collapsed:
        for cols in rows:
            for value in cols:
                if len(value) >= 3:
                    field_counts[value] += 1

    ranked = sorted(field_counts.items(), key=lambda kv: -((len(kv[0]) - 2) * kv[1] - (len(kv[0]) + 1)))
    short_seed = [s for s, n in ranked[:n_alpha] if (len(s) - 2) * n > len(s) + 2]
    short_seed_set = set(short_seed)
    long_seed = [
        s for s, n in field_counts.most_common()
        if s not in short_seed_set and (len(s) - 3) * n > len(s) + 3
    ]
    matched_fields = short_seed_set | set(long_seed)

    pref_counts = Counter()
    for rows in collapsed:
        for cols in rows:
            for value in cols:
                if value not in matched_fields and "." in value:
                    pos = value.find(".")
                    while pos != -1:
                        pref = value[: pos + 1]
                        if len(pref) >= 5:
                            pref_counts[pref] += 1
                        pos = value.find(".", pos + 1)

    pref_candidates = {
        s for s, n in pref_counts.items()
        if s not in matched_fields and (len(s) - 3) * n > len(s) + 3
    }
    actual_pref = Counter()
    for rows in collapsed:
        for cols in rows:
            for value in cols:
                if value not in matched_fields and "." in value:
                    dot = value.rfind(".")
                    while dot > 0:
                        pref = value[: dot + 1]
                        if pref in pref_candidates:
                            actual_pref[pref] += 1
                            break
                        dot = value.rfind(".", 0, dot)
    pref_pool = [s for s, n in actual_pref.most_common() if (len(s) - 3) * n > len(s) + 3]

    all_counts = Counter()
    for s in short_seed + long_seed:
        all_counts[s] = field_counts[s]
    for s in pref_pool:
        all_counts[s] += actual_pref[s]

    all_ranked = sorted(all_counts.items(), key=lambda kv: (-kv[1], kv[0]))
    short_list = [s for s, _ in all_ranked[:n_alpha]]
    long_list = [s for s, _ in all_ranked[n_alpha : n_alpha + n_alpha * n_alpha]]

    if priority_indices:
        long_set = set(long_list)
        cold_tokens = set()
        for b_idx in priority_indices:
            if 1 <= b_idx <= len(collapsed):
                for cols in collapsed[b_idx - 1]:
                    for value in cols:
                        if value in long_set:
                            cold_tokens.add(value)
                        elif "." in value:
                            dot = value.rfind(".")
                            while dot > 0:
                                pref = value[: dot + 1]
                                if pref in long_set:
                                    cold_tokens.add(pref)
                                    break
                                dot = value.rfind(".", 0, dot)
        long_list = [s for s in long_list if s in cold_tokens] + [s for s in long_list if s not in cold_tokens]

    tok_map = {}
    for i, s in enumerate(short_list):
        tok_map[s] = "@" + DICT_ALPHABET[i]
    long_buckets = []
    for i, s in enumerate(long_list):
        b_idx = i // n_alpha
        if b_idx >= len(long_buckets):
            long_buckets.append((DICT_ALPHABET[b_idx], []))
        long_buckets[b_idx][1].append(s)
        tok_map[s] = "`" + DICT_ALPHABET[b_idx] + DICT_ALPHABET[i % n_alpha]

    encoded_blocks = []
    for rows in collapsed:
        out_lines = []
        for cols in rows:
            out_cols = []
            for value in cols:
                if not value:
                    out_cols.append("")
                elif value in tok_map:
                    out_cols.append(tok_map[value])
                elif "." in value:
                    replaced = value
                    dot = value.rfind(".")
                    while dot > 0:
                        pref = value[: dot + 1]
                        if pref in tok_map:
                            replaced = tok_map[pref] + value[dot + 1 :]
                            break
                        dot = value.rfind(".", 0, dot)
                    out_cols.append(replaced)
                else:
                    out_cols.append(value)
            out_lines.append("\t".join(out_cols))
        encoded_blocks.append(out_lines)

    return short_list, long_buckets, encoded_blocks


READER = r"""
local Catalog = {}
MSUF.MSUF2.EditorCatalog = Catalog

function Catalog.Scopes(editor)
    return scopeNames[editor]
end

local function FirstName(a, b)
    local pinnedA = a.id == "Whole frame" or a.id == "Whole group"
    local pinnedB = b.id == "Whole frame" or b.id == "Whole group"
    if pinnedA ~= pinnedB then return pinnedA end
    return a.id < b.id
end

local groupOrder = { ["Bar Colors"] = 0, shown = 1, look = 2 }
local function ByGroup(a, b)
    local x, y = groupOrder[a.id] or 3, groupOrder[b.id] or 3
    return x < y or (x == y and a.id < b.id)
end

local function ByControl(a, b)
    return a.label < b.label or (a.label == b.label and a.control < b.control)
end

local function Named(list, lookup, id, children)
    local item = lookup[id]
    if not item then
        item = { id = id, [children] = {} }
        lookup[id] = item
        list[#list + 1] = item
    end
    return item
end

local function Aliases(value)
    if value == "" then return nil end
    local ids = {}
    for id in value:gmatch("[^|]+") do ids[#ids + 1] = id end
    return ids
end

local function ScalarDefault(encoded)
    if encoded == "t" then return true end
    if encoded == "f" then return false end
    local tag = encoded:sub(1, 1)
    if tag == "n" then return tonumber(encoded:sub(2)) end
    if tag == "s" then return encoded:sub(2) end
end
local clientBits = { Mainline = 1, Forever = 2, Vanilla = 4, TBC = 8, Mists = 16 }
local pilotBasics = {
    target = {
        ["Whole frame"] = { ["target.enabled"] = true, ["target.fadeInOnShow"] = true },
        Health = { ["target.healthColorMode"] = true, ["target.healthEdgeStyle"] = true,
            ["target.healthGlossEnabled"] = true, ["target.healthGlossStrength"] = true },
    },
    ["all frames"] = {
        Health = { ["general.barMode"] = true, ["general.enableHealthGradient"] = true,
            ["general.enableGradient"] = true, ["general.enablePowerGradient"] = true,
            ["general.barTexture"] = true, ["bars.barOutlineThickness"] = true, ["bars.realtimePowerText"] = true },
        Castbar = { ["general.castbarTexture"] = true, ["general.castbarBackgroundTexture"] = true,
            ["general.castbarFillDirection"] = true, ["general.castbarOutlineThickness"] = true },
    },
}
local strfind, strgsub, strsub, mathfloor = string.find, string.gsub, string.sub, math.floor
local fields = ("([^\t\n]*)\t"):rep(14) .. "([^\t\n]*)"
local shortDict = {}
do
    local idx = 0
    for token in dictShortBlob:gmatch("([^\n]+)") do
        idx = idx + 1
        shortDict[strsub(dictAlphabet, idx, idx)] = token
    end
end
local longDict = setmetatable({}, {
    __index = function(self, code)
        local hi = strsub(code, 1, 1)
        local blob = dictLongBlobs[hi]
        if not blob then return nil end
        local idx = 0
        for token in blob:gmatch("([^\n]+)") do
            idx = idx + 1
            rawset(self, hi .. strsub(dictAlphabet, idx, idx), token)
        end
        return rawget(self, code)
    end,
})
-- New settings inherit the audited host row's client coverage, page and unit (boss1 and arena1 included).
local function AddUnitOptions(groups)
    local function Find(part, group, label)
        local bucket = groups[part] and groups[part][group]
        if bucket then
            for _, row in ipairs(bucket.rows) do
                if row.key == label or row.control:sub(-#label) == label then return row, bucket.rows end
            end
        end
    end
    local text, rows = Find("Class resource", "text", "bars.classPowerTextMode")
    if text then
        rows[#rows + 1] = { key = "bars.classPowerTextAlign", control = "menu2.classpower.advanced.style.text.text.anchor",
            page = text.page, section = text.section, scope = text.scope, kind = "dropdown", label = "Alignment",
            prepareKind = text.prepareKind, prepareValue = text.prepareValue, scalarReset = true }
    end
    local layer = Find("Castbar", "layer", ".unit.castbar.frame_layer")
    if layer then
        rows = groups.Castbar.look.rows
        rows[#rows + 1] = { key = layer.key:gsub("FrameLevelOffset$", "GlowMode"),
            control = layer.control:gsub("frame_layer$", "detail.msuf2_castbar_glow_mode"),
            page = layer.page, section = layer.section, scope = layer.scope, kind = "dropdown", label = "Castbar glow",
            prepareKind = layer.prepareKind, prepareValue = layer.prepareValue, scalarReset = true }
    end
    for _, part in ipairs({ "Buffs", "Debuffs" }) do
        local height, lane = Find(part, "size", ".layout.icon-height")
        if height then
            lane[#lane + 1] = { key = height.key:gsub("IconHeightPercent$", "IconOpacityPercent"),
                control = height.control:gsub("height$", "opacity"), page = height.page, section = height.section,
                scope = height.scope, kind = "slider", label = "Icon opacity (percent)",
                prepareKind = height.prepareKind, prepareValue = height.prepareValue }
        end
    end
    local gcd = groups["GCD bar"]
    if gcd then
        rows = (gcd.colors or gcd.Player).rows
        local prefix = "menu2.opt.colors.advanced.castbar.gcd.override."
        rows[#rows + 1] = { key = "general.gcdBarColorEnabled", control = prefix .. "enabled", kind = "toggle",
            page = "opt_colors", section = "colors_castbar", scope = "colors", label = "Custom GCD color",
            prepareKind = "colorsPainterCategory", prepareValue = "cast", scalarReset = true }
        rows[#rows + 1] = { key = "general.gcdBarColor", control = prefix .. "custom.color", kind = "color",
            page = "opt_colors", section = "colors_castbar", scope = "colors", label = "GCD color",
            prepareKind = "colorsPainterCategory", prepareValue = "cast" }
    end
end

-- A part id the dictionary shortened is not in its block's raw text: Scope `only` then decodes every block.
local function Encoded(id)
    if strfind(dictShortBlob, id, 1, true) then return true end
    for _, blob in pairs(dictLongBlobs) do
        if strfind(blob, id, 1, true) then return true end
    end
    return false
end
-- The rows of part `only` in a decoded block (a part's rows follow each other; a first row that leaves the part empty carries
-- the previous block's part on), and whether the part ends in this block.
local function PartRows(block, only, carry)
    local first = carry and 1 or strsub(block, 1, #only + 1) == only .. "\t" and 1 or strfind(block, "\n" .. only .. "\t", 1, true)
    if not first then return "", true end
    local last = strfind(block, "\n[^\t]", first + 1)
    return strsub(block, first, last), last ~= nil
end

-- `only` names one part: only its rows are read, and only the blocks that hold them are decoded (Player's timer bars come from
-- the All frames tab).
function Catalog.Scope(editor, tab, client, only)
    local visits = scopeBlocks[editor] and scopeBlocks[editor][tab]
    local bit = clientBits[client or (MSUF.Client.IsForever and "Forever" or MSUF.Client.Flavor)]
    local parts, partLookup, groupLookup = {}, {}, {}
    if not visits or not bit then return parts end
    local encoded = only and Encoded(only)
    -- The rows of a block come grouped by part and group: the last ones found are kept instead of looked up again for every row.
    local lastPart, lastGroup, lastPartId, lastGroupId
    -- A tab lists block, client mask, block, client mask, ...: every row of a block holds the same clients there.
    for visit = 1, #visits, 2 do
        local block = blocks[visits[visit]]
        local carry = only and lastPartId == only and strsub(block, 1, 1) == "\t"
        if mathfloor(visits[visit + 1] / bit) % 2 == 1 and (not only or carry or encoded or strfind(block, only, 1, true)) then
            if strfind(block, "@", 1, true) then block = strgsub(block, "@(.)", shortDict) end
            if strfind(block, "`", 1, true) then block = strgsub(block, "`(..)", longDict) end
            local ends
            if only then block, ends = PartRows(block, only, carry) end
            local hasTilde = strfind(block, "~", 1, true) ~= nil
            for partId, groupId, key, control, page, section, prepare, value, kind, nativeScope, label, geometry, aliases, flag, reset
                in block:gmatch(fields) do
                if partId == "" then partId = lastPartId end
                if groupId == "" then groupId = lastGroupId end
                if partId ~= lastPartId or not lastPart then
                    lastPart, lastPartId, lastGroupId = Named(parts, partLookup, partId, "groups"), partId, nil
                    groupLookup[partId] = groupLookup[partId] or {}
                end
                if groupId ~= lastGroupId or not lastGroup then
                    lastGroup, lastGroupId = Named(lastPart.groups, groupLookup[partId], groupId, "rows"), groupId
                end
                local view, auraType
                if value ~= "" and strfind(value, "|", 1, true) then view, auraType = value:match("^(custom%d+_[%w]+)|(%u+)$") end
                local factoryValue
                if reset ~= "" then factoryValue = ScalarDefault(reset) end
                if hasTilde then
                    if strfind(key, "~", 1, true) then key = strgsub(key, "~", tab) end
                    if strfind(control, "~", 1, true) then control = strgsub(control, "~", tab) end
                    if strfind(page, "~", 1, true) then page = strgsub(page, "~", tab) end
                    if strfind(nativeScope, "~", 1, true) then nativeScope = strgsub(nativeScope, "~", tab) end
                end
                local rows = lastGroup.rows
                rows[#rows + 1] = {
                    key = key, control = control, page = page,
                    section = section ~= "" and section or nil, kind = kind, scope = nativeScope, label = label,
                    prepareKind = prepare ~= "" and prepare or nil, prepareValue = view or value ~= "" and value or nil, auraType = auraType,
                    geometry = geometry ~= "" and geometry or nil, aliases = aliases ~= "" and Aliases(aliases) or nil,
                    ownerFlag = flag ~= "" and flag or nil, scalarReset = reset ~= "" or nil, factoryValue = factoryValue,
                }
            end
            if ends then lastPartId = nil end
        elseif only then
            lastPartId = nil
        end
    end
    table.sort(parts, FirstName)
    local curatedTab = pilotBasics[tab]
    for _, part in ipairs(parts) do
        table.sort(part.groups, ByGroup)
        local basics = 0
        local curated, castbar = curatedTab and curatedTab[part.id], tab ~= "all frames" and part.id == "Castbar"
        for _, group in ipairs(part.groups) do
            table.sort(group.rows, ByControl)
            for _, row in ipairs(group.rows) do
                -- A part lists at most eight Basics rows; the rest are not looked at.
                if basics < 8 and row.kind ~= "button" and row.kind ~= "dragrow" then
                    local basic = (not curated or curated[row.key]) and not row.geometry
                    if castbar then
                        local field = row.control:match("%.unit%.castbar%.([^%.]+)$")
                        basic = field == "provider" or field == "width_mode" or field == "manual_width" or field == "height"
                            or field == "show_interrupt" or field == "show_interrupt_source" or field == "use_msuf"
                    end
                    if basic then
                        row.basics = true
                        basics = basics + 1
                    end
                end
            end
        end
    end
    if editor == "Unit frames" then AddUnitOptions(groupLookup) end
    return parts
end
"""


def storage_blocks(encoded_blocks, by_editor):
    # Limit temporary strings during the two dictionary substitutions in Scope.
    # Split after compression so the dictionary and the original row order stay intact.
    chunks = []
    spans = {}
    for number, rows in enumerate(encoded_blocks, 1):
        start = len(chunks) + 1
        size = 0
        for line in rows:
            if not size or size + len(line) > 2300:
                chunks.append([])
                size = 0
            chunks[-1].append(line)
            size += len(line) + 1
        spans[number] = range(start, len(chunks) + 1)
    for tabs in by_editor.values():
        for tab, visits in tabs.items():
            tabs[tab] = [n for i, mask in zip(visits[::2], visits[1::2]) for chunk in spans[i] for n in (chunk, mask)]
    return chunks


def render_catalog(keymap, indexes, flags, order_tabs, lua, reference=None):
    slots, slot_types, textures = native_slot_views(reference)
    controls = read_controls(keymap, native_targets(indexes), slots, textures)
    scopes = collect_scopes(controls, flags)
    enabled = {place: entries for place, entries in scopes.items() if place[1] in ENABLED_SCOPES.get(place[0], ())}
    signatures, owners = binding_facts(keymap)
    visible = {place: visible_rows(place, entries, signatures, owners) for place, entries in enabled.items()}
    for place, entries in sorted(enabled.items()):
        for client in CLIENTS:
            raw = sum(v[0] == client for v in entries)
            shown = sum(v[0] == client for v in visible[place])
            print(f"{place[0]}/{place[1]} {client}: {raw} native views, {shown} visible rows")
    add_factory_defaults(visible)
    add_page_rows(visible)
    yield from serialize_catalog(visible, slot_types, order_tabs, lua)


def refresh_factory_defaults(text, order_tabs, lua):
    """Reuse the shipped 8.0 control audit when only the factory changes."""
    short = text.split("local dictShortBlob = [==[\n")[1].split("\n]==]")[0]
    dictionary = {"@" + key: value for key, value in zip(DICT_ALPHABET, short.splitlines())}
    for high, blob in re.findall(r'\["(.)"\] = \[==\[\n(.*?)\n\]==\],', text, re.S):
        dictionary.update({"`" + high + key: value for key, value in zip(DICT_ALPHABET, blob.splitlines())})
    blocks = re.findall(r'    \[=\[\n(.*?)\n\]=\],', text, re.S)
    visits = text.split("local scopeBlocks = {\n")[1].split("local scopeNames")[0]
    scopes = defaultdict(dict)
    for editor, tabs in re.findall(r'^    \["(.*?)"\] = \{\n(.*?)^    \},', visits, re.M | re.S):
        for tab, indices in re.findall(r'\["(.*?)"\] = \{([0-9,]+)\}', tabs):
            entries = scopes[editor, tab]
            sequence = iter(map(int, indices.split(",")))
            part = group = None
            for index, mask in zip(sequence, sequence):
                for number, line in enumerate(blocks[index - 1].splitlines()):
                    row = re.sub(r"@.|`..", lambda m: dictionary[m[0]], line).split("\t")
                    assert len(row) == 15
                    part, group = row[0] or part, row[1] or group
                    fields = [v.replace("~", tab) if i in (0, 1, 2, 7) else v for i, v in enumerate(row[2:])]
                    if fields[-1]:
                        fields[-1] = "1"  # exact scalar with no factory value until projected below
                    for bit, client in enumerate(CLIENTS):
                        if mask & (1 << bit):
                            entries[client, index, number, tab] = part, group, tuple(fields)
    names = text.split("local scopeNames = {\n")[1].split("\n}")[0]
    expected = {(editor, tab) for editor, tabs in re.findall(r'\["(.*?)"\] = \{(.*?)\}', names)
                for tab in json.loads("[" + tabs + "]")}
    assert scopes and set(scopes) == expected
    add_factory_defaults(scopes)
    yield from serialize_catalog(scopes, {}, order_tabs, lua)


def serialize_catalog(visible, slot_types, order_tabs, lua):
    blocks, by_editor = scope_blocks(visible, slot_types)
    cold_visits = by_editor.get("Unit frames", {}).get("all frames", ())
    priority_indices = [cold_visits[i] for i in range(0, len(cold_visits), 2)]
    short_list, long_buckets, encoded_blocks = compress_blocks(blocks, priority_indices)
    yield "-- Generated by tools/generate_editor_registry.py from the audited native menu."
    yield "local _, MSUF = ..."
    yield f"local dictAlphabet = {lua(DICT_ALPHABET)}"
    yield "local dictShortBlob = [==["
    yield from short_list
    yield "]==]"
    yield "local dictLongBlobs = {"
    for key_char, bucket in long_buckets:
        yield f"    [{lua(key_char)}] = [==["
        yield from bucket
        yield "]==],"
    yield "}"
    encoded_blocks = storage_blocks(encoded_blocks, by_editor)
    yield "local blocks = {"
    for rows in encoded_blocks:
        yield "    [=["
        yield from rows
        yield "]=],"
    yield "}"
    yield "local scopeBlocks = {"
    for editor, tabs in sorted(by_editor.items()):
        yield f"    [{lua(editor)}] = {{"
        for tab in order_tabs(editor, tabs):
            yield f"        [{lua(tab)}] = {lua(tabs[tab])},"
        yield "    },"
    yield "}"
    yield "local scopeNames = {"
    for editor, tabs in sorted(by_editor.items()):
        yield f"    [{lua(editor)}] = {lua(order_tabs(editor, tabs))},"
    yield "}"
    yield READER.strip()
