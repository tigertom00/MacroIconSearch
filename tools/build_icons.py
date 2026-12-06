import sys, re
src, dst = sys.argv[1], sys.argv[2]
pat = re.compile(r'^(\d+);interface/icons/([^/]+)\.blp$', re.I)
seen = {}
with open(src, encoding='utf-8', errors='replace') as f:
    for line in f:
        m = pat.match(line.strip())
        if m:
            fid, name = int(m.group(1)), m.group(2).lower()
            if re.fullmatch(r'[a-z0-9_\-\.\(\)\' ]+', name):
                seen[fid] = name
lines = '\n'.join(f'{k}:{v}' for k, v in sorted(seen.items()))
assert ']==]' not in lines
with open(dst, 'w', encoding='utf-8') as o:
    o.write('-- Generated from the wowdev community listfile: file ID and name of every\n')
    o.write('-- interface/icons/*.blp. One "id:name" per line, parsed on first search.\n')
    o.write('local _, ns = ...\nns.ICON_NAMES = [==[\n' + lines + '\n]==]\n')
print(len(seen))
