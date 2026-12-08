"""產生發布用差異檔：原版 PCK → 中文版 PCK。

  py -X utf8 tools/make_patch.py [輸出資料夾]      # 預設 build/release/patch

輸出 zh_patch.bin（格式見下），玩家端由 release/安裝.ps1 套用，不需 Python 或其他程式。

zh_patch.bin 格式（little-endian）：
  'ACHRAZH1'
  原版 MD5（16 bytes）、中文版 MD5（16 bytes）、中文版大小（u64）
  指令數 n（u32），接著 n 筆指令：
    類型 u8：0 = 從原版複製（u64 原版偏移, u64 長度）
             1 = 內嵌資料（u64 長度），資料緊接在後
依序執行指令把輸出串起來，最後比對中文版 MD5。
"""
import hashlib
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.safe_io import ROOT  # noqa: E402
from pck import read_index  # noqa: E402

ORIG = os.path.join(ROOT, 'backups', 'original', 'PathofAchra.pck')
NEW = os.path.join(ROOT, 'build', 'PathofAchra.pck')


def md5(p):
    h = hashlib.md5()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.digest()


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'build', 'release', 'patch')
    os.makedirs(out_dir, exist_ok=True)
    _, oents = read_index(ORIG)
    _, nents = read_index(NEW)
    orig = {p: (o, z, m) for p, o, z, m in oents}
    new_size = os.path.getsize(NEW)

    # 把中文版切成區段：同路徑且 MD5 相同的檔案從原版複製，其餘（索引、填充、改過的檔）內嵌
    segs = []   # (新偏移, 長度, 原版偏移或 None)
    for p, o, z, m in sorted(nents, key=lambda e: e[1]):
        if p in orig and orig[p][1] == z and orig[p][2] == m:
            segs.append((o, z, orig[p][0]))
    ops = []
    pos = 0
    for o, z, src in segs:
        if o > pos:
            ops.append([1, pos, o - pos])
        if ops and ops[-1][0] == 0 and ops[-1][3] + ops[-1][2] == src and ops[-1][1] + ops[-1][2] == o:
            ops[-1][2] += z
        else:
            ops.append([0, o, z, src])
        pos = o + z
    if pos < new_size:
        ops.append([1, pos, new_size - pos])

    dst = os.path.join(out_dir, 'zh_patch.bin')
    lit = 0
    with open(NEW, 'rb') as f, open(dst, 'wb') as g:
        g.write(b'ACHRAZH1' + md5(ORIG) + md5(NEW) + struct.pack('<Q', new_size))
        g.write(struct.pack('<I', len(ops)))
        for op in ops:
            if op[0] == 0:
                g.write(struct.pack('<BQQ', 0, op[3], op[2]))
            else:
                f.seek(op[1])
                d = f.read(op[2])
                lit += len(d)
                g.write(struct.pack('<BQ', 1, len(d)) + d)
    print(f'指令 {len(ops)} 筆，內嵌 {lit:,} bytes，差異檔 {os.path.getsize(dst):,} bytes → {dst}')
    print(f'原版 MD5 {md5(ORIG).hex()}，中文版 MD5 {md5(NEW).hex()}')


if __name__ == '__main__':
    main()
