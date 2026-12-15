#pragma once

#include "Common.hpp"
#include <string>
#include <unordered_map>
#include <vector>

namespace necro {

struct ItemStats {
    int intellect = 0;
    int stamina = 0;
    int spell_power = 0;
    int armor = 0;
    int max_minions = 0;
    int attack_damage = 0;
};

struct Item {
    std::string uid;
    std::string kind = "equipment"; // "equipment", "consumable", "bag"
    std::string icon_key;
    std::string effect_id;
    std::string name;
    std::string base_name;
    std::string slot; // "head", ..., "tome", "consumable", "bag"
    std::string rarity = "common"; // "poor", "common", "uncommon", "rare", "epic", "legendary"
    int item_level = 1;
    int upgrade_level = 0;
    int gold_value = 0;
    int buy_price = 0;
    int bag_capacity = 0;
    int count = 1;
    std::string desc;
    ItemStats stats;
    bool valid = true;
};

struct GearBonuses {
    int intellect = 0;
    int stamina = 0;
    int spell_power = 0;
    int armor = 0;
    int max_minions = 0;
    int attack_damage = 0;
};

class LootSystem {
public:
    static const std::vector<std::string>& equip_slots();
    static const std::vector<std::string>& left_paperdoll_slots();
    static const std::vector<std::string>& right_paperdoll_slots();
    static const std::vector<std::string>& bottom_paperdoll_slots();

    static std::unordered_map<std::string, Item> create_default_equipped();
    static Item make_consumable(const std::string& effect_id, int count = 1);
    static int roll_gold_for_kill(int zone_level, const std::string& tier);
    static std::vector<Item> roll_drops_for_kill(int zone_level, const std::string& tier, int mob_level = -1);
    static Item make_quest_reward_item(int zone_level, const std::string& rarity, int item_level);
    static Item make_caught_fish(int zone_level);
    static std::vector<Item> generate_merchant_stock(int player_level);

    static int get_upgrade_cost(const Item& item);
    static void apply_upgrade_to_item(Item& item);

    static GearBonuses compute_gear_bonuses(const std::unordered_map<std::string, Item>& equipped);
    static float get_item_score(const Item& item);

    static irr::video::SColor get_rarity_color(const std::string& rarity);
    static irr::video::SColor get_rarity_bg(const std::string& rarity);
    static std::string get_rarity_label(const std::string& rarity);
    static std::string get_slot_label(const std::string& slot_id);
    static std::string format_item_stats(const Item& item);

private:
    static int s_next_uid;
    static std::string next_uid(const char* prefix);
    static Item make_starter_item(const std::string& item_name, const std::string& slot_id, const ItemStats& st);
    static std::string roll_rarity(const std::string& tier, int zone_level, int mob_level);
    static Item generate_equipment(const std::string& slot_id, const std::string& rarity, int zone_level, const std::string& tier, int mob_level = -1);
    static float rarity_mult(const std::string& rarity);
};

} // namespace necro
