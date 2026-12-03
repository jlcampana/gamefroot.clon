#!/usr/bin/env python3
"""Genera el shader de iluminación de core/ (core/shaders/core_lighting.fs y
core_lighting_es.fs). Ver docs/tecnica/iluminacion.md.

Usagi no admite arrays de uniforms, así que cada luz tiene los suyos
(u_light0..N, u_color0..N, u_spot0..N) y el bucle está DESENROLLADO: por eso
se genera. Si cambias MAX_LIGHTS, cámbialo también en core/lighting.lua
(Lighting.MAX) y vuelve a ejecutar este script.

  scripts/gen-lighting-shader.py
"""

from pathlib import Path

MAX_LIGHTS = 16
# Zonas del interfaz que no se oscurecen (marcador, minimapa, avisos...). Si
# lo cambias, cámbialo también en core/lighting.lua (Lighting.MAX_UI).
MAX_UI = 8
ROOT = Path(__file__).resolve().parent.parent

BODY = """
// Iluminación de los niveles (core/lighting.lua). GENERADO por
// scripts/gen-lighting-shader.py: no lo edites a mano.
//
//   color = color * min(1, ambiente + suma de luces)
//   luz   = color_luz * intensidad * (1 - d/r)^2 * cono
//
// u_light<i> = (x, y, radio, intensidad) en píxeles del juego (ya restada
// la cámara); u_color<i> = color (0..1); u_spot<i> = (dir_x, dir_y,
// coseno de media apertura, suavidad); cos = -2 => luz puntual (sin cono).
// u_ui<i> = (x, y, w, h): zonas del interfaz que no se oscurecen (el
// marcador, el minimapa, los avisos...: las apunta Lighting.ui).

uniform vec2 u_resolution;
uniform vec4 u_ambient;   // rgb y fuerza
{ui_uniforms}
{uniforms}

vec3 light(vec4 L, vec3 C, vec4 S, vec2 p) {{
    if (L.z <= 0.0) return vec3(0.0);
    vec2 d = p - L.xy;
    float dist = length(d);
    if (dist >= L.z) return vec3(0.0);
    float k = 1.0 - dist / L.z;
    float fall = k * k;
    if (S.z > -1.5 && dist > 0.5) {{
        float c = dot(d / dist, S.xy);
        float inner = mix(S.z, 1.0, S.w);
        fall *= smoothstep(S.z, max(inner, S.z + 0.0001), c);
    }}
    return C * L.w * fall;
}}

bool in_rect(vec2 p, vec4 r) {{
    return r.z > 0.0 && p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w;
}}
"""

MAIN = """
void main() {{
    vec4 base = {sample}(texture0, fragTexCoord);
    vec2 p = vec2(fragTexCoord.x, {flip}) * u_resolution;
    if ({ui_test}) {{
        {out} = base;
        return;
    }}
    vec3 l = u_ambient.rgb * u_ambient.a;
{calls}
    {out} = vec4(base.rgb * min(l, vec3(1.0)), base.a);
}}
"""


def generate(es):
    uniforms = "\n".join(f"uniform vec4 u_light{i};\nuniform vec3 u_color{i};\nuniform vec4 u_spot{i};"
                         for i in range(MAX_LIGHTS))
    calls = "\n".join(f"    l += light(u_light{i}, u_color{i}, u_spot{i}, p);" for i in range(MAX_LIGHTS))
    if es:
        head = "#version 100\n\nprecision mediump float;\n\nvarying vec2 fragTexCoord;\nvarying vec4 fragColor;\n" \
               "uniform sampler2D texture0;\n"
        sample, out = "texture2D", "gl_FragColor"
    else:
        head = "#version 330\n\nin vec2 fragTexCoord;\nin vec4 fragColor;\nuniform sampler2D texture0;\n" \
               "out vec4 finalColor;\n"
        sample, out = "texture", "finalColor"
    # La textura del juego llega con el eje Y invertido (raylib): la y de
    # pantalla es 1 - fragTexCoord.y.
    ui_uniforms = "\n".join(f"uniform vec4 u_ui{i};" for i in range(MAX_UI))
    ui_test = " || ".join(f"in_rect(p, u_ui{i})" for i in range(MAX_UI))
    return head + BODY.format(uniforms=uniforms, ui_uniforms=ui_uniforms) + \
        MAIN.format(sample=sample, out=out, calls=calls, ui_test=ui_test, flip="1.0 - fragTexCoord.y")


def main():
    out = ROOT / "core/shaders"
    out.mkdir(parents=True, exist_ok=True)
    (out / "core_lighting.fs").write_text(generate(False))
    (out / "core_lighting_es.fs").write_text(generate(True))
    print("core/shaders/core_lighting.fs y core_lighting_es.fs")


if __name__ == "__main__":
    main()
