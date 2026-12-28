#!/usr/bin/env python3
"""Writes data/waves/test_arena.tres from the WAVES table below.

Edit the table, then run:  python3 tools/gen_waves.py
(This overwrites the .tres, so make wave changes here rather than in the inspector.)
Each group: (enemy id, count, formation, delay in seconds).
Formations: SC = scattered, CL = cluster, ED = around the arena edge.
"""
import os

SC, CL, ED = 0, 1, 2

WAVES = [
    # title,               tier, groups,                                                                     rocks, storms
    ("Gunboats",           1, [("gunboat", 3, SC, 0)],                                                          0, 0),
    ("First swarm",        1, [("gunboat", 2, SC, 0), ("drone", 5, CL, 1.5)],                                   0, 0),
    ("Debris field",       1, [("gunboat", 4, SC, 0)],                                                          5, 0),
    ("Pincer",             1, [("gunboat", 2, ED, 0), ("gunboat", 2, ED, 3.0), ("drone", 4, CL, 5.0)],         0, 0),
    ("Shields up",         2, [("shield_frigate", 1, SC, 0), ("gunboat", 2, SC, 0.5)],                          0, 0),
    ("Minefield",          2, [("mine_layer", 1, ED, 0), ("gunboat", 3, SC, 2.0)],                              0, 0),
    ("Hooked",             2, [("tether_ship", 2, ED, 0), ("gunboat", 2, SC, 1.0), ("drone", 5, CL, 3.0)],      0, 0),
    ("Swarm and shield",   2, [("shield_frigate", 1, SC, 0), ("drone", 6, CL, 0.5), ("drone", 5, CL, 6.0)],     0, 0),
    ("Rocks and hooks",    2, [("tether_ship", 1, ED, 0), ("gunboat", 3, SC, 1.0)],                             4, 0),
    ("Heavy metal",        3, [("heavy_cruiser", 1, SC, 0), ("drone", 6, CL, 2.0)],                             3, 0),
    ("Storm front",        3, [("gunboat", 3, SC, 0), ("tether_ship", 1, ED, 1.0), ("mine_layer", 1, ED, 3.0)], 0, 1),
    ("Bowling alley",      3, [("mine_layer", 2, ED, 0), ("drone", 6, CL, 2.0), ("gunboat", 2, SC, 4.0)],      4, 0),
    ("Phalanx",            3, [("shield_frigate", 2, ED, 0), ("gunboat", 3, SC, 1.0), ("tether_ship", 1, ED, 4.0), ("mine_layer", 1, ED, 6.0)], 0, 0),
    ("Dreadnought escort", 3, [("heavy_cruiser", 1, SC, 0), ("shield_frigate", 2, ED, 1.0), ("drone", 8, CL, 3.0)], 2, 1),
]
LOOP_FROM = 9           # endless test mode: after the last wave, repeat from this index (0-based)
LOOP_COUNT_BONUS = 0.25 # +25% enemies per group, per loop

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main() -> None:
    ids = sorted({g[0] for _, _, gs, _, _ in WAVES for g in gs})
    for e in ids:
        assert os.path.exists(os.path.join(ROOT, "data", "enemies", f"{e}.tres")), f"missing enemy data: {e}"
    ext = [
        '[ext_resource type="Script" path="res://scripts/data/wave_set.gd" id="1_set"]',
        '[ext_resource type="Script" path="res://scripts/data/wave_data.gd" id="2_wave"]',
        '[ext_resource type="Script" path="res://scripts/data/spawn_group.gd" id="3_group"]',
    ]
    eid = {}
    for i, e in enumerate(ids):
        eid[e] = f"e{i}_{e}"
        ext.append(f'[ext_resource type="Resource" path="res://data/enemies/{e}.tres" id="{eid[e]}"]')
    subs, wave_ids = [], []
    for wi, (title, tier, groups, rocks, storms) in enumerate(WAVES):
        gids = []
        for gi, (e, n, f, d) in enumerate(groups):
            gid = f"g{wi}_{gi}"
            gids.append(gid)
            subs.append(f'[sub_resource type="Resource" id="{gid}"]\nscript = ExtResource("3_group")\n'
                        f'enemy = ExtResource("{eid[e]}")\ncount = {n}\nformation = {f}\ndelay = {float(d)}\n')
        wid = f"w{wi}"
        wave_ids.append(wid)
        arr = ", ".join(f'SubResource("{g}")' for g in gids)
        subs.append(f'[sub_resource type="Resource" id="{wid}"]\nscript = ExtResource("2_wave")\ntitle = "{title}"\ntier = {tier}\n'
                    f'groups = Array[ExtResource("3_group")]([{arr}])\nrocks = {rocks}\nstorms = {storms}\n')
    out = [f'[gd_resource type="Resource" script_class="WaveSet" load_steps={len(ext) + len(subs) + 1} format=3]', ""]
    out += ext + [""] + subs
    arr = ", ".join(f'SubResource("{w}")' for w in wave_ids)
    out += ["[resource]", 'script = ExtResource("1_set")', f'waves = Array[ExtResource("2_wave")]([{arr}])',
            f"loop_from = {LOOP_FROM}", f"loop_count_bonus = {LOOP_COUNT_BONUS}", ""]
    path = os.path.join(ROOT, "data", "waves", "test_arena.tres")
    with open(path, "w") as fh:
        fh.write("\n".join(out))
    print(f"wrote {path}: {len(WAVES)} waves")


if __name__ == "__main__":
    main()
