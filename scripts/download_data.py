#!/usr/bin/env python3
"""Download the eight Olist CSVs used by this project into data/raw.

Primary route: the Kaggle CLI
    kaggle datasets download olistbr/brazilian-ecommerce
The `kaggle` package is listed in requirements.txt. Configure Kaggle credentials
once with `kaggle auth login` (or an API token via KAGGLE_API_TOKEN /
KAGGLE_USERNAME + KAGGLE_KEY / ~/.kaggle/kaggle.json; see
https://www.kaggle.com/docs/api). Without credentials the script falls back to
the mirror.

Fallback route: the Hugging Face mirror `bulutttt/olist-raw-data`, used
automatically when the Kaggle CLI is unavailable, unauthenticated, fails, or
does not produce files matching the canonical checksums.

Every file is content-verified against its canonical byte size and SHA-256
before use. The unused 1,000,163-row geolocation CSV (~61 MB) is neither
downloaded nor loaded by this project.

Usage:
    python scripts/download_data.py
    python scripts/download_data.py --source mirror
    python scripts/download_data.py --out-dir path/to/raw
"""
from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

KAGGLE_DATASET = "olistbr/brazilian-ecommerce"
MIRROR_BASE_URL = "https://huggingface.co/datasets/bulutttt/olist-raw-data/resolve/main"
USER_AGENT = "olist-sql-analysis/1.0"
ROOT = Path(__file__).resolve().parent.parent
DEFAULT_RAW_DIR = ROOT / "data" / "raw"

# name -> (expected bytes, sha256)
FILES: dict[str, tuple[int, str]] = {
    "olist_customers_dataset.csv": (
        9_033_957,
        "983a422239e1712ded753b3bf9ecf47dc73f144d306029dcfa99e70a226883d2",
    ),
    "olist_order_items_dataset.csv": (
        15_438_671,
        "0bc4d068c4fe38cbb01bd90e8746e3c613fe7b4baef75fab7b0e329701c3e279",
    ),
    "olist_order_payments_dataset.csv": (
        5_777_138,
        "4f713964f2815dbbaa40b9488268c55aac3627bfce5aa96cf58d1f3616de3cc0",
    ),
    "olist_order_reviews_dataset.csv": (
        14_451_670,
        "012b61c7593e34f51fa614efdf802b9c7056ce6aae5307ddb93236e7cfc797d7",
    ),
    "olist_orders_dataset.csv": (
        17_654_914,
        "8df58ef3d2d7e9944010f7beecd9b75367f5588ec6e3c91cec19ae3345ef9ecf",
    ),
    "olist_products_dataset.csv": (
        2_379_446,
        "3e6569628a17fbc75fd206ee357b59e20364b9afa90f5b6cd5b4d624c58aa9cc",
    ),
    "olist_sellers_dataset.csv": (
        174_703,
        "1f643d2b950373b85735e7794b20986f528d7a000432e7c6f9bcbb44d0846a0e",
    ),
    "product_category_name_translation.csv": (
        2_613,
        "a81f0d1f27b27e7293f761bc79e3ce8f348ee39c4b3ed3e49bde38f478586278",
    ),
}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify(path: Path, expected_size: int, expected_sha: str) -> bool:
    return path.exists() and path.stat().st_size == expected_size and sha256_file(path) == expected_sha


def download_from_kaggle(needed: list[str], raw_dir: Path) -> list[str]:
    """Fetch needed files with the Kaggle CLI; return the names verified."""
    kaggle = shutil.which("kaggle")
    if kaggle is None:
        print("[kaggle] CLI not found (install requirements.txt or use --source mirror)")
        return []

    with tempfile.TemporaryDirectory(prefix="olist-kaggle-") as tmp_name:
        tmp = Path(tmp_name)
        cmd = [
            kaggle, "datasets", "download", KAGGLE_DATASET,
            "-p", str(tmp), "--quiet",
        ]
        print(f"[kaggle] running: kaggle datasets download {KAGGLE_DATASET}")
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
        except (OSError, subprocess.SubprocessError) as exc:
            print(f"[kaggle] could not run CLI: {exc}")
            return []
        if proc.returncode != 0:
            detail = [
                line.strip()
                for line in (proc.stderr or proc.stdout or "").splitlines()
                if line.strip()
            ]
            message = " | ".join(detail[:3]) if detail else f"exit code {proc.returncode}"
            print(f"[kaggle] download failed: {message}")
            print(
                "[kaggle] configure credentials with `kaggle auth login` or an API token "
                "from https://www.kaggle.com/docs/api"
            )
            return []

        # Recent Kaggle CLI versions return one zip archive. Extract it so the
        # script works across CLI versions and any archive layout.
        for archive in tmp.rglob("*.zip"):
            try:
                with zipfile.ZipFile(archive) as zf:
                    zf.extractall(tmp / "extracted")
            except zipfile.BadZipFile:
                print(f"[kaggle] ignoring unreadable archive {archive.name}")

        found: list[str] = []
        for name in needed:
            expected_size, expected_sha = FILES[name]
            candidates = [p for p in tmp.rglob(name) if p.is_file()]
            matched = next(
                (p for p in candidates if verify(p, expected_size, expected_sha)),
                None,
            )
            if matched is None:
                if candidates:
                    print(f"[kaggle] {name} failed size/SHA-256 verification")
                continue
            target = raw_dir / name
            shutil.copy2(matched, target)
            if verify(target, expected_size, expected_sha):
                print(f"[kaggle] {name} (verified)")
                found.append(name)
        return found


def download_from_mirror(
    name: str, expected_size: int, expected_sha: str, raw_dir: Path
) -> bool:
    target = raw_dir / name
    tmp = target.with_suffix(target.suffix + ".part")
    url = f"{MIRROR_BASE_URL}/{name}"
    print(f"[mirror] {name} ({expected_size / 1_000_000:.1f} MB)")
    try:
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=180) as response, tmp.open("wb") as out:
            while chunk := response.read(1024 * 1024):
                out.write(chunk)
        if not verify(tmp, expected_size, expected_sha):
            actual_size = tmp.stat().st_size if tmp.exists() else 0
            actual_sha = sha256_file(tmp) if tmp.exists() else "n/a"
            raise RuntimeError(
                f"verification failed: size={actual_size} (expected {expected_size}), "
                f"sha256={actual_sha} (expected {expected_sha})"
            )
        tmp.replace(target)
        print(f"[mirror] {name} (verified)")
        return True
    except Exception as exc:  # network, HTTP, filesystem or checksum failure
        tmp.unlink(missing_ok=True)
        print(f"[mirror] failed for {name}: {exc}")
        return False


def ensure_data(raw_dir: Path, source: str = "auto") -> bool:
    """Ensure all eight files exist in raw_dir and pass size + SHA-256 checks.

    source:
      "auto"   - try the Kaggle CLI first, then the Hugging Face mirror
      "kaggle" - Kaggle CLI only
      "mirror" - Hugging Face mirror only
    """
    raw_dir.mkdir(parents=True, exist_ok=True)
    total_bytes = sum(size for size, _ in FILES.values())

    needed: list[str] = []
    for name, (size, sha) in FILES.items():
        if verify(raw_dir / name, size, sha):
            print(f"[skip] {name} (already verified)")
        else:
            needed.append(name)

    if not needed:
        print(f"\nAll {len(FILES)} files verified in {raw_dir} ({total_bytes:,} bytes).")
        return True

    if source in ("auto", "kaggle"):
        found = download_from_kaggle(needed, raw_dir)
        needed = [name for name in needed if name not in set(found)]

    if needed and source in ("auto", "mirror"):
        failed = [
            name
            for name in needed
            if not download_from_mirror(name, *FILES[name], raw_dir)
        ]
        if failed:
            print(
                "Could not download/verify: " + ", ".join(failed) + "\n"
                "Configure Kaggle credentials (`kaggle auth login` or "
                "https://www.kaggle.com/docs/api) or retry with `--source mirror`.",
                file=sys.stderr,
            )
            return False
        needed = []

    if needed:
        print(
            f"[kaggle] Kaggle-only download did not produce {len(needed)} verified file(s): "
            + ", ".join(needed)
            + "\nConfigure Kaggle credentials (`kaggle auth login` or "
            "https://www.kaggle.com/docs/api), or rerun without `--source kaggle` "
            "to allow the mirror fallback.",
            file=sys.stderr,
        )
        return False

    print(f"\nAll {len(FILES)} files verified in {raw_dir} ({total_bytes:,} bytes).")
    return True


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Download and verify the eight Olist CSVs used by this project."
    )
    parser.add_argument("--out-dir", default=str(DEFAULT_RAW_DIR))
    parser.add_argument(
        "--source",
        choices=("auto", "kaggle", "mirror"),
        default="auto",
        help="download route: Kaggle CLI first then mirror (auto), Kaggle only, or mirror only",
    )
    args = parser.parse_args()
    return 0 if ensure_data(Path(args.out_dir), args.source) else 1


if __name__ == "__main__":
    sys.exit(main())
