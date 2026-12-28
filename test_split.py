from collections import namedtuple
import unittest
import numpy as np
from split import restore

Tensor = namedtuple('Tensor', 'name shape data')


class RankTests(unittest.TestCase):
    def test_packed_experts(self):
        name = 'blk.0.ffn_gate_exps.weight'
        tensor = Tensor(name, [2048, 512, 256, 1], np.zeros((1, 256, 512, 1152), dtype='u1'))
        for ref in ({name: [2048, 512, 256]}, {}):
            fixed = restore(tensor, ref)
            self.assertEqual(fixed.shape, [2048, 512, 256])
            self.assertEqual(fixed.data.shape, (256, 512, 1152))
            self.assertTrue(np.shares_memory(tensor.data, fixed.data))

    def test_single_output_router(self):
        name = 'blk.0.ffn_gate_inp_shexp.weight'
        tensor = Tensor(name, [2048, 1, 1, 1], np.zeros((1, 1, 1, 2048)))
        self.assertEqual(restore(tensor, {}).shape, [2048, 1])
        with self.assertRaises(ValueError):
            restore(tensor, {name: [2048, 2]})

    def test_no_padding(self):
        tensor = Tensor('weight', [4, 3, 2, 2], None)
        self.assertIs(restore(tensor, {}), tensor)
