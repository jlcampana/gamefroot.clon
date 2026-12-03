#version 100

precision mediump float;

varying vec2 fragTexCoord;
varying vec4 fragColor;
uniform sampler2D texture0;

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
uniform vec4 u_ui0;
uniform vec4 u_ui1;
uniform vec4 u_ui2;
uniform vec4 u_ui3;
uniform vec4 u_ui4;
uniform vec4 u_ui5;
uniform vec4 u_ui6;
uniform vec4 u_ui7;
uniform vec4 u_light0;
uniform vec3 u_color0;
uniform vec4 u_spot0;
uniform vec4 u_light1;
uniform vec3 u_color1;
uniform vec4 u_spot1;
uniform vec4 u_light2;
uniform vec3 u_color2;
uniform vec4 u_spot2;
uniform vec4 u_light3;
uniform vec3 u_color3;
uniform vec4 u_spot3;
uniform vec4 u_light4;
uniform vec3 u_color4;
uniform vec4 u_spot4;
uniform vec4 u_light5;
uniform vec3 u_color5;
uniform vec4 u_spot5;
uniform vec4 u_light6;
uniform vec3 u_color6;
uniform vec4 u_spot6;
uniform vec4 u_light7;
uniform vec3 u_color7;
uniform vec4 u_spot7;
uniform vec4 u_light8;
uniform vec3 u_color8;
uniform vec4 u_spot8;
uniform vec4 u_light9;
uniform vec3 u_color9;
uniform vec4 u_spot9;
uniform vec4 u_light10;
uniform vec3 u_color10;
uniform vec4 u_spot10;
uniform vec4 u_light11;
uniform vec3 u_color11;
uniform vec4 u_spot11;
uniform vec4 u_light12;
uniform vec3 u_color12;
uniform vec4 u_spot12;
uniform vec4 u_light13;
uniform vec3 u_color13;
uniform vec4 u_spot13;
uniform vec4 u_light14;
uniform vec3 u_color14;
uniform vec4 u_spot14;
uniform vec4 u_light15;
uniform vec3 u_color15;
uniform vec4 u_spot15;

vec3 light(vec4 L, vec3 C, vec4 S, vec2 p) {
    if (L.z <= 0.0) return vec3(0.0);
    vec2 d = p - L.xy;
    float dist = length(d);
    if (dist >= L.z) return vec3(0.0);
    float k = 1.0 - dist / L.z;
    float fall = k * k;
    if (S.z > -1.5 && dist > 0.5) {
        float c = dot(d / dist, S.xy);
        float inner = mix(S.z, 1.0, S.w);
        fall *= smoothstep(S.z, max(inner, S.z + 0.0001), c);
    }
    return C * L.w * fall;
}

bool in_rect(vec2 p, vec4 r) {
    return r.z > 0.0 && p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w;
}

void main() {
    vec4 base = texture2D(texture0, fragTexCoord);
    vec2 p = vec2(fragTexCoord.x, 1.0 - fragTexCoord.y) * u_resolution;
    if (in_rect(p, u_ui0) || in_rect(p, u_ui1) || in_rect(p, u_ui2) || in_rect(p, u_ui3) || in_rect(p, u_ui4) || in_rect(p, u_ui5) || in_rect(p, u_ui6) || in_rect(p, u_ui7)) {
        gl_FragColor = base;
        return;
    }
    vec3 l = u_ambient.rgb * u_ambient.a;
    l += light(u_light0, u_color0, u_spot0, p);
    l += light(u_light1, u_color1, u_spot1, p);
    l += light(u_light2, u_color2, u_spot2, p);
    l += light(u_light3, u_color3, u_spot3, p);
    l += light(u_light4, u_color4, u_spot4, p);
    l += light(u_light5, u_color5, u_spot5, p);
    l += light(u_light6, u_color6, u_spot6, p);
    l += light(u_light7, u_color7, u_spot7, p);
    l += light(u_light8, u_color8, u_spot8, p);
    l += light(u_light9, u_color9, u_spot9, p);
    l += light(u_light10, u_color10, u_spot10, p);
    l += light(u_light11, u_color11, u_spot11, p);
    l += light(u_light12, u_color12, u_spot12, p);
    l += light(u_light13, u_color13, u_spot13, p);
    l += light(u_light14, u_color14, u_spot14, p);
    l += light(u_light15, u_color15, u_spot15, p);
    gl_FragColor = vec4(base.rgb * min(l, vec3(1.0)), base.a);
}
