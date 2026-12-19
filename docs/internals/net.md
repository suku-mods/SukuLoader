# Online messages

How `loader/net.gd` works (game 4.7.1). To try it on one PC, see
`tools/second-copy.sh`.

- **Transport.** The game's online play uses the default SceneMultiplayer
  (ENet on LAN, a MultiplayerPeerExtension over Steam) and its own RPCs.
  It never uses `send_bytes()` / `peer_packet`, so the loader sends raw
  packets: `"SUKU"`, a protocol byte (1), then `var_to_bytes([type, ...])`,
  on channel 3 (the game uses it only for room chat). Games without the
  loader drop them.
- **Peers.** The host is peer 1. On Steam a guest only reaches the host, so
  a guest's message goes to the host, which delivers it and forwards it to
  the other targets. Peer ids are only meaningful within one room.
- **Hello.** On every `GameNetwork.lobby_changed`, a guest whose connection
  is new, or whose online mods changed, sends `hello {loader, mods: {id:
  version}}` to the host. The host keeps a table (itself included, peers no
  longer connected removed) and sends it to every guest.
- **Online mods.** Mods with an item kind (`register_item`) or a message
  handler (`net_on_message`). Others need not match.
- **The check.** In the room (3 s after a table change, so new players can
  say hello), each game compares the table with its own online mods in both
  directions and shows a notice if anything differs. When a race loads, the
  host compares the human racers (`GameNetwork.field_roster`, `human`,
  `peer`), turns on only the mods everyone has at the same version, and
  sends `state {mod: on}` plus the problems to the guests. `net_mod_ready()`
  reads that. A racer without the loader counts as having no mods.
- **The notice** is built with the game's menu helpers
  (`res://ui/menu_base.gd`: `build_base`, `panel`, `_label`, `art_button`),
  like the game's compatibility notice, on a CanvasLayer at 90.
- **Karts.** `kart_index()` is the index in the race's `karts`, the same on
  every game (the game's own `GameNetwork.kart_index()`). `kart_peer()` is
  the kart's `peer_id` meta (bots have none: 1). On guests the own kart is
  `locally_owned_motion`; on the host a guest's kart is `owner_motion` and
  follows that guest's poses, so only the guest can move it.
