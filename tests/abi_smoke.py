#!/usr/bin/env python3
'''Smoke-check that the compiled ABI exposes the expected entry points.'''
from __future__ import annotations

import json
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'LimitOrderBook.sol'


def compile_abi() -> list[dict]:
    solc = shutil.which('solc')
    if solc is None:
        raise unittest.SkipTest('solc is not installed')
    result = subprocess.run([solc, '--abi', str(SOURCE)], cwd=ROOT, text=True, capture_output=True, check=True)
    marker = '======= LimitOrderBook.sol:LimitOrderBook ======='
    if marker not in result.stdout:
        raise AssertionError('LimitOrderBook ABI missing from solc output')
    section = result.stdout.split(marker, 1)[1].split('=======', 1)[0]
    abi_text = section.split('Contract JSON ABI', 1)[1].strip()
    return json.loads(abi_text)


class AbiSmokeTest(unittest.TestCase):
    def test_public_api_exists(self):
        names = {item.get('name') for item in compile_abi() if item.get('type') == 'function'}
        for expected in ('place', 'cancel', 'getOrder', 'bestBid', 'bestAsk', 'bookStats'):
            self.assertIn(expected, names)


if __name__ == '__main__':
    unittest.main()
