#include "WorldData.hpp"
#include <algorithm>
#include <cstdio>

namespace necro {

const std::vector<float>& WorldData::get_terrain_ring_radii() {
    static const std::vector<float> radii = {
        0.0f, 11.0f, 22.0f, 36.0f, 56.0f, 80.0f, 106.0f, 132.0f, 158.0f, 184.0f, 212.0f, 240.0f, 268.0f,
        312.0f, 360.0f, 412.0f, 466.0f, 522.0f, 578.0f, 634.0f, 690.0f, 748.0f,
        800.0f, 852.0f, 906.0f, 960.0f, 1014.0f, 1068.0f, 1122.0f, 1175.0f, 1228.0f,
        1284.0f, 1342.0f, 1400.0f, 1460.0f, 1520.0f, 1582.0f, 1645.0f, 1708.0f,
        1762.0f, 1816.0f, 1870.0f, 1924.0f, 1978.0f, 2032.0f, 2085.0f, 2136.0f, 2188.0f,
        2248.0f, 2308.0f, 2368.0f, 2428.0f, 2488.0f, 2548.0f, 2608.0f, 2668.0f,
        2714.0f, 2760.0f, 2806.0f, 2852.0f, 2896.0f, 2936.0f, 2996.0f, 3120.0f
    };
    return radii;
}

const std::vector<LakeSpec>& WorldData::get_lakes() {
    static const std::vector<LakeSpec> lakes = {
        {"Озеро Светлых Вод", 1, 128.0f, -92.0f, 48.0f, 38.0f, 0.45f, 0.35f, 2.3f, false},
        {"Тихая Заводь", 1, -132.0f, 112.0f, 44.0f, 36.0f, -0.52f, 0.35f, 2.2f, false},
        {"Топь Мёртвых Вод", 2, 368.0f, 348.0f, 148.0f, 126.0f, 0.35f, 0.15f, 2.8f, true},
        {"Изумрудный Омут", 2, -362.0f, -352.0f, 152.0f, 128.0f, -0.40f, 0.15f, 2.9f, true},
        {"Гнилой Плёс", 2, -352.0f, 368.0f, 142.0f, 122.0f, 0.72f, 0.15f, 2.7f, true},
        {"Трясина Забвения", 2, 358.0f, -364.0f, 146.0f, 124.0f, -0.68f, 0.15f, 2.8f, true},
        {"Ледяная Бухта", 6, 1720.0f, 1690.0f, 106.0f, 86.0f, 0.65f, 0.25f, 2.6f, false},
        {"Глубокий Фьорд", 6, -1700.0f, -1680.0f, 104.0f, 84.0f, -0.55f, 0.25f, 2.6f, false}
    };
    return lakes;
}

float WorldData::get_cardinal_road_factor(float theta, float half_width_rad) {
    const float quarter = PI_F * 0.5f;
    const float nearest = std::round(theta / quarter) * quarter;
    const float diff = std::fabs(theta - nearest);
    return 1.0f - smoothstep_val(half_width_rad * 0.45f, half_width_rad, diff);
}

float WorldData::get_mountain_trail_factor(float r, float theta) {
    const float cardinal = get_cardinal_road_factor(theta, 0.16f);
    const float quarter = PI_F * 0.5f;
    const float diag_shift = theta - PI_F * 0.25f + std::sin(r * 0.011f) * 0.065f;
    const float nearest_diag = std::round(diag_shift / quarter) * quarter;
    const float diff_diag = std::fabs(diag_shift - nearest_diag);
    const float diag = 1.0f - smoothstep_val(0.045f, 0.115f, diff_diag);
    return std::max(cardinal, diag);
}

float WorldData::get_canyon_factor(float r, float theta) {
    const float sector = PI_F * 0.25f;
    const float shifted = theta - PI_F * 0.125f + std::sin(r * 0.013f) * 0.045f;
    const float nearest = std::round(shifted / sector) * sector;
    const float diff = std::fabs(shifted - nearest);
    return 1.0f - smoothstep_val(0.020f, 0.068f, diff);
}

float WorldData::get_boss_arena_factor(float x, float z) {
    const float arena_r = 2784.0f;
    float best_f = 0.0f;
    for (int k = 0; k < 4; ++k) {
        const float ang = static_cast<float>(k) * PI_F * 0.5f;
        const float ax = std::cos(ang) * arena_r;
        const float az = std::sin(ang) * arena_r;
        const float dx = x - ax;
        const float dz = z - az;
        const float d = std::sqrt(dx * dx + dz * dz);
        const float f = 1.0f - smoothstep_val(58.0f, 96.0f, d);
        if (f > best_f) best_f = f;
    }
    return best_f;
}

LakeEval WorldData::get_lake_eval(float x, float z) {
    const float r = std::sqrt(x * x + z * z);
    size_t start_idx = 0;
    size_t end_idx = 0;
    if (r <= 275.0f) {
        start_idx = 0;
        end_idx = 2;
    } else if (r >= 270.0f && r <= 740.0f) {
        start_idx = 2;
        end_idx = 6;
    } else if (r >= 2160.0f && r <= 2680.0f) {
        start_idx = 6;
        end_idx = 8;
    } else {
        return LakeEval{};
    }

    const auto& lakes = get_lakes();
    LakeEval best;
    for (size_t i = start_idx; i < end_idx && i < lakes.size(); ++i) {
        const auto& lk = lakes[i];
        const float dx = x - lk.cx;
        const float dz = z - lk.cz;
        const float max_r = std::max(lk.rx, lk.rz) * 1.45f;
        if (std::fabs(dx) > max_r || std::fabs(dz) > max_r) continue;
        const float cs = std::cos(lk.rot);
        const float sn = std::sin(lk.rot);
        const float lx = dx * cs + dz * sn;
        const float lz = -dx * sn + dz * cs;
        const float nx = lx / lk.rx;
        const float nz = lz / lk.rz;
        const float base_d = std::sqrt(nx * nx + nz * nz);
        const float ang = std::atan2(nz, nx);
        const float wobble = 1.0f + std::sin(ang * 3.0f + lk.rot * 2.0f) * 0.08f +
                             std::cos(ang * 5.0f - lk.rot) * 0.04f;
        const float d_norm = base_d / wobble;
        if (d_norm < best.d_norm) {
            best.d_norm = d_norm;
            best.water_y = lk.water_y;
            best.depth = lk.depth;
            best.swamp = lk.swamp;
        }
    }
    return best;
}

float WorldData::get_water_level_at(float x, float z) {
    const float r = std::sqrt(x * x + z * z);
    if (r >= ISLAND_SHORE_RADIUS - 20.0f) {
        return -0.35f;
    }
    const LakeEval lk = get_lake_eval(x, z);
    if (lk.d_norm <= 1.04f) {
        return lk.water_y;
    }
    return -999.0f;
}

float WorldData::get_height_at(float x, float z) {
    return ground_height_at(x, z);
}

float WorldData::get_mesh_ground_height(float x, float z) {
    const float r = std::sqrt(x * x + z * z);
    if (r <= SAFE_ZONE_RADIUS + 0.5f) {
        return 0.0f;
    }

    const auto& radii = get_terrain_ring_radii();
    if (radii.size() < 2 || r >= radii.back()) {
        return get_height_at(x, z);
    }

    auto it = std::upper_bound(radii.begin(), radii.end(), r);
    int ri = static_cast<int>(it - radii.begin()) - 1;
    if (ri < 0) ri = 0;
    if (ri >= static_cast<int>(radii.size()) - 1) ri = static_cast<int>(radii.size()) - 2;

    float theta = std::atan2(z, x);
    if (theta < 0.0f) theta += TAU_F;
    const int segs = TERRAIN_SEGMENTS;
    const float seg_f = (theta / TAU_F) * static_cast<float>(segs);
    const int si = clampi(static_cast<int>(std::floor(seg_f)), 0, segs - 1);
    const int si_next = (si + 1) % segs;

    const float r0 = radii[static_cast<size_t>(ri)];
    const float r1 = radii[static_cast<size_t>(ri + 1)];
    const float a0 = (static_cast<float>(si) / static_cast<float>(segs)) * TAU_F;
    const float a1 = (static_cast<float>(si_next) / static_cast<float>(segs)) * TAU_F;

    auto vert_at = [](float vr, float va) -> irr::core::vector3df {
        const float vx = std::cos(va) * vr;
        const float vz = std::sin(va) * vr;
        return irr::core::vector3df(vx, get_height_at(vx, vz), vz);
    };

    const irr::core::vector3df va = vert_at(r0, a0);
    const irr::core::vector3df vb = vert_at(r1, a0);
    const irr::core::vector3df vc = vert_at(r1, a1);
    const irr::core::vector3df vd = vert_at(r0, a1);

    auto tri_bary = [&](const irr::core::vector3df& p0, const irr::core::vector3df& p1, const irr::core::vector3df& p2, float& out_y) -> float {
        const float denom = (p1.Z - p2.Z) * (p0.X - p2.X) + (p2.X - p1.X) * (p0.Z - p2.Z);
        if (std::fabs(denom) < 1e-6f) return -1e9f;
        const float w0 = ((p1.Z - p2.Z) * (x - p2.X) + (p2.X - p1.X) * (z - p2.Z)) / denom;
        const float w1 = ((p2.Z - p0.Z) * (x - p2.X) + (p0.X - p2.X) * (z - p2.Z)) / denom;
        const float w2 = 1.0f - w0 - w1;
        out_y = w0 * p0.Y + w1 * p1.Y + w2 * p2.Y;
        return std::min(w0, std::min(w1, w2));
    };

    // Match exact triangulation of GameWorld::create_terrain_mesh: (a,d,b) for ri>0 and (b,d,c).
    float y1 = 0.0f;
    float y2 = 0.0f;
    const float m2 = tri_bary(vb, vd, vc, y2);
    if (ri > 0) {
        const float m1 = tri_bary(va, vd, vb, y1);
        if (m1 >= m2) return y1;
    }
    if (m2 > -1e8f) return y2;
    return get_height_at(x, z);
}

float WorldData::get_terrain_height(float x, float z) {
    return get_mesh_ground_height(x, z);
}

irr::core::vector3df WorldData::get_terrain_normal_at(float x, float z) {
    const float eps = 0.9f;
    const float h_l = get_height_at(x - eps, z);
    const float h_r = get_height_at(x + eps, z);
    const float h_d = get_height_at(x, z - eps);
    const float h_u = get_height_at(x, z + eps);
    irr::core::vector3df n(h_l - h_r, 2.0f * eps, h_d - h_u);
    n.normalize();
    return n;
}

float WorldData::base_ground_height(float x, float z, float r, float theta) {
    const float road_zone1 = get_cardinal_road_factor(theta, 0.095f);
    const float trail_mtn = get_mountain_trail_factor(r, theta);
    const float canyon_f = get_canyon_factor(r, theta);

    // Zone 1
    const float hill_base = 1.05f + std::sin(x * 0.030f) * std::cos(z * 0.030f) * 1.25f + std::sin(r * 0.042f) * 0.38f;
    const float z1_ledge = std::floor((hill_base + 0.8f) * 0.75f) * 0.35f;
    const float z1_raw = lerpf(hill_base, hill_base + z1_ledge * 0.35f, 0.5f);
    const float zone1_h = z1_raw * (1.0f - road_zone1 * 0.82f) + 0.35f * road_zone1;

    // Zone 2
    const float hummock = std::max(0.0f, std::sin(x * 0.048f) * std::cos(z * 0.044f)) * 0.95f;
    const float swamp_raw = 0.34f + std::sin(x * 0.022f) * std::cos(z * 0.022f) * 0.22f + hummock * 0.72f + std::sin(theta * 8.0f + r * 0.015f) * 0.12f;
    const float zone2_h = swamp_raw * (1.0f - road_zone1 * 0.82f) + 0.48f * road_zone1;

    // Zone 3
    const float z3_t = smoothstep_val(748.0f, 1228.0f, r);
    const float z3_slope = 0.85f + z3_t * 6.8f;
    const float z3_terrace_phase = z3_t * 6.0f;
    const float z3_terrace_step = (std::floor(z3_terrace_phase) + smoothstep_val(0.35f, 0.85f, z3_terrace_phase - std::floor(z3_terrace_phase))) / 6.0f;
    const float z3_terraced = 0.85f + z3_terrace_step * 6.8f + std::sin(x * 0.025f) * std::cos(z * 0.025f) * 1.10f;
    const float z3_trail_h = z3_slope + std::sin(r * 0.022f) * 0.18f;
    const float zone3_h = lerpf(z3_terraced, z3_trail_h, trail_mtn * 0.85f);

    // Zone 4
    const float z4_t = smoothstep_val(1228.0f, 1708.0f, r);
    const float z4_plateau_base = 7.65f + z4_t * 3.8f + std::sin(x * 0.014f) * std::cos(z * 0.014f) * 1.15f;
    const float z4_ridge = std::max(0.0f, std::cos(x * 0.022f - z * 0.019f)) * 2.4f * (1.0f - trail_mtn * 0.9f);
    const float z4_canyon_carve = canyon_f * (1.0f - trail_mtn) * 3.9f * std::sin(smoothstep_val(1245.0f, 1690.0f, r) * PI_F);
    const float z4_raw = z4_plateau_base + z4_ridge - z4_canyon_carve;
    const float z4_trail_h = 7.65f + z4_t * 3.8f + std::sin(r * 0.02f) * 0.20f;
    const float zone4_h = lerpf(z4_raw, z4_trail_h, trail_mtn * 0.88f);

    // Zone 5
    const float z5_t = smoothstep_val(1708.0f, 2188.0f, r);
    const float z5_env = std::sin(z5_t * PI_F);
    const float z5_crags = 0.72f + 0.38f * std::sin(x * 0.036f + z * 0.032f) + 0.22f * std::cos(x * 0.072f - z * 0.064f);
    const float z5_canyon_carve = canyon_f * (1.0f - trail_mtn) * 7.0f * z5_env;
    const float z5_raw = 12.0f + z5_env * 20.0f * z5_crags - z5_canyon_carve;
    const float z5_pass_h = lerpf(12.0f, 8.2f, z5_t) + std::sin(z5_t * PI_F) * 3.0f;
    const float zone5_h = lerpf(z5_raw, z5_pass_h, trail_mtn * 0.92f);

    // Zone 6
    const float z6_t = smoothstep_val(2188.0f, 2668.0f, r);
    const float z6_steps = 5.0f;
    const float z6_p = z6_t * z6_steps;
    const float z6_step_t = (std::floor(z6_p) + smoothstep_val(0.25f, 0.78f, z6_p - std::floor(z6_p))) / z6_steps;
    const float z6_start = lerpf(16.0f, 9.0f, trail_mtn * 0.55f);
    const float z6_end = 2.6f;
    const float z6_raw = lerpf(z6_start, z6_end, z6_step_t) + std::sin(x * 0.026f + z * 0.024f) * 1.65f * (1.0f - trail_mtn * 0.75f) - canyon_f * 3.8f * (1.0f - trail_mtn);
    const float z6_trail_h = lerpf(7.6f, 3.8f, z6_t) + std::sin(r * 0.02f) * 0.15f;
    const float zone6_h = lerpf(z6_raw, z6_trail_h, trail_mtn * 0.82f);

    // Zone 7
    const float z7_edge = smoothstep_val(2842.0f, ISLAND_SHORE_RADIUS, r);
    const float arena_f = get_boss_arena_factor(x, z);
    const float z7_plateau = 3.8f + arena_f * 1.45f + std::sin(theta * 12.0f) * 0.18f * (1.0f - arena_f);
    const float zone7_h = lerpf(z7_plateau, -0.36f, z7_edge);

    if (r < 268.0f) {
        const float w = smoothstep_val(SAFE_ZONE_RADIUS + 0.8f, 36.0f, r);
        const float w_next = smoothstep_val(236.0f, 268.0f, r);
        return zone1_h * w * (1.0f - w_next) + zone2_h * w_next;
    }
    if (r < 748.0f) {
        const float w_next = smoothstep_val(710.0f, 748.0f, r);
        return zone2_h * (1.0f - w_next) + zone3_h * w_next;
    }
    if (r < 1228.0f) {
        const float w_next = smoothstep_val(1190.0f, 1228.0f, r);
        return zone3_h * (1.0f - w_next) + zone4_h * w_next;
    }
    if (r < 1708.0f) {
        const float w_next = smoothstep_val(1670.0f, 1708.0f, r);
        return zone4_h * (1.0f - w_next) + zone5_h * w_next;
    }
    if (r < 2188.0f) {
        const float w_next = smoothstep_val(2150.0f, 2188.0f, r);
        return zone5_h * (1.0f - w_next) + zone6_h * w_next;
    }
    if (r < 2668.0f) {
        const float w_next = smoothstep_val(2630.0f, 2668.0f, r);
        return zone6_h * (1.0f - w_next) + zone7_h * w_next;
    }
    if (r <= ISLAND_SHORE_RADIUS + 10.0f) {
        return zone7_h;
    }

    const float sea_drop = smoothstep_val(ISLAND_SHORE_RADIUS + 10.0f, ISLAND_SHORE_RADIUS + 110.0f, r);
    return -0.36f - sea_drop * 4.5f;
}

float WorldData::ground_height_at(float x, float z) {
    const float r = std::sqrt(x * x + z * z);
    if (r <= SAFE_ZONE_RADIUS + 0.8f) {
        return 0.0f;
    }

    const float theta = std::atan2(z, x);
    const float base_h = base_ground_height(x, z, r, theta);

    const LakeEval lk = get_lake_eval(x, z);
    if (lk.d_norm < 1.38f) {
        const float shore_level = lk.water_y + 0.24f;
        const float bottom_level = lk.water_y - lk.depth;
        const float outer_blend = 1.0f - smoothstep_val(0.95f, 1.38f, lk.d_norm);
        const float basin_blend = 1.0f - smoothstep_val(0.36f, 1.05f, lk.d_norm);
        float lake_profile = lerpf(shore_level, bottom_level, basin_blend);
        if (lk.swamp && lk.d_norm < 0.55f) {
            const float islet_noise = std::sin(x * 0.11f + z * 0.09f) * std::cos(x * 0.08f - z * 0.12f);
            if (islet_noise > 0.38f) {
                const float islet_t = smoothstep_val(0.38f, 0.72f, islet_noise) * (1.0f - smoothstep_val(0.28f, 0.55f, lk.d_norm));
                lake_profile = lerpf(lake_profile, lk.water_y + 0.42f, islet_t);
            }
        }
        return lerpf(base_h, lake_profile, outer_blend);
    }

    return base_h;
}

irr::video::SColor WorldData::get_biome_color(float r, float x, float z, float y, float slope_steepness) {
    const float theta = std::atan2(z, x);
    const float road_zone1 = get_cardinal_road_factor(theta, 0.095f);
    const float trail_mtn = get_mountain_trail_factor(r, theta);
    const float canyon_f = get_canyon_factor(r, theta);
    const float noise = std::sin(x * 0.045f + z * 0.038f) * 0.025f + std::cos(x * 0.019f - z * 0.025f) * 0.018f;
    const float cobble_var = std::sin(x * 1.15f) * std::cos(z * 1.15f) * 0.042f;

    const auto safe_col = color_f(0.34f, 0.39f, 0.47f);

    const auto grass_raw = lerp_color(color_f(0.22f, 0.44f, 0.18f), color_f(0.32f, 0.52f, 0.22f), clampf(0.5f + noise * 7.0f, 0.0f, 1.0f));
    const auto road_col = color_f(0.49f + cobble_var, 0.43f + cobble_var, 0.34f + cobble_var * 0.8f);
    const auto z1_col = lerp_color(grass_raw, road_col, road_zone1 * 0.82f);

    const auto swamp_base = color_f(0.16f + noise * 0.6f, 0.34f + noise, 0.21f + noise * 0.5f);
    const auto swamp_mud = color_f(0.32f + noise, 0.30f + noise, 0.20f + noise);
    const auto z2_col = lerp_color(swamp_base, swamp_mud, road_zone1 * 0.65f + clampf(0.9f - y, 0.0f, 0.5f) * 0.4f);

    const float f_t = smoothstep_val(748.0f, 1228.0f, r);
    const auto fjord_grass = color_f(0.23f + noise, 0.39f + noise, 0.25f + noise * 0.6f);
    const auto fjord_rock = color_f(0.35f + noise, 0.37f + noise, 0.41f + noise);
    const auto fjord_base = lerp_color(fjord_grass, fjord_rock, clampf(slope_steepness * 1.45f + f_t * 0.25f, 0.0f, 0.88f));
    const auto trail_col = color_f(0.48f + cobble_var + noise * 0.4f, 0.44f + cobble_var + noise * 0.4f, 0.36f + cobble_var * 0.8f + noise * 0.3f);
    const auto z3_col = lerp_color(fjord_base, trail_col, trail_mtn * 0.78f);

    const auto plateau_snow = color_f(0.66f + noise, 0.71f + noise, 0.77f + noise);
    const auto tundra_earth = color_f(0.34f + noise, 0.36f + noise, 0.40f + noise);
    const auto gorge_dark = color_f(0.21f + noise, 0.24f + noise, 0.30f + noise);
    const auto z4_top = lerp_color(tundra_earth, plateau_snow, clampf(smoothstep_val(7.2f, 10.6f, y) * (1.0f - slope_steepness * 1.3f), 0.0f, 1.0f));
    const auto z4_base = lerp_color(z4_top, gorge_dark, clampf(canyon_f * (1.0f - trail_mtn) * 0.85f + slope_steepness * 0.8f, 0.0f, 0.92f));
    const auto z4_col = lerp_color(z4_base, trail_col, trail_mtn * 0.72f);

    const float snow_peak = smoothstep_val(15.0f, 22.0f, y) * (1.0f - trail_mtn * 0.90f) * (1.0f - slope_steepness * 0.85f);
    const auto ridge_rock = color_f(0.34f + noise, 0.20f + noise * 0.7f, 0.31f + noise);
    const auto ridge_crystal = color_f(0.72f + noise * 0.5f, 0.39f + noise * 0.5f, 0.60f + noise * 0.5f);
    const auto z5_base = lerp_color(ridge_rock, ridge_crystal, clampf(snow_peak * 0.55f + 0.18f, 0.0f, 0.78f));
    const auto z5_col = lerp_color(z5_base, trail_col, trail_mtn * 0.84f);

    const auto ice_obsidian = color_f(0.10f + noise, 0.18f + noise, 0.28f + noise);
    const auto ice_glacier = color_f(0.48f + noise, 0.72f + noise, 0.88f + noise);
    const auto z6_base = lerp_color(ice_obsidian, ice_glacier, clampf(slope_steepness * 1.15f + std::max(0.0f, std::sin(x * 0.05f + z * 0.05f)) * 0.62f, 0.0f, 1.0f));
    const auto z6_col = lerp_color(z6_base, color_f(0.38f, 0.44f, 0.52f), trail_mtn * 0.65f);

    const float arena_f = get_boss_arena_factor(x, z);
    const auto arena_stone = color_f(0.38f + cobble_var * 0.6f, 0.34f + cobble_var * 0.6f, 0.30f + cobble_var * 0.5f);
    const float shore_dark = smoothstep_val(2850.0f, ISLAND_SHORE_RADIUS + 8.0f, r);
    const auto dark_sand = color_f(0.62f - shore_dark * 0.24f + noise, 0.54f - shore_dark * 0.20f + noise, 0.38f + noise);
    const auto z7_col = lerp_color(dark_sand, arena_stone, clampf(arena_f * 0.90f + (1.0f - smoothstep_val(2810.0f, 2880.0f, r)) * 0.55f, 0.0f, 1.0f));
    const auto sea_col = color_f(0.07f, 0.29f, 0.42f);

    irr::video::SColor base_col;
    if (r <= SAFE_ZONE_RADIUS) {
        base_col = safe_col;
    } else if (r < 268.0f) {
        const auto c0 = lerp_color(safe_col, z1_col, smoothstep_val(SAFE_ZONE_RADIUS, 36.0f, r));
        base_col = lerp_color(c0, z2_col, smoothstep_val(234.0f, 268.0f, r));
    } else if (r < 748.0f) {
        base_col = lerp_color(z2_col, z3_col, smoothstep_val(710.0f, 748.0f, r));
    } else if (r < 1228.0f) {
        base_col = lerp_color(z3_col, z4_col, smoothstep_val(1190.0f, 1228.0f, r));
    } else if (r < 1708.0f) {
        base_col = lerp_color(z4_col, z5_col, smoothstep_val(1670.0f, 1708.0f, r));
    } else if (r < 2188.0f) {
        base_col = lerp_color(z5_col, z6_col, smoothstep_val(2150.0f, 2188.0f, r));
    } else if (r < 2668.0f) {
        base_col = lerp_color(z6_col, z7_col, smoothstep_val(2630.0f, 2668.0f, r));
    } else if (r <= ISLAND_SHORE_RADIUS + 10.0f) {
        base_col = lerp_color(z7_col, sea_col, smoothstep_val(ISLAND_SHORE_RADIUS - 4.0f, ISLAND_SHORE_RADIUS + 10.0f, r));
    } else {
        base_col = sea_col;
    }

    const LakeEval lk = get_lake_eval(x, z);
    if (lk.d_norm < 1.32f) {
        const auto sand_col = lk.swamp ? color_f(0.46f, 0.44f, 0.32f) : color_f(0.76f, 0.70f, 0.50f);
        const auto pebble_col = lk.swamp ? color_f(0.28f, 0.34f, 0.28f) : color_f(0.42f, 0.48f, 0.46f);
        const auto deep_col = lk.swamp ? color_f(0.10f, 0.22f, 0.19f) : color_f(0.11f, 0.28f, 0.36f);
        irr::video::SColor lake_col;
        if (lk.d_norm > 0.94f) {
            lake_col = lerp_color(pebble_col, sand_col, smoothstep_val(0.94f, 1.12f, lk.d_norm));
        } else {
            lake_col = lerp_color(deep_col, pebble_col, smoothstep_val(0.45f, 0.94f, lk.d_norm));
        }
        const float edge_w = 1.0f - smoothstep_val(1.06f, 1.32f, lk.d_norm);
        return lerp_color(base_col, lake_col, edge_w);
    }

    return base_col;
}

const std::vector<ZoneSpec>& WorldData::get_zone_specs() {
    static const std::vector<ZoneSpec> specs = {
        {
            1, 1, 5, "steppe_beast", "Тирисфальские холмы", "Степной хищник", "Король грибов",
            80.0f, 10.0f, 4.4f, 2.0f, 1.25f, false, color_f(0.85f, 0.47f, 0.02f),
            28.0f, 268.0f, 2, 180, {"bunny", "frog", "birb"}, "mushroom_king"
        },
        {
            2, 6, 10, "bog_crawler", "Болото", "Болотный ползун", "Топкий прародитель",
            115.0f, 14.0f, 4.4f, 2.15f, 1.30f, false, color_f(0.52f, 0.80f, 0.09f),
            274.0f, 748.0f, 2, 720, {"frog", "fish", "cactoro", "tribal"}, "fish"
        },
        {
            3, 11, 15, "fjord_raider", "Предгорье", "Налётчик предгорий", "Вождь Кровавого Топора",
            155.0f, 17.0f, 4.4f, 2.2f, 1.35f, false, color_f(0.98f, 0.45f, 0.09f),
            754.0f, 1228.0f, 3, 1050, {"tribal", "orc", "dino", "monkroose"}, "orc_skull"
        },
        {
            4, 16, 20, "crag_golem", "Драконье Плато", "Страж каньонов", "Демон ущелий",
            210.0f, 21.0f, 4.2f, 2.4f, 1.55f, false, color_f(0.22f, 0.74f, 0.97f),
            1234.0f, 1708.0f, 3, 1020, {"ninja", "alien", "orc"}, "demon"
        },
        {
            5, 21, 25, "mountain_dragon", "Грозовые Хребты", "Горный страж", "Владыка вершин",
            195.0f, 24.0f, 4.7f, 9.5f, 1.65f, true, color_f(0.96f, 0.25f, 0.37f),
            1714.0f, 2188.0f, 3, 980, {"yeti", "blue_demon", "ninja", "alien"}, "demon"
        },
        {
            6, 26, 30, "coastal_reaver", "Ледяные Террасы", "Рыцарь льда", "Хранитель Ледяной Короны",
            255.0f, 28.0f, 4.5f, 2.35f, 1.45f, false, color_f(0.18f, 0.83f, 0.75f),
            2194.0f, 2668.0f, 3, 1020, {"blue_demon", "yeti", "fish"}, "blue_demon"
        }
    };
    return specs;
}

const std::unordered_map<std::string, MonsterDef>& WorldData::get_monster_defs() {
    static const std::unordered_map<std::string, MonsterDef> defs = {
        {"bunny", {"bunny", "assets/models/monsters/Bunny.gltf", "Кролик", 1.35f, 0.0f, color_f(0.92f, 0.88f, 0.84f)}},
        {"frog", {"frog", "assets/models/monsters/Frog.gltf", "Лягушка", 1.30f, 0.0f, color_f(0.30f, 0.78f, 0.32f)}},
        {"birb", {"birb", "assets/models/monsters/Birb.gltf", "Птиц", 1.25f, 0.0f, color_f(0.36f, 0.78f, 0.96f)}},
        {"mushroom_king", {"mushroom_king", "assets/models/monsters/MushroomKing.gltf", "Король грибов", 2.60f, 0.0f, color_f(0.92f, 0.32f, 0.30f)}},
        {"cactoro", {"cactoro", "assets/models/monsters/Cactoro.gltf", "Какторо", 1.70f, 0.0f, color_f(0.30f, 0.76f, 0.34f)}},
        {"tribal", {"tribal", "assets/models/monsters/Tribal.gltf", "Племенной воин", 1.80f, 0.0f, color_f(0.45f, 0.62f, 0.18f)}},
        {"dino", {"dino", "assets/models/monsters/Dino.gltf", "Динозавр", 2.00f, 0.0f, color_f(0.32f, 0.76f, 0.34f)}},
        {"monkroose", {"monkroose", "assets/models/monsters/Monkroose.gltf", "Монкруз", 1.85f, 0.0f, color_f(0.44f, 0.62f, 0.42f)}},
        {"orc", {"orc", "assets/models/monsters/Orc.gltf", "Орк", 2.10f, 0.0f, color_f(0.44f, 0.64f, 0.20f)}},
        {"orc_skull", {"orc_skull", "assets/models/monsters/Orc_Skull.gltf", "Орк-череп", 2.50f, 0.0f, color_f(0.88f, 0.84f, 0.78f)}},
        {"yeti", {"yeti", "assets/models/monsters/Yeti.gltf", "Йети", 2.30f, 0.0f, color_f(0.93f, 0.96f, 0.99f)}},
        {"blue_demon", {"blue_demon", "assets/models/monsters/BlueDemon.gltf", "Синий демон", 2.15f, 0.0f, color_f(0.14f, 0.56f, 0.94f)}},
        {"ninja", {"ninja", "assets/models/monsters/Ninja.gltf", "Ниндзя", 1.80f, 0.0f, color_f(0.47f, 0.56f, 0.62f)}},
        {"alien", {"alien", "assets/models/monsters/Alien.gltf", "Пришелец", 1.70f, 0.0f, color_f(0.45f, 0.85f, 0.80f)}},
        {"demon", {"demon", "assets/models/monsters/Demon.gltf", "Демон вершин", 2.65f, 0.0f, color_f(0.84f, 0.16f, 0.16f)}},
        {"fish", {"fish", "assets/models/monsters/Fish.gltf", "Рыба-хищник", 1.25f, 0.0f, color_f(0.32f, 0.76f, 0.95f)}}
    };
    return defs;
}

const std::unordered_map<std::string, TierSpec>& WorldData::get_tier_specs() {
    static const std::unordered_map<std::string, TierSpec> tiers = {
        {"light", {"light", "Лёгкий", 0.75f, 0.75f, 0.92f, 18, color_f(0.58f, 0.64f, 0.72f)}},
        {"medium", {"medium", "Средний", 1.10f, 1.00f, 1.04f, 30, color_f(0.13f, 0.77f, 0.37f)}},
        {"heavy", {"heavy", "Тяжёлый", 1.65f, 1.30f, 1.18f, 48, color_f(0.22f, 0.74f, 0.97f)}},
        {"elite", {"elite", "Элитный", 2.35f, 1.60f, 1.32f, 85, color_f(0.66f, 0.33f, 0.97f)}},
        {"miniboss", {"miniboss", "Мини-босс", 3.40f, 1.95f, 1.50f, 155, color_f(0.98f, 0.45f, 0.09f)}},
        {"boss", {"boss", "Босс", 5.50f, 2.40f, 1.78f, 380, color_f(0.96f, 0.62f, 0.04f)}}
    };
    return tiers;
}

const std::unordered_map<std::string, NatureSpec>& WorldData::get_nature_specs() {
    static const std::unordered_map<std::string, NatureSpec> nature = {
        {"CommonTree_1", {"CommonTree_1", "assets/models/nature/CommonTree_1.fbx", 6.4f, 0.04f, color_f(0.47f, 0.33f, 0.23f), color_f(0.25f, 0.56f, 0.26f)}},
        {"CommonTree_2", {"CommonTree_2", "assets/models/nature/CommonTree_2.fbx", 6.8f, 0.04f, color_f(0.47f, 0.33f, 0.23f), color_f(0.30f, 0.62f, 0.27f)}},
        {"CommonTree_3", {"CommonTree_3", "assets/models/nature/CommonTree_3.fbx", 7.2f, 0.04f, color_f(0.47f, 0.33f, 0.23f), color_f(0.22f, 0.52f, 0.28f)}},
        {"DeadTree_1", {"DeadTree_1", "assets/models/nature/DeadTree_1.fbx", 6.8f, 0.05f, color_f(0.44f, 0.30f, 0.22f), color_f(0.44f, 0.30f, 0.22f)}},
        {"DeadTree_2", {"DeadTree_2", "assets/models/nature/DeadTree_2.fbx", 7.4f, 0.05f, color_f(0.42f, 0.28f, 0.20f), color_f(0.42f, 0.28f, 0.20f)}},
        {"TwistedTree_1", {"TwistedTree_1", "assets/models/nature/TwistedTree_1.fbx", 7.5f, 0.04f, color_f(0.38f, 0.28f, 0.22f), color_f(0.20f, 0.48f, 0.26f)}},
        {"TwistedTree_2", {"TwistedTree_2", "assets/models/nature/TwistedTree_2.fbx", 7.8f, 0.04f, color_f(0.38f, 0.28f, 0.22f), color_f(0.24f, 0.52f, 0.28f)}},
        {"Pine_1", {"Pine_1", "assets/models/nature/Pine_1.fbx", 6.6f, 0.04f, color_f(0.45f, 0.31f, 0.21f), color_f(0.18f, 0.48f, 0.25f)}},
        {"Pine_2", {"Pine_2", "assets/models/nature/Pine_2.fbx", 6.8f, 0.04f, color_f(0.45f, 0.31f, 0.21f), color_f(0.20f, 0.52f, 0.27f)}},
        {"Pine_3", {"Pine_3", "assets/models/nature/Pine_3.fbx", 7.0f, 0.04f, color_f(0.45f, 0.31f, 0.21f), color_f(0.24f, 0.56f, 0.34f)}},
        {"Bush_Common", {"Bush_Common", "assets/models/nature/Bush_Common.fbx", 1.35f, 0.14f, color_f(0.24f, 0.55f, 0.25f), color_f(0.26f, 0.58f, 0.27f)}},
        {"Bush_Common_Flowers", {"Bush_Common_Flowers", "assets/models/nature/Bush_Common_Flowers.fbx", 1.40f, 0.14f, color_f(0.26f, 0.58f, 0.27f), color_f(0.92f, 0.72f, 0.31f)}},
        {"Grass_Common_Short", {"Grass_Common_Short", "assets/models/nature/Grass_Common_Short.fbx", 0.72f, 0.05f, color_f(0.30f, 0.62f, 0.26f), color_f(0.30f, 0.62f, 0.26f)}},
        {"Grass_Common_Tall", {"Grass_Common_Tall", "assets/models/nature/Grass_Common_Tall.fbx", 1.05f, 0.05f, color_f(0.32f, 0.65f, 0.27f), color_f(0.32f, 0.65f, 0.27f)}},
        {"Grass_Wispy_Tall", {"Grass_Wispy_Tall", "assets/models/nature/Grass_Wispy_Tall.fbx", 1.00f, 0.05f, color_f(0.48f, 0.66f, 0.32f), color_f(0.48f, 0.66f, 0.32f)}},
        {"Fern_1", {"Fern_1", "assets/models/nature/Fern_1.fbx", 1.15f, 0.09f, color_f(0.22f, 0.54f, 0.28f), color_f(0.22f, 0.54f, 0.28f)}},
        {"Flower_3_Group", {"Flower_3_Group", "assets/models/nature/Flower_3_Group.fbx", 0.82f, 0.05f, color_f(0.92f, 0.74f, 0.28f), color_f(0.92f, 0.74f, 0.28f)}},
        {"Mushroom_Common", {"Mushroom_Common", "assets/models/nature/Mushroom_Common.fbx", 0.65f, 0.06f, color_f(0.91f, 0.87f, 0.78f), color_f(0.86f, 0.31f, 0.29f)}},
        {"Rock_Medium_1", {"Rock_Medium_1", "assets/models/nature/Rock_Medium_1.fbx", 1.75f, 0.16f, color_f(0.52f, 0.54f, 0.56f), color_f(0.52f, 0.54f, 0.56f)}},
        {"Rock_Medium_2", {"Rock_Medium_2", "assets/models/nature/Rock_Medium_2.fbx", 1.65f, 0.12f, color_f(0.46f, 0.48f, 0.52f), color_f(0.46f, 0.48f, 0.52f)}}
    };
    return nature;
}

ZoneRadiusInfo WorldData::get_zone_info_by_radius(float r) {
    if (r <= SAFE_ZONE_RADIUS) {
        return {0, "Безопасная зона (Святилище)", true};
    }
    const auto& specs = get_zone_specs();
    for (const auto& spec : specs) {
        if (r <= spec.max_radius + 3.0f) {
            char buf[256];
            std::snprintf(buf, sizeof(buf), "Зона %d · %s (%d–%d ур.)",
                spec.level, spec.biome_name.c_str(), spec.min_mob_level, spec.max_mob_level);
            return {spec.level, std::string(buf), false};
        }
    }
    return {7, "Зона 7 · Плато Цитадели (Боссы 31–32 ур.)", false};
}

const std::vector<TalentDef>& WorldData::get_talent_defs() {
    static const std::vector<TalentDef> defs = {
        // Branch 1: Повелитель нежити ("army") — 30 ranks total
        {"minion_ranks", "army", 0, 1, "Призыв миньонов", "Ранг 1 даёт 3 воина, далее +1 скелет-воин за ранг (до 7).", "+1 скелет-воин к строю", 5, 1, "", 0},
        {"tank_ranks", "army", 1, 0, "Авангард: Танки", "Открывает 1, затем 2 скелетов-танков: -15% входящего урона, высокий приоритет угроз и возврат 15% урона шипами.", "+1 танк (щит -15% и 15% шипов)", 2, 2, "minion_ranks", 1},
        {"crossbow_ranks", "army", 1, 2, "Арбалетчики Плети", "Открывает от 1 до 5 арбалетчиков: пробивные болты наносят +15% урона по проклятым или замедленным врагам.", "+1 арбалетчик и пробитие проклятых", 5, 2, "minion_ranks", 1},
        {"mage_ranks", "army", 2, 1, "Скелеты-маги", "Открывает от 1 до 5 скелетов-магов: ледяные тёмные залпы замедляют врагов на 30% (1.8 с).", "+1 маг и ледяное замедление", 5, 2, "minion_ranks", 2},
        {"unholy_might", "army", 3, 0, "Нечестивая мощь", "Увеличивает силу атаки всей призванной нежити на +15% за ранг и даёт +4% шанса крита армии.", "+15% урона и +4% крита армии", 4, 4, "tank_ranks", 1},
        {"skeletal_swiftness", "army", 3, 2, "Проворство костей", "Повышает скорость бега (+12%) и скорость атаки (+10%) всех миньонов за ранг.", "+12% скорости бега, +10% ск. атаки", 3, 5, "crossbow_ranks", 1},
        {"curse_weakness", "army", 4, 0, "Проклятие немощи", "Активное заклинание (10.5 м, 5 с): враги наносят на 15%/20% меньше урона, получают на 10%/15% больше урона (+10% от армии).", "Открывает / усиливает Проклятие немощи", 2, 8, "unholy_might", 1},
        {"grave_resilience", "army", 4, 2, "Могильная стойкость", "Снижает входящий по миньонам урон на 10% за ранг, даёт +6% крита и регенерацию 2%/4%/6% ОЗ/с.", "-10% урона, +6% крита и реген ОЗ", 3, 10, "skeletal_swiftness", 1},
        {"legion", "army", 5, 1, "Легион Нежити", "+2 воина (до 18 всего), +35% урона и +15% скорости атаки армии; ближние атаки рассекают врагов в 3.4 м (40% урона).", "+2 воина, +35% урона, +15% ск. и клив", 1, 12, "mage_ranks", 3},

        // Branch 2: Тёмная магия ("magic") — 30 ranks total
        {"skull_mastery", "magic", 0, 1, "Власть синего черепа", "+16% к силе заклинаний и -1.5 маны за бросок Синего черепа за ранг.", "+16% силы магии и -1.5 маны черепа", 4, 1, "", 0},
        {"mana_well", "magic", 1, 0, "Источник Бездны", "+45 к макс. мане и +25% к скорости восстановления маны за ранг.", "+45 маны и +25% регена", 4, 1, "skull_mastery", 1},
        {"dark_crit", "magic", 1, 2, "Леденящий крит", "+6% к шансу критического удара заклинаний и посоха за ранг.", "+6% крит. удара", 5, 2, "skull_mastery", 1},
        {"bone_nova_power", "magic", 2, 1, "Мощь Костяного взрыва", "+22% к урону Костяного взрыва и +0.5 м к радиусу поражения за ранг.", "+22% урона и +0.5 м взрыва", 4, 3, "mana_well", 1},
        {"arcane_imbue", "magic", 3, 0, "Рунный посох", "Напитывает посох некроманта: +14% урона ближних ударов посохом и разрядов и +10% к магии посоха за ранг.", "+14% урона посоха за ранг", 3, 5, "bone_nova_power", 1},
        {"mana_efficiency", "magic", 3, 2, "Тёмная экономия", "Снижает затраты маны на все умения на 8% и ускоряет их перезарядку на 7% за ранг.", "-8% расхода маны, -7% перезарядки", 4, 4, "dark_crit", 2},
        {"corpse_explosion", "magic", 4, 1, "Взрыв трупа", "Активное заклинание: подрывает до 3 павших врагов в 14 м (или цель), нанося тяжёлый тёмный АоЕ-урон.", "Открывает / усиливает Взрыв трупа", 2, 8, "bone_nova_power", 2},
        {"soul_conduit", "magic", 4, 2, "Проводник душ", "Критические удары восстанавливают +8/+16/+24 маны и наносят на +12% больше критического урона за ранг.", "+8 маны с крита, +12% крит-урона", 3, 10, "mana_efficiency", 1},
        {"frost_nova_skull", "magic", 5, 1, "Леденящий череп", "Синий череп взрывается при попадании в радиусе 4.5 м (55% урона) и замедляет врагов на 3 с.", "АоЕ-взрыв черепа 4.5 м и замедление", 1, 12, "corpse_explosion", 1},

        // Branch 3: Кровь и Кость ("blood") — 30 ranks total
        {"bone_armor", "blood", 0, 1, "Костяной бастион", "+8% макс. ОЗ и +16 брони некроманту, а также +15% ОЗ всей нежити за ранг.", "+8% ОЗ, +16 брони, +15% ОЗ армии", 5, 1, "", 0},
        {"bone_shield", "blood", 1, 1, "Костяной щит", "Активное умение: снижает входящий урон на 45%/52%/60% и ускоряет бег на +18%/+22%/+26% на 6.5 с.", "Открывает / усиливает Щит", 3, 2, "bone_armor", 1},
        {"soul_harvest", "blood", 2, 0, "Жатва душ", "Каждое убийство врага восполняет +14 маны и +18 ОЗ за ранг.", "+14 маны и +18 ОЗ за убийство", 4, 3, "bone_shield", 1},
        {"heal_mastery", "blood", 2, 2, "Узы смерти", "Усиливает Тёмное лечение на +20% и сокращает его перезарядку на 0.8 с за ранг.", "+20% лечения, -0.8 с кд", 4, 3, "bone_shield", 1},
        {"death_grip", "blood", 3, 0, "Хватка смерти", "Активное заклинание (до 26 м): притягивает врага перед вами, обездвиживает на 2.5/4.0 с и направляет на него армию.", "Открывает / усиливает Хватку смерти", 2, 6, "soul_harvest", 1},
        {"crimson_fortitude", "blood", 3, 2, "Багровая стойкость", "+45 к макс. ОЗ за ранг и отражение 15%/30%/45% получаемого ближнего урона обратно в атакующего.", "+45 ОЗ, 15% шипов за ранг", 3, 6, "heal_mastery", 1},
        {"minion_vampirism", "blood", 4, 1, "Кровавый пакт", "Некромант исцеляется на 6% от урона армии, а сами миньоны вампирят 8% своего урона за ранг.", "+6% хила герою, +8% вампиризма армии", 4, 5, "bone_shield", 1},
        {"blood_frenzy", "blood", 4, 2, "Кровавое неистовство", "Активное умение (10 с): ускоряет атаки армии и посоха на 25%/35%/45% и даёт +15% вампиризма всей нежити.", "Открывает / усиливает Неистовство", 3, 10, "crimson_fortitude", 1},
        {"dark_pact", "blood", 5, 1, "Тёмный властелин", "Заклинания лечат на 20%/35% от нанесённого урона и навсегда дают +120/+220 макс. ОЗ.", "20%/35% вампиризма закл., +120/+220 ОЗ", 2, 12, "minion_vampirism", 2}
    };
    return defs;
}

const std::vector<QuestDef>& WorldData::get_quest_defs() {
    static const std::vector<QuestDef> quests = {
        {
            "q1_meadow_pest", 1, 1, 5, 1,
            "Зачистка первых рубежей",
            "На подступах к Святилищу расплодились одичавшие кролики и болотные жабы. Сдержите натиск и соберите образцы костей.",
            "Выйдите в Зону 1 (Тирисфальские холмы): уничтожьте 30 кроликов и 20 жаб (лягушек), а также соберите 10 степных клыков с павших кроликов.",
            {
                {"kill", {"bunny"}, 1, 7, 30, 1.0f, "Убить кроликов"},
                {"kill", {"frog"}, 1, 7, 20, 1.0f, "Убить жаб (лягушек)"},
                {"collect", {"bunny"}, 1, 7, 10, 0.70f, "Собрать степные клыки (с кроликов)"}
            },
            320, 65, "uncommon", 3
        },
        {
            "q2_feather_spore", 2, 2, 6, 1,
            "Перья чумы и Король грибов",
            "Хищные птицы разносят ядовитые споры от границ леса, а Король грибов подпитывает стаю. Принесите железы жаб и сокрушите главаря.",
            "В Зоне 1 уничтожьте 18 птиц, выбейте 8 ядовитых желёз из жаб и одолейте 1 Короля грибов у границы зоны.",
            {
                {"kill", {"birb"}, 1, 7, 18, 1.0f, "Убить птиц"},
                {"collect", {"frog"}, 1, 7, 8, 0.65f, "Собрать ядовитые железы (с жаб)"},
                {"kill", {"mushroom_king"}, 1, 7, 1, 1.0f, "Убить Короля грибов"}
            },
            460, 110, "rare", 5
        },
        {
            "q3_bog_thorns", 3, 6, 10, 2,
            "Колючки гиблой топи",
            "Дальше по тракту лежит Болото. Ожившие кактусы Какторо и крупные жабы заполонили тропы — соберите проклятые иглы для алхимии некроманта.",
            "Перейдите в Зону 2 (Болото, 274–748 м): убейте 25 Какторо, 20 жаб и соберите 12 проклятых игл с Какторо.",
            {
                {"kill", {"cactoro"}, 2, 7, 25, 1.0f, "Убить Какторо"},
                {"kill", {"frog"}, 2, 7, 20, 1.0f, "Убить болотных жаб (Зона 2+)"},
                {"collect", {"cactoro"}, 2, 7, 12, 0.72f, "Собрать проклятые иглы (с Какторо)"}
            },
            980, 160, "uncommon", 8
        },
        {
            "q4_swamp_ancients", 4, 7, 11, 2,
            "Тотемы тёмной заводи",
            "Племенные воины и хищные рыбы охраняют болотные омуты. Выбейте древние тотемы и ослабьте стражей топей.",
            "В Зоне 2 (Болото) победите 22 племенных воина и 18 рыб-хищников, собирая с них ритуальные болотные тотемы.",
            {
                {"kill", {"tribal"}, 2, 7, 22, 1.0f, "Убить племенных воинов (Зона 2+)"},
                {"kill", {"fish"}, 2, 7, 18, 1.0f, "Убить рыб-хищников (Зона 2+)"},
                {"collect", {"tribal", "fish"}, 2, 7, 10, 0.68f, "Собрать болотные тотемы (с воинов и рыб)"}
            },
            1480, 230, "rare", 10
        },
        {
            "q5_foothill_beasts", 5, 11, 15, 3,
            "Охота в предгорьях",
            "На террасах Предгорья хозяйничают свирепые динозавры и орочьи отряды. Добудьте трофейные клыки для усиления костяной брони.",
            "Дойдите до Зоны 3 (Предгорье, 754–1228 м): убейте 24 динозавра, 24 орка и соберите 12 клыков предгорья.",
            {
                {"kill", {"dino"}, 3, 7, 24, 1.0f, "Убить динозавров"},
                {"kill", {"orc"}, 3, 7, 24, 1.0f, "Убить орков (Зона 3+)"},
                {"collect", {"dino", "orc"}, 3, 7, 12, 0.72f, "Собрать клыки предгорья (с динозавров и орков)"}
            },
            2700, 340, "uncommon", 13
        },
        {
            "q6_monkroose_chief", 6, 12, 16, 3,
            "Клан Кровавого Топора",
            "Духи-монкрузы и вожди орков-черепов проводят обряды на горных уступах. Разгромите их элиту и заберите обереги.",
            "В Зоне 3 (Предгорье) уничтожьте 20 монкрузов, 3 орков-черепов и соберите 10 ритуальных амулетов.",
            {
                {"kill", {"monkroose"}, 3, 7, 20, 1.0f, "Убить монкрузов"},
                {"kill", {"orc_skull"}, 3, 7, 3, 1.0f, "Сразить орков-черепов"},
                {"collect", {"monkroose", "tribal"}, 3, 7, 10, 0.74f, "Собрать ритуальные амулеты"}
            },
            3800, 480, "rare", 15
        },
        {
            "q7_plateau_shadows", 7, 16, 20, 4,
            "Тени Драконьего Плато",
            "На высоком плато затаились скрытные ниндзя и тяжёлые орки-стражи. Прорвите их оборону и захватите теневые клинки.",
            "Продвиньтесь в Зону 4 (Драконье Плато, 1234–1708 м): убейте 25 ниндзя, 20 орков и соберите 12 знаков тени с ниндзя.",
            {
                {"kill", {"ninja"}, 4, 7, 25, 1.0f, "Убить ниндзя (Зона 4+)"},
                {"kill", {"orc"}, 4, 7, 20, 1.0f, "Убить орков плато (Зона 4+)"},
                {"collect", {"ninja"}, 4, 7, 12, 0.75f, "Собрать знаки тени (с ниндзя)"}
            },
            6000, 650, "rare", 18
        },
        {
            "q8_void_cores", 8, 17, 21, 4,
            "Ядра тёмного разлома",
            "Пришельцы Бездны и демоны ущелий стягивают энергию на верхние кряжи. Выбейте их силовые ядра до начала наступления.",
            "В Зоне 4 (Драконье Плато) убейте 22 пришельцев, 6 демонов вершин и соберите 10 ядер Бездны.",
            {
                {"kill", {"alien"}, 4, 7, 22, 1.0f, "Убить пришельцев (Зона 4+)"},
                {"kill", {"demon"}, 4, 7, 6, 1.0f, "Сразить демонов (Зона 4+)"},
                {"collect", {"alien", "demon"}, 4, 7, 10, 0.78f, "Собрать ядра Бездны"}
            },
            7900, 860, "epic", 20
        },
        {
            "q9_storm_yeti", 9, 21, 25, 5,
            "Морозные стражи перевалов",
            "Грозовые Хребты кишат огромными йети и отрядами разведчиков. Соберите ледяные шкуры и очистите перевал.",
            "Войдите в Зону 5 (Грозовые Хребты, 1714–2188 м): победите 25 йети, 20 пришельцев и соберите 12 морозных шкур йети.",
            {
                {"kill", {"yeti"}, 5, 7, 25, 1.0f, "Убить йети (Зона 5+)"},
                {"kill", {"alien"}, 5, 7, 20, 1.0f, "Убить горных пришельцев (Зона 5+)"},
                {"collect", {"yeti"}, 5, 7, 12, 0.78f, "Собрать морозные шкуры (с йети)"}
            },
            11500, 1100, "rare", 23
        },
        {
            "q10_ridge_demons", 10, 22, 26, 5,
            "Руны Грозовых вершин",
            "Синие демоны и владыки вершин обрушивают залпы огня с утёсов. Уничтожьте демонов и заберите их рунические сердца.",
            "В Зоне 5 (Грозовые Хребты) сразите 22 синих демонов, 8 демонов вершин и соберите 10 рун вершин.",
            {
                {"kill", {"blue_demon"}, 5, 7, 22, 1.0f, "Убить синих демонов (Зона 5+)"},
                {"kill", {"demon"}, 5, 7, 8, 1.0f, "Убить демонов вершин (Зона 5+)"},
                {"collect", {"blue_demon", "demon"}, 5, 7, 10, 0.78f, "Собрать руны Грозовых вершин"}
            },
            14800, 1400, "epic", 25
        },
        {
            "q11_ice_legion", 11, 26, 30, 6,
            "Легион Ледяных Террас",
            "На подступах к Цитадели стоят отборные синие демоны, йети и глубинные хищники. Прорубите дорогу к последнему кольцу острова.",
            "В Зоне 6 (Ледяные Террасы, 2194–2668 м): убейте 26 синих демонов, 20 йети и соберите 14 осколков вечного льда.",
            {
                {"kill", {"blue_demon"}, 6, 7, 26, 1.0f, "Убить синих демонов (Зона 6+)"},
                {"kill", {"yeti"}, 6, 7, 20, 1.0f, "Убить йети (Зона 6+)"},
                {"collect", {"blue_demon", "yeti", "fish"}, 6, 7, 14, 0.82f, "Собрать осколки вечного льда"}
            },
            19800, 1850, "epic", 28
        },
        {
            "q12_citadel_reckoning", 12, 27, 30, 7,
            "Падение Цитадели",
            "Последний завет некроманта: одолейте верховных боссов и верните Реликвии Ледяной Короны с внешнего Плато Цитадели.",
            "Отправляйтесь в Зону 7 (Плато Цитадели, 2672+ м) или сражайтесь с боссами зон: убейте 4 боссов и соберите 4 Реликвии Короны.",
            {
                {"kill", {"any_boss"}, 1, 7, 4, 1.0f, "Сразить верховных боссов"},
                {"collect", {"any_boss", "blue_demon", "yeti"}, 6, 7, 4, 0.40f, "Собрать Реликвии Короны (с боссов и элиты Зон 6–7)"}
            },
            26500, 3200, "legendary", 30
        }
    };
    return quests;
}

} // namespace necro
