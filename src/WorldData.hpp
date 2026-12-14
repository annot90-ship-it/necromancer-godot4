#pragma once

#include "Common.hpp"
#include <string>
#include <unordered_map>
#include <vector>

namespace necro {

constexpr float SAFE_ZONE_RADIUS = 22.0f;
constexpr float BOSS_ZONE_MIN_RADIUS = 2672.0f;
constexpr float BOSS_ZONE_MAX_RADIUS = 2896.0f;
constexpr float ISLAND_SHORE_RADIUS = 2916.0f;
constexpr float ARENA_RADIUS = 2896.0f;
constexpr int MAX_ARMY = 18;
constexpr int TERRAIN_SEGMENTS = 144;

struct LakeSpec {
    std::string name;
    int zone = 1;
    float cx = 0.0f;
    float cz = 0.0f;
    float rx = 40.0f;
    float rz = 40.0f;
    float rot = 0.0f;
    float water_y = 0.35f;
    float depth = 2.2f;
    bool swamp = false;
};

struct LakeEval {
    float d_norm = 99.0f;
    float water_y = -999.0f;
    float depth = 0.0f;
    bool swamp = false;
};

struct ZoneSpec {
    int level = 1;
    int min_mob_level = 1;
    int max_mob_level = 5;
    std::string type_id;
    std::string biome_name;
    std::string name;
    std::string boss_title;
    float base_hp = 80.0f;
    float damage = 10.0f;
    float speed = 4.4f;
    float attack_range = 2.0f;
    float attack_cooldown = 1.25f;
    bool is_ranged = false;
    irr::video::SColor accent;
    float min_radius = 28.0f;
    float max_radius = 268.0f;
    int miniboss_count = 8;
    int mob_count = 180;
    std::vector<std::string> normal_variants;
    std::string boss_variant;
};

struct MonsterDef {
    std::string id;
    std::string path;
    std::string label;
    float height = 1.6f;
    float hover = 0.0f;
    irr::video::SColor color;
};

struct TierSpec {
    std::string id;
    std::string label;
    float hp_mult = 1.0f;
    float dmg_mult = 1.0f;
    float scale_mult = 1.0f;
    int xp = 18;
    irr::video::SColor color;
};

struct NatureSpec {
    std::string id;
    std::string path;
    float height = 1.5f;
    float sink = 0.04f;
    irr::video::SColor trunk_col;
    irr::video::SColor foliage_col;
};

struct ZoneRadiusInfo {
    int level = 0;
    std::string name;
    bool in_safe = false;
};

struct TalentDef {
    std::string id;
    std::string branch; // "army", "magic", "blood"
    int row = 0;
    int col = 0;
    std::string name;
    std::string desc;
    std::string per_rank;
    int max_rank = 1;
    int min_level = 1;
    std::string req_id;
    int req_rank = 0;
};

struct QuestObjectiveDef {
    std::string kind = "kill"; // "kill" or "collect"
    std::vector<std::string> target_variants; // enemy variant_id(s), or "any_boss"
    int min_zone = 1;
    int max_zone = 7;
    int required_count = 1;
    float drop_chance = 1.0f; // used when kind == "collect"
    std::string label;
};

struct QuestDef {
    std::string id;
    int order_idx = 0;
    int min_level = 1;
    int max_level = 5;
    int target_zone = 1;
    std::string title;
    std::string summary;
    std::string instructions;
    std::vector<QuestObjectiveDef> objectives;
    int reward_xp = 200;
    int reward_gold = 50;
    std::string reward_rarity; // optional: "uncommon", "rare", "epic", "legendary"
    int reward_item_level = 1;
};

class WorldData {
public:
    static const std::vector<float>& get_terrain_ring_radii();
    static const std::vector<LakeSpec>& get_lakes();

    static float get_cardinal_road_factor(float theta, float half_width_rad);
    static float get_mountain_trail_factor(float r, float theta);
    static float get_canyon_factor(float r, float theta);
    static float get_boss_arena_factor(float x, float z);

    static LakeEval get_lake_eval(float x, float z);
    static float get_water_level_at(float x, float z);
    static float get_height_at(float x, float z);
    static float get_mesh_ground_height(float x, float z);
    static float get_terrain_height(float x, float z);
    static irr::core::vector3df get_terrain_normal_at(float x, float z);
    static float ground_height_at(float x, float z);
    static irr::video::SColor get_biome_color(float r, float x, float z, float y, float slope_steepness = 0.0f);

    static const std::vector<ZoneSpec>& get_zone_specs();
    static const std::unordered_map<std::string, MonsterDef>& get_monster_defs();
    static const std::unordered_map<std::string, TierSpec>& get_tier_specs();
    static const std::unordered_map<std::string, NatureSpec>& get_nature_specs();
    static ZoneRadiusInfo get_zone_info_by_radius(float r);
    static const std::vector<TalentDef>& get_talent_defs();
    static const std::vector<QuestDef>& get_quest_defs();

private:
    static float base_ground_height(float x, float z, float r, float theta);
};

} // namespace necro
