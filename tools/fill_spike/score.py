"""Scores a litert_bench.dart output file with the same guard the app applies.
Usage: python3 score.py out.jsonl [format,format]   (the second argument lists answers)"""
import json, sys, re
NEG = {'not','no','pas','non','مو','لا','نہیں'}
def norm(s): return re.sub(r'\s+',' ',re.sub('[.,?!۔؟،¿¡"\u064B-\u0652]','',s)).strip().lower()
def guard(answer, words):
    a = answer.split('\n')[0].strip()
    labs = words.split(' ')
    if not a or len(a.split()) > 2*len(labs)+6: return None
    low = a.lower().replace("n't", ' not').replace("n’t", ' not')
    have = [l for l in labs if l.lower() in low]
    if len(labs)-len(have) > (len(labs)-1)//2: return None  # words are split on spaces here; the app checks whole tile labels
    if any(l.lower() in NEG and l.lower() not in low for l in labs): return None
    return a
rows=[json.loads(l) for l in open(sys.argv[1],encoding='utf-8')]
fm=[]; langs=[]
for r in rows:
    if r['format'] not in fm: fm.append(r['format'])
    if r['lang'] not in langs: langs.append(r['lang'])
print('%-16s'%'exact/shown-other/plain', *['%-12s'%l for l in langs])
for f in fm:
    out=[]
    for l in langs:
        rs=[r for r in rows if r['format']==f and r['lang']==l]
        ex=sum(1 for r in rs if guard(r['answer'],r['words']) and norm(guard(r['answer'],r['words']))==norm(r['good']))
        pl=sum(1 for r in rs if not guard(r['answer'],r['words']))
        out.append('%d/%d/%d'%(ex,len(rs)-ex-pl,pl))
    print('%-16s'%f, *['%-12s'%o for o in out])
if len(sys.argv)>2:
    for f in sys.argv[2].split(','):
        print('--',f,': answers shown that are not the ideal one (✗ = guard rejects, plain words shown)')
        for r in rows:
            if r['format']==f:
                g=guard(r['answer'],r['words'])
                if not g: print('   ✗ %-28s -> %s'%(r['words'],r['answer'].replace('\n',' / ')[:60]))
                elif norm(g)!=norm(r['good']): print('     %-28s -> %s'%(r['words'],g[:60]))
