# strip.py <folder> <look> <from step> <to step> <columns> <out.jpg>: one sheet of a filmed board scene between two of its steps.
# Film it first: MAGICMOBILE_BOARD_FX_SCENE=abilities CLEAN= BURST=80 zsh tour.sh <look> <folder> "board:board-fx@32"
import os, re, subprocess, sys, tempfile
d,look,a,b,cols,out=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]),int(sys.argv[5]),sys.argv[6]
t={int(m[1]):float(m[0]) for m in re.findall(r'MMSCENE ([\d.]+) (\d+)',open(f'{d}/{look}.log').read())}
lo,hi=t[a],t.get(b,t[max(t)]+3)
fs=sorted((os.path.getmtime(f'{d}/{f}'),f) for f in os.listdir(d) if f.startswith(look+'-board-board-fx') and f.endswith('.jpg'))
pick=[(m,f) for m,f in fs if lo-.3<=m<=hi]
print(look,len(fs),'pictures, chosen',len(pick),' '.join(f'{m-lo:.1f}' for m,f in pick)); print('steps',' '.join(f'{k}:{v-lo:.1f}' for k,v in t.items() if a<=k<=b))
rows=[]; tmp=tempfile.mkdtemp()
for r in range(0,len(pick),cols):
    o=f'{tmp}/{r}.png'; subprocess.run(['magick',*[f'{d}/{f}' for _,f in pick[r:r+cols]],'-resize','x560','+append',o],check=True); rows.append(o)
subprocess.run(['magick',*rows,'-append','-quality','82',out],check=True)
