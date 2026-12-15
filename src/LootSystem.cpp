#include "LootSystem.hpp"
#include <algorithm>
#include <cstdio>

namespace necro {

int LootSystem::s_next_uid = 1;

std::string LootSystem::next_uid(const char* prefix) {
    char buf[64];
    std::snprintf(buf, sizeof(buf), "%s_%d", prefix, s_next_uid++);
    return std::string(buf);
}

const std::vector<std::string>& LootSystem::equip_slots() {
    static const std::vector<std::string> slots = {
        "head", "neck", "shoulder", "chest", "waist",
        "hands", "legs", "feet", "ring1", "ring2", "staff", "tome"
    };
    return slots;
}

const std::vector<std::string>& LootSystem::left_paperdoll_slots() {
    static const std::vector<std::string> slots = {"head", "neck", "shoulder", "chest", "waist"};
    return slots;
}

const std::vector<std::string>& LootSystem::right_paperdoll_slots() {
    static const std::vector<std::string> slots = {"hands", "legs", "feet", "ring1", "ring2"};
    return slots;
}

const std::vector<std::string>& LootSystem::bottom_paperdoll_slots() {
    static const std::vector<std::string> slots = {"staff", "tome"};
    return slots;
}

float LootSystem::rarity_mult(const std::string& rarity) {
    if (rarity == "poor") return 0.72f;
    if (rarity == "uncommon") return 1.48f;
    if (rarity == "rare") return 2.10f;
    if (rarity == "epic") return 3.00f;
    if (rarity == "legendary") return 3.90f;
    return 1.0f;
}

Item LootSystem::make_starter_item(const std::string& item_name, const std::string& slot_id, const ItemStats& st) {
    Item it;
    it.uid = next_uid("starter");
    it.kind = "equipment";
    it.icon_key = slot_id;
    it.name = item_name;
    it.base_name = item_name;
    it.slot = slot_id;
    it.rarity = "common";
    it.item_level = 1;
    it.upgrade_level = 0;
    it.gold_value = 4;
    it.bag_capacity = 0;
    it.stats = st;
    it.valid = true;
    return it;
}

std::unordered_map<std::string, Item> LootSystem::create_default_equipped() {
    std::unordered_map<std::string, Item> eq;
    for (const auto& s : equip_slots()) {
        Item empty;
        empty.valid = false;
        eq[s] = empty;
    }
    ItemStats chest_st;
    chest_st.intellect = 2;
    chest_st.stamina = 2;
    chest_st.armor = 8;
    eq["chest"] = make_starter_item("Рваная мантия послушника", "chest", chest_st);

    ItemStats staff_st;
    staff_st.intellect = 3;
    staff_st.spell_power = 6;
    staff_st.attack_damage = 14;
    eq["staff"] = make_starter_item("Костяной посох ученика", "staff", staff_st);

    ItemStats tome_st;
    tome_st.intellect = 2;
    tome_st.spell_power = 3;
    eq["tome"] = make_starter_item("Потрепанный фолиант праха", "tome", tome_st);
    return eq;
}

Item LootSystem::make_consumable(const std::string& effect_id, int count) {
    Item it;
    it.uid = next_uid("cons");
    it.kind = "consumable";
    it.slot = "consumable";
    it.count = std::max(1, count);
    it.valid = true;

    if (effect_id == "potion_hp") {
        it.icon_key = "potion_hp";
        it.effect_id = "potion_hp";
        it.name = "Зелье тёмного исцеления";
        it.rarity = "uncommon";
        it.item_level = 1;
        it.gold_value = 10;
        it.buy_price = 22;
        it.desc = "Мгновенно восстанавливает 55% максимального здоровья.";
    } else if (effect_id == "potion_mana") {
        it.icon_key = "potion_mana";
        it.effect_id = "potion_mana";
        it.name = "Флакон некротической маны";
        it.rarity = "uncommon";
        it.item_level = 1;
        it.gold_value = 10;
        it.buy_price = 22;
        it.desc = "Мгновенно восстанавливает 60% максимальной маны.";
    } else if (effect_id == "scroll_power") {
        it.icon_key = "scroll_power";
        it.effect_id = "scroll_power";
        it.name = "Свиток тёмной мощи";
        it.rarity = "rare";
        it.item_level = 1;
        it.gold_value = 20;
        it.buy_price = 45;
        it.desc = "+25% к силе заклинаний и урону армии нежити на 60 сек.";
    } else {
        it.icon_key = "scroll_armor";
        it.effect_id = "scroll_armor";
        it.name = "Свиток костяной брони";
        it.rarity = "rare";
        it.item_level = 1;
        it.gold_value = 20;
        it.buy_price = 45;
        it.desc = "+65 к броне и +20% макс. ОЗ на 60 сек.";
    }
    it.base_name = it.name;
    return it;
}

int LootSystem::roll_gold_for_kill(int zone_level, const std::string& tier) {
    const float base = 5.0f + static_cast<float>(zone_level) * 4.0f;
    float amount = 0.0f;
    if (tier == "boss") amount = base * 8.5f + randf_range(16.0f, 34.0f);
    else if (tier == "miniboss") amount = base * 4.2f + randf_range(6.0f, 16.0f);
    else if (tier == "elite") amount = base * 2.2f + randf_range(3.0f, 8.0f);
    else if (tier == "heavy") amount = base * 1.5f + randf_range(1.0f, 5.0f);
    else amount = base * randf_range(0.75f, 1.35f);
    return std::max(1, static_cast<int>(std::lround(amount * 0.30f)));
}

std::string LootSystem::roll_rarity(const std::string& tier, int zone_level, int mob_level) {
    (void)tier;
    (void)zone_level;
    const float r = randf01();
    if (mob_level < 20) {
        if (r < 0.65f) return "poor";
        if (r < 0.90f) return "common";
        if (r < 0.98f) return "uncommon";
        return "rare";
    }
    if (r < 0.58f) return "poor";
    if (r < 0.83f) return "common";
    if (r < 0.95f) return "uncommon";
    if (r < 0.99f) return "rare";
    if (r < 0.999f) return "epic";
    return "legendary";
}

namespace {

std::pair<int, int> zone_item_level_range(int zone_level) {
    if (zone_level <= 1) return {1, 5};
    if (zone_level == 2) return {6, 10};
    if (zone_level == 3) return {11, 15};
    if (zone_level == 4) return {16, 20};
    if (zone_level == 5) return {21, 25};
    if (zone_level == 6) return {26, 30};
    return {28, 30};
}

} // namespace

Item LootSystem::generate_equipment(const std::string& slot_id, const std::string& rarity, int zone_level, const std::string& tier, int mob_level) {
    static const std::unordered_map<std::string, std::vector<std::string>> slot_prefixes = {
        {"head", {"Капюшон", "Венец", "Клобук", "Личина"}},
        {"neck", {"Амулет", "Медальон", "Талисман", "Подвеска"}},
        {"shoulder", {"Наплечье", "Оплечье", "Мантия плеч", "Пластины"}},
        {"chest", {"Одеяние", "Мантия", "Риза", "Облачение"}},
        {"waist", {"Кушак", "Пояс", "Ремень", "Шнур"}},
        {"hands", {"Перчатки", "Рукавицы", "Обмотки", "Наручи"}},
        {"legs", {"Поножи", "Брюки", "Штаны", "Кюлоты"}},
        {"feet", {"Сапоги", "Ботфорты", "Туфли", "Башмаки"}},
        {"ring1", {"Кольцо", "Печатка", "Перстень"}},
        {"ring2", {"Перстень", "Кольцо", "Печать"}},
        {"staff", {"Посох", "Скипетр", "Жезл"}},
        {"tome", {"Череп", "Фолиант", "Гримуар", "Филактерия"}}
    };
    static const std::vector<std::string> suffixes = {
        "Плети", "Нордскола", "Тёмного Завета", "Чумного Сердца", "Ледяной Короны",
        "Проклятой Жатвы", "Повелителя Нежити", "Шёпота Бездны", "Синего Пламени", "Некрополиса"
    };

    const auto lvl_range = zone_item_level_range(zone_level);
    const int min_lvl = (mob_level > 0) ? std::max(1, mob_level - 1) : lvl_range.first;
    const int max_lvl = (mob_level > 0) ? clampi(mob_level, 1, 30) : lvl_range.second;
    const int ilvl = randi_range(std::min(min_lvl, max_lvl), std::max(min_lvl, max_lvl));

    const float r_mult = rarity_mult(rarity);
    const float scale = r_mult * (0.85f + static_cast<float>(ilvl) * 0.075f);

    std::string prefix = "Вещь";
    auto it_p = slot_prefixes.find(slot_id);
    if (it_p != slot_prefixes.end() && !it_p->second.empty()) {
        prefix = it_p->second[static_cast<size_t>(randi_range(0, static_cast<int>(it_p->second.size()) - 1))];
    }
    const std::string& suffix = suffixes[static_cast<size_t>(randi_range(0, static_cast<int>(suffixes.size()) - 1))];

    ItemStats st;
    const bool is_caster_focus = (slot_id == "staff" || slot_id == "tome" || slot_id == "neck" || slot_id == "ring1" || slot_id == "ring2");
    const bool is_high_rarity = (rarity == "rare" || rarity == "epic" || rarity == "legendary");
    if (is_caster_focus) {
        st.intellect = std::max(1, static_cast<int>(std::lround(3.4f * scale)));
        st.spell_power = std::max(2, static_cast<int>(std::lround(6.0f * scale)));
        if (slot_id == "staff" || slot_id == "tome") {
            st.stamina = std::max(1, static_cast<int>(std::lround(1.9f * scale)));
        } else if (is_high_rarity) {
            st.stamina = std::max(1, static_cast<int>(std::lround(1.5f * scale)));
        }
        if (slot_id == "staff") {
            st.attack_damage = std::max(8, static_cast<int>(std::lround(11.0f * scale)));
        }
    } else {
        st.stamina = std::max(1, static_cast<int>(std::lround(3.2f * scale)));
        st.intellect = std::max(1, static_cast<int>(std::lround(2.3f * scale)));
        st.armor = std::max(4, static_cast<int>(std::lround(10.0f * scale)));
        if (is_high_rarity) {
            st.spell_power = std::max(2, static_cast<int>(std::lround(3.0f * scale)));
        }
    }

    if (is_high_rarity &&
        (slot_id == "staff" || slot_id == "tome" || slot_id == "chest" || slot_id == "head" || slot_id == "shoulder")) {
        if (rarity == "legendary") {
            st.max_minions = (tier == "boss" || randf01() < 0.50f) ? 3 : 2;
        } else if (rarity == "epic" && (tier == "boss" || randf01() < 0.45f)) {
            st.max_minions = 2;
        } else if (randf01() < 0.65f) {
            st.max_minions = 1;
        }
    }

    const int gold_val = std::max(3, static_cast<int>(std::lround((4.0f + static_cast<float>(ilvl) * 2.4f) * r_mult)));

    Item eq;
    eq.uid = next_uid("eq");
    eq.kind = "equipment";
    eq.icon_key = slot_id;
    eq.name = prefix + " " + suffix;
    eq.base_name = eq.name;
    eq.slot = slot_id;
    eq.rarity = rarity;
    eq.item_level = ilvl;
    eq.upgrade_level = 0;
    eq.gold_value = gold_val;
    eq.stats = st;
    eq.valid = true;
    return eq;
}

std::vector<Item> LootSystem::roll_drops_for_kill(int zone_level, const std::string& tier, int mob_level) {
    std::vector<Item> drops;
    const auto lvl_range = zone_item_level_range(zone_level);

    if (tier == "boss" && randf01() < 0.005f) {
        const int cap = randi_range(12, 20);
        Item bag;
        bag.uid = next_uid("bag");
        bag.kind = "bag";
        bag.icon_key = "bag";
        char buf[96];
        std::snprintf(buf, sizeof(buf), "Сумка Повелителя (%d яч.)", cap);
        bag.name = buf;
        bag.base_name = bag.name;
        bag.slot = "bag";
        bag.rarity = "epic";
        bag.item_level = lvl_range.second;
        bag.gold_value = cap * 16;
        bag.bag_capacity = cap;
        bag.valid = true;
        drops.push_back(bag);
    }

    float equip_chance = 0.022f;
    if (tier == "boss") equip_chance = 1.00f;
    else if (tier == "miniboss") equip_chance = 0.35f;
    else if (tier == "elite") equip_chance = 0.10f;
    else if (tier == "heavy") equip_chance = 0.040f;
    else if (tier == "light") equip_chance = 0.015f;

    if (randf01() <= equip_chance) {
        const auto& slots = equip_slots();
        const std::string& slot_id = slots[static_cast<size_t>(randi_range(0, static_cast<int>(slots.size()) - 1))];
        const std::string rarity = roll_rarity(tier, zone_level, mob_level);
        drops.push_back(generate_equipment(slot_id, rarity, zone_level, tier, mob_level));
    }

    return drops;
}

Item LootSystem::make_quest_reward_item(int zone_level, const std::string& rarity, int item_level) {
    const auto& slots = equip_slots();
    const std::string& slot_id = slots[static_cast<size_t>(randi_range(0, static_cast<int>(slots.size()) - 1))];
    const std::string tier_hint = (rarity == "legendary" || rarity == "epic") ? "boss"
                                  : (rarity == "rare" ? "elite" : "medium");
    return generate_equipment(slot_id, rarity, clampi(zone_level, 1, 7), tier_hint, clampi(item_level, 1, 30));
}

Item LootSystem::make_caught_fish(int zone_level) {
    const int z = clampi(zone_level, 1, 7);
    const float r = randf01();
    std::string rarity = "common";
    if (r < (0.015f + static_cast<float>(z) * 0.008f)) {
        rarity = "legendary";
    } else if (r < (0.07f + static_cast<float>(z) * 0.02f)) {
        rarity = "epic";
    } else if (r < (0.24f + static_cast<float>(z) * 0.03f)) {
        rarity = "rare";
    } else if (r < 0.62f) {
        rarity = "uncommon";
    } else if (r < 0.90f) {
        rarity = "common";
    } else {
        rarity = "poor";
    }

    static const char* common_names[] = {
        "Речной карась", "Серебристая плотва", "Тихий голавль", "Тростниковый окунь"
    };
    static const char* uncommon_names[] = {
        "Серебряная форель", "Лазурный хариус", "Зеркальный карп", "Янтарный лещ"
    };
    static const char* rare_names[] = {
        "Призрачный угорь", "Глубинный судак", "Хрустальная сёмга", "Рубиновый голец"
    };
    static const char* epic_names[] = {
        "Ледяная рыба-луна", "Сумеречный осётр", "Королевский марлин"
    };
    static const char* legendary_names[] = {
        "Древний лосось Нордскола", "Золотой Левиафан глубин", "Корона Бездны"
    };

    const char* name = "Речная рыбка";
    if (rarity == "poor") {
        name = "Мелкий пескарь";
    } else if (rarity == "common") {
        name = common_names[randi_range(0, 3)];
    } else if (rarity == "uncommon") {
        name = uncommon_names[randi_range(0, 3)];
    } else if (rarity == "rare") {
        name = rare_names[randi_range(0, 3)];
    } else if (rarity == "epic") {
        name = epic_names[randi_range(0, 2)];
    } else {
        name = legendary_names[randi_range(0, 2)];
    }

    const int weight_g = randi_range(220, 4800) + z * 350;
    const float r_mult = rarity_mult(rarity);
    const int gold_val = std::max(6, static_cast<int>(std::lround((7.0f + static_cast<float>(z) * 4.8f) * r_mult)));

    Item fish;
    fish.uid = next_uid("fish");
    fish.kind = "fish";
    fish.slot = "fish";
    fish.icon_key = "fish_" + rarity;
    fish.name = name;
    fish.base_name = name;
    fish.rarity = rarity;
    fish.item_level = clampi((z - 1) * 5 + 3, 1, 30);
    fish.gold_value = gold_val;
    fish.count = 1;
    char desc_buf[160];
    std::snprintf(desc_buf, sizeof(desc_buf),
                  "Свежий улов (Зона %d, вес %.1f кг).\nМожно выгодно продать Интенданту Моргрейну.",
                  z, static_cast<double>(weight_g) * 0.001);
    fish.desc = desc_buf;
    fish.valid = true;
    return fish;
}

std::vector<Item> LootSystem::generate_merchant_stock(int player_level) {
    std::vector<Item> stock;
    const int p_lvl = clampi(player_level, 1, 30);
    const int z_est = clampi((p_lvl - 1) / 5 + 1, 1, 6);
    std::vector<std::string> candidate_slots = equip_slots();
    std::shuffle(candidate_slots.begin(), candidate_slots.end(), global_rng());

    bool has_legendary = false;
    int epic_count = 0;
    for (int i = 0; i < 6 && i < static_cast<int>(candidate_slots.size()); ++i) {
        const std::string& slot_id = candidate_slots[static_cast<size_t>(i)];
        std::string rarity = "common";
        const float r = randf01();
        if (p_lvl < 20) {
            // Maximum blue (rare) quality until level 20
            if (p_lvl <= 5) {
                rarity = (r < 0.14f) ? "rare" : ((r < 0.58f) ? "uncommon" : "common");
            } else if (p_lvl <= 12) {
                rarity = (r < 0.28f) ? "rare" : ((r < 0.80f) ? "uncommon" : "common");
            } else {
                rarity = (r < 0.55f) ? "rare" : "uncommon";
            }
        } else {
            // Levels 20..30: rare baseline with very rare epic and ultra-rare legendary
            if (!has_legendary && r < 0.025f) {
                rarity = "legendary";
                has_legendary = true;
            } else if (epic_count < 2 && r < 0.115f) {
                rarity = "epic";
                ++epic_count;
            } else if (r < 0.82f) {
                rarity = "rare";
            } else {
                rarity = "uncommon";
            }
        }

        const std::string roll_tier = (rarity == "legendary") ? "boss" : ((rarity == "epic") ? "miniboss" : "elite");
        Item item = generate_equipment(slot_id, rarity, z_est, roll_tier, p_lvl);
        if (item.item_level > p_lvl) {
            item.item_level = p_lvl;
        }
        // Equipment shop price increased 3x (gold_value * 9 vs old gold_value * 3)
        item.buy_price = std::max(135, item.gold_value * 9);
        stock.push_back(item);
    }
    return stock;
}

int LootSystem::get_upgrade_cost(const Item& item) {
    if (item.upgrade_level >= 3) return 0;
    return 35 * (item.upgrade_level + 1) + item.item_level * 2;
}

void LootSystem::apply_upgrade_to_item(Item& item) {
    if (item.upgrade_level >= 3) return;
    item.upgrade_level += 1;
    auto bump = [](int& v) {
        if (v > 0) v = std::max(v + 1, static_cast<int>(std::lround(static_cast<float>(v) * 1.26f)));
    };
    bump(item.stats.intellect);
    bump(item.stats.stamina);
    bump(item.stats.spell_power);
    bump(item.stats.armor);
    bump(item.stats.attack_damage);
    item.gold_value += 15;
    if (item.base_name.empty()) item.base_name = item.name;
    item.name = item.base_name + " +" + std::to_string(item.upgrade_level);
}

GearBonuses LootSystem::compute_gear_bonuses(const std::unordered_map<std::string, Item>& equipped) {
    GearBonuses b;
    for (const auto& kv : equipped) {
        if (!kv.second.valid) continue;
        b.intellect += kv.second.stats.intellect;
        b.stamina += kv.second.stats.stamina;
        b.spell_power += kv.second.stats.spell_power;
        b.armor += kv.second.stats.armor;
        b.max_minions += kv.second.stats.max_minions;
        b.attack_damage += kv.second.stats.attack_damage;
    }
    return b;
}

float LootSystem::get_item_score(const Item& item) {
    if (!item.valid) return 0.0f;
    if (item.kind == "bag") return static_cast<float>(item.bag_capacity) * 10.0f;
    if (item.kind == "consumable" || item.kind == "fish") return static_cast<float>(item.gold_value);
    return static_cast<float>(item.stats.intellect) * 3.0f +
           static_cast<float>(item.stats.stamina) * 2.2f +
           static_cast<float>(item.stats.spell_power) * 2.8f +
           static_cast<float>(item.stats.armor) * 0.45f +
           static_cast<float>(item.stats.attack_damage) * 1.4f +
           static_cast<float>(item.stats.max_minions) * 35.0f;
}

irr::video::SColor LootSystem::get_rarity_color(const std::string& rarity) {
    if (rarity == "poor") return color_f(0.62f, 0.64f, 0.68f);
    if (rarity == "uncommon") return color_f(0.22f, 0.85f, 0.45f);
    if (rarity == "rare") return color_f(0.22f, 0.74f, 0.97f);
    if (rarity == "epic") return color_f(0.75f, 0.46f, 0.98f);
    if (rarity == "legendary") return color_f(1.0f, 0.54f, 0.10f);
    return color_f(0.94f, 0.95f, 0.98f);
}

irr::video::SColor LootSystem::get_rarity_bg(const std::string& rarity) {
    if (rarity == "poor") return color_f(0.11f, 0.12f, 0.16f, 0.95f);
    if (rarity == "uncommon") return color_f(0.08f, 0.22f, 0.14f, 0.95f);
    if (rarity == "rare") return color_f(0.08f, 0.18f, 0.28f, 0.95f);
    if (rarity == "epic") return color_f(0.20f, 0.10f, 0.30f, 0.95f);
    if (rarity == "legendary") return color_f(0.28f, 0.13f, 0.04f, 0.96f);
    return color_f(0.16f, 0.19f, 0.25f, 0.95f);
}

std::string LootSystem::get_rarity_label(const std::string& rarity) {
    if (rarity == "poor") return "Хлам";
    if (rarity == "uncommon") return "Необычный";
    if (rarity == "rare") return "Редкий";
    if (rarity == "epic") return "Эпический";
    if (rarity == "legendary") return "Легендарный";
    return "Обычный";
}

std::string LootSystem::get_slot_label(const std::string& slot_id) {
    if (slot_id == "bag") return "Сумка";
    if (slot_id == "consumable") return "Расходник";
    if (slot_id == "fish") return "Улов";
    static const std::unordered_map<std::string, std::string> labels = {
        {"head", "Голова"}, {"neck", "Шея"}, {"shoulder", "Плечи"}, {"chest", "Грудь"},
        {"waist", "Пояс"}, {"hands", "Кисти рук"}, {"legs", "Ноги"}, {"feet", "Ступни"},
        {"ring1", "Кольцо I"}, {"ring2", "Кольцо II"}, {"staff", "Оружие"}, {"tome", "Левая рука"}
    };
    auto it = labels.find(slot_id);
    return (it != labels.end()) ? it->second : slot_id;
}

std::string LootSystem::format_item_stats(const Item& item) {
    if (item.kind == "bag") {
        char buf[96];
        std::snprintf(buf, sizeof(buf), "Дополнительная сумка: +%d ячеек инвентаря", item.bag_capacity);
        return std::string(buf);
    }
    if (item.kind == "consumable") {
        return item.desc.empty() ? std::string("Расходный предмет") : item.desc;
    }
    if (item.kind == "fish") {
        return item.desc.empty() ? std::string("Улов для продажи торговцу") : item.desc;
    }
    std::string out;
    auto add = [&](int val, const char* label) {
        if (val > 0) {
            if (!out.empty()) out += "\n";
            out += "+" + std::to_string(val) + " " + label;
        }
    };
    add(item.stats.intellect, "Интеллект");
    add(item.stats.stamina, "Выносливость");
    add(item.stats.spell_power, "Сила магии");
    add(item.stats.attack_damage, "Урон посоха");
    add(item.stats.armor, "Броня");
    add(item.stats.max_minions, "Макс. миньонов");
    return out.empty() ? std::string("Без бонусов") : out;
}

} // namespace necro
