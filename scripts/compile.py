#!/usr/bin/env python3
'''Compile LimitOrderBook.sol and write ABI/bin artifacts.'''
from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'LimitOrderBook.sol'
BUILD = ROOT / 'build'


def main() -> int:
    solc = shutil.which('solc')
    if solc is None:
        print('solc not found on PATH', file=sys.stderr)
        return 2
    BUILD.mkdir(exist_ok=True)
    command = [solc, '--bin', '--abi', '--overwrite', str(SOURCE)]
    completed = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    if completed.returncode != 0:
        print(completed.stderr.strip(), file=sys.stderr)
        return completed.returncode
    abi_text, bin_text = _extract(completed.stdout)
    (BUILD / 'LimitOrderBook.abi.json').write_text(abi_text + '\n', encoding='utf-8')
    (BUILD / 'LimitOrderBook.bin').write_text(bin_text + '\n', encoding='utf-8')
    print('wrote build/LimitOrderBook.abi.json and build/LimitOrderBook.bin')
    return 0


def _extract(stdout: str) -> tuple[str, str]:
    marker = '======= LimitOrderBook.sol:LimitOrderBook ======='
    if marker not in stdout:
        raise ValueError('LimitOrderBook output missing from solc')
    section = stdout.split(marker, 1)[1].split('=======', 1)[0]
    if 'Contract JSON ABI' not in section or 'Binary:' not in section:
        raise ValueError('unexpected solc output shape')
    abi_text = section.split('Contract JSON ABI', 1)[1].split('Binary:', 1)[0].strip()
    bin_text = section.split('Binary:', 1)[1].strip()
    json.loads(abi_text)
    return abi_text, bin_text


if __name__ == '__main__':
    raise SystemExit(main())
