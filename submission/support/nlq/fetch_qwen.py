"""Download only data files from the pinned official model repository."""
import hashlib,time
from pathlib import Path
import requests

MODEL='Qwen/Qwen3-0.6B'
REV='c1899de289a04d12100db370d81485cdf75e47ca'
BASE=Path(__file__).resolve().parents[2]/'build'/'Qwen3-0.6B'
SIZES={'model.safetensors':1503300328,'tokenizer.json':11422654,'tokenizer_config.json':9732,
       'config.json':726,'generation_config.json':239,'LICENSE':11343,'vocab.json':2776833,'merges.txt':1671853}
SHA={'model.safetensors':'f47f71177f32bcd101b7573ec9171e6a57f4f4d31148d38e382306f42996874b',
     'tokenizer.json':'aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4'}
def valid(f,name):
    if not f.is_file() or f.stat().st_size!=SIZES[name]:return False
    if name not in SHA:return True
    with f.open('rb') as h:return hashlib.file_digest(h,'sha256').hexdigest()==SHA[name]
def fetch(name):
    dest=BASE/name
    if valid(dest,name):return
    tmp=BASE/(name+'.part')
    for trial in range(5):
        start=tmp.stat().st_size if tmp.is_file() else 0
        if start>=SIZES[name]:start=0
        print(name,'from',start,flush=True)
        try:
            url=f'https://huggingface.co/{MODEL}/resolve/{REV}/{name}'
            headers={'Range':f'bytes={start}-'} if start else {}
            with requests.get(url,headers=headers,stream=True,timeout=(15,40)) as res:
                res.raise_for_status()
                if res.status_code==200:start=0
                if res.status_code==206 and not res.headers['Content-Range'].startswith(f'bytes {start}-'):raise ValueError('wrong range')
                with tmp.open('ab' if start else 'wb') as w:
                    for buf in res.iter_content(1024**2):
                        w.write(buf)
                        if w.tell()%104857600==0:print(name,w.tell(),flush=True)
            if valid(tmp,name):
                tmp.replace(dest)
                return
        except requests.RequestException as err:
            print(name,type(err).__name__,getattr(err.response,'status_code',None),flush=True)
        time.sleep(2+trial)
    raise RuntimeError('Download or verification failed for '+name)
if __name__=='__main__':
    import concurrent.futures
    BASE.mkdir(parents=True,exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(4) as pool:list(pool.map(fetch,SIZES))
    print('Verified',MODEL,REV,BASE)
