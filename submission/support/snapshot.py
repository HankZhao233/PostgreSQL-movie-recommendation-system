"""Portable cache of the 8,300 original float32 vectors. No model or network at demo time."""
from pathlib import Path
import csv,gzip,hashlib,json,struct,argparse
BASE=Path(__file__).resolve().parent
CACHE=BASE/'data/vectors_a4.f32.gz'
ROW=struct.Struct('<I16s768f')
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def pack(src):
    source_hash=json.loads((BASE/'evidence/sources.json').read_text(encoding='utf8'))['sha256'][src.name]
    if digest(src)!=source_hash:raise ValueError('Assignment 4 vector file differs from the original export')
    with src.open(encoding='utf-8-sig',newline='') as f,CACHE.open('wb') as target:
        with gzip.GzipFile(mode='wb',fileobj=target,compresslevel=1,mtime=0) as out:
            n=0
            for r in csv.DictReader(f):
                vec=json.loads(r['embedding'])
                b=ROW.pack(int(r['movieid']),bytes.fromhex(r['plot_md5']),*vec)
                if list(ROW.unpack(b)[2:])!=vec:raise ValueError('Vector precision changed')
                out.write(b);n+=1
    if n!=8300:raise ValueError(n)
    (BASE/'evidence/vector-cache.sha256').write_text(digest(CACHE)+'\n',encoding='ascii')
    print(n,'vectors, exact float32 round trip.',CACHE.stat().st_size,'bytes')
def unpack(td):
    if digest(CACHE)!=(BASE/'evidence/vector-cache.sha256').read_text(encoding='ascii').strip():
        raise ValueError('Cached vector snapshot is different')
    dest=td/'vectors_old.csv'
    with gzip.open(CACHE,'rb') as f,dest.open('w',encoding='ascii',newline='') as out:
        w=csv.writer(out)
        w.writerow(['movieid','plot_md5','embedding'])
        for _ in range(8300):
            m,h,*v=ROW.unpack(f.read(ROW.size))
            w.writerow([m,h.hex(),json.dumps(v,separators=(',',':'),allow_nan=False)])
        if f.read(1):raise ValueError('Unexpected trailing bytes')
    return dest
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--a4',type=Path,default=Path.home()/'Desktop/DB assignment')
    pack(p.parse_args().a4/'movie_vectors_mpnet768.csv')
