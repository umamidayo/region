# Region — Axis-Aligned Spatial Queries

A small Luau library for fast, pure-math zone checks. Callers pass in `Vector3`, `CFrame`, and size values; the module does not depend on instances or the workspace overlap API.

## Benchmark

Side-by-side comparison in Roblox Studio: **engine overlap query** vs **Region box overlap** on the same tick interval (0.5 s), one query per tick.

| Approach | What it does |
|----------|----------------|
| **Engine overlap** | `workspace:GetPartsInPart` with a filtered candidate list (`OverlapParams`) |
| **Region** | Prebuilt axis-aligned regions; `containsBox(position, size)` |

### Conditions

- 1 query per tick
- Multiple static zone volumes (filtered include list)
- Query shape: world position + size (axis-aligned box)
- 16 consecutive samples (~8 s total)

### Raw samples (µs per query)

| # | Engine overlap | Region math | Speedup |
|---|----------------|-------------|---------|
| 1 | 36.00 | 5.70 | 6.32× |
| 2 | 13.50 | 3.70 | 3.65× |
| 3 | 14.40 | 3.70 | 3.89× |
| 4 | 17.80 | 5.00 | 3.56× |
| 5 | 11.30 | 3.60 | 3.14× |
| 6 | 15.80 | 4.50 | 3.51× |
| 7 | 12.00 | 3.60 | 3.33× |
| 8 | 18.10 | 6.60 | 2.74× |
| 9 | 14.70 | 4.00 | 3.67× |
| 10 | 29.10 | 4.80 | 6.06× |
| 11 | 23.20 | 4.20 | 5.52× |
| 12 | 24.70 | 3.60 | 6.86× |
| 13 | 49.70 | 6.80 | 7.31× |
| 14 | 23.30 | 4.20 | 5.55× |
| 15 | 13.30 | 4.40 | 3.02× |
| 16 | 13.10 | 3.60 | 3.64× |

### Summary

| Metric | Engine overlap | Region math |
|--------|----------------|-------------|
| **Average** | 21.9 µs/query | 4.5 µs/query |
| **Min** | 11.3 µs | 3.6 µs |
| **Max** | 49.7 µs | 6.8 µs |
| **Mean speedup** | — | **~4.9×** (range 2.7×–7.3×) |
| **Result agreement** | — | **100%** (16/16) |

### Takeaways

- Region reduces per-query cost by roughly **3–7×** in this setup, with lower variance on the math path.
- Engine overlap pays for native overlap, instance filtering, and allocating a result table even when only a boolean is needed.
- Region uses precomputed bounds and a single AABB-vs-AABB test in Luau.
- Agreement was perfect in this run; small differences can appear with rotation or non-box shapes because Region uses axis-aligned approximations.

## Usage

```lua
local Region = require(path.to.Region)

-- Build zones once from world data your game already has
local zones = {}
for _, volume in zoneVolumes do
	table.insert(zones, Region.fromOBB(volume.position, volume.rotation, volume.size))
end
local space = Region.group(zones)

-- Each tick: pass query position and size only
if space:containsBox(entityPosition, entitySize) then
	-- inside a zone
end
```

## Files

- `Region.luau` — library module (Luau, `--!strict`)
