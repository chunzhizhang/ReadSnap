#!/usr/bin/env python3
"""Run OSS-style scroll stitchers on ReadSnap golden videos (no OpenCV required).

Algorithms:
1) screenshot-splicing column-sampling MAD (baotlake)
2) numpy phase-correlation dy (hypr-longshot style)
"""
from __future__ import annotations

import os
import subprocess
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent / "splicing_pkg"))
from core import calc_overlaps, splice  # noqa: E402

OUT = Path("/tmp/stitch_oss/out")
OUT.mkdir(parents=True, exist_ok=True)

VIDEOS = {
    "wechat": Path("/Users/chunzhizhang/Downloads/ScreenRecording_12-03-2026 19-15-53_1.MP4"),
    "nahan": Path("/Users/chunzhizhang/Downloads/ScreenRecording_12-03-2026 18-38-07_1.MP4"),
    "notes": Path("/Users/chunzhizhang/Downloads/ScreenRecording_12-01-2026 22-59-36_1.MP4"),
}


def ffprobe_wh(path: Path) -> tuple[int, int, float]:
    cmd = [
        "ffprobe", "-v", "error",
        "-select_streams", "v:0",
        "-show_entries", "stream=width,height,r_frame_rate",
        "-of", "csv=p=0",
        str(path),
    ]
    line = subprocess.check_output(cmd, text=True).strip().split("\n")[0]
    w, h, rate = line.split(",")
    if "/" in rate:
        a, b = rate.split("/")
        fps = float(a) / float(b) if float(b) else 30.0
    else:
        fps = float(rate or 30)
    return int(w), int(h), fps


def load_video_yuv_planes(path: Path, fps_sample: float = 8.0) -> np.ndarray:
    """Return frames as (N, 3, H, W) uint8 Y/Cb/Cr via ffmpeg rawvideo yuv444p."""
    w, h, src_fps = ffprobe_wh(path)
    # sample by fps filter
    cmd = [
        "ffmpeg", "-hide_banner", "-loglevel", "error",
        "-i", str(path),
        "-vf", f"fps={fps_sample}",
        "-f", "rawvideo", "-pix_fmt", "yuv444p",
        "pipe:1",
    ]
    buf = subprocess.check_output(cmd)
    frame_bytes = w * h * 3
    n = len(buf) // frame_bytes
    arr = np.frombuffer(buf[: n * frame_bytes], dtype=np.uint8).reshape(n, 3, h, w)
    print(f"  frames={n} size={w}x{h} sample_fps={fps_sample} src_fps={src_fps:.2f}")
    return arr


def ycbcr_to_rgb(frame3: np.ndarray) -> np.ndarray:
    """frame3: (3,H,W) YCbCr -> (H,W,3) RGB uint8"""
    y = frame3[0].astype(np.float32)
    cb = frame3[1].astype(np.float32) - 128.0
    cr = frame3[2].astype(np.float32) - 128.0
    r = np.clip(y + 1.402 * cr, 0, 255)
    g = np.clip(y - 0.344136 * cb - 0.714136 * cr, 0, 255)
    b = np.clip(y + 1.772 * cb, 0, 255)
    return np.dstack([r, g, b]).astype(np.uint8)


def save_rgb(path: Path, rgb: np.ndarray) -> None:
    Image.fromarray(rgb, "RGB").save(path)


def run_column_splicing(name: str, video: np.ndarray, crop_ratio=0.12) -> Path:
    h = video.shape[2]
    crop_top = int(h * crop_ratio)
    crop_bottom = int(h * crop_ratio)
    expect = int(h * 0.28)
    min_overlap = int(h * 0.18)
    t0 = time.time()
    results = calc_overlaps(
        video, crop_top, crop_bottom, expect,
        approx_diff=8.0,  # Y channel 0-255 scale (upstream used ~1 for normalized-ish)
        min_overlap=min_overlap,
        verbose=False,
    )
    # Upstream avg was on 0-255 Y; approx_diff=1 was very tight. Use 8–12.
    panorama = splice(video, results, crop_top, crop_bottom, seam_width=0)
    # Convert YCbCr panorama to RGB for viewing
    # panorama stored as YCbCr stacked channels in dstack order
    rgb = Image.fromarray(panorama, mode="YCbCr").convert("RGB")
    out = OUT / f"{name}_oss_cols.png"
    rgb.save(out)
    print(f"  [cols] {out.name} {rgb.size[0]}x{rgb.size[1]} in {time.time()-t0:.2f}s offsets={len(results)}")
    return out


def phase_correlate(a: np.ndarray, b: np.ndarray) -> tuple[float, float]:
    """Return (dy, response). Positive dy => content moved up (new content at bottom)."""
    a = a.astype(np.float64)
    b = b.astype(np.float64)
    a = a - a.mean()
    b = b - b.mean()
    # Hanning window
    wy = np.hanning(a.shape[0])[:, None]
    wx = np.hanning(a.shape[1])[None, :]
    win = wy * wx
    fa = np.fft.fft2(a * win)
    fb = np.fft.fft2(b * win)
    cross = fa * np.conj(fb)
    cross /= np.abs(cross) + 1e-12
    corr = np.fft.ifft2(cross).real
    # peak
    peak_y, peak_x = np.unravel_index(np.argmax(corr), corr.shape)
    # response ~ peak / mean side lobe
    peak = corr[peak_y, peak_x]
    corr2 = corr.copy()
    corr2[peak_y, peak_x] = 0
    side = np.abs(corr2).mean() + 1e-12
    response = float(peak / side)
    # shift with wrap
    h, w = a.shape
    dy = peak_y if peak_y <= h // 2 else peak_y - h
    # In phaseCorrelate(prev, curr): peak location is shift of curr relative to prev
    # For scrolling down, content moves up in frame => negative shift of image content
    # We want positive = new content at bottom = -dy_raw if using prev->curr like OpenCV
    return float(-dy), response


def detect_sticky(grays: list[np.ndarray], thresh: float = 2.0) -> tuple[int, int]:
    h = grays[0].shape[0]
    if len(grays) < 2:
        return 0, h
    accum = np.zeros(h, dtype=np.float64)
    for a, b in zip(grays[:-1], grays[1:]):
        accum += np.abs(a.astype(np.int16) - b.astype(np.int16)).mean(axis=1)
    accum /= len(grays) - 1
    top = 0
    while top < h and accum[top] < thresh:
        top += 1
    bot = h
    while bot > top and accum[bot - 1] < thresh:
        bot -= 1
    if bot - top < h * 0.3:
        return 0, h
    return top, bot


def run_phase_stitch(name: str, video: np.ndarray) -> Path:
    """hypr-longshot-like phase correlate stitch on Y plane."""
    t0 = time.time()
    n = video.shape[0]
    rgbs = [ycbcr_to_rgb(video[i]) for i in range(n)]
    grays = [video[i][0].astype(np.float32) for i in range(n)]
    h, w = grays[0].shape
    sticky_top, sticky_bot = detect_sticky(grays[: min(8, n)])
    active_h = sticky_bot - sticky_top
    cx0, cx1 = int(w * 0.2), int(w * 0.8)
    print(f"  [phase] sticky=[{sticky_top},{sticky_bot}) active={active_h}")

    slices = [rgbs[0][:sticky_bot]]
    prev = grays[0]
    prev_a = prev[sticky_top:sticky_bot, cx0:cx1]
    aging = 0
    stitches = 0
    for i in range(1, n):
        curr = grays[i]
        curr_a = curr[sticky_top:sticky_bot, cx0:cx1]
        dy, resp = phase_correlate(prev_a, curr_a)
        if abs(dy) < 1.0 or dy < 4 or resp < 3.0:
            aging += 1
            if aging > 25:
                prev, prev_a, aging = curr, curr_a, 0
            continue
        dy_int = int(round(dy))
        if dy_int >= active_h:
            prev, prev_a, aging = curr, curr_a, 0
            continue
        new = rgbs[i][sticky_bot - dy_int : sticky_bot]
        if new.shape[0] > 0:
            slices.append(new)
            stitches += 1
            if len(slices) >= 48:
                slices = [np.vstack(slices)]
        prev, prev_a, aging = curr, curr_a, 0

    out_img = np.vstack(slices)
    out = OUT / f"{name}_oss_phase.png"
    save_rgb(out, out_img)
    print(f"  [phase] {out.name} {out_img.shape[1]}x{out_img.shape[0]} in {time.time()-t0:.2f}s stitches={stitches}")
    return out


def main():
    names = sys.argv[1:] or list(VIDEOS.keys())
    for name in names:
        path = VIDEOS[name]
        print(f"\n=== {name} ===")
        if not path.exists():
            print("missing", path)
            continue
        video = load_video_yuv_planes(path, fps_sample=6.0)
        # Subsample further if too many frames for speed
        if video.shape[0] > 80:
            idx = np.linspace(0, video.shape[0] - 1, 60, dtype=int)
            video = video[idx]
            print(f"  subsampled to {video.shape[0]} frames")
        try:
            run_column_splicing(name, video)
        except Exception as e:
            print("  [cols] FAIL", e)
        try:
            run_phase_stitch(name, video)
        except Exception as e:
            print("  [phase] FAIL", e)


if __name__ == "__main__":
    main()
