#!/usr/bin/env python3
"""The guides as web pages with their pictures in them, for the zips: guide.py <page.md in docs> <out.html>
They're made from docs/*.md each time, so there's only the one of each to keep. Needs Python's markdown."""
import base64, os, re, sys
import markdown
DOCS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'docs')
STYLE = """
:root { color-scheme: light dark; --text: #1d2125; --soft: #59636e; --page: #fff; --line: #d5dae0; --fill: #f3f5f7; --link: #0b62c1 }
@media (prefers-color-scheme: dark) { :root { --text: #e3e7eb; --soft: #a3adb8; --page: #16191d; --line: #363d45; --fill: #21262c; --link: #6db1ff } }
body { font: 17px/1.55 "Segoe UI", system-ui, sans-serif; color: var(--text); background: var(--page); max-width: 46rem; margin: 0 auto; padding: 2rem 1.25rem 4rem }
h1 { font-size: 1.9rem; line-height: 1.2 } h2 { font-size: 1.35rem; margin-top: 2.4rem } a { color: var(--link) }
img { max-width: 100%; height: auto; border-radius: 6px }
.wide { overflow-x: auto } table { border-collapse: collapse; width: 100%; font-size: .95rem }
th, td { border: 1px solid var(--line); padding: .5rem .65rem; text-align: left; vertical-align: top } th { background: var(--fill) }
code { font-family: Consolas, monospace; font-size: .9em; background: var(--fill); padding: .1em .3em; border-radius: 4px; overflow-wrap: anywhere }
pre { background: var(--fill); padding: .8rem 1rem; border-radius: 6px; overflow-x: auto } pre code { background: none; padding: 0; overflow-wrap: normal }
"""


# page -> (its name in the zips, the mod whose folder it's in; None: both)
PAGES = { 'PLAYER_GUIDE.md': ('Player guide.html', None), 'DETAILS.md': ('How it all works.html', None),
          'BUILDING.md': ('Build on CommsBridge.html', 'CommsBridge'), 'ADDONS.md': ('Add-ons.html', 'CommsBridge') }
# what else of the project the pages point at and the zips have: where it is in them (package.py puts it there)
ALSO = { 'LICENSE': ('LICENSE.txt', None), 'examples/GroundCrewLog': ('Extras/GroundCrewLog', 'CommsBridge') }


def address(file, mod): return ('../%s/' % mod if mod else '') + file.replace(' ', '%20')


def page(name='PLAYER_GUIDE.md'):
    with open(os.path.join(DOCS, name), encoding='utf8') as f: text = f.read()
    # the pages can be read without GitHub: a link goes to what's in the zips, from either mod's folder
    def link(m):
        path = os.path.normpath(os.path.join('docs', m[2])).replace(os.sep, '/')
        to = PAGES.get(m[2]) or ALSO.get(path)
        if not to or not os.path.exists(os.path.join(os.path.dirname(DOCS), path)): sys.exit('%s points at %s, which is not in the zips' % (name, m[2]))
        return '%s(%s)' % (m[1], address(*to))
    text = re.sub(r'((?<!!)\[[^\]]*\])\((?!https?:|#)([^)]+)\)', link, text)
    html = markdown.markdown(text, extensions=['tables', 'fenced_code', 'sane_lists'])
    def picture(m):
        with open(os.path.join(DOCS, m[1]), 'rb') as f: return 'src="data:image/jpeg;base64,%s"' % base64.b64encode(f.read()).decode()
    html = re.sub(r'src="([^":]+\.jpg)"', picture, html)
    ours = [address(*to) for to in [*PAGES.values(), *ALSO.values()]]
    for to in re.findall(r'(?:src|href)="(?!https?:|#|data:)([^"]*)"', html):
        if to not in ours: sys.exit('%s points at %s, which would not come with it' % (name, to))
    html = html.replace('<table>', '<div class="wide"><table>').replace('</table>', '</table></div>')
    title = re.search(r'<h1>(.*?)</h1>', html)[1]
    return '<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1">\n<title>%s</title>\n<style>%s</style>\n</head>\n<body>\n%s\n</body>\n</html>\n' % (title, STYLE, html)


if __name__ == '__main__':
    with open(sys.argv[2], 'w', encoding='utf8', newline='\n') as f: f.write(page(sys.argv[1]))
