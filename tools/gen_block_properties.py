#!/usr/bin/env python3
"""
Generates shaders/block.properties (block -> material id, read by Iris as mc_Entity.x) for
Minecraft 1.21.11. Unknown names are ignored by Iris (with a log warning), so ids for blocks of
newer/older versions do not break loading.

Material ids must match shaders/lib/materials.glsl (id = 10000 + MAT_*).
Usage: python3 tools/gen_block_properties.py
"""
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders", "block.properties")

COLORS = ["white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray",
          "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black"]
WOODS = ["oak", "spruce", "birch", "jungle", "acacia", "dark_oak", "mangrove", "cherry", "pale_oak"]
STEMS = ["crimson", "warped"]
COPPER = ["", "exposed_", "weathered_", "oxidized_"]


def wood_blocks():
    out = []
    for w in WOODS:
        log = "log"
        out += [f"{w}_planks", f"{w}_{log}", f"{w}_wood", f"stripped_{w}_{log}", f"stripped_{w}_wood",
                f"{w}_stairs", f"{w}_slab", f"{w}_fence", f"{w}_fence_gate", f"{w}_door", f"{w}_trapdoor",
                f"{w}_pressure_plate", f"{w}_button", f"{w}_sign", f"{w}_wall_sign"]
    for s in STEMS:
        out += [f"{s}_planks", f"{s}_stem", f"{s}_hyphae", f"stripped_{s}_stem", f"stripped_{s}_hyphae",
                f"{s}_stairs", f"{s}_slab", f"{s}_fence", f"{s}_fence_gate", f"{s}_door", f"{s}_trapdoor"]
    out += ["bamboo_planks", "bamboo_block", "stripped_bamboo_block", "bamboo_mosaic", "bamboo_stairs",
            "bamboo_slab", "bookshelf", "chiseled_bookshelf", "crafting_table", "barrel", "composter",
            "cartography_table", "fletching_table", "smithing_table", "loom", "lectern", "beehive", "bee_nest",
            "note_block", "jukebox", "scaffolding", "ladder"]
    return out


def stone_blocks():
    base = ["stone", "cobblestone", "mossy_cobblestone", "stone_bricks", "mossy_stone_bricks",
            "cracked_stone_bricks", "chiseled_stone_bricks", "andesite", "granite", "diorite", "tuff",
            "tuff_bricks", "chiseled_tuff", "deepslate", "cobbled_deepslate", "deepslate_bricks",
            "cracked_deepslate_bricks", "deepslate_tiles", "cracked_deepslate_tiles", "chiseled_deepslate",
            "bricks", "sandstone", "chiseled_sandstone", "cut_sandstone", "red_sandstone",
            "chiseled_red_sandstone", "cut_red_sandstone", "blackstone", "polished_blackstone_bricks",
            "cracked_polished_blackstone_bricks", "gilded_blackstone", "basalt", "smooth_basalt", "calcite",
            "dripstone_block", "pointed_dripstone", "mud_bricks", "netherrack", "nether_bricks",
            "red_nether_bricks", "cracked_nether_bricks", "end_stone", "end_stone_bricks", "bedrock",
            "furnace", "blast_furnace", "smoker", "dispenser", "dropper", "observer", "piston",
            "sticky_piston", "stonecutter", "grindstone", "terracotta", "resin_bricks", "chiseled_resin_bricks",
            "infested_stone", "infested_cobblestone", "infested_deepslate", "moss_block", "pale_moss_block",
            "sculk", "prismarine", "prismarine_bricks", "dark_prismarine", "obsidian"]
    out = list(base)
    for b in ["stone", "cobblestone", "mossy_cobblestone", "stone_brick", "mossy_stone_brick", "andesite",
              "granite", "diorite", "tuff", "tuff_brick", "cobbled_deepslate", "deepslate_brick",
              "deepslate_tile", "brick", "sandstone", "red_sandstone", "blackstone",
              "polished_blackstone_brick", "mud_brick", "nether_brick", "red_nether_brick",
              "end_stone_brick", "prismarine", "prismarine_brick", "dark_prismarine", "resin_brick"]:
        out += [f"{b}_stairs", f"{b}_slab", f"{b}_wall"]
    out += [f"{c}_terracotta" for c in COLORS]
    return out


def polished_blocks():
    out = ["polished_andesite", "polished_granite", "polished_diorite", "polished_deepslate",
           "polished_blackstone", "polished_basalt", "polished_tuff", "smooth_stone", "smooth_stone_slab",
           "quartz_block", "smooth_quartz", "chiseled_quartz_block", "quartz_pillar", "quartz_bricks",
           "quartz_stairs", "quartz_slab", "smooth_quartz_stairs", "smooth_quartz_slab", "purpur_block",
           "purpur_pillar", "purpur_stairs", "purpur_slab", "smooth_sandstone", "smooth_red_sandstone",
           "polished_andesite_stairs", "polished_andesite_slab", "polished_granite_stairs",
           "polished_granite_slab", "polished_diorite_stairs", "polished_diorite_slab",
           "polished_deepslate_stairs", "polished_deepslate_slab", "polished_blackstone_stairs",
           "polished_blackstone_slab", "polished_tuff_stairs", "polished_tuff_slab"]
    out += [f"{c}_concrete" for c in COLORS]
    out += [f"{c}_glazed_terracotta" for c in COLORS]
    return out


def metal_blocks():
    out = ["iron_block", "gold_block", "netherite_block", "raw_iron_block", "raw_gold_block",
           "raw_copper_block", "anvil", "chipped_anvil", "damaged_anvil", "iron_bars", "iron_door",
           "iron_trapdoor", "chain", "iron_chain", "cauldron", "water_cauldron", "lava_cauldron",
           "powder_snow_cauldron", "hopper", "lightning_rod", "heavy_core", "heavy_weighted_pressure_plate",
           "light_weighted_pressure_plate", "rail", "powered_rail", "detector_rail", "activator_rail",
           "bell", "copper_grate", "crafter", "vault", "trial_spawner", "spawner"]
    for p in COPPER:
        for w in ["", "waxed_"]:
            out += [f"{w}{p}copper_block" if p == "" else f"{w}{p}copper", f"{w}{p}cut_copper",
                    f"{w}{p}cut_copper_stairs", f"{w}{p}cut_copper_slab", f"{w}{p}chiseled_copper",
                    f"{w}{p}copper_grate", f"{w}{p}copper_door", f"{w}{p}copper_trapdoor",
                    f"{w}{p}copper_bulb", f"{w}{p}copper_bars", f"{w}{p}copper_chain",
                    f"{w}{p}lightning_rod"]
    return sorted(set(out))


BLOCKS = {
    1: ["short_grass", "fern", "dandelion", "poppy", "blue_orchid", "allium", "azure_bluet", "red_tulip",
        "orange_tulip", "white_tulip", "pink_tulip", "oxeye_daisy", "cornflower", "lily_of_the_valley",
        "wither_rose", "torchflower", "closed_eyeblossom", "open_eyeblossom", "oak_sapling",
        "spruce_sapling", "birch_sapling", "jungle_sapling", "acacia_sapling", "dark_oak_sapling",
        "cherry_sapling", "pale_oak_sapling", "mangrove_propagule", "dead_bush", "bush", "firefly_bush",
        "short_dry_grass", "tall_dry_grass", "sweet_berry_bush", "crimson_roots", "warped_roots",
        "nether_sprouts", "seagrass", "kelp", "kelp_plant", "sugar_cane", "azalea", "flowering_azalea",
        "small_dripleaf", "big_dripleaf", "big_dripleaf_stem", "pink_petals", "wildflowers", "cactus_flower",
        "bamboo_sapling", "hanging_roots"],
    2: [f"{p}:half=lower" for p in ["tall_grass", "large_fern", "sunflower", "lilac", "rose_bush", "peony",
                                     "pitcher_plant", "tall_seagrass"]],
    3: [f"{p}:half=upper" for p in ["tall_grass", "large_fern", "sunflower", "lilac", "rose_bush", "peony",
                                     "pitcher_plant", "tall_seagrass"]],
    4: [f"{w}_leaves" for w in WOODS] + ["azalea_leaves", "flowering_azalea_leaves"],
    5: ["vine", "weeping_vines", "weeping_vines_plant", "twisting_vines", "twisting_vines_plant",
        "cave_vines", "cave_vines_plant", "pale_hanging_moss", "glow_berries"],
    6: ["wheat", "carrots", "potatoes", "beetroots", "melon_stem", "pumpkin_stem", "attached_melon_stem",
        "attached_pumpkin_stem", "torchflower_crop", "pitcher_crop", "nether_wart"],
    8: ["water", "bubble_column"],
    9: ["lava"],
    10: ["glowstone", "sea_lantern", "shroomlight", "jack_o_lantern", "redstone_lamp:lit=true",
         "ochre_froglight", "verdant_froglight", "pearlescent_froglight", "beacon", "conduit",
         "end_gateway", "respawn_anchor:charges=4", "copper_bulb:lit=true", "exposed_copper_bulb:lit=true",
         "weathered_copper_bulb:lit=true", "oxidized_copper_bulb:lit=true", "waxed_copper_bulb:lit=true",
         "waxed_exposed_copper_bulb:lit=true", "waxed_weathered_copper_bulb:lit=true",
         "waxed_oxidized_copper_bulb:lit=true", "creaking_heart:creaking_heart_state=awake"],
    11: ["torch", "wall_torch", "soul_torch", "soul_wall_torch", "copper_torch", "copper_wall_torch",
         "redstone_torch:lit=true", "redstone_wall_torch:lit=true", "lantern", "soul_lantern",
         "copper_lantern", "exposed_copper_lantern", "weathered_copper_lantern", "oxidized_copper_lantern",
         "waxed_copper_lantern", "waxed_exposed_copper_lantern", "waxed_weathered_copper_lantern",
         "waxed_oxidized_copper_lantern", "campfire:lit=true", "soul_campfire:lit=true", "end_rod",
         "furnace:lit=true", "blast_furnace:lit=true", "smoker:lit=true", "candle:lit=true"]
        + [f"{c}_candle:lit=true" for c in COLORS],
    12: ["fire", "soul_fire"],
    13: ["ice", "frosted_ice", "packed_ice", "blue_ice"],
    14: ["glass", "glass_pane", "tinted_glass"],
    15: metal_blocks(),
    16: ["sand", "red_sand", "gravel", "suspicious_sand", "suspicious_gravel"],
    17: stone_blocks(),
    18: wood_blocks(),
    19: ["dirt", "coarse_dirt", "rooted_dirt", "mud", "packed_mud", "farmland", "dirt_path", "podzol",
         "mycelium", "clay", "soul_sand", "soul_soil", "crimson_nylium", "warped_nylium", "muddy_mangrove_roots",
         "mangrove_roots"],
    20: ["grass_block"],
    21: ["snow", "snow_block", "powder_snow"],
    22: polished_blocks(),
    23: ["diamond_block", "emerald_block", "amethyst_block", "budding_amethyst", "lapis_block",
         "redstone_block"],
    24: ["nether_portal"],
    25: ["slime_block", "honey_block"],
    26: ["magma_block"],
    27: ["glow_lichen", "sea_pickle", "amethyst_cluster", "large_amethyst_bud", "medium_amethyst_bud",
         "crying_obsidian", "sculk_catalyst", "sculk_sensor", "calibrated_sculk_sensor", "enchanting_table",
         "redstone_ore:lit=true", "deepslate_redstone_ore:lit=true"],
    28: [f"{c}_stained_glass" for c in COLORS] + [f"{c}_stained_glass_pane" for c in COLORS],
    29: [f"{c}_wool" for c in COLORS] + [f"{c}_carpet" for c in COLORS] + ["moss_carpet", "pale_moss_carpet"],
    30: [f"{o}_ore" for o in ["coal", "iron", "copper", "gold", "redstone", "emerald", "lapis", "diamond"]]
        + [f"deepslate_{o}_ore" for o in ["coal", "iron", "copper", "gold", "redstone", "emerald", "lapis",
                                           "diamond"]] + ["nether_gold_ore", "nether_quartz_ore", "ancient_debris"],
}

NAMES = {1: "small plants", 2: "tall plants (lower half)", 3: "tall plants (upper half)", 4: "leaves",
         5: "vines / hanging plants", 6: "crops", 8: "water", 9: "lava", 10: "full light sources",
         11: "torches, lanterns, lit blocks (bright texels emit)", 12: "fire", 13: "ice", 14: "glass",
         15: "metals", 16: "sand / gravel", 17: "stone family", 18: "wood", 19: "dirt family",
         20: "grass block", 21: "snow", 22: "polished / smooth", 23: "gem blocks", 24: "nether portal",
         25: "slime / honey", 26: "magma", 27: "weak glow", 28: "stained glass", 29: "wool / carpet",
         30: "ores"}


def main():
    lines = ["# REALITY ENGINE SHADERS - block material ids (generated by tools/gen_block_properties.py)",
             "# id = 10000 + MAT_* from shaders/lib/materials.glsl. Minecraft Java 1.21.11 block names.", ""]
    # A bare name must not override a state-specific entry of another id (e.g. furnace vs
    # furnace:lit=true): replace it by the complementary "lit=false" state.
    stateful = {}
    for mid, blocks in BLOCKS.items():
        for b in blocks:
            if ":lit=true" in b:
                stateful[b.split(":")[0]] = mid
    for mid in BLOCKS:
        BLOCKS[mid] = [f"{b}:lit=false" if (b in stateful and stateful[b] != mid) else b for b in BLOCKS[mid]]
    seen = set()
    for mid in sorted(BLOCKS):
        names = []
        for b in BLOCKS[mid]:
            key = b.split(":")[0] + (":" + b.split(":", 1)[1] if ":" in b else "")
            if key in seen:
                continue
            seen.add(key)
            names.append(b if b.startswith("minecraft:") else "minecraft:" + b)
        lines.append(f"# {NAMES[mid]}")
        lines.append(f"block.{10000 + mid}=" + " ".join(names))
        lines.append("")
    with open(OUT, "w", newline="\n") as fh:
        fh.write("\n".join(lines))
    print("wrote", OUT, "with", len(seen), "entries")


if __name__ == "__main__":
    main()
