"""Restore tensor ranks padded by llama-quantize before Strata writes the trunk."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent/'Strata/terminal/tools'))
from gguf_reader import GGUFFile


def padded(path):
    return any(len(t.shape) == 4 and t.shape[-1] == 1
               for t in GGUFFile(path).tensors)


def restore(t, original):
    shape = list(t.shape)
    if len(shape) != 4 or shape[-1] != 1:
        return t
    if t.name in original:
        target = original[t.name]
        if shape != target + [1] * (4 - len(target)):
            raise ValueError(f'{t.name}: incompatible BF16 and quantized shapes')
        rank = len(target)
    else:
        # Standalone GGUF: keep the singleton output of shared expert routers.
        rank = 4
        minimum = 2 if t.name.endswith('.ffn_gate_inp_shexp.weight') else 1
        while rank > minimum and shape[rank-1] == 1:
            rank -= 1
    # NumPy axes are reversed relative to GGUF. Never change the packed row width.
    return t._replace(shape=t.shape[:rank], data=t.data.reshape(t.data.shape[-rank:]))


if __name__ == '__main__':
    import qwen4_split_gguf as splitter
    reference = sys.argv.pop(1)
    original = {t.name: t.shape for t in GGUFFile(Path(reference)).tensors} if reference else {}
    reader = splitter.gguf.GGUFReader

    def normalized_reader(*args, **kwargs):
        r = reader(*args, **kwargs)
        r.tensors = [restore(t, original) for t in r.tensors]
        return r

    splitter.gguf.GGUFReader = normalized_reader
    sys.exit(splitter.main())
