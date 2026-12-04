#!/usr/bin/env python3
"""Exportar un juego para jugarlo fuera del entorno de desarrollo: Linux
(también la Steam Deck), web, Linux ARM, Windows, macOS. Ver
docs/tecnica/exportar.md.

  tools/export.py shmup linux          # export/shmup/shmup-linux.zip
  tools/export.py shmup steamdeck web  # varios destinos a la vez
  tools/export.py game_poc all         # todos
  tools/export.py                      # pregunta el juego y los destinos (menú)
  tools/export.py shmup web --serve    # y lo sirve en la red de casa (para la consola o el móvil)
  tools/export.py shmup android --install  # APK, y lo instala en la consola conectada por USB

Antes de exportar prepara el juego: copia core/ (tools/sync-core.sh),
hornea las letras (tools/fonts.py), empaqueta sprites, elementos e
imágenes (tools/pack-sprites.py) y la música (tools/pack-music.py: los
módulos de tracker se convierten a .ogg, porque las plantillas oficiales no
los leen).

PLANTILLAS OFICIALES. `usagi export` "fusiona" el juego con el ejecutable de
Usagi de cada sistema. Para Linux, por defecto usa el propio bin/usagi; si
es el compilado con nuestros parches (scripts/build-usagi-patched.sh), pide
una glibc muy nueva y no arrancaría en la Steam Deck. Por eso este script
usa siempre las plantillas oficiales de la versión de .usagi-version: las
descarga de GitHub, comprueba su sha256 y las guarda en
~/.cache/gamefroot-clon/templates/<versión>/.

LICENCIAS. Si el juego lleva dibujos de packs que no se pueden publicar
(los de picopico256, en games/<juego>/assets/licensed/:
docs/tecnica/licencias-de-assets.md), lo avisa: el paquete vale
para jugarlo en tus aparatos, pero no para publicarlo.
"""

import argparse
import contextlib
import hashlib
import importlib.util
import functools
import http.server
import json
import re
import socket
import shutil
import subprocess
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import menu  # noqa: E402
import spritelib  # noqa: E402

TOOLS = Path(__file__).resolve().parent
REPO = "jlcampana/usagi"   # el fork: sus plantillas llevan los parches

# destino -> (--target de usagi, plantilla oficial o None si la descarga Usagi solo)
TARGETS = {
    "linux": ("linux", "linux-x86_64.tar.gz"),
    "steamdeck": ("linux", "linux-x86_64.tar.gz"),
    "linux-aarch64": ("linux-aarch64", "linux-aarch64.tar.gz"),
    "web": ("web", None),
    "windows": ("windows", "windows-x86_64.zip"),
    "macos": ("macos", "macos.tar.gz"),
    "bundle": ("bundle", None),
    "android": ("web", None),  # la exportación web dentro de una app (tools/android/)
}
ALL = ["linux", "linux-aarch64", "web", "windows", "macos", "bundle", "android"]

# Para el menú: qué es cada destino.
DESCRIPTIONS = {
    "linux": "PC con Linux (x86_64)",
    "steamdeck": "Steam Deck (el mismo de Linux, con instrucciones para Steam)",
    "linux-aarch64": "Linux ARM: Raspberry Pi, consolas portátiles con Linux",
    "web": "navegador (index.html; también para Android)",
    "windows": "Windows (sin probar: no hay PC con Windows)",
    "macos": "Mac con procesador Apple (sin probar)",
    "bundle": "paquete .usagi (se abre con usagi run)",
    "android": "app de Android (APK): consolas RG, móviles; necesita podman",
}


def usagi_version():
    return (spritelib.ROOT / ".usagi-version").read_text().strip().lstrip("v")


def load_tool(name):
    """Carga una herramienta de tools/ (con guion en el nombre) como módulo."""
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), TOOLS / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def template(asset, log=print):
    """La plantilla oficial (descargada y comprobada, en caché). Devuelve su ruta."""
    version = usagi_version()
    cache = Path.home() / ".cache/gamefroot-clon/templates" / version
    cache.mkdir(parents=True, exist_ok=True)
    name = f"usagi-{version}-{asset}"
    path = cache / name
    if path.exists():
        return path
    base = f"https://github.com/{REPO}/releases/download/v{version}/{name}"
    log(f"  descargando la plantilla oficial {name}...")
    with urllib.request.urlopen(base + ".sha256", timeout=60) as r:
        expected = r.read().decode().split()[0]
    tmp = path.with_suffix(path.suffix + ".part")
    with urllib.request.urlopen(base, timeout=300) as r, open(tmp, "wb") as f:
        shutil.copyfileobj(r, f)
    got = hashlib.sha256(tmp.read_bytes()).hexdigest()
    if got != expected:
        tmp.unlink()
        raise RuntimeError(f"la plantilla {name} no coincide con su sha256 (esperado {expected}, llegó {got})")
    tmp.rename(path)
    return path


def licensed_path(path):
    """¿Es de un pack con licencia que no se puede publicar? Lo que está en
    assets/licensed/ (en .gitignore: docs/tecnica/licencias-de-assets.md) o fuera
    del proyecto (una ruta con ~ o absoluta)."""
    return path.startswith("~") or path.startswith("/") or path.startswith("assets/licensed/")


def restricted_art():
    """Dibujos de packs con licencia que lleva el juego."""
    out = []
    for p in sorted((spritelib.GAME_DIR / "assets/anims").glob("*.json")):
        if licensed_path(json.loads(p.read_text()).get("source", "")):
            out.append(p.stem)
    for catalog, section in (("elements.json", "decor"), ("images.json", "images")):
        path = spritelib.GAME_DIR / "assets" / catalog
        if not path.exists():
            continue
        data = json.loads(path.read_text())
        licensed = {k for k, v in data.get("sources", {}).items() if licensed_path(v)}
        for name, e in data.get(section, {}).items():
            ref = e.get("image" if section == "decor" else "file", "")
            if ":" in ref and ref.split(":", 1)[0] in licensed:
                out.append(name)
    return out


def prepare(game, log=print):
    """Deja el juego listo: core/, letras, sprites, música."""
    log("Preparando el juego:")
    # sync-core.sh, del repositorio (compilado, TOOLS está dentro del ejecutable).
    subprocess.run([str(spritelib.ROOT / "tools/sync-core.sh"), "--quiet", game], check=True)
    log("  core/ copiado")
    fonts = load_tool("fonts")
    fonts.prepare(str(spritelib.ROOT / "bin/usagi"), log=lambda m: None)
    log("  letras horneadas")
    spritelib.pack_all(log=lambda m: log("  " + m) if "AVISO" in m else None)
    log("  sprites empaquetados")
    music_src = spritelib.GAME_DIR / "assets/music"
    if music_src.is_dir() and any(music_src.iterdir()):
        load_tool("pack-music").pack(log=lambda m: log(m) if "ERROR" in m else None)
        log("  música preparada (.ogg/.wav)")


def conf(key):
    """Un valor de src/usagi.conf (o None)."""
    for line in (spritelib.GAME_DIR / "src/usagi.conf").read_text().splitlines():
        k, sep, v = line.partition("=")
        if sep and k.strip() == key:
            return v.strip()
    return None


def android(game, web_zip, out_dir, log=print):
    """El APK: la versión web dentro de la app de tools/android/ (un navegador a
    pantalla completa que traduce el mando a teclas). Se compila en un
    contenedor con el SDK de Android (tools/android/Containerfile; la primera vez
    tarda unos minutos en crearlo)."""
    if not shutil.which("podman"):
        raise RuntimeError("android: hace falta podman (el APK se compila en un contenedor)")
    src = spritelib.ROOT / "tools/android"
    if subprocess.run(["podman", "image", "exists", "usagi-android-build"]).returncode != 0:
        log("  creando el contenedor con el SDK de Android (solo la primera vez, unos minutos)...")
        subprocess.run(["podman", "build", "-q", "-t", "usagi-android-build", "-f", str(src / "Containerfile"),
                        str(src)], check=True, capture_output=True)
    work = out_dir / f".{game}-android"
    shutil.rmtree(work, ignore_errors=True)
    (work / "web").mkdir(parents=True)
    with zipfile.ZipFile(web_zip) as z:
        z.extractall(work / "web")
    # El icono: el conejo de Usagi (dominio público), salvo que el juego
    # traiga el suyo en assets/icon.png.
    icon = spritelib.GAME_DIR / "assets/icon.png"
    if not icon.exists():
        icon = spritelib.ROOT / "tools/android/icon.png"
    shutil.copy(icon, work / "icon.png")
    keys = Path.home() / ".cache/usagi-core/android-keys"
    keys.mkdir(parents=True, exist_ok=True)
    app_id = re.sub(r"[^A-Za-z0-9_.]", "_", conf("game_id") or f"org.usagicore.{game}")
    env = {"APP_ID": app_id, "APP_NAME": conf("name") or game,
           # Cada exportación, una versión mayor (minutos desde 2020): así
           # Android deja instalarla encima de la anterior.
           "VERSION_CODE": str(int(time.time() - 1577836800) // 60), "VERSION_NAME": time.strftime("%Y.%m.%d")}
    cmd = ["podman", "run", "--rm", "--security-opt", "label=disable",
           "-v", f"{src}:/src:ro", "-v", f"{work / 'web'}:/web:ro", "-v", f"{work / 'icon.png'}:/icon.png:ro",
           "-v", f"{keys}:/keys", "-v", f"{work}:/out"]
    for k, v in env.items():
        cmd += ["-e", f"{k}={v}"]
    res = subprocess.run(cmd + ["usagi-android-build", "/src/build-apk.sh"], capture_output=True, text=True)
    apk = out_dir / f"{game}-android.apk"
    if res.returncode != 0 or not (work / "app.apk").exists():
        raise RuntimeError("android: " + (res.stderr or res.stdout).strip()[-600:])
    shutil.move(work / "app.apk", apk)
    shutil.rmtree(work, ignore_errors=True)
    return apk


def install_android(apk, log=print):
    """Instala el APK en el aparato conectado por USB (adb) y lo abre."""
    if not shutil.which("adb"):
        raise RuntimeError("--install: falta adb (sudo dnf install android-tools)")
    res = subprocess.run(["adb", "install", "-r", str(apk)], capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError("adb install: " + (res.stderr or res.stdout).strip()[-400:])
    log(f"  instalado en el aparato conectado ({apk.name})")


@contextlib.contextmanager
def without_engine_pause():
    """usagi.conf con pause_menu = false mientras dura (la web y el APK: el
    menú de pausa del kit sustituye al de Usagi); después, como estaba."""
    conf = spritelib.USAGI_CONF
    original = conf.read_text()
    lines = [l for l in original.splitlines() if not re.match(r"^\s*pause_menu\s*=", l)]
    conf.write_text("\n".join(lines + ["pause_menu = false"]) + "\n")
    try:
        yield
    finally:
        conf.write_text(original)


def export(game, dest, out_dir, log=print):
    target, asset = TARGETS[dest]
    if dest == "android":
        # Siempre una web nueva: antes se reutilizaba la que hubiera en export/ y
        # el APK salía con una versión vieja del juego.
        web = export(game, "web", out_dir, log=lambda m: None)
        out = android(game, web, out_dir, log)
        shown = out.relative_to(spritelib.ROOT) if out.is_relative_to(spritelib.ROOT) else out
        log(f"  {dest:14} -> {shown} ({out.stat().st_size // 1024} KB)")
        return out
    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / (f"{game}.usagi" if target == "bundle" else f"{game}-{dest}.zip")
    cmd = [str(spritelib.ROOT / "bin/usagi"), "export", str(spritelib.GAME_DIR / "src"), "--target", target,
           "-o", str(out)]
    if asset:
        cmd += ["--template-path", str(template(asset, log))]
    if dest == "web":
        # La web (y el APK, que la lleva dentro) sin el menú de pausa de Usagi:
        # su letra de serie es diminuta. Sale el del kit, con la letra y el
        # idioma del juego (core/kit/game/pause.lua).
        with without_engine_pause():
            res = subprocess.run(cmd, capture_output=True, text=True)
    else:
        res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not out.exists():
        raise RuntimeError(f"usagi export --target {target}: " + (res.stderr or res.stdout).strip()[-400:])
    shown = out.relative_to(spritelib.ROOT) if out.is_relative_to(spritelib.ROOT) else out
    log(f"  {dest:14} -> {shown} ({out.stat().st_size // 1024} KB)")
    return out


def lan_ip():
    """La IP de este ordenador en la red de casa (para abrirlo desde otro aparato)."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        try:
            s.connect(("192.168.1.1", 1))  # no envía nada: solo elige la interfaz de salida
            return s.getsockname()[0]
        except OSError:
            return "127.0.0.1"


def serve(web_zip, port):
    """Descomprime la versión web y la sirve en la red (hasta pulsar Ctrl+C).
    Abrir index.html con doble clic no funciona: el navegador no deja cargar
    el .wasm desde un archivo, hace falta un servidor."""
    folder = web_zip.with_suffix("")
    shutil.rmtree(folder, ignore_errors=True)
    with zipfile.ZipFile(web_zip) as z:
        z.extractall(folder)
    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass

    handler = functools.partial(Quiet, directory=str(folder))
    with http.server.ThreadingHTTPServer(("0.0.0.0", port), handler) as httpd:
        print("\nSirviendo la versión web (Ctrl+C para parar):")
        print(f"  en este ordenador:           http://localhost:{port}/")
        print(f"  en la consola, móvil o tele: http://{lan_ip()}:{port}/  (en la misma wifi)", flush=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print()


def main():
    parser = argparse.ArgumentParser(description="Exporta un juego (Linux/Steam Deck, web, Linux ARM, Windows, macOS).")
    parser.add_argument("game", nargs="?", help="carpeta dentro de games/ (sin nada: menú)")
    parser.add_argument("targets", nargs="*", help=f"destinos: {', '.join(TARGETS)} o all (sin nada: menú)")
    parser.add_argument("--out", help="carpeta donde dejar los paquetes (por defecto export/<juego>/)")
    parser.add_argument("--serve", action="store_true", help="después, sirve la versión web en la red de casa")
    parser.add_argument("--install", action="store_true",
                        help="después, instala el APK en el aparato conectado por USB (adb)")
    parser.add_argument("--port", type=int, default=8000, help="puerto de --serve (por defecto 8000)")
    parser.add_argument("--no-prepare", action="store_true", help="no prepara el juego (ya está preparado)")
    args = parser.parse_args()
    asked = not args.game or not args.targets
    try:
        game = spritelib.use_game(menu.pick_game(args.game))
    except ValueError as e:
        sys.exit(f"Error: {e}")
    if not args.targets:
        if not menu.interactive():
            sys.exit(f"Error: indica los destinos ({', '.join(TARGETS)}, all)")
        args.targets = menu.choose_many(f"¿Para dónde exportas games/{game}?", list(DESCRIPTIONS.items()))
    targets = ALL if "all" in args.targets else args.targets
    if args.serve and "web" not in targets:
        targets.append("web")
    if args.install and "android" not in targets:
        targets.append("android")
    if asked:
        print(f"\nLa próxima vez, directamente: tools/export.py {game} {' '.join(targets)}\n")
    for t in targets:
        if t not in TARGETS:
            sys.exit(f"Error: destino desconocido {t} (los hay: {', '.join(TARGETS)}, all)")
    if not (spritelib.ROOT / "bin/usagi").exists():
        sys.exit("Falta bin/usagi: ejecuta scripts/install-usagi.sh")
    try:
        if not args.no_prepare:
            prepare(game)
        print(f"Exportando games/{game}:")
        out_dir = Path(args.out).resolve() if args.out else spritelib.ROOT / "export" / game
        made = {t: export(game, t, out_dir) for t in targets}
        if args.install:
            install_android(made["android"])
    except (RuntimeError, subprocess.CalledProcessError, OSError) as e:
        sys.exit(f"Error: {e}")
    art = restricted_art()
    if art:
        print(f"\nAVISO: este juego lleva dibujos de packs con licencia ({', '.join(art[:4])}"
              f"{'...' if len(art) > 4 else ''}). Puedes jugarlo en tus aparatos, pero NO lo publiques: en la "
              "versión web, sobre todo, cualquiera podría sacar las imágenes. Ver docs/tecnica/licencias-de-assets.md.")
    third = sorted(p.name for p in (spritelib.GAME_DIR / "assets/thirdparty").glob("*") if p.is_dir())
    if third:
        print(f"\nRecursos de otros ({', '.join(third)}): se pueden publicar, pero si su licencia pide "
              "atribución, que estén en los créditos del juego (docs/tecnica/licencias-de-assets.md).")
    if "steamdeck" in targets:
        print("\nSteam Deck: copia el zip, descomprímelo y añade el ejecutable a Steam como juego que no es de "
              "Steam (docs/tecnica/exportar.md).")
    if args.serve:
        serve(made["web"], args.port)


if __name__ == "__main__":
    main()
