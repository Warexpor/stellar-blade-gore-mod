#!/usr/bin/env bash
# The mod's Lua against a made-up game (fake.lua, eve.lua): the shipped scripts, unchanged, copied into a scratch
# game folder; each scenario (sim_*.lua) prints PASS or FAIL lines and leaves the mod's log in the folder.
#   test/run.sh [scenario...]   scenarios: default list in SEL below (every sim_*.lua must be included)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/../StellarBladeGore/Scripts
bash "$HERE/../check_scripts.sh"
OUT=${TMPDIR:-/tmp}/sbgore-sim
SEL=("$@"); [[ ${#SEL[@]} -eq 0 ]] && SEL=(newobj_fallback sword_return fall regrow struggle struggle_air waist f6 after after_nomontage reload reload_head sanity keys rebind hairpairs lemi outfit photo photo_hold capsule fold crawl push animdeath odds lowarm frame cap_fallback swing_perf hook_perf cape bosses grab grab_cut corpse voiceas customrag piece piece_create_fail neutral camera camera_key_off quitdeath f7cloth asyncload cutscene_hair custom_head stages stages_off followup followup_off campreload charcache clothscan nosplits nosplits_blade enemy_torso customrag_missing stains menu_layout revival_screen smash smash_area smash_hits rock blast smash_pose smash_lifecycle smash_stress smash_effects scheduler_reentry enemy_tracker smash_material smash_key smash_voice smash_struggle split lid_cadence spin_cadence revive_cadence cutlist ragdoll_probe perf_probe death_face script_preflight gore_native gore_copies hit_classification hits_after split_plane split_break split_cut outfit_animation body_blood death_hud death_slowmo after_geometry settings_manager tachy_geometry tables_fight after_ai death_evidence nothing_left crawl_away struggle_handoff death_fluid uncut_pool angel_keep cap_geometry cut_stretch down_queue enemy_far enemy_mute fling_cap force_grabs grab_death grab_pound hold_down juggernaut_finisher lowarm_copy_off manual_slowmo nosink_cache nun_hair pause_detect revive_late settle slowmo_pp spawner struggle_selection swing_dash swing_history swing_slowmo sword_throw collision_retry consistency knockdown smash_rig unload_release camp_cloth boss_reattach anim_off_respawn)
fail=0
if [[ $# -eq 0 ]]; then
  for f in "$HERE"/sim_*.lua; do
    name=${f##*/sim_}; name=${name%.lua}
    [[ $name == proc_gore ]] && continue
    if [[ " ${SEL[*]} " != *" $name "* ]]; then
      echo "unlisted scenario in ue4ss/test/: $name" >&2
      fail=1
    fi
  done
fi
LUA_TEST_PATH=$HERE
[[ ${MSYSTEM:-} ]] && LUA_TEST_PATH=$(cygpath -m "$HERE")
for s in "${SEL[@]}"; do
  # The scenario becomes a scratch directory which is removed below.
  if [[ ! $s =~ ^[a-zA-Z0-9_]+$ ]]; then
    echo "invalid scenario name: $s" >&2
    fail=1
    continue
  fi
  d=$OUT/$s
  rm -rf "$d"; mkdir -p "$d/ue4ss/Mods/StellarBladeGore"
  cp -r "$SRC" "$d/ue4ss/Mods/StellarBladeGore/Scripts"
  rm -f "$d/ue4ss/Mods/StellarBladeGore/Scripts/settings.lua"
  status=0
  r=$(cd "$d" && LUA_PATH="$LUA_TEST_PATH/?.lua;;" lua5.4 "$HERE/sim_$s.lua" 2>&1) || status=$?
  echo "$r" | sed "s/^/$s: /"
  if (( status != 0 )) || ! grep -q '^PASS$' <<< "$r" || grep -qE '^FAIL($|[[:space:]:])' <<< "$r"; then
    echo "$s: scenario failed (exit $status)"
    fail=1
  fi
  echo "$s: log $d/ue4ss/Mods/StellarBladeGore/stellarbladegore.log"
done
exit $fail
