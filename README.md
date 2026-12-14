Directed pollution flow for the Air Scrubbing mod.

> **Tip:** If you notice periodic micro-freezes on a very large map, open the map settings and raise "Scrubber Rescan Interval" or set it to 0. The rescan is only needed for some higher quality scrubbers.

**Requires:** Air Scrubbing (atan-air-scrubbing)

## What it does

With this add-on, an air scrubber no longer only cleans the chunk it stands in. Working scrubbers also pull pollution towards themselves: every second, polluted chunks within the scrubber's radius push their pollution one chunk closer to the scrubber. Chunks closer to the scrubber move more pollution than distant ones, so a cloud drifts towards the scrubber and gets cleaned there.

- Only scrubbers that are working count. Scrubbers without power or disabled by circuit/script do nothing.
- Several scrubbers in the same chunk count as one.
- The mod only moves pollution, it does not create or remove any. The scrubbers themselves still do the cleaning.
- Processing is spread over 60 ticks, so it stays light even with hundreds of scrubbers.

## Map settings

- **Scrubber Radius (Chunks)** - range of the effect, 2 to 12 chunks (default 6).
- **Scrubber Rescan Interval (seconds)** - how often the whole map is rescanned for scrubbers that were not detected when built, which can happen with some higher quality scrubbers (default 60). Each rescan can cause a short freeze on very large maps. Set to 0 to turn it off if you do not use quality scrubbers.
- **Show Debug Overlay** - shows ACTIVE / INACTIVE markers above scrubbers and the area they cover.

## Controls

- **CTRL + SHIFT + R** (rebindable) or `/nas-rebuild` - rescan the map for scrubbers manually (admins only in multiplayer).
- `/nas-inspect` - hover over an entity to print its name, quality and whether it is registered.

## Known limitations

- Higher quality scrubbers may be picked up with a delay of up to the rescan interval.
- Only one scrubber per chunk is counted.
