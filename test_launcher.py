import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import convert


class LaunchTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="Strata's test ")
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.trunk = self.folder/'trunk.gguf'
        self.ple = self.folder/'ple.gguf'
        for file in (self.trunk, self.ple, self.folder/'expert-profile.bin',
                     self.folder/'pack/index.txt', self.folder/'build-q4/strata'):
            file.parent.mkdir(exist_ok=True)
            file.touch()

    def test_existing_pack(self):
        with patch.object(convert,'root',self.folder):
            original = convert.chat_launcher(self.folder,self.trunk,self.ple,0)
            before = original.read_text()
            self.assertIn('unset STRATA_METAL_ARENA_GB',before)
            convert.main('prepare', str(self.folder), '', '', '7')
            launch = self.folder/'Load in Strata.command'
            self.assertEqual(before, original.read_text())
            self.assertIn('export STRATA_METAL_ARENA_GB=7\n',launch.read_text())
            subprocess.run(['bash','-n',launch],check=True)
            args = json.loads((self.folder/'strata-gui.json').read_text())['args']
            self.assertEqual(args[args.index('--ple-io')+1],'direct')
            self.assertIn(str(self.ple),args)

    def test_custom_cache(self):
        path = convert.chat_launcher(self.folder,self.trunk,self.ple,5)
        self.assertIn('export STRATA_METAL_ARENA_GB=5\n',path.read_text())

    def test_bad_cache(self):
        for bad in ('-1','17','7;exit'):
            with self.assertRaises(ValueError):
                convert.main('prepare',str(self.folder),'','',bad)
