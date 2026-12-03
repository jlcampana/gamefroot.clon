# Compila las herramientas de Python de usagi-core en Windows: lo mismo que
# scripts/build-tools.sh (un solo ejecutable con Python, Pillow y Tk dentro),
# con un .cmd por herramienta en lugar de enlaces.
#
#   powershell -ExecutionPolicy Bypass -File scripts\build-tools.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build-tools.ps1 -Clean
#
# Necesita Python 3 de python.org (trae Tkinter). SIN PROBAR todavía en
# Windows: si falla, avisa (docs/tecnica/herramientas.md, "Herramientas compiladas").
param([switch]$Clean)
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Venv = Join-Path $Root "build\tools-venv"
$Out = Join-Path $Root "bin\tools"
$Tools = "level-editor", "character-editor", "anim-editor", "world-editor", "cutscene-editor",
         "pack-sprites", "pack-music", "fonts", "gen-tiles", "gen-ships", "gen-music", "gen-sfx", "sfx-editor", "export", "new-game", "launcher"

if ($Clean) {
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Venv, (Join-Path $Root "build\pyinstaller"), $Out
  Write-Host "Borrados build\tools-venv, build\pyinstaller y bin\tools\"
  exit 0
}

python -c "import tkinter" 2>$null
if ($LASTEXITCODE -ne 0) { throw "Falta Python con Tkinter: instala Python 3 desde python.org" }

$Py = Join-Path $Venv "Scripts\python.exe"
if (-not (Test-Path $Py)) {
  Write-Host "Creando el entorno de compilación en build\tools-venv..."
  python -m venv $Venv
}
& $Py -m pip install -q --upgrade pip
& $Py -m pip install -q pyinstaller pillow

$Data = @()
Get-ChildItem (Join-Path $Root "tools\*.py") | ForEach-Object { $Data += "--add-data"; $Data += "$($_.FullName);tools" }

Write-Host "Compilando bin\tools\usagi-tools.exe..."
& $Py -m PyInstaller --noconfirm --clean --onefile --log-level WARN --name usagi-tools `
  --distpath $Out --workpath (Join-Path $Root "build\pyinstaller") --specpath (Join-Path $Root "build\pyinstaller") `
  --paths (Join-Path $Root "tools") --collect-submodules PIL @Data (Join-Path $Root "tools\usagi_tools.py")
if ($LASTEXITCODE -ne 0) { throw "PyInstaller falló" }

foreach ($t in $Tools) {
  Set-Content -Path (Join-Path $Out "$t.cmd") -Value "@`"%~dp0usagi-tools.exe`" $t %*" -Encoding ascii
}
Write-Host "Hecho: bin\tools\usagi-tools.exe y un .cmd por herramienta ($($Tools -join ', '))"
