#!/usr/bin/env bash
# LibreOffice's UI already follows GTK (adw-gtk3 + iNiR's gtk.css). This adds what GTK does not reach: an "iNiR"
# application colour scheme (area around the page, boundaries, Calc grid and focus, links) in
# registrymodifications.xcu. LibreOffice rewrites that file on exit, so it is only written while LibreOffice is closed.
set -euo pipefail

source "${INIR_COLOR_RUNTIME:?run by iNiR: inir theme apply libreoffice}"
COLOR_MODULE_ID="libreoffice"

XCU="$XDG_CONFIG_HOME/libreoffice/4/user/registrymodifications.xcu"
PALETTE="$STATE_DIR/user/generated/app-palette.json"
[[ -f "$XCU" ]] || { log_module "no LibreOffice profile yet, skipping"; exit 0; }
[[ -f "$PALETTE" ]] || { log_module "app-palette.json missing, skipping"; exit 0; }
if pgrep -x soffice.bin >/dev/null 2>&1; then
  log_module "LibreOffice is running: colours apply on the next theme change after it closes"
  exit 0
fi

mode=apply
[[ "$(config_bool '.appearance.wallpaperTheming.enableAppsAndShell' true)" == true ]] || mode=remove

# Build the new file first; a failed or malformed result never replaces LibreOffice's settings.
if ! out="$(python3 -I - "$XCU" "$PALETTE" "$mode" <<'PY'
import json, re, sys
xcu, palette_path, mode = sys.argv[1:4]
p = json.load(open(palette_path))
SCHEME = "iNiR"
ROOT = "/org.openoffice.Office.UI/ColorScheme"

def c(key, fallback="outline"):
    v = str(p.get(key) or p.get(fallback) or "#808080").lstrip("#")[:6]
    return int(v, 16)

# entry: (palette role, IsVisible or None)
colours = {
    "AppBackground": ("app_background", None),
    "DocBoundaries": ("outline_variant", None),
    "TableBoundaries": ("outline_variant", None),
    "Links": ("primary", True),
    "LinksVisited": ("tertiary", True),
    "WriterSectionBoundaries": ("outline", None),
    "WriterHeaderFooterMark": ("primary", None),
    "CalcGrid": ("outline_variant", None),
    "CalcCellFocus": ("primary", None),
    "CalcDBFocus": ("tertiary", None),
    "CalcReference": ("secondary", None),
}

# Every entry of LibreOffice's ColorScheme template, as LibreOffice itself writes a scheme (one nested item; a nil
# colour means automatic). The second field is the entry's IsVisible default, None where it has none.
ENTRIES = {
    "DocColor": None, "DocBoundaries": None, "AppBackground": None, "TableBoundaries": None, "FontColor": None,
    "Links": False, "LinksVisited": False, "Spell": None, "Grammar": None, "SmartTags": None, "Shadow": True,
    "WriterTextGrid": None, "WriterBaselineGrid": None, "WriterFieldShadings": True, "WriterIdxShadings": True,
    "WriterDirectCursor": True, "WriterSectionBoundaries": None, "WriterHeaderFooterMark": None,
    "WriterPageBreaks": None, "WriterNonPrintChars": None, "HTMLSGML": None, "HTMLComment": None,
    "HTMLKeyword": None, "HTMLUnknown": None, "CalcGrid": None, "CalcCellFocus": None, "CalcDBFocus": None,
    "CalcPageBreak": None, "CalcPageBreakManual": None, "CalcPageBreakAutomatic": None, "CalcHiddenColRow": True,
    "CalcTextOverflow": True, "CalcComments": None, "CalcDetective": None, "CalcDetectiveError": None,
    "CalcReference": None, "CalcNotesBackground": None, "CalcValue": None, "CalcFormula": None, "CalcText": None,
    "CalcProtectedBackground": None, "DrawGrid": True,
    **{f"Author{i}": None for i in range(1, 10)},
    **{k: None for k in ("BASICEditor BASICIdentifier BASICComment BASICNumber BASICString BASICOperator "
                         "BASICKeyword BASICError SQLIdentifier SQLNumber SQLString SQLOperator SQLKeyword "
                         "SQLParameter SQLComment WindowColor WindowTextColor BaseColor ButtonColor ButtonTextColor "
                         "AccentColor DisabledColor DisabledTextColor ShadowColor SeparatorColor FaceColor ActiveColor "
                         "ActiveTextColor ActiveBorderColor FieldColor MenuBarColor MenuBarTextColor "
                         "MenuBarHighlightColor MenuBarHighlightTextColor MenuColor MenuTextColor MenuHighlightColor "
                         "MenuHighlightTextColor MenuBorderColor InactiveColor InactiveTextColor "
                         "InactiveBorderColor").split()},
}

lines = open(xcu, encoding="utf-8").read().splitlines()
mine = re.compile(re.escape(f"ColorScheme['{SCHEME}']")
                  + "|" + re.escape(f'<item oor:path="{ROOT}/ColorSchemes"><node oor:name="{SCHEME}"')
                  + "|" + re.escape(f'<item oor:path="{ROOT}"><prop oor:name="CurrentColorScheme"'))
kept = [l for l in lines if not mine.search(l)]
end = max(i for i, l in enumerate(kept) if l.strip() == "</oor:items>")

def node(entry, visible_default):
    role, visible = colours.get(entry, (None, None))
    value = f"<value>{c(role)}</value>" if role else '<value xsi:nil="true"/>'
    out = f'<node oor:name="{entry}"><prop oor:name="Color" oor:op="fuse">{value}</prop>'
    if visible_default is not None:
        v = visible if visible is not None else visible_default
        out += f'<prop oor:name="IsVisible" oor:op="fuse"><value>{str(v).lower()}</value></prop>'
    return out + "</node>"

new = []
if mode == "apply":
    body = "".join(node(e, d) for e, d in ENTRIES.items())
    new.append(f'<item oor:path="{ROOT}/ColorSchemes"><node oor:name="{SCHEME}" oor:op="replace">{body}</node></item>')
    new.append(f'<item oor:path="{ROOT}"><prop oor:name="CurrentColorScheme" oor:op="fuse"><value>{SCHEME}</value></prop></item>')
else:
    new.append(f'<item oor:path="{ROOT}"><prop oor:name="CurrentColorScheme" oor:op="fuse"><value>COLOR_SCHEME_LIBREOFFICE_AUTOMATIC</value></prop></item>')

text = "\n".join(kept[:end] + new + kept[end:]) + "\n"
import xml.dom.minidom
xml.dom.minidom.parseString(text.encode("utf-8"))
sys.stdout.write(text)
PY
)"; then
  log_module "could not build the scheme, $XCU left as it was"
  exit 0
fi
if printf '%s\n' "$out" | write_if_changed "$XCU"; then
  log_module "scheme ${mode}: $XCU"
fi
exit 0
