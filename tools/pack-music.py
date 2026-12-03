#!/usr/bin/env python3
"""Prepara la música del juego a partir de módulos de tracker.

Lee games/<juego>/assets/music/ (los originales: .mod, .xm, .s3m, .it,
.mptm... o ya .ogg/.mp3/.wav) y deja en games/<juego>/src/music/ lo que
carga Usagi:

  - por defecto, todo convertido a .ogg con ffmpeg + libopenmpt: funciona con
    el Usagi oficial y en cualquier exportación (Windows, macOS, web);
  - con --native, los .xm y .mod se copian tal cual (más pequeños). Solo los
    reproduce Usagi compilado con el parche de usagi-core
    (scripts/build-usagi-patched.sh), y en exportaciones a otras plataformas
    NO sonarían: ver docs/tecnica/herramientas.md, "Usagi con parches".

Solo convierte lo que ha cambiado. Los .ogg/.mp3/.wav del origen se copian.
Licencias de la música: lee el fichero de licencias de assets
(docs/tecnica/licencias-de-assets.md).

Uso:
  tools/pack-music.py [--game game_poc] [--native] [--quality 5]

Dependencias: ffmpeg con libopenmpt (scripts/install-deps.sh pack-music)
"""

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import menu  # noqa: E402
import spritelib  # noqa: E402  (solo para elegir el juego)

TRACKER_EXTS = {".mod", ".xm", ".s3m", ".it", ".mptm", ".669", ".mtm", ".stm", ".med", ".okt", ".far", ".ult"}
NATIVE_EXTS = {".xm", ".mod"}        # los que lee Usagi con el parche
COPY_EXTS = {".ogg", ".mp3", ".wav"}  # los que lee cualquier Usagi


def ffmpeg_has_libopenmpt():
    try:
        out = subprocess.run(["ffmpeg", "-hide_banner", "-demuxers"], capture_output=True, text=True).stdout
    except FileNotFoundError:
        return False
    return "libopenmpt" in out


def up_to_date(src, dst):
    return dst.exists() and dst.stat().st_mtime >= src.stat().st_mtime


def pack(native=False, quality=5, log=print):
    """Prepara la música del juego activo (spritelib.use_game). Devuelve
    (actualizadas, sin cambios). RuntimeError si no se puede."""
    src_dir = spritelib.GAME_DIR / "assets/music"
    out_dir = spritelib.GAME_DIR / "src/music"
    if not src_dir.is_dir():
        raise RuntimeError(f"No hay games/{spritelib.GAME}/assets/music/ (pon ahí los módulos originales).")
    out_dir.mkdir(parents=True, exist_ok=True)

    files = sorted(p for p in src_dir.iterdir() if p.is_file() and p.suffix.lower() in TRACKER_EXTS | COPY_EXTS)
    needs_ffmpeg = any(p.suffix.lower() in TRACKER_EXTS and not (native and p.suffix.lower() in NATIVE_EXTS)
                       for p in files)
    if needs_ffmpeg and not ffmpeg_has_libopenmpt():
        raise RuntimeError("Hace falta ffmpeg con libopenmpt para convertir módulos: scripts/install-deps.sh pack-music")

    done = skipped = 0
    for src in files:
        ext = src.suffix.lower()
        if ext in COPY_EXTS or (native and ext in NATIVE_EXTS):
            dst = out_dir / src.name
            # Si había una versión convertida de otro modo, se quita (Usagi no
            # sabría cuál de las dos usar).
            for other in out_dir.glob(src.stem + ".*"):
                if other != dst:
                    other.unlink()
            if up_to_date(src, dst):
                skipped += 1
                continue
            shutil.copy2(src, dst)
            log(f"  copiado     {src.name}")
        else:
            dst = out_dir / (src.stem + ".ogg")
            for other in out_dir.glob(src.stem + ".*"):
                if other != dst:
                    other.unlink()
            if up_to_date(src, dst):
                skipped += 1
                continue
            # libopenmpt para al final de la canción: una pasada, que music.loop repite.
            cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(src),
                   "-c:a", "libvorbis", "-q:a", str(quality), str(dst)]
            result = subprocess.run(cmd, capture_output=True, text=True)
            if result.returncode != 0:
                log(f"  ERROR       {src.name}: {result.stderr.strip()}")
                continue
            log(f"  convertido  {src.name} -> {dst.name}")
        done += 1
    return done, skipped


def main():
    parser = argparse.ArgumentParser(description="Convierte la música de tracker para Usagi.")
    parser.add_argument("--game", help="carpeta dentro de games/")
    parser.add_argument("--native", action="store_true", help="copiar .xm/.mod sin convertir (Usagi con parche)")
    parser.add_argument("--quality", type=int, default=5, help="calidad Vorbis 0-10 (por defecto 5)")
    args = parser.parse_args()
    try:
        game = spritelib.use_game(menu.pick_game(args.game))
        done, skipped = pack(args.native, args.quality)
    except (ValueError, RuntimeError) as e:
        sys.exit(f"Error: {e}")
    out_dir = spritelib.GAME_DIR / "src/music"
    print(f"Música de games/{game}: {done} actualizadas, {skipped} sin cambios -> {out_dir.relative_to(spritelib.ROOT)}/")


if __name__ == "__main__":
    main()
