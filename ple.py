"""Extract only the n-gram table so Strata never reads padded merged tensors."""
import sys
from gguf import GGUFReader, GGUFWriter

def extract(source, dest):
    r = GGUFReader(source)
    table = next(t for t in r.tensors if t.name == 'per_layer_token_embd.weight')
    if len(table.shape)<2 or any(n != 1 for n in table.shape[2:]):
        raise ValueError('Unexpected PLE shape')
    w = GGUFWriter(dest, arch='strata-ple')
    w.add_tensor(table.name, table.data.reshape(table.data.shape[-2:]), raw_dtype=table.tensor_type)
    w.write_header_to_file()
    w.write_kv_data_to_file()
    w.write_tensors_to_file()
    w.close()

if __name__ == '__main__':
    extract(*sys.argv[1:])
