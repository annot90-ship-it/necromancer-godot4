#pragma once

#include "AudioSystem.hpp"
#include "Common.hpp"
#include "LootSystem.hpp"
#include "ModelLoader.hpp"
#include "WorldData.hpp"

#include <array>
#include <cstdint>
#include <deque>
#include <string>
#include <unordered_map>
#include <vector>

namespace necro {

struct ChatLogEntry {
    std::string text;
    std::string category; // "system", "combat", "loot"
};

struct KeyBindings {
    irr::EKEY_CODE move_forward = irr::KEY_KEY_W;
    irr::EKEY_CODE move_back = irr::KEY_KEY_S;
    irr::EKEY_CODE move_left = irr::KEY_KEY_A;
    irr::EKEY_CODE move_right = irr::KEY_KEY_D;
    irr::EKEY_CODE jump = irr::KEY_SPACE;
    irr::EKEY_CODE sprint = irr::KEY_SHIFT;
    irr::EKEY_CODE char_win = irr::KEY_KEY_C;
    irr::EKEY_CODE bags_win = irr::KEY_KEY_B;
    irr::EKEY_CODE talents_win = irr::KEY_KEY_N;
    irr::EKEY_CODE map_win = irr::KEY_KEY_M;
    irr::EKEY_CODE shop_win = irr::KEY_KEY_P;
    irr::EKEY_CODE spellbook_win = irr::KEY_KEY_K;
    irr::EKEY_CODE quests_win = irr::KEY_KEY_L;
    irr::EKEY_CODE loot_key = irr::KEY_KEY_G;
    irr::EKEY_CODE target_cycle = irr::KEY_TAB;
    std::array<irr::EKEY_CODE, 22> bar_keys = {
        irr::KEY_KEY_Q, irr::KEY_KEY_E, irr::KEY_KEY_R, irr::KEY_KEY_F, irr::KEY_KEY_5,
        irr::KEY_KEY_6, irr::KEY_KEY_7, irr::KEY_KEY_8, irr::KEY_KEY_9, irr::KEY_KEY_0,
        irr::KEY_KEY_T,
        irr::KEY_KEY_1, irr::KEY_KEY_2, irr::KEY_KEY_3, irr::KEY_KEY_4, irr::KEY_KEY_Z,
        irr::KEY_KEY_X, irr::KEY_KEY_V, irr::KEY_F1, irr::KEY_F2, irr::KEY_F3,
        irr::KEY_F4
    };
};

struct MinionUnit {
    int id = 0;
    std::string unit_type = "minion";
    irr::core::vector3df pos{0, 0, 0};
    irr::core::vector3df vel{0, 0, 0};
    float model_yaw = 0.0f;
    float max_hp = 155.0f;
    float hp = 155.0f;
    float damage = 22.0f;
    float base_max_hp = 155.0f;
    float base_damage = 22.0f;
    float attack_range = 2.1f;
    float attack_interval = 1.25f;
    float move_speed = 7.6f;
    float run_speed = 11.8f;
    float attack_cooldown = 0.0f;
    float action_lock_timer = 0.0f;
    float windup_timer = 0.0f;
    float ai_timer = 0.0f;
    float clip_hold_timer = 0.0f;
    int pending_target_idx = -1;
    int cached_target_idx = -1;
    float form_local_x = 0.0f;
    float form_local_z = -2.5f;

    irr::scene::ISceneNode* root = nullptr;
    irr::scene::IAnimatedMeshSceneNode* anim_node = nullptr;
    irr::scene::IMeshSceneNode* ring_node = nullptr;
    std::string cur_clip;
    float base_scale = 1.0f;
    float base_y = 0.0f;
    float anim_phase = 0.0f;
    float crit_chance = 0.0f;
    float lifesteal_ratio = 0.0f;
};

struct EnemyUnit {
    int id = 0;
    std::string enemy_name = "Монстр";
    std::string variant_id = "bunny";
    int zone_level = 1;
    int mob_level = 1;
    std::string tier = "medium";
    int xp_reward = 30;
    float max_hp = 80.0f;
    float hp = 80.0f;
    float damage = 10.0f;
    float base_max_hp = 80.0f;
    float base_damage = 10.0f;
    float move_speed = 4.4f;
    float attack_range = 2.0f;
    float attack_interval = 1.3f;
    bool is_ranged = false;
    bool is_boss = false;
    bool is_miniboss = false;
    bool is_patrol = false;
    float target_height = 1.5f;
    float hover_offset = 0.0f;
    irr::video::SColor fallback_color;
    irr::video::SColor tier_color;
    float tier_scale = 1.0f;

    irr::core::vector3df pos{0, 0, 0};
    irr::core::vector3df home_pos{0, 0, 0};
    irr::core::vector3df patrol_anchor{0, 0, 0};
    irr::core::vector3df vel{0, 0, 0};
    float patrol_phase = 0.0f;
    float patrol_wait_timer = 0.0f;
    bool dead = false;
    double respawn_at_sec = 0.0;
    double corpse_visible_until_sec = 0.0;
    float death_elapsed = 0.0f;
    float attack_cooldown = 0.0f;
    float slow_timer = 0.0f;
    float curse_timer = 0.0f;
    float curse_vuln = 0.0f;
    float curse_weaken = 0.0f;
    float root_timer = 0.0f;
    float hit_flash_timer = 0.0f;
    float attack_anim_timer = 0.0f;
    float player_aggro_timer = 0.0f;
    float player_threat_memory_timer = 0.0f; // Remembers that this enemy recently targeted the Necromancer.
    float ai_timer = 0.0f;
    int cached_target_kind = 0; // 0=none, 1=player, 2=minion
    int cached_target_minion = -1;
    bool is_culled = true;
    bool visual_built = false;
    float model_yaw = 0.0f;
    float model_base_y = 0.0f;
    float anim_phase = 0.0f;

    irr::scene::ISceneNode* root = nullptr;
    irr::scene::IAnimatedMeshSceneNode* anim_node = nullptr;
    irr::scene::IMeshSceneNode* ring_node = nullptr;
    irr::scene::IMeshSceneNode* crown_node = nullptr;
    std::string cur_clip;
};

struct LootPickupEntity {
    int id = 0;
    irr::core::vector3df pos{0, 0, 0};
    int gold_amount = 0;
    std::vector<Item> items;
    float age = 0.0f;
    float lifetime = 90.0f;
    bool collected = false;
    irr::video::SColor color;
    std::string label;
    irr::scene::ISceneNode* root = nullptr;
    irr::scene::IMeshSceneNode* bob_node = nullptr;
    irr::scene::IMeshSceneNode* beam_node = nullptr;
};

struct ProjectileVfx {
    irr::scene::ISceneNode* node = nullptr;
    irr::core::vector3df start_pos{0, 0, 0};
    irr::core::vector3df end_pos{0, 0, 0};
    float elapsed = 0.0f;
    float duration = 0.3f;
    int kind = 0; // 0=blue_skull, 1=minion_proj, 2=enemy_orb
    int target_enemy_idx = -1;
    int target_minion_idx = -1;
    bool target_is_player = false;
    float damage = 0.0f;
    bool is_crit = false;
};

struct FloatingCombatText {
    irr::core::vector3df world_pos{0, 0, 0};
    float drift_x = 0.0f;
    std::string text;
    irr::video::SColor color;
    float age = 0.0f;
    float duration = 1.05f;
    bool is_crit = false;
};

struct PulseRingVfx {
    irr::scene::IMeshSceneNode* node = nullptr;
    float elapsed = 0.0f;
    float duration = 0.48f;
    float max_radius = 2.0f;
    irr::video::SColor base_col;
};

struct NaturePlacement {
    std::string asset_id;
    int zone = 1;
    float x = 0.0f;
    float y = 0.0f;
    float z = 0.0f;
    float rot_y_deg = 0.0f;
    float scale = 1.0f;
    float cull_dist_sq = 2700.0f;
    irr::scene::IMeshSceneNode* node = nullptr;
};

struct CylinderCollider {
    float x = 0.0f;
    float z = 0.0f;
    float radius = 0.75f;
};

struct MinimapBlip {
    int kind = 0; // 0=ally, 1=enemy, 2=miniboss, 3=boss, 4=quest_npc, 5=quest_target, 6=angler_npc
    std::string tier;
    float x = 0.0f;
    float z = 0.0f;
};

enum class FishingPhase {
    Idle = 0,
    Casting = 1,
    Waiting = 2,
    Biting = 3,
    Reeling = 4
};

enum class MinionCommandMode {
    FocusTarget = 0,
    AutoAggro = 1,
    DefendNecromancer = 2,
    FollowOnly = 3
};

struct ActiveQuestState {
    std::string quest_id;
    std::vector<int> progress;
    bool ready_to_turn_in = false;
};

struct PlayerStatsSummary {
    int intellect = 10;
    int stamina = 12;
    float spell_power = 46.0f;
    int armor = 0;
    int crit_pct = 5;
    int max_minions_bonus = 0;
    int attack_damage = 10;
};

struct ActiveBuffDisplay {
    std::string id;
    std::string name;
    std::string desc;
    float remaining_sec = 0.0f;
    float max_sec = 60.0f;
    irr::video::SColor accent;
};

struct SquadCaps {
    int tank = 0;
    int crossbow = 0;
    int mage = 0;
    int minion = 1;
    int total = 1;
};

struct ModelAdjustment {
    float scale = 1.0f;
    float ground_offset = 0.0f;
    float rot_x_deg = 0.0f;
    float rot_y_deg = 0.0f;
    float rot_z_deg = 0.0f;
};

class GameWorld {
public:
    GameWorld(irr::IrrlichtDevice* device, AudioSystem* audio);
    ~GameWorld();

    GameWorld(const GameWorld&) = delete;
    GameWorld& operator=(const GameWorld&) = delete;

    void init();
    void update(float delta, const KeyBindings& keys, const bool* key_down, bool ui_blocks_world);

    // Mouse / camera controls
    void set_mouse_look(bool active);
    bool is_mouse_look() const { return m_mouse_look; }
    void set_orbit_look(bool active);
    bool is_orbit_look() const { return m_orbit_look; }
    void on_mouse_delta(float dx, float dy);
    void on_mouse_wheel(float wheel_delta);
    void handle_world_left_click(int screen_x, int screen_y);
    void cycle_visible_target();
    void clear_target() { m_selected_enemy_idx = -1; }
    void select_minion(int minion_id);
    int get_selected_minion_id() const { return m_selected_minion_id; }

    // Gameplay triggers from HUD
    void trigger_ability(const std::string& ability_id);
    void command_minions_attack();
    void set_minion_command_mode(MinionCommandMode mode);
    MinionCommandMode get_minion_command_mode() const { return m_minion_command_mode; }
    bool is_auto_fishing_enabled() const { return m_auto_fishing_enabled; }
    void allocate_talent(const std::string& talent_id);
    void respec_talents();
    void teleport_to_zone(int zone_level);

    void equip_or_use_item(int inv_idx);
    void unequip_gear(const std::string& slot_id);
    void unequip_bag(int bag_idx);
    void sell_item(int inv_idx);
    void discard_item(int inv_idx);
    void buy_merchant_item(int stock_idx);
    void buy_consumable(const std::string& effect_id);
    void refresh_merchant();
    void upgrade_equipped(const std::string& slot_id);
    void sell_all_junk();
    void set_auto_loot(bool enabled);
    void set_xp_multiplier(int multiplier);
    void set_admin_balance(float ability_damage, float enemy_damage, float enemy_hp, float player_hp, float minion_hp, float minion_damage);
    void collect_nearby_loot();

    void apply_graphics_settings(float render_dist, bool shadows_on, int fps_limit);
    ModelAdjustment get_model_adjustment(const std::string& model_id) const;
    void set_model_adjustment(const std::string& model_id, const ModelAdjustment& next);
    bool replace_model_file(const std::string& model_id, const std::string& path);

    // Separate RTT render for Character Paperdoll (only drawn when Character window is open)
    irr::video::ITexture* render_character_preview(float spin_yaw_deg, float delta);
    // Static cached 3D photo portraits for unit frames
    irr::video::ITexture* get_player_portrait_tex();
    irr::video::ITexture* get_monster_portrait_tex(const std::string& variant_id, bool is_boss);

    // Accessors for HUD
    float get_hp() const { return m_hp; }
    float get_max_hp() const { return m_max_hp; }
    float get_mana() const { return m_mana; }
    float get_max_mana() const { return m_max_mana; }
    int get_level() const { return m_player_level; }
    int get_max_level() const { return 30; }
    int get_xp() const { return m_player_xp; }
    int get_xp_next() const { return m_player_xp_next; }
    int get_xp_multiplier() const { return m_xp_multiplier; }
    float get_admin_ability_damage() const { return m_admin_ability_damage; }
    float get_admin_enemy_damage() const { return m_admin_enemy_damage; }
    float get_admin_enemy_hp() const { return m_admin_enemy_hp; }
    float get_admin_player_hp() const { return m_admin_player_hp; }
    float get_admin_minion_hp() const { return m_admin_minion_hp; }
    float get_admin_minion_damage() const { return m_admin_minion_damage; }
    int get_kills() const { return m_kills_count; }
    int get_gold() const { return m_player_gold; }
    int get_talent_points() const { return m_talent_points; }
    const std::unordered_map<std::string, int>& get_talent_ranks() const { return m_talent_ranks; }
    int get_army_count() const { return static_cast<int>(m_minions.size()); }
    SquadCaps compute_squad_caps() const;
    const PlayerStatsSummary& get_stats_summary() const { return m_stats; }
    const std::unordered_map<std::string, Item>& get_equipped_gear() const { return m_equipped_gear; }
    const std::array<Item, 8>& get_bag_slots() const { return m_bag_slots; }
    const std::vector<Item>& get_inventory() const { return m_inventory; }
    const std::vector<Item>& get_merchant_stock() const { return m_merchant_stock; }
    bool is_auto_loot() const { return m_auto_loot_enabled; }
    int get_respec_cost() const { return (m_player_level <= 2) ? 0 : 25; }

    irr::core::vector3df get_player_pos() const { return m_player_pos; }
    float get_player_yaw() const { return m_model_yaw; }
    float get_cam_yaw() const { return m_cam_yaw; }
    bool is_player_dead() const { return m_dead; }
    bool is_bone_shield_active() const { return m_bone_shield_timer > 0.0f; }
    bool is_bone_shield_unlocked() const { return get_talent_rank("bone_shield") > 0; }
    bool is_auto_attack_enabled() const { return m_auto_attack_enabled; }
    bool is_ability_unlocked(const std::string& id) const;
    int get_branch_points(const std::string& branch) const;
    float get_blood_frenzy_timer() const { return m_blood_frenzy_timer; }
    float get_scroll_power_timer() const { return m_scroll_power_timer; }
    float get_scroll_armor_timer() const { return m_scroll_armor_timer; }
    std::vector<ActiveBuffDisplay> get_active_buffs() const;
    float get_portal_cast_progress() const { return (m_portal_cast_remaining > 0.0f) ? clampf(1.0f - m_portal_cast_remaining / 3.0f, 0.0f, 1.0f) : 0.0f; }

    float get_ability_cooldown(const std::string& id) const;
    float get_ability_max_cooldown(const std::string& id) const;

    const EnemyUnit* get_selected_target() const;
    const std::vector<MinionUnit>& get_minions() const { return m_minions; }
    const std::vector<FloatingCombatText>& get_floating_texts() const { return m_floating_texts; }
    const std::vector<EnemyUnit>& get_enemies() const { return m_enemies; }
    const std::vector<int>& get_active_enemy_indices() const { return m_active_enemy_indices; }
    const std::vector<LootPickupEntity>& get_pickups() const { return m_pickups; }
    const std::vector<MinimapBlip>& get_minimap_blips() const { return m_minimap_blips; }
    irr::core::vector3df get_merchant_pos() const { return m_merchant_pos; }
    irr::core::vector3df get_quest_npc_pos() const { return m_quest_npc_pos; }
    irr::core::vector3df get_angler_npc_pos() const { return m_angler_npc_pos; }
    bool is_near_quest_npc() const;
    bool is_near_angler_npc() const;
    bool pop_quest_open_request();
    bool pop_angler_open_request();
    std::vector<QuestDef> get_available_quests() const;
    const std::vector<ActiveQuestState>& get_active_quests() const { return m_active_quests; }
    bool is_quest_completed(const std::string& quest_id) const;
    int get_quest_npc_marker_state() const; // 0=none, 1=available(!), 2=turn-in(?), 3=active-wip
    bool accept_quest(const std::string& quest_id);
    bool turn_in_quest(const std::string& quest_id);
    bool cancel_quest(const std::string& quest_id);
    static const QuestDef* find_quest_def(const std::string& quest_id);

    // Fishing & Raft
    bool has_learned_fishing() const { return m_learned_fishing; }
    bool has_learned_raft() const { return m_learned_raft; }
    int get_fishing_skill_cost() const { return 50; }
    int get_raft_skill_cost() const { return 150; }
    bool buy_fishing_skill();
    bool buy_raft_skill();
    bool is_on_raft() const { return m_on_raft; }
    bool is_fishing_active() const { return m_fishing_phase != FishingPhase::Idle; }
    FishingPhase get_fishing_phase() const { return m_fishing_phase; }
    bool is_fishing_bite_active() const { return m_fishing_phase == FishingPhase::Biting; }
    float get_fishing_bite_remaining() const { return m_fishing_bite_remaining; }
    std::vector<std::string> consume_pending_auto_slots();

    std::vector<std::string> consume_pending_toasts();
    const std::deque<ChatLogEntry>& get_chat_log() const { return m_chat_log; }
    bool pop_shop_open_request();
    bool pop_char_equip_anim_trigger();

    ModelLoader* get_model_loader() { return &m_loader; }

private:
    void create_environment_and_lights();
    void create_terrain_mesh();
    void create_ocean_and_lakes();
    void create_sanctuary();
    void create_zone_boundary_rings();
    void create_ancient_ruins();
    void populate_nature();
    void create_player();
    void setup_paperdoll_preview();
    void spawn_all_zone_encounters();

    void update_player(float delta, const KeyBindings& keys, const bool* key_down, bool ui_blocks_world);
    void update_camera(float delta);
    void update_minions(float delta);
    void update_enemies_and_culling(float delta);
    void update_projectiles_and_vfx(float delta);
    void update_pickups(float delta);
    void update_portals(float delta);
    void update_fishing(float delta);
    void update_fishing_visuals();
    void update_fishing_line_geometry(const irr::core::vector3df& rod_tip, const irr::core::vector3df& bobber_pos);
    void start_fishing();
    void cancel_fishing(bool with_toast);
    void try_reel_fish();
    bool find_fishing_water_target(irr::core::vector3df& out_water_pos, int& out_zone) const;
    void set_minions_raft_state(bool aboard);
    void toggle_raft();
    void create_portal_pair();
    void teleport_to_portal_destination(const irr::core::vector3df& destination, const irr::core::vector3df& exit_offset);
    void refresh_minimap_blips();

    void play_player_clip(const std::string& clip, float speed_scale = 1.0f, bool force = false);
    void play_minion_clip(MinionUnit& u, const std::string& clip, float speed_scale = 1.0f, bool force = false);
    void play_enemy_clip(EnemyUnit& e, const std::string& clip, float speed_scale = 1.0f, bool force = false);

    void cast_skull();
    void cast_bone_blast();
    void cast_bone_shield();
    void cast_dark_heal();
    void cast_curse_weakness();
    void cast_corpse_explosion();
    void cast_death_grip();
    void cast_blood_frenzy();
    void toggle_auto_attack();
    bool spend_mana(float amount);
    void damage_player(float amount, int attacker_enemy_idx = -1);
    void damage_minion(int minion_idx, float amount, int attacker_enemy_idx = -1);
    void damage_enemy(int enemy_idx, float amount, int source_kind = 0, bool is_crit = false);
    void spawn_floating_damage(const irr::core::vector3df& world_pos, float amount, irr::video::SColor col, bool is_crit = false);
    void on_enemy_killed(EnemyUnit& e);
    void update_quests_on_kill(const EnemyUnit& e);
    void award_xp(int amount);

    void apply_player_stats(bool restore_full);
    void reconcile_squad_caps();
    void summon_squad();
    void summon_unit_type(const std::string& kind, bool consume_mana);
    float minion_hp_mult() const;
    float minion_dmg_mult() const;
    int get_talent_rank(const std::string& id) const;
    void activate_buff_slot(const std::string& id);

    int get_inventory_capacity() const;
    void sync_inventory_size();
    bool add_item_to_inventory(Item item);
    std::vector<Item> grant_loot_bundle(int gold, const std::vector<Item>& items);
    void spawn_loot_pickup(const irr::core::vector3df& pos, int gold, const std::vector<Item>& items);
    void collect_pickup(size_t pickup_idx);

    void spawn_pulse_ring(const irr::core::vector3df& center, irr::video::SColor col, float max_radius);
    void spawn_blue_skull_proj(int target_enemy_idx, const irr::core::vector3df& target_pos, float dmg, bool is_crit = false);
    void spawn_minion_proj(const irr::core::vector3df& start, const irr::core::vector3df& end, irr::video::SColor col, bool is_bolt, int target_enemy_idx, float dmg);
    void spawn_enemy_orb(const irr::core::vector3df& start, const irr::core::vector3df& end, int target_kind, int target_minion_idx, float dmg);

    void resolve_cylinder_collisions(float& x, float& z, float actor_radius) const;
    int nearest_enemy_within(const irr::core::vector3df& origin, float max_dist) const;
    void push_toast(const std::string& text);
    void push_log(const std::string& text, const std::string& cat);

    irr::scene::IMesh* create_torus_mesh(float inner_r, float outer_r, int rings, int segs, irr::video::SColor col, bool unlit);
    irr::scene::IMesh* create_cylinder_mesh(float top_r, float bot_r, float height, int segs, irr::video::SColor col, bool unlit);
    irr::scene::IMesh* create_sphere_mesh(float radius, int poly, irr::video::SColor col, bool unlit);
    irr::scene::IMesh* create_box_mesh(const irr::core::vector3df& sz, irr::video::SColor col, bool unlit);
    irr::scene::IMesh* create_raft_mesh();
    irr::scene::IMesh* create_fishing_rod_mesh();
    irr::scene::IMesh* create_fishing_bobber_mesh();
    void create_fishing_nodes();

    static int64_t cell_key(float x, float z, float cell_size);

    irr::IrrlichtDevice* m_device = nullptr;
    irr::video::IVideoDriver* m_driver = nullptr;
    irr::scene::ISceneManager* m_smgr = nullptr;
    ModelLoader m_loader;
    AudioSystem* m_audio = nullptr;

    // Environment & world nodes
    irr::scene::ILightSceneNode* m_sun_light = nullptr;
    irr::video::ITexture* m_detail_tex = nullptr;
    irr::video::ITexture* m_water_tex = nullptr;
    std::vector<irr::scene::IMeshSceneNode*> m_water_nodes;
    irr::scene::IMeshSceneNode* m_dais_ring = nullptr;
    irr::core::vector3df m_merchant_pos{6.8f, 0.0f, 4.2f};
    irr::scene::IAnimatedMeshSceneNode* m_merchant_node = nullptr;
    irr::core::vector3df m_quest_npc_pos{4.2f, 0.0f, 7.6f};
    irr::scene::IAnimatedMeshSceneNode* m_quest_npc_node = nullptr;
    irr::core::vector3df m_angler_npc_pos{-6.8f, 0.0f, 5.2f};
    irr::scene::IAnimatedMeshSceneNode* m_angler_npc_node = nullptr;

    // Cached meshes
    SkinnedModelAsset m_necro_asset;
    SkinnedModelAsset m_quest_npc_asset;
    SkinnedModelAsset m_angler_npc_asset;
    std::unordered_map<std::string, SkinnedModelAsset> m_minion_assets;
    std::unordered_map<std::string, SkinnedModelAsset> m_monster_assets;
    std::unordered_map<std::string, StaticModelAsset> m_nature_assets;

    // Colliders & Nature spatial hash
    std::vector<CylinderCollider> m_colliders;
    std::unordered_map<int64_t, std::vector<uint32_t>> m_collider_grid;
    std::vector<NaturePlacement> m_nature;
    std::unordered_map<int64_t, std::vector<uint32_t>> m_nature_grid;
    std::vector<uint32_t> m_visible_nature_indices;

    // Player state
    irr::scene::ISceneNode* m_player_root = nullptr;
    irr::scene::ISceneNode* m_player_visual = nullptr;
    irr::scene::IAnimatedMeshSceneNode* m_player_anim = nullptr;
    irr::scene::ISceneNode* m_bone_shield_root = nullptr;
    irr::scene::ICameraSceneNode* m_camera = nullptr;
    float m_player_base_scale = 1.0f;
    float m_player_base_y = 0.0f;
    float m_player_anim_phase = 0.0f;
    std::string m_player_cur_clip;

    irr::core::vector3df m_player_pos{0, 0, 0};
    irr::core::vector3df m_player_vel{0, 0, 0};
    bool m_on_floor = true;
    bool m_is_swimming = false;
    bool m_was_airborne = false;
    float m_landing_squash = 0.0f;
    float m_water_ripple_timer = 0.0f;
    bool m_mouse_look = false;
    bool m_orbit_look = false;
    float m_cam_yaw = PI_F; // Look outward along +Z toward Zone 1 at start
    float m_orbit_offset_yaw = 0.0f;
    float m_cam_pitch = -0.32f;
    float m_target_zoom = 11.5f;
    float m_current_zoom = 11.5f;
    float m_cam_smooth_y = 1.65f;
    bool m_cam_y_init = false;
    float m_model_yaw = 0.0f;
    float m_render_distance = 68.0f;

    float m_hp = 280.0f;
    float m_max_hp = 280.0f;
    float m_mana = 140.0f;
    float m_max_mana = 140.0f;
    float m_mana_regen = 5.5f;
    float m_spell_power = 46.0f;
    int m_armor_rating = 0;
    bool m_dead = false;
    float m_respawn_timer = 0.0f;

    int m_skull_mastery_rank = 0;
    int m_frost_nova_skull_rank = 0;
    int m_bone_shield_rank = 0;
    int m_dark_pact_rank = 0;
    int m_curse_weakness_rank = 0;
    int m_corpse_explosion_rank = 0;
    int m_death_grip_rank = 0;
    int m_blood_frenzy_rank = 0;
    int m_soul_conduit_rank = 0;
    int m_crimson_fortitude_rank = 0;
    int m_grave_resilience_rank = 0;
    int m_arcane_imbue_rank = 0;
    int m_skeletal_swiftness_rank = 0;
    float m_spell_crit_chance = 0.05f;
    float m_crit_damage_mult = 1.75f;
    float m_mana_cost_mult = 1.0f;
    float m_cooldown_mult = 1.0f;
    float m_nova_power_mult = 1.0f;
    float m_nova_radius_bonus = 0.0f;
    float m_nova_cd_reduction = 0.0f;
    float m_heal_mult = 1.0f;
    float m_minion_vampirism_ratio = 0.0f;
    bool m_syn_army_magic = false;
    bool m_syn_army_blood = false;
    bool m_syn_magic_blood = false;
    bool m_syn_triad = false;

    float m_skull_cd = 0.0f;
    float m_nova_cd = 0.0f;
    float m_shield_cd = 0.0f;
    float m_heal_cd = 0.0f;
    float m_recall_cd = 0.0f;
    float m_curse_cd = 0.0f;
    float m_corpse_cd = 0.0f;
    float m_grip_cd = 0.0f;
    float m_frenzy_cd = 0.0f;
    float m_staff_swing_cd = 0.0f;
    int m_staff_attack_damage = 10;
    float m_bone_shield_timer = 0.0f;
    float m_blood_frenzy_timer = 0.0f;
    float m_scroll_power_timer = 0.0f;
    float m_scroll_armor_timer = 0.0f;
    float m_action_lock_timer = 0.0f;
    bool m_auto_attack_enabled = true;
    std::vector<std::string> m_active_buff_order;

    int m_selected_enemy_idx = -1;
    int m_selected_minion_id = -1;
    MinionCommandMode m_minion_command_mode = MinionCommandMode::AutoAggro;
    int m_next_minion_id = 1;
    int m_forced_target_enemy_idx = -1;
    int m_known_minions = 1;
    int m_known_tanks = 0;
    int m_known_crossbows = 0;
    int m_known_mages = 0;

    // Minions, enemies, VFX, pickups
    std::vector<MinionUnit> m_minions;
    std::vector<EnemyUnit> m_enemies;
    std::unordered_map<int64_t, std::vector<int>> m_enemy_grid;
    std::vector<int> m_active_enemy_indices;
    std::vector<int> m_boss_miniboss_indices;
    std::vector<LootPickupEntity> m_pickups;
    std::vector<ProjectileVfx> m_projectiles;
    std::vector<PulseRingVfx> m_pulse_rings;
    std::vector<FloatingCombatText> m_floating_texts;

    // RPG state
    int m_player_level = 1;
    int m_player_xp = 0;
    int m_player_xp_next = 293;
    int m_xp_multiplier = 1;
    float m_admin_ability_damage = 1.0f;
    float m_admin_enemy_damage = 1.0f;
    float m_admin_enemy_hp = 1.0f;
    float m_admin_player_hp = 1.0f;
    float m_admin_minion_hp = 1.0f;
    float m_admin_minion_damage = 1.0f;
    int m_talent_points = 1;
    int m_kills_count = 0;
    int m_player_gold = 25;
    bool m_auto_loot_enabled = false;
    std::unordered_map<std::string, int> m_talent_ranks;
    std::unordered_map<std::string, ModelAdjustment> m_model_adjustments;
    std::unordered_map<std::string, std::string> m_model_paths;
    std::unordered_map<std::string, Item> m_equipped_gear;
    std::array<Item, 8> m_bag_slots;
    std::vector<Item> m_inventory;
    std::vector<Item> m_merchant_stock;
    PlayerStatsSummary m_stats;
    std::vector<ActiveQuestState> m_active_quests;
    std::vector<std::string> m_completed_quests;

    // Timers & queues
    double m_elapsed_sec = 0.0;
    float m_cull_timer = 0.0f;
    float m_minimap_timer = 0.0f;
    int m_next_pickup_id = 1;
    std::vector<MinimapBlip> m_minimap_blips;
    std::vector<std::string> m_pending_toasts;
    std::deque<ChatLogEntry> m_chat_log;
    bool m_shop_open_req = false;
    bool m_quest_open_req = false;
    bool m_angler_open_req = false;
    bool m_char_equip_anim_req = false;

    // Fishing Trainer, Raft & Fishing State
    bool m_learned_fishing = false;
    bool m_learned_raft = false;
    std::vector<std::string> m_pending_auto_slots;
    bool m_on_raft = false;
    irr::scene::IMeshSceneNode* m_raft_node = nullptr;
    irr::core::vector3df m_raft_pos{0, 0, 0};
    float m_raft_yaw = 0.0f;
    float m_raft_wake_timer = 0.0f;
    float m_raft_audio_timer = 0.0f;

    FishingPhase m_fishing_phase = FishingPhase::Idle;
    bool m_auto_fishing_enabled = false;
    float m_auto_fishing_restart_timer = 0.0f;
    float m_fishing_phase_timer = 0.0f;
    float m_fishing_wait_duration = 4.0f;
    float m_fishing_bite_remaining = 0.0f;
    float m_fishing_splash_timer = 0.0f;
    int m_fishing_zone_level = 1;
    irr::core::vector3df m_fishing_bobber_pos{0, 0, 0};
    irr::core::vector3df m_fishing_cast_start{0, 0, 0};
    irr::scene::IMeshSceneNode* m_fishing_rod_node = nullptr;
    irr::scene::IMeshSceneNode* m_fishing_bobber_node = nullptr;
    irr::scene::SMeshBuffer* m_fishing_line_buf = nullptr;
    irr::scene::SMesh* m_fishing_line_mesh = nullptr;
    irr::scene::IMeshSceneNode* m_fishing_line_node = nullptr;

    // Temporary paired portals: field portal <-> Sanctuary portal.
    float m_portal_cast_remaining = 0.0f;
    float m_portal_touch_cooldown = 0.0f;
    float m_portal_lifetime = 0.0f;
    bool m_portal_pair_active = false;
    bool m_portal_entry_armed = false;
    irr::core::vector3df m_portal_field_pos{0, 0, 0};
    irr::core::vector3df m_portal_return_pos{0, 0, 0};
    irr::core::vector3df m_portal_sanctuary_pos{0, 0, 0};
    irr::scene::ISceneNode* m_portal_field_root = nullptr;
    irr::scene::ISceneNode* m_portal_sanctuary_root = nullptr;

    // RTT Paperdoll & Static Portrait scenes
    irr::video::ITexture* capture_static_portrait(const SkinnedModelAsset& asset,
                                                  const ModelAdjustment& adj,
                                                  const std::string& tex_name,
                                                  irr::video::SColor bg_col,
                                                  irr::video::ITexture* existing_tex);
    irr::video::ITexture* m_rtt_tex = nullptr;
    irr::scene::ISceneManager* m_rtt_smgr = nullptr;
    irr::scene::IAnimatedMeshSceneNode* m_rtt_necro = nullptr;
    irr::scene::ICameraSceneNode* m_rtt_cam = nullptr;
    float m_rtt_approve_timer = 0.0f;

    irr::scene::ISceneManager* m_portrait_smgr = nullptr;
    irr::scene::ICameraSceneNode* m_portrait_cam = nullptr;
    irr::video::ITexture* m_player_portrait_tex = nullptr;
    bool m_player_portrait_dirty = true;
    std::unordered_map<std::string, irr::video::ITexture*> m_monster_portrait_cache;
    std::unordered_map<std::string, bool> m_monster_portrait_dirty;
};

} // namespace necro
