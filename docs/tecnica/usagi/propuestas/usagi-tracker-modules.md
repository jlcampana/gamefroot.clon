# Propuesta para Usagi: módulos de tracker (.xm / .mod) como música

**Dónde publicarla:** https://codeberg.org/brettchalupa/usagi/issues/new (el desarrollo de Usagi está en Codeberg; GitHub es un espejo).
**Estado:** redactada, pendiente de publicar (desde la cuenta de Codeberg del autor de este repo).

Texto propuesto (en inglés, como el resto del proyecto Usagi):

---

**Title:** Support tracker modules (.xm / .mod) as music

**Body:**

Hi! First of all, thanks for Usagi, it's a joy to use.

Tracker modules (`.xm` from FastTracker 2, `.mod` from ProTracker) are a great fit for Usagi's retro, rapid-prototyping spirit: they're tiny, loop naturally, and are still widely made with tools like MilkyTracker, OpenMPT or Furnace.

It looks like the building blocks are already there:

- Music is loaded with raylib's `LoadMusicStreamFromMemory`, passing the file extension as the type tag (`src/assets.rs`, `src/vfs.rs`).
- raylib's `raudio` supports `.xm` (jar_xm) and `.mod` (jar_mod) in `LoadMusicStreamFromMemory`.
- In `sola-raylib-sys` 6.3.1, `raylib/src/config.h` enables `SUPPORT_FILEFORMAT_XM` and `SUPPORT_FILEFORMAT_MOD` by default, and `build.rs` doesn't override them (it doesn't use `CUSTOMIZE_BUILD`).

So it seems the only thing missing is accepting the extensions in `MUSIC_EXTS` (`src/vfs.rs`):

```rust
pub(crate) const MUSIC_EXTS: &[&str] = &["ogg", "mp3", "wav", "flac", "xm", "mod"];
```

…plus mentioning them in the docs (README "music" section). Looping should work with the existing `music.loop`. Raylib's tracker players respect the module's loop behaviour.

I haven't built Usagi with this change myself, so I may be missing something (for example, how `bundle.rs` / the web build handle these files). Happy to test a build if that helps.

Side note, unverified at runtime: in the same `config.h`, `SUPPORT_FILEFORMAT_FLAC` defaults to `0` ("Disabled by default"), and I couldn't find where Usagi's build enables it, while the docs list `.flac` as a supported music format. It might be worth double-checking that FLAC music actually loads.

Thanks!

---

## Mientras tanto

Lo que hacemos aquí no depende de que la acepten: los módulos se convierten a `.ogg` al empaquetar (ver `docs/tecnica/plan.md`, sección "Música con trackers"). Si Usagi acaba soportándolos, basta con copiarlos tal cual a `src/music/`.
