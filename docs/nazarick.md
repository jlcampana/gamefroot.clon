# El servidor en nazarick

Cómo dejar gamefroot.clon siempre encendido en un ordenador de casa (nazarick, Ubuntu), para hacer juegos desde otro ordenador con el navegador. Las decisiones detrás están en [decisiones.md](decisiones.md).

## 1. Instalar (una vez)

En nazarick:

```sh
sudo apt install git curl python3 python3-pil build-essential podman
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh     # Rust
git clone https://github.com/jlcampana/gamefroot.clon.git ~/gamefroot.clon
cd ~/gamefroot.clon
scripts/install-usagi.sh            # el motor (del fork, con parches)
scripts/install-servicio.sh         # pregunta la contraseña y deja el servicio en marcha
sudo loginctl enable-linger $USER   # que arranque al encender, sin iniciar sesión
```

`podman` solo hace falta para exportar a Android.

## 2. Entrar

Desde cualquier ordenador de casa: `http://nazarick:7878`. El navegador pide usuario y contraseña: el usuario da igual, la contraseña es la del paso anterior (se guarda en `~/.config/gamefroot-clon/password`).

- **▶ Probar** juega el nivel en el navegador (el modo "en ventana" abriría la ventana en nazarick, no sirve desde otro ordenador).
- **Exportar…** deja descargar el juego para Windows, Linux, Android o web.

Desde fuera de casa, mejor no abrir el puerto en el router: usa una VPN (Tailscale, WireGuard).

## 3. Copia de seguridad en GitHub

En el editor, **☁ Copia**:

1. Con la cuenta de GitHub de quien hace los juegos, crea un repositorio **vacío** (sin README), por ejemplo `mis-juegos` (puede ser privado).
2. Crea un token: GitHub → Settings → Developer settings → Personal access tokens → *Fine-grained tokens* → *Generate new token*. En *Repository access*, solo ese repositorio. En *Permissions* → *Repository permissions*, **Contents: Read and write**. Ponle caducidad (un año, por ejemplo) y apúntate cuándo renovarlo.
3. En el diálogo: el repositorio (`https://github.com/<usuario>/mis-juegos`), el usuario, el token, un nombre y un correo para los commits; marca **Activar la copia** y **Guardar**. **Copiar ahora** hace la primera subida.

A partir de ahí, cada vez que se guarda un nivel se hace un commit en `games/` y se sube en segundo plano. El botón ☁ se pone verde si va bien y rojo si falla (al pasar el ratón por encima dice por qué).

El token se guarda solo en nazarick (`~/.config/gamefroot-clon/backup.json`, permisos 600). El editor nunca lo devuelve al navegador ni se escribe en el repositorio.

## Mantenimiento

```sh
systemctl --user status gamefroot        # ¿está en marcha?
journalctl --user -u gamefroot -f        # lo que va diciendo
cd ~/gamefroot.clon && git pull && scripts/install-servicio.sh   # actualizar (recompila y reinicia)
```

Los proyectos están en `~/gamefroot.clon/games/` (un repositorio git: `git log` enseña el historial de cambios).
