"""macOS adaptation of llbranco/gguf-to-strata. See gguf-to-strata-LICENSE."""
import sys, os, signal, subprocess, json, re, shutil, hashlib, fcntl
from pathlib import Path
from huggingface_hub import HfApi, hf_hub_download

root = Path(__file__).resolve().parent
tools = root/'Strata/terminal/tools'
llama = root/'llama.cpp'
os.environ.update(PYTHONPATH=str(llama/'gguf-py'), PYTHONUNBUFFERED='1')
child = None

def stop(*_):
    if child and child.poll() is None:
        child.terminate()
        child.wait()
    raise SystemExit(130)

signal.signal(signal.SIGTERM, stop)

def run(*args):
    global child
    child = subprocess.Popen(args)
    if child.wait():
        raise ValueError('Stage failed. See the details above. Retry to reuse completed stages.')

def stage(name, dest, *args):
    print('\n•', name)
    if dest.is_file() and dest.stat().st_size:
        print('Using', dest)
        return
    tmp = dest.with_suffix('.partial.gguf')
    if tmp.exists():
        tmp.unlink()
    run(*(tmp if x == dest else x for x in args))
    if tmp.stat().st_size < 32:
        raise ValueError('Empty converter output')
    tmp.rename(dest)

def main(mode, source, output, quant):
    source = source.strip().rstrip('/')
    if not source or not output.strip():
        raise ValueError('Choose a source and destination.')
    base = Path(output).expanduser().absolute()
    base.mkdir(parents=True, exist_ok=True)
    local = Path(source).expanduser().absolute()
    remote = not local.exists()
    gg = local.is_file() and local.suffix.lower()=='.gguf'
    if remote:
        repo = source.removeprefix('https://huggingface.co/').split('/tree/main')[0]
        if not re.fullmatch(r'[\w.-]+/[\w.-]+',repo):
            raise ValueError('Enter a Hugging Face repository URL or choose an existing local path.')
        print('Checking', repo)
        info = HfApi().model_info(repo, files_metadata=True, timeout=30)
        files = [f for f in info.siblings if re.fullmatch(r'model(-\d+-of-\d+)?\.safetensors|(?:tokenizer-compat/)?[^/]+\.(json|model|txt|jinja)',f.rfilename)]
        weights = [f for f in files if f.rfilename.endswith('.safetensors')]
        if not weights or 'qwen4' not in str(info.config).lower():
            raise ValueError('Expected Qwen4 Safetensors. For GGUF, select the downloaded file locally.')
        size = sum(f.size for f in files)
        print(f'{len(weights)} weight files • {size/1e9:.1f} GB download • revision {info.sha[:8]}')
        key, name = repo+info.sha, repo.split('/')[-1]
    else:
        if not gg and not (local/'config.json').is_file():
            raise ValueError('Select a GGUF or a Qwen4 model folder with config.json.')
        if not gg and 'qwen4' not in (local/'config.json').read_text().lower():
            raise ValueError('Expected a Qwen4 model.')
        inputs = [local] if gg else list(local.glob('*.safetensors'))+[local/'config.json']
        size = sum(p.stat().st_size for p in inputs)
        key, name = str(local)+str([(p.name,p.stat().st_mtime_ns) for p in inputs]), local.stem
    job = base/(name+'-'+hashlib.sha256(key.encode()).hexdigest()[:8])
    job.mkdir(exist_ok=True)
    lock = (job/'.lock').open('a')
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    folder = job/('native' if gg else quant)
    folder.mkdir(exist_ok=True)
    raw = job/'bf16.gguf'
    model = local if gg else folder/'model.gguf'
    need = size*(int(remote)+1.1) if not gg else 0
    need += size*(1.1 if gg else 1 if quant=='Q4_K_M' else 1.4)
    free = shutil.disk_usage(job).free
    print(f'Estimated total workspace {need/1e9:.0f} GB • {free/1e9:.0f} GB free\n{folder}')
    if mode=='check':
        if gg:
            with local.open('rb') as stream:
                if stream.read(4)!=b'GGUF': raise ValueError('Invalid GGUF header.')
        print('Source check complete. Tensor compatibility is checked during packing.')
        return
    used = sum(p.stat().st_size for p in job.rglob('*') if p.is_file())
    if free+used < need:
        raise ValueError('Insufficient estimated space. Choose a larger volume.')
    if not gg:
        if remote and not raw.exists() and not model.exists():
            local = job/'source'
            for i,f in enumerate(files,1):
                print(f'Download {i}/{len(files)}   {f.rfilename}   {f.size/1e9:.2f} GB')
                hf_hub_download(repo,f.rfilename,revision=info.sha,local_dir=local)
        if not model.exists():
            stage('Convert Safetensors to BF16',raw,sys.executable,llama/'convert_hf_to_gguf.py',local,'--outfile',raw,'--outtype','bf16')
            stage('Quantize to '+quant,model,root/'build/bin/llama-quantize',raw,model,quant)
    finish(model, folder, raw if not gg and raw.exists() else None)


def finish(model, folder, raw=None):
    from split import padded
    trunk = folder/'trunk.gguf'
    if padded(model):
        print('Restoring padded tensor dimensions for Strata')
        trunk = folder/'trunk-normalized.gguf'
    stage('Split Qwen4 trunk',trunk,sys.executable,root/'split.py',raw or '', '--gguf',model,'--out',trunk)
    pack = folder/'pack'
    print('• Build Strata pack')
    run(sys.executable,tools/'iq_pack.py','--gguf',trunk,'--out',pack,'--compat-bf16')
    for file in ['index.txt','native_experts.txt','dense.bin']:
        if not (pack/file).stat().st_size: raise ValueError('Incomplete pack')
    paths = f'Pack: {pack}\nNative GGUF: {trunk}\nPLE source (--ple-gguf): {model}\n'
    (folder/'Paths.txt').write_text(paths)
    print('Pack created. Keep both GGUF files.\n'+paths)

if __name__=='__main__':
    try: main(*sys.argv[1:])
    except Exception as e:
        print('Error:',e)
        sys.exit(1)
