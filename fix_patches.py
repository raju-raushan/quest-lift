import sys

# ── 1. rankings_screen.dart ─────────────────────────────────────────────────
path1 = 'lib/rankings_screen.dart'
with open(path1, 'r', encoding='utf-8') as f:
    txt = f.read()

old1 = "      var players = query.docs.map((doc) => doc.data()).toList();"
new1 = (
    "      var players = query.docs\r\n"
    "          .map((doc) => doc.data())\r\n"
    "          // Exclude admins \u2014 normal users only compete with each other\r\n"
    "          .where((data) => data['isAdmin'] != true)\r\n"
    "          .toList();"
)
if old1 in txt:
    txt = txt.replace(old1, new1)
    with open(path1, 'w', encoding='utf-8') as f:
        f.write(txt)
    print('RANKINGS: admin filter added OK')
else:
    print('RANKINGS: pattern not found - check file manually')

# ── 2. profile.dart badges ──────────────────────────────────────────────────
path2 = 'lib/profile.dart'
with open(path2, 'r', encoding='utf-8') as f:
    txt = f.read()

# Locate and replace the badge chips block
old2 = (
    '            _badgeChip(\r\n'
    '              "Code Ninja",\r\n'
    '              badges[\'hasLeetcode\'] == true,\r\n'
    '              LucideIcons.terminal,\r\n'
    '            ),\r\n'
    '            _badgeChip(\r\n'
    '              "Early Bird",\r\n'
    '              badges[\'earlyBird\'] == true,\r\n'
    '              LucideIcons.sunrise,\r\n'
    '            ),\r\n'
    '            _badgeChip(\r\n'
    '              "Geo-Traveler",\r\n'
    '              badges[\'geoTraveler\'] == true,\r\n'
    '              LucideIcons.map,\r\n'
    '            ),\r\n'
    '            _badgeChip(\r\n'
    '              "Novice",\r\n'
    '              true,\r\n'
    '              LucideIcons.star,\r\n'
    '            ), // always unlocked as base'
)
new2 = (
    '            // Novice \u2014 always displayed as the starting badge\r\n'
    '            _badgeChip("Novice", true, LucideIcons.star),\r\n'
    '            // Earned badges \u2014 only show when the user has actually unlocked them\r\n'
    '            if (badges[\'hasLeetcode\'] == true)\r\n'
    '              _badgeChip("Code Ninja", true, LucideIcons.terminal),\r\n'
    '            if (badges[\'earlyBird\'] == true)\r\n'
    '              _badgeChip("Early Bird", true, LucideIcons.sunrise),\r\n'
    '            if (badges[\'geoTraveler\'] == true)\r\n'
    '              _badgeChip("Geo-Traveler", true, LucideIcons.map),'
)
if old2 in txt:
    txt = txt.replace(old2, new2)
    with open(path2, 'w', encoding='utf-8') as f:
        f.write(txt)
    print('PROFILE: badges fixed OK')
else:
    print('PROFILE: badge pattern not found - will print near match')
    # Debug: show what the file actually has around "Novice"
    idx = txt.find('Novice')
    if idx >= 0:
        print(repr(txt[max(0,idx-300):idx+300]))
    else:
        print('Novice not found at all')
