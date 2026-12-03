# Propuesta para Usagi: leer cada mando por separado (multijugador local)

**Dónde publicarla:** https://codeberg.org/brettchalupa/usagi/issues/new (o como *pull request* con el parche `patches/usagi/v1.3.3/0002-input-per-gamepad.patch`, que ya incluye pruebas y documentación).
**Estado:** redactada, pendiente de publicar (desde la cuenta de Codeberg del autor de este repo). El parche está hecho, compila y pasa las pruebas de `input` y `api` de Usagi. Desde Lua, con el juego en marcha, responde bien, pero falta probarlo con mandos de verdad.

Texto propuesto (en inglés, como el resto del proyecto Usagi):

---

**Title:** Local multiplayer: read actions from one specific gamepad

**Body:**

Hi! We're making a small couch co-op platformer with Usagi and hit one wall: every connected pad fires the same actions, so two players with two pads move the same character. Today the only workaround is splitting the keyboard with `input.key_*`, which loses gamepads and remapping.

**Proposal (backwards compatible):** an optional pad number on the action queries, plus a way to list connected pads.

```lua
input.gamepads()                 --> {1, 2}   connected pads, 1-based
input.held(input.LEFT, 2)        --> only pad 2 (D-pad, left stick, face buttons)
input.pressed(input.BTN1, 1)
input.released(input.BTN2, 1)
input.held(input.LEFT)           --> unchanged: keyboard + every pad
```

With a pad number, the query uses the same bindings as today (per-pad family, so the Nintendo swap still works per pad, the player's pad remap from the pause menu, the stick deadzone and edge detection) but only from that gamepad. The keyboard doesn't count. Raw buttons and axes stay hidden, in the spirit of the current API.

**Implementation sketch** (we have a working patch against v1.3.3 if it helps):

- `src/input.rs`: the per-pad part of `action_down` / `action_pressed` / `action_released` is factored into `pad_down` / `pad_pressed` / `pad_released` (one slot). The existing functions loop over them, so behaviour is unchanged. `InputState::sample` also fills per-pad bitmasks (`[u32; MAX_GAMEPADS]` ×3) and a connected bitmask. `InputSwallow::apply` masks them too, so closing the pause menu doesn't leak a press.
- `src/session.rs`: `input.pressed/held/released` take `(u32, Option<u32>)`, and `input.gamepads()` returns the 1-based list.
- `src/api.rs`: the `_usagi_wrap` validator learns optional types (`"number?"`: missing or nil is fine, anything else must match). The tools-mode stubs accept the extra argument.
- `meta/usagi.lua` and README: the new `pad?` parameter and `input.gamepads`.
- Tests: per-pad masks are 1-based and out-of-range safe; the swallow masks them; the optional-arg validator accepts missing/nil and rejects a wrong type.

Happy to adjust naming (`input.pads()`, a `pad` table, etc.) or to open a PR.

Thanks!

---

## Mientras tanto

- Nuestro `bin/usagi` se compila con el parche: `scripts/build-usagi-patched.sh`.
- `game/controls.lua` lo detecta (`input.gamepads ~= nil`) y ofrece una fuente `"pad:N"` por mando en la pantalla de unirse.
- Con el Usagi oficial, y en los juegos exportados a otras plataformas (que usan las plantillas oficiales), varios jugadores solo pueden repartirse el teclado.
