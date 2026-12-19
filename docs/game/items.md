# Items

### Kinds

Items are numbers (`ItemDB.Kind`, in `res://items/item_db.gd`):

| # | Item | # | Item |
|---|---|---|---|
| 1 | P point (boost) | 11 | Maid's watch (slows everyone else) |
| 2 | Triple P point | 12 | Mimi-go (missile at the leader) |
| 3 | Wolf trap (placed) | 13 | Tengu shield (blocks one hit) |
| 4 | Frozen frog (straight, bouncing shot) | 14 | Frog hat (placed, slows) |
| 5 | Double frozen frog | 16 | Tengu fan (jump and boost) |
| 6 | Hakurei ofuda (homing shot) | 17 | Witch's broom (aimed dash) |
| 7 | Potion (invincible and fast) | 18 | Eagle spirit (Animal Realm hits only) |
| 8 | Miracle mallet (hits up to 2 racers ahead) | 19 | Otter spirit (Animal Realm hits only) |
| 9 | Exploding doll (placed bomb) | 20 | UFO ride |
| 10 | Yukari's gap (portal forward) | 0 | none |

The internal names follow another kart game (`MUSHROOM`, `GREEN_SHELL`,
`STAR`, `LIGHTNING`...), so read the table above, not the names. 15 is
unused. The in-game names and icons are in `ItemDB` (`NAMES`,
`icon_of(kind)`).

### How a kart gets an item

1. The kart drives through a box with no item: `roulette_timer` is set to
   0.85 s and `item_inventory_changed` fires.
2. When the timer ends, the game draws an item for the kart's **place at
   that moment**: each place band has its own weights, multiplied by the
   custom rules' weights, minus items on a global cooldown (Watch 15 s,
   Mallet 5 s). Then `held_item` is set and `item_inventory_changed` fires
   again, right away, before the HUD shows anything.
3. The item key sets `item_input`, the race manager uses the item, and
   `item_inventory_changed` fires once more.

### Changing the draw

- **Weights for one race:** `race._item_weights` is a Dictionary of
  multipliers keyed by `str(kind)` (private, untested). The game's weight
  tables are constants and can't be edited at runtime.
- **Replacing the drawn item:** in an `item_inventory_changed`
  handler, when `roulette_timer` has just reached 0, set `held_item` and
  `item_count` to something else. If you replace an item with a global
  cooldown, also undo that cooldown, or nobody gets a Watch for 15 s.
  [`loader.register_item`](../api.md#item-kinds) does all of this for you.

### New item kinds

Use [`loader.register_item`](../api.md#item-kinds): it does everything
below for you.

What it takes, for the curious: the game ignores kinds it doesn't know. It
won't use them, the HUD shows no icon, and a kart holding one **can never
pick up another box**. So something must use the item (watch the player's
item key, `kart.controller.action_name("kart_item")`, and make bots press
it), clear it afterwards (`held_item = 0`, `item_count = 0`,
`armed_item = 0`, then `race.item_inventory_changed.emit(kart)`), and draw
an icon over the HUD slot. The loader does all three.

### Hits

`race.on_projectile_hit(target, kind, owner)` hits a kart the way the game's
items do: shields and sakura blocks, the stun time for that kind, a short
immunity afterwards, the `attack_landed` signal and sounds. Hitting
with `target.spin_out()` alone skips all of that.

`race.try_block_attack(target, attacker, kind)` lets a shield take the hit:
it returns true (and uses the shield) when one did.

### Effects

`race._spawn_item_effect(name, kart)`, with names such as `"explosion"`,
`"impact"`, `"stars"`, `"lightning"` (private). The pool behind it is
`race.item_effects.spawn(name, position, follow)`.
