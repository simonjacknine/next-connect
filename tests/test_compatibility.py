"""Compare the player-facing matrix with the real Connect inventory on every client."""
import json
from pathlib import Path
import re

from test_catalog import catalog

ROOT = Path(__file__).resolve().parents[1]


def test_documented_plugins_follow_connect():
    readme = (ROOT / 'README.md').read_text(encoding='utf-8')
    fragment = (ROOT / 'docs/curseforge-compatibility.md').read_text(encoding='utf-8')
    assert readme.count('<!-- next-compatibility:start -->\n' + fragment + '<!-- next-compatibility:end -->') == 1
    rows = {}
    for line in fragment.splitlines():
        if line.startswith('| ['):
            _, link, *cells, _ = map(str.strip, line.split('|'))
            title = re.fullmatch(r'\[(.+?)\]\(https://github.com/simonjacknine/next-for-[a-z0-9-]+\)', link)[1]
            assert title not in rows and len(cells) == 5 and set(cells) <= {'✓', '✓*', '–'}
            rows[title] = cells
    flavors = json.loads((ROOT / 'tools/product.json').read_text())['flavors']
    order = ['Forever', 'Classic', 'TBC', 'Mists', 'Retail']
    assert set(order) == set(flavors)
    assert '| Integration | Forever | Era | TBC | Mists | Retail |' in fragment
    totals = []
    for i, client in enumerate(order):
        pin = flavors[client]['interface']
        lua = catalog(setup=f'GetBuildInfo=function() return "", "", "", {pin} end')
        actual = lua.execute("""
            local supported={}
            local groups=private.Catalog({filter="all"})
            for group,list in pairs(groups) do
                if group~="builtin" then
                    for _,e in ipairs(list) do supported[e.title]=e.plugin~="unsupported" end
                end
            end
            return supported
        """)
        assert dict(actual.items()) == {name: cells[i] != '–' for name, cells in rows.items()}, client
        totals.append(sum(actual.values()))
    assert '| **Optional plugins** | ' + ' | '.join(f'**{n}**' for n in totals) + ' |' in fragment
