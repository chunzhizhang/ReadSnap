#!/usr/bin/env bash
# 黄金样例回归：微信录屏 + 呐喊录屏
# 门禁 = OCR 关键句次数 + 高度区间 + 头/图/尾 crop（供人工或脚本抽查）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KIT="$ROOT/ReadSnapKit"
OUT_DIR="${BENCH_OUT_DIR:-/tmp/readsnap_golden}"
BIN="$OUT_DIR/video_stitch"
OCR_BIN="${OCR_BIN:-/tmp/ocr}"
mkdir -p "$OUT_DIR/crops"

WECHAT_VIDEO="${WECHAT_VIDEO:-$ROOT/Fixtures/golden/wechat_19-15-53.MP4}"
NAHAN_VIDEO="${NAHAN_VIDEO:-$ROOT/Fixtures/golden/nahan_18-38-07.MP4}"
WECHAT_PNG="$OUT_DIR/wechat.png"
NAHAN_PNG="$OUT_DIR/nahan.png"

if [[ ! -f "$WECHAT_VIDEO" && ! -L "$WECHAT_VIDEO" ]]; then
  echo "missing wechat video: $WECHAT_VIDEO" >&2
  exit 1
fi
if [[ ! -f "$NAHAN_VIDEO" && ! -L "$NAHAN_VIDEO" ]]; then
  echo "missing nahan video: $NAHAN_VIDEO" >&2
  exit 1
fi

echo "== build =="
swiftc -O -parse-as-library \
  "$KIT/Sources/ReadSnapStitch/StitchEngine.swift" \
  "$KIT/Sources/ReadSnapStitch/StitchTypes.swift" \
  "$KIT/Sources/ReadSnapStitch/LiveStitchSession.swift" \
  "$KIT/Sources/ReadSnapStitch/VideoFrameExtractor.swift" \
  "$ROOT/scripts/video_stitch_main.swift" \
  -o "$BIN"

fail=0

run_case() {
  local name="$1" video="$2" png="$3"
  echo "== $name =="
  /usr/bin/time -p "$BIN" "$video" "$png" 2>"$OUT_DIR/${name}.log" || {
    echo "FAIL $name: stitch error" >&2
    cat "$OUT_DIR/${name}.log" >&2
    fail=1
    return
  }
  cat "$OUT_DIR/${name}.log" >&2
  # 速度门禁：正确性优先，但总时长应 <10s
  local total
  total="$(awk '/^real /{print $2}' "$OUT_DIR/${name}.log" | tail -1)"
  /usr/bin/python3 - "$total" "$name" <<'PY' || fail=1
import sys
total, name = float(sys.argv[1]), sys.argv[2]
print(f"{name} time={total:.2f}s")
if total >= 10.0:
    print(f"FAIL {name}: time {total:.2f}s >= 10s", file=sys.stderr)
    sys.exit(1)
PY
}

run_case wechat "$WECHAT_VIDEO" "$WECHAT_PNG"
run_case nahan "$NAHAN_VIDEO" "$NAHAN_PNG"

echo "== OCR gates =="
if [[ ! -x "$OCR_BIN" ]]; then
  echo "WARN: OCR binary missing at $OCR_BIN — skip phrase counts" >&2
else
  "$OCR_BIN" "$WECHAT_PNG" >"$OUT_DIR/wechat.ocr.txt" 2>/dev/null || true
  "$OCR_BIN" "$NAHAN_PNG" >"$OUT_DIR/nahan.ocr.txt" 2>/dev/null || true
  /usr/bin/python3 - "$OUT_DIR/wechat.ocr.txt" "$OUT_DIR/nahan.ocr.txt" <<'PY' || fail=1
import sys
from pathlib import Path

wechat = Path(sys.argv[1]).read_text(errors="ignore")
nahan = Path(sys.argv[2]).read_text(errors="ignore")

def count(s, p):
    return s.count(p)

# 微信：关键句应恰好出现 1 次（重复即拼接管线回退）
wechat_expect = {
    "这家我看过": 1,
    "我统一记到": 1,
    "好嘞": 1,
    "好家伙": 1,
    "好我晚点整理个清单发你": 1,
    "那就这么说定了": 1,
}
print("--- wechat ---")
for p, exp in wechat_expect.items():
    c = count(wechat, p)
    print(f"{p}={c} expect={exp}")
    if c != exp:
        print(f"FAIL wechat OCR: {p} count={c} expect={exp}", file=sys.stderr)
        sys.exit(1)
# 连续重复「这家我看过这家我看过」直接失败
if "这家我看过这家我看过" in wechat.replace("\n", ""):
    print("FAIL wechat: consecutive duplicate phrase", file=sys.stderr)
    sys.exit(1)

print("--- nahan ---")
c = count(nahan, "顾不得")
print(f"顾不得={c} expect=1")
if c != 1:
    print(f"FAIL nahan OCR: 顾不得 count={c} expect=1", file=sys.stderr)
    sys.exit(1)
print("OCR gates OK")
PY
fi

echo "== visual crops + height / photo integrity =="
/usr/bin/python3 - "$WECHAT_PNG" "$NAHAN_PNG" "$OUT_DIR/crops" <<'PY' || fail=1
import sys
from pathlib import Path
from PIL import Image
import numpy as np

wechat_path, nahan_path, crop_dir = map(Path, sys.argv[1:4])
crop_dir.mkdir(parents=True, exist_ok=True)

def save_crops(im: Image.Image, prefix: str):
    w, h = im.size
    bands = {
        "head": (0, 0, w, min(h, max(240, h // 8))),
        "mid": (0, max(0, h // 2 - h // 10), w, min(h, h // 2 + h // 10)),
        "tail": (0, max(0, h - max(280, h // 7)), w, h),
    }
    for name, box in bands.items():
        im.crop(box).save(crop_dir / f"{prefix}_{name}.png")

wechat = Image.open(wechat_path).convert("RGB")
nahan = Image.open(nahan_path).convert("RGB")
save_crops(wechat, "wechat")
save_crops(nahan, "nahan")
print("wechat size", wechat.size)
print("nahan size", nahan.size)

# 高度合理区间（防塌缩/爆炸）
ww, wh = wechat.size
nw, nh = nahan.size
if not (1800 <= wh <= 12000):
    print(f"FAIL wechat height {wh} out of range", file=sys.stderr)
    sys.exit(1)
if not (2000 <= nh <= 14000):
    print(f"FAIL nahan height {nh} out of range", file=sys.stderr)
    sys.exit(1)

# 微信：估聊天大图高度 = 天空带起点向下扩到灰底/低方差（含草地），再对照门禁
a = np.asarray(wechat, dtype=np.int16)
x0, x1 = 60, min(520, a.shape[1])
sky = (
    (a[:, :, 2] > a[:, :, 0] + 15)
    & (a[:, :, 2] > a[:, :, 1])
    & (a[:, :, 2] > 120)
    & (a[:, :, 0] < 200)
)
skyrow = sky[:, x0:x1].mean(axis=1)
gray = (
    (np.abs(a[:, :, 0].astype(np.int16) - a[:, :, 1]) < 12)
    & (np.abs(a[:, :, 1].astype(np.int16) - a[:, :, 2]) < 12)
    & (a[:, :, 0] > 200)
    & (a[:, :, 0] < 245)
)
grayrow = gray[:, x0:x1].mean(axis=1)
row_std = a.reshape(a.shape[0], -1).std(axis=1)
runs = []
i = 0
h = len(skyrow)
while i < h:
    if skyrow[i] > 0.35:
        j = i
        while j < h and skyrow[j] > 0.20:
            j += 1
        # 向下扩：草地等高方差且非灰底
        k = j
        while k < h and k - i < 900:
            if grayrow[k] > 0.55 and row_std[k] < 35:
                break
            if row_std[k] < 28 and skyrow[k] < 0.08:
                break
            k += 1
        if k - i >= 80:
            runs.append((i, k, k - i))
        i = max(k, j)
    else:
        i += 1
print("photo_runs", runs[:5])
if runs:
    # 取最长图块；完整样例约 450–600，门禁 ~85% of ~420
    best = max(runs, key=lambda r: r[2])
    first_h = best[2]
    print(f"first_chat_photo_h={first_h} span={best[0]}:{best[1]}")
    wechat.crop((0, max(0, best[0] - 20), ww, min(wh, best[1] + 40))).save(
        crop_dir / "wechat_photo.png"
    )
    # 源帧完整图块约 404px；门禁 85% ≈ 343
    if first_h < 343:
        print(
            f"FAIL wechat: chat photo height {first_h} < 343 (~85% of source ~404)",
            file=sys.stderr,
        )
        sys.exit(1)
else:
    print("FAIL wechat: no chat photo run detected", file=sys.stderr)
    sys.exit(1)

# 粗检：末段不应出现大段竖直重复（滑动窗口 NCC）
def tail_dup_score(im: Image.Image, look=900, block=120):
    arr = np.asarray(im.convert("L"), dtype=np.float32) / 255.0
    h, w = arr.shape
    y0 = max(0, h - look)
    region = arr[y0:]
    rh = region.shape[0]
    if rh < block * 2 + 20:
        return 0.0
    probe = region[-block:]
    best = 0.0
    for y in range(0, rh - block * 2):
        win = region[y : y + block]
        num = ((win - win.mean()) * (probe - probe.mean())).sum()
        den = np.sqrt(((win - win.mean()) ** 2).sum() * ((probe - probe.mean()) ** 2).sum()) + 1e-6
        best = max(best, float(num / den))
    return best

dup = tail_dup_score(wechat)
print(f"wechat_tail_dup_ncc={dup:.3f}")
if dup >= 0.97:
    print(f"FAIL wechat: suspicious tail duplicate ncc={dup:.3f}", file=sys.stderr)
    sys.exit(1)

print(f"crops written to {crop_dir}")
print("visual gates OK")
PY

if [[ "$fail" -ne 0 ]]; then
  echo "GOLDEN BENCH FAILED" >&2
  exit 1
fi
echo "GOLDEN BENCH PASSED"
echo "Inspect crops: $OUT_DIR/crops"
