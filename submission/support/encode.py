"""Encode only new plots, offline, using the same revision and pooling as Assignment 4."""
import os, csv, json, hashlib, argparse
from pathlib import Path
os.environ['HF_HUB_OFFLINE']='1'
os.environ['TOKENIZERS_PARALLELISM']='false'
import torch, transformers
from nlq.film_device import select_device
from torch.nn import functional as F
from transformers import AutoModel, AutoTokenizer
MODEL='sentence-transformers/all-mpnet-base-v2'
REV='e8c3b32edf5434bc2275fc9bab85f82640a19130'
BASE=Path(__file__).resolve().parent
DATA=BASE/'data'

@torch.inference_mode()
def run(device):
    tok=AutoTokenizer.from_pretrained(MODEL,revision=REV,local_files_only=True)
    model=AutoModel.from_pretrained(MODEL,revision=REV,local_files_only=True).eval().to(device)
    cap=384-tok.num_special_tokens_to_add(pair=False)
    with (DATA/'new_plots.csv').open(encoding='utf8',newline='') as f:
        plots=dict(csv.reader(f))
    parts=[]
    for mid,s in plots.items():
        ids=tok.encode(s.strip(),add_special_tokens=False,verbose=False,truncation=False)
        if not ids: raise ValueError(mid)
        parts.extend((mid,ids[i:i+cap]) for i in range(0,len(ids),cap))
    parts.sort(key=lambda r:len(r[1]))
    out={m:torch.zeros(768) for m in plots}
    for start in range(0,len(parts),16):
        group=parts[start:start+16]
        batch=tok.pad([dict(input_ids=tok.build_inputs_with_special_tokens(x)) for _,x in group],
                      padding=True,return_tensors='pt').to(device)
        h=model(**batch).last_hidden_state
        mask=batch['attention_mask'].unsqueeze(2)
        unit=F.normalize((h*mask).sum(dim=1)/mask.sum(dim=1),dim=1).cpu()
        for i,(movie,chunk) in enumerate(group):
            out[movie]+=unit[i]*len(chunk)
        if start%320==0: print('Chunks',start,len(parts),flush=True)
    with (DATA/'vectors_new.csv').open('w',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        for m,s in plots.items():
            v=F.normalize(out[m],dim=0)
            if not abs(float(v.norm())-1)<1e-5: raise ValueError(m)
            w.writerow([m,hashlib.md5(s.encode()).hexdigest(),json.dumps(v.tolist(),separators=(',',':'))])
    info=dict(model=MODEL,revision=REV,device=device,plots=len(plots),chunks=len(parts),capacity=cap,
              torch=str(torch.__version__),transformers=transformers.__version__)
    (BASE/'evidence/encoder.json').write_text(json.dumps(info,indent=2),encoding='utf8')
    print(info)

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--device',choices=['auto','cuda','mps','cpu'])
    run(select_device(p.parse_args().device))
