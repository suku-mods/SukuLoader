# Online play

How it works:

- The **host** runs the race: items, hits, bots, laps and places. Guests
  get the results 20 times a second plus events.
- **Each guest moves its own kart** and sends its position to the host.
- A game with mods can join a game without them: the version check doesn't
  see mods.
- Two ways to connect: Steam lobbies, and LAN (direct IP, port 24567).

What that means for mods:

- Changes to race logic only matter on the host; on a guest
  (`race.network_replica` true) the race manager does nothing. A new item
  kind on the host is held by guests that may not have the mod.
- Moving another player's kart is not possible from the host: that guest's
  game owns it.
- **Your own messages:** `multiplayer.send_bytes(bytes, peer, mode, channel)`
  and the `multiplayer.peer_packet` signal. The game doesn't use them, so
  players without your mod get nothing they react to. Start each packet with
  your mod's own marker and version; send only to peers that answered a
  hello; use channels 0–3; on Steam, guests can only reach the host, so the
  host's mod forwards. The loader does all of this for you:
  [`loader.net_send`](../api.md#online).
- **Testing online on one PC** may work over LAN: one copy hosts, the other
  joins `127.0.0.1` (untested; both copies share saves and the log).
