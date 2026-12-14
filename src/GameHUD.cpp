#include "GameHUD.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <ctime>
#include <sstream>
#include <utility>
#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <commdlg.h>
#endif

namespace necro {

namespace {

inline int clamp_i(int v, int lo, int hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

inline irr::core::recti make_rect(int x, int y, int w, int h) {
    return irr::core::recti(x, y, x + w, y + h);
}

inline bool pt_in_rect(int x, int y, const irr::core::recti& r) {
    return x >= r.UpperLeftCorner.X && x < r.LowerRightCorner.X &&
           y >= r.UpperLeftCorner.Y && y < r.LowerRightCorner.Y;
}

inline irr::video::SColor lighten_col(irr::video::SColor c, float amt) {
    auto ch = [&](irr::u32 v) -> irr::u32 {
        return static_cast<irr::u32>(clampi(static_cast<int>(std::lround(lerpf(static_cast<float>(v), 255.0f, amt))), 0, 255));
    };
    return irr::video::SColor(c.getAlpha(), ch(c.getRed()), ch(c.getGreen()), ch(c.getBlue()));
}

inline irr::video::SColor darken_col(irr::video::SColor c, float amt) {
    auto ch = [&](irr::u32 v) -> irr::u32 {
        return static_cast<irr::u32>(clampi(static_cast<int>(std::lround(static_cast<float>(v) * (1.0f - amt))), 0, 255));
    };
    return irr::video::SColor(c.getAlpha(), ch(c.getRed()), ch(c.getGreen()), ch(c.getBlue()));
}

inline std::vector<std::string> split_lines(const std::string& s) {
    std::vector<std::string> out;
    size_t start = 0;
    while (start <= s.size()) {
        size_t pos = s.find('\n', start);
        if (pos == std::string::npos) {
            out.push_back(s.substr(start));
            break;
        }
        out.push_back(s.substr(start, pos - start));
        start = pos + 1;
    }
    return out;
}

inline std::string replace_newlines(std::string s, const std::string& rep) {
    size_t pos = 0;
    while ((pos = s.find('\n', pos)) != std::string::npos) {
        s.replace(pos, 1, rep);
        pos += rep.size();
    }
    return s;
}

inline void pop_last_utf8_char(std::string& s) {
    while (!s.empty() && (static_cast<unsigned char>(s.back()) & 0xC0) == 0x80) {
        s.pop_back();
    }
    if (!s.empty()) s.pop_back();
}

inline std::string truncate_utf8_px(irr::gui::IGUIFont* font, std::string text, int max_px) {
    if (!font || text.empty()) return text;
    const irr::u32 limit = static_cast<irr::u32>(std::max(16, max_px));
    if (font->getDimension(to_irr_wstr(text).c_str()).Width <= limit) return text;
    while (!text.empty()) {
        pop_last_utf8_char(text);
        if (text.empty() || font->getDimension(to_irr_wstr(text + "...").c_str()).Width <= limit) {
            break;
        }
    }
    return text.empty() ? std::string("...") : (text + "...");
}

inline std::vector<std::string> wrap_utf8_lines(irr::gui::IGUIFont* font, const std::string& text,
                                                const std::vector<int>& line_widths) {
    std::vector<std::string> out;
    if (line_widths.empty() || !font || text.empty()) return out;

    std::vector<std::string> words;
    size_t pos = 0;
    while (pos < text.size()) {
        while (pos < text.size() && (text[pos] == ' ' || text[pos] == '\t' || text[pos] == '\n')) ++pos;
        if (pos >= text.size()) break;
        size_t end = pos;
        while (end < text.size() && text[end] != ' ' && text[end] != '\t' && text[end] != '\n') ++end;
        words.push_back(text.substr(pos, end - pos));
        pos = end;
    }

    size_t wi = 0;
    const size_t max_lines = line_widths.size();
    for (size_t li = 0; li < max_lines && wi < words.size(); ++li) {
        const irr::u32 max_w = static_cast<irr::u32>(std::max(16, line_widths[li]));
        std::string cur;
        while (wi < words.size()) {
            const std::string cand = cur.empty() ? words[wi] : (cur + " " + words[wi]);
            if (font->getDimension(to_irr_wstr(cand).c_str()).Width <= max_w) {
                cur = cand;
                ++wi;
            } else {
                if (cur.empty()) {
                    if (li + 1 == max_lines) {
                        std::string rem = words[wi];
                        for (size_t k = wi + 1; k < words.size(); ++k) rem += " " + words[k];
                        cur = truncate_utf8_px(font, rem, line_widths[li]);
                        wi = words.size();
                    } else {
                        cur = truncate_utf8_px(font, words[wi], line_widths[li]);
                        ++wi;
                    }
                }
                break;
            }
        }
        if (li + 1 == max_lines && wi < words.size()) {
            std::string rem = cur;
            while (wi < words.size()) {
                rem = rem.empty() ? words[wi] : (rem + " " + words[wi]);
                ++wi;
            }
            cur = truncate_utf8_px(font, rem, line_widths[li]);
        }
        if (!cur.empty()) out.push_back(std::move(cur));
    }
    return out;
}

class PixelCanvas32 {
public:
    int w = 32;
    int h = 32;
    std::vector<irr::video::SColor> px;

    PixelCanvas32(int width, int height, irr::video::SColor fill_col)
        : w(width), h(height), px(static_cast<size_t>(width) * static_cast<size_t>(height), fill_col) {}

    void set_px(int x, int y, irr::video::SColor col) {
        if (x >= 0 && x < w && y >= 0 && y < h) {
            px[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] = col;
        }
    }

    void set_px_inset(int x, int y, irr::video::SColor col) {
        if (x >= 1 && x <= w - 2 && y >= 1 && y <= h - 2) {
            px[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] = col;
        }
    }

    void draw_rect(int x0, int y0, int rw, int rh, irr::video::SColor col) {
        for (int y = y0; y < y0 + rh; ++y) {
            for (int x = x0; x < x0 + rw; ++x) {
                set_px_inset(x, y, col);
            }
        }
    }

    void draw_circle(int cx, int cy, int rad, irr::video::SColor col) {
        const int r2 = rad * rad;
        for (int y = cy - rad; y <= cy + rad; ++y) {
            for (int x = cx - rad; x <= cx + rad; ++x) {
                if ((x - cx) * (x - cx) + (y - cy) * (y - cy) <= r2) {
                    set_px_inset(x, y, col);
                }
            }
        }
    }

    void draw_line(int x0, int y0, int x1, int y1, irr::video::SColor col) {
        const int steps = std::max(1, std::max(std::abs(x1 - x0), std::abs(y1 - y0)));
        for (int i = 0; i <= steps; ++i) {
            const float t = static_cast<float>(i) / static_cast<float>(steps);
            set_px_inset(
                static_cast<int>(std::lround(lerpf(static_cast<float>(x0), static_cast<float>(x1), t))),
                static_cast<int>(std::lround(lerpf(static_cast<float>(y0), static_cast<float>(y1), t))),
                col
            );
        }
    }

    void draw_bg_vignette(irr::video::SColor accent, float base_r = 0.07f, float base_g = 0.09f, float base_b = 0.14f) {
        const float ar = static_cast<float>(accent.getRed()) / 255.0f;
        const float ag = static_cast<float>(accent.getGreen()) / 255.0f;
        const float ab = static_cast<float>(accent.getBlue()) / 255.0f;
        for (int y = 0; y < h; ++y) {
            for (int x = 0; x < w; ++x) {
                if (x == 0 || y == 0 || x == w - 1 || y == h - 1) {
                    set_px(x, y, color_f(ar * 0.65f, ag * 0.65f, ab * 0.65f, 1.0f));
                } else {
                    const float dx = static_cast<float>(x - w / 2) / static_cast<float>(w / 2);
                    const float dy = static_cast<float>(y - h / 2) / static_cast<float>(h / 2);
                    const float d = std::sqrt(dx * dx + dy * dy);
                    const float glow = std::max(0.0f, 1.0f - d * 0.85f) * 0.22f;
                    set_px(x, y, color_f(base_r + ar * glow, base_g + ag * glow, base_b + ab * glow, 1.0f));
                }
            }
        }
    }

    irr::video::ITexture* upload(irr::video::IVideoDriver* driver, const std::string& name) const {
        if (!driver) return nullptr;
        const bool old_mip = driver->getTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS);
        driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, false);
        irr::video::ITexture* tex = driver->addTexture(
            irr::core::dimension2du(static_cast<irr::u32>(w), static_cast<irr::u32>(h)),
            name.c_str(),
            irr::video::ECF_A8R8G8B8
        );
        driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, old_mip);
        if (tex) {
            void* dst = tex->lock(irr::video::ETLM_WRITE_ONLY);
            if (dst) {
                const irr::u32 pitch = tex->getPitch() / 4;
                auto* out = static_cast<irr::u32*>(dst);
                for (int y = 0; y < h; ++y) {
                    for (int x = 0; x < w; ++x) {
                        out[static_cast<size_t>(y) * pitch + static_cast<size_t>(x)] =
                            px[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)].color;
                    }
                }
                tex->unlock();
            }
        }
        return tex;
    }
};

} // namespace

const std::unordered_map<std::string, ActionAbilityDef>& GameHUD::action_defs() {
    static const std::unordered_map<std::string, ActionAbilityDef> defs = {
        {"summon_minion", {"summon_minion", "Скелет", "Призыв скелета", "12", "", color_f(0.18f, 0.83f, 0.75f),
            "Призывает 1 скелета-воина ближнего боя за нажатие (до лимита отряда)."}},
        {"summon_tank", {"summon_tank", "Танк", "Костяной страж", "18", "", color_f(0.22f, 0.74f, 0.97f),
            "Призывает 1 бронированного костяного стража за нажатие (открывается в талантах)."}},
        {"summon_mage", {"summon_mage", "Маг", "Маг Плети", "16", "", color_f(0.75f, 0.52f, 0.99f),
            "Призывает 1 скелета-мага дальнего боя за нажатие (открывается в талантах)."}},
        {"summon_crossbow", {"summon_crossbow", "Арбалет", "Костяной стрелок", "16", "", color_f(0.20f, 0.83f, 0.60f),
            "Призывает 1 арбалетчика за нажатие (открывается в талантах)."}},
        {"summon_squad", {"summon_squad", "Отряд", "Восстановить строй", "0", "", color_f(0.08f, 0.72f, 0.65f),
            "Воскрешает павших ранее призванных миньонов в пределах текущих лимитов."}},
        {"blue_skull", {"blue_skull", "Череп", "Синий череп", "12", "blue_skull", color_f(0.22f, 0.74f, 0.97f),
            "Выпускает череп ледяного пламени в выбранную или ближайшую цель."}},
        {"bone_blast", {"bone_blast", "Взрыв", "Костяной взрыв", "26", "bone_blast", color_f(0.51f, 0.55f, 0.97f),
            "Кольцо костяных шипов: наносит урон по области и замедляет врагов."}},
        {"bone_shield", {"bone_shield", "Щит", "Костяной щит", "18", "bone_shield", color_f(0.80f, 0.84f, 0.90f),
            "Снижает входящий урон на 32–48% и ускоряет бег на 18–26% (талант Крови и Кости)."}},
        {"dark_heal", {"dark_heal", "Лечение", "Тёмное лечение", "22", "dark_heal", color_f(0.29f, 0.87f, 0.50f),
            "Исцеляет некроманта и всю армию нежити."}},
        {"recall_sanctuary", {"recall_sanctuary", "Портал", "Возврат в Святилище", "0", "recall_sanctuary", color_f(0.96f, 0.72f, 0.24f),
            "Создаёт парные порталы на 5 минут: один здесь, второй в Святилище. Войдите в портал для перехода."}},
        {"attack_target", {"attack_target", "Атака", "Приказ атаки", "0", "", color_f(0.95f, 0.28f, 0.24f),
            "Приказывает всем призванным миньонам атаковать выбранную цель (выберите врага ЛКМ)."}},
        {"auto_attack", {"auto_attack", "Авто", "Автоатака посохом", "0", "", color_f(0.88f, 0.72f, 0.34f),
            "Включает или отключает автоматическую атаку посохом: вблизи — удар, на дистанции — заряд."}},
        {"curse_weakness", {"curse_weakness", "Прокл.", "Проклятие слабости", "20", "curse_weakness", color_f(0.56f, 0.84f, 0.36f),
            "Ослабляет врагов в радиусе 9 м на 8 сек.: урон по ним +18%/+28%, их атаки слабее на 15%/25%."}},
        {"corpse_explosion", {"corpse_explosion", "Труп", "Взрыв трупа", "24", "corpse_explosion", color_f(0.95f, 0.38f, 0.24f),
            "Взрывает ближайший труп врага: наносит урон по области 7.5 м от силы магии и ОЗ трупа."}},
        {"death_grip", {"death_grip", "Хватка", "Хватка смерти", "18", "death_grip", color_f(0.45f, 0.78f, 0.96f),
            "Притягивает врага к армии, обездвиживает на 2–3 сек. и направляет миньонов в атаку."}},
        {"blood_frenzy", {"blood_frenzy", "Ярость", "Кровавая ярость", "24", "blood_frenzy", color_f(0.94f, 0.22f, 0.30f),
            "На 9 сек. ускоряет атаки героя и армии на 25–45% и даёт 15% вампиризма миньонам."}}
    };
    return defs;
}

const std::vector<std::string>& GameHUD::spellbook_order() {
    static const std::vector<std::string> order = {
        "blue_skull", "bone_blast", "dark_heal", "bone_shield",
        "auto_attack", "attack_target", "recall_sanctuary", "summon_squad",
        "summon_minion", "summon_tank", "summon_mage", "summon_crossbow",
        "curse_weakness", "corpse_explosion", "death_grip", "blood_frenzy"
    };
    return order;
}

GameHUD::GameHUD(irr::IrrlichtDevice* device, GameWorld* world, AudioSystem* audio)
    : m_device(device), m_world(world), m_audio(audio) {
    if (m_device) {
        m_driver = m_device->getVideoDriver();
        m_smgr = m_device->getSceneManager();
    }
    m_slot_abilities = {
        "blue_skull", "bone_blast", "summon_minion", "dark_heal", "bone_shield",
        "summon_squad", "summon_tank", "summon_mage", "summon_crossbow", "recall_sanctuary",
        "attack_target"
    };
    reset_default_keybinds();
}

GameHUD::~GameHUD() = default;

void GameHUD::reset_default_keybinds() {
    m_keybinds = KeyBindings{};
}

void GameHUD::init() {
    load_fonts();
    build_static_textures();
}

void GameHUD::load_fonts() {
    if (!m_device) return;
    irr::gui::IGUIEnvironment* guienv = m_device->getGUIEnvironment();
    if (!guienv) return;
    m_font_11 = guienv->getFont("assets/ui/font/font_ru_11.xml");
    m_font_14 = guienv->getFont("assets/ui/font/font_ru_14.xml");
    m_font_18 = guienv->getFont("assets/ui/font/font_ru_18.xml");
    irr::gui::IGUIFont* builtin = guienv->getBuiltInFont();
    if (!m_font_14) m_font_14 = builtin;
    if (!m_font_11) m_font_11 = m_font_14;
    if (!m_font_18) m_font_18 = m_font_14;
}

void GameHUD::build_static_textures() {
    get_portrait_texture("necro");
    get_portrait_texture("lich");
    get_portrait_texture("enemy");
    get_portrait_texture("boss");
    get_endcap_texture(false);
    get_endcap_texture(true);
    get_talent_backdrop_texture();
}

irr::video::ITexture* GameHUD::get_portrait_texture(const std::string& kind) {
    const std::string key = "portrait_" + kind;
    auto it = m_tex_cache.find(key);
    if (it != m_tex_cache.end()) return it->second;

    const int sz = 64;
    PixelCanvas32 cv(sz, sz, irr::video::SColor(0, 0, 0, 0));
    const bool is_lich = (kind == "lich");
    const bool is_enemy = (kind == "enemy");
    const bool is_boss = (kind == "boss");

    for (int py = 0; py < sz; ++py) {
        for (int px = 0; px < sz; ++px) {
            const float dx = (static_cast<float>(px) - 31.5f) / 31.0f;
            const float dy = (static_cast<float>(py) - 31.5f) / 31.0f;
            const float d = std::sqrt(dx * dx + dy * dy);
            if (d > 1.0f) continue;

            irr::video::SColor bg = color_f(0.11f, 0.09f, 0.17f, 1.0f);
            if (is_lich) bg = color_f(0.08f, 0.11f, 0.20f, 1.0f);
            else if (is_enemy) bg = color_f(0.18f, 0.06f, 0.06f, 1.0f);
            else if (is_boss) bg = color_f(0.24f, 0.07f, 0.04f, 1.0f);

            const float grad = clampf(1.0f - d * 0.75f, 0.0f, 1.0f);
            bg = lighten_col(bg, grad * 0.18f);

            if (is_enemy || is_boss) {
                if (is_boss && dy < -0.15f && std::abs(dx) > 0.34f && std::abs(dx) < 0.72f && dy > -0.82f) {
                    bg = color_f(0.68f, 0.56f, 0.36f, 1.0f);
                }
                const float f_dx = dx / 0.40f;
                const float f_dy = (dy + 0.02f) / 0.44f;
                if (f_dx * f_dx + f_dy * f_dy < 1.0f) {
                    bg = is_enemy ? color_f(0.56f, 0.36f, 0.28f, 1.0f) : color_f(0.42f, 0.20f, 0.16f, 1.0f);
                }
                if (std::abs(dx) < 0.22f && dy > 0.14f && dy < 0.30f) {
                    bg = color_f(0.14f, 0.04f, 0.05f, 1.0f);
                    if ((static_cast<int>((dx + 0.22f) * 28.0f) % 2 == 0) && dy < 0.22f) {
                        bg = color_f(0.92f, 0.88f, 0.78f, 1.0f);
                    }
                }
                const float e1 = (dx + 0.15f) * (dx + 0.15f) + (dy + 0.08f) * (dy + 0.08f);
                const float e2 = (dx - 0.15f) * (dx - 0.15f) + (dy + 0.08f) * (dy + 0.08f);
                if (e1 < 0.0065f || e2 < 0.0065f) {
                    bg = is_boss ? color_f(1.0f, 0.78f, 0.22f, 1.0f) : color_f(1.0f, 0.28f, 0.18f, 1.0f);
                }
            } else {
                if (dy > -0.68f && std::abs(dx) < (0.64f - std::max(0.0f, -dy) * 0.35f)) {
                    bg = is_lich ? color_f(0.14f, 0.17f, 0.25f, 1.0f) : color_f(0.22f, 0.14f, 0.30f, 1.0f);
                }
                const float f_dx = dx / 0.34f;
                const float f_dy = (dy + 0.06f) / 0.40f;
                if (f_dx * f_dx + f_dy * f_dy < 1.0f) {
                    bg = is_lich ? color_f(0.68f, 0.74f, 0.82f, 1.0f) : color_f(0.45f, 0.44f, 0.56f, 1.0f);
                }
                const float e1 = (dx + 0.13f) * (dx + 0.13f) + (dy + 0.06f) * (dy + 0.06f);
                const float e2 = (dx - 0.13f) * (dx - 0.13f) + (dy + 0.06f) * (dy + 0.06f);
                if (e1 < 0.0055f || e2 < 0.0055f) {
                    bg = is_lich ? color_f(0.32f, 0.88f, 1.0f, 1.0f) : color_f(0.76f, 0.46f, 1.0f, 1.0f);
                }
            }

            if (d > 0.90f) {
                bg = is_boss ? color_f(0.94f, 0.72f, 0.24f, 1.0f)
                             : (is_enemy ? color_f(0.82f, 0.28f, 0.24f, 1.0f) : color_f(0.84f, 0.66f, 0.28f, 1.0f));
            }
            cv.set_px(px, py, bg);
        }
    }
    irr::video::ITexture* tex = cv.upload(m_driver, key);
    m_tex_cache[key] = tex;
    return tex;
}

irr::video::ITexture* GameHUD::get_endcap_texture(bool right_side) {
    const std::string key = std::string("endcap_") + (right_side ? "r" : "l");
    auto it = m_tex_cache.find(key);
    if (it != m_tex_cache.end()) return it->second;

    const int w = 44, h = 64;
    PixelCanvas32 cv(w, h, irr::video::SColor(0, 0, 0, 0));
    for (int py = 0; py < h; ++py) {
        const float fy = static_cast<float>(py) / static_cast<float>(h);
        for (int px = 0; px < w; ++px) {
            float fx = static_cast<float>(px) / static_cast<float>(w);
            const float eff_px = right_side ? static_cast<float>(w - 1 - px) : static_cast<float>(px);
            if (right_side) fx = 1.0f - fx;
            const float edge_x = 0.16f + (1.0f - fy) * 0.28f + std::sin(fy * PI_F * 2.5f) * 0.08f;
            if (py >= 6 && eff_px >= edge_x * static_cast<float>(w)) {
                const float shade = 0.20f + 0.14f * (1.0f - fy) + ((px % 4 == 0 || py % 6 == 0) ? 0.12f : 0.0f);
                irr::video::SColor col = color_f(shade, shade * 1.02f, shade * 1.12f, 0.96f);
                if (eff_px <= edge_x * static_cast<float>(w) + 2.0f || py <= 8 || py >= h - 3) {
                    col = color_f(0.58f, 0.48f, 0.30f, 0.98f);
                }
                const float dx_e = fx - 0.64f;
                const float dy_e = fy - 0.34f;
                if (dx_e * dx_e + dy_e * dy_e < 0.005f) {
                    col = color_f(0.28f, 0.84f, 0.98f, 1.0f);
                }
                cv.set_px(px, py, col);
            }
        }
    }
    irr::video::ITexture* tex = cv.upload(m_driver, key);
    m_tex_cache[key] = tex;
    return tex;
}

irr::video::ITexture* GameHUD::get_talent_backdrop_texture() {
    const std::string key = "talent_bg_graveyard";
    auto it = m_tex_cache.find(key);
    if (it != m_tex_cache.end()) return it->second;

    const int w = 280, h = 225;
    PixelCanvas32 cv(w, h, color_f(0.04f, 0.07f, 0.12f, 1.0f));
    const float mx = static_cast<float>(w) * 0.68f;
    const float my = static_cast<float>(h) * 0.26f;
    for (int py = 0; py < h; ++py) {
        const float fy = static_cast<float>(py) / static_cast<float>(h);
        for (int px = 0; px < w; ++px) {
            const float fx = static_cast<float>(px) / static_cast<float>(w);
            irr::video::SColor col = lerp_color(color_f(0.04f, 0.07f, 0.12f, 1.0f), color_f(0.08f, 0.14f, 0.20f, 1.0f), clampf(fy * 1.1f, 0.0f, 1.0f));
            const float dm = std::hypot(static_cast<float>(px) - mx, static_cast<float>(py) - my);
            if (dm < 24.0f) {
                col = lerp_color(col, color_f(0.76f, 0.86f, 0.96f, 1.0f), 0.72f);
            } else if (dm < 72.0f) {
                const float halo = std::pow(1.0f - (dm - 24.0f) / 48.0f, 2.0f) * 0.26f;
                col = lerp_color(col, color_f(0.36f, 0.56f, 0.74f, 1.0f), halo);
            }
            const float hill_y = 0.72f + std::sin(fx * 9.0f) * 0.04f + std::cos(fx * 21.0f) * 0.02f;
            if (fy > hill_y) {
                col = lerp_color(col, color_f(0.03f, 0.05f, 0.08f, 1.0f), 0.75f);
            }
            if (fy > 0.62f && (std::abs(fx - 0.16f) < 0.022f || std::abs(fx - 0.84f) < 0.025f || (fy > 0.68f && std::abs(fx - 0.52f) < 0.018f))) {
                col = darken_col(col, 0.45f);
            }
            cv.set_px(px, py, col);
        }
    }
    irr::video::ITexture* tex = cv.upload(m_driver, key);
    m_tex_cache[key] = tex;
    return tex;
}

irr::video::ITexture* GameHUD::get_item_icon(const std::string& icon_key, irr::video::SColor accent) {
    char buf[128];
    snprintf(buf, sizeof(buf), "item_%s_%08X", icon_key.c_str(), accent.color);
    const std::string key(buf);
    auto it = m_tex_cache.find(key);
    if (it != m_tex_cache.end()) return it->second;

    PixelCanvas32 cv(32, 32, color_f(0.08f, 0.10f, 0.14f, 1.0f));
    cv.draw_bg_vignette(accent);

    if (icon_key == "staff") {
        cv.draw_line(7, 25, 22, 10, color_f(0.55f, 0.36f, 0.22f));
        cv.draw_line(8, 25, 23, 10, color_f(0.42f, 0.26f, 0.15f));
        cv.draw_circle(23, 9, 4, color_f(0.18f, 0.72f, 0.96f));
        cv.draw_circle(23, 9, 2, color_f(0.75f, 0.95f, 1.0f));
        cv.draw_rect(18, 12, 5, 2, color_f(0.85f, 0.72f, 0.30f));
    } else if (icon_key == "tome" || icon_key == "skull") {
        cv.draw_rect(8, 7, 16, 18, color_f(0.32f, 0.16f, 0.34f));
        cv.draw_rect(9, 8, 14, 16, color_f(0.46f, 0.24f, 0.48f));
        cv.draw_rect(8, 7, 3, 18, color_f(0.82f, 0.66f, 0.28f));
        cv.draw_circle(17, 15, 4, color_f(0.90f, 0.92f, 0.95f));
        cv.set_px_inset(15, 14, color_f(0.15f, 0.75f, 0.98f));
        cv.set_px_inset(19, 14, color_f(0.15f, 0.75f, 0.98f));
        cv.draw_rect(15, 18, 4, 2, color_f(0.80f, 0.82f, 0.85f));
    } else if (icon_key == "head") {
        cv.draw_circle(16, 14, 8, color_f(0.24f, 0.22f, 0.34f));
        cv.draw_rect(9, 14, 14, 11, color_f(0.24f, 0.22f, 0.34f));
        cv.draw_circle(16, 15, 5, color_f(0.08f, 0.08f, 0.12f));
        cv.set_px_inset(14, 15, color_f(0.22f, 0.85f, 0.98f));
        cv.set_px_inset(18, 15, color_f(0.22f, 0.85f, 0.98f));
        cv.draw_rect(15, 6, 2, 3, accent);
    } else if (icon_key == "shoulder") {
        cv.draw_circle(11, 16, 6, color_f(0.36f, 0.40f, 0.48f));
        cv.draw_circle(21, 16, 6, color_f(0.36f, 0.40f, 0.48f));
        cv.draw_line(7, 13, 5, 7, color_f(0.84f, 0.86f, 0.90f));
        cv.draw_line(25, 13, 27, 7, color_f(0.84f, 0.86f, 0.90f));
        cv.draw_rect(9, 14, 14, 4, accent);
    } else if (icon_key == "chest") {
        cv.draw_rect(8, 8, 16, 17, color_f(0.26f, 0.22f, 0.36f));
        cv.draw_rect(5, 9, 4, 9, color_f(0.22f, 0.18f, 0.30f));
        cv.draw_rect(23, 9, 4, 9, color_f(0.22f, 0.18f, 0.30f));
        cv.draw_rect(14, 9, 4, 15, accent);
        cv.draw_rect(12, 8, 8, 3, color_f(0.10f, 0.10f, 0.14f));
    } else if (icon_key == "hands") {
        cv.draw_rect(9, 11, 12, 13, color_f(0.38f, 0.42f, 0.50f));
        cv.draw_rect(9, 7, 2, 5, color_f(0.48f, 0.52f, 0.60f));
        cv.draw_rect(13, 6, 2, 6, color_f(0.48f, 0.52f, 0.60f));
        cv.draw_rect(17, 6, 2, 6, color_f(0.48f, 0.52f, 0.60f));
        cv.draw_rect(21, 13, 4, 5, color_f(0.48f, 0.52f, 0.60f));
        cv.draw_rect(9, 21, 12, 4, accent);
    } else if (icon_key == "waist") {
        cv.draw_rect(5, 13, 22, 6, color_f(0.44f, 0.30f, 0.20f));
        cv.draw_rect(12, 11, 8, 10, color_f(0.85f, 0.70f, 0.28f));
        cv.draw_rect(14, 13, 4, 6, accent);
    } else if (icon_key == "legs") {
        cv.draw_rect(9, 7, 14, 6, color_f(0.28f, 0.30f, 0.40f));
        cv.draw_rect(9, 13, 5, 13, color_f(0.24f, 0.26f, 0.36f));
        cv.draw_rect(18, 13, 5, 13, color_f(0.24f, 0.26f, 0.36f));
        cv.draw_rect(9, 17, 5, 2, accent);
        cv.draw_rect(18, 17, 5, 2, accent);
    } else if (icon_key == "feet") {
        cv.draw_rect(10, 8, 9, 12, color_f(0.34f, 0.24f, 0.18f));
        cv.draw_rect(10, 18, 15, 6, color_f(0.28f, 0.19f, 0.14f));
        cv.draw_rect(10, 8, 9, 3, accent);
    } else if (icon_key == "neck") {
        cv.draw_circle(16, 13, 7, color_f(0.82f, 0.70f, 0.32f));
        cv.draw_circle(16, 13, 5, color_f(0.08f, 0.10f, 0.14f));
        cv.draw_circle(16, 21, 4, accent);
        cv.draw_circle(16, 21, 2, color_f(0.95f, 0.98f, 1.0f));
    } else if (icon_key == "ring1" || icon_key == "ring2" || icon_key == "ring") {
        cv.draw_circle(16, 17, 7, color_f(0.85f, 0.72f, 0.30f));
        cv.draw_circle(16, 17, 4, color_f(0.08f, 0.10f, 0.14f));
        cv.draw_circle(16, 10, 3, accent);
        cv.set_px_inset(15, 9, color_f(1.0f, 1.0f, 1.0f));
    } else if (icon_key == "bag") {
        cv.draw_circle(16, 18, 8, color_f(0.50f, 0.34f, 0.20f));
        cv.draw_rect(11, 9, 10, 5, color_f(0.40f, 0.26f, 0.14f));
        cv.draw_rect(10, 12, 12, 2, accent);
        cv.draw_rect(14, 15, 4, 3, color_f(0.88f, 0.72f, 0.28f));
    } else if (icon_key == "potion_hp") {
        cv.draw_circle(16, 19, 7, color_f(0.82f, 0.16f, 0.22f));
        cv.draw_circle(14, 17, 2, color_f(0.98f, 0.65f, 0.68f));
        cv.draw_rect(13, 8, 6, 5, color_f(0.66f, 0.78f, 0.88f));
        cv.draw_rect(14, 6, 4, 2, color_f(0.58f, 0.42f, 0.24f));
    } else if (icon_key == "potion_mana") {
        cv.draw_circle(16, 19, 7, color_f(0.16f, 0.48f, 0.92f));
        cv.draw_circle(14, 17, 2, color_f(0.68f, 0.90f, 1.0f));
        cv.draw_rect(13, 8, 6, 5, color_f(0.66f, 0.78f, 0.88f));
        cv.draw_rect(14, 6, 4, 2, color_f(0.58f, 0.42f, 0.24f));
    } else if (icon_key == "scroll_power") {
        cv.draw_rect(9, 8, 14, 16, color_f(0.86f, 0.77f, 0.58f));
        cv.draw_rect(8, 7, 16, 3, color_f(0.68f, 0.52f, 0.30f));
        cv.draw_rect(8, 22, 16, 3, color_f(0.68f, 0.52f, 0.30f));
        cv.draw_circle(16, 16, 4, color_f(0.76f, 0.24f, 0.94f));
        cv.draw_line(13, 20, 19, 12, color_f(0.98f, 0.86f, 1.0f));
        cv.draw_line(14, 13, 19, 12, color_f(0.98f, 0.86f, 1.0f));
        cv.draw_line(19, 12, 18, 17, color_f(0.98f, 0.86f, 1.0f));
    } else if (icon_key == "scroll_armor") {
        cv.draw_rect(9, 8, 14, 16, color_f(0.86f, 0.77f, 0.58f));
        cv.draw_rect(8, 7, 16, 3, color_f(0.68f, 0.52f, 0.30f));
        cv.draw_rect(8, 22, 16, 3, color_f(0.68f, 0.52f, 0.30f));
        cv.draw_rect(12, 12, 8, 7, color_f(0.28f, 0.42f, 0.62f));
        cv.draw_rect(13, 18, 6, 2, color_f(0.28f, 0.42f, 0.62f));
        cv.draw_rect(14, 13, 4, 4, color_f(0.96f, 0.82f, 0.32f));
    } else if (icon_key == "scroll") {
        cv.draw_rect(9, 8, 14, 16, color_f(0.88f, 0.80f, 0.60f));
        cv.draw_rect(8, 7, 16, 3, color_f(0.70f, 0.56f, 0.34f));
        cv.draw_rect(8, 22, 16, 3, color_f(0.70f, 0.56f, 0.34f));
        cv.draw_circle(16, 16, 3, accent);
    } else {
        cv.draw_circle(16, 16, 6, accent);
    }

    irr::video::ITexture* tex = cv.upload(m_driver, key);
    m_tex_cache[key] = tex;
    return tex;
}

irr::video::ITexture* GameHUD::get_ability_icon(const std::string& ability_id, irr::video::SColor accent) {
    const std::string key = "ability_" + ability_id;
    auto it = m_tex_cache.find(key);
    if (it != m_tex_cache.end()) return it->second;

    PixelCanvas32 cv(32, 32, color_f(0.06f, 0.08f, 0.13f, 1.0f));
    cv.draw_bg_vignette(accent);

    if (ability_id == "summon_minion") {
        cv.draw_circle(16, 13, 6, color_f(0.84f, 0.90f, 0.94f));
        cv.draw_rect(12, 19, 8, 5, color_f(0.70f, 0.78f, 0.84f));
        cv.set_px_inset(14, 13, accent);
        cv.set_px_inset(18, 13, accent);
        cv.draw_line(7, 25, 25, 25, accent);
    } else if (ability_id == "summon_tank") {
        cv.draw_circle(16, 16, 8, color_f(0.28f, 0.38f, 0.50f));
        cv.draw_circle(16, 16, 6, color_f(0.18f, 0.26f, 0.36f));
        cv.draw_rect(14, 9, 4, 14, accent);
        cv.draw_rect(10, 14, 12, 4, color_f(0.86f, 0.92f, 0.98f));
    } else if (ability_id == "summon_mage") {
        cv.draw_line(9, 25, 21, 11, color_f(0.46f, 0.32f, 0.22f));
        cv.draw_circle(21, 10, 5, accent);
        cv.draw_circle(21, 10, 2, color_f(0.94f, 0.88f, 1.0f));
        cv.draw_circle(10, 11, 2, color_f(0.75f, 0.52f, 0.99f));
    } else if (ability_id == "summon_crossbow") {
        cv.draw_line(7, 16, 25, 16, color_f(0.84f, 0.72f, 0.38f));
        cv.draw_line(13, 7, 19, 16, accent);
        cv.draw_line(13, 25, 19, 16, accent);
        cv.draw_circle(24, 16, 2, color_f(0.95f, 1.0f, 0.96f));
    } else if (ability_id == "summon_squad") {
        for (int ox : {-6, 0, 6}) {
            cv.draw_circle(16 + ox, 13, 3, color_f(0.86f, 0.92f, 0.94f));
            cv.draw_rect(14 + ox, 17, 4, 6, accent);
        }
        cv.draw_rect(8, 25, 16, 2, color_f(0.96f, 0.80f, 0.32f));
    } else if (ability_id == "blue_skull") {
        cv.draw_circle(16, 15, 7, color_f(0.22f, 0.74f, 0.98f));
        cv.draw_circle(16, 14, 5, color_f(0.82f, 0.94f, 1.0f));
        cv.draw_rect(13, 19, 6, 4, color_f(0.70f, 0.86f, 0.96f));
        cv.set_px_inset(14, 14, color_f(0.06f, 0.22f, 0.45f));
        cv.set_px_inset(18, 14, color_f(0.06f, 0.22f, 0.45f));
    } else if (ability_id == "bone_blast") {
        for (int k = 0; k < 8; ++k) {
            const float a = (static_cast<float>(k) / 8.0f) * TAU_F;
            cv.draw_line(16, 16,
                         16 + static_cast<int>(std::lround(std::cos(a) * 10.0f)),
                         16 + static_cast<int>(std::lround(std::sin(a) * 10.0f)), accent);
        }
        cv.draw_circle(16, 16, 5, color_f(0.75f, 0.56f, 0.99f));
        cv.draw_circle(16, 16, 2, color_f(0.96f, 0.94f, 1.0f));
    } else if (ability_id == "bone_shield") {
        cv.draw_circle(16, 16, 9, color_f(0.45f, 0.52f, 0.62f));
        cv.draw_circle(16, 16, 6, color_f(0.18f, 0.22f, 0.30f));
        cv.draw_rect(11, 13, 10, 2, color_f(0.90f, 0.94f, 0.98f));
        cv.draw_rect(11, 17, 10, 2, color_f(0.90f, 0.94f, 0.98f));
        cv.draw_circle(16, 16, 2, color_f(0.28f, 0.82f, 1.0f));
    } else if (ability_id == "dark_heal") {
        cv.draw_rect(14, 7, 4, 18, color_f(0.26f, 0.92f, 0.52f));
        cv.draw_rect(7, 14, 18, 4, color_f(0.26f, 0.92f, 0.52f));
        cv.draw_circle(16, 16, 3, color_f(0.84f, 1.0f, 0.88f));
    } else if (ability_id == "recall_sanctuary") {
        cv.draw_circle(16, 16, 9, color_f(0.96f, 0.72f, 0.22f));
        cv.draw_circle(16, 16, 6, color_f(0.18f, 0.62f, 0.92f));
        cv.draw_circle(16, 16, 3, color_f(0.85f, 0.96f, 1.0f));
    } else if (ability_id == "attack_target") {
        cv.draw_line(7, 25, 24, 8, color_f(0.92f, 0.94f, 0.98f));
        cv.draw_line(8, 25, 25, 8, accent);
        cv.draw_line(25, 25, 8, 8, color_f(0.92f, 0.94f, 0.98f));
        cv.draw_line(24, 25, 7, 8, accent);
        cv.draw_rect(8, 20, 4, 4, color_f(0.86f, 0.68f, 0.28f));
        cv.draw_rect(20, 20, 4, 4, color_f(0.86f, 0.68f, 0.28f));
        cv.draw_circle(16, 16, 2, color_f(1.0f, 0.34f, 0.26f));
    } else if (ability_id == "auto_attack") {
        cv.draw_line(7, 24, 23, 8, color_f(0.68f, 0.48f, 0.26f));
        cv.draw_line(8, 25, 24, 9, color_f(0.86f, 0.68f, 0.32f));
        cv.draw_circle(23, 9, 4, accent);
        cv.draw_circle(23, 9, 2, color_f(0.98f, 0.96f, 0.78f));
        cv.draw_circle(11, 21, 3, color_f(0.38f, 0.92f, 0.72f));
    } else if (ability_id == "curse_weakness") {
        cv.draw_circle(16, 16, 8, color_f(0.24f, 0.42f, 0.14f));
        cv.draw_circle(16, 15, 5, accent);
        cv.draw_line(9, 23, 23, 9, color_f(0.12f, 0.14f, 0.10f));
        cv.draw_circle(16, 15, 2, color_f(0.94f, 1.0f, 0.66f));
    } else if (ability_id == "corpse_explosion") {
        for (int k = 0; k < 8; ++k) {
            const float a = (static_cast<float>(k) / 8.0f) * TAU_F;
            cv.draw_line(16, 16,
                         16 + static_cast<int>(std::lround(std::cos(a) * 11.0f)),
                         16 + static_cast<int>(std::lround(std::sin(a) * 11.0f)), color_f(0.98f, 0.56f, 0.18f));
        }
        cv.draw_circle(16, 16, 6, accent);
        cv.draw_circle(16, 15, 3, color_f(1.0f, 0.92f, 0.68f));
    } else if (ability_id == "death_grip") {
        cv.draw_line(6, 20, 14, 15, accent);
        cv.draw_line(6, 12, 14, 15, accent);
        cv.draw_rect(14, 11, 11, 9, color_f(0.26f, 0.52f, 0.76f));
        cv.draw_rect(16, 8, 2, 5, accent);
        cv.draw_rect(20, 7, 2, 6, accent);
        cv.draw_rect(24, 9, 2, 5, accent);
    } else if (ability_id == "blood_frenzy") {
        cv.draw_circle(16, 17, 8, color_f(0.68f, 0.10f, 0.18f));
        cv.draw_circle(16, 15, 5, accent);
        cv.draw_line(16, 6, 13, 14, color_f(1.0f, 0.72f, 0.62f));
        cv.draw_line(16, 6, 19, 14, color_f(1.0f, 0.72f, 0.62f));
    } else {
        cv.draw_circle(16, 16, 7, accent);
    }

    irr::video::ITexture* tex = cv.upload(m_driver, key);
    m_tex_cache[key] = tex;
    return tex;
}

irr::video::ITexture* GameHUD::get_talent_icon(const std::string& talent_id, irr::video::SColor branch_col) {
    const std::string key = "talent_" + talent_id;
    auto it = m_tex_cache.find(key);
    if (it != m_tex_cache.end()) return it->second;

    if (m_driver) {
        const std::string path = "assets/ui/talents/" + talent_id + ".png";
        const bool old_mip = m_driver->getTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS);
        m_driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, false);
        irr::video::ITexture* loaded = m_driver->getTexture(path.c_str());
        m_driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, old_mip);
        if (loaded) {
            m_tex_cache[key] = loaded;
            return loaded;
        }
    }

    PixelCanvas32 cv(32, 32, color_f(0.07f, 0.09f, 0.14f, 1.0f));
    cv.draw_bg_vignette(branch_col);
    cv.draw_circle(16, 16, 7, branch_col);
    irr::video::ITexture* tex = cv.upload(m_driver, key);
    m_tex_cache[key] = tex;
    return tex;
}

void GameHUD::draw_panel(const irr::core::recti& r, irr::video::SColor bg, irr::video::SColor border, int border_w) {
    if (!m_driver) return;
    // Soft outer drop shadow
    m_driver->draw2DRectangle(
        irr::video::SColor(135, 0, 0, 0),
        irr::core::recti(r.UpperLeftCorner.X + 2, r.UpperLeftCorner.Y + 2, r.LowerRightCorner.X + 3, r.LowerRightCorner.Y + 3)
    );
    m_driver->draw2DRectangle(bg, r);
    for (int i = 0; i < border_w; ++i) {
        irr::core::recti b(r.UpperLeftCorner.X + i, r.UpperLeftCorner.Y + i,
                           r.LowerRightCorner.X - i, r.LowerRightCorner.Y - i);
        m_driver->draw2DRectangleOutline(b, (i == 0) ? border : darken_col(border, 0.35f));
    }
}

void GameHUD::draw_bar(const irr::core::recti& r, float frac, irr::video::SColor fill, irr::video::SColor bg, irr::video::SColor border,
                       const std::string& label, irr::gui::IGUIFont* font) {
    if (!m_driver) return;
    m_driver->draw2DRectangle(bg, r);
    const int inner_w = std::max(0, r.getWidth() - 2);
    const int fill_w = static_cast<int>(std::lround(static_cast<float>(inner_w) * clampf(frac, 0.0f, 1.0f)));
    if (fill_w > 0 && r.getHeight() > 2) {
        const irr::core::recti fr(r.UpperLeftCorner.X + 1, r.UpperLeftCorner.Y + 1,
                                  r.UpperLeftCorner.X + 1 + fill_w, r.LowerRightCorner.Y - 1);
        m_driver->draw2DRectangle(fr, lighten_col(fill, 0.16f), lighten_col(fill, 0.16f),
                                  darken_col(fill, 0.20f), darken_col(fill, 0.20f));
    }
    m_driver->draw2DRectangleOutline(r, border);
    if (!label.empty() && font) {
        draw_text(font, label, r, irr::video::SColor(255, 246, 250, 248), true, true, true);
    }
}

void GameHUD::draw_text(irr::gui::IGUIFont* font, const std::string& utf8, const irr::core::recti& r, irr::video::SColor col,
                        bool hcenter, bool vcenter, bool shadow, const irr::core::recti* clip) {
    if (!font || utf8.empty()) return;
    const irr::core::stringw w = to_irr_wstr(utf8);
    if (shadow) {
        irr::core::recti sr = r;
        sr.UpperLeftCorner.X += 1;
        sr.UpperLeftCorner.Y += 1;
        sr.LowerRightCorner.X += 1;
        sr.LowerRightCorner.Y += 1;
        font->draw(w, sr, irr::video::SColor(col.getAlpha(), 6, 8, 12), hcenter, vcenter, clip);
    }
    font->draw(w, r, col, hcenter, vcenter, clip);
}

void GameHUD::draw_circle_filled(int cx, int cy, int rad, irr::video::SColor col, const irr::core::recti* clip) {
    if (!m_driver || rad <= 0) return;
    const int r2 = rad * rad;
    for (int dy = -rad; dy <= rad; ++dy) {
        const int py = cy + dy;
        const int dx = static_cast<int>(std::sqrt(static_cast<double>(std::max(0, r2 - dy * dy))));
        irr::core::recti span(cx - dx, py, cx + dx + 1, py + 1);
        if (clip) span.clipAgainst(*clip);
        if (span.getWidth() > 0 && span.getHeight() > 0) {
            m_driver->draw2DRectangle(col, span);
        }
    }
}

void GameHUD::draw_circle_outline(int cx, int cy, int rad, irr::video::SColor col, int segments) {
    if (!m_driver || rad <= 0) return;
    for (int i = 0; i < segments; ++i) {
        const float a0 = (static_cast<float>(i) / static_cast<float>(segments)) * TAU_F;
        const float a1 = (static_cast<float>(i + 1) / static_cast<float>(segments)) * TAU_F;
        m_driver->draw2DLine(
            irr::core::position2di(cx + static_cast<int>(std::lround(std::cos(a0) * rad)),
                                   cy + static_cast<int>(std::lround(std::sin(a0) * rad))),
            irr::core::position2di(cx + static_cast<int>(std::lround(std::cos(a1) * rad)),
                                   cy + static_cast<int>(std::lround(std::sin(a1) * rad))),
            col
        );
    }
}

void GameHUD::draw_icon(irr::video::ITexture* tex, const irr::core::recti& dest, irr::video::SColor tint, const irr::core::recti* clip, bool use_alpha) {
    if (!m_driver || !tex) return;
    const irr::core::dimension2du tsz = tex->getOriginalSize();
    const irr::core::recti src(0, 0, static_cast<irr::s32>(tsz.Width), static_cast<irr::s32>(tsz.Height));
    const irr::video::SColor cols[4] = {tint, tint, tint, tint};
    m_driver->draw2DImage(tex, dest, src, clip, cols, use_alpha);
}

bool GameHUD::make_button(const irr::core::recti& r, const std::string& text, irr::video::SColor accent,
                          std::function<void()> on_click, irr::gui::IGUIFont* font, bool disabled,
                          irr::video::SColor bg_override) {
    const bool hovered = !disabled && pt_in_rect(m_mouse_x, m_mouse_y, r);
    irr::video::SColor bg = (bg_override.getAlpha() > 0) ? bg_override : color_f(0.08f, 0.11f, 0.17f, 0.94f);
    irr::video::SColor bd = accent;
    if (disabled) {
        bg = color_f(0.05f, 0.06f, 0.09f, 0.72f);
        bd = color_f(0.25f, 0.28f, 0.34f, 0.9f);
    } else if (hovered) {
        bg = lighten_col(bg, 0.14f);
        bd = lighten_col(accent, 0.25f);
    }
    draw_panel(r, bg, bd, 2);

    irr::gui::IGUIFont* f = font ? font : m_font_11;
    const irr::video::SColor tc = disabled ? color_f(0.45f, 0.48f, 0.54f, 1.0f) : color_f(0.95f, 0.92f, 0.80f, 1.0f);
    auto lines = split_lines(text);
    if (lines.size() <= 1) {
        draw_text(f, text, r, tc, true, true, true);
    } else {
        const int row_h = r.getHeight() / static_cast<int>(lines.size());
        for (size_t i = 0; i < lines.size(); ++i) {
            const irr::core::recti lr(r.UpperLeftCorner.X, r.UpperLeftCorner.Y + static_cast<int>(i) * row_h,
                                      r.LowerRightCorner.X, r.UpperLeftCorner.Y + static_cast<int>(i + 1) * row_h);
            draw_text(f, lines[i], lr, tc, true, true, true);
        }
    }

    if (!disabled && on_click) {
        m_click_zones.push_back(ClickZone{r, std::move(on_click), nullptr, nullptr});
    }
    return hovered;
}

void GameHUD::update(float delta) {
    m_frame_delta = delta;
    m_ui_time += delta;
    if (m_toast_timer > 0.0f) {
        m_toast_timer -= delta;
        if (m_toast_timer <= 0.0f) m_toast_text.clear();
    }

    if (m_world) {
        auto toasts = m_world->consume_pending_toasts();
        if (!toasts.empty()) {
            m_toast_text = toasts.back();
            m_toast_timer = 3.2f;
        }
        if (m_world->pop_shop_open_request()) {
            release_mouse_look();
            m_modal = HudModal::Shop;
            m_shop_scroll_row = 0;
        }
        if (m_world->pop_char_equip_anim_trigger()) {
            // Handled automatically by GameWorld::m_rtt_approve_timer
        }
    }
}

void GameHUD::render() {
    if (!m_driver || !m_world) return;
    const irr::core::dimension2du ssz = m_driver->getScreenSize();
    const int sw = static_cast<int>(ssz.Width);
    const int sh = static_cast<int>(ssz.Height);
    if (sw <= 10 || sh <= 10) return;

    m_click_zones.clear();
    m_blocking_rects.clear();
    m_tooltip.visible = false;

    render_world_nameplates(sw, sh);
    render_player_and_target_frames(sw, sh);
    render_minimap(sw, sh);
    render_buff_bar(sw);
    render_chat_log(sw, sh);
    render_action_bar(sw, sh);
    render_micro_menu(sw, sh);
    render_toast(sw, sh);

    switch (m_modal) {
        case HudModal::Inventory: render_modal_inventory(sw, sh); break;
        case HudModal::Talents:   render_modal_talents(sw, sh); break;
        case HudModal::Spellbook: render_modal_spellbook(sw, sh); break;
        case HudModal::WorldMap:  render_modal_world_map(sw, sh); break;
        case HudModal::Shop:      render_modal_shop(sw, sh); break;
        case HudModal::Settings:  render_modal_settings(sw, sh); break;
        case HudModal::None: break;
    }

    render_tooltip(sw, sh);
    render_drag_preview();
}

void GameHUD::render_world_nameplates(int sw, int sh) {
    if (!m_smgr || !m_world) return;
    irr::scene::ICameraSceneNode* cam = m_smgr->getActiveCamera();
    if (!cam) return;
    irr::scene::ISceneCollisionManager* coll = m_smgr->getSceneCollisionManager();
    if (!coll) return;

    const irr::core::vector3df cam_pos = cam->getAbsolutePosition();
    irr::core::vector3df cam_fwd = cam->getTarget() - cam_pos;
    if (cam_fwd.getLengthSQ() < 0.001f) return;
    cam_fwd.normalize();

    const irr::core::vector3df ppos = m_world->get_player_pos();

    // Player floating nameplate
    {
        const irr::core::vector3df np_pos = ppos + irr::core::vector3df(0.0f, 2.35f, 0.0f);
        if ((np_pos - cam_pos).dotProduct(cam_fwd) > 0.4f) {
            const irr::core::position2di sp = coll->getScreenCoordinatesFrom3DPosition(np_pos, cam);
            if (sp.X > -80 && sp.X < sw + 80 && sp.Y > 10 && sp.Y < sh - 20) {
                char buf[64];
                snprintf(buf, sizeof(buf), "Некромант\n<Ур. %d>", m_world->get_level());
                const std::vector<std::string> lines = split_lines(buf);
                draw_text(m_font_14, lines[0], make_rect(sp.X - 90, sp.Y - 30, 180, 16), color_f(0.32f, 0.96f, 0.56f), true, true, true);
                draw_text(m_font_11, lines[1], make_rect(sp.X - 90, sp.Y - 15, 180, 14), color_f(0.68f, 0.96f, 0.78f), true, true, true);
            }
        }
    }

    // Quartermaster Morgain NPC nameplate
    {
        const irr::core::vector3df mpos = m_world->get_merchant_pos();
        const float d_sq = (mpos - ppos).getLengthSQ();
        if (d_sq < 26.0f * 26.0f) {
            const irr::core::vector3df np_pos = mpos + irr::core::vector3df(0.0f, 2.45f, 0.0f);
            if ((np_pos - cam_pos).dotProduct(cam_fwd) > 0.4f) {
                const irr::core::position2di sp = coll->getScreenCoordinatesFrom3DPosition(np_pos, cam);
                if (sp.X > -120 && sp.X < sw + 120 && sp.Y > 10 && sp.Y < sh - 20) {
                    draw_text(m_font_14, "Интендант Моргрейн", make_rect(sp.X - 120, sp.Y - 30, 240, 16), color_f(0.99f, 0.86f, 0.36f), true, true, true);
                    draw_text(m_font_11, "<Торговец и Заточка · ЛКМ>", make_rect(sp.X - 120, sp.Y - 14, 240, 14), color_f(0.28f, 0.88f, 0.98f), true, true, true);
                }
            }
        }
    }

    // Nearby enemies nameplates
    const EnemyUnit* sel = m_world->get_selected_target();
    const auto& enemies = m_world->get_enemies();
    for (int e_idx : m_world->get_active_enemy_indices()) {
        if (e_idx < 0 || e_idx >= static_cast<int>(enemies.size())) continue;
        const EnemyUnit& e = enemies[static_cast<size_t>(e_idx)];
        if (e.dead || e.is_culled) continue;
        const float max_d = (e.is_boss || e.is_miniboss) ? 55.0f : 36.0f;
        if ((e.pos - ppos).getLengthSQ() > max_d * max_d) continue;

        const irr::core::vector3df head_pos = e.pos + irr::core::vector3df(0.0f, e.target_height + e.hover_offset + 0.55f, 0.0f);
        if ((head_pos - cam_pos).dotProduct(cam_fwd) <= 0.5f) continue;

        const irr::core::position2di sp = coll->getScreenCoordinatesFrom3DPosition(head_pos, cam);
        if (sp.X < -100 || sp.X > sw + 100 || sp.Y < 16 || sp.Y > sh - 40) continue;

        const bool is_sel = (sel && sel->id == e.id);
        char lbl[96];
        snprintf(lbl, sizeof(lbl), "%s <Ур. %d>", e.enemy_name.c_str(), e.mob_level);
        const irr::video::SColor name_col = (e.is_boss || e.is_miniboss) ? color_f(1.0f, 0.78f, 0.24f) : color_f(0.98f, 0.42f, 0.36f);
        draw_text(m_font_11, lbl, make_rect(sp.X - 110, sp.Y - 22, 220, 14), name_col, true, true, true);

        const int bar_w = (e.is_boss || e.is_miniboss) ? 104 : 74;
        const int bar_h = (e.is_boss || e.is_miniboss) ? 8 : 6;
        const irr::video::SColor bcol = is_sel ? color_f(0.99f, 0.88f, 0.28f) : ((e.is_boss || e.is_miniboss) ? color_f(0.88f, 0.62f, 0.16f) : color_f(0.18f, 0.08f, 0.08f));
        const irr::video::SColor fill_c = (e.is_boss || e.is_miniboss) ? color_f(0.92f, 0.48f, 0.12f) : color_f(0.86f, 0.18f, 0.18f);
        draw_bar(make_rect(sp.X - bar_w / 2, sp.Y - 6, bar_w, bar_h), e.hp / std::max(1.0f, e.max_hp),
                 fill_c, color_f(0.06f, 0.04f, 0.05f, 0.88f), bcol, "", nullptr);
    }

    // Loot pickups labels
    for (const auto& lp : m_world->get_pickups()) {
        if (lp.collected) continue;
        if ((lp.pos - ppos).getLengthSQ() > 28.0f * 28.0f) continue;
        const irr::core::vector3df top = lp.pos + irr::core::vector3df(0.0f, 1.0f, 0.0f);
        if ((top - cam_pos).dotProduct(cam_fwd) <= 0.5f) continue;
        const irr::core::position2di sp = coll->getScreenCoordinatesFrom3DPosition(top, cam);
        if (sp.X < -100 || sp.X > sw + 100 || sp.Y < 16 || sp.Y > sh - 40) continue;
        draw_text(m_font_11, lp.label, make_rect(sp.X - 95, sp.Y - 12, 190, 14), lp.color, true, true, true);
    }

    // Floating combat damage numbers
    for (const auto& ft : m_world->get_floating_texts()) {
        const float dur = std::max(0.1f, ft.duration);
        const float prog = clampf(ft.age / dur, 0.0f, 1.0f);
        const irr::core::vector3df wp = ft.world_pos + irr::core::vector3df(ft.drift_x * prog, ft.age * 1.45f, 0.0f);
        if ((wp - cam_pos).dotProduct(cam_fwd) <= 0.35f) continue;
        const irr::core::position2di sp = coll->getScreenCoordinatesFrom3DPosition(wp, cam);
        if (sp.X < -80 || sp.X > sw + 80 || sp.Y < 8 || sp.Y > sh - 20) continue;

        irr::u32 alpha = 255;
        if (prog > 0.65f) {
            alpha = static_cast<irr::u32>(clampi(static_cast<int>(std::lround(255.0f * (1.0f - (prog - 0.65f) / 0.35f))), 0, 255));
        }
        if (alpha == 0) continue;
        const irr::video::SColor col(alpha, ft.color.getRed(), ft.color.getGreen(), ft.color.getBlue());
        irr::gui::IGUIFont* f = ft.is_crit ? m_font_18 : m_font_14;
        draw_text(f, ft.text, make_rect(sp.X - 80, sp.Y - 16, 160, 28), col, true, true, true);
    }
}

void GameHUD::render_player_and_target_frames(int, int sh) {
    auto R = [](int x, int y, int w, int h) { return make_rect(static_cast<int>(std::lround(x * 0.7f)), static_cast<int>(std::lround(y * 0.7f)), static_cast<int>(std::lround(w * 0.7f)), static_cast<int>(std::lround(h * 0.7f))); };
    // Player Unit Frame (top-left)
    const irr::core::recti pf = R(14, 14, 276, 78);
    draw_panel(pf, color_f(0.06f, 0.07f, 0.11f, 0.92f), color_f(0.68f, 0.54f, 0.24f), 2);
    m_blocking_rects.push_back(pf);

    draw_panel(R(22, 22, 58, 58), color_f(0.04f, 0.05f, 0.08f), color_f(0.86f, 0.68f, 0.28f), 2);
    irr::video::ITexture* player_portrait = m_world->get_player_portrait_tex();
    if (!player_portrait) player_portrait = get_portrait_texture("necro");
    draw_icon(player_portrait, R(24, 24, 54, 54), irr::video::SColor(255, 255, 255, 255), nullptr, false);

    const irr::core::recti lvl_box = R(18, 60, 24, 24);
    draw_panel(lvl_box, color_f(0.09f, 0.08f, 0.11f, 0.98f), color_f(0.92f, 0.72f, 0.26f), 2);
    draw_text(m_font_11, std::to_string(m_world->get_level()), lvl_box, color_f(0.99f, 0.88f, 0.42f), true, true);

    char name_buf[96];
    if (m_world->get_level() >= m_world->get_max_level()) {
        snprintf(name_buf, sizeof(name_buf), "Некромант *");
    } else {
        snprintf(name_buf, sizeof(name_buf), "Некромант · Убито: %d", m_world->get_kills());
    }
    draw_text(m_font_11, name_buf, R(88, 20, 194, 18), color_f(0.98f, 0.86f, 0.44f), false, true);

    char hp_buf[64], mp_buf[64];
    snprintf(hp_buf, sizeof(hp_buf), "%d / %d", static_cast<int>(std::lround(m_world->get_hp())), static_cast<int>(std::lround(m_world->get_max_hp())));
    snprintf(mp_buf, sizeof(mp_buf), "%d / %d", static_cast<int>(std::lround(m_world->get_mana())), static_cast<int>(std::lround(m_world->get_max_mana())));

    draw_bar(R(88, 41, 192, 19), m_world->get_hp() / std::max(1.0f, m_world->get_max_hp()),
             color_f(0.14f, 0.72f, 0.24f), color_f(0.05f, 0.07f, 0.11f, 0.92f), color_f(0.32f, 0.46f, 0.34f), hp_buf, m_font_11);
    draw_bar(R(88, 63, 192, 16), m_world->get_mana() / std::max(1.0f, m_world->get_max_mana()),
             color_f(0.12f, 0.45f, 0.90f), color_f(0.05f, 0.07f, 0.11f, 0.92f), color_f(0.26f, 0.38f, 0.56f), mp_buf, m_font_11);

    // Target Enemy Unit Frame
    if (const EnemyUnit* tgt = m_world->get_selected_target()) {
        const bool is_b = (tgt->is_boss || tgt->is_miniboss);
        const irr::core::recti tf = R(304, 14, 272, 78);
        draw_panel(tf, color_f(0.08f, 0.06f, 0.08f, 0.92f),
                   is_b ? color_f(0.96f, 0.72f, 0.22f) : color_f(0.76f, 0.34f, 0.24f), 2);
        m_blocking_rects.push_back(tf);

        std::string tier_tag;
        irr::video::SColor tier_c = color_f(0.84f, 0.86f, 0.90f);
        if (tgt->tier == "boss") { tier_tag = "БОСС"; tier_c = color_f(0.99f, 0.78f, 0.24f); }
        else if (tgt->tier == "miniboss") { tier_tag = "ЭЛ. БОСС"; tier_c = color_f(0.99f, 0.78f, 0.24f); }
        else if (tgt->tier == "elite") { tier_tag = "Элита"; tier_c = color_f(0.84f, 0.68f, 0.98f); }
        else if (tgt->tier == "heavy") { tier_tag = "Боец"; }

        const irr::core::recti name_r = R(314, 21, tier_tag.empty() ? 190 : 126, 18);
        std::string disp_name = tgt->enemy_name;
        if (m_font_11 && !disp_name.empty()) {
            const irr::u32 max_w = static_cast<irr::u32>(std::max(24, name_r.getWidth()));
            if (m_font_11->getDimension(to_irr_wstr(disp_name).c_str()).Width > max_w) {
                while (!disp_name.empty()) {
                    while (!disp_name.empty() && (static_cast<unsigned char>(disp_name.back()) & 0xC0) == 0x80) {
                        disp_name.pop_back();
                    }
                    if (!disp_name.empty()) disp_name.pop_back();
                    if (disp_name.empty() ||
                        m_font_11->getDimension(to_irr_wstr(disp_name + "...").c_str()).Width <= max_w) {
                        break;
                    }
                }
                if (!disp_name.empty()) disp_name += "...";
            }
        }
        draw_text(m_font_11, disp_name, name_r, color_f(0.99f, 0.72f, 0.62f), false, true, true, &name_r);
        if (!tier_tag.empty()) {
            const irr::core::recti tier_r = R(444, 22, 62, 16);
            draw_text(m_font_11, tier_tag, tier_r, tier_c, true, true, true, &tier_r);
        }

        char thp_buf[64];
        snprintf(thp_buf, sizeof(thp_buf), "%d / %d", static_cast<int>(std::lround(std::max(0.0f, tgt->hp))),
                      static_cast<int>(std::lround(std::max(1.0f, tgt->max_hp))));
        draw_bar(R(314, 46, 190, 22), std::max(0.0f, tgt->hp) / std::max(1.0f, tgt->max_hp),
                 color_f(0.80f, 0.16f, 0.18f), color_f(0.06f, 0.04f, 0.06f, 0.92f), color_f(0.50f, 0.24f, 0.24f), thp_buf, m_font_11);

        draw_panel(R(512, 22, 56, 56), color_f(0.05f, 0.04f, 0.06f),
                   is_b ? color_f(0.96f, 0.72f, 0.22f) : color_f(0.82f, 0.34f, 0.28f), 2);
        irr::video::ITexture* target_portrait = m_world->get_monster_portrait_tex(tgt->variant_id, is_b);
        if (!target_portrait) target_portrait = get_portrait_texture(is_b ? "boss" : "enemy");
        draw_icon(target_portrait, R(514, 24, 52, 52), irr::video::SColor(255, 255, 255, 255), nullptr, false);

        const irr::core::recti t_lvl = R(546, 60, 24, 24);
        draw_panel(t_lvl, color_f(0.10f, 0.06f, 0.07f, 0.98f), color_f(0.92f, 0.72f, 0.26f), 2);
        draw_text(m_font_11, std::to_string(tgt->mob_level), t_lvl, color_f(0.99f, 0.86f, 0.42f), true, true);
    }

    // Compact Minion Health Table directly below Necromancer portrait frame
    const auto& minions = m_world->get_minions();
    if (!minions.empty()) {
        const int sel_minion_id = m_world->get_selected_minion_id();
        const int card_w = 114;
        const int card_h = 26;
        const int gap_x = 4;
        const int gap_y = 3;
        const int start_x = pf.UpperLeftCorner.X;
        const int start_y = pf.LowerRightCorner.Y + 6;
        const int max_bottom = sh - 134;
        const int max_rows = std::max(1, (max_bottom - start_y) / (card_h + gap_y));

        for (size_t i = 0; i < minions.size(); ++i) {
            const int idx = static_cast<int>(i);
            const int col = idx % 2;
            const int row = idx / 2;
            int cx = start_x + col * (card_w + gap_x);
            int cy = start_y + row * (card_h + gap_y);
            if (row >= max_rows) {
                const int overflow = idx - max_rows * 2;
                const int extra_col = 2 + (overflow / std::max(1, max_rows));
                const int extra_row = overflow % std::max(1, max_rows);
                cx = start_x + extra_col * (card_w + gap_x);
                cy = start_y + extra_row * (card_h + gap_y);
            }
            const MinionUnit& u = minions[i];
            const irr::core::recti cr = make_rect(cx, cy, card_w, card_h);
            const bool is_sel = (u.id == sel_minion_id);

            std::string ab_id = "summon_minion";
            std::string short_lbl = "Скелет";
            irr::video::SColor accent = color_f(0.18f, 0.83f, 0.75f);
            if (u.unit_type == "tank") {
                ab_id = "summon_tank";
                short_lbl = "Танк";
                accent = color_f(0.22f, 0.74f, 0.97f);
            } else if (u.unit_type == "mage") {
                ab_id = "summon_mage";
                short_lbl = "Маг";
                accent = color_f(0.75f, 0.52f, 0.99f);
            } else if (u.unit_type == "crossbow") {
                ab_id = "summon_crossbow";
                short_lbl = "Стрел.";
                accent = color_f(0.20f, 0.83f, 0.60f);
            }

            const irr::video::SColor border_c = is_sel ? color_f(0.99f, 0.86f, 0.30f) : darken_col(accent, 0.25f);
            const irr::video::SColor bg_c = is_sel ? color_f(0.10f, 0.14f, 0.20f, 0.94f) : color_f(0.05f, 0.07f, 0.11f, 0.88f);
            draw_panel(cr, bg_c, border_c, is_sel ? 2 : 1);
            m_blocking_rects.push_back(cr);

            draw_icon(get_ability_icon(ab_id, accent), make_rect(cx + 3, cy + 3, 20, 20));

            char title_buf[32];
            snprintf(title_buf, sizeof(title_buf), "%s #%d", short_lbl.c_str(), idx + 1);
            draw_text(m_font_11, title_buf, make_rect(cx + 26, cy + 1, card_w - 29, 12),
                      is_sel ? color_f(0.99f, 0.90f, 0.45f) : color_f(0.90f, 0.93f, 0.97f), false, true);

            char mhp_buf[32];
            snprintf(mhp_buf, sizeof(mhp_buf), "%d/%d",
                     static_cast<int>(std::lround(std::max(0.0f, u.hp))),
                     static_cast<int>(std::lround(std::max(1.0f, u.max_hp))));
            draw_bar(make_rect(cx + 26, cy + 14, card_w - 29, 10),
                     std::max(0.0f, u.hp) / std::max(1.0f, u.max_hp),
                     color_f(0.14f, 0.72f, 0.26f), color_f(0.04f, 0.06f, 0.09f, 0.94f),
                     color_f(0.28f, 0.42f, 0.34f), mhp_buf, m_font_11);

            const int mid = u.id;
            m_click_zones.push_back(ClickZone{
                cr,
                [this, mid]() { m_world->select_minion(mid); },
                nullptr,
                nullptr
            });
        }
    }
}

void GameHUD::render_buff_bar(int sw) {
    if (!m_world) return;
    const std::vector<ActiveBuffDisplay> buffs = m_world->get_active_buffs();
    if (buffs.empty()) return;

    const int panel_w = 226;
    const int minimap_x0 = sw - panel_w - 12;
    const int slot_sz = 34;
    const int gap = 6;
    const int max_slots = std::min(4, static_cast<int>(buffs.size()));

    for (int i = 0; i < max_slots; ++i) {
        const ActiveBuffDisplay& b = buffs[static_cast<size_t>(i)];
        const int bx = (minimap_x0 - 10 - slot_sz) - i * (slot_sz + gap);
        const int by = 10;
        const irr::core::recti icon_r = make_rect(bx, by, slot_sz, slot_sz);
        draw_panel(icon_r, color_f(0.05f, 0.07f, 0.12f, 0.94f), b.accent, 2);
        m_blocking_rects.push_back(icon_r);

        irr::video::ITexture* tex = (b.id == "bone_shield" || b.id == "blood_frenzy")
            ? get_ability_icon(b.id, b.accent)
            : get_item_icon(b.id, b.accent);
        draw_icon(tex, make_rect(bx + 3, by + 3, slot_sz - 6, slot_sz - 6));

        const int rem_sec = std::max(1, static_cast<int>(std::ceil(b.remaining_sec)));
        char tbuf[16];
        snprintf(tbuf, sizeof(tbuf), "%dс", rem_sec);
        const irr::core::recti time_r = make_rect(bx, by + slot_sz + 2, slot_sz, 14);
        draw_panel(time_r, color_f(0.04f, 0.06f, 0.10f, 0.92f), darken_col(b.accent, 0.35f), 1);
        draw_text(m_font_11, tbuf, time_r, color_f(0.96f, 0.94f, 0.80f), true, true);
        m_blocking_rects.push_back(time_r);

        const irr::core::recti hit_r = make_rect(bx, by, slot_sz, slot_sz + 16);
        m_click_zones.push_back(ClickZone{
            hit_r,
            nullptr,
            nullptr,
            [this, b, rem_sec]() {
                m_tooltip = TooltipData{};
                m_tooltip.visible = true;
                m_tooltip.border_col = b.accent;
                m_tooltip.title_col = lighten_col(b.accent, 0.30f);
                m_tooltip.title = b.name;
                m_tooltip.sub = "Активное усиление · Осталось " + std::to_string(rem_sec) + " сек.";
                m_tooltip.stats = b.desc;
            }
        });
    }
}

void GameHUD::render_minimap(int sw, int) {
    const int panel_w = 226;
    const int x0 = sw - panel_w - 12;
    const irr::core::vector3df ppos = m_world->get_player_pos();
    const float r = std::hypot(ppos.X, ppos.Z);
    const ZoneRadiusInfo zinfo = WorldData::get_zone_info_by_radius(r);

    // Unified gothic bezel plaque for Zone title with crisp clipping
    const irr::core::recti plaque(x0, 10, sw - 12, 34);
    draw_panel(plaque, color_f(0.055f, 0.075f, 0.125f, 0.95f), color_f(0.82f, 0.65f, 0.28f), 2);
    draw_panel(make_rect(plaque.UpperLeftCorner.X + 2, plaque.UpperLeftCorner.Y + 2, plaque.getWidth() - 4, 2),
               color_f(0.24f, 0.74f, 0.88f, 0.45f), color_f(0.24f, 0.74f, 0.88f, 0.45f), 0);
    const irr::core::recti plaque_text_r(plaque.UpperLeftCorner.X + 6, plaque.UpperLeftCorner.Y + 2,
                                         plaque.LowerRightCorner.X - 6, plaque.LowerRightCorner.Y - 2);
    draw_text(m_font_11, truncate_utf8_px(m_font_11, zinfo.name, plaque_text_r.getWidth()),
              plaque_text_r, color_f(0.99f, 0.88f, 0.46f), true, true, true, &plaque_text_r);
    m_blocking_rects.push_back(plaque);

    // Enlarged circular radar (+21%) centered in minimap column with decorative dark bezel
    const int radar_sz = 160;
    const int radar_x = x0 + (panel_w - radar_sz) / 2;
    const int radar_y = 40;
    const irr::core::recti radar_box(radar_x, radar_y, radar_x + radar_sz, radar_y + radar_sz);
    const int rcx = radar_x + radar_sz / 2;
    const int rcy = radar_y + radar_sz / 2;
    const int rrad = radar_sz / 2;
    draw_circle_filled(rcx, rcy, rrad + 4, color_f(0.04f, 0.05f, 0.09f, 0.94f));
    render_radar_contents(radar_box, false, m_minimap_zoom);
    m_blocking_rects.push_back(make_rect(radar_x - 4, radar_y - 4, radar_sz + 8, radar_sz + 8));

    // Cardinal compass badges around circular frame
    auto draw_compass = [&](int bx, int by, const char* lbl, irr::video::SColor col) {
        const irr::core::recti cr(bx - 8, by - 7, bx + 8, by + 7);
        draw_panel(cr, color_f(0.05f, 0.07f, 0.12f, 0.96f), color_f(0.76f, 0.60f, 0.25f), 1);
        draw_text(m_font_11, lbl, cr, col, true, true);
    };
    draw_compass(rcx, radar_y + 1, "С", color_f(0.99f, 0.84f, 0.36f));
    draw_compass(radar_x + radar_sz - 1, rcy, "В", color_f(0.78f, 0.86f, 0.94f));
    draw_compass(radar_x + 1, rcy, "З", color_f(0.78f, 0.86f, 0.94f));

    // Clock badge overlapping south rim neatly
    std::time_t now = std::time(nullptr);
    std::tm tm_now{};
#ifdef _WIN32
    localtime_s(&tm_now, &now);
#else
    localtime_r(&now, &tm_now);
#endif
    char clk[16];
    snprintf(clk, sizeof(clk), "%02d:%02d", tm_now.tm_hour, tm_now.tm_min);
    const irr::core::recti clk_box(rcx - 28, radar_y + radar_sz - 8, rcx + 28, radar_y + radar_sz + 9);
    draw_panel(clk_box, color_f(0.06f, 0.08f, 0.13f, 0.98f), color_f(0.84f, 0.66f, 0.28f), 1);
    draw_text(m_font_11, clk, clk_box, color_f(0.96f, 0.92f, 0.74f), true, true);

    // Zoom + Map + Settings row scaled for 226px width
    const int zy = radar_y + radar_sz + 14;
    make_button(make_rect(x0 + 4, zy, 28, 22), "+", color_f(0.84f, 0.66f, 0.26f), [this]() {
        m_minimap_zoom = clampf(m_minimap_zoom + 0.5f, 0.8f, 4.5f);
    });
    make_button(make_rect(x0 + 36, zy, 28, 22), "-", color_f(0.84f, 0.66f, 0.26f), [this]() {
        m_minimap_zoom = clampf(m_minimap_zoom - 0.5f, 0.8f, 4.5f);
    });
    make_button(make_rect(x0 + 68, zy, 120, 22), "Карта [" + key_short(m_keybinds.map_win) + "]", color_f(0.18f, 0.83f, 0.75f), [this]() {
        toggle_modal(HudModal::WorldMap);
    });
    make_button(make_rect(x0 + 192, zy, 30, 22), "*", color_f(0.68f, 0.76f, 0.88f), [this]() {
        toggle_modal(HudModal::Settings);
    });
    m_blocking_rects.push_back(make_rect(x0, zy, panel_w, 24));

    // Compact telemetry readout
    const irr::core::recti perf_box(x0, zy + 26, sw - 12, zy + 45);
    draw_panel(perf_box, color_f(0.045f, 0.065f, 0.105f, 0.86f), color_f(0.40f, 0.48f, 0.60f, 0.75f), 1);
    char pbuf[96];
    const irr::s32 fps_val = m_driver ? m_driver->getFPS() : 0;
    const irr::u32 prim_val = m_driver ? m_driver->getPrimitiveCountDrawn() : 0;
    snprintf(pbuf, sizeof(pbuf), "%d FPS · %uK · %zu моб.",
                  fps_val, prim_val / 1000u, m_world->get_active_enemy_indices().size());
    draw_text(m_font_11, pbuf, perf_box, color_f(0.76f, 0.86f, 0.94f), true, true, true, &perf_box);
}

void GameHUD::render_radar_contents(const irr::core::recti& box, bool is_world_map, float zoom_factor) {
    if (!m_driver || !m_world) return;
    const int w = box.getWidth();
    const int h = box.getHeight();
    const int cx = box.UpperLeftCorner.X + w / 2;
    const int cy = box.UpperLeftCorner.Y + h / 2;
    const int radar_rad = std::min(w, h) / 2 - 2;

    if (is_world_map) {
        draw_panel(box, color_f(0.04f, 0.14f, 0.22f), color_f(0.18f, 0.83f, 0.75f), 2);
    } else {
        draw_circle_filled(cx, cy, radar_rad, color_f(0.04f, 0.14f, 0.22f), &box);
    }

    const irr::core::vector3df ppos = m_world->get_player_pos();
    float scale_px = 1.0f;
    float ox = static_cast<float>(cx);
    float oy = static_cast<float>(cy);
    if (is_world_map) {
        scale_px = (static_cast<float>(std::min(w, h)) * 0.46f * m_world_map_zoom) / ISLAND_SHORE_RADIUS;
        ox += m_world_map_pan.X;
        oy += m_world_map_pan.Y;
    } else {
        const float view_r = 190.0f / std::max(0.4f, zoom_factor);
        scale_px = (static_cast<float>(std::min(w, h)) * 0.5f) / view_r;
        ox = static_cast<float>(cx) - ppos.X * scale_px;
        oy = static_cast<float>(cy) - ppos.Z * scale_px;
    }

    auto draw_radar_circle = [&](int dcx, int dcy, int drad, irr::video::SColor col) {
        if (drad <= 0) return;
        if (is_world_map) {
            draw_circle_filled(dcx, dcy, drad, col, &box);
            return;
        }
        const int r2_clip = radar_rad * radar_rad;
        const int r2_d = drad * drad;
        const int y_min = std::max(cy - radar_rad, dcy - drad);
        const int y_max = std::min(cy + radar_rad, dcy + drad);
        for (int py = y_min; py <= y_max; ++py) {
            const int dyc = py - cy;
            const int dyd = py - dcy;
            const int dxc = static_cast<int>(std::sqrt(static_cast<double>(std::max(0, r2_clip - dyc * dyc))));
            const int dxd = static_cast<int>(std::sqrt(static_cast<double>(std::max(0, r2_d - dyd * dyd))));
            const int x0 = std::max(cx - dxc, dcx - dxd);
            const int x1 = std::min(cx + dxc + 1, dcx + dxd + 1);
            if (x1 > x0) {
                m_driver->draw2DRectangle(col, irr::core::recti(x0, py, x1, py + 1));
            }
        }
    };

    struct Layer { float r; irr::video::SColor c; };
    const Layer layers[] = {
        {2916.0f, color_f(0.43f, 0.37f, 0.28f)},
        {2668.0f, color_f(0.15f, 0.21f, 0.29f)},
        {2188.0f, color_f(0.28f, 0.32f, 0.40f)},
        {1708.0f, color_f(0.41f, 0.45f, 0.52f)},
        {1228.0f, color_f(0.19f, 0.29f, 0.20f)},
        {748.0f,  color_f(0.13f, 0.24f, 0.15f)},
        {268.0f,  color_f(0.22f, 0.37f, 0.17f)},
        {22.0f,   color_f(0.13f, 0.18f, 0.26f)}
    };
    const int iox = static_cast<int>(std::lround(ox));
    const int ioy = static_cast<int>(std::lround(oy));
    for (const auto& l : layers) {
        draw_radar_circle(iox, ioy, static_cast<int>(std::lround(l.r * scale_px)), l.c);
    }

    for (const auto& lk : WorldData::get_lakes()) {
        const float r_avg = (lk.rx + lk.rz) * 0.5f * scale_px;
        const int lx = static_cast<int>(std::lround(ox + lk.cx * scale_px));
        const int ly = static_cast<int>(std::lround(oy + lk.cz * scale_px));
        if (is_world_map || std::hypot(static_cast<float>(lx - cx), static_cast<float>(ly - cy)) <= static_cast<float>(radar_rad) + r_avg) {
            const irr::video::SColor wcol = lk.swamp ? color_f(0.10f, 0.42f, 0.38f) : color_f(0.12f, 0.58f, 0.72f);
            draw_radar_circle(lx, ly, std::max(2, static_cast<int>(std::lround(r_avg))), wcol);
        }
    }

    if (!is_world_map) {
        // Subtle radar range rings and crosshairs
        draw_circle_outline(cx, cy, static_cast<int>(std::lround(radar_rad * 0.48f)), color_f(0.68f, 0.78f, 0.88f, 0.24f), 32);
        draw_circle_outline(cx, cy, static_cast<int>(std::lround(radar_rad * 0.80f)), color_f(0.68f, 0.78f, 0.88f, 0.18f), 40);
        m_driver->draw2DLine(irr::core::position2di(cx - radar_rad + 6, cy), irr::core::position2di(cx + radar_rad - 6, cy),
                             color_f(0.68f, 0.78f, 0.88f, 0.14f));
        m_driver->draw2DLine(irr::core::position2di(cx, cy - radar_rad + 6), irr::core::position2di(cx, cy + radar_rad - 6),
                             color_f(0.68f, 0.78f, 0.88f, 0.14f));
    }

    // Blips with dark outline halos for readability
    for (const auto& b : m_world->get_minimap_blips()) {
        int bx, by;
        if (is_world_map) {
            bx = static_cast<int>(std::lround(ox + b.x * scale_px));
            by = static_cast<int>(std::lround(oy + b.z * scale_px));
            if (!pt_in_rect(bx, by, box)) continue;
        } else {
            const float dx = (b.x - ppos.X) * scale_px;
            const float dz = (b.z - ppos.Z) * scale_px;
            if (dx * dx + dz * dz > static_cast<float>((radar_rad - 5) * (radar_rad - 5))) continue;
            bx = cx + static_cast<int>(std::lround(dx));
            by = cy + static_cast<int>(std::lround(dz));
        }

        irr::video::SColor col = color_f(0.94f, 0.27f, 0.27f);
        int br = is_world_map ? 2 : 3;
        if (b.kind == 0) {
            col = color_f(0.18f, 0.86f, 0.78f);
            br = is_world_map ? 3 : 4;
        } else if (b.kind == 3) {
            col = color_f(0.99f, 0.78f, 0.16f);
            br = 4;
        } else if (b.kind == 2) {
            col = color_f(0.98f, 0.48f, 0.12f);
            br = 3;
        } else if (b.tier == "elite") {
            col = color_f(0.76f, 0.54f, 0.99f);
        } else if (b.tier == "heavy") {
            col = color_f(0.24f, 0.76f, 0.98f);
        }
        if (b.kind == 0 || b.kind == 3 || b.kind == 2 || !is_world_map) {
            draw_circle_filled(bx, by, br + 1, color_f(0.03f, 0.04f, 0.06f, 0.85f), &box);
        }
        draw_circle_filled(bx, by, br, col, &box);
    }

    // Player chevron with crisp dark outline
    const int px_s = is_world_map ? static_cast<int>(std::lround(ox + ppos.X * scale_px)) : cx;
    const int py_s = is_world_map ? static_cast<int>(std::lround(oy + ppos.Z * scale_px)) : cy;
    const float yaw = m_world->get_player_yaw();
    const float fx = std::sin(yaw);
    const float fz = std::cos(yaw);
    const float rx = -fz;
    const float rz = fx;
    const irr::core::position2di tip(px_s + static_cast<int>(std::lround(fx * 8.0f)),
                                     py_s + static_cast<int>(std::lround(fz * 8.0f)));
    const irr::core::position2di lp(px_s - static_cast<int>(std::lround(fx * 5.0f + rx * 5.0f)),
                                    py_s - static_cast<int>(std::lround(fz * 5.0f + rz * 5.0f)));
    const irr::core::position2di rp(px_s - static_cast<int>(std::lround(fx * 5.0f - rx * 5.0f)),
                                    py_s - static_cast<int>(std::lround(fz * 5.0f - rz * 5.0f)));
    const irr::video::SColor pcol = color_f(0.99f, 0.94f, 0.46f);
    draw_circle_filled(px_s, py_s, 4, color_f(0.04f, 0.05f, 0.08f, 0.9f), &box);
    draw_circle_filled(px_s, py_s, 3, pcol, &box);
    m_driver->draw2DLine(tip, lp, pcol);
    m_driver->draw2DLine(tip, rp, pcol);
    m_driver->draw2DLine(lp, rp, pcol);

    if (!is_world_map) {
        draw_circle_outline(cx, cy, radar_rad - 1, color_f(0.18f, 0.83f, 0.75f, 0.35f), 48);
        draw_circle_outline(cx, cy, radar_rad, color_f(0.86f, 0.68f, 0.28f), 56);
        draw_circle_outline(cx, cy, radar_rad + 1, darken_col(color_f(0.86f, 0.68f, 0.28f), 0.35f), 56);

        // Directional arrow on radar rim pointing toward Sanctuary (0, 0) whenever outside Sanctuary
        const float home_dist = std::hypot(ppos.X, ppos.Z);
        if (home_dist > SAFE_ZONE_RADIUS) {
            const float ux = -ppos.X / home_dist;
            const float uy = -ppos.Z / home_dist;
            const float px_perp = -uy;
            const float py_perp = ux;
            const float tip_r = static_cast<float>(radar_rad - 3);
            const float base_r = static_cast<float>(radar_rad - 14);
            const irr::core::position2di tip_pt(cx + static_cast<int>(std::lround(ux * tip_r)),
                                                cy + static_cast<int>(std::lround(uy * tip_r)));
            const irr::core::position2di lw_pt(cx + static_cast<int>(std::lround(ux * base_r + px_perp * 6.0f)),
                                               cy + static_cast<int>(std::lround(uy * base_r + py_perp * 6.0f)));
            const irr::core::position2di rw_pt(cx + static_cast<int>(std::lround(ux * base_r - px_perp * 6.0f)),
                                               cy + static_cast<int>(std::lround(uy * base_r - py_perp * 6.0f)));
            const irr::core::position2di tail_pt(cx + static_cast<int>(std::lround(ux * (base_r + 3.0f))),
                                                 cy + static_cast<int>(std::lround(uy * (base_r + 3.0f))));
            const irr::video::SColor bg_edge = color_f(0.04f, 0.06f, 0.10f);
            const irr::video::SColor arrow_c = color_f(0.20f, 0.96f, 0.88f);
            draw_circle_filled(tail_pt.X, tail_pt.Y, 4, bg_edge);
            m_driver->draw2DLine(irr::core::position2di(tip_pt.X + 1, tip_pt.Y), irr::core::position2di(lw_pt.X + 1, lw_pt.Y), bg_edge);
            m_driver->draw2DLine(irr::core::position2di(tip_pt.X + 1, tip_pt.Y), irr::core::position2di(rw_pt.X + 1, rw_pt.Y), bg_edge);
            m_driver->draw2DLine(tip_pt, lw_pt, arrow_c);
            m_driver->draw2DLine(tip_pt, rw_pt, arrow_c);
            m_driver->draw2DLine(lw_pt, tail_pt, arrow_c);
            m_driver->draw2DLine(rw_pt, tail_pt, arrow_c);
            draw_circle_filled(tip_pt.X, tip_pt.Y, 2, color_f(0.99f, 0.88f, 0.36f));
        }
    }
}

void GameHUD::render_chat_log(int, int sh) {
    const int x0 = 14;
    const int y0 = sh - 126;
    make_button(make_rect(x0, y0, 51, 16), "Общий",
                (m_chat_filter == "all") ? color_f(0.84f, 0.66f, 0.28f) : color_f(0.42f, 0.40f, 0.36f),
                [this]() { m_chat_filter = "all"; });
    make_button(make_rect(x0 + 54, y0, 42, 16), "Бой",
                (m_chat_filter == "combat") ? color_f(0.84f, 0.42f, 0.28f) : color_f(0.42f, 0.40f, 0.36f),
                [this]() { m_chat_filter = "combat"; });

    const irr::core::recti box(x0, y0 + 18, x0 + 260, sh - 14);
    draw_panel(box, color_f(0.03f, 0.04f, 0.07f, 0.66f), color_f(0.45f, 0.38f, 0.24f, 0.65f), 1);

    std::vector<const ChatLogEntry*> vis;
    for (const auto& entry : m_world->get_chat_log()) {
        if (m_chat_filter == "combat" && entry.category != "combat") continue;
        vis.push_back(&entry);
    }
    const size_t start = (vis.size() > 5) ? (vis.size() - 5) : 0;
    int ly = box.UpperLeftCorner.Y + 6;
    for (size_t i = start; i < vis.size(); ++i) {
        const ChatLogEntry* e = vis[i];
        irr::video::SColor lc = color_f(0.95f, 0.84f, 0.46f);
        if (e->category == "combat") lc = color_f(1.0f, 0.52f, 0.48f);
        else if (e->category == "loot") lc = color_f(0.43f, 0.91f, 0.60f);
        else if (e->category == "zone") lc = color_f(0.43f, 0.85f, 1.0f);
        draw_text(m_font_11, e->text, make_rect(box.UpperLeftCorner.X + 6, ly, box.getWidth() - 12, 14), lc, false, true, true, &box);
        ly += 14;
    }
}

void GameHUD::render_action_bar(int sw, int sh) {
    const int slot_w = 38, slot_h = 40, gap = 3;
    const int bar_inner_w = ACTION_BAR_SLOTS * slot_w + (ACTION_BAR_SLOTS - 1) * gap;
    const int total_w = bar_inner_w + 16;
    const int cx = sw / 2;
    const int bar_x = cx - total_w / 2;
    const int bar_y = sh - 78;

    // Gargoyle Endcaps
    draw_icon(get_endcap_texture(false), make_rect(bar_x - 30, bar_y - 2, 32, 50));
    draw_icon(get_endcap_texture(true), make_rect(bar_x + total_w - 2, bar_y - 2, 32, 50));

    const irr::core::recti bar_panel(bar_x, bar_y, bar_x + total_w, bar_y + 48);
    draw_panel(bar_panel, color_f(0.055f, 0.065f, 0.095f, 0.96f), color_f(0.58f, 0.48f, 0.30f), 2);
    m_blocking_rects.push_back(bar_panel);

    const auto& defs = action_defs();

    for (int i = 0; i < ACTION_BAR_SLOTS; ++i) {
        const std::string& ab_id = m_slot_abilities[static_cast<size_t>(i)];
        auto it = defs.find(ab_id);
        if (it == defs.end()) continue;
        const ActionAbilityDef& def = it->second;

        const int sx = bar_x + 8 + i * (slot_w + gap);
        const int sy = bar_y + 4;
        const irr::core::recti sr(sx, sy, sx + slot_w, sy + slot_h);
        const bool hov = pt_in_rect(m_mouse_x, m_mouse_y, sr);
        const bool is_active_toggle =
            (ab_id == "auto_attack" && m_world->is_auto_attack_enabled()) ||
            (ab_id == "bone_shield" && m_world->is_bone_shield_active()) ||
            (ab_id == "blood_frenzy" && m_world->get_blood_frenzy_timer() > 0.0f);
        const irr::video::SColor border_c = is_active_toggle
            ? color_f(0.32f, 0.96f, 0.54f)
            : (hov ? lighten_col(def.color, 0.25f) : darken_col(def.color, 0.25f));
        draw_panel(sr, color_f(0.07f, 0.10f, 0.16f, 0.95f), border_c, 2);

        draw_icon(get_ability_icon(ab_id, def.color), make_rect(sx + 4, sy + 4, slot_w - 8, slot_h - 8));
        m_driver->draw2DRectangle(is_active_toggle ? color_f(0.32f, 0.96f, 0.54f) : def.color, make_rect(sx + 2, sy + 2, slot_w - 4, 3));

        // Keybind top-left & cost top-right
        draw_text(m_font_11, key_short(m_keybinds.bar_keys[static_cast<size_t>(i)]),
                  make_rect(sx + 4, sy + 3, 28, 14), color_f(0.99f, 0.90f, 0.56f));
        if (def.cost != "0") {
            draw_text(m_font_11, def.cost, make_rect(sx + 24, sy + 3, slot_w - 28, 14), color_f(0.38f, 0.80f, 1.0f), true, false);
        }
        draw_text(m_font_11, def.short_name, make_rect(sx + 2, sy + slot_h - 15, slot_w - 4, 14), color_f(0.92f, 0.94f, 0.98f), true, true);

        const bool locked = !m_world->is_ability_unlocked(ab_id);

        const float cd = def.cd_key.empty() ? 0.0f : m_world->get_ability_cooldown(def.cd_key);
        if (cd > 0.05f) {
            m_driver->draw2DRectangle(color_f(0.02f, 0.03f, 0.06f, 0.72f), sr);
            char cdb[16];
            if (cd < 1.0f) snprintf(cdb, sizeof(cdb), "%.1f", cd);
            else snprintf(cdb, sizeof(cdb), "%d", static_cast<int>(std::ceil(cd)));
            draw_text(m_font_18, cdb, sr, color_f(0.99f, 0.85f, 0.35f), true, true);
        } else if (locked) {
            m_driver->draw2DRectangle(color_f(0.02f, 0.03f, 0.06f, 0.72f), sr);
            draw_text(m_font_14, "X", sr, color_f(0.86f, 0.42f, 0.42f), true, true);
        }

        m_click_zones.push_back(ClickZone{
            sr,
            nullptr, // LMB drag/release handles action slot press and swap!
            nullptr,
            [this, def]() { set_ability_tooltip(def); }
        });
    }

    // Purple XP bar beneath action bar
    const irr::core::recti xp_rect(cx - 230, sh - 22, cx + 230, sh - 10);
    m_blocking_rects.push_back(xp_rect);
    if (m_world->get_level() >= m_world->get_max_level()) {
        char xb[64];
        snprintf(xb, sizeof(xb), "Уровень %d (Макс.)", m_world->get_max_level());
        draw_bar(xp_rect, 1.0f, color_f(0.58f, 0.24f, 0.86f), color_f(0.04f, 0.04f, 0.07f, 0.94f),
                 color_f(0.56f, 0.46f, 0.28f), xb, m_font_11);
    } else {
        char xb[64];
        snprintf(xb, sizeof(xb), "Опыт: %d / %d", m_world->get_xp(), m_world->get_xp_next());
        const float frac = static_cast<float>(m_world->get_xp()) / static_cast<float>(std::max(1, m_world->get_xp_next()));
        draw_bar(xp_rect, frac, color_f(0.58f, 0.24f, 0.86f), color_f(0.04f, 0.04f, 0.07f, 0.94f),
                 color_f(0.56f, 0.46f, 0.28f), xb, m_font_11);
    }
}

void GameHUD::render_micro_menu(int sw, int sh) {
    char gbuf[48];
    snprintf(gbuf, sizeof(gbuf), "%d зол.", m_world->get_gold());
    const irr::core::recti gpill(sw - 122, sh - 60, sw - 14, sh - 42);
    draw_panel(gpill, color_f(0.05f, 0.06f, 0.09f, 0.92f), color_f(0.76f, 0.60f, 0.24f), 1);
    draw_text(m_font_11, gbuf, gpill, color_f(0.99f, 0.86f, 0.34f), true, true);

    const int x0 = sw - 324;
    const int y0 = sh - 40;
    const irr::core::recti mp(x0, y0, sw - 14, sh - 12);
    draw_panel(mp, color_f(0.055f, 0.065f, 0.095f, 0.95f), color_f(0.56f, 0.46f, 0.28f), 2);
    m_blocking_rects.push_back(mp);

    const int bw = 36, bh = 24, gap = 2;
    int x = x0 + 4;
    const int y = y0 + 3;
    make_button(make_rect(x, y, bw, bh), "Герой\n[" + key_short(m_keybinds.char_win) + "]", color_f(0.84f, 0.66f, 0.26f),
                [this]() { toggle_modal(HudModal::Inventory); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Тал.\n[" + key_short(m_keybinds.talents_win) + "]", color_f(0.96f, 0.62f, 0.06f),
                [this]() { toggle_modal(HudModal::Talents); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Книга\n[" + key_short(m_keybinds.spellbook_win) + "]", color_f(0.68f, 0.46f, 0.96f),
                [this]() { toggle_modal(HudModal::Spellbook); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Сум.\n[" + key_short(m_keybinds.bags_win) + "]", color_f(0.76f, 0.56f, 0.30f),
                [this]() { toggle_modal(HudModal::Inventory); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Лав.\n[" + key_short(m_keybinds.shop_win) + "]", color_f(0.98f, 0.78f, 0.24f),
                [this]() { toggle_modal(HudModal::Shop); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Сбор\n[" + key_short(m_keybinds.loot_key) + "]", color_f(0.28f, 0.84f, 0.50f),
                [this]() { m_world->collect_nearby_loot(); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Карта\n[" + key_short(m_keybinds.map_win) + "]", color_f(0.18f, 0.83f, 0.75f),
                [this]() { toggle_modal(HudModal::WorldMap); }, m_font_11); x += bw + gap;
    make_button(make_rect(x, y, bw, bh), "Опц.\n[Esc]", color_f(0.58f, 0.66f, 0.80f),
                [this]() { toggle_modal(HudModal::Settings); }, m_font_11);
}

void GameHUD::render_toast(int sw, int sh) {
    if (m_toast_timer > 0.0f && !m_toast_text.empty()) {
        const irr::core::recti tr(sw / 2 - 280, 92, sw / 2 + 280, 124);
        draw_panel(tr, color_f(0.05f, 0.06f, 0.10f, 0.86f), color_f(0.86f, 0.68f, 0.26f, 0.85f), 1);
        draw_text(m_font_14, m_toast_text, tr, color_f(0.99f, 0.86f, 0.38f), true, true);
    }
    const float portal_progress = m_world ? m_world->get_portal_cast_progress() : 0.0f;
    if (portal_progress > 0.0f) {
        const int bw = 420, bh = 18;
        const irr::core::recti bar(sw / 2 - bw / 2, sh / 2 - 92, sw / 2 + bw / 2, sh / 2 - 92 + bh);
        draw_panel(bar, color_f(0.04f, 0.06f, 0.10f, 0.92f), color_f(0.18f, 0.83f, 0.75f), 1);
        const irr::core::recti fill(bar.UpperLeftCorner.X + 2, bar.UpperLeftCorner.Y + 2,
            bar.UpperLeftCorner.X + 2 + static_cast<int>((bw - 4) * portal_progress), bar.LowerRightCorner.Y - 2);
        if (fill.getWidth() > 0) m_driver->draw2DRectangle(color_f(0.18f, 0.83f, 0.75f), fill);
        draw_text(m_font_14, "Создание парных порталов...", make_rect(bar.UpperLeftCorner.X, bar.UpperLeftCorner.Y - 25, bw, 20),
                  color_f(0.88f, 0.96f, 0.98f), true, true);
    }
}

void GameHUD::render_modal_inventory(int sw, int sh) {
    const int w = 1040, h = 640;
    const int x0 = (sw - w) / 2;
    const int y0 = (sh - h) / 2;
    const irr::core::recti win(x0, y0, x0 + w, y0 + h);
    draw_panel(win, color_f(0.055f, 0.068f, 0.105f, 0.68f), color_f(0.76f, 0.60f, 0.24f), 2);
    m_blocking_rects.push_back(win);

    // Header
    draw_panel(make_rect(x0 + 12, y0 + 10, 44, 44), color_f(0.04f, 0.05f, 0.08f), color_f(0.86f, 0.68f, 0.26f), 2);
    draw_icon(get_portrait_texture("necro"), make_rect(x0 + 15, y0 + 13, 38, 38));
    draw_panel(make_rect(x0 + 64, y0 + 14, w - 120, 36), color_f(0.09f, 0.11f, 0.16f, 0.96f), color_f(0.55f, 0.44f, 0.22f), 1);
    draw_text(m_font_18, "Персонаж и Инвентарь", make_rect(x0 + 64, y0 + 14, w - 120, 36), color_f(0.98f, 0.84f, 0.42f), true, true);
    make_button(make_rect(x0 + w - 62, y0 + 10, 48, 44), "X", color_f(0.98f, 0.16f, 0.16f),
                [this]() { m_modal = HudModal::None; }, m_font_18);

    // Left Paperdoll Panel
    const int lp_x = x0 + 12, lp_y = y0 + 64, lp_w = 416, lp_h = h - 76;
    draw_panel(make_rect(lp_x, lp_y, lp_w, lp_h), color_f(0.04f, 0.05f, 0.09f, 0.62f), color_f(0.45f, 0.38f, 0.24f), 2);

    char banner[64];
    snprintf(banner, sizeof(banner), "НЕКРОМАНТ - УРОВЕНЬ %d", m_world->get_level());
    draw_text(m_font_14, banner, make_rect(lp_x, lp_y + 8, lp_w, 22), color_f(0.95f, 0.80f, 0.42f), true, true);

    const auto& eq = m_world->get_equipped_gear();
    auto draw_eq_slot = [&](const std::string& slot_id, int sx, int sy) {
        const irr::core::recti br(sx, sy, sx + 52, sy + 52);
        auto it = eq.find(slot_id);
        if (it != eq.end() && it->second.valid) {
            const Item& item = it->second;
            const irr::video::SColor rc = LootSystem::get_rarity_color(item.rarity);
            const irr::video::SColor rbg = LootSystem::get_rarity_bg(item.rarity);
            const bool is_sel = (m_selected_source == "equip" && m_selected_slot_id == slot_id);
            draw_panel(br, rbg, is_sel ? color_f(0.99f, 0.86f, 0.32f) : rc, 2);
            draw_icon(get_item_icon(item.icon_key, rc), make_rect(sx + 4, sy + 4, 44, 44));
            if (item.upgrade_level > 0) {
                draw_text(m_font_11, "+" + std::to_string(item.upgrade_level), make_rect(sx + 4, sy + 2, 24, 14), color_f(0.99f, 0.85f, 0.30f));
            }
            m_click_zones.push_back(ClickZone{
                br,
                [this, slot_id]() {
                    m_selected_source = "equip";
                    m_selected_slot_id = slot_id;
                    m_selected_inv_idx = -1;
                    m_selected_bag_idx = -1;
                },
                [this, slot_id]() { m_world->unequip_gear(slot_id); },
                [this, item]() { set_item_tooltip(item, "equip"); }
            });
        } else {
            draw_panel(br, color_f(0.05f, 0.07f, 0.11f, 0.90f), color_f(0.26f, 0.30f, 0.38f), 2);
            draw_icon(get_item_icon(slot_id, color_f(0.32f, 0.36f, 0.44f)), make_rect(sx + 6, sy + 6, 40, 40),
                      irr::video::SColor(95, 130, 140, 160));
        }
        draw_text(m_font_11, LootSystem::get_slot_label(slot_id), make_rect(sx - 6, sy + 53, 64, 14),
                  (it != eq.end() && it->second.valid) ? color_f(0.84f, 0.80f, 0.66f) : color_f(0.55f, 0.60f, 0.68f), true, true);
    };

    const auto& lslots = LootSystem::left_paperdoll_slots();
    for (size_t i = 0; i < lslots.size(); ++i) {
        draw_eq_slot(lslots[i], lp_x + 14, lp_y + 42 + static_cast<int>(i) * 76);
    }
    const auto& rslots = LootSystem::right_paperdoll_slots();
    for (size_t i = 0; i < rslots.size(); ++i) {
        draw_eq_slot(rslots[i], lp_x + lp_w - 66, lp_y + 42 + static_cast<int>(i) * 76);
    }

    // Center 3D Paperdoll RTT
    m_paperdoll_vp_rect = make_rect(lp_x + 84, lp_y + 40, 248, 300);
    draw_panel(m_paperdoll_vp_rect, color_f(0.03f, 0.04f, 0.08f, 0.25f), color_f(0.42f, 0.36f, 0.24f), 2);
    if (irr::video::ITexture* rtt = m_world->render_character_preview(m_paperdoll_spin_deg, m_frame_delta)) {
        const irr::core::dimension2du tsz = rtt->getOriginalSize();
        const irr::core::recti dst(m_paperdoll_vp_rect.UpperLeftCorner.X + 4, m_paperdoll_vp_rect.UpperLeftCorner.Y + 4,
                                   m_paperdoll_vp_rect.LowerRightCorner.X - 4, m_paperdoll_vp_rect.LowerRightCorner.Y - 4);
        const irr::core::recti src(0, 0, static_cast<irr::s32>(tsz.Width), static_cast<irr::s32>(tsz.Height));
        m_driver->draw2DImage(rtt, dst, src, nullptr, nullptr, false);
    }
    make_button(make_rect(m_paperdoll_vp_rect.UpperLeftCorner.X + 6, m_paperdoll_vp_rect.UpperLeftCorner.Y + 6, 24, 24),
                "0", color_f(0.76f, 0.62f, 0.28f), [this]() { m_paperdoll_spin_deg = 0.0f; });
    draw_text(m_font_11, "ЛКМ — вращать 360°",
              make_rect(m_paperdoll_vp_rect.UpperLeftCorner.X, m_paperdoll_vp_rect.LowerRightCorner.Y - 19, m_paperdoll_vp_rect.getWidth(), 16),
              color_f(0.68f, 0.76f, 0.86f), true, true);

    // Center Stats box
    const irr::core::recti st_box(lp_x + 84, lp_y + 346, lp_x + 84 + 248, lp_y + 346 + 90);
    draw_panel(st_box, color_f(0.06f, 0.08f, 0.12f, 0.96f), color_f(0.32f, 0.36f, 0.44f), 1);
    const PlayerStatsSummary& st = m_world->get_stats_summary();
    const SquadCaps caps = m_world->compute_squad_caps();
    char sb1[64], sb2[80], sb3[64], sb4[64];
    snprintf(sb1, sizeof(sb1), "Интеллект: %d  ·  Выносл.: %d", st.intellect, st.stamina);
    snprintf(sb2, sizeof(sb2), "Магия: %d · Посох: %d · Броня: %d",
             static_cast<int>(std::lround(st.spell_power)), st.attack_damage, st.armor);
    snprintf(sb3, sizeof(sb3), "Крит: %d%%  ·  ОЗ: %d / МП: %d", st.crit_pct,
                  static_cast<int>(std::lround(m_world->get_max_hp())), static_cast<int>(std::lround(m_world->get_max_mana())));
    snprintf(sb4, sizeof(sb4), "Макс. армия: %d (вещи: +%d)", caps.total, st.max_minions_bonus);
    draw_text(m_font_11, sb1, make_rect(st_box.UpperLeftCorner.X + 4, st_box.UpperLeftCorner.Y + 6, st_box.getWidth() - 8, 18), color_f(0.92f, 0.94f, 0.98f), true, true);
    draw_text(m_font_11, sb2, make_rect(st_box.UpperLeftCorner.X + 4, st_box.UpperLeftCorner.Y + 26, st_box.getWidth() - 8, 18), color_f(0.92f, 0.94f, 0.98f), true, true);
    draw_text(m_font_11, sb3, make_rect(st_box.UpperLeftCorner.X + 4, st_box.UpperLeftCorner.Y + 46, st_box.getWidth() - 8, 18), color_f(0.84f, 0.92f, 0.98f), true, true);
    draw_text(m_font_11, sb4, make_rect(st_box.UpperLeftCorner.X + 4, st_box.UpperLeftCorner.Y + 66, st_box.getWidth() - 8, 18), color_f(0.32f, 0.90f, 0.75f), true, true);

    // Bottom 2 weapon/offhand slots
    const auto& bslots = LootSystem::bottom_paperdoll_slots();
    if (bslots.size() >= 2) {
        draw_eq_slot(bslots[0], lp_x + 144, lp_y + 448);
        draw_eq_slot(bslots[1], lp_x + 220, lp_y + 448);
    }

    // Right Panel: 8 Bag Slots + Inventory Grid + Inspector
    const int rp_x = lp_x + lp_w + 12, rp_y = lp_y, rp_w = w - 24 - lp_w - 12, rp_h = lp_h;
    draw_panel(make_rect(rp_x, rp_y, rp_w, rp_h), color_f(0.04f, 0.05f, 0.09f, 0.62f), color_f(0.45f, 0.38f, 0.24f), 2);

    const auto& inv = m_world->get_inventory();
    int used_count = 0;
    for (const auto& it : inv) if (it.valid) ++used_count;

    draw_text(m_font_14, "Рюкзак · Дополнительные сумки (8 яч.)", make_rect(rp_x + 12, rp_y + 8, 360, 20), color_f(0.95f, 0.80f, 0.42f));
    char cap_b[48];
    snprintf(cap_b, sizeof(cap_b), "Занято: %d / %zu яч.", used_count, inv.size());
    draw_text(m_font_14, cap_b, make_rect(rp_x + rp_w - 180, rp_y + 8, 168, 20), color_f(0.18f, 0.85f, 0.76f), true, true);

    const auto& bags = m_world->get_bag_slots();
    draw_panel(make_rect(rp_x + 10, rp_y + 32, rp_w - 20, 60), color_f(0.05f, 0.07f, 0.11f, 0.94f), color_f(0.30f, 0.34f, 0.42f), 1);
    for (int i = 0; i < 8; ++i) {
        const int bx = rp_x + 18 + i * 71;
        const int by = rp_y + 38;
        const irr::core::recti br(bx, by, bx + 62, by + 48);
        const Item& b = bags[static_cast<size_t>(i)];
        if (b.valid) {
            const irr::video::SColor rc = LootSystem::get_rarity_color(b.rarity);
            const irr::video::SColor rbg = LootSystem::get_rarity_bg(b.rarity);
            draw_panel(br, rbg, rc, 2);
            draw_icon(get_item_icon("bag", rc), make_rect(bx + 11, by + 4, 40, 36));
            draw_text(m_font_11, "+" + std::to_string(b.bag_capacity), make_rect(bx + 26, by + 30, 32, 16), rc, true, true);
            m_click_zones.push_back(ClickZone{
                br,
                [this, i]() { m_selected_source = "bag"; m_selected_bag_idx = i; m_selected_inv_idx = -1; m_selected_slot_id.clear(); },
                [this, i]() { m_world->unequip_bag(i); },
                [this, b]() { set_item_tooltip(b, "bag"); }
            });
        } else {
            draw_panel(br, color_f(0.05f, 0.07f, 0.11f, 0.88f), color_f(0.24f, 0.28f, 0.34f), 1);
            draw_icon(get_item_icon("bag", color_f(0.32f, 0.36f, 0.44f)), make_rect(bx + 15, by + 8, 32, 32), irr::video::SColor(75, 120, 130, 140));
        }
    }

    // Bags toolbar
    const int tb_y = rp_y + 100;
    draw_text(m_font_11, "Сумки (ПКМ — надеть / использовать)", make_rect(rp_x + 12, tb_y + 4, 290, 20), color_f(0.90f, 0.84f, 0.64f));
    const std::string al_txt = std::string(m_world->is_auto_loot() ? "[V] " : "[ ] ") + "Автолут";
    make_button(make_rect(rp_x + 310, tb_y, 92, 26), al_txt,
                m_world->is_auto_loot() ? color_f(0.28f, 0.88f, 0.56f) : color_f(0.45f, 0.50f, 0.58f),
                [this]() { m_world->set_auto_loot(!m_world->is_auto_loot()); });
    make_button(make_rect(rp_x + 408, tb_y, 88, 26), "Сбор [" + key_short(m_keybinds.loot_key) + "]", color_f(0.28f, 0.84f, 0.50f),
                [this]() { m_world->collect_nearby_loot(); });
    make_button(make_rect(rp_x + 502, tb_y, 86, 26), "Лавка [" + key_short(m_keybinds.shop_win) + "]", color_f(0.98f, 0.78f, 0.24f),
                [this]() { m_modal = HudModal::Shop; });

    // Inventory Grid (8 cols, 4 visible rows = 32 cells scrollable)
    m_inv_scroll_rect = make_rect(rp_x + 10, rp_y + 132, rp_w - 20, 266);
    draw_panel(m_inv_scroll_rect, color_f(0.03f, 0.05f, 0.08f, 0.94f), color_f(0.32f, 0.36f, 0.44f), 1);

    const int total_rows = std::max(1, static_cast<int>((inv.size() + 7) / 8));
    const int vis_rows = 4;
    m_inv_scroll_row = clamp_i(m_inv_scroll_row, 0, std::max(0, total_rows - vis_rows));

    for (int row = 0; row < vis_rows; ++row) {
        const int r_idx = row + m_inv_scroll_row;
        if (r_idx >= total_rows) break;
        for (int col = 0; col < 8; ++col) {
            const int idx = r_idx * 8 + col;
            if (idx >= static_cast<int>(inv.size())) break;
            const int cx = m_inv_scroll_rect.UpperLeftCorner.X + 10 + col * 68;
            const int cy = m_inv_scroll_rect.UpperLeftCorner.Y + 10 + row * 62;
            const irr::core::recti cr(cx, cy, cx + 60, cy + 54);
            const Item& item = inv[static_cast<size_t>(idx)];
            if (item.valid) {
                const irr::video::SColor rc = LootSystem::get_rarity_color(item.rarity);
                const irr::video::SColor rbg = LootSystem::get_rarity_bg(item.rarity);
                const bool is_sel = (m_selected_source == "inv" && m_selected_inv_idx == idx);
                draw_panel(cr, rbg, is_sel ? color_f(0.99f, 0.86f, 0.32f) : rc, 2);
                draw_icon(get_item_icon(item.icon_key, rc), make_rect(cx + 8, cy + 5, 44, 44));

                std::string badge;
                irr::video::SColor bcol = color_f(0.96f, 0.94f, 0.88f);
                if (item.kind == "consumable") badge = std::to_string(item.count);
                else if (item.kind == "bag") { badge = "+" + std::to_string(item.bag_capacity); bcol = rc; }
                else {
                    auto eq_it = eq.find(item.slot);
                    const float cur_sc = (eq_it != eq.end() && eq_it->second.valid) ? LootSystem::get_item_score(eq_it->second) : 0.0f;
                    if (LootSystem::get_item_score(item) > cur_sc) {
                        draw_text(m_font_11, "^", make_rect(cx + 4, cy + 2, 16, 14), color_f(0.28f, 0.96f, 0.52f));
                    }
                    if (item.upgrade_level > 0) {
                        badge = "+" + std::to_string(item.upgrade_level);
                        bcol = color_f(0.99f, 0.85f, 0.32f);
                    }
                }
                if (!badge.empty()) {
                    draw_text(m_font_11, badge, make_rect(cx + 28, cy + 36, 28, 16), bcol, true, true);
                }

                m_click_zones.push_back(ClickZone{
                    cr,
                    [this, idx]() { m_selected_source = "inv"; m_selected_inv_idx = idx; m_selected_slot_id.clear(); m_selected_bag_idx = -1; },
                    [this, idx]() { m_world->equip_or_use_item(idx); },
                    [this, item]() { set_item_tooltip(item, "inv"); }
                });
            } else {
                draw_panel(cr, color_f(0.05f, 0.07f, 0.11f, 0.84f), color_f(0.20f, 0.24f, 0.30f), 1);
            }
        }
    }

    if (total_rows > vis_rows) {
        make_button(make_rect(m_inv_scroll_rect.LowerRightCorner.X - 30, m_inv_scroll_rect.UpperLeftCorner.Y + 8, 22, 24),
                    "^", color_f(0.55f, 0.65f, 0.78f), [this]() { m_inv_scroll_row = std::max(0, m_inv_scroll_row - 1); });
        make_button(make_rect(m_inv_scroll_rect.LowerRightCorner.X - 30, m_inv_scroll_rect.LowerRightCorner.Y - 32, 22, 24),
                    "v", color_f(0.55f, 0.65f, 0.78f), [this, total_rows, vis_rows]() {
                        m_inv_scroll_row = std::min(total_rows - vis_rows, m_inv_scroll_row + 1);
                    });
    }

    // Inspector Box
    const irr::core::recti insp(rp_x + 10, rp_y + 406, rp_x + rp_w - 10, rp_y + 516);
    draw_panel(insp, color_f(0.06f, 0.08f, 0.13f, 0.96f), color_f(0.45f, 0.38f, 0.24f), 1);

    const Item* sel_item = nullptr;
    if (m_selected_source == "inv" && m_selected_inv_idx >= 0 && m_selected_inv_idx < static_cast<int>(inv.size()) && inv[static_cast<size_t>(m_selected_inv_idx)].valid) {
        sel_item = &inv[static_cast<size_t>(m_selected_inv_idx)];
    } else if (m_selected_source == "equip" && !m_selected_slot_id.empty()) {
        auto it = eq.find(m_selected_slot_id);
        if (it != eq.end() && it->second.valid) sel_item = &it->second;
    } else if (m_selected_source == "bag" && m_selected_bag_idx >= 0 && m_selected_bag_idx < 8 && bags[static_cast<size_t>(m_selected_bag_idx)].valid) {
        sel_item = &bags[static_cast<size_t>(m_selected_bag_idx)];
    }

    if (sel_item) {
        const irr::video::SColor rc = LootSystem::get_rarity_color(sel_item->rarity);
        draw_text(m_font_14, sel_item->name, make_rect(insp.UpperLeftCorner.X + 10, insp.UpperLeftCorner.Y + 8, 420, 20), rc);
        char sub[128];
        snprintf(sub, sizeof(sub), "%s · %s · Ур. %d · Цена: %d зол.",
                      LootSystem::get_rarity_label(sel_item->rarity).c_str(),
                      LootSystem::get_slot_label(sel_item->slot).c_str(),
                      sel_item->item_level, sel_item->gold_value);
        draw_text(m_font_11, sub, make_rect(insp.UpperLeftCorner.X + 10, insp.UpperLeftCorner.Y + 32, 420, 18), color_f(0.70f, 0.76f, 0.84f));
        draw_text(m_font_11, replace_newlines(LootSystem::format_item_stats(*sel_item), " · "),
                  make_rect(insp.UpperLeftCorner.X + 10, insp.UpperLeftCorner.Y + 54, 420, 48), color_f(0.34f, 0.88f, 0.55f));

        std::string eq_cap = "Снять в сумку";
        if (m_selected_source == "inv") {
            if (sel_item->kind == "consumable") eq_cap = "Использовать";
            else if (sel_item->kind == "bag") eq_cap = "Надеть сумку";
            else eq_cap = "Надеть";
        }
        make_button(make_rect(insp.LowerRightCorner.X - 150, insp.UpperLeftCorner.Y + 8, 140, 28), eq_cap, color_f(0.22f, 0.74f, 0.97f), [this]() {
            if (m_selected_source == "inv" && m_selected_inv_idx >= 0) m_world->equip_or_use_item(m_selected_inv_idx);
            else if (m_selected_source == "equip" && !m_selected_slot_id.empty()) m_world->unequip_gear(m_selected_slot_id);
            else if (m_selected_source == "bag" && m_selected_bag_idx >= 0) m_world->unequip_bag(m_selected_bag_idx);
        });
        char sell_cap[48];
        snprintf(sell_cap, sizeof(sell_cap), "Продать (+%d)", sel_item->gold_value);
        make_button(make_rect(insp.LowerRightCorner.X - 150, insp.UpperLeftCorner.Y + 41, 140, 28), sell_cap, color_f(0.96f, 0.72f, 0.24f),
                    [this]() { if (m_selected_source == "inv") m_world->sell_item(m_selected_inv_idx); },
                    nullptr, m_selected_source != "inv");
        make_button(make_rect(insp.LowerRightCorner.X - 150, insp.UpperLeftCorner.Y + 74, 140, 28), "Выбросить", color_f(0.94f, 0.30f, 0.30f),
                    [this]() { if (m_selected_source == "inv") m_world->discard_item(m_selected_inv_idx); },
                    nullptr, m_selected_source != "inv");
    } else {
        draw_text(m_font_14, "Выберите предмет (ЛКМ — осмотр, ПКМ — надеть)",
                  make_rect(insp.UpperLeftCorner.X + 10, insp.UpperLeftCorner.Y + 12, 540, 20), color_f(0.86f, 0.88f, 0.92f));
        draw_text(m_font_11, "Наведите курсор на предмет для подробной подсказки и сравнения.",
                  make_rect(insp.UpperLeftCorner.X + 10, insp.UpperLeftCorner.Y + 40, 540, 20), color_f(0.68f, 0.74f, 0.82f));
    }

    // Gold footer
    char gstr[48];
    snprintf(gstr, sizeof(gstr), "%d зол.", m_world->get_gold());
    const irr::core::recti gf(rp_x + rp_w - 130, rp_y + rp_h - 36, rp_x + rp_w - 10, rp_y + rp_h - 8);
    draw_panel(gf, color_f(0.06f, 0.07f, 0.11f, 0.96f), color_f(0.76f, 0.58f, 0.22f), 1);
    draw_text(m_font_14, gstr, gf, color_f(0.99f, 0.84f, 0.32f), true, true);
}

void GameHUD::render_modal_talents(int sw, int sh) {
    const int w = 700, h = 676;
    const int x0 = (sw - w) / 2;
    const int y0 = std::max(8, (sh - h) / 2);
    const irr::core::recti win(x0, y0, x0 + w, y0 + h);
    draw_panel(win, color_f(0.048f, 0.060f, 0.098f, 0.98f), color_f(0.80f, 0.64f, 0.26f), 2);
    draw_panel(make_rect(x0 + 3, y0 + 3, w - 6, h - 6), color_f(0.0f, 0.0f, 0.0f, 0.0f), color_f(0.24f, 0.22f, 0.16f), 1);
    m_blocking_rects.push_back(win);

    const char* branch_keys[3] = {"army", "magic", "blood"};
    const char* branch_titles[3] = {"Повелитель нежити", "Тёмная магия", "Кровь и Кость"};
    const irr::video::SColor branch_cols[3] = {
        color_f(0.18f, 0.85f, 0.72f), color_f(0.24f, 0.76f, 0.98f), color_f(0.92f, 0.30f, 0.38f)
    };
    const irr::video::SColor active_bcol = branch_cols[m_talent_tab];

    // Header with portrait, branch accent, Spellbook quick link & close
    draw_panel(make_rect(x0 + 12, y0 + 8, 42, 42), color_f(0.04f, 0.05f, 0.08f), color_f(0.88f, 0.70f, 0.28f), 2);
    irr::video::ITexture* hdr_portrait = m_world->get_player_portrait_tex();
    if (!hdr_portrait) hdr_portrait = get_portrait_texture("lich");
    draw_icon(hdr_portrait, make_rect(x0 + 14, y0 + 10, 38, 38));

    const irr::core::recti hdr_banner(x0 + 62, y0 + 11, x0 + w - 134, y0 + 47);
    draw_panel(hdr_banner, color_f(0.08f, 0.10f, 0.16f, 0.98f), active_bcol, 1);
    draw_panel(make_rect(hdr_banner.UpperLeftCorner.X + 2, hdr_banner.UpperLeftCorner.Y + 2, 4, hdr_banner.getHeight() - 4),
               active_bcol, active_bcol, 0);
    draw_text(m_font_18, std::string("Таланты — ") + branch_titles[m_talent_tab], hdr_banner,
              color_f(0.99f, 0.87f, 0.44f), true, true);
    make_button(make_rect(x0 + w - 126, y0 + 12, 74, 34), "Книга [" + key_short(m_keybinds.spellbook_win) + "]",
                color_f(0.68f, 0.46f, 0.96f), [this]() { m_modal = HudModal::Spellbook; }, m_font_11);
    make_button(make_rect(x0 + w - 46, y0 + 12, 34, 34), "X", color_f(0.86f, 0.24f, 0.24f),
                [this]() { m_modal = HudModal::None; }, m_font_14);

    const auto& defs = WorldData::get_talent_defs();
    const auto& ranks = m_world->get_talent_ranks();
    std::unordered_map<std::string, TalentDef> by_id;
    int spent[3] = {0, 0, 0};
    for (const auto& td : defs) {
        by_id[td.id] = td;
        const int r = (ranks.count(td.id) ? ranks.at(td.id) : 0);
        for (int b = 0; b < 3; ++b) {
            if (td.branch == branch_keys[b]) spent[b] += r;
        }
    }

    // 3 Branch tabs (each 30 total points)
    for (int b = 0; b < 3; ++b) {
        char tb[64];
        snprintf(tb, sizeof(tb), "%s (%d/30)", branch_titles[b], spent[b]);
        const bool sel = (m_talent_tab == b);
        const irr::core::recti tab_r = make_rect(x0 + 14 + b * 226, y0 + 57, 220, 30);
        make_button(tab_r, tb,
                    sel ? branch_cols[b] : color_f(0.36f, 0.34f, 0.28f),
                    [this, b]() { m_talent_tab = b; }, m_font_11, false,
                    sel ? color_f(0.11f, 0.14f, 0.20f, 0.98f) : color_f(0.07f, 0.09f, 0.14f, 0.94f));
    }

    // Talent Canvas (6 rows x 3 columns)
    const irr::core::recti canvas(x0 + 14, y0 + 93, x0 + w - 14, y0 + h - 48);
    draw_panel(canvas, color_f(0.03f, 0.045f, 0.085f, 0.97f), color_f(0.48f, 0.40f, 0.22f), 2);
    draw_icon(get_talent_backdrop_texture(), make_rect(canvas.UpperLeftCorner.X + 2, canvas.UpperLeftCorner.Y + 2,
                                                       canvas.getWidth() - 4, canvas.getHeight() - 4));

    const std::string active_branch = branch_keys[m_talent_tab];
    const int node_w = 48, node_h = 48;
    const int base_x = canvas.UpperLeftCorner.X + 94;
    const int base_y = canvas.UpperLeftCorner.Y + 10;

    auto node_pos = [&](int col, int row) -> irr::core::position2di {
        return irr::core::position2di(base_x + col * 210, base_y + row * 72);
    };

    // Connector lines with dark casing + bright inner branch/gold core
    for (const auto& td : defs) {
        if (td.branch != active_branch || td.req_id.empty()) continue;
        auto pit = by_id.find(td.req_id);
        if (pit == by_id.end()) continue;
        const irr::core::position2di p0 = node_pos(pit->second.col, pit->second.row);
        const irr::core::position2di p1 = node_pos(td.col, td.row);
        const int x_start = p0.X + node_w / 2;
        const int y_start = p0.Y + node_h + 1;
        const int x_end = p1.X + node_w / 2;
        const int y_end = p1.Y - 3;
        const int parent_rank = ranks.count(td.req_id) ? ranks.at(td.req_id) : 0;
        const bool unlocked = (parent_rank >= td.req_rank);
        const irr::video::SColor casing = color_f(0.03f, 0.04f, 0.07f, 0.95f);
        const irr::video::SColor ecol = unlocked ? color_f(0.98f, 0.80f, 0.26f) : color_f(0.30f, 0.35f, 0.44f);

        auto draw_segment = [&](int ax, int ay, int bx, int by, int half_w, irr::video::SColor col) {
            for (int ox = -half_w; ox <= half_w; ++ox) {
                m_driver->draw2DLine(irr::core::position2di(ax + ox, ay), irr::core::position2di(bx + ox, by), col);
            }
            for (int oy = -half_w; oy <= half_w; ++oy) {
                m_driver->draw2DLine(irr::core::position2di(ax, ay + oy), irr::core::position2di(bx, by + oy), col);
            }
        };

        auto draw_connector = [&](int half_w, irr::video::SColor col) {
            if (std::abs(x_start - x_end) <= 2) {
                draw_segment(x_start, y_start, x_end, y_end, half_w, col);
            } else {
                const int mid_y = (y_start + y_end) / 2;
                draw_segment(x_start, y_start, x_start, mid_y, half_w, col);
                draw_segment(x_start, mid_y, x_end, mid_y, half_w, col);
                draw_segment(x_end, mid_y, x_end, y_end, half_w, col);
            }
        };
        draw_connector(2, casing);
        draw_connector(1, ecol);

        // Crisp arrowhead
        for (int dy = -6; dy <= 0; ++dy) {
            const int hw = (-dy);
            m_driver->draw2DLine(irr::core::position2di(x_end - hw - 1, y_end + dy), irr::core::position2di(x_end + hw + 1, y_end + dy), casing);
            m_driver->draw2DLine(irr::core::position2di(x_end - hw, y_end + dy), irr::core::position2di(x_end + hw, y_end + dy), ecol);
        }
    }

    // Talent Nodes
    const int pts = m_world->get_talent_points();
    const int plvl = m_world->get_level();
    for (const auto& td : defs) {
        if (td.branch != active_branch) continue;
        const irr::core::position2di p = node_pos(td.col, td.row);
        const int cur = ranks.count(td.id) ? ranks.at(td.id) : 0;
        const bool req_met = td.req_id.empty() || ((ranks.count(td.req_id) ? ranks.at(td.req_id) : 0) >= td.req_rank);
        const bool lvl_met = (plvl >= td.min_level);
        const bool can_learn = (pts > 0 && cur < td.max_rank && lvl_met && req_met);
        const bool is_sel = (m_selected_talent_id == td.id);

        irr::video::SColor bd = color_f(0.34f, 0.38f, 0.46f);
        irr::video::SColor bg = color_f(0.06f, 0.08f, 0.12f, 0.96f);
        irr::video::SColor tint(255, 255, 255, 255);
        if (cur >= td.max_rank) {
            bd = color_f(0.99f, 0.78f, 0.22f);
            bg = color_f(0.20f, 0.15f, 0.05f, 0.98f);
        } else if (can_learn) {
            bd = color_f(0.24f, 0.94f, 0.48f);
            bg = color_f(0.07f, 0.20f, 0.12f, 0.98f);
        } else if (cur > 0) {
            bd = color_f(0.88f, 0.70f, 0.26f);
            bg = color_f(0.11f, 0.14f, 0.20f, 0.98f);
        } else {
            tint = irr::video::SColor(220, 92, 98, 114);
        }

        if (is_sel || can_learn || cur >= td.max_rank) {
            const irr::video::SColor halo = is_sel ? active_bcol : bd;
            draw_panel(make_rect(p.X - 2, p.Y - 2, node_w + 4, node_h + 4),
                       color_f(0.0f, 0.0f, 0.0f, 0.0f),
                       irr::video::SColor(135, halo.getRed(), halo.getGreen(), halo.getBlue()), 1);
        }

        const irr::core::recti nr(p.X, p.Y, p.X + node_w, p.Y + node_h);
        draw_panel(nr, bg, bd, 2);
        draw_panel(make_rect(p.X + 3, p.Y + 3, node_w - 6, node_h - 6), color_f(0.02f, 0.03f, 0.05f, 0.85f), color_f(0.12f, 0.14f, 0.20f), 1);
        draw_icon(get_talent_icon(td.id, active_bcol), make_rect(p.X + 4, p.Y + 4, node_w - 8, node_h - 8), tint);

        if (!lvl_met && cur == 0) {
            char lb[16];
            snprintf(lb, sizeof(lb), "Ур.%d", td.min_level);
            const irr::core::recti lbox(p.X - 2, p.Y - 2, p.X + 32, p.Y + 13);
            draw_panel(lbox, color_f(0.16f, 0.05f, 0.06f, 0.96f), color_f(0.82f, 0.28f, 0.28f), 1);
            draw_text(m_font_11, lb, lbox, color_f(0.98f, 0.70f, 0.68f), true, true);
        }

        char rb[16];
        snprintf(rb, sizeof(rb), "%d/%d", cur, td.max_rank);
        const irr::core::recti rbox(p.X + node_w - 28, p.Y + node_h - 14, p.X + node_w + 3, p.Y + node_h + 3);
        draw_panel(rbox, color_f(0.03f, 0.04f, 0.07f, 0.98f), bd, 1);
        draw_text(m_font_11, rb, rbox, (cur >= td.max_rank) ? color_f(0.99f, 0.85f, 0.35f) : (can_learn ? color_f(0.32f, 0.96f, 0.56f) : color_f(0.86f, 0.90f, 0.94f)), true, true);

        const irr::core::recti cap_bg = make_rect(p.X - 55, p.Y + node_h + 3, node_w + 110, 16);
        draw_panel(cap_bg, color_f(0.03f, 0.04f, 0.08f, 0.80f),
                   is_sel ? active_bcol : color_f(0.22f, 0.26f, 0.34f, 0.55f), 1);
        const irr::video::SColor cap_c = (cur >= td.max_rank) ? color_f(0.98f, 0.86f, 0.44f)
            : (can_learn ? color_f(0.38f, 0.96f, 0.58f) : ((cur > 0) ? color_f(0.88f, 0.92f, 0.96f) : color_f(0.66f, 0.72f, 0.80f)));
        draw_text(m_font_11, truncate_utf8_px(m_font_11, td.name, cap_bg.getWidth() - 6), cap_bg, cap_c, true, true, true, &cap_bg);

        const std::string tid = td.id;
        m_click_zones.push_back(ClickZone{
            nr,
            [this, tid]() { m_selected_talent_id = tid; m_world->allocate_talent(tid); },
            nullptr,
            [this, td, cur, can_learn, by_id, tid]() { m_selected_talent_id = tid; set_talent_tooltip(td, cur, can_learn, by_id); }
        });
    }

    // Persistent description panel with branch accent bar
    const TalentDef* selected_talent = nullptr;
    for (const auto& td : defs) {
        if (td.branch != active_branch) continue;
        if (td.id == m_selected_talent_id) { selected_talent = &td; break; }
        if (!selected_talent) selected_talent = &td;
    }
    if (selected_talent) {
        const irr::core::recti info(canvas.UpperLeftCorner.X + 8, canvas.LowerRightCorner.Y - 102,
                                    canvas.LowerRightCorner.X - 8, canvas.LowerRightCorner.Y - 34);
        draw_panel(info, color_f(0.055f, 0.085f, 0.135f, 0.98f), active_bcol, 1);
        draw_panel(make_rect(info.UpperLeftCorner.X + 2, info.UpperLeftCorner.Y + 2, 4, info.getHeight() - 4),
                   active_bcol, active_bcol, 0);

        const int sel_rank = ranks.count(selected_talent->id) ? ranks.at(selected_talent->id) : 0;
        char title_r[128];
        snprintf(title_r, sizeof(title_r), "%s  [%d/%d · Мин. ур. %d]",
                 selected_talent->name.c_str(), sel_rank, selected_talent->max_rank, selected_talent->min_level);
        draw_text(m_font_11, title_r, make_rect(info.UpperLeftCorner.X + 12, info.UpperLeftCorner.Y + 4, info.getWidth() - 20, 15),
                  color_f(0.99f, 0.85f, 0.40f));

        const std::vector<std::string> desc_lines = wrap_utf8_lines(m_font_11, selected_talent->desc, {info.getWidth() - 22, info.getWidth() - 22});
        for (size_t li = 0; li < desc_lines.size() && li < 2; ++li) {
            draw_text(m_font_11, desc_lines[li], make_rect(info.UpperLeftCorner.X + 12, info.UpperLeftCorner.Y + 20 + static_cast<int>(li) * 14, info.getWidth() - 20, 14),
                      color_f(0.86f, 0.90f, 0.96f));
        }
        draw_text(m_font_11, "За ранг: " + selected_talent->per_rank,
                  make_rect(info.UpperLeftCorner.X + 12, info.LowerRightCorner.Y - 17, info.getWidth() - 20, 14),
                  color_f(0.34f, 0.92f, 0.56f));
    }

    // Cross-branch synergy indicators bar
    struct SynInfo { const char* tag; const char* title; const char* desc; bool active; };
    const int p_army = spent[0], p_magic = spent[1], p_blood = spent[2];
    const SynInfo syns[4] = {
        {"Армия+Магия (6+6)", "Пакт Армии и Магии",
         "При >=6 очках в Повелителе нежити и >=6 в Тёмной магии: шанс крита миньонов +12% и +18% урона магов и арбалетчиков.",
         p_army >= 6 && p_magic >= 6},
        {"Армия+Кровь (6+6)", "Некровампиризм Легиона",
         "При >=6 очках в Повелителе нежити и >=6 в Крови и Кости: +16% ОЗ всех миньонов и 12% их вампиризма.",
         p_army >= 6 && p_blood >= 6},
        {"Магия+Кровь (6+6)", "Багровый Покров",
         "При >=6 очках в Тёмной магии и >=6 в Крови и Кости: под Костяным щитом +15% силы магии и 12% ОЗ от макс. маны.",
         p_magic >= 6 && p_blood >= 6},
        {"Архилич (5+5+5)", "Слияние Архилича",
         "При >=5 очках в каждой из 3 веток: +10% ОЗ/маны/урона армии, -12% перезарядки заклинаний.",
         p_army >= 5 && p_magic >= 5 && p_blood >= 5}
    };
    const int syn_w = (canvas.getWidth() - 26) / 4;
    for (int s = 0; s < 4; ++s) {
        const irr::core::recti sr = make_rect(canvas.UpperLeftCorner.X + 8 + s * (syn_w + 3), canvas.LowerRightCorner.Y - 28, syn_w, 22);
        const irr::video::SColor scol = syns[s].active ? color_f(0.98f, 0.80f, 0.24f) : color_f(0.32f, 0.38f, 0.48f);
        draw_panel(sr, syns[s].active ? color_f(0.16f, 0.14f, 0.06f, 0.96f) : color_f(0.04f, 0.06f, 0.10f, 0.92f), scol, 1);
        draw_text(m_font_11, syns[s].tag, sr, syns[s].active ? color_f(0.99f, 0.90f, 0.44f) : color_f(0.62f, 0.68f, 0.78f), true, true, true, &sr);
        m_click_zones.push_back(ClickZone{sr, nullptr, nullptr, [this, syn = syns[s]]() {
            m_tooltip = TooltipData{};
            m_tooltip.visible = true;
            m_tooltip.border_col = syn.active ? color_f(0.98f, 0.80f, 0.24f) : color_f(0.45f, 0.55f, 0.68f);
            m_tooltip.title_col = syn.active ? color_f(0.99f, 0.88f, 0.42f) : color_f(0.84f, 0.88f, 0.94f);
            m_tooltip.title = syn.title;
            m_tooltip.sub = syn.active ? "Синергия веток: АКТИВНА" : "Синергия веток: Не открыта";
            m_tooltip.stats = syn.desc;
        }});
    }

    // Footer bar
    const int fy = y0 + h - 41;
    const int respec_c = m_world->get_respec_cost();
    std::string rtxt = "Сбросить";
    if (respec_c > 0) {
        char rb[48];
        snprintf(rb, sizeof(rb), "Сбросить (%d зол.)", respec_c);
        rtxt = rb;
    }
    make_button(make_rect(x0 + 14, fy, 170, 30), rtxt, color_f(0.76f, 0.28f, 0.22f),
                [this]() { m_world->respec_talents(); });

    char pstr[96];
    snprintf(pstr, sizeof(pstr), "Очков: %d · Армия: %d/%d (Ур. %d)",
                  pts, m_world->get_army_count(), m_world->compute_squad_caps().total, plvl);
    draw_text(m_font_14, pstr, make_rect(x0 + 190, fy, w - 336, 30), color_f(0.99f, 0.85f, 0.36f), true, true);

    make_button(make_rect(x0 + w - 138, fy, 124, 30), "Принять", color_f(0.86f, 0.66f, 0.24f),
                [this]() { m_modal = HudModal::None; });
}

void GameHUD::render_modal_spellbook(int sw, int sh) {
    const int w = 780, h = 492;
    const int x0 = (sw - w) / 2;
    const int y0 = std::max(10, (sh - 94 - h) / 2);
    const irr::core::recti win(x0, y0, x0 + w, y0 + h);
    draw_panel(win, color_f(0.048f, 0.060f, 0.098f, 0.97f), color_f(0.68f, 0.46f, 0.96f), 2);
    m_blocking_rects.push_back(win);

    draw_text(m_font_18, "Книга умений и талантов", make_rect(x0 + 16, y0 + 10, 340, 26), color_f(0.92f, 0.82f, 1.0f));
    draw_text(m_font_11, "Перетащите ЛКМ способность на нижнюю панель · ПКМ — применить",
              make_rect(x0 + 280, y0 + 14, 380, 20), color_f(0.74f, 0.84f, 0.94f), true, true);
    make_button(make_rect(x0 + w - 128, y0 + 10, 114, 28), "Закрыть [" + key_short(m_keybinds.spellbook_win) + "]",
                color_f(0.94f, 0.27f, 0.27f), [this]() { m_modal = HudModal::None; });

    const irr::core::recti body(x0 + 12, y0 + 46, x0 + w - 12, y0 + h - 12);
    draw_panel(body, color_f(0.035f, 0.045f, 0.080f, 0.95f), color_f(0.36f, 0.32f, 0.48f), 1);

    const auto& defs = action_defs();
    const auto& order = spellbook_order();
    const int cw = 368, ch = 50;

    for (size_t i = 0; i < order.size(); ++i) {
        const std::string& ab_id = order[i];
        auto it = defs.find(ab_id);
        if (it == defs.end()) continue;
        const ActionAbilityDef& def = it->second;

        const int col = static_cast<int>(i % 2);
        const int row = static_cast<int>(i / 2);
        const int cx = body.UpperLeftCorner.X + 8 + col * (cw + 8);
        const int cy = body.UpperLeftCorner.Y + 8 + row * (ch + 3);
        const irr::core::recti card(cx, cy, cx + cw, cy + ch);

        const bool unlocked = m_world->is_ability_unlocked(ab_id);
        const bool hov = pt_in_rect(m_mouse_x, m_mouse_y, card);
        const irr::video::SColor bd = unlocked ? (hov ? lighten_col(def.color, 0.25f) : def.color) : color_f(0.34f, 0.36f, 0.44f);
        const irr::video::SColor bg = unlocked ? color_f(0.07f, 0.09f, 0.15f, 0.96f) : color_f(0.05f, 0.06f, 0.09f, 0.88f);
        draw_panel(card, bg, bd, hov ? 2 : 1);

        const irr::video::SColor icon_tint = unlocked ? irr::video::SColor(255, 255, 255, 255) : irr::video::SColor(180, 105, 110, 125);
        draw_icon(get_ability_icon(ab_id, def.color), make_rect(cx + 6, cy + 6, 38, 38), icon_tint);

        const irr::core::recti title_r(cx + 50, cy + 4, cx + cw - 114, cy + 22);
        draw_text(m_font_14, truncate_utf8_px(m_font_14, def.full_name, title_r.getWidth()),
                  title_r, unlocked ? lighten_col(def.color, 0.28f) : color_f(0.62f, 0.64f, 0.72f), false, true, true, &title_r);

        std::string badge;
        irr::video::SColor bcol = color_f(0.38f, 0.82f, 1.0f);
        if (!unlocked) {
            badge = "В талантах";
            bcol = color_f(0.90f, 0.42f, 0.42f);
        } else if (ab_id == "auto_attack") {
            badge = m_world->is_auto_attack_enabled() ? "АВТО: ВКЛ" : "АВТО: ВЫКЛ";
            bcol = m_world->is_auto_attack_enabled() ? color_f(0.32f, 0.94f, 0.56f) : color_f(0.75f, 0.78f, 0.84f);
        } else if (def.cost != "0") {
            badge = def.cost + " МП";
        } else {
            badge = "Доступно";
            bcol = color_f(0.34f, 0.90f, 0.62f);
        }
        const irr::core::recti badge_r(cx + cw - 110, cy + 5, cx + cw - 8, cy + 21);
        draw_text(m_font_11, badge, badge_r, bcol, true, true, true, &badge_r);

        const irr::core::recti desc_r(cx + 50, cy + 24, cx + cw - 8, cy + 44);
        draw_text(m_font_11, truncate_utf8_px(m_font_11, def.desc, desc_r.getWidth()),
                  desc_r, unlocked ? color_f(0.82f, 0.88f, 0.94f) : color_f(0.56f, 0.60f, 0.68f), false, true, true, &desc_r);

        m_click_zones.push_back(ClickZone{
            card,
            [this, ab_id]() {
                m_drag_ability = ab_id;
                m_drag_slot = -1;
                m_drag_start_x = m_mouse_x;
                m_drag_start_y = m_mouse_y;
                m_drag_active = false;
            },
            [this, ab_id]() {
                if (m_world) m_world->trigger_ability(ab_id);
            },
            [this, def, unlocked]() {
                set_ability_tooltip(def);
                m_tooltip.hint = unlocked
                    ? "Перетащите ЛКМ на слот панели действий · ПКМ — применить"
                    : "Откройте умение в окне Талантов [N] · можно вынести на панель заранее";
            }
        });
    }
}

void GameHUD::render_modal_world_map(int sw, int sh) {
    const int w = 760, h = 540;
    const int x0 = (sw - w) / 2;
    const int y0 = (sh - h) / 2;
    const irr::core::recti win(x0, y0, x0 + w, y0 + h);
    draw_panel(win, color_f(0.06f, 0.08f, 0.13f, 0.96f), color_f(0.18f, 0.83f, 0.75f), 2);
    m_blocking_rects.push_back(win);

    draw_text(m_font_18, "Карта острова (7 биомов и Святилище)", make_rect(x0 + 16, y0 + 12, 560, 28), color_f(0.18f, 0.83f, 0.75f));
    make_button(make_rect(x0 + w - 130, y0 + 12, 114, 30), "Закрыть [" + key_short(m_keybinds.map_win) + "]",
                color_f(0.94f, 0.27f, 0.27f), [this]() { m_modal = HudModal::None; });

    const irr::core::recti map_box(x0 + 16, y0 + 54, x0 + 16 + 466, y0 + 54 + 466);
    m_world_map_rect = map_box;
    render_radar_contents(map_box, true, 1.0f);
    draw_text(m_font_11, "Колесо: масштаб  ·  ЛКМ: перемещение",
              make_rect(map_box.UpperLeftCorner.X + 8, map_box.LowerRightCorner.Y - 20, map_box.getWidth() - 16, 16),
              color_f(0.90f, 0.94f, 0.98f), true, true);

    const int tx = x0 + 498;
    draw_text(m_font_14, "Обозначения зон:", make_rect(tx, y0 + 56, 240, 22), color_f(0.95f, 0.90f, 0.72f));
    draw_text(m_font_11, "Карта служит для осмотра мира.\nНажатие на область карты не\nперемещает персонажа.", make_rect(tx, y0 + 88, 244, 66), color_f(0.82f, 0.88f, 0.94f));
    const auto& specs = WorldData::get_zone_specs();
    int legend_y = y0 + 170;
    for (const auto& sp : specs) {
        draw_panel(make_rect(tx, legend_y + 3, 12, 12), sp.accent, sp.accent, 1);
        draw_text(m_font_11, std::to_string(sp.level) + ". " + sp.biome_name,
                  make_rect(tx + 20, legend_y, 218, 20), color_f(0.86f, 0.90f, 0.96f));
        legend_y += 34;
    }
    draw_panel(make_rect(tx, legend_y + 3, 12, 12), color_f(0.96f, 0.62f, 0.04f), color_f(0.96f, 0.62f, 0.04f), 1);
    draw_text(m_font_11, "7. Плато Цитадели · боссы",
              make_rect(tx + 20, legend_y, 218, 20), color_f(0.98f, 0.78f, 0.32f));
}

void GameHUD::render_modal_shop(int sw, int sh) {
    const int w = 880, h = 590;
    const int x0 = (sw - w) / 2;
    const int y0 = (sh - h) / 2;
    const irr::core::recti win(x0, y0, x0 + w, y0 + h);
    draw_panel(win, color_f(0.05f, 0.07f, 0.12f, 0.97f), color_f(0.96f, 0.74f, 0.22f), 2);
    m_blocking_rects.push_back(win);

    draw_text(m_font_18, "Лавка Интенданта Моргрейна", make_rect(x0 + 16, y0 + 12, 460, 28), color_f(0.99f, 0.85f, 0.42f));
    const int gold = m_world->get_gold();
    char gb[48];
    snprintf(gb, sizeof(gb), "Золото: %d", gold);
    draw_text(m_font_14, gb, make_rect(x0 + w - 280, y0 + 14, 140, 24), color_f(0.99f, 0.86f, 0.30f), true, true);
    make_button(make_rect(x0 + w - 124, y0 + 12, 108, 30), "Закрыть [" + key_short(m_keybinds.shop_win) + "]",
                color_f(0.94f, 0.27f, 0.27f), [this]() { m_modal = HudModal::None; });

    const char* tab_names[3] = {"Товары и зелья", "Заточка (+1..+3)", "Продажа из сумок"};
    for (int t = 0; t < 3; ++t) {
        const bool sel = (m_shop_tab == t);
        make_button(make_rect(x0 + 16 + t * 204, y0 + 50, 198, 30), tab_names[t],
                    sel ? color_f(0.96f, 0.74f, 0.22f) : color_f(0.36f, 0.38f, 0.44f),
                    [this, t]() { m_shop_tab = t; m_shop_scroll_row = 0; }, m_font_11, false,
                    sel ? color_f(0.16f, 0.14f, 0.08f, 0.98f) : color_f(0.08f, 0.10f, 0.15f, 0.94f));
    }

    const irr::core::recti body(x0 + 16, y0 + 88, x0 + w - 16, y0 + h - 14);
    draw_panel(body, color_f(0.04f, 0.05f, 0.09f, 0.94f), color_f(0.36f, 0.38f, 0.44f), 1);
    m_shop_scroll_rect = body;

    if (m_shop_tab == 0) {
        draw_text(m_font_14, "Экипировка по уровню (до 20 ур. макс. синее; с 20 — эпич./лег.):",
                  make_rect(body.UpperLeftCorner.X + 12, body.UpperLeftCorner.Y + 8, 636, 22), color_f(0.76f, 0.88f, 0.98f));
        make_button(make_rect(body.LowerRightCorner.X - 180, body.UpperLeftCorner.Y + 6, 168, 28), "Обновить (15 зол.)",
                    color_f(0.22f, 0.74f, 0.97f), [this]() { m_world->refresh_merchant(); });

        const int card_w = 408;
        const int card_h = 70;
        const int text_x_off = 52;
        const int title_w = card_w - text_x_off - 8;
        const int btn_w = 128;
        const int btn_h = 20;
        const int line1_w = title_w;
        const int line2_w = card_w - text_x_off - btn_w - 16;

        const auto& stock = m_world->get_merchant_stock();
        for (size_t i = 0; i < stock.size() && i < 6; ++i) {
            const int col = static_cast<int>(i % 2);
            const int row = static_cast<int>(i / 2);
            const int cx = body.UpperLeftCorner.X + 12 + col * 416;
            const int cy = body.UpperLeftCorner.Y + 40 + row * 76;
            const irr::core::recti card(cx, cy, cx + card_w, cy + card_h);
            const Item& item = stock[i];
            if (item.valid) {
                const irr::video::SColor rc = LootSystem::get_rarity_color(item.rarity);
                draw_panel(card, LootSystem::get_rarity_bg(item.rarity), rc, 2);
                draw_icon(get_item_icon(item.icon_key, rc), make_rect(cx + 8, cy + 14, 36, 36));

                const irr::core::recti title_r = make_rect(cx + text_x_off, cy + 5, title_w, 18);
                draw_text(m_font_14, truncate_utf8_px(m_font_14, item.name, title_w), title_r, rc, false, true, true, &title_r);

                const std::string stats_line = LootSystem::get_slot_label(item.slot) + " · " + replace_newlines(LootSystem::format_item_stats(item), ", ");
                const std::vector<std::string> lines = wrap_utf8_lines(m_font_11, stats_line, {line1_w, line2_w});
                if (!lines.empty()) {
                    const irr::core::recti r0 = make_rect(cx + text_x_off, cy + 25, line1_w, 16);
                    draw_text(m_font_11, lines[0], r0, color_f(0.84f, 0.90f, 0.94f), false, true, true, &r0);
                }
                if (lines.size() > 1) {
                    const irr::core::recti r1 = make_rect(cx + text_x_off, cy + 43, line2_w, 16);
                    draw_text(m_font_11, lines[1], r1, color_f(0.84f, 0.90f, 0.94f), false, true, true, &r1);
                }

                m_click_zones.push_back(ClickZone{card, nullptr, nullptr, [this, item]() { set_item_tooltip(item, "shop"); }});
                char pbuf[32];
                snprintf(pbuf, sizeof(pbuf), "Купить · %d з.", item.buy_price);
                const int sidx = static_cast<int>(i);
                make_button(make_rect(cx + card_w - btn_w - 8, cy + card_h - btn_h - 5, btn_w, btn_h),
                            pbuf, color_f(0.96f, 0.74f, 0.24f),
                            [this, sidx]() { m_world->buy_merchant_item(sidx); }, m_font_11, gold < item.buy_price);
            } else {
                draw_panel(card, color_f(0.05f, 0.06f, 0.09f, 0.8f), color_f(0.24f, 0.28f, 0.34f), 1);
                draw_text(m_font_14, "Продано", card, color_f(0.50f, 0.55f, 0.62f), true, true);
            }
        }

        draw_text(m_font_14, "Зелья и свитки (усиления на 60 сек):", make_rect(body.UpperLeftCorner.X + 12, body.UpperLeftCorner.Y + 282, 520, 22), color_f(0.32f, 0.90f, 0.56f));
        const char* effs[4] = {"potion_hp", "potion_mana", "scroll_power", "scroll_armor"};
        for (int i = 0; i < 4; ++i) {
            const std::string eff = effs[i];
            const Item sample = LootSystem::make_consumable(eff, 1);
            const irr::video::SColor rc = LootSystem::get_rarity_color(sample.rarity);
            const int col = i % 2;
            const int row = i / 2;
            const int cx = body.UpperLeftCorner.X + 12 + col * 416;
            const int cy = body.UpperLeftCorner.Y + 312 + row * 76;
            const irr::core::recti card(cx, cy, cx + card_w, cy + card_h);
            draw_panel(card, LootSystem::get_rarity_bg(sample.rarity), rc, 2);
            draw_icon(get_item_icon(sample.icon_key, rc), make_rect(cx + 8, cy + 14, 36, 36));

            const irr::core::recti title_r = make_rect(cx + text_x_off, cy + 5, title_w, 18);
            draw_text(m_font_14, truncate_utf8_px(m_font_14, sample.name, title_w), title_r, rc, false, true, true, &title_r);

            const std::vector<std::string> lines = wrap_utf8_lines(m_font_11, sample.desc, {line1_w, line2_w});
            if (!lines.empty()) {
                const irr::core::recti r0 = make_rect(cx + text_x_off, cy + 25, line1_w, 16);
                draw_text(m_font_11, lines[0], r0, color_f(0.84f, 0.90f, 0.94f), false, true, true, &r0);
            }
            if (lines.size() > 1) {
                const irr::core::recti r1 = make_rect(cx + text_x_off, cy + 43, line2_w, 16);
                draw_text(m_font_11, lines[1], r1, color_f(0.84f, 0.90f, 0.94f), false, true, true, &r1);
            }

            m_click_zones.push_back(ClickZone{card, nullptr, nullptr, [this, sample]() { set_item_tooltip(sample, "shop"); }});
            char pbuf[32];
            snprintf(pbuf, sizeof(pbuf), "Купить · %d з.", sample.buy_price);
            make_button(make_rect(cx + card_w - btn_w - 8, cy + card_h - btn_h - 5, btn_w, btn_h), pbuf, rc,
                        [this, eff]() { m_world->buy_consumable(eff); }, m_font_11, gold < sample.buy_price);
        }
    } else if (m_shop_tab == 1) {
        draw_text(m_font_14, "Улучшение надетого снаряжения за золото (до +3, +26% характеристик):",
                  make_rect(body.UpperLeftCorner.X + 12, body.UpperLeftCorner.Y + 10, 760, 22), color_f(0.98f, 0.82f, 0.36f));
        const auto& eq = m_world->get_equipped_gear();
        std::vector<std::string> slots;
        for (const auto& s : LootSystem::equip_slots()) {
            auto it = eq.find(s);
            if (it != eq.end() && it->second.valid) slots.push_back(s);
        }
        const int vis = 7;
        m_shop_scroll_row = clamp_i(m_shop_scroll_row, 0, std::max(0, static_cast<int>(slots.size()) - vis));
        for (int i = 0; i < vis && (i + m_shop_scroll_row) < static_cast<int>(slots.size()); ++i) {
            const std::string& sid = slots[static_cast<size_t>(i + m_shop_scroll_row)];
            const Item& item = eq.at(sid);
            const irr::video::SColor rc = LootSystem::get_rarity_color(item.rarity);
            const int cy = body.UpperLeftCorner.Y + 42 + i * 60;
            const irr::core::recti card(body.UpperLeftCorner.X + 12, cy, body.LowerRightCorner.X - 36, cy + 54);
            const int text_w = std::max(120, card.getWidth() - 240);
            draw_panel(card, color_f(0.06f, 0.09f, 0.14f, 0.94f), rc, 1);
            draw_icon(get_item_icon(item.icon_key, rc), make_rect(card.UpperLeftCorner.X + 8, cy + 10, 34, 34));
            const irr::core::recti tr = make_rect(card.UpperLeftCorner.X + 50, cy + 6, text_w, 20);
            draw_text(m_font_14, truncate_utf8_px(m_font_14, item.name + " (" + LootSystem::get_slot_label(sid) + ")", text_w),
                      tr, rc, false, true, true, &tr);
            const irr::core::recti sr = make_rect(card.UpperLeftCorner.X + 50, cy + 28, text_w, 18);
            draw_text(m_font_11, truncate_utf8_px(m_font_11, replace_newlines(LootSystem::format_item_stats(item), " · "), text_w),
                      sr, color_f(0.75f, 0.88f, 0.78f), false, true, true, &sr);
            const int cost = LootSystem::get_upgrade_cost(item);
            char ub[48];
            if (item.upgrade_level >= 3) snprintf(ub, sizeof(ub), "Макс. (+3)");
            else snprintf(ub, sizeof(ub), "Заточить +%d (%d зол.)", item.upgrade_level + 1, cost);
            make_button(make_rect(card.LowerRightCorner.X - 178, cy + 10, 168, 34), ub, color_f(0.98f, 0.76f, 0.24f),
                        [this, sid]() { m_world->upgrade_equipped(sid); }, m_font_11, item.upgrade_level >= 3 || gold < cost);
        }
        if (static_cast<int>(slots.size()) > vis) {
            make_button(make_rect(body.LowerRightCorner.X - 30, body.UpperLeftCorner.Y + 42, 22, 24), "^", color_f(0.6f, 0.7f, 0.8f),
                        [this]() { m_shop_scroll_row = std::max(0, m_shop_scroll_row - 1); });
            make_button(make_rect(body.LowerRightCorner.X - 30, body.LowerRightCorner.Y - 34, 22, 24), "v", color_f(0.6f, 0.7f, 0.8f),
                        [this, &slots, vis]() { m_shop_scroll_row = std::min(static_cast<int>(slots.size()) - vis, m_shop_scroll_row + 1); });
        }
    } else {
        draw_text(m_font_14, "Быстрая продажа предметов из сумок:", make_rect(body.UpperLeftCorner.X + 12, body.UpperLeftCorner.Y + 10, 520, 22), color_f(0.86f, 0.90f, 0.95f));
        make_button(make_rect(body.LowerRightCorner.X - 230, body.UpperLeftCorner.Y + 6, 218, 30), "Продать всё серое/белое",
                    color_f(0.96f, 0.72f, 0.24f), [this]() { m_world->sell_all_junk(); });

        const auto& inv = m_world->get_inventory();
        std::vector<int> valid_indices;
        for (int i = 0; i < static_cast<int>(inv.size()); ++i) {
            if (inv[static_cast<size_t>(i)].valid) valid_indices.push_back(i);
        }
        const int vis = 7;
        m_shop_scroll_row = clamp_i(m_shop_scroll_row, 0, std::max(0, static_cast<int>(valid_indices.size()) - vis));
        if (valid_indices.empty()) {
            draw_text(m_font_14, "Сумки пусты — нечего продавать.", make_rect(body.UpperLeftCorner.X + 16, body.UpperLeftCorner.Y + 60, 400, 24), color_f(0.65f, 0.70f, 0.78f));
        }
        for (int i = 0; i < vis && (i + m_shop_scroll_row) < static_cast<int>(valid_indices.size()); ++i) {
            const int idx = valid_indices[static_cast<size_t>(i + m_shop_scroll_row)];
            const Item& item = inv[static_cast<size_t>(idx)];
            const irr::video::SColor rc = LootSystem::get_rarity_color(item.rarity);
            const int cy = body.UpperLeftCorner.Y + 42 + i * 60;
            const irr::core::recti card(body.UpperLeftCorner.X + 12, cy, body.LowerRightCorner.X - 36, cy + 54);
            const int text_w = std::max(120, card.getWidth() - 222);
            draw_panel(card, color_f(0.06f, 0.08f, 0.13f, 0.94f), rc, 1);
            draw_icon(get_item_icon(item.icon_key, rc), make_rect(card.UpperLeftCorner.X + 8, cy + 10, 34, 34));
            const irr::core::recti tr = make_rect(card.UpperLeftCorner.X + 50, cy + 6, text_w, 20);
            draw_text(m_font_14, truncate_utf8_px(m_font_14, item.name + " (" + LootSystem::get_rarity_label(item.rarity) + ")", text_w),
                      tr, rc, false, true, true, &tr);
            const irr::core::recti sr = make_rect(card.UpperLeftCorner.X + 50, cy + 28, text_w, 18);
            draw_text(m_font_11, truncate_utf8_px(m_font_11, replace_newlines(LootSystem::format_item_stats(item), " · "), text_w),
                      sr, color_f(0.75f, 0.80f, 0.86f), false, true, true, &sr);
            char sb[48];
            snprintf(sb, sizeof(sb), "Продать (+%d зол.)", item.gold_value);
            make_button(make_rect(card.LowerRightCorner.X - 160, cy + 10, 150, 34), sb, color_f(0.96f, 0.72f, 0.24f),
                        [this, idx]() { m_world->sell_item(idx); });
        }
        if (static_cast<int>(valid_indices.size()) > vis) {
            make_button(make_rect(body.LowerRightCorner.X - 30, body.UpperLeftCorner.Y + 42, 22, 24), "^", color_f(0.6f, 0.7f, 0.8f),
                        [this]() { m_shop_scroll_row = std::max(0, m_shop_scroll_row - 1); });
            make_button(make_rect(body.LowerRightCorner.X - 30, body.LowerRightCorner.Y - 34, 22, 24), "v", color_f(0.6f, 0.7f, 0.8f),
                        [this, &valid_indices, vis]() { m_shop_scroll_row = std::min(static_cast<int>(valid_indices.size()) - vis, m_shop_scroll_row + 1); });
        }
    }
}


void GameHUD::apply_display_mode(int width, int height, bool fullscreen) {
    if (!m_device || !m_driver || width < 800 || height < 600 || width > 7680 || height > 4320) return;
#ifdef _WIN32
    HWND hwnd = reinterpret_cast<HWND>(m_driver->getExposedVideoData().D3D9.HWnd);
    if (!hwnd) hwnd = GetActiveWindow();
    if (!hwnd) hwnd = GetForegroundWindow();
    DWORD pid = 0;
    if (hwnd) GetWindowThreadProcessId(hwnd, &pid);
    if (!hwnd || pid != GetCurrentProcessId()) {
        m_toast_text = "Не удалось определить окно игры";
        m_toast_timer = 2.5f;
        return;
    }

    static int s_last_windowed_w = 1280;
    static int s_last_windowed_h = 720;
    if (!m_fullscreen && m_resolution_width >= 800 && m_resolution_height >= 600) {
        s_last_windowed_w = m_resolution_width;
        s_last_windowed_h = m_resolution_height;
    }

    ChangeDisplaySettingsW(nullptr, 0);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    HMONITOR mon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    const bool has_mon = (mon != nullptr && GetMonitorInfoW(mon, &mi) != FALSE);
    const int mon_x = has_mon ? mi.rcMonitor.left : 0;
    const int mon_y = has_mon ? mi.rcMonitor.top : 0;
    const int mon_w = has_mon ? std::max(800, static_cast<int>(mi.rcMonitor.right - mi.rcMonitor.left))
                              : std::max(800, GetSystemMetrics(SM_CXSCREEN));
    const int mon_h = has_mon ? std::max(600, static_cast<int>(mi.rcMonitor.bottom - mi.rcMonitor.top))
                              : std::max(600, GetSystemMetrics(SM_CYSCREEN));

    if (fullscreen) {
        SetWindowLongPtrW(hwnd, GWL_STYLE, static_cast<LONG_PTR>(WS_POPUP | WS_VISIBLE));
        SetWindowPos(hwnd, HWND_TOP, mon_x, mon_y, mon_w, mon_h, SWP_FRAMECHANGED | SWP_SHOWWINDOW);
    } else {
        int target_w = width;
        int target_h = height;
        if (m_fullscreen && target_w >= mon_w && target_h >= mon_h) {
            target_w = (s_last_windowed_w < mon_w) ? s_last_windowed_w : 1280;
            target_h = (s_last_windowed_h < mon_h) ? s_last_windowed_h : 720;
        } else {
            s_last_windowed_w = target_w;
            s_last_windowed_h = target_h;
        }
        const int work_x = has_mon ? mi.rcWork.left : 0;
        const int work_y = has_mon ? mi.rcWork.top : 0;
        const int work_w = has_mon ? std::max(800, static_cast<int>(mi.rcWork.right - mi.rcWork.left)) : mon_w;
        const int work_h = has_mon ? std::max(600, static_cast<int>(mi.rcWork.bottom - mi.rcWork.top)) : mon_h;
        const DWORD style = WS_OVERLAPPEDWINDOW | WS_VISIBLE;
        SetWindowLongPtrW(hwnd, GWL_STYLE, static_cast<LONG_PTR>(style));
        RECT r{0, 0, target_w, target_h};
        AdjustWindowRect(&r, style, FALSE);
        const int ww = r.right - r.left;
        const int hh = r.bottom - r.top;
        const int x = work_x + std::max(0, (work_w - ww) / 2);
        const int y = work_y + std::max(0, (work_h - hh) / 2);
        SetWindowPos(hwnd, HWND_NOTOPMOST, x, y, ww, hh, SWP_FRAMECHANGED | SWP_SHOWWINDOW);
    }
    m_device->setResizable(!fullscreen);
    RECT client_rect{};
    GetClientRect(hwnd, &client_rect);
    const int client_width = std::max(1, static_cast<int>(client_rect.right - client_rect.left));
    const int client_height = std::max(1, static_cast<int>(client_rect.bottom - client_rect.top));
    m_resolution_width = client_width;
    m_resolution_height = client_height;
    m_fullscreen = fullscreen;
    m_driver->OnResize(irr::core::dimension2du(static_cast<irr::u32>(client_width), static_cast<irr::u32>(client_height)));
    char msg[96];
    snprintf(msg, sizeof(msg), "%s: %d x %d", fullscreen ? "Полный экран" : "Оконный режим", client_width, client_height);
    m_toast_text = msg;
    m_toast_timer = 2.8f;
#else
    (void)fullscreen;
    m_toast_text = "Смена режима экрана доступна в Windows-сборке";
    m_toast_timer = 2.8f;
#endif
}

void GameHUD::render_modal_settings(int sw, int sh) {
    const int w = 660, h = 510;
    const int x0 = (sw - w) / 2;
    const int y0 = (sh - h) / 2;
    const irr::core::recti win(x0, y0, x0 + w, y0 + h);
    draw_panel(win, color_f(0.05f, 0.07f, 0.12f, 0.97f), color_f(0.55f, 0.64f, 0.78f), 2);
    m_blocking_rects.push_back(win);

    draw_text(m_font_18, "Настройки игры", make_rect(x0 + 16, y0 + 12, 300, 28), color_f(0.95f, 0.90f, 0.72f));
    make_button(make_rect(x0 + w - 134, y0 + 12, 118, 30), "Закрыть [Esc]", color_f(0.94f, 0.27f, 0.27f),
                [this]() { m_rebinding_action.clear(); m_modal = HudModal::None; });

    const char* tabs[5] = {"Графика", "Звук", "Клавиши", "3D модели", "Админ"};
    for (int t = 0; t < 5; ++t) {
        const bool sel = (m_settings_tab == t);
        make_button(make_rect(x0 + 16 + t * 126, y0 + 50, 120, 30), tabs[t],
                    sel ? color_f(0.86f, 0.68f, 0.26f) : color_f(0.36f, 0.42f, 0.50f),
                    [this, t]() { m_settings_tab = t; }, m_font_11, false,
                    sel ? color_f(0.16f, 0.14f, 0.08f, 0.98f) : color_f(0.08f, 0.10f, 0.15f, 0.94f));
    }

    const irr::core::recti body(x0 + 16, y0 + 88, x0 + w - 16, y0 + h - 16);
    draw_panel(body, color_f(0.04f, 0.05f, 0.09f, 0.94f), color_f(0.32f, 0.36f, 0.44f), 1);

    auto apply_gfx = [this](const std::string& p, float dist, bool shd, int fps) {
        m_gfx_preset = p;
        m_render_dist = dist;
        m_shadows_on = shd;
        m_fps_limit = fps;
        m_world->apply_graphics_settings(dist, shd, fps);
    };

    if (m_settings_tab == 0) {
        draw_text(m_font_14, "Разрешение (без растягивания):", make_rect(body.UpperLeftCorner.X+12, body.UpperLeftCorner.Y+8, 590, 20), color_f(0.86f,0.90f,0.96f));
        const int rw[4]={1280,1366,1600,1920}, rh[4]={720,768,900,1080};
        const char* rl[4]={"1280 x 720","1366 x 768","1600 x 900","1920 x 1080"};
        for(int i=0;i<4;++i){
            const bool sel=m_resolution_width==rw[i] && m_resolution_height==rh[i];
            make_button(make_rect(body.UpperLeftCorner.X+12+i*150,body.UpperLeftCorner.Y+30,142,28),rl[i],
                sel?color_f(0.22f,0.74f,0.97f):color_f(0.36f,0.42f,0.50f),
                [this,w=rw[i],h=rh[i]](){apply_display_mode(w,h,m_fullscreen);},m_font_11);
        }
        draw_text(m_font_14,"Режим экрана:",make_rect(body.UpperLeftCorner.X+12,body.UpperLeftCorner.Y+66,210,20),color_f(0.86f,0.90f,0.96f));
        make_button(make_rect(body.UpperLeftCorner.X+230,body.UpperLeftCorner.Y+64,164,28),"Оконный",
            !m_fullscreen?color_f(0.22f,0.74f,0.97f):color_f(0.36f,0.42f,0.50f),
            [this](){apply_display_mode(m_resolution_width,m_resolution_height,false);},m_font_11);
        make_button(make_rect(body.UpperLeftCorner.X+402,body.UpperLeftCorner.Y+64,190,28),"Полный экран",
            m_fullscreen?color_f(0.22f,0.74f,0.97f):color_f(0.36f,0.42f,0.50f),
            [this](){apply_display_mode(m_resolution_width,m_resolution_height,true);},m_font_11);
        draw_text(m_font_14,"Качество графики:",make_rect(body.UpperLeftCorner.X+12,body.UpperLeftCorner.Y+102,250,20),color_f(0.86f,0.90f,0.96f));
        make_button(make_rect(body.UpperLeftCorner.X+12,body.UpperLeftCorner.Y+124,184,30),"Низкое (FPS)",color_f(0.28f,0.84f,0.50f),[apply_gfx](){apply_gfx("low",34.0f,false,120);},m_font_11);
        make_button(make_rect(body.UpperLeftCorner.X+204,body.UpperLeftCorner.Y+124,184,30),"Среднее",color_f(0.22f,0.74f,0.97f),[apply_gfx](){apply_gfx("medium",48.0f,false,60);},m_font_11);
        make_button(make_rect(body.UpperLeftCorner.X+396,body.UpperLeftCorner.Y+124,196,30),"Высокое",color_f(0.96f,0.62f,0.04f),[apply_gfx](){apply_gfx("high",64.0f,true,60);},m_font_11);
        draw_text(m_font_14,"Дальность прорисовки:",make_rect(body.UpperLeftCorner.X+12,body.UpperLeftCorner.Y+164,190,20),color_f(0.88f,0.92f,0.96f));
        m_dist_slider_rect=make_rect(body.UpperLeftCorner.X+204,body.UpperLeftCorner.Y+166,300,18);
        draw_bar(m_dist_slider_rect,(m_render_dist-24.0f)/76.0f,color_f(0.22f,0.74f,0.97f),color_f(0.06f,0.08f,0.12f),color_f(0.42f,0.48f,0.58f),"",nullptr);
        char db[24]; snprintf(db,sizeof(db),"%d м",static_cast<int>(std::lround(m_render_dist)));
        draw_text(m_font_14,db,make_rect(body.UpperLeftCorner.X+514,body.UpperLeftCorner.Y+164,72,20),color_f(0.95f,0.90f,0.72f));
        const std::string sh_txt=std::string(m_shadows_on?"[V] ":"[ ] ")+"Динамические тени";
        make_button(make_rect(body.UpperLeftCorner.X+12,body.UpperLeftCorner.Y+198,260,28),sh_txt,
            m_shadows_on?color_f(0.96f,0.62f,0.04f):color_f(0.45f,0.50f,0.58f),
            [this,apply_gfx](){apply_gfx("custom",m_render_dist,!m_shadows_on,m_fps_limit);},m_font_11);
        draw_text(m_font_14,"Ограничение FPS:",make_rect(body.UpperLeftCorner.X+12,body.UpperLeftCorner.Y+234,170,22),color_f(0.88f,0.92f,0.96f));
        const int fps[4]={30,60,120,0}; const char* fl[4]={"30 FPS","60 FPS","120 FPS","Без лимита"};
        for(int i=0;i<4;++i){const int v=fps[i];const bool sel=m_fps_limit==v;
            make_button(make_rect(body.UpperLeftCorner.X+180+i*102,body.UpperLeftCorner.Y+232,96,28),fl[i],
                sel?color_f(0.22f,0.74f,0.97f):color_f(0.36f,0.42f,0.50f),
                [this,apply_gfx,v](){apply_gfx("custom",m_render_dist,m_shadows_on,v);},m_font_11);}
        make_button(make_rect(body.UpperLeftCorner.X+12,body.LowerRightCorner.Y-42,176,30),"Выйти из игры",
            color_f(0.88f,0.22f,0.22f),[this](){if(m_device)m_device->closeDevice();},m_font_11);
    } else if (m_settings_tab == 1) {
        const std::string m_txt = std::string(m_muted ? "[V] " : "[ ] ") + "Отключить весь звук (Mute)";
        make_button(make_rect(body.UpperLeftCorner.X + 16, body.UpperLeftCorner.Y + 20, 320, 32), m_txt,
                    m_muted ? color_f(0.94f, 0.30f, 0.30f) : color_f(0.28f, 0.84f, 0.50f),
                    [this]() {
                        m_muted = !m_muted;
                        if (m_audio) m_audio->set_muted(m_muted);
                    }, m_font_14);

        draw_text(m_font_14, "Громкость музыки:", make_rect(body.UpperLeftCorner.X + 16, body.UpperLeftCorner.Y + 80, 190, 24), color_f(0.88f, 0.92f, 0.96f));
        m_music_slider_rect = make_rect(body.UpperLeftCorner.X + 216, body.UpperLeftCorner.Y + 82, 320, 20);
        draw_bar(m_music_slider_rect, m_music_vol, color_f(0.18f, 0.83f, 0.75f), color_f(0.06f, 0.08f, 0.12f), color_f(0.42f, 0.48f, 0.58f), "", nullptr);
        char mb[24];
        snprintf(mb, sizeof(mb), "%d%%", static_cast<int>(std::lround(m_music_vol * 100.0f)));
        draw_text(m_font_14, mb, make_rect(body.UpperLeftCorner.X + 546, body.UpperLeftCorner.Y + 80, 60, 24), color_f(0.95f, 0.90f, 0.72f));

        draw_text(m_font_14,"Музыка по кругу:",make_rect(body.UpperLeftCorner.X+16,body.UpperLeftCorner.Y+176,190,24),color_f(0.88f,0.92f,0.96f));
        const std::string music_name=m_audio?m_audio->get_music_file_name():"Файл не выбран";
        draw_text(m_font_11,music_name,make_rect(body.UpperLeftCorner.X+16,body.UpperLeftCorner.Y+198,360,20),color_f(0.72f,0.82f,0.92f));
        make_button(make_rect(body.UpperLeftCorner.X+390,body.UpperLeftCorner.Y+194,200,30),"Выбрать мой файл...",color_f(0.22f,0.74f,0.97f),
            [this](){if(m_audio&&m_audio->choose_music_file()){m_toast_text="Ваша музыка включена по кругу";m_toast_timer=2.8f;}},m_font_11);
        draw_text(m_font_14, "Громкость эффектов:", make_rect(body.UpperLeftCorner.X + 16, body.UpperLeftCorner.Y + 132, 190, 24), color_f(0.88f, 0.92f, 0.96f));
        m_sfx_slider_rect = make_rect(body.UpperLeftCorner.X + 216, body.UpperLeftCorner.Y + 134, 320, 20);
        draw_bar(m_sfx_slider_rect, m_sfx_vol, color_f(0.96f, 0.72f, 0.24f), color_f(0.06f, 0.08f, 0.12f), color_f(0.42f, 0.48f, 0.58f), "", nullptr);
        char sb[24];
        snprintf(sb, sizeof(sb), "%d%%", static_cast<int>(std::lround(m_sfx_vol * 100.0f)));
        draw_text(m_font_14, sb, make_rect(body.UpperLeftCorner.X + 546, body.UpperLeftCorner.Y + 132, 60, 24), color_f(0.95f, 0.90f, 0.72f));
    } else if (m_settings_tab == 2) {
        struct KbRow { std::string act; std::string lbl; irr::EKEY_CODE* ptr; };
        const auto& defs = action_defs();
        std::vector<KbRow> rows;
        for (int i = 0; i < ACTION_BAR_SLOTS; ++i) {
            const std::string& aid = m_slot_abilities[static_cast<size_t>(i)];
            const std::string full = defs.count(aid) ? defs.at(aid).full_name : aid;
            char lb[96];
            snprintf(lb, sizeof(lb), "Слот %d (%s)", i + 1, full.c_str());
            rows.push_back({"slot_" + std::to_string(i), lb, &m_keybinds.bar_keys[static_cast<size_t>(i)]});
        }
        rows.push_back({"ui_inventory", "Окно персонажа", &m_keybinds.char_win});
        rows.push_back({"ui_bags", "Сумки", &m_keybinds.bags_win});
        rows.push_back({"ui_talents", "Окно талантов", &m_keybinds.talents_win});
        rows.push_back({"ui_spellbook", "Книга умений", &m_keybinds.spellbook_win});
        rows.push_back({"ui_shop", "Лавка Интенданта", &m_keybinds.shop_win});
        rows.push_back({"ui_map", "Карта мира", &m_keybinds.map_win});
        rows.push_back({"ui_loot", "Сбор трофеев рядом", &m_keybinds.loot_key});

        for (size_t i = 0; i < rows.size(); ++i) {
            const int col = static_cast<int>(i / 9);
            const int row = static_cast<int>(i % 9);
            const int rx = body.UpperLeftCorner.X + 12 + col * 304;
            const int ry = body.UpperLeftCorner.Y + 12 + row * 36;
            draw_text(m_font_11, rows[i].lbl, make_rect(rx, ry + 5, 186, 22), color_f(0.88f, 0.92f, 0.96f));
            const std::string act = rows[i].act;
            const bool is_reb = (m_rebinding_action == act);
            const std::string cap = is_reb ? "Нажмите..." : key_name(*rows[i].ptr);
            make_button(make_rect(rx + 190, ry + 1, 102, 26), cap,
                        is_reb ? color_f(0.98f, 0.80f, 0.24f) : color_f(0.22f, 0.74f, 0.97f),
                        [this, act]() { m_rebinding_action = act; });
        }

        make_button(make_rect(body.LowerRightCorner.X - 208, body.LowerRightCorner.Y - 40, 196, 30),
                    "Сбросить по умолчанию", color_f(0.82f, 0.64f, 0.25f), [this]() {
                        m_rebinding_action.clear();
                        reset_default_keybinds();
                        m_toast_text = "Клавиши сброшены по умолчанию";
                        m_toast_timer = 2.6f;
                    });
    } else if (m_settings_tab == 3) {
        const std::vector<std::pair<std::string, std::string>> model_entries = {
            {"necromancer", "Некромант"},
            {"skeleton_minion", "Скелет-воин"},
            {"skeleton_tank", "Скелет-танк"},
            {"skeleton_mage", "Скелет-маг"},
            {"skeleton_crossbow", "Скелет-арбалетчик"},
            {"bunny", "Зона 1 · Кролик"}, {"frog", "Зоны 1–2 · Лягушка"},
            {"birb", "Зона 1 · Птица"}, {"mushroom_king", "Зона 1 · Король грибов"},
            {"cactoro", "Зона 2 · Какторо"}, {"tribal", "Зоны 2–3 · Племенной воин"},
            {"dino", "Зона 3 · Динозавр"}, {"orc", "Зоны 3–4 · Орк"},
            {"orc_skull", "Зона 3 · Орк-череп"}, {"monkroose", "Зона 3 · Монкруз"},
            {"yeti", "Зоны 5–6 · Йети"},
            {"blue_demon", "Зоны 5–6 · Синий демон"}, {"ninja", "Зоны 4–5 · Ниндзя"},
            {"alien", "Зона 4 · Пришелец"}, {"demon", "Зоны 4–5 · Демон"},
            {"fish", "Зоны 2–6 · Рыба"},
            {"boss_mushroom_king", "Босс 1 · Король грибов"}, {"boss_orc_skull", "Босс 2 · Орк-череп"},
            {"boss_demon", "Босс 3 · Демон"}, {"boss_yeti", "Босс 4 · Йети"},
            {"boss_blue_demon", "Босс 5 · Синий демон"}, {"boss_orc", "Босс 6 · Орк"}
        };
        m_model_entry_count = static_cast<int>(model_entries.size());
        m_model_setting_index = clamp_i(m_model_setting_index, 0, m_model_entry_count - 1);
        const int list_x = body.UpperLeftCorner.X + 10;
        const int list_y = body.UpperLeftCorner.Y + 12;
        const int list_w = 192;
        const int row_h = 34;
        const int visible_rows = 10;
        m_model_scroll_row = clamp_i(m_model_scroll_row, 0, std::max(0, m_model_entry_count - visible_rows));
        if (m_model_setting_index < m_model_scroll_row) m_model_scroll_row = m_model_setting_index;
        if (m_model_setting_index >= m_model_scroll_row + visible_rows) m_model_scroll_row = m_model_setting_index - visible_rows + 1;
        m_model_list_rect = make_rect(list_x, list_y, list_w, visible_rows * row_h);
        draw_panel(m_model_list_rect, color_f(0.025f, 0.04f, 0.07f, 0.98f), color_f(0.42f, 0.50f, 0.62f), 1);
        for (int row = 0; row < visible_rows; ++row) {
            const int idx = m_model_scroll_row + row;
            if (idx >= m_model_entry_count) break;
            const auto& entry = model_entries[static_cast<size_t>(idx)];
            const irr::core::recti rr(list_x + 3, list_y + row * row_h + 2, list_x + list_w - 3, list_y + (row + 1) * row_h - 1);
            const bool selected_row = idx == m_model_setting_index;
            if (selected_row) draw_panel(rr, color_f(0.18f, 0.34f, 0.48f), color_f(0.22f, 0.74f, 0.97f), 1);
            draw_text(m_font_11, entry.second, make_rect(rr.UpperLeftCorner.X + 5, rr.UpperLeftCorner.Y, rr.getWidth() - 10, rr.getHeight()),
                      selected_row ? color_f(0.99f, 0.90f, 0.56f) : color_f(0.82f, 0.88f, 0.94f), false, true);
            m_click_zones.push_back(ClickZone{rr, [this, idx]() { m_model_setting_index = idx; }, nullptr, nullptr});
        }
        make_button(make_rect(list_x, list_y + visible_rows * row_h + 6, 92, 26), "Вверх", color_f(0.40f, 0.50f, 0.62f),
                    [this]() {
                        m_model_setting_index = clamp_i(m_model_setting_index - 1, 0, m_model_entry_count - 1);
                    }, m_font_11);
        make_button(make_rect(list_x + 100, list_y + visible_rows * row_h + 6, 92, 26), "Вниз", color_f(0.40f, 0.50f, 0.62f),
                    [this]() {
                        m_model_setting_index = clamp_i(m_model_setting_index + 1, 0, m_model_entry_count - 1);
                    }, m_font_11);

        const int control_x = body.UpperLeftCorner.X + 214;
        const int control_w = body.LowerRightCorner.X - control_x - 10;
        const int by = body.UpperLeftCorner.Y;
        const auto& selected = model_entries[static_cast<size_t>(m_model_setting_index)];
        const ModelAdjustment adj = m_world->get_model_adjustment(selected.first);
        draw_text(m_font_14, "Выбрано: " + selected.second, make_rect(control_x, by + 10, control_w, 24), color_f(0.96f, 0.86f, 0.48f));

        char off_buf[32];
        snprintf(off_buf, sizeof(off_buf), "%.2f м", adj.ground_offset);
        draw_text(m_font_11, "Размер: " + std::to_string(static_cast<int>(std::lround(adj.scale * 100.0f))) + "%",
                  make_rect(control_x, by + 40, 180, 20), color_f(0.86f, 0.90f, 0.96f));
        make_button(make_rect(control_x, by + 62, 76, 28), "− 0.10", color_f(0.36f, 0.48f, 0.62f),
                    [this, id = selected.first, adj]() {
                        ModelAdjustment n = adj; n.scale -= 0.10f; m_world->set_model_adjustment(id, n);
                    }, m_font_11);
        make_button(make_rect(control_x + 82, by + 62, 76, 28), "+ 0.10", color_f(0.22f, 0.74f, 0.97f),
                    [this, id = selected.first, adj]() {
                        ModelAdjustment n = adj; n.scale += 0.10f; m_world->set_model_adjustment(id, n);
                    }, m_font_11);

        draw_text(m_font_11, std::string("Высота от земли: ") + off_buf,
                  make_rect(control_x + 196, by + 40, control_w - 196, 20), color_f(0.86f, 0.90f, 0.96f));
        make_button(make_rect(control_x + 196, by + 62, 76, 28), "− 0.05", color_f(0.36f, 0.48f, 0.62f),
                    [this, id = selected.first, adj]() {
                        ModelAdjustment n = adj; n.ground_offset -= 0.05f; m_world->set_model_adjustment(id, n);
                    }, m_font_11);
        make_button(make_rect(control_x + 278, by + 62, 76, 28), "+ 0.05", color_f(0.22f, 0.74f, 0.97f),
                    [this, id = selected.first, adj]() {
                        ModelAdjustment n = adj; n.ground_offset += 0.05f; m_world->set_model_adjustment(id, n);
                    }, m_font_11);

        // 360-degree per-axis orientation controls
        draw_text(m_font_11, "Ориентация модели 360° (наклон, поворот, переворот):",
                  make_rect(control_x, by + 100, control_w, 20), color_f(0.95f, 0.82f, 0.44f));

        auto rot_row = [&](int ry, const char* label, float cur_deg, auto setter) {
            char lbuf[48];
            snprintf(lbuf, sizeof(lbuf), "%s: %d°", label, static_cast<int>(std::lround(cur_deg)));
            draw_text(m_font_11, lbuf, make_rect(control_x, ry + 4, 118, 22), color_f(0.86f, 0.90f, 0.96f));
            const float deltas[5] = {-90.0f, -15.0f, 15.0f, 90.0f, 180.0f};
            const char* caps[5] = {"-90°", "-15°", "+15°", "+90°", "180°"};
            const irr::video::SColor cols[5] = {
                color_f(0.36f, 0.48f, 0.62f), color_f(0.36f, 0.48f, 0.62f),
                color_f(0.22f, 0.74f, 0.97f), color_f(0.22f, 0.74f, 0.97f),
                color_f(0.86f, 0.66f, 0.24f)
            };
            for (int k = 0; k < 5; ++k) {
                const float d = deltas[k];
                make_button(make_rect(control_x + 122 + k * 56, ry, 52, 28), caps[k], cols[k],
                            [setter, d]() { setter(d); }, m_font_11);
            }
        };

        rot_row(by + 124, "Наклон X", adj.rot_x_deg, [this, id = selected.first, adj](float d) {
            ModelAdjustment n = adj; n.rot_x_deg += d; m_world->set_model_adjustment(id, n);
        });
        rot_row(by + 158, "Поворот Y", adj.rot_y_deg, [this, id = selected.first, adj](float d) {
            ModelAdjustment n = adj; n.rot_y_deg += d; m_world->set_model_adjustment(id, n);
        });
        rot_row(by + 192, "Крен Z", adj.rot_z_deg, [this, id = selected.first, adj](float d) {
            ModelAdjustment n = adj; n.rot_z_deg += d; m_world->set_model_adjustment(id, n);
        });

        draw_text(m_font_11, "Углы, масштаб и высота сохраняются в model_settings.ini.\nПоворот 180° по X или Z переворачивает модель (ноги/голова).\nСвои модели (.fbx/.gltf/.glb) сохраняются в model_paths.ini.",
                  make_rect(control_x, by + 234, control_w, 54), color_f(0.70f, 0.78f, 0.88f));

        make_button(make_rect(control_x, body.LowerRightCorner.Y - 82, 168, 30), "Сбросить углы (0°)", color_f(0.44f, 0.58f, 0.74f),
                    [this, id = selected.first, adj]() {
                        ModelAdjustment n = adj;
                        n.rot_x_deg = 0.0f; n.rot_y_deg = 0.0f; n.rot_z_deg = 0.0f;
                        m_world->set_model_adjustment(id, n);
                    }, m_font_11);
        make_button(make_rect(control_x + 178, body.LowerRightCorner.Y - 82, 168, 30), "Сбросить всё", color_f(0.82f, 0.64f, 0.25f),
                    [this, id = selected.first]() {
                        m_world->set_model_adjustment(id, ModelAdjustment{1.0f, 0.0f, 0.0f, 0.0f, 0.0f});
                    }, m_font_11);
#ifdef _WIN32
        make_button(make_rect(control_x, body.LowerRightCorner.Y - 44, 220, 32), "Выбрать файл модели…", color_f(0.22f, 0.74f, 0.97f),
                    [this, id = selected.first]() {
                        wchar_t file_name[MAX_PATH] = {};
                        OPENFILENAMEW ofn{};
                        ofn.lStructSize = sizeof(ofn);
                        ofn.hwndOwner = GetForegroundWindow();
                        ofn.lpstrFilter = L"3D-модели (*.fbx;*.gltf;*.glb)\0*.fbx;*.gltf;*.glb\0Все файлы (*.*)\0*.*\0";
                        ofn.lpstrFile = file_name;
                        ofn.nMaxFile = MAX_PATH;
                        ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
                        if (GetOpenFileNameW(&ofn)) {
                            char path[MAX_PATH * 4] = {};
                            WideCharToMultiByte(CP_ACP, 0, file_name, -1, path, static_cast<int>(sizeof(path)), nullptr, nullptr);
                            if (m_world->replace_model_file(id, path)) {
                                m_toast_text = "Модель загружена: " + id;
                                m_toast_timer = 3.0f;
                            } else {
                                m_toast_text = "Не удалось загрузить модель. Проверьте формат и файл.";
                                m_toast_timer = 3.4f;
                            }
                        }
                    }, m_font_11);
#endif
    } else {
        const int bx = body.UpperLeftCorner.X + 12;
        const int by = body.UpperLeftCorner.Y;
        draw_text(m_font_18, "Администрирование баланса", make_rect(bx + 4, by + 10, 560, 28), color_f(0.96f, 0.82f, 0.42f));
        const int current_xp_mult = m_world->get_xp_multiplier();
        draw_text(m_font_14, "Опыт: x" + std::to_string(current_xp_mult),
                  make_rect(bx + 4, by + 48, 220, 24), color_f(0.30f, 0.90f, 0.72f));
        draw_text(m_font_11, "Множитель опыта: x1–x100", make_rect(bx + 4, by + 82, 190, 20), color_f(0.88f, 0.90f, 0.96f));
        m_xp_slider_rect = make_rect(bx + 198, by + 84, 300, 16);
        draw_bar(m_xp_slider_rect, static_cast<float>(current_xp_mult - 1) / 99.0f,
                 color_f(0.22f, 0.74f, 0.97f), color_f(0.06f, 0.08f, 0.12f),
                 color_f(0.42f, 0.48f, 0.58f), "", nullptr);
        draw_text(m_font_11, "x" + std::to_string(current_xp_mult),
                  make_rect(bx + 510, by + 80, 72, 22), color_f(0.32f, 0.90f, 0.72f), true, true);
        draw_text(m_font_11, "Боевые параметры (шаг 10%; диапазон 25–300%):",
                  make_rect(bx + 4, by + 142, 590, 18), color_f(0.95f, 0.82f, 0.46f));
        const float ability = m_world->get_admin_ability_damage();
        const float enemy_dmg = m_world->get_admin_enemy_damage();
        const float enemy_hp = m_world->get_admin_enemy_hp();
        const float player_hp = m_world->get_admin_player_hp();
        const float minion_hp = m_world->get_admin_minion_hp();
        const float minion_dmg = m_world->get_admin_minion_damage();
        auto change_balance = [this, ability, enemy_dmg, enemy_hp, player_hp, minion_hp, minion_dmg](int which, float value) {
            float a = ability, ed = enemy_dmg, eh = enemy_hp, ph = player_hp, mh = minion_hp, md = minion_dmg;
            if (which == 0) a = value;
            else if (which == 1) ed = value;
            else if (which == 2) eh = value;
            else if (which == 3) ph = value;
            else if (which == 4) mh = value;
            else if (which == 5) md = value;
            m_world->set_admin_balance(a, ed, eh, ph, mh, md);
        };
        const char* labels[6] = {"Урон способностей некроманта", "Урон всех мобов", "Здоровье всех мобов",
                                 "Здоровье некроманта", "Здоровье миньонов", "Урон миньонов"};
        const float values[6] = {ability, enemy_dmg, enemy_hp, player_hp, minion_hp, minion_dmg};
        for (int i = 0; i < 6; ++i) {
            const int y = by + 164 + i * 34;
            draw_text(m_font_11, labels[i], make_rect(bx + 4, y + 3, 244, 22), color_f(0.86f, 0.90f, 0.96f));
            m_admin_slider_rects[static_cast<size_t>(i)] = make_rect(bx + 252, y + 5, 250, 16);
            const float fraction = (values[i] - 0.25f) / 2.75f;
            draw_bar(m_admin_slider_rects[static_cast<size_t>(i)], fraction,
                     color_f(0.22f, 0.74f, 0.97f), color_f(0.06f, 0.08f, 0.12f),
                     color_f(0.42f, 0.48f, 0.58f), "", nullptr);
            draw_text(m_font_11, std::to_string(static_cast<int>(std::lround(values[i] * 100.0f))) + "%",
                      make_rect(bx + 510, y + 2, 72, 22), color_f(0.32f, 0.90f, 0.72f), true, true);
        }
    }
}

void GameHUD::render_tooltip(int sw, int sh) {
    if (!m_tooltip.visible) return;
    const auto stats_lines = split_lines(m_tooltip.stats);
    const auto cmp_lines = m_tooltip.compare.empty() ? std::vector<std::string>{} : split_lines(m_tooltip.compare);
    const auto hint_lines = m_tooltip.hint.empty() ? std::vector<std::string>{} : split_lines(m_tooltip.hint);

    const int tw = 310;
    const int th = 58 + static_cast<int>(stats_lines.size()) * 17
                 + (cmp_lines.empty() ? 0 : 12 + static_cast<int>(cmp_lines.size()) * 16)
                 + (hint_lines.empty() ? 0 : 8 + static_cast<int>(hint_lines.size()) * 15);
    int tx = m_mouse_x + 18;
    int ty = m_mouse_y + 18;
    if (tx + tw > sw - 10) tx = std::max(10, m_mouse_x - tw - 14);
    if (ty + th > sh - 10) ty = std::max(10, sh - th - 10);

    const irr::core::recti tr(tx, ty, tx + tw, ty + th);
    draw_panel(tr, color_f(0.03f, 0.05f, 0.09f, 0.98f), m_tooltip.border_col, 2);

    int y = ty + 8;
    draw_text(m_font_14, m_tooltip.title, make_rect(tx + 10, y, tw - 20, 20), m_tooltip.title_col);
    y += 22;
    draw_text(m_font_11, m_tooltip.sub, make_rect(tx + 10, y, tw - 20, 16), color_f(0.72f, 0.78f, 0.86f));
    y += 20;
    for (const auto& sl : stats_lines) {
        draw_text(m_font_11, sl, make_rect(tx + 10, y, tw - 20, 16), color_f(0.32f, 0.90f, 0.54f));
        y += 17;
    }
    if (!cmp_lines.empty()) {
        m_driver->draw2DRectangle(color_f(0.36f, 0.42f, 0.52f, 0.55f), make_rect(tx + 10, y + 3, tw - 20, 1));
        y += 8;
        for (const auto& cl : cmp_lines) {
            draw_text(m_font_11, cl, make_rect(tx + 10, y, tw - 20, 15), m_tooltip.compare_col);
            y += 16;
        }
    }
    if (!hint_lines.empty()) {
        y += 4;
        for (const auto& hl : hint_lines) {
            draw_text(m_font_11, hl, make_rect(tx + 10, y, tw - 20, 15), color_f(0.95f, 0.82f, 0.40f));
            y += 15;
        }
    }
}

void GameHUD::render_drag_preview() {
    if (!m_drag_active) return;
    std::string ab_id;
    if (!m_drag_ability.empty()) {
        ab_id = m_drag_ability;
    } else if (m_drag_slot >= 0 && m_drag_slot < ACTION_BAR_SLOTS) {
        ab_id = m_slot_abilities[static_cast<size_t>(m_drag_slot)];
    }
    if (ab_id.empty()) return;
    const auto& defs = action_defs();
    if (!defs.count(ab_id)) return;
    const ActionAbilityDef& def = defs.at(ab_id);
    const irr::core::recti dr(m_mouse_x - 24, m_mouse_y - 24, m_mouse_x + 24, m_mouse_y + 24);
    draw_panel(dr, color_f(0.08f, 0.11f, 0.18f, 0.90f), color_f(0.86f, 0.68f, 0.28f), 2);
    draw_icon(get_ability_icon(ab_id, def.color), make_rect(m_mouse_x - 20, m_mouse_y - 20, 40, 40));
}

void GameHUD::set_item_tooltip(const Item& item, const std::string& source_kind) {
    m_tooltip = TooltipData{};
    m_tooltip.visible = true;
    m_tooltip.border_col = LootSystem::get_rarity_color(item.rarity);
    m_tooltip.title_col = m_tooltip.border_col;
    m_tooltip.title = item.name;
    char sub[128];
    snprintf(sub, sizeof(sub), "%s · %s · Ур. %d · Цена: %d зол.",
                  LootSystem::get_rarity_label(item.rarity).c_str(),
                  LootSystem::get_slot_label(item.slot).c_str(),
                  item.item_level, item.gold_value);
    m_tooltip.sub = sub;
    m_tooltip.stats = LootSystem::format_item_stats(item);

    if (source_kind == "inv") {
        m_tooltip.hint = (item.kind == "consumable") ? "ПКМ — использовать" : "ПКМ — надеть · ЛКМ — выбрать";
    } else if (source_kind == "shop") {
        char shb[64];
        snprintf(shb, sizeof(shb), "Товар лавки · Цена покупки: %d зол.", item.buy_price);
        m_tooltip.hint = shb;
    } else {
        m_tooltip.hint = "ПКМ — снять в сумку";
    }

    if ((source_kind == "inv" || source_kind == "shop") && item.kind == "equipment") {
        const auto& eq = m_world->get_equipped_gear();
        auto eq_it = eq.find(item.slot);
        const Item* cur_eq = (eq_it != eq.end() && eq_it->second.valid) ? &eq_it->second : nullptr;
        std::ostringstream os;
        if (cur_eq) os << "При замене (" << cur_eq->name << "):\n";
        else os << "Слот пуст — при надевании:\n";

        auto diff_line = [&](int nv, int ov, const char* lbl) {
            const int d = nv - ov;
            if (d > 0) os << "  +" << d << " " << lbl << "\n";
            else if (d < 0) os << "  " << d << " " << lbl << "\n";
        };
        const ItemStats& ns = item.stats;
        const ItemStats es = cur_eq ? cur_eq->stats : ItemStats{};
        diff_line(ns.intellect, es.intellect, "Интеллект");
        diff_line(ns.stamina, es.stamina, "Выносливость");
        diff_line(ns.spell_power, es.spell_power, "Сила магии");
        diff_line(ns.attack_damage, es.attack_damage, "Урон посоха");
        diff_line(ns.armor, es.armor, "Броня");
        diff_line(ns.max_minions, es.max_minions, "Макс. миньонов");

        const float d_sc = LootSystem::get_item_score(item) - (cur_eq ? LootSystem::get_item_score(*cur_eq) : 0.0f);
        m_tooltip.compare = os.str();
        if (!m_tooltip.compare.empty() && m_tooltip.compare.back() == '\n') m_tooltip.compare.pop_back();
        m_tooltip.compare_col = (d_sc > 0.5f) ? color_f(0.32f, 0.94f, 0.56f)
                                              : ((d_sc < -0.5f) ? color_f(0.96f, 0.42f, 0.42f) : color_f(0.76f, 0.82f, 0.90f));
    }
}

void GameHUD::set_talent_tooltip(const TalentDef& td, int cur_rank, bool can_learn, const std::unordered_map<std::string, TalentDef>& by_id) {
    m_tooltip = TooltipData{};
    m_tooltip.visible = true;
    m_tooltip.border_col = (cur_rank >= td.max_rank) ? color_f(0.98f, 0.78f, 0.22f)
                                                     : (can_learn ? color_f(0.22f, 0.92f, 0.50f) : color_f(0.45f, 0.55f, 0.68f));
    m_tooltip.title_col = color_f(0.99f, 0.98f, 0.94f);

    char tbuf[128], sbuf[96];
    snprintf(tbuf, sizeof(tbuf), "%s - Ранг %d/%d", td.name.c_str(), cur_rank, td.max_rank);
    snprintf(sbuf, sizeof(sbuf), "Талант · Треб. уровень: %d", td.min_level);
    m_tooltip.title = tbuf;
    m_tooltip.sub = sbuf;
    m_tooltip.stats = td.desc;
    if (cur_rank > 0 && !td.per_rank.empty()) {
        m_tooltip.stats += "\nТекущий бонус: " + td.per_rank;
    }

    if (cur_rank >= td.max_rank) {
        m_tooltip.compare = "Следующий ранг: Максимальный ранг достигнут.";
        m_tooltip.compare_col = color_f(0.98f, 0.82f, 0.36f);
    } else if (!td.per_rank.empty()) {
        char cb[192];
        snprintf(cb, sizeof(cb), "Следующий ранг (%d/%d):\n%s", cur_rank + 1, td.max_rank, td.per_rank.c_str());
        m_tooltip.compare = cb;
        m_tooltip.compare_col = color_f(0.32f, 0.94f, 0.56f);
    }

    if (!td.req_id.empty() && by_id.count(td.req_id)) {
        char rq[96];
        snprintf(rq, sizeof(rq), "Требуется: %s (%d ранг)\n", by_id.at(td.req_id).name.c_str(), td.req_rank);
        m_tooltip.hint += rq;
    }
    if (cur_rank >= td.max_rank) m_tooltip.hint += "Изучен максимальный ранг";
    else if (can_learn) m_tooltip.hint += "ЛКМ — изучить талант (+1 ранг)";
    else m_tooltip.hint += "Недоступно для изучения";
}

void GameHUD::set_ability_tooltip(const ActionAbilityDef& def) {
    m_tooltip = TooltipData{};
    m_tooltip.visible = true;
    m_tooltip.border_col = def.color;
    m_tooltip.title_col = lighten_col(def.color, 0.25f);
    m_tooltip.title = def.full_name;
    m_tooltip.sub = (def.cost != "0") ? ("Стоимость: " + def.cost + " маны") : "Без затрат маны";
    m_tooltip.stats = def.desc;
    m_tooltip.hint = "Перетащите иконку мышкой для перестановки слотов.";
}

void GameHUD::toggle_modal(HudModal target) {
    release_mouse_look();
    m_rebinding_action.clear();
    m_drag_ability.clear();
    m_drag_slot = -1;
    m_drag_active = false;
    m_modal = (m_modal == target) ? HudModal::None : target;
    if (m_audio) m_audio->play_ui_click();
}

void GameHUD::release_mouse_look() {
    if (m_world) {
        if (m_world->is_mouse_look()) m_world->set_mouse_look(false);
        if (m_world->is_orbit_look()) m_world->set_orbit_look(false);
    }
    m_left_drag_look = false;
    m_left_drag_pending = false;
    if (m_device) {
        if (irr::gui::ICursorControl* cc = m_device->getCursorControl()) {
            cc->setVisible(true);
        }
    }
}

void GameHUD::start_mouse_look() {
    if (!m_world || is_ui_blocking_world()) return;
    m_world->set_mouse_look(true);
    if (m_device) {
        if (irr::gui::ICursorControl* cc = m_device->getCursorControl()) {
            cc->setVisible(false);
        }
    }
    const irr::core::dimension2du ssz = m_driver ? m_driver->getScreenSize() : irr::core::dimension2du(1280, 720);
    m_warp_x = static_cast<int>(ssz.Width / 2);
    m_warp_y = static_cast<int>(ssz.Height / 2);
    m_last_mouse_x = m_warp_x;
    m_last_mouse_y = m_warp_y;
    if (m_device && m_device->getCursorControl()) {
        m_ignore_next_warp = true;
        m_device->getCursorControl()->setPosition(m_warp_x, m_warp_y);
    }
}

void GameHUD::start_orbit_look() {
    if (!m_world || is_ui_blocking_world()) return;
    m_world->set_orbit_look(true);
    if (m_device) {
        if (irr::gui::ICursorControl* cc = m_device->getCursorControl()) {
            cc->setVisible(false);
        }
    }
    const irr::core::dimension2du ssz = m_driver ? m_driver->getScreenSize() : irr::core::dimension2du(1280, 720);
    m_warp_x = static_cast<int>(ssz.Width / 2);
    m_warp_y = static_cast<int>(ssz.Height / 2);
    m_last_mouse_x = m_warp_x;
    m_last_mouse_y = m_warp_y;
    if (m_device && m_device->getCursorControl()) {
        m_ignore_next_warp = true;
        m_device->getCursorControl()->setPosition(m_warp_x, m_warp_y);
    }
}

bool GameHUD::OnEvent(const irr::SEvent& event) {
    if (event.EventType == irr::EET_KEY_INPUT_EVENT) {
        const irr::EKEY_CODE kc = event.KeyInput.Key;
        const bool down = event.KeyInput.PressedDown;
        const bool was_down = (kc < irr::KEY_KEY_CODES_COUNT) ? m_key_down[kc] : false;
        if (kc < irr::KEY_KEY_CODES_COUNT) {
            m_key_down[kc] = down;
        }
        if (down && !was_down) {
            return handle_key_press(kc);
        }
        return false;
    }

    if (event.EventType == irr::EET_MOUSE_INPUT_EVENT) {
        const auto& m = event.MouseInput;
        if (m.Event == irr::EMIE_MOUSE_MOVED) {
            handle_mouse_move(m.X, m.Y);
        } else if (m.Event == irr::EMIE_LMOUSE_PRESSED_DOWN) {
            m_lmb_down = true;
            return handle_mouse_press(m.X, m.Y, false);
        } else if (m.Event == irr::EMIE_LMOUSE_LEFT_UP) {
            m_lmb_down = false;
            return handle_mouse_release(m.X, m.Y, false);
        } else if (m.Event == irr::EMIE_RMOUSE_PRESSED_DOWN) {
            m_rmb_down = true;
            return handle_mouse_press(m.X, m.Y, true);
        } else if (m.Event == irr::EMIE_RMOUSE_LEFT_UP) {
            m_rmb_down = false;
            return handle_mouse_release(m.X, m.Y, true);
        } else if (m.Event == irr::EMIE_MOUSE_WHEEL) {
            if (m_modal == HudModal::WorldMap && pt_in_rect(m_mouse_x, m_mouse_y, m_world_map_rect)) {
                m_world_map_zoom = clampf(m_world_map_zoom * (m.Wheel > 0.0f ? 1.18f : (1.0f / 1.18f)), 0.55f, 8.0f);
            } else if (m_modal == HudModal::Inventory && pt_in_rect(m_mouse_x, m_mouse_y, m_inv_scroll_rect)) {
                m_inv_scroll_row = std::max(0, m_inv_scroll_row + (m.Wheel < 0.0f ? 1 : -1));
            } else if (m_modal == HudModal::Shop && pt_in_rect(m_mouse_x, m_mouse_y, m_shop_scroll_rect)) {
                m_shop_scroll_row = std::max(0, m_shop_scroll_row + (m.Wheel < 0.0f ? 1 : -1));
            } else if (m_modal == HudModal::Settings && m_settings_tab == 3 && pt_in_rect(m_mouse_x, m_mouse_y, m_model_list_rect)) {
                const int count = std::max(1, m_model_entry_count);
                m_model_scroll_row = clamp_i(m_model_scroll_row + (m.Wheel < 0.0f ? 1 : -1), 0, std::max(0, count - 10));
                m_model_setting_index = clamp_i(m_model_setting_index + (m.Wheel < 0.0f ? 1 : -1), 0, count - 1);
            } else if (m_world && !is_ui_blocking_world()) {
                m_world->on_mouse_wheel(m.Wheel);
            }
            return true;
        }
    }
    return false;
}

void GameHUD::handle_mouse_move(int x, int y) {
    m_mouse_x = x;
    m_mouse_y = y;

    if (m_left_drag_pending && m_lmb_down && !m_left_drag_look &&
        std::hypot(static_cast<float>(x - m_left_press_x), static_cast<float>(y - m_left_press_y)) >= 5.0f) {
        m_left_drag_pending = false;
        m_left_drag_look = true;
        start_orbit_look();
    }

    if (m_world && (m_world->is_mouse_look() || m_world->is_orbit_look())) {
        if (m_ignore_next_warp && x == m_warp_x && y == m_warp_y) {
            m_ignore_next_warp = false;
            m_last_mouse_x = x;
            m_last_mouse_y = y;
            return;
        }
        const float dx = static_cast<float>(x - m_last_mouse_x);
        const float dy = static_cast<float>(y - m_last_mouse_y);
        m_world->on_mouse_delta(dx, dy);
        m_last_mouse_x = m_warp_x;
        m_last_mouse_y = m_warp_y;
        if (m_device && m_device->getCursorControl()) {
            m_ignore_next_warp = true;
            m_device->getCursorControl()->setPosition(m_warp_x, m_warp_y);
        }
        return;
    }

    if (m_lmb_down && m_modal == HudModal::WorldMap && m_world_map_dragging) {
        m_world_map_pan.X += static_cast<float>(x - m_world_map_drag_last.X);
        m_world_map_pan.Y += static_cast<float>(y - m_world_map_drag_last.Y);
        m_world_map_drag_last.set(x, y);
    }
    if (m_lmb_down && m_paperdoll_dragging) {
        m_paperdoll_spin_deg += static_cast<float>(x - m_last_mouse_x) * 0.85f;
    }
    if (m_lmb_down && (m_drag_slot >= 0 || !m_drag_ability.empty()) && !m_drag_active) {
        if (std::hypot(static_cast<float>(x - m_drag_start_x), static_cast<float>(y - m_drag_start_y)) > 6.0f) {
            m_drag_active = true;
        }
    }
    if (m_lmb_down && m_modal == HudModal::Settings) {
        if (m_dragging_dist_slider && m_dist_slider_rect.getWidth() > 0) {
            const float f = clampf(static_cast<float>(x - m_dist_slider_rect.UpperLeftCorner.X) / static_cast<float>(m_dist_slider_rect.getWidth()), 0.0f, 1.0f);
            m_render_dist = std::round(lerpf(24.0f, 100.0f, f) / 2.0f) * 2.0f;
            m_world->apply_graphics_settings(m_render_dist, m_shadows_on, m_fps_limit);
        } else if (m_dragging_music_slider && m_music_slider_rect.getWidth() > 0) {
            m_music_vol = clampf(static_cast<float>(x - m_music_slider_rect.UpperLeftCorner.X) / static_cast<float>(m_music_slider_rect.getWidth()), 0.0f, 1.0f);
            if (m_audio) m_audio->set_music_volume(m_music_vol);
        } else if (m_dragging_sfx_slider && m_sfx_slider_rect.getWidth() > 0) {
            m_sfx_vol = clampf(static_cast<float>(x - m_sfx_slider_rect.UpperLeftCorner.X) / static_cast<float>(m_sfx_slider_rect.getWidth()), 0.0f, 1.0f);
            if (m_audio) m_audio->set_sfx_volume(m_sfx_vol);
        } else if (m_dragging_xp_slider && m_xp_slider_rect.getWidth() > 0) {
            const float f = clampf(static_cast<float>(x - m_xp_slider_rect.UpperLeftCorner.X) /
                                   static_cast<float>(m_xp_slider_rect.getWidth()), 0.0f, 1.0f);
            m_world->set_xp_multiplier(1 + static_cast<int>(std::lround(f * 99.0f)));
        } else if (m_dragging_admin_slider >= 0 && m_dragging_admin_slider < 6) {
            const auto& slider = m_admin_slider_rects[static_cast<size_t>(m_dragging_admin_slider)];
            if (slider.getWidth() > 0) {
                const float f = clampf(static_cast<float>(x - slider.UpperLeftCorner.X) / static_cast<float>(slider.getWidth()), 0.0f, 1.0f);
                const float value = std::round((0.25f + f * 2.75f) * 100.0f) / 100.0f;
                const float a = m_world->get_admin_ability_damage();
                const float ed = m_world->get_admin_enemy_damage();
                const float eh = m_world->get_admin_enemy_hp();
                const float ph = m_world->get_admin_player_hp();
                const float mh = m_world->get_admin_minion_hp();
                const float md = m_world->get_admin_minion_damage();
                float next[6] = {a, ed, eh, ph, mh, md};
                next[m_dragging_admin_slider] = value;
                m_world->set_admin_balance(next[0], next[1], next[2], next[3], next[4], next[5]);
            }
        }
    }

    m_last_mouse_x = x;
    m_last_mouse_y = y;

    // Hover tooltips
    for (auto it = m_click_zones.rbegin(); it != m_click_zones.rend(); ++it) {
        if (pt_in_rect(x, y, it->rect) && it->on_hover) {
            it->on_hover();
            break;
        }
    }
}

bool GameHUD::handle_mouse_press(int x, int y, bool is_rmb) {
    m_mouse_x = x;
    m_mouse_y = y;
    m_last_mouse_x = x;
    m_last_mouse_y = y;

    if (!is_rmb) {
        if (m_modal == HudModal::WorldMap && pt_in_rect(x, y, m_world_map_rect)) {
            m_world_map_dragging = true;
            m_world_map_drag_last.set(x, y);
            return true;
        }
        if (m_modal == HudModal::Inventory && pt_in_rect(x, y, m_paperdoll_vp_rect)) {
            m_paperdoll_dragging = true;
            return true;
        }
        if (m_modal == HudModal::Settings) {
            if (m_settings_tab == 0 && pt_in_rect(x, y, m_dist_slider_rect)) {
                m_dragging_dist_slider = true;
                handle_mouse_move(x, y);
                return true;
            }
            if (m_settings_tab == 1 && pt_in_rect(x, y, m_music_slider_rect)) {
                m_dragging_music_slider = true;
                handle_mouse_move(x, y);
                return true;
            }
            if (m_settings_tab == 1 && pt_in_rect(x, y, m_sfx_slider_rect)) {
                m_dragging_sfx_slider = true;
                handle_mouse_move(x, y);
                return true;
            }
            if (m_settings_tab == 4 && pt_in_rect(x, y, m_xp_slider_rect)) {
                m_dragging_xp_slider = true;
                handle_mouse_move(x, y);
                return true;
            }
            if (m_settings_tab == 4) {
                for (int i = 0; i < 6; ++i) {
                    if (pt_in_rect(x, y, m_admin_slider_rects[static_cast<size_t>(i)])) {
                        m_dragging_admin_slider = i;
                        handle_mouse_move(x, y);
                        return true;
                    }
                }
            }
        }

        // Check if pressing on action bar slot for drag/click
        if (m_driver) {
            const irr::core::dimension2du ssz = m_driver->getScreenSize();
            const int sw = static_cast<int>(ssz.Width);
            const int sh = static_cast<int>(ssz.Height);
            const int slot_w = 38, slot_h = 40, gap = 3;
            const int bar_x = sw / 2 - (ACTION_BAR_SLOTS * slot_w + (ACTION_BAR_SLOTS - 1) * gap + 16) / 2;
            const int bar_y = sh - 78;
            for (int i = 0; i < ACTION_BAR_SLOTS; ++i) {
                const irr::core::recti sr(bar_x + 8 + i * (slot_w + gap), bar_y + 4,
                                          bar_x + 8 + i * (slot_w + gap) + slot_w, bar_y + 4 + slot_h);
                if (pt_in_rect(x, y, sr)) {
                    m_drag_slot = i;
                    m_drag_start_x = x;
                    m_drag_start_y = y;
                    m_drag_active = false;
                    return true;
                }
            }
        }

        for (auto it = m_click_zones.rbegin(); it != m_click_zones.rend(); ++it) {
            if (pt_in_rect(x, y, it->rect)) {
                if (it->on_lmb) {
                    it->on_lmb();
                    if (m_audio) m_audio->play_ui_click();
                }
                return true;
            }
        }
        for (const auto& br : m_blocking_rects) {
            if (pt_in_rect(x, y, br)) return true;
        }
        if (!is_ui_blocking_world() && m_world) {
            m_left_drag_pending = true;
            m_left_drag_look = false;
            m_left_press_x = x;
            m_left_press_y = y;
            return true;
        }
        return false;
    } else {
        for (auto it = m_click_zones.rbegin(); it != m_click_zones.rend(); ++it) {
            if (pt_in_rect(x, y, it->rect)) {
                if (it->on_rmb) {
                    it->on_rmb();
                    if (m_audio) m_audio->play_ui_click();
                }
                return true;
            }
        }
        for (const auto& br : m_blocking_rects) {
            if (pt_in_rect(x, y, br)) return true;
        }
        if (!is_ui_blocking_world()) {
            start_mouse_look();
            return true;
        }
        return false;
    }
}

bool GameHUD::handle_mouse_release(int x, int y, bool is_rmb) {
    if (is_rmb) {
        if (m_world && m_world->is_mouse_look()) m_world->set_mouse_look(false);
        if (!m_left_drag_look && m_device) {
            if (irr::gui::ICursorControl* cc = m_device->getCursorControl()) cc->setVisible(true);
        }
        return false;
    }
    if (m_dragging_xp_slider) {
        m_dragging_xp_slider = false;
        return true;
    }
    if (m_dragging_admin_slider >= 0) {
        m_dragging_admin_slider = -1;
        return true;
    }
    if (m_world_map_dragging) {
        m_world_map_dragging = false;
        return true;
    }
    if (m_left_drag_look) {
        m_left_drag_look = false;
        m_left_drag_pending = false;
        if (m_world && m_world->is_orbit_look()) m_world->set_orbit_look(false);
        if (!m_rmb_down && m_device) {
            if (irr::gui::ICursorControl* cc = m_device->getCursorControl()) cc->setVisible(true);
        }
        return true;
    }
    if (m_left_drag_pending) {
        m_left_drag_pending = false;
        if (m_world && !is_ui_blocking_world()) m_world->handle_world_left_click(x, y);
        return true;
    }
    m_paperdoll_dragging = false;
    m_dragging_dist_slider = false;
    m_dragging_music_slider = false;
    m_dragging_sfx_slider = false;

    auto hit_action_slot = [&](int px, int py) -> int {
        if (!m_driver) return -1;
        const irr::core::dimension2du ssz = m_driver->getScreenSize();
        const int sw = static_cast<int>(ssz.Width);
        const int sh = static_cast<int>(ssz.Height);
        const int slot_w = 38, slot_h = 40, gap = 3;
        const int bar_x = sw / 2 - (ACTION_BAR_SLOTS * slot_w + (ACTION_BAR_SLOTS - 1) * gap + 16) / 2;
        const int bar_y = sh - 78;
        for (int i = 0; i < ACTION_BAR_SLOTS; ++i) {
            const irr::core::recti sr(bar_x + 8 + i * (slot_w + gap), bar_y + 4,
                                      bar_x + 8 + i * (slot_w + gap) + slot_w, bar_y + 4 + slot_h);
            if (pt_in_rect(px, py, sr)) return i;
        }
        return -1;
    };

    if (!m_drag_ability.empty()) {
        const std::string ab = m_drag_ability;
        const bool was_drag = m_drag_active;
        m_drag_ability.clear();
        m_drag_active = false;
        const int hit_slot = hit_action_slot(x, y);
        if (was_drag && hit_slot >= 0) {
            m_slot_abilities[static_cast<size_t>(hit_slot)] = ab;
            if (m_audio) m_audio->play_ui_click();
            const auto& defs = action_defs();
            const std::string nm = defs.count(ab) ? defs.at(ab).full_name : ab;
            m_toast_text = nm + " -> слот " + std::to_string(hit_slot + 1);
            m_toast_timer = 2.0f;
        } else if (!was_drag && m_world) {
            m_world->trigger_ability(ab);
        }
        return true;
    }

    if (m_drag_slot >= 0) {
        const int from_slot = m_drag_slot;
        const bool was_drag = m_drag_active;
        m_drag_slot = -1;
        m_drag_active = false;
        const int hit_slot = hit_action_slot(x, y);

        if (was_drag && hit_slot >= 0 && hit_slot != from_slot) {
            std::swap(m_slot_abilities[static_cast<size_t>(from_slot)], m_slot_abilities[static_cast<size_t>(hit_slot)]);
            if (m_audio) m_audio->play_ui_click();
        } else if (!was_drag && m_world) {
            m_world->trigger_ability(m_slot_abilities[static_cast<size_t>(from_slot)]);
        }
        return true;
    }
    return false;
}

bool GameHUD::handle_key_press(irr::EKEY_CODE kc) {
    if (!m_rebinding_action.empty()) {
        if (kc == irr::KEY_ESCAPE) {
            m_rebinding_action.clear();
            return true;
        }
        irr::EKEY_CODE* target_ptr = nullptr;
        for (int i = 0; i < ACTION_BAR_SLOTS; ++i) {
            if (m_rebinding_action == "slot_" + std::to_string(i)) {
                target_ptr = &m_keybinds.bar_keys[static_cast<size_t>(i)];
            }
        }
        if (m_rebinding_action == "ui_inventory") target_ptr = &m_keybinds.char_win;
        else if (m_rebinding_action == "ui_bags") target_ptr = &m_keybinds.bags_win;
        else if (m_rebinding_action == "ui_talents") target_ptr = &m_keybinds.talents_win;
        else if (m_rebinding_action == "ui_spellbook") target_ptr = &m_keybinds.spellbook_win;
        else if (m_rebinding_action == "ui_shop") target_ptr = &m_keybinds.shop_win;
        else if (m_rebinding_action == "ui_map") target_ptr = &m_keybinds.map_win;
        else if (m_rebinding_action == "ui_loot") target_ptr = &m_keybinds.loot_key;

        if (target_ptr) {
            const irr::EKEY_CODE prev = *target_ptr;
            std::vector<irr::EKEY_CODE*> all_ptrs = {
                &m_keybinds.char_win, &m_keybinds.bags_win, &m_keybinds.talents_win,
                &m_keybinds.spellbook_win, &m_keybinds.shop_win, &m_keybinds.map_win, &m_keybinds.loot_key
            };
            for (auto& k : m_keybinds.bar_keys) all_ptrs.push_back(&k);
            for (irr::EKEY_CODE* p : all_ptrs) {
                if (p != target_ptr && *p == kc) {
                    *p = prev;
                    break;
                }
            }
            *target_ptr = kc;
            m_toast_text = "Клавиша назначена: " + key_name(kc);
            m_toast_timer = 2.0f;
        }
        m_rebinding_action.clear();
        return true;
    }

    if (kc == irr::KEY_ESCAPE) {
        if (m_modal != HudModal::None) {
            m_modal = HudModal::None;
            release_mouse_look();
            return true;
        }
        if (m_world && m_world->get_selected_target()) {
            m_world->clear_target();
            return true;
        }
        if (m_world && m_world->get_selected_minion_id() >= 0) {
            m_world->select_minion(-1);
            return true;
        }
        toggle_modal(HudModal::Settings);
        return true;
    }

    for (int i = 0; i < ACTION_BAR_SLOTS; ++i) {
        if (m_keybinds.bar_keys[static_cast<size_t>(i)] == kc) {
            if (m_world) m_world->trigger_ability(m_slot_abilities[static_cast<size_t>(i)]);
            return true;
        }
    }

    if (kc == m_keybinds.char_win || kc == m_keybinds.bags_win || kc == irr::KEY_KEY_I) {
        toggle_modal(HudModal::Inventory);
        return true;
    }
    if (kc == m_keybinds.talents_win) {
        toggle_modal(HudModal::Talents);
        return true;
    }
    if (kc == m_keybinds.spellbook_win) {
        toggle_modal(HudModal::Spellbook);
        return true;
    }
    if (kc == m_keybinds.shop_win) {
        toggle_modal(HudModal::Shop);
        return true;
    }
    if (kc == m_keybinds.map_win) {
        toggle_modal(HudModal::WorldMap);
        return true;
    }
    if (kc == m_keybinds.loot_key) {
        if (m_world) m_world->collect_nearby_loot();
        return true;
    }
    return false;
}

std::string GameHUD::key_name(irr::EKEY_CODE kc) {
    if (kc >= irr::KEY_KEY_0 && kc <= irr::KEY_KEY_9) {
        return std::string(1, static_cast<char>('0' + (kc - irr::KEY_KEY_0)));
    }
    if (kc >= irr::KEY_KEY_A && kc <= irr::KEY_KEY_Z) {
        return std::string(1, static_cast<char>('A' + (kc - irr::KEY_KEY_A)));
    }
    if (kc >= irr::KEY_F1 && kc <= irr::KEY_F12) {
        return "F" + std::to_string(1 + (kc - irr::KEY_F1));
    }
    switch (kc) {
        case irr::KEY_SPACE: return "Space";
        case irr::KEY_SHIFT: case irr::KEY_LSHIFT: case irr::KEY_RSHIFT: return "Shift";
        case irr::KEY_CONTROL: case irr::KEY_LCONTROL: case irr::KEY_RCONTROL: return "Ctrl";
        case irr::KEY_TAB: return "Tab";
        case irr::KEY_RETURN: return "Enter";
        case irr::KEY_BACK: return "Bksp";
        case irr::KEY_MINUS: return "-";
        case irr::KEY_PLUS: return "=";
        case irr::KEY_OEM_3: return "~";
        default: return "K" + std::to_string(static_cast<int>(kc));
    }
}

std::string GameHUD::key_short(irr::EKEY_CODE kc) {
    std::string s = key_name(kc);
    if (s.size() > 4) s.resize(4);
    return s;
}

} // namespace necro
