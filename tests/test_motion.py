"""Checks the distributed stylesheet against the generator and Game Bar timelines."""
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
CSS = (ROOT / 'preset/styles.css').read_text()


class Motion(unittest.TestCase):
    def test_reproducible(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            shutil.copytree(ROOT / 'dev', path / 'dev')
            (path / 'preset').mkdir()
            subprocess.run([sys.executable, str(path / 'dev/gen.py')], check=True)
            self.assertTrue(CSS == (path / 'preset/styles.css').read_text(), 'regenerate styles.css')

    def test_exit(self):
        for name in ['xb-pill-h', 'xb-img-hx', 'xm-glow-h', 'xb-shadow-ho']:
            self.assertIn('animation-timing-function: linear(', CSS.split('@keyframes '+name+' {')[1].split('\n}')[0])
        curve = re.search(r'animation-timing-function: linear\(([^)]*)\)', CSS.split('@keyframes xb-pill-h {')[1])[1]
        values = list(map(float, curve.split(',')))
        self.assertAlmostEqual(values[len(values)//2], math.expm1(3.5)/math.expm1(7), places=5)

    def test_mythic(self):
        for term in ['mythic-idle-highlights.png', 'cubic-bezier(0.6,0,0.1,1)',
                     'cubic-bezier(0,0,0,1)', 'cubic-bezier(0.4,0,0.2,1)',
                     'body[paused] #xb', 'body[ss] #xb']:
            self.assertTrue(term in CSS, term)
        self.assertFalse('translateY(-30px)' in CSS)
        times = re.findall(r'(?:xs[1-6]-[so]|xm-gleam-[xo]) ([.\d]+)s 2.631s 2', CSS)
        self.assertEqual(times.count('3.038'), 14)


if __name__ == '__main__':
    unittest.main()
