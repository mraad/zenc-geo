"""Boundary cases for the two input files and the atomic CSV result."""
from pathlib import Path
import subprocess
import sys
import tempfile

sample = Path('examples/pip/sample')
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    zones = root/'zones.csv'
    points = root/'points.csv'
    zones.write_bytes((sample/'zones.csv').read_bytes())
    points.write_bytes((sample/'points.csv').read_bytes())
    output = root/'out.csv'

    def run(path, success=False):
        result = subprocess.run([sys.argv[1], root, path], capture_output=True)
        assert result.returncode == (0 if success else 1), result.stderr
        assert not list(root.glob('*.tmp.*'))

    for source in [points, zones]:
        alias = root/(source.stem + '.link')
        alias.hardlink_to(source)
        run(source)
        run(alias)
        assert source.read_bytes() == (sample/source.name).read_bytes()
    link = root/'symlink'
    link.symlink_to(points)
    run(link)
    run(root)
    run(output, True)
    assert output.stat().st_mode & 0o777 == 0o600
    output.chmod(0o640)
    saved = output.read_bytes()
    from struct import pack
    original = zones.read_bytes()
    bow = pack('<BIII10d', 1, 3, 1, 5, 0, 0, 2, 2, 2, 0, 0, 2, 0, 0)
    zones.write_bytes(b'id,name,wkb\n1,bow,' + bow.hex().encode() + b'\n')
    run(output)
    assert output.read_bytes() == saved
    zones.write_bytes(original)
    original = points.read_bytes()
    empty = pack('<BIdd', 1, 1, float('nan'), float('nan'))
    points.write_bytes(b'id,label,wkb\n1,,' + empty.hex().encode() + b'\n')
    run(output)
    assert output.read_bytes() == saved
    points.write_bytes(original)
    header, first, *_ = points.read_bytes().splitlines(keepends=True)
    batch = header + first*65536
    for bad in [b'wrong\n'+first, header+first+b'x'*4097, header+first[:-1]+b'\x00x\n', batch+b'broken\n']:
        points.write_bytes(bad)
        run(output)
        assert output.read_bytes() == saved
    # Force two blocks of zones, then a second point batch.
    title, west, lake, _ = zones.read_bytes().splitlines(keepends=True)
    zones.write_bytes(title+lake*64+west)
    points.write_bytes(batch+first.rstrip())
    run(output, True)
    assert output.stat().st_mode & 0o777 == 0o640
    lines = output.read_bytes().splitlines()
    assert len(lines) == 65538 and lines[1] == lines[-1] == b'1,2,2,1,1,West'
