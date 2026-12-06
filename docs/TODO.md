# To do

## 0.8.0 in-game smoke test

Before tagging 0.8.0 for release, verify these in a real Steam session and check `stellarbladegore.log` for zero errors:

1. **Core deaths and recovery:** Die to a sharp hit (limb, head, waist, and vertical split with `No Vertical Splits` toggled off), a blunt smash, and a laser trap. Confirm clean cuts/stumps, blood pools, death struggle/crawl handoff from animated falls, death camera + photo mode open/close collision restore, and clean respawn without leftover cloth/collision distortion.
2. **Camp rest & low-HP arm:** Enable `Lose Arm at Low HP`, lose an arm, rest at a camp, and confirm the arm returns cleanly once Eve walks again (and persists/restores cleanly across a level reload).
3. **F3 menu & translations:** Open F3 (both with cuts on and cuts off), test **Apply Balanced Cut Preset**, switch through `zh`, `ja`, `ko`, and `ru` to verify every row renders without English fallback or clipping, and confirm `Reset to settings.lua` works.
4. **Enemy gore & bosses:** Kill generic humanoid enemies (near and far) and check enemy corpse follow-up swings (cuts + blood bursts). If using Sandbox Bosses (`dev = true`), spawn and kill a boss and verify clean death + cleanup.
5. **Known outfit checks:** Verify Bayonetta cloth suspension/restore and CH_M_NA_05 centered waist seam in game.

## Open reports needing logs or dumps

- **Post-cut / Blood and Dirt + Ultra Violence crashes:** Earlier user reports had no crash stack or `UE4SS.log` dump. Keep `lowArm.settledCopy` and `stains` opt-in; collect `UE4SS.log`, `stellarbladegore.log`, and a crash dump if reproduced.
- **Native cutter edge cases:** Steeply leaned limb cuts (25–45 deg) and a handful of outfit waist seams (`CH_P_EVE_14`, `CH_P_EVE_08`, `CH_P_EVE_09_V02`) remain long-term geometry work. Re-run `native/sbslice/test/real/sweep/sweep.sh` if modifying `sbslice.c` geometry.
- **NPC vertical splits & head/hair vertical splits:** Intentionally not enabled; enemy splits require an enemy-safe clone/cleanup path and head/hair splits need lid + hair-mesh support.
