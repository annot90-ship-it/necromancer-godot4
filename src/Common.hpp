#pragma once

#include <irrlicht.h>
#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <random>
#include <string>
#include <vector>

namespace necro {

constexpr float PI_F = 3.14159265358979323846f;
constexpr float TAU_F = 6.28318530717958647692f;

inline float clampf(float v, float lo, float hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

inline int clampi(int v, int lo, int hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

inline float lerpf(float a, float b, float t) {
    return a + (b - a) * t;
}

inline float lerp_angle(float from_rad, float to_rad, float weight) {
    float diff = std::fmod(to_rad - from_rad, TAU_F);
    if (diff > PI_F) diff -= TAU_F;
    if (diff < -PI_F) diff += TAU_F;
    return from_rad + diff * weight;
}

inline float smoothstep_val(float edge0, float edge1, float x) {
    const float span = std::max(0.0001f, edge1 - edge0);
    const float t = clampf((x - edge0) / span, 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

inline std::mt19937& global_rng() {
    static std::mt19937 rng(0x4E454352u);
    return rng;
}

inline float randf01() {
    std::uniform_real_distribution<float> dist(0.0f, 1.0f);
    return dist(global_rng());
}

inline float randf_range(float lo, float hi) {
    if (hi <= lo) return lo;
    std::uniform_real_distribution<float> dist(lo, hi);
    return dist(global_rng());
}

inline int randi_range(int lo, int hi) {
    if (hi <= lo) return lo;
    std::uniform_int_distribution<int> dist(lo, hi);
    return dist(global_rng());
}

inline irr::video::SColor color_f(float r, float g, float b, float a = 1.0f) {
    return irr::video::SColor(
        static_cast<irr::u32>(clampi(static_cast<int>(std::lround(a * 255.0f)), 0, 255)),
        static_cast<irr::u32>(clampi(static_cast<int>(std::lround(r * 255.0f)), 0, 255)),
        static_cast<irr::u32>(clampi(static_cast<int>(std::lround(g * 255.0f)), 0, 255)),
        static_cast<irr::u32>(clampi(static_cast<int>(std::lround(b * 255.0f)), 0, 255))
    );
}

inline irr::video::SColor lerp_color(irr::video::SColor c0, irr::video::SColor c1, float t) {
    const float u = clampf(t, 0.0f, 1.0f);
    const auto lr = [&](irr::u32 a, irr::u32 b) -> irr::u32 {
        return static_cast<irr::u32>(clampi(static_cast<int>(std::lround(lerpf(static_cast<float>(a), static_cast<float>(b), u))), 0, 255));
    };
    return irr::video::SColor(
        lr(c0.getAlpha(), c1.getAlpha()),
        lr(c0.getRed(), c1.getRed()),
        lr(c0.getGreen(), c1.getGreen()),
        lr(c0.getBlue(), c1.getBlue())
    );
}

inline irr::video::SColorf to_scolorf(irr::video::SColor c) {
    return irr::video::SColorf(c);
}

inline std::wstring utf8_to_wide(const std::string& utf8) {
    std::wstring out;
    out.reserve(utf8.size());
    size_t i = 0;
    const size_t n = utf8.size();
    while (i < n) {
        uint32_t cp = 0;
        const unsigned char b0 = static_cast<unsigned char>(utf8[i]);
        if (b0 < 0x80) {
            cp = b0;
            i += 1;
        } else if ((b0 & 0xE0) == 0xC0 && i + 1 < n) {
            cp = ((b0 & 0x1Fu) << 6) | (static_cast<unsigned char>(utf8[i + 1]) & 0x3Fu);
            i += 2;
        } else if ((b0 & 0xF0) == 0xE0 && i + 2 < n) {
            cp = ((b0 & 0x0Fu) << 12) |
                 ((static_cast<unsigned char>(utf8[i + 1]) & 0x3Fu) << 6) |
                 (static_cast<unsigned char>(utf8[i + 2]) & 0x3Fu);
            i += 3;
        } else if ((b0 & 0xF8) == 0xF0 && i + 3 < n) {
            cp = ((b0 & 0x07u) << 18) |
                 ((static_cast<unsigned char>(utf8[i + 1]) & 0x3Fu) << 12) |
                 ((static_cast<unsigned char>(utf8[i + 2]) & 0x3Fu) << 6) |
                 (static_cast<unsigned char>(utf8[i + 3]) & 0x3Fu);
            i += 4;
        } else {
            cp = '?';
            i += 1;
        }
        if constexpr (sizeof(wchar_t) == 2) {
            if (cp <= 0xFFFFu) {
                out.push_back(static_cast<wchar_t>(cp));
            } else {
                cp -= 0x10000u;
                out.push_back(static_cast<wchar_t>(0xD800u + (cp >> 10)));
                out.push_back(static_cast<wchar_t>(0xDC00u + (cp & 0x3FFu)));
            }
        } else {
            out.push_back(static_cast<wchar_t>(cp));
        }
    }
    return out;
}

inline irr::core::stringw to_irr_wstr(const std::string& utf8) {
    return irr::core::stringw(utf8_to_wide(utf8).c_str());
}

} // namespace necro
