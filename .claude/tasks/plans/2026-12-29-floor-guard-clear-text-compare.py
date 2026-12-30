"""Old and new parsers on the same diffs: each real commit, then random texts."""
import os, random, re, subprocess, sys, tempfile, time
from multiprocessing import Pool
S=os.path.dirname(os.path.abspath(__file__)); REPO=os.getcwd()
def load(path):
    src=open(path).read().split("<<'PY'\n",1)[1].rsplit('\nPY\n',1)[0]
    ns={'__name__':'x'}; exec(compile(src,path,'exec'),ns); return ns
OLD,NEW=map(load,sys.argv[1:3])   # compare.py <old script> <new script>
def both(diff,deleted):
    with tempfile.TemporaryDirectory() as d:
        open(d+'/a','wb').write(diff); open(d+'/b','wb').write(diff+b'\0end\n')
        NEW['DIFF_FD']=d+'/b'
        return OLD['stored_findings'](d+'/a',deleted),NEW['stored_findings'](deleted)
OPTS='--text --no-ext-diff --no-textconv --no-color --find-renames --inter-hunk-context=0 --unified=0 --src-prefix=a/ --dst-prefix=b/'.split()
def one(c):
    g=lambda *a:subprocess.run(['git','-C',REPO,'-c','core.quotePath=false',*a],capture_output=True).stdout
    diff=g('diff',*OPTS,c+'^1',c); dele={NEW['displayed'](n) for n in g('diff','--name-only','-z','--diff-filter=D',c+'^1',c).split(b'\0') if n}
    a,b=both(diff,dele); return c,a==b,len(a[0])
W=['catch','catch ','(',')',' ','{','}','{}','except','except ',':','pass','x','exceptional','a.b','-','=','"',"'",'80','3.5','_','\t','key','\r','it.skip(','expect(','assert','# noqa','++','--','floor-guard: allow x','not implemented','catch(','\u2028','é'] # floor-guard: allow fuzz words
def fuzz(seed):
    r=random.Random(seed); bad=[]
    for _ in range(6000):
        t=''.join(r.choice(W) for _ in range(r.randint(1,14)))
        if OLD['stub_kind'](t)!=NEW['stub_kind'](t): bad.append(('stub',t))
        a,b=(x['KEYVAL_RE'].search(t) for x in(OLD,NEW))
        if (a and a.groups())!=(b and b.groups()): bad.append(('KV',t))
    for k in range(60):
        out=''
        for name in r.sample(['a.js','a.test.js','jest.config.js','t/spec.py','gone.test.js'],3):
            out+=f'diff --git a/{name} b/{name}\n--- a/{name}\n+++ b/{name}\n@@ -{r.randint(1,9)},3 +{r.randint(1,9)},3 @@\n'
            out+=''.join(r.choice('+-')+''.join(r.choice(W) for _ in range(r.randint(0,8)))+'\n' for _ in range(r.randint(1,12)))
        a,b=both(out.encode(),{'gone.test.js'} if k%2 else set())
        if a!=b: bad.append(('diff',out))
    return bad
if __name__=='__main__':
    t=time.time(); cs=subprocess.run(['git','-C',REPO,'rev-list','--min-parents=1','develop','main','chore/context-performance-audit'],capture_output=True,text=True).stdout.split()
    with Pool(8) as p:
        res=p.map(one,cs,20); print('commits',len(res),'different',sum(not x[1] for x in res),'findings',sum(x[2] for x in res),[x[0][:9] for x in res if not x[1]][:5])
        bad=sum(p.map(fuzz,range(48)),[]); print('random texts',48*6000,'random diffs',48*60,'different',len(bad),bad[:4])
    print(round(time.time()-t),'s')
