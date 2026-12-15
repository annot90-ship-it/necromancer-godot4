#include "GameWorld.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstddef>
#include <cstdio>
#include <fstream>
#include <iomanip>
#include <sstream>

namespace necro {

namespace {

constexpr int BASE_BAG_SLOTS = 30;
constexpr int EXTRA_BAG_SLOTS = 8;
constexpr int MAX_PLAYER_LEVEL = 30;
constexpr float WALK_SPEED = 7.4f;
constexpr float RUN_SPEED = 11.4f;
constexpr float TURN_SPEED = 2.6f;
constexpr float JUMP_VELOCITY = 8.2f;
constexpr float GRAVITY = 28.0f;

float hash2_f(int ix, int iy) {
    uint32_t n = static_cast<uint32_t>(ix) * 374761393u + static_cast<uint32_t>(iy) * 668265263u;
    n = (n & 0x7fffffffu);
    n = ((n ^ (n >> 13)) * 1274126177u);
    n = ((n ^ (n >> 16)) & 0x7fffffffu);
    return static_cast<float>(n) / 2147483647.0f;
}

float tile_value_noise(float fx, float fy, int period) {
    auto posmod = [](int a, int m) -> int {
        int r = a % m;
        return (r < 0) ? (r + m) : r;
    };
    const int x0 = posmod(static_cast<int>(std::floor(fx)), period);
    const int y0 = posmod(static_cast<int>(std::floor(fy)), period);
    const int x1 = (x0 + 1) % period;
    const int y1 = (y0 + 1) % period;
    const float tx = fx - std::floor(fx);
    const float ty = fy - std::floor(fy);
    const float sx = tx * tx * (3.0f - 2.0f * tx);
    const float sy = ty * ty * (3.0f - 2.0f * ty);
    const float n00 = hash2_f(x0, y0);
    const float n10 = hash2_f(x1, y0);
    const float n01 = hash2_f(x0, y1);
    const float n11 = hash2_f(x1, y1);
    return lerpf(lerpf(n00, n10, sx), lerpf(n01, n11, sx), sy);
}

float wrap_deg_360(float deg) {
    float r = std::fmod(deg, 360.0f);
    if (r < 0.0f) r += 360.0f;
    if (r >= 359.999f) r = 0.0f;
    return r;
}

float effective_ground_y(float x, float z) {
    const float ty = WorldData::get_terrain_height(x, z);
    const float r2 = x * x + z * z;
    if (r2 <= SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS) {
        const float sg = WorldData::get_terrain_height(0.0f, 0.0f);
        if (r2 <= 4.55f * 4.55f) return std::max(ty, sg + 0.08f);
        return std::max(ty, sg + 0.03f);
    }
    return ty;
}

irr::core::vector3df compose_model_rotation(float facing_yaw_deg,
                                            const SkinnedModelAsset& asset,
                                            const ModelAdjustment& adj,
                                            float extra_pitch_deg = 0.0f,
                                            float extra_roll_deg = 0.0f) {
    const float rx = adj.rot_x_deg + (asset.flip_x_180 ? 180.0f : 0.0f);
    const float ry = adj.rot_y_deg;
    const float rz = adj.rot_z_deg;
    if (std::fabs(rx) < 0.01f && std::fabs(rz) < 0.01f &&
        std::fabs(extra_pitch_deg) < 0.01f && std::fabs(extra_roll_deg) < 0.01f) {
        return irr::core::vector3df(0.0f, facing_yaw_deg + ry, 0.0f);
    }
    irr::core::matrix4 m_face, m_adj;
    m_face.setRotationDegrees(irr::core::vector3df(extra_pitch_deg, facing_yaw_deg, extra_roll_deg));
    m_adj.setRotationDegrees(irr::core::vector3df(rx, ry, rz));
    return (m_face * m_adj).getRotationDegrees();
}

float model_ground_offset(const SkinnedModelAsset& asset, float scale, const ModelAdjustment& adj) {
    const float rx = adj.rot_x_deg + (asset.flip_x_180 ? 180.0f : 0.0f);
    if (std::fabs(rx) < 0.01f && std::fabs(adj.rot_z_deg) < 0.01f) {
        return -asset.min_y * scale + 0.012f;
    }
    irr::core::matrix4 rm;
    rm.setRotationDegrees(irr::core::vector3df(rx, adj.rot_y_deg, adj.rot_z_deg));
    irr::core::aabbox3df rb = asset.bounds;
    rm.transformBoxEx(rb);
    return -rb.MinEdge.Y * scale + 0.012f;
}

float move_toward_f(float cur, float target, float max_delta) {
    if (std::fabs(target - cur) <= max_delta) return target;
    return cur + ((target > cur) ? max_delta : -max_delta);
}

irr::video::ITexture* make_procedural_texture(irr::video::IVideoDriver* driver,
                                              const char* name,
                                              int tex_size,
                                              bool water_mode) {
    if (!driver) return nullptr;
    irr::video::IImage* img = driver->createImage(
        irr::video::ECF_A8R8G8B8,
        irr::core::dimension2du(static_cast<irr::u32>(tex_size), static_cast<irr::u32>(tex_size))
    );
    if (!img) return nullptr;

    irr::u32* dst = static_cast<irr::u32*>(img->lock());
    if (dst) {
        for (int py = 0; py < tex_size; ++py) {
            const float fy = static_cast<float>(py) / static_cast<float>(tex_size);
            for (int px = 0; px < tex_size; ++px) {
                const float fx = static_cast<float>(px) / static_cast<float>(tex_size);
                irr::u32 r = 255, g = 255, b = 255;
                if (water_mode) {
                    const float w1 = std::sin((fx * 6.0f + fy * 4.0f) * TAU_F) * 0.5f + 0.5f;
                    const float w2 = std::cos((fx * 5.0f - fy * 7.0f) * TAU_F) * 0.5f + 0.5f;
                    const float n_rip = tile_value_noise(fx * 12.0f, fy * 12.0f, 12);
                    const float crest = clampf(0.76f + (w1 * w2) * 0.18f + n_rip * 0.12f, 0.72f, 1.0f);
                    r = static_cast<irr::u32>(clampi(static_cast<int>(crest * 0.94f * 255.0f), 0, 255));
                    g = static_cast<irr::u32>(clampi(static_cast<int>(crest * 255.0f), 0, 255));
                    b = static_cast<irr::u32>(clampi(static_cast<int>(crest * 1.02f * 255.0f), 0, 255));
                } else {
                    const float n_macro = tile_value_noise(fx * 12.0f, fy * 12.0f, 12);
                    const float n_mid = tile_value_noise(fx * 32.0f, fy * 32.0f, 32);
                    const float n_fine = tile_value_noise(fx * 80.0f, fy * 80.0f, 80);
                    const float blade = hash2_f(px, py);
                    const float shade = clampf(0.80f + n_macro * 0.07f + n_mid * 0.08f + n_fine * 0.06f + (blade - 0.5f) * 0.07f, 0.72f, 1.08f);
                    r = static_cast<irr::u32>(clampi(static_cast<int>(shade * 255.0f), 0, 255));
                    g = static_cast<irr::u32>(clampi(static_cast<int>(shade * 1.02f * 255.0f), 0, 255));
                    b = static_cast<irr::u32>(clampi(static_cast<int>(shade * 0.98f * 255.0f), 0, 255));
                }
                dst[py * tex_size + px] = (255u << 24) | (r << 16) | (g << 8) | b;
            }
        }
        img->unlock();
    }

    const bool old_mip = driver->getTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS);
    driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, true);
    irr::video::ITexture* tex = driver->addTexture(name, img);
    driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, old_mip);
    img->drop();
    return tex;
}

float ray_sphere_t(const irr::core::line3df& ray, const irr::core::vector3df& center, float radius) {
    const irr::core::vector3df dir = ray.getVector().normalize();
    const irr::core::vector3df oc = ray.start - center;
    const float b = oc.dotProduct(dir);
    const float c = oc.getLengthSQ() - radius * radius;
    const float disc = b * b - c;
    if (disc < 0.0f) return -1.0f;
    const float t = -b - std::sqrt(disc);
    if (t >= 0.0f && t <= ray.getLength()) return t;
    return -1.0f;
}

struct SquadSlotSpec {
    std::string kind;
    float lx = 0.0f;
    float lz = 0.0f;
};

std::vector<SquadSlotSpec> build_formation_slots(const SquadCaps& caps) {
    std::vector<SquadSlotSpec> slots;
    for (int i = 0; i < caps.tank; ++i) {
        slots.push_back({"tank", (i == 0) ? -2.25f : 2.25f, 1.85f});
    }
    for (int i = 0; i < caps.minion; ++i) {
        const float side = (i % 2 == 0) ? -1.0f : 1.0f;
        const int pair_idx = i / 2;
        if (pair_idx == 0) {
            slots.push_back({"minion", side * 2.15f, -0.35f});
        } else if (pair_idx == 1) {
            slots.push_back({"minion", side * 3.15f, -1.45f});
        } else {
            const float rear = static_cast<float>(pair_idx - 2);
            slots.push_back({"minion", side * (1.25f + rear * 1.1f), -2.35f - rear * 0.45f});
        }
    }
    for (int i = 0; i < caps.crossbow; ++i) {
        const float spread = (caps.crossbow == 1) ? 0.0f : (static_cast<float>(i) - static_cast<float>(caps.crossbow - 1) * 0.5f);
        slots.push_back({"crossbow", spread * 1.5f, -3.2f - std::fabs(spread) * 0.25f});
    }
    for (int i = 0; i < caps.mage; ++i) {
        const float spread = (caps.mage == 1) ? 0.0f : (static_cast<float>(i) - static_cast<float>(caps.mage - 1) * 0.5f);
        slots.push_back({"mage", spread * 1.55f, -4.75f - std::fabs(spread) * 0.25f});
    }
    return slots;
}

irr::core::vector2df find_dry_spawn_xz(float x, float z, float min_r, float max_r) {
    if (WorldData::get_water_level_at(x, z) < -500.0f) {
        return irr::core::vector2df(x, z);
    }
    const float base_r = clampf(std::sqrt(x * x + z * z), min_r + 3.0f, max_r - 3.0f);
    const float base_a = std::atan2(z, x);
    for (int step = 1; step <= 12; ++step) {
        const float try_a = base_a + static_cast<float>(step) * 0.26f;
        const float try_r = clampf(base_r + ((step % 2 == 0) ? 28.0f : -28.0f), min_r + 3.0f, max_r - 3.0f);
        const float tx = std::cos(try_a) * try_r;
        const float tz = std::sin(try_a) * try_r;
        if (WorldData::get_water_level_at(tx, tz) < -500.0f) {
            return irr::core::vector2df(tx, tz);
        }
    }
    return irr::core::vector2df(x, z);
}

int compute_mob_level_for_zone(const ZoneSpec& spec, const std::string& tier_id, float radial_t) {
    const int min_lvl = spec.min_mob_level;
    const int max_lvl = spec.max_mob_level;
    if (tier_id == "miniboss") return max_lvl;
    const int span_lvl = std::max(1, max_lvl - min_lvl);
    int base_lvl = min_lvl + static_cast<int>(std::lround(clampf(radial_t, 0.0f, 1.0f) * static_cast<float>(span_lvl - 1)));
    if (tier_id == "heavy" || tier_id == "elite") base_lvl += 1;
    return clampi(base_lvl, min_lvl, max_lvl);
}

} // namespace

GameWorld::GameWorld(irr::IrrlichtDevice* device, AudioSystem* audio)
    : m_device(device),
      m_driver(device ? device->getVideoDriver() : nullptr),
      m_smgr(device ? device->getSceneManager() : nullptr),
      m_loader(device),
      m_audio(audio) {
    for (const auto& td : WorldData::get_talent_defs()) {
        m_talent_ranks[td.id] = 0;
    }
    for (auto& b : m_bag_slots) b.valid = false;
}

GameWorld::~GameWorld() {
    if (m_rtt_smgr) {
        m_rtt_smgr->drop();
        m_rtt_smgr = nullptr;
    }
    if (m_portrait_smgr) {
        m_portrait_smgr->drop();
        m_portrait_smgr = nullptr;
    }
    m_fishing_line_buf = nullptr;
}

int64_t GameWorld::cell_key(float x, float z, float cell_size) {
    const int32_t cx = static_cast<int32_t>(std::floor(x / cell_size));
    const int32_t cz = static_cast<int32_t>(std::floor(z / cell_size));
    return (static_cast<int64_t>(cx) << 32) | static_cast<uint32_t>(cz);
}

void GameWorld::init() {
    {
        std::ifstream admin_settings("admin_settings.ini");
        int saved_multiplier = 1;
        if (admin_settings >> saved_multiplier) m_xp_multiplier = clampi(saved_multiplier, 1, 100);
        std::string key; float value = 1.0f;
        while (admin_settings >> key >> value) {
            const float v = clampf(value, 0.25f, 3.0f);
            if (key == "ability_damage") m_admin_ability_damage = v;
            else if (key == "enemy_damage") m_admin_enemy_damage = v;
            else if (key == "enemy_hp") m_admin_enemy_hp = v;
            else if (key == "player_hp") m_admin_player_hp = v;
            else if (key == "minion_hp") m_admin_minion_hp = v;
            else if (key == "minion_damage") m_admin_minion_damage = v;
        }
    }
    {
        std::ifstream settings("model_settings.ini");
        std::string line;
        while (std::getline(settings, line)) {
            std::istringstream iss(line);
            std::string id;
            float scale = 1.0f, offset = 0.0f, rx = 0.0f, ry = 0.0f, rz = 0.0f;
            if (iss >> id >> scale >> offset) {
                iss >> rx >> ry >> rz;
                m_model_adjustments[id] = {
                    clampf(scale, 0.35f, 3.0f),
                    clampf(offset, -2.0f, 2.0f),
                    wrap_deg_360(rx),
                    wrap_deg_360(ry),
                    wrap_deg_360(rz)
                };
            }
        }
    }
    m_equipped_gear = LootSystem::create_default_equipped();
    sync_inventory_size();
    m_merchant_stock = LootSystem::generate_merchant_stock(m_player_level);

    create_environment_and_lights();
    create_terrain_mesh();
    create_ocean_and_lakes();
    create_sanctuary();
    create_zone_boundary_rings();
    create_ancient_ruins();
    populate_nature();
    create_player();
    setup_paperdoll_preview();

    apply_player_stats(true);
    summon_unit_type("minion", false);
    spawn_all_zone_encounters();
    update_enemies_and_culling(0.0f);
    {
        std::vector<std::pair<std::string, std::string>> saved_paths;
        std::ifstream path_file("model_paths.ini");
        std::string id, path;
        while (path_file >> id >> std::quoted(path)) {
            m_model_paths[id] = path;
            saved_paths.emplace_back(id, path);
        }
        for (const auto& entry : saved_paths) replace_model_file(entry.first, entry.second);
    }
    refresh_minimap_blips();
}

void GameWorld::create_environment_and_lights() {
    if (!m_smgr || !m_driver) return;

    m_smgr->setAmbientLight(irr::video::SColorf(0.56f, 0.64f, 0.72f, 1.0f));
    m_driver->setFog(
        irr::video::SColor(255, 86, 112, 132),
        irr::video::EFT_FOG_LINEAR,
        30.0f,
        m_render_distance,
        0.015f,
        false,
        false
    );

    m_sun_light = m_smgr->addLightSceneNode(
        nullptr,
        irr::core::vector3df(0.0f, 100.0f, 0.0f),
        irr::video::SColorf(0.92f, 0.91f, 0.86f, 1.0f),
        1000.0f
    );
    if (m_sun_light) {
        irr::video::SLight& ld = m_sun_light->getLightData();
        ld.Type = irr::video::ELT_DIRECTIONAL;
        ld.AmbientColor = irr::video::SColorf(0.18f, 0.20f, 0.24f, 1.0f);
        ld.DiffuseColor = irr::video::SColorf(0.92f, 0.91f, 0.86f, 1.0f);
        ld.SpecularColor = irr::video::SColorf(0.08f, 0.08f, 0.08f, 1.0f);
        m_sun_light->setRotation(irr::core::vector3df(44.0f, 32.0f, 0.0f));
    }
}

void GameWorld::create_terrain_mesh() {
    if (!m_smgr || !m_driver) return;
    m_detail_tex = make_procedural_texture(m_driver, "terrain_detail", 256, false);

    const auto& radii = WorldData::get_terrain_ring_radii();
    const int segs = TERRAIN_SEGMENTS;
    const int ring_count = static_cast<int>(radii.size());
    const int stride = segs + 1;

    auto* buf = new irr::scene::SMeshBuffer();
    buf->Vertices.reallocate(static_cast<irr::u32>(ring_count * stride));

    const float ao_step = 4.5f;
    for (int ri = 0; ri < ring_count; ++ri) {
        const float r = radii[static_cast<size_t>(ri)];
        for (int si = 0; si < stride; ++si) {
            const float angle = (static_cast<float>(si % segs) / static_cast<float>(segs)) * TAU_F;
            const float x = std::cos(angle) * r;
            const float z = std::sin(angle) * r;
            const float y = WorldData::get_height_at(x, z);
            const irr::core::vector3df nrm = WorldData::get_terrain_normal_at(x, z);
            const float slope_steep = clampf(1.0f - nrm.Y, 0.0f, 1.0f);

            const float avg_nb = (
                WorldData::get_height_at(x + ao_step, z) +
                WorldData::get_height_at(x - ao_step, z) +
                WorldData::get_height_at(x, z + ao_step) +
                WorldData::get_height_at(x, z - ao_step)
            ) * 0.25f;
            const float concavity = clampf((avg_nb - y) * 0.16f, -0.05f, 0.34f);
            const float ao_mult = clampf(1.0f - concavity - slope_steep * 0.18f, 0.60f, 1.04f);

            const irr::video::SColor bc = WorldData::get_biome_color(r, x, z, y, slope_steep);
            const irr::video::SColor lit(
                255,
                static_cast<irr::u32>(clampi(static_cast<int>(bc.getRed() * ao_mult), 0, 255)),
                static_cast<irr::u32>(clampi(static_cast<int>(bc.getGreen() * ao_mult), 0, 255)),
                static_cast<irr::u32>(clampi(static_cast<int>(bc.getBlue() * ao_mult), 0, 255))
            );
            buf->Vertices.push_back(irr::video::S3DVertex(
                irr::core::vector3df(x, y, z),
                nrm,
                lit,
                irr::core::vector2df(x * 0.006f * 88.0f, z * 0.006f * 88.0f)
            ));
        }
    }

    for (int ri = 0; ri < ring_count - 1; ++ri) {
        for (int si = 0; si < segs; ++si) {
            const irr::u16 a = static_cast<irr::u16>(ri * stride + si);
            const irr::u16 b = static_cast<irr::u16>((ri + 1) * stride + si);
            const irr::u16 c = static_cast<irr::u16>((ri + 1) * stride + (si + 1));
            const irr::u16 d = static_cast<irr::u16>(ri * stride + (si + 1));

            // Left-handed clockwise winding from above (+Y normal)
            if (ri > 0) {
                buf->Indices.push_back(a);
                buf->Indices.push_back(d);
                buf->Indices.push_back(b);
            }
            buf->Indices.push_back(b);
            buf->Indices.push_back(d);
            buf->Indices.push_back(c);
        }
    }

    buf->recalculateBoundingBox();
    buf->Material.Lighting = true;
    buf->Material.GouraudShading = true;
    buf->Material.NormalizeNormals = true;
    buf->Material.BackfaceCulling = false;
    buf->Material.FogEnable = true;
    buf->Material.Shininess = 0.0f;
    buf->Material.SpecularColor = irr::video::SColor(255, 8, 8, 8);
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    buf->Material.setTexture(0, m_detail_tex);
    buf->Material.TextureLayer[0].BilinearFilter = true;
    buf->Material.TextureLayer[0].TrilinearFilter = true;
    buf->Material.TextureLayer[0].AnisotropicFilter = 4;

    auto* mesh = new irr::scene::SMesh();
    mesh->addMeshBuffer(buf);
    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    buf->drop();

    irr::scene::IMeshSceneNode* terrain_node = m_smgr->addMeshSceneNode(mesh);
    mesh->drop();
    if (terrain_node) {
        terrain_node->setAutomaticCulling(irr::scene::EAC_OFF);
    }
}

void GameWorld::create_ocean_and_lakes() {
    if (!m_smgr || !m_driver) return;
    m_water_tex = make_procedural_texture(m_driver, "water_ripple", 256, true);

    // Ocean ring disc
    {
        auto* obuf = new irr::scene::SMeshBuffer();
        const int segs = 96;
        const float r = 4000.0f;
        const irr::video::SColor oc(215, 23, 112, 158);
        obuf->Vertices.push_back(irr::video::S3DVertex(0, 0, 0, 0, 1, 0, oc, 0, 0));
        for (int i = 0; i <= segs; ++i) {
            const float a = (static_cast<float>(i % segs) / static_cast<float>(segs)) * TAU_F;
            const float px = std::cos(a) * r;
            const float pz = std::sin(a) * r;
            obuf->Vertices.push_back(irr::video::S3DVertex(px, 0, pz, 0, 1, 0, oc, px * 0.015f, pz * 0.015f));
        }
        for (int i = 0; i < segs; ++i) {
            obuf->Indices.push_back(0);
            obuf->Indices.push_back(static_cast<irr::u16>(i + 2));
            obuf->Indices.push_back(static_cast<irr::u16>(i + 1));
        }
        obuf->recalculateBoundingBox();
        obuf->Material.Lighting = true;
        obuf->Material.FogEnable = true;
        obuf->Material.BackfaceCulling = false;
        obuf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        obuf->Material.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
        obuf->Material.setTexture(0, m_water_tex);

        auto* omesh = new irr::scene::SMesh();
        omesh->addMeshBuffer(obuf);
        omesh->recalculateBoundingBox();
        omesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
        obuf->drop();

        irr::scene::IMeshSceneNode* onode = m_smgr->addMeshSceneNode(omesh);
        omesh->drop();
        if (onode) {
            onode->setPosition(irr::core::vector3df(0.0f, -0.35f, 0.0f));
            onode->setAutomaticCulling(irr::scene::EAC_OFF);
            m_water_nodes.push_back(onode);
        }
    }

    // 8 organic lakes
    const auto& lakes = WorldData::get_lakes();
    for (const auto& lk : lakes) {
        auto* lbuf = new irr::scene::SMeshBuffer();
        const int segs = 64;
        const int rings = 8;
        const float max_d = 1.03f;
        const float cs = std::cos(lk.rot);
        const float sn = std::sin(lk.rot);
        const irr::video::SColor wcol = lk.swamp
            ? irr::video::SColor(194, 36, 117, 92)
            : irr::video::SColor(188, 28, 153, 184);

        const int stride = segs + 1;
        for (int r_idx = 0; r_idx <= rings; ++r_idx) {
            const float d_norm = (static_cast<float>(r_idx) / static_cast<float>(rings)) * max_d;
            for (int s_idx = 0; s_idx < stride; ++s_idx) {
                const float ang = (static_cast<float>(s_idx % segs) / static_cast<float>(segs)) * TAU_F;
                const float wobble = 1.0f + std::sin(ang * 3.0f + lk.rot * 2.0f) * 0.08f + std::cos(ang * 5.0f - lk.rot) * 0.04f;
                const float r_eff = d_norm * wobble;
                const float lx = std::cos(ang) * r_eff * lk.rx;
                const float lz = std::sin(ang) * r_eff * lk.rz;
                const float dx = lx * cs - lz * sn;
                const float dz = lx * sn + lz * cs;
                lbuf->Vertices.push_back(irr::video::S3DVertex(
                    dx, 0.0f, dz, 0, 1, 0, wcol, dx * 0.045f, dz * 0.045f
                ));
            }
        }
        for (int r_idx = 0; r_idx < rings; ++r_idx) {
            for (int s_idx = 0; s_idx < segs; ++s_idx) {
                const irr::u16 a = static_cast<irr::u16>(r_idx * stride + s_idx);
                const irr::u16 b = static_cast<irr::u16>((r_idx + 1) * stride + s_idx);
                const irr::u16 c = static_cast<irr::u16>((r_idx + 1) * stride + s_idx + 1);
                const irr::u16 d = static_cast<irr::u16>(r_idx * stride + s_idx + 1);
                if (r_idx > 0) {
                    lbuf->Indices.push_back(a);
                    lbuf->Indices.push_back(d);
                    lbuf->Indices.push_back(b);
                }
                lbuf->Indices.push_back(b);
                lbuf->Indices.push_back(d);
                lbuf->Indices.push_back(c);
            }
        }

        lbuf->recalculateBoundingBox();
        lbuf->Material.Lighting = true;
        lbuf->Material.FogEnable = true;
        lbuf->Material.BackfaceCulling = false;
        lbuf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        lbuf->Material.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
        lbuf->Material.setTexture(0, m_water_tex);

        auto* lmesh = new irr::scene::SMesh();
        lmesh->addMeshBuffer(lbuf);
        lmesh->recalculateBoundingBox();
        lmesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
        lbuf->drop();

        irr::scene::IMeshSceneNode* lnode = m_smgr->addMeshSceneNode(lmesh);
        lmesh->drop();
        if (lnode) {
            lnode->setPosition(irr::core::vector3df(lk.cx, lk.water_y, lk.cz));
            m_water_nodes.push_back(lnode);
        }
    }
}

void GameWorld::create_sanctuary() {
    if (!m_smgr) return;

    const float sanctuary_ground = WorldData::get_terrain_height(0.0f, 0.0f);
    // Stone floor platform: cleanly elevated above terrain to eliminate Z-fighting.
    {
        irr::scene::IMesh* fm = create_cylinder_mesh(SAFE_ZONE_RADIUS, SAFE_ZONE_RADIUS, 0.08f, 48, color_f(0.32f, 0.38f, 0.46f), false);
        if (m_detail_tex) fm->getMeshBuffer(0)->getMaterial().setTexture(0, m_detail_tex);
        auto* fn = m_smgr->addMeshSceneNode(fm);
        fm->drop();
        if (fn) fn->setPosition(irr::core::vector3df(0.0f, sanctuary_ground - 0.01f, 0.0f)); // top at +0.03f
    }

    // Safe perimeter glowing cyan ring
    {
        irr::scene::IMesh* rm = create_torus_mesh(SAFE_ZONE_RADIUS - 0.25f, SAFE_ZONE_RADIUS, 64, 6, color_f(0.18f, 0.83f, 0.75f, 0.82f), true);
        auto* rn = m_smgr->addMeshSceneNode(rm);
        rm->drop();
        if (rn) {
            rn->setPosition(irr::core::vector3df(0.0f, sanctuary_ground + 0.085f, 0.0f));
            rn->setScale(irr::core::vector3df(1.0f, 0.16f, 1.0f));
        }
    }

    // Central Dais + ring (separated vertically from stone platform)
    {
        irr::scene::IMesh* dm = create_cylinder_mesh(4.4f, 4.9f, 0.08f, 28, color_f(0.58f, 0.64f, 0.72f), false);
        auto* dn = m_smgr->addMeshSceneNode(dm);
        dm->drop();
        if (dn) dn->setPosition(irr::core::vector3df(0.0f, sanctuary_ground + 0.04f, 0.0f)); // top at +0.08f

        irr::scene::IMesh* drm = create_torus_mesh(4.25f, 4.45f, 36, 6, color_f(0.18f, 0.83f, 0.75f, 0.86f), true);
        m_dais_ring = m_smgr->addMeshSceneNode(drm);
        drm->drop();
        if (m_dais_ring) {
            m_dais_ring->setPosition(irr::core::vector3df(0.0f, sanctuary_ground + 0.115f, 0.0f));
            m_dais_ring->setScale(irr::core::vector3df(1.0f, 0.22f, 1.0f));
        }
    }

    // 8 Sanctuary Pillars
    irr::scene::IMesh* cap_m = create_box_mesh(irr::core::vector3df(1.2f, 0.36f, 1.2f), color_f(0.58f, 0.64f, 0.72f), false);
    irr::scene::IMesh* shaft_m = create_cylinder_mesh(0.40f, 0.48f, 3.4f, 16, color_f(0.58f, 0.64f, 0.72f), false);
    irr::scene::IMesh* bowl_m = create_cylinder_mesh(0.44f, 0.24f, 0.36f, 14, color_f(0.85f, 0.61f, 0.26f), false);
    irr::scene::IMesh* ember_m = create_sphere_mesh(0.26f, 10, color_f(0.22f, 0.78f, 0.96f), true);

    const float pillar_r = SAFE_ZONE_RADIUS - 0.8f;
    for (int i = 0; i < 8; ++i) {
        const float angle = (static_cast<float>(i) / 8.0f) * TAU_F + PI_F / 8.0f;
        const float px = std::cos(angle) * pillar_r;
        const float pz = std::sin(angle) * pillar_r;
        irr::scene::ISceneNode* pil = m_smgr->addEmptySceneNode();
        pil->setPosition(irr::core::vector3df(px, sanctuary_ground, pz));
        pil->setRotation(irr::core::vector3df(0.0f, -angle * (180.0f / PI_F), 0.0f));

        if (auto* b = m_smgr->addMeshSceneNode(cap_m, pil)) b->setPosition(irr::core::vector3df(0, 0.18f, 0));
        if (auto* s = m_smgr->addMeshSceneNode(shaft_m, pil)) s->setPosition(irr::core::vector3df(0, 2.06f, 0));
        if (auto* c = m_smgr->addMeshSceneNode(cap_m, pil)) c->setPosition(irr::core::vector3df(0, 3.94f, 0));
        if (auto* bw = m_smgr->addMeshSceneNode(bowl_m, pil)) bw->setPosition(irr::core::vector3df(0, 4.30f, 0));
        if (auto* em = m_smgr->addMeshSceneNode(ember_m, pil)) em->setPosition(irr::core::vector3df(0, 4.56f, 0));

        const uint32_t cid = static_cast<uint32_t>(m_colliders.size());
        m_colliders.push_back({px, pz, 0.75f});
        m_collider_grid[cell_key(px, pz, 16.0f)].push_back(cid);
    }
    cap_m->drop();
    shaft_m->drop();
    bowl_m->drop();
    ember_m->drop();

    // Quartermaster Morgain NPC
    m_minion_assets["mage"] = m_loader.load_skinned_gltf("assets/models/Skeleton_Mage_GameReady.glb", ModelLoader::skeleton_clips());
    m_merchant_pos.Y = effective_ground_y(m_merchant_pos.X, m_merchant_pos.Z);
    if (m_minion_assets["mage"].valid) {
        m_merchant_node = m_smgr->addAnimatedMeshSceneNode(m_minion_assets["mage"].mesh);
        if (m_merchant_node) {
            const float yaw_deg = std::atan2(-m_merchant_pos.X, -m_merchant_pos.Z) * (180.0f / PI_F) + 180.0f;
            const ModelAdjustment madj = get_model_adjustment("skeleton_mage");
            const float sc = (1.38f / std::max(0.1f, m_minion_assets["mage"].height)) * madj.scale;
            const float gy = model_ground_offset(m_minion_assets["mage"], sc, madj) + madj.ground_offset;
            m_merchant_node->setPosition(irr::core::vector3df(m_merchant_pos.X, m_merchant_pos.Y + gy, m_merchant_pos.Z));
            m_merchant_node->setRotation(compose_model_rotation(yaw_deg, m_minion_assets["mage"], madj));
            m_merchant_node->setScale(irr::core::vector3df(sc, sc, sc));
            auto it_clip = m_minion_assets["mage"].clips.find("idle");
            if (it_clip != m_minion_assets["mage"].clips.end()) {
                const irr::f32 f = it_clip->second.start_frame;
                m_merchant_node->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_merchant_node->setAnimationSpeed(0.0f);
                m_merchant_node->setLoopMode(false);
                m_merchant_node->setCurrentFrame(f);
            }
        }
    }
    irr::scene::IMesh* mring = create_torus_mesh(0.72f, 0.84f, 16, 5, color_f(0.98f, 0.78f, 0.22f, 0.88f), true);
    if (auto* mrn = m_smgr->addMeshSceneNode(mring)) {
        mrn->setPosition(irr::core::vector3df(m_merchant_pos.X, m_merchant_pos.Y + 0.055f, m_merchant_pos.Z));
        mrn->setScale(irr::core::vector3df(1.0f, 0.18f, 1.0f));
    }
    mring->drop();

    // Quest Giver NPC ("quest_npc") next to Morgain inside Sanctuary
    m_quest_npc_asset = m_loader.load_skinned_gltf("assets/models/monsters/Monkroose.gltf", ModelLoader::monster_clips());
    m_quest_npc_pos.Y = effective_ground_y(m_quest_npc_pos.X, m_quest_npc_pos.Z);
    if (m_quest_npc_asset.valid) {
        m_quest_npc_node = m_smgr->addAnimatedMeshSceneNode(m_quest_npc_asset.mesh);
        if (m_quest_npc_node) {
            const float yaw_deg = std::atan2(-m_quest_npc_pos.X, -m_quest_npc_pos.Z) * (180.0f / PI_F) + 180.0f;
            const ModelAdjustment qadj = get_model_adjustment("quest_npc");
            const float sc = (1.92f / std::max(0.1f, m_quest_npc_asset.height)) * qadj.scale;
            const float gy = model_ground_offset(m_quest_npc_asset, sc, qadj) + qadj.ground_offset;
            m_quest_npc_node->setPosition(irr::core::vector3df(m_quest_npc_pos.X, m_quest_npc_pos.Y + gy, m_quest_npc_pos.Z));
            m_quest_npc_node->setRotation(compose_model_rotation(yaw_deg, m_quest_npc_asset, qadj));
            m_quest_npc_node->setScale(irr::core::vector3df(sc, sc, sc));
            auto it_clip = m_quest_npc_asset.clips.find("idle");
            if (it_clip != m_quest_npc_asset.clips.end()) {
                const irr::f32 f = it_clip->second.start_frame;
                m_quest_npc_node->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_quest_npc_node->setAnimationSpeed(0.0f);
                m_quest_npc_node->setLoopMode(false);
                m_quest_npc_node->setCurrentFrame(f);
            }
        }
    }
    irr::scene::IMesh* qring = create_torus_mesh(0.72f, 0.84f, 16, 5, color_f(0.24f, 0.92f, 0.86f, 0.88f), true);
    if (auto* qrn = m_smgr->addMeshSceneNode(qring)) {
        qrn->setPosition(irr::core::vector3df(m_quest_npc_pos.X, m_quest_npc_pos.Y + 0.055f, m_quest_npc_pos.Z));
        qrn->setScale(irr::core::vector3df(1.0f, 0.18f, 1.0f));
    }
    qring->drop();

    // Old Angler Trainer NPC ("angler_npc") inside Sanctuary: stands strictly upright on stone floor
    m_angler_npc_asset = m_loader.load_skinned_gltf("assets/models/monsters/Tribal.gltf", ModelLoader::monster_clips());
    m_angler_npc_pos.Y = effective_ground_y(m_angler_npc_pos.X, m_angler_npc_pos.Z);
    if (m_angler_npc_asset.valid) {
        m_angler_npc_node = m_smgr->addAnimatedMeshSceneNode(m_angler_npc_asset.mesh);
        if (m_angler_npc_node) {
            const float yaw_deg = std::atan2(-m_angler_npc_pos.X, -m_angler_npc_pos.Z) * (180.0f / PI_F) + 180.0f;
            const ModelAdjustment aadj = get_model_adjustment("angler_npc");
            const float sc = (1.86f / std::max(0.1f, m_angler_npc_asset.height)) * aadj.scale;
            const float gy = model_ground_offset(m_angler_npc_asset, sc, aadj) + aadj.ground_offset;
            m_angler_npc_node->setPosition(irr::core::vector3df(m_angler_npc_pos.X, m_angler_npc_pos.Y + gy, m_angler_npc_pos.Z));
            m_angler_npc_node->setRotation(compose_model_rotation(yaw_deg, m_angler_npc_asset, aadj));
            m_angler_npc_node->setScale(irr::core::vector3df(sc, sc, sc));
            auto it_clip = m_angler_npc_asset.clips.find("idle");
            if (it_clip != m_angler_npc_asset.clips.end()) {
                const irr::f32 f = it_clip->second.start_frame;
                m_angler_npc_node->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_angler_npc_node->setAnimationSpeed(0.0f);
                m_angler_npc_node->setLoopMode(false);
                m_angler_npc_node->setCurrentFrame(f);
            }
        }
    }
    irr::scene::IMesh* aring = create_torus_mesh(0.72f, 0.84f, 16, 5, color_f(0.20f, 0.68f, 0.96f, 0.88f), true);
    if (auto* arn = m_smgr->addMeshSceneNode(aring)) {
        arn->setPosition(irr::core::vector3df(m_angler_npc_pos.X, m_angler_npc_pos.Y + 0.055f, m_angler_npc_pos.Z));
        arn->setScale(irr::core::vector3df(1.0f, 0.18f, 1.0f));
    }
    aring->drop();
}

void GameWorld::create_zone_boundary_rings() {
    if (!m_smgr) return;
    auto add_ring = [&](float radius, irr::video::SColor col) {
        const int segs = 128;
        auto* buf = new irr::scene::SMeshBuffer();
        const float half_w = 0.24f;
        irr::video::SColor c = col;
        c.setAlpha(150);
        for (int i = 0; i <= segs; ++i) {
            const float a = (static_cast<float>(i % segs) / static_cast<float>(segs)) * TAU_F;
            const float cs = std::cos(a);
            const float sn = std::sin(a);
            const float x0 = cs * (radius - half_w);
            const float z0 = sn * (radius - half_w);
            const float x1 = cs * (radius + half_w);
            const float z1 = sn * (radius + half_w);
            const float y0 = WorldData::get_terrain_height(x0, z0) + 0.25f;
            const float y1 = WorldData::get_terrain_height(x1, z1) + 0.25f;
            buf->Vertices.push_back(irr::video::S3DVertex(x0, y0, z0, 0, 1, 0, c, 0, 0));
            buf->Vertices.push_back(irr::video::S3DVertex(x1, y1, z1, 0, 1, 0, c, 1, 0));
        }
        for (int i = 0; i < segs; ++i) {
            const irr::u16 i0 = static_cast<irr::u16>(i * 2);
            const irr::u16 i1 = static_cast<irr::u16>(i * 2 + 1);
            const irr::u16 i2 = static_cast<irr::u16>(i * 2 + 2);
            const irr::u16 i3 = static_cast<irr::u16>(i * 2 + 3);
            buf->Indices.push_back(i0); buf->Indices.push_back(i1); buf->Indices.push_back(i2);
            buf->Indices.push_back(i1); buf->Indices.push_back(i3); buf->Indices.push_back(i2);
        }
        buf->recalculateBoundingBox();
        buf->Material.Lighting = false;
        buf->Material.FogEnable = true;
        buf->Material.BackfaceCulling = false;
        buf->Material.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;

        auto* mesh = new irr::scene::SMesh();
        mesh->addMeshBuffer(buf);
        mesh->recalculateBoundingBox();
        mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
        buf->drop();
        auto* n = m_smgr->addMeshSceneNode(mesh);
        mesh->drop();
        if (n) n->setAutomaticCulling(irr::scene::EAC_OFF);
    };

    for (const auto& sp : WorldData::get_zone_specs()) {
        add_ring(sp.max_radius, sp.accent);
    }
    add_ring(BOSS_ZONE_MIN_RADIUS, color_f(0.96f, 0.62f, 0.04f));
}

void GameWorld::create_ancient_ruins() {
    if (!m_smgr) return;

    auto append_box = [](irr::scene::SMeshBuffer* buf, const irr::core::matrix4& xf, const irr::core::vector3df& half_sz, irr::video::SColor col) {
        static const irr::core::vector3df kNorms[6] = {
            {0,0,-1}, {0,0,1}, {-1,0,0}, {1,0,0}, {0,1,0}, {0,-1,0}
        };
        static const irr::core::vector3df kFaces[6][4] = {
            {{-1,-1,-1}, {-1, 1,-1}, { 1, 1,-1}, { 1,-1,-1}},
            {{ 1,-1, 1}, { 1, 1, 1}, {-1, 1, 1}, {-1,-1, 1}},
            {{-1,-1, 1}, {-1, 1, 1}, {-1, 1,-1}, {-1,-1,-1}},
            {{ 1,-1,-1}, { 1, 1,-1}, { 1, 1, 1}, { 1,-1, 1}},
            {{-1, 1,-1}, {-1, 1, 1}, { 1, 1, 1}, { 1, 1,-1}},
            {{-1,-1, 1}, {-1,-1,-1}, { 1,-1,-1}, { 1,-1, 1}}
        };
        irr::core::matrix4 rot_only = xf;
        rot_only.setTranslation(irr::core::vector3df(0, 0, 0));

        for (int f = 0; f < 6; ++f) {
            const irr::u16 base_v = static_cast<irr::u16>(buf->Vertices.size());
            irr::core::vector3df wn = kNorms[f];
            rot_only.transformVect(wn);
            wn.normalize();
            for (int v = 0; v < 4; ++v) {
                irr::core::vector3df lp(kFaces[f][v].X * half_sz.X, kFaces[f][v].Y * half_sz.Y, kFaces[f][v].Z * half_sz.Z);
                xf.transformVect(lp);
                buf->Vertices.push_back(irr::video::S3DVertex(lp, wn, col, irr::core::vector2df(0, 0)));
            }
            buf->Indices.push_back(base_v + 0); buf->Indices.push_back(base_v + 1); buf->Indices.push_back(base_v + 2);
            buf->Indices.push_back(base_v + 0); buf->Indices.push_back(base_v + 2); buf->Indices.push_back(base_v + 3);
        }
    };

    auto* dark_buf = new irr::scene::SMeshBuffer();
    auto* stone_buf = new irr::scene::SMeshBuffer();
    auto* rune_buf = new irr::scene::SMeshBuffer();

    const irr::video::SColor dark_col = color_f(0.24f, 0.27f, 0.34f);
    const irr::video::SColor stone_col = color_f(0.36f, 0.38f, 0.44f);
    const irr::video::SColor rune_col = color_f(0.22f, 0.78f, 0.96f);

    const int count = 84;
    for (int i = 0; i < count; ++i) {
        const int zone_band = i % 3;
        const float r = (zone_band == 0)
            ? (295.0f + static_cast<float>((i * 37) % 425))
            : ((zone_band == 1) ? (1260.0f + static_cast<float>((i * 41) % 415)) : (1750.0f + static_cast<float>((i * 31) % 400)));
        const float a = (static_cast<float>(i) / static_cast<float>(count)) * TAU_F + static_cast<float>(i % 5) * 0.21f;
        const float sx = std::cos(a) * r;
        const float sz = std::sin(a) * r;
        const float sy = WorldData::get_terrain_height(sx, sz);
        const float sc = 0.85f + static_cast<float>(i % 4) * 0.22f;
        const float rot_deg = (a * 1.7f + static_cast<float>(i) * 0.45f) * (180.0f / PI_F);

        irr::core::matrix4 base_xf;
        base_xf.setRotationDegrees(irr::core::vector3df(0.0f, rot_deg, 0.0f));
        base_xf.setScale(irr::core::vector3df(sc, sc, sc));

        auto xf_at = [&](float y_off) {
            irr::core::matrix4 m = base_xf;
            m.setTranslation(irr::core::vector3df(sx, sy + y_off * sc, sz));
            return m;
        };

        append_box(dark_buf, xf_at(0.30f), irr::core::vector3df(1.3f, 0.375f, 1.3f), dark_col);
        append_box(dark_buf, xf_at(4.45f), irr::core::vector3df(0.75f, 0.225f, 0.75f), dark_col);

        irr::core::matrix4 pil_xf;
        pil_xf.setRotationDegrees(irr::core::vector3df((i % 3 == 0) ? 4.6f : 0.0f, rot_deg, 0.0f));
        pil_xf.setScale(irr::core::vector3df(sc, sc * ((i % 4 == 0) ? 0.78f : 1.0f), sc));
        pil_xf.setTranslation(irr::core::vector3df(sx, sy + 2.4f * sc, sz));
        append_box(stone_buf, pil_xf, irr::core::vector3df(0.55f, 2.2f, 0.55f), stone_col);

        append_box(rune_buf, xf_at(2.6f), irr::core::vector3df(0.61f, 0.14f, 0.61f), rune_col);

        const uint32_t cid = static_cast<uint32_t>(m_colliders.size());
        m_colliders.push_back({sx, sz, 1.1f * sc});
        m_collider_grid[cell_key(sx, sz, 16.0f)].push_back(cid);
    }

    auto finalize_ruin_buf = [&](irr::scene::SMeshBuffer* b, bool unlit) {
        b->recalculateBoundingBox();
        b->Material.Lighting = !unlit;
        b->Material.FogEnable = true;
        b->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        b->Material.Shininess = 0.0f;
        b->Material.SpecularColor = irr::video::SColor(255, 8, 8, 8);
    };
    finalize_ruin_buf(dark_buf, false);
    finalize_ruin_buf(stone_buf, false);
    finalize_ruin_buf(rune_buf, true);

    auto* ruin_mesh = new irr::scene::SMesh();
    ruin_mesh->addMeshBuffer(dark_buf);
    ruin_mesh->addMeshBuffer(stone_buf);
    ruin_mesh->addMeshBuffer(rune_buf);
    ruin_mesh->recalculateBoundingBox();
    ruin_mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    dark_buf->drop();
    stone_buf->drop();
    rune_buf->drop();

    auto* ruin_node = m_smgr->addMeshSceneNode(ruin_mesh);
    ruin_mesh->drop();
    if (ruin_node) ruin_node->setAutomaticCulling(irr::scene::EAC_OFF);
}

void GameWorld::populate_nature() {
    const auto& specs = WorldData::get_nature_specs();
    for (const auto& kv : specs) {
        m_nature_assets[kv.first] = m_loader.load_static_fbx_nature(kv.second.path, kv.second.trunk_col, kv.second.foliage_col);
    }

    const float golden = 2.39996323f;
    auto add_item = [&](const std::string& asset_id, int zone, float r, float a, float sc, float col_r) {
        const float x = std::cos(a) * r;
        const float z = std::sin(a) * r;
        if (WorldData::get_water_level_at(x, z) > -500.0f) return;
        if (zone >= 3 && WorldData::get_mountain_trail_factor(r, a) > 0.24f) return;

        auto it_sp = specs.find(asset_id);
        auto it_as = m_nature_assets.find(asset_id);
        if (it_sp == specs.end() || it_as == m_nature_assets.end() || !it_as->second.valid) return;

        const float y = WorldData::get_terrain_height(x, z);
        const float base_scale = it_sp->second.height / std::max(0.05f, it_as->second.height);
        const float min_y_world = it_as->second.min_y * base_scale;
        const float sink_y = it_sp->second.height * it_sp->second.sink;

        NaturePlacement np;
        np.asset_id = asset_id;
        np.zone = zone;
        np.x = x;
        np.y = y - min_y_world * sc - sink_y * sc;
        np.z = z;
        np.rot_y_deg = std::fmod(a * 3.7f + r * 0.13f, TAU_F) * (180.0f / PI_F);
        np.scale = base_scale * sc;
        const bool is_small = (asset_id.rfind("Grass_", 0) == 0 || asset_id.rfind("Flower_", 0) == 0 || asset_id.rfind("Mushroom_", 0) == 0 || asset_id.rfind("Fern_", 0) == 0);
        const bool is_bush = (asset_id.rfind("Bush_", 0) == 0);
        // Wide enough draw radii so bushes/trees do not pop in right beside the player.
        np.cull_dist_sq = is_small ? (26.0f * 26.0f) : (is_bush ? (38.0f * 38.0f) : (44.0f * 44.0f));

        const uint32_t idx = static_cast<uint32_t>(m_nature.size());
        m_nature.push_back(np);
        m_nature_grid[cell_key(x, z, 32.0f)].push_back(idx);

        if (col_r > 0.0f) {
            const uint32_t cid = static_cast<uint32_t>(m_colliders.size());
            m_colliders.push_back({x, z, col_r});
            m_collider_grid[cell_key(x, z, 16.0f)].push_back(cid);
        }
    };

    // Zone 1 — forest edge
    for (int i = 0; i < 48; ++i) {
        float a = static_cast<float>(i) * golden + 0.15f;
        if (WorldData::get_cardinal_road_factor(a, 0.095f) > 0.25f) a += 0.22f;
        const float t = (static_cast<float>(i) + 0.5f) / 48.0f;
        const float r = std::sqrt(38.0f * 38.0f + t * (260.0f * 260.0f - 38.0f * 38.0f));
        add_item((i % 2 == 0) ? "CommonTree_1" : "CommonTree_2", 1, r, a, 0.88f + static_cast<float>(i % 4) * 0.14f, 0.85f);
    }
    for (int i = 0; i < 96; ++i) {
        float a = static_cast<float>(i) * golden * 1.13f + 0.5f;
        if (WorldData::get_cardinal_road_factor(a, 0.10f) > 0.18f) a += 0.20f;
        const float t = (static_cast<float>(i) + 0.5f) / 96.0f;
        const float r = std::sqrt(32.0f * 32.0f + t * (262.0f * 262.0f - 32.0f * 32.0f));
        const char* id = (i % 5 == 0) ? "Grass_Common_Short"
            : ((i % 5 == 1) ? "Grass_Common_Tall"
            : ((i % 5 == 2) ? "Flower_3_Group"
            : ((i % 5 == 3) ? "Bush_Common" : "Bush_Common_Flowers")));
        add_item(id, 1, r, a, 0.85f + static_cast<float>(i % 3) * 0.18f, 0.0f);
    }
    for (int i = 0; i < 24; ++i) {
        const float a = static_cast<float>(i) * golden + 1.1f;
        const float r = 46.0f + static_cast<float>((i * 29) % 205);
        const float sc = 0.80f + static_cast<float>(i % 3) * 0.28f;
        add_item("Rock_Medium_1", 1, r, a, sc, 1.15f * sc);
    }

    // Zone 2 — dead wood and dark stone
    for (int i = 0; i < 48; ++i) {
        const float a = static_cast<float>(i) * golden + 0.3f;
        const float r = 290.0f + static_cast<float>((i * 37) % 430);
        add_item((i % 2 == 0) ? "DeadTree_1" : "DeadTree_2", 2, r, a, 0.85f + static_cast<float>(i % 3) * 0.16f, 0.85f);
    }
    for (int i = 0; i < 42; ++i) {
        const float a = static_cast<float>(i) * golden + 1.7f;
        const float r = 295.0f + static_cast<float>((i * 41) % 425);
        const float sc = 0.90f + static_cast<float>(i % 4) * 0.28f;
        add_item("Rock_Medium_2", 2, r, a, sc, 1.20f * sc);
    }

    // Zone 3 — twisted swamp trees, ferns and mushrooms
    for (int i = 0; i < 52; ++i) {
        const float a = static_cast<float>(i) * golden + 0.7f;
        const float r = 772.0f + static_cast<float>((i * 43) % 430);
        add_item((i % 2 == 0) ? "TwistedTree_1" : "TwistedTree_2", 3, r, a, 0.84f + static_cast<float>(i % 3) * 0.14f, 0.92f);
    }
    for (int i = 0; i < 66; ++i) {
        const float a = static_cast<float>(i) * golden + 2.1f;
        const float r = 768.0f + static_cast<float>((i * 31) % 435);
        const char* id = (i % 3 == 0) ? "Mushroom_Common" : "Fern_1";
        add_item(id, 3, r, a, 0.90f + static_cast<float>(i % 3) * 0.22f, 0.0f);
    }
    for (int i = 0; i < 32; ++i) {
        const float a = static_cast<float>(i) * golden + 0.2f;
        const float r = 775.0f + static_cast<float>((i * 47) % 420);
        const float sc = 0.85f + static_cast<float>(i % 3) * 0.26f;
        add_item("Rock_Medium_2", 3, r, a, sc, 1.18f * sc);
    }

    // Zone 4 — conifers and alpine grass
    for (int i = 0; i < 52; ++i) {
        const float a = static_cast<float>(i) * golden + 0.9f;
        const float r = 1250.0f + static_cast<float>((i * 39) % 432);
        add_item((i % 2 == 0) ? "Pine_1" : "Pine_2", 4, r, a, 0.90f + static_cast<float>(i % 4) * 0.14f, 0.85f);
    }
    for (int i = 0; i < 56; ++i) {
        const float a = static_cast<float>(i) * golden + 1.4f;
        const float r = 1248.0f + static_cast<float>((i * 29) % 440);
        add_item("Grass_Wispy_Tall", 4, r, a, 0.95f + static_cast<float>(i % 3) * 0.20f, 0.0f);
    }
    for (int i = 0; i < 44; ++i) {
        const float a = static_cast<float>(i) * golden + 2.5f;
        const float r = 1255.0f + static_cast<float>((i * 41) % 430);
        const float sc = 0.95f + static_cast<float>(i % 4) * 0.26f;
        add_item("Rock_Medium_1", 4, r, a, sc, 1.22f * sc);
    }

    // Zone 5 — high mountain pines and rock
    for (int i = 0; i < 36; ++i) {
        float a = static_cast<float>(i) * golden + 0.4f;
        if (WorldData::get_cardinal_road_factor(a, 0.2f) > 0.1f) a += 0.28f;
        const float r = 1732.0f + static_cast<float>((i * 37) % 425);
        add_item("Pine_3", 5, r, a, 0.88f + static_cast<float>(i % 3) * 0.14f, 0.85f);
    }
    for (int i = 0; i < 52; ++i) {
        float a = static_cast<float>(i) * golden + 1.9f;
        if (WorldData::get_cardinal_road_factor(a, 0.2f) > 0.1f) a += 0.28f;
        const float r = 1730.0f + static_cast<float>((i * 43) % 435);
        const float sc = 1.00f + static_cast<float>(i % 4) * 0.30f;
        add_item((i % 2 == 0) ? "Rock_Medium_1" : "Rock_Medium_2", 5, r, a, sc, 1.25f * sc);
    }

    // Zone 6 — coastal trees, flowering bushes and grass
    for (int i = 0; i < 38; ++i) {
        const float a = static_cast<float>(i) * golden + 1.2f;
        const float r = 2215.0f + static_cast<float>((i * 33) % 415);
        add_item("CommonTree_3", 6, r, a, 0.88f + static_cast<float>(i % 3) * 0.14f, 0.85f);
    }
    for (int i = 0; i < 54; ++i) {
        const float a = static_cast<float>(i) * golden + 2.6f;
        const float r = 2212.0f + static_cast<float>((i * 29) % 425);
        add_item((i % 2 == 0) ? "Bush_Common_Flowers" : "Grass_Wispy_Tall", 6, r, a, 0.92f + static_cast<float>(i % 3) * 0.20f, 0.0f);
    }
    for (int i = 0; i < 36; ++i) {
        const float a = static_cast<float>(i) * golden + 0.6f;
        const float r = 2220.0f + static_cast<float>((i * 41) % 410);
        const float sc = 0.92f + static_cast<float>(i % 3) * 0.25f;
        add_item("Rock_Medium_1", 6, r, a, sc, 1.20f * sc);
    }
}

void GameWorld::create_player() {
    if (!m_smgr) return;

    m_necro_asset = m_loader.load_skinned_gltf("assets/models/Necromancer.gltf", ModelLoader::necromancer_clips());
    m_minion_assets["minion"] = m_loader.load_skinned_gltf("assets/models/Skeleton_Minion_GameReady.glb", ModelLoader::skeleton_clips());
    m_minion_assets["tank"] = m_loader.load_skinned_gltf("assets/models/Skeleton_Warrior_GameReady.glb", ModelLoader::skeleton_clips());
    if (!m_minion_assets.count("mage") || !m_minion_assets["mage"].valid) {
        m_minion_assets["mage"] = m_loader.load_skinned_gltf("assets/models/Skeleton_Mage_GameReady.glb", ModelLoader::skeleton_clips());
    }
    m_minion_assets["crossbow"] = m_loader.load_skinned_gltf("assets/models/Skeleton_Rogue_GameReady.glb", ModelLoader::skeleton_clips());

    m_player_pos.set(0.0f, effective_ground_y(0.0f, 0.0f), 0.0f);
    m_cam_yaw = 0.0f;
    m_model_yaw = 0.0f;

    m_player_root = m_smgr->addEmptySceneNode();
    m_player_root->setPosition(m_player_pos);

    m_player_visual = m_smgr->addEmptySceneNode(m_player_root);
    m_player_visual->setRotation(irr::core::vector3df(0.0f, 180.0f, 0.0f));

    if (m_necro_asset.valid) {
        m_player_anim = m_smgr->addAnimatedMeshSceneNode(m_necro_asset.mesh, m_player_visual);
        if (m_player_anim) {
            const ModelAdjustment adj = get_model_adjustment("necromancer");
            m_player_base_scale = (2.05f / std::max(0.1f, m_necro_asset.height)) * adj.scale;
            m_player_base_y = model_ground_offset(m_necro_asset, m_player_base_scale, adj) + adj.ground_offset;
            m_player_anim->setScale(irr::core::vector3df(m_player_base_scale));
            m_player_anim->setPosition(irr::core::vector3df(0.0f, m_player_base_y, 0.0f));
            m_player_anim->setRotation(compose_model_rotation(0.0f, m_necro_asset, adj));
            play_player_clip("idle", 1.0f, true);
        }
    }

    // Golden ground ring under player (elevated cleanly to avoid Z-fighting)
    irr::scene::IMesh* pring = create_torus_mesh(0.62f, 0.72f, 16, 5, color_f(0.96f, 0.62f, 0.04f, 0.85f), true);
    if (auto* rn = m_smgr->addMeshSceneNode(pring, m_player_root)) {
        rn->setPosition(irr::core::vector3df(0.0f, 0.06f, 0.0f));
        rn->setScale(irr::core::vector3df(1.0f, 0.18f, 1.0f));
    }
    pring->drop();

    // Bone Shield orbiting cage
    m_bone_shield_root = m_smgr->addEmptySceneNode(m_player_visual);
    m_bone_shield_root->setPosition(irr::core::vector3df(0.0f, 1.05f, 0.34f));
    m_bone_shield_root->setVisible(false);

    irr::scene::IMesh* seg_m = create_cylinder_mesh(0.055f, 0.065f, 0.14f, 8, color_f(0.92f, 0.95f, 0.98f), false);
    for (int i = 0; i < 6; ++i) {
        if (auto* s = m_smgr->addMeshSceneNode(seg_m, m_bone_shield_root)) {
            s->setPosition(irr::core::vector3df(0.0f, -0.35f + static_cast<float>(i) * 0.15f, 0.02f - std::sin(static_cast<float>(i) * 0.45f) * 0.03f));
        }
    }
    seg_m->drop();

    irr::scene::IMesh* rib_m = create_torus_mesh(0.22f, 0.29f, 14, 6, color_f(0.92f, 0.95f, 0.98f), false);
    for (int i = 0; i < 4; ++i) {
        if (auto* rb = m_smgr->addMeshSceneNode(rib_m, m_bone_shield_root)) {
            rb->setPosition(irr::core::vector3df(0.0f, -0.22f + static_cast<float>(i) * 0.17f, -0.14f));
            rb->setScale(irr::core::vector3df(1.15f, 0.35f, 0.85f));
        }
    }
    rib_m->drop();

    irr::scene::IMesh* core_m = create_sphere_mesh(0.09f, 8, color_f(0.22f, 0.74f, 0.97f), true);
    if (auto* cm = m_smgr->addMeshSceneNode(core_m, m_bone_shield_root)) {
        cm->setPosition(irr::core::vector3df(0.0f, 0.1f, 0.09f));
    }
    core_m->drop();

    // Camera
    m_camera = m_smgr->addCameraSceneNode(nullptr, irr::core::vector3df(0, 5, -10), irr::core::vector3df(0, 1.65f, 0));
    if (m_camera) {
        m_camera->setFOV(60.0f * (PI_F / 180.0f));
        m_camera->setNearValue(0.35f);
        m_camera->setFarValue(m_render_distance);
    }
    create_fishing_nodes();
    update_camera(0.016f);
}

void GameWorld::setup_paperdoll_preview() {
    if (!m_driver || !m_smgr || !m_necro_asset.valid) return;
    m_rtt_tex = m_driver->addRenderTargetTexture(irr::core::dimension2du(256, 360), "char_paperdoll_rtt", irr::video::ECF_A8R8G8B8);
    m_rtt_smgr = m_smgr->createNewSceneManager(false);
    if (!m_rtt_smgr) return;

    m_rtt_smgr->setAmbientLight(irr::video::SColorf(0.75f, 0.78f, 0.86f, 1.0f));
    auto* l = m_rtt_smgr->addLightSceneNode(nullptr, irr::core::vector3df(2.0f, 3.0f, 3.0f), irr::video::SColorf(1.0f, 0.96f, 0.90f), 25.0f);
    if (l) {
        l->getLightData().DiffuseColor = irr::video::SColorf(1.0f, 0.96f, 0.90f);
    }
    irr::scene::IMesh* ped = create_cylinder_mesh(0.75f, 0.85f, 0.14f, 24, color_f(0.24f, 0.28f, 0.36f), false);
    if (auto* pn = m_rtt_smgr->addMeshSceneNode(ped)) {
        pn->setPosition(irr::core::vector3df(0, -0.07f, 0));
        pn->setMaterialFlag(irr::video::EMF_FOG_ENABLE, false);
    }
    ped->drop();

    m_rtt_necro = m_rtt_smgr->addAnimatedMeshSceneNode(m_necro_asset.mesh);
    if (m_rtt_necro) {
        const ModelAdjustment adj = get_model_adjustment("necromancer");
        const float sc = m_player_base_scale * (2.0f / 2.05f);
        m_rtt_necro->setScale(irr::core::vector3df(sc));
        m_rtt_necro->setPosition(irr::core::vector3df(0.0f, model_ground_offset(m_necro_asset, sc, adj) + adj.ground_offset, 0.0f));
        m_rtt_necro->setRotation(compose_model_rotation(180.0f, m_necro_asset, adj));
        m_rtt_necro->setAutomaticCulling(irr::scene::EAC_OFF);
        m_rtt_necro->setMaterialFlag(irr::video::EMF_FOG_ENABLE, false);
        auto it = m_necro_asset.clips.find("idle");
        if (it != m_necro_asset.clips.end()) {
            const irr::f32 f = it->second.start_frame;
            m_rtt_necro->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
            m_rtt_necro->setAnimationSpeed(0.0f);
            m_rtt_necro->setLoopMode(false);
            m_rtt_necro->setCurrentFrame(f);
        }
    }
    m_rtt_cam = m_rtt_smgr->addCameraSceneNode(nullptr, irr::core::vector3df(0.0f, 1.15f, 3.15f), irr::core::vector3df(0.0f, 1.02f, 0.0f));
    if (m_rtt_cam) {
        m_rtt_cam->setAspectRatio(256.0f / 360.0f);
        m_rtt_cam->setFOV(45.0f * (PI_F / 180.0f));
        m_rtt_smgr->setActiveCamera(m_rtt_cam);
    }
}

irr::video::ITexture* GameWorld::render_character_preview(float spin_yaw_deg, float delta) {
    (void)delta;
    if (!m_driver || !m_rtt_tex || !m_rtt_smgr || !m_rtt_necro) return nullptr;
    (void)pop_char_equip_anim_trigger();
    const ModelAdjustment adj = get_model_adjustment("necromancer");
    m_rtt_necro->setRotation(compose_model_rotation(180.0f + spin_yaw_deg, m_necro_asset, adj));
    if (m_necro_asset.mesh) {
        float idle_f = 0.0f;
        const auto it = m_necro_asset.clips.find("idle");
        if (it != m_necro_asset.clips.end() && it->second.valid) idle_f = it->second.start_frame;
        m_necro_asset.mesh->animateMesh(idle_f, 1.0f);
        m_necro_asset.mesh->skinMesh();
    }
    m_driver->setRenderTarget(m_rtt_tex, true, true, irr::video::SColor(255, 8, 11, 20));
    m_rtt_smgr->drawAll();
    // Restore the main framebuffer without clearing it: HUD rendering happens
    // after the 3D scene, so clearing here turns the entire inventory screen black.
    m_driver->setRenderTarget(nullptr, false, false);
    if (m_driver) {
        const irr::core::dimension2du ssz = m_driver->getScreenSize();
        m_driver->setViewPort(irr::core::recti(0, 0, static_cast<irr::s32>(ssz.Width), static_cast<irr::s32>(ssz.Height)));
    }
    return m_rtt_tex;
}

irr::video::ITexture* GameWorld::capture_static_portrait(const SkinnedModelAsset& asset,
                                                         const ModelAdjustment& adj,
                                                         const std::string& tex_name,
                                                         irr::video::SColor bg_col,
                                                         irr::video::ITexture* existing_tex) {
    if (!m_driver || !m_smgr || !asset.valid || !asset.mesh) return existing_tex;
    if (!m_portrait_smgr) {
        m_portrait_smgr = m_smgr->createNewSceneManager(false);
        if (!m_portrait_smgr) return existing_tex;
        m_portrait_smgr->setAmbientLight(irr::video::SColorf(0.86f, 0.88f, 0.94f, 1.0f));
        auto* l = m_portrait_smgr->addLightSceneNode(nullptr, irr::core::vector3df(1.2f, 2.4f, 3.6f), irr::video::SColorf(1.05f, 1.0f, 0.94f), 30.0f);
        if (l) {
            l->getLightData().DiffuseColor = irr::video::SColorf(1.05f, 1.0f, 0.94f);
        }
        m_portrait_cam = m_portrait_smgr->addCameraSceneNode(nullptr, irr::core::vector3df(0.0f, 1.2f, 2.0f), irr::core::vector3df(0.0f, 1.2f, 0.0f));
        if (m_portrait_cam) {
            m_portrait_cam->setAspectRatio(1.0f);
            m_portrait_cam->setFOV(36.0f * (PI_F / 180.0f));
            m_portrait_cam->setNearValue(0.10f);
            m_portrait_cam->setFarValue(30.0f);
        }
    }
    if (m_portrait_cam) m_portrait_smgr->setActiveCamera(m_portrait_cam);

    irr::video::ITexture* tex = existing_tex;
    if (!tex) {
        tex = m_driver->addRenderTargetTexture(irr::core::dimension2du(128, 128), tex_name.c_str(), irr::video::ECF_A8R8G8B8);
    }
    if (!tex) return nullptr;

    // Ensure shared skinned mesh sits in its static idle pose before framing and rendering.
    float idle_f = 0.0f;
    const auto clip_it = asset.clips.find("idle");
    if (clip_it != asset.clips.end() && clip_it->second.valid) {
        idle_f = clip_it->second.start_frame;
    }
    asset.mesh->animateMesh(idle_f, 1.0f);
    asset.mesh->skinMesh();

    irr::scene::IAnimatedMeshSceneNode* node = m_portrait_smgr->addAnimatedMeshSceneNode(asset.mesh);
    if (!node) return tex;

    const float sc = (1.80f / std::max(0.1f, asset.height)) * adj.scale;
    const irr::core::vector3df rot_deg = compose_model_rotation(180.0f + 14.0f, asset, adj);
    const float ground_y = model_ground_offset(asset, sc, adj);

    node->setScale(irr::core::vector3df(sc));
    node->setRotation(rot_deg);
    node->setPosition(irr::core::vector3df(0.0f, ground_y, 0.0f));
    node->setAutomaticCulling(irr::scene::EAC_OFF);
    node->setMaterialFlag(irr::video::EMF_FOG_ENABLE, false);
    node->setMaterialFlag(irr::video::EMF_BACK_FACE_CULLING, false);

    node->setFrameLoop(static_cast<irr::s32>(idle_f), static_cast<irr::s32>(idle_f));
    node->setAnimationSpeed(0.0f);
    node->setLoopMode(false);
    node->setCurrentFrame(idle_f);
    node->OnAnimate(0);
    node->updateAbsolutePosition();

    // Frame upper chest and head cleanly using the transformed bounding box.
    irr::core::matrix4 rm;
    rm.setRotationDegrees(rot_deg);
    irr::core::aabbox3df rb = asset.bounds;
    rm.transformBoxEx(rb);
    const float min_y = rb.MinEdge.Y * sc + ground_y;
    const float max_y = rb.MaxEdge.Y * sc + ground_y;
    const float h = std::max(0.3f, max_y - min_y);
    const float cx = (rb.MinEdge.X + rb.MaxEdge.X) * 0.5f * sc;
    const float cz = (rb.MinEdge.Z + rb.MaxEdge.Z) * 0.5f * sc;
    const float w = std::max(0.3f, (rb.MaxEdge.X - rb.MinEdge.X) * sc);
    const float focus_y = min_y + h * 0.72f;
    const float dist = std::max(0.92f, std::max(h * 0.52f, w * 0.85f));
    if (m_portrait_cam) {
        m_portrait_cam->setPosition(irr::core::vector3df(cx + w * 0.06f, focus_y + h * 0.03f, rb.MaxEdge.Z * sc + dist));
        m_portrait_cam->setTarget(irr::core::vector3df(cx, focus_y, cz));
        m_portrait_cam->updateAbsolutePosition();
    }

    m_driver->setRenderTarget(tex, true, true, bg_col);
    m_portrait_smgr->drawAll();
    m_driver->setRenderTarget(nullptr, false, false);
    const irr::core::dimension2du ssz = m_driver->getScreenSize();
    m_driver->setViewPort(irr::core::recti(0, 0, static_cast<irr::s32>(ssz.Width), static_cast<irr::s32>(ssz.Height)));

    node->remove();
    return tex;
}

irr::video::ITexture* GameWorld::get_player_portrait_tex() {
    if (m_player_portrait_dirty && m_necro_asset.valid) {
        m_player_portrait_tex = capture_static_portrait(
            m_necro_asset,
            get_model_adjustment("necromancer"),
            "portrait_photo_player",
            irr::video::SColor(255, 16, 21, 34),
            m_player_portrait_tex
        );
        m_player_portrait_dirty = false;
    }
    return m_player_portrait_tex;
}

irr::video::ITexture* GameWorld::get_monster_portrait_tex(const std::string& variant_id, bool is_boss) {
    const std::string key = (is_boss ? "boss_" : "mob_") + variant_id;
    auto asset_it = m_monster_assets.find(variant_id);
    if (asset_it == m_monster_assets.end() || !asset_it->second.valid) return nullptr;
    const bool need = !m_monster_portrait_cache.count(key) || m_monster_portrait_dirty[key];
    if (need) {
        const std::string adj_id = is_boss ? ("boss_" + variant_id) : variant_id;
        const irr::video::SColor bg = is_boss ? irr::video::SColor(255, 34, 20, 14) : irr::video::SColor(255, 28, 16, 20);
        irr::video::ITexture* existing = m_monster_portrait_cache.count(key) ? m_monster_portrait_cache[key] : nullptr;
        m_monster_portrait_cache[key] = capture_static_portrait(
            asset_it->second,
            get_model_adjustment(adj_id),
            "portrait_photo_" + key,
            bg,
            existing
        );
        m_monster_portrait_dirty[key] = false;
    }
    return m_monster_portrait_cache[key];
}

void GameWorld::spawn_all_zone_encounters() {
    const auto& mdefs = WorldData::get_monster_defs();
    for (const auto& kv : mdefs) {
        std::string ext;
        const size_t dot = kv.second.path.find_last_of('.');
        if (dot != std::string::npos) {
            ext = kv.second.path.substr(dot);
            std::transform(ext.begin(), ext.end(), ext.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
        }
        m_monster_assets[kv.first] = (ext == ".fbx")
            ? m_loader.load_skinned_fbx(kv.second.path, kv.second.color, ModelLoader::monster_clips())
            : m_loader.load_skinned_gltf(kv.second.path, ModelLoader::monster_clips());
    }

    const auto& zone_specs = WorldData::get_zone_specs();
    const auto& tier_specs = WorldData::get_tier_specs();
    const float golden = 2.39996323f;
    static const char* kTiers[4] = {"light", "medium", "heavy", "elite"};

    auto spawn_enemy = [&](const ZoneSpec& spec, const std::string& variant_id, const std::string& tier_id,
                           int z_level, int mob_lvl, float mx, float mz, bool is_patrol, float patrol_phase) {
        auto it_m = mdefs.find(variant_id);
        if (it_m == mdefs.end()) it_m = mdefs.find("bunny");
        auto it_t = tier_specs.find(tier_id);
        if (it_t == tier_specs.end()) it_t = tier_specs.find("medium");
        const MonsterDef& md = it_m->second;
        const TierSpec& td = it_t->second;

        EnemyUnit e;
        e.id = static_cast<int>(m_enemies.size());
        e.variant_id = md.id;
        e.zone_level = z_level;
        e.mob_level = mob_lvl;
        e.tier = tier_id;
        e.is_boss = (tier_id == "boss");
        e.is_miniboss = (tier_id == "miniboss");
        e.is_patrol = is_patrol;
        e.patrol_phase = patrol_phase;

        if (e.is_boss) e.enemy_name = "Босс: " + md.label;
        else if (e.is_miniboss) e.enemy_name = "Мини-босс: " + md.label;
        else e.enemy_name = td.label + " " + md.label;

        const int lvl_offset = std::max(0, mob_lvl - spec.min_mob_level);
        const float lvl_stat_mult = 1.0f + static_cast<float>(lvl_offset) * 0.08f;
        e.xp_reward = std::max(1, static_cast<int>(std::lround(static_cast<float>(td.xp) * (1.0f + static_cast<float>(mob_lvl - 1) * 0.10f) * 0.70f * 0.60f)));
        e.base_max_hp = std::round(spec.base_hp * td.hp_mult * lvl_stat_mult);
        e.max_hp = std::max(1.0f, std::round(e.base_max_hp * m_admin_enemy_hp));
        e.hp = e.max_hp;
        e.base_damage = std::max(1.0f, std::round(spec.damage * td.dmg_mult * (1.0f + static_cast<float>(lvl_offset) * 0.06f) * 0.5f));
        e.damage = std::max(1.0f, std::round(e.base_damage * m_admin_enemy_damage));
        e.move_speed = spec.speed * ((e.is_boss || e.is_miniboss) ? 0.80f : 0.85f);
        e.patrol_wait_timer = randf_range(0.0f, 3.2f);
        e.attack_range = spec.attack_range * ((e.is_boss || e.is_miniboss) ? 1.25f : 1.0f);
        e.attack_interval = spec.attack_cooldown;
        e.is_ranged = spec.is_ranged;
        e.target_height = md.height;
        e.hover_offset = md.hover;
        e.fallback_color = md.color;
        e.tier_color = td.color;
        e.tier_scale = td.scale_mult;
        e.ai_timer = randf_range(0.0f, 0.22f);

        const float my = effective_ground_y(mx, mz);
        e.pos.set(mx, my, mz);
        e.home_pos = e.pos;
        e.patrol_anchor = e.pos;

        const int idx = static_cast<int>(m_enemies.size());
        m_enemies.push_back(e);
        m_enemy_grid[cell_key(mx, mz, 32.0f)].push_back(idx);
        if (e.is_boss || e.is_miniboss) {
            m_boss_miniboss_indices.push_back(idx);
        }
    };

    for (const auto& spec : zone_specs) {
        const float span = spec.max_radius - spec.min_radius;
        const float zone_area = PI_F * (spec.max_radius * spec.max_radius - spec.min_radius * spec.min_radius);
        // One roaming group per roughly 48 x 48 game-meter cell; each group has five mobs.
        const int pack_count = std::max(8, static_cast<int>(std::lround(zone_area / (48.0f * 48.0f))));
        const int target_mob_count = pack_count * 5;
        int pack_total = 0;

        for (int p_idx = 0; p_idx < pack_count; ++p_idx) {
            const int band_idx = p_idx % 4;
            const int pack_size = std::min(5, target_mob_count - pack_total);
            float r_center = 0.0f;
            float a_center = 0.0f;
            const float area_t = (static_cast<float>(p_idx) + 0.5f) / static_cast<float>(pack_count);
            r_center = std::sqrt(spec.min_radius * spec.min_radius + area_t * (spec.max_radius * spec.max_radius - spec.min_radius * spec.min_radius));
            a_center = static_cast<float>(p_idx) * golden + static_cast<float>(spec.level) * 0.37f;
            const float pack_cx = std::cos(a_center) * r_center;
            const float pack_cz = std::sin(a_center) * r_center;
            const std::string& pack_variant = spec.normal_variants[static_cast<size_t>(p_idx) % spec.normal_variants.size()];

            for (int m_idx = 0; m_idx < pack_size; ++m_idx) {
                const float local_a = static_cast<float>(m_idx) * golden + static_cast<float>(p_idx) * 0.7f;
                const float local_r = 1.6f + std::sqrt(static_cast<float>(m_idx + 1)) * 1.7f;
                float mx = pack_cx + std::cos(local_a) * local_r;
                float mz = pack_cz + std::sin(local_a) * local_r;
                const float cur_r = std::sqrt(mx * mx + mz * mz);
                if (cur_r > 0.01f) {
                    const float target_r = clampf(cur_r, spec.min_radius + 2.0f, spec.max_radius - 2.0f);
                    mx = (mx / cur_r) * target_r;
                    mz = (mz / cur_r) * target_r;
                }
                const auto dry = find_dry_spawn_xz(mx, mz, spec.min_radius, spec.max_radius);
                mx = dry.X;
                mz = dry.Y;
                const float radial_t = (std::sqrt(mx * mx + mz * mz) - spec.min_radius) / std::max(1.0f, span);
                const std::string tier_id = (m_idx == 0 && band_idx >= 2) ? std::string("elite") : std::string(kTiers[std::min(3, band_idx + ((m_idx % 5 == 0) ? 1 : 0))]);
                const int mob_lvl = compute_mob_level_for_zone(spec, tier_id, radial_t);
                const std::string& v_id = (m_idx % 3 != 0) ? pack_variant : spec.normal_variants[static_cast<size_t>(p_idx + m_idx) % spec.normal_variants.size()];
                spawn_enemy(spec, v_id, tier_id, spec.level, mob_lvl, mx, mz, true, static_cast<float>(m_idx) * 1.1f);
            }
            pack_total += pack_size;
        }

        const int patrol_count = std::max(4, std::min(5, spec.mob_count / 200));
        for (int pt_idx = 0; pt_idx < patrol_count; ++pt_idx) {
            const int band_idx = pt_idx % 4;
            const float r0 = spec.min_radius + span * (static_cast<float>(band_idx) * 0.22f + 0.05f);
            const float r1 = spec.min_radius + span * (static_cast<float>(band_idx + 1) * 0.22f);
            const float pr = (pt_idx == 0) ? (spec.min_radius + 10.0f) : lerpf(r0, r1, std::fmod(static_cast<float>(pt_idx) * 0.41f, 1.0f));
            const float pa = (pt_idx == 0) ? (PI_F * 0.5f) : ((static_cast<float>(pt_idx) / static_cast<float>(patrol_count)) * TAU_F + std::fmod(static_cast<float>(pt_idx) * golden, 0.45f));
            const auto dry = find_dry_spawn_xz(std::cos(pa) * pr, std::sin(pa) * pr, spec.min_radius, spec.max_radius);
            const float radial_t = (dry.getLength() - spec.min_radius) / std::max(1.0f, span);
            const std::string& v_id = spec.normal_variants[static_cast<size_t>(pt_idx) % spec.normal_variants.size()];
            const std::string tier_id = kTiers[band_idx];
            const int mob_lvl = compute_mob_level_for_zone(spec, tier_id, radial_t);
            spawn_enemy(spec, v_id, tier_id, spec.level, mob_lvl, dry.X, dry.Y, true, static_cast<float>(pt_idx) * 0.85f);
        }

        const float mb_r = spec.min_radius + span * 0.90f;
        for (int j = 0; j < spec.miniboss_count; ++j) {
            const float ma = (static_cast<float>(j) / static_cast<float>(spec.miniboss_count)) * TAU_F + 0.25f;
            const auto dry = find_dry_spawn_xz(std::cos(ma) * mb_r, std::sin(ma) * mb_r, spec.min_radius, spec.max_radius);
            const int mob_lvl = compute_mob_level_for_zone(spec, "miniboss", 1.0f);
            spawn_enemy(spec, spec.boss_variant, "miniboss", spec.level, mob_lvl, dry.X, dry.Y, false, 0.0f);
        }
    }

    // Zone 7 Boss Beach
    const float boss_mid_r = (BOSS_ZONE_MIN_RADIUS + BOSS_ZONE_MAX_RADIUS) * 0.5f;
    static const char* kBossVariants[6] = {"mushroom_king", "orc_skull", "demon", "yeti", "blue_demon", "orc"};
    const ZoneSpec& z6_spec = zone_specs.back();

    for (int i = 0; i < 6; ++i) {
        const std::string v_id = kBossVariants[i];
        const float a = (static_cast<float>(i) / 6.0f) * TAU_F;
        const float r = boss_mid_r + ((i % 2 == 0) ? 34.0f : -34.0f);
        const int b_lvl = (i % 2 == 0) ? 31 : 32;
        spawn_enemy(z6_spec, v_id, "boss", 7, b_lvl, std::cos(a) * r, std::sin(a) * r, false, 0.0f);
    }
    for (int p = 0; p < 6; ++p) {
        const std::string v_id = kBossVariants[(p + 2) % 6];
        const float a = (static_cast<float>(p) / 6.0f) * TAU_F + 0.09f;
        const float r = boss_mid_r + ((p % 3 == 0) ? -48.0f : ((p % 3 == 1) ? 0.0f : 48.0f));
        const int e_lvl = (p % 2 == 0) ? 30 : 31;
        spawn_enemy(z6_spec, v_id, "elite", 7, e_lvl, std::cos(a) * r, std::sin(a) * r, true, static_cast<float>(p) * 0.7f);
    }
}

void GameWorld::update(float delta, const KeyBindings& keys, const bool* key_down, bool ui_blocks_world) {
    m_elapsed_sec += static_cast<double>(delta);

    // Keep the sanctuary's boundary and dais markings stationary.
    // Water surface texture animation remains enabled below for lakes/ocean.
    for (auto* wn : m_water_nodes) {
        if (!wn || wn->getMaterialCount() == 0) continue;
        irr::core::matrix4& tm = wn->getMaterial(0).getTextureMatrix(0);
        irr::core::vector3df tr = tm.getTranslation();
        tr.X = std::fmod(tr.X + delta * 0.042f, 1.0f);
        tr.Y = std::fmod(tr.Y + delta * 0.026f, 1.0f);
        tm.setTextureTranslate(tr.X, tr.Y);
    }
    update_player(delta, keys, key_down, ui_blocks_world);
    update_portals(delta);
    update_camera(delta);
    update_fishing(delta);
    update_fishing_visuals();
    update_minions(delta);

    m_cull_timer += delta;
    if (m_cull_timer >= 0.10f) {
        m_cull_timer = 0.0f;
        update_enemies_and_culling(0.10f);
    }
    // Tick active enemies every frame
    {
        for (int idx : m_active_enemy_indices) {
            if (idx < 0 || idx >= static_cast<int>(m_enemies.size())) continue;
            EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
            const auto asset_it = m_monster_assets.find(e.variant_id);
            const SkinnedModelAsset dummy_asset;
            const SkinnedModelAsset& m_asset = (asset_it != m_monster_assets.end()) ? asset_it->second : dummy_asset;
            const ModelAdjustment madj = get_model_adjustment(e.is_boss ? ("boss_" + e.variant_id) : e.variant_id);
            if (e.dead) {
                e.death_elapsed += delta;
                const bool has_death_clip = m_asset.valid && m_asset.clips.count("death") > 0;
                if (e.anim_node) {
                    const float yaw = e.model_yaw * (180.0f / PI_F) + 180.0f;
                    if (has_death_clip) {
                        const float fall = smoothstep_val(0.0f, 0.55f, e.death_elapsed);
                        const float desired_h = e.target_height * e.tier_scale;
                        const float sc = (desired_h / std::max(0.05f, m_asset.height)) * madj.scale;
                        const float death_y = -m_asset.death_min_y * sc + e.hover_offset + madj.ground_offset + 0.02f;
                        e.anim_node->setRotation(compose_model_rotation(yaw, m_asset, madj, 0.0f, 0.0f));
                        e.anim_node->setPosition(irr::core::vector3df(0.0f, lerpf(e.model_base_y, death_y, fall), 0.0f));
                    } else {
                        const float fall = smoothstep_val(0.0f, 0.62f, e.death_elapsed);
                        const float side = (e.id % 2 == 0) ? 1.0f : -1.0f;
                        e.anim_node->setRotation(compose_model_rotation(yaw, m_asset, madj, 0.0f, side * 88.0f * fall));
                        e.anim_node->setPosition(irr::core::vector3df(0.0f, lerpf(e.model_base_y, 0.22f, fall), 0.0f));
                    }
                }
                if (e.death_elapsed >= 3.0f && e.root) e.root->setVisible(false);
                continue;
            }
            if (e.is_culled) continue;

            e.attack_cooldown = std::max(0.0f, e.attack_cooldown - delta);
            e.slow_timer = std::max(0.0f, e.slow_timer - delta);
            e.curse_timer = std::max(0.0f, e.curse_timer - delta);
            if (e.curse_timer <= 0.0f) {
                e.curse_vuln = 0.0f;
                e.curse_weaken = 0.0f;
            }
            e.root_timer = std::max(0.0f, e.root_timer - delta);
            e.hit_flash_timer = std::max(0.0f, e.hit_flash_timer - delta);
            e.attack_anim_timer = std::max(0.0f, e.attack_anim_timer - delta);
            e.player_aggro_timer = std::max(0.0f, e.player_aggro_timer - delta);
            e.player_threat_memory_timer = std::max(0.0f, e.player_threat_memory_timer - delta);
            e.ai_timer -= delta;

            const float base_aggro_r = e.is_boss ? 18.0f : (e.is_miniboss ? 15.0f : 12.5f);
            if (e.ai_timer <= 0.0f) {
                e.ai_timer = 0.22f;
                if (e.cached_target_kind == 1) {
                    e.player_threat_memory_timer = std::max(e.player_threat_memory_timer, 8.0f);
                }
                if (e.cached_target_kind == 2) {
                    // Keep mobs engaged against the Necromancer even if their skeleton target falls.
                    e.player_aggro_timer = std::max(e.player_aggro_timer, 10.0f);
                }

                int best_kind = 0;
                int best_minion = -1;
                const float pr_sq = m_player_pos.X * m_player_pos.X + m_player_pos.Z * m_player_pos.Z;
                const bool player_outside_safe = (!m_dead && pr_sq > SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS);
                if (!player_outside_safe) {
                    e.player_aggro_timer = 0.0f;
                }
                const float home_d_sq = e.pos.getDistanceFromSQ(e.home_pos);
                const float eff_player_aggro_r = (e.player_aggro_timer > 0.0f && home_d_sq <= 65.0f * 65.0f) ? 58.0f : base_aggro_r;
                float best_d_sq = base_aggro_r * base_aggro_r;

                if (player_outside_safe) {
                    const float d_sq = m_player_pos.getDistanceFromSQ(e.pos);
                    if (d_sq < eff_player_aggro_r * eff_player_aggro_r) {
                        best_d_sq = d_sq;
                        best_kind = 1;
                    }
                }
                if (!m_on_raft) {
                    for (int m_i = 0; m_i < static_cast<int>(m_minions.size()); ++m_i) {
                        const MinionUnit& u = m_minions[static_cast<size_t>(m_i)];
                        if (u.pos.X * u.pos.X + u.pos.Z * u.pos.Z <= SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS) continue;
                        float d_sq = u.pos.getDistanceFromSQ(e.pos);
                        // Tanks generate stronger threat and pull aggro from nearby enemies.
                        if (u.unit_type == "tank") d_sq *= 0.55f;
                        if (d_sq < best_d_sq) {
                            best_d_sq = d_sq;
                            best_kind = 2;
                            best_minion = m_i;
                        }
                    }
                }
                e.cached_target_kind = best_kind;
                e.cached_target_minion = best_minion;

                if (e.is_patrol && e.cached_target_kind == 0) {
                    const float adx = e.patrol_anchor.X - e.pos.X;
                    const float adz = e.patrol_anchor.Z - e.pos.Z;
                    if (adx * adx + adz * adz <= 0.64f) {
                        e.patrol_wait_timer -= 0.22f;
                        if (e.patrol_wait_timer <= 0.0f) {
                            e.patrol_phase += randf_range(1.1f, 2.4f);
                            const float roam_r = randf_range(2.2f, 4.8f);
                            const float px = e.home_pos.X + std::cos(e.patrol_phase) * roam_r;
                            const float pz = e.home_pos.Z + std::sin(e.patrol_phase) * roam_r;
                            if (px * px + pz * pz > (SAFE_ZONE_RADIUS + 2.0f) * (SAFE_ZONE_RADIUS + 2.0f) &&
                                WorldData::get_water_level_at(px, pz) < -500.0f) {
                                e.patrol_anchor.set(px, e.home_pos.Y, pz);
                            }
                            e.patrol_wait_timer = randf_range(2.2f, 4.8f);
                        }
                    }
                }
            }

            irr::core::vector3df target_pos;
            bool has_target = false;
            if (e.cached_target_kind == 1 && !m_dead &&
                (m_player_pos.X * m_player_pos.X + m_player_pos.Z * m_player_pos.Z > SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS)) {
                target_pos = m_player_pos;
                has_target = true;
            } else if (e.cached_target_kind == 2 && e.cached_target_minion >= 0 &&
                       e.cached_target_minion < static_cast<int>(m_minions.size())) {
                target_pos = m_minions[static_cast<size_t>(e.cached_target_minion)].pos;
                has_target = true;
            } else {
                e.cached_target_kind = 0;
            }

            const float eff_speed = e.move_speed * ((e.slow_timer > 0.0f) ? 0.55f : 1.0f);
            bool is_moving = false;

            if (has_target) {
                const float dx = target_pos.X - e.pos.X;
                const float dz = target_pos.Z - e.pos.Z;
                const float dist = std::sqrt(dx * dx + dz * dz);
                e.model_yaw = lerp_angle(e.model_yaw, std::atan2(dx, dz), std::min(1.0f, delta * 9.0f));
                if (e.root_timer > 0.0f && dist > e.attack_range) {
                    e.vel.X = 0.0f;
                    e.vel.Z = 0.0f;
                } else if (dist > e.attack_range) {
                    const float inv = 1.0f / std::max(0.001f, dist);
                    const float nx = e.pos.X + dx * inv * eff_speed * delta;
                    const float nz = e.pos.Z + dz * inv * eff_speed * delta;
                    if (nx * nx + nz * nz > (SAFE_ZONE_RADIUS + 0.6f) * (SAFE_ZONE_RADIUS + 0.6f)) {
                        e.vel.X = dx * inv * eff_speed;
                        e.vel.Z = dz * inv * eff_speed;
                        is_moving = true;
                    } else {
                        e.vel.X = move_toward_f(e.vel.X, 0.0f, 22.0f * delta);
                        e.vel.Z = move_toward_f(e.vel.Z, 0.0f, 22.0f * delta);
                    }
                } else {
                    e.vel.X = move_toward_f(e.vel.X, 0.0f, 22.0f * delta);
                    e.vel.Z = move_toward_f(e.vel.Z, 0.0f, 22.0f * delta);
                    if (e.attack_cooldown <= 0.0f) {
                        e.attack_cooldown = e.attack_interval;
                        e.attack_anim_timer = 0.45f;
                        play_enemy_clip(e, e.is_ranged ? "attack_ranged" : "attack", 1.15f, true);
                        if (m_audio) {
                            const std::string action = e.is_ranged ? ".ranged" : ".melee";
                            const std::string base_key = "mob." + e.variant_id + action;
                            const std::string boss_key = "mob.boss_" + e.variant_id + action;
                            if (!(e.is_boss && m_audio->play_custom_sound(boss_key)) &&
                                !m_audio->play_custom_sound(base_key) &&
                                !m_audio->play_custom_sound(e.is_ranged ? "mob.all.ranged" : "mob.all.melee")) {
                                m_audio->play_enemy_hit();
                            }
                        }
                        const float eff_dmg = e.damage * std::max(0.30f, 1.0f - e.curse_weaken);
                        if (e.is_ranged) {
                            spawn_enemy_orb(e.pos + irr::core::vector3df(0, 1.3f, 0),
                                            target_pos + irr::core::vector3df(0, 1.0f, 0),
                                            e.cached_target_kind, e.cached_target_minion, eff_dmg);
                        } else if (e.cached_target_kind == 1) {
                            damage_player(eff_dmg, idx);
                        } else if (e.cached_target_kind == 2 && e.cached_target_minion >= 0 &&
                                   e.cached_target_minion < static_cast<int>(m_minions.size())) {
                            damage_minion(e.cached_target_minion, eff_dmg, idx);
                        }
                    }
                }
            } else {
                const irr::core::vector3df anchor = e.is_patrol ? e.patrol_anchor : e.home_pos;
                const float dx = anchor.X - e.pos.X;
                const float dz = anchor.Z - e.pos.Z;
                const float d_home = std::sqrt(dx * dx + dz * dz);
                if (d_home > 0.75f) {
                    const float pspd = eff_speed * (e.is_patrol ? 0.34f : 0.48f);
                    e.vel.X = (dx / d_home) * pspd;
                    e.vel.Z = (dz / d_home) * pspd;
                    e.model_yaw = lerp_angle(e.model_yaw, std::atan2(dx, dz), std::min(1.0f, delta * 4.5f));
                    is_moving = true;
                } else {
                    e.vel.X = move_toward_f(e.vel.X, 0.0f, 18.0f * delta);
                    e.vel.Z = move_toward_f(e.vel.Z, 0.0f, 18.0f * delta);
                }
            }

            e.pos.X += e.vel.X * delta;
            e.pos.Z += e.vel.Z * delta;
            // Separate nearby enemies so their paths do not overlap.
            for (int other_idx : m_active_enemy_indices) {
                if (other_idx == idx || other_idx < 0 || other_idx >= static_cast<int>(m_enemies.size())) continue;
                const EnemyUnit& other = m_enemies[static_cast<size_t>(other_idx)];
                if (other.dead) continue;
                float sx = e.pos.X - other.pos.X;
                float sz = e.pos.Z - other.pos.Z;
                float d2 = sx * sx + sz * sz;
                const float min_sep = 2.65f;
                if (d2 < min_sep * min_sep) {
                    if (d2 < 0.0001f) { sx = ((e.id + other.id) % 2 == 0) ? 1.0f : -1.0f; sz = 0.25f; d2 = sx * sx + sz * sz; }
                    const float d = std::sqrt(d2);
                    const float push = (min_sep - d) * 0.52f;
                    e.pos.X += (sx / d) * push;
                    e.pos.Z += (sz / d) * push;
                }
            }
            e.pos.Y = effective_ground_y(e.pos.X, e.pos.Z);
            if (e.root) e.root->setPosition(e.pos);
            if (e.anim_node) {
                const std::string locomotion_clip = is_moving ? (has_target ? "move" : "walk") : "idle";
                if (e.attack_anim_timer <= 0.0f && e.hit_flash_timer <= 0.0f)
                    play_enemy_clip(e, locomotion_clip, is_moving && !has_target ? 0.90f : 1.0f);
                const bool has_locomotion_clip = m_asset.valid && m_asset.clips.find(locomotion_clip) != m_asset.clips.end();
                const std::string attack_clip = e.is_ranged ? "attack_ranged" : "attack";
                const bool has_attack_clip = m_asset.valid && m_asset.clips.find(attack_clip) != m_asset.clips.end();
                const float yaw_deg = e.model_yaw * (180.0f / PI_F) + 180.0f;
                if (!has_locomotion_clip) {
                    e.anim_phase = std::fmod(e.anim_phase + delta * (is_moving ? 6.0f : 1.8f), TAU_F);
                    const float bob = is_moving
                        ? std::fabs(std::sin(e.anim_phase)) * 0.055f
                        : std::sin(e.anim_phase) * 0.012f;
                    const float attack_phase = clampf(1.0f - e.attack_anim_timer / 0.45f, 0.0f, 1.0f);
                    const float attack_lean = (e.attack_anim_timer > 0.0f)
                        ? std::sin(attack_phase * PI_F) * 8.0f : 0.0f;
                    const float roll = std::sin(e.anim_phase) * (is_moving ? 2.0f : 0.45f);
                    e.anim_node->setPosition(irr::core::vector3df(0.0f, e.model_base_y + bob, 0.0f));
                    e.anim_node->setRotation(compose_model_rotation(yaw_deg, m_asset, madj, -attack_lean, roll));
                } else {
                    e.anim_node->setPosition(irr::core::vector3df(0.0f, e.model_base_y, 0.0f));
                    const float attack_phase = clampf(1.0f - e.attack_anim_timer / 0.45f, 0.0f, 1.0f);
                    const float attack_lean = (!has_attack_clip && e.attack_anim_timer > 0.0f)
                        ? std::sin(attack_phase * PI_F) * 11.0f : 0.0f;
                    e.anim_node->setRotation(compose_model_rotation(yaw_deg, m_asset, madj, -attack_lean, 0.0f));
                }
            }
        }
    }

    update_projectiles_and_vfx(delta);
    update_pickups(delta);
    for (int fi = static_cast<int>(m_floating_texts.size()) - 1; fi >= 0; --fi) {
        m_floating_texts[static_cast<size_t>(fi)].age += delta;
        if (m_floating_texts[static_cast<size_t>(fi)].age >= m_floating_texts[static_cast<size_t>(fi)].duration) {
            m_floating_texts.erase(m_floating_texts.begin() + fi);
        }
    }

    m_minimap_timer += delta;
    if (m_minimap_timer >= 0.18f) {
        m_minimap_timer = 0.0f;
        refresh_minimap_blips();
    }
}

void GameWorld::update_player(float delta, const KeyBindings& keys, const bool* key_down, bool ui_blocks_world) {
    m_skull_cd = std::max(0.0f, m_skull_cd - delta);
    m_nova_cd = std::max(0.0f, m_nova_cd - delta);
    m_shield_cd = std::max(0.0f, m_shield_cd - delta);
    m_heal_cd = std::max(0.0f, m_heal_cd - delta);
    m_recall_cd = std::max(0.0f, m_recall_cd - delta);
    m_curse_cd = std::max(0.0f, m_curse_cd - delta);
    m_corpse_cd = std::max(0.0f, m_corpse_cd - delta);
    m_grip_cd = std::max(0.0f, m_grip_cd - delta);
    m_frenzy_cd = std::max(0.0f, m_frenzy_cd - delta);
    m_staff_swing_cd = std::max(0.0f, m_staff_swing_cd - delta);
    bool buff_expired = false;
    if (m_bone_shield_timer > 0.0f) {
        m_bone_shield_timer = std::max(0.0f, m_bone_shield_timer - delta);
        if (m_bone_shield_timer <= 0.0f && m_syn_magic_blood) buff_expired = true;
    }
    m_blood_frenzy_timer = std::max(0.0f, m_blood_frenzy_timer - delta);
    m_action_lock_timer = std::max(0.0f, m_action_lock_timer - delta);

    if (m_scroll_power_timer > 0.0f) {
        m_scroll_power_timer = std::max(0.0f, m_scroll_power_timer - delta);
        if (m_scroll_power_timer <= 0.0f) buff_expired = true;
    }
    if (m_scroll_armor_timer > 0.0f) {
        m_scroll_armor_timer = std::max(0.0f, m_scroll_armor_timer - delta);
        if (m_scroll_armor_timer <= 0.0f) buff_expired = true;
    }
    m_active_buff_order.erase(
        std::remove_if(m_active_buff_order.begin(), m_active_buff_order.end(), [&](const std::string& id) {
            if (id == "scroll_power") return m_scroll_power_timer <= 0.0f;
            if (id == "scroll_armor") return m_scroll_armor_timer <= 0.0f;
            if (id == "bone_shield") return m_bone_shield_timer <= 0.0f;
            if (id == "blood_frenzy") return m_blood_frenzy_timer <= 0.0f;
            return true;
        }),
        m_active_buff_order.end()
    );
    if (buff_expired) {
        apply_player_stats(false);
        reconcile_squad_caps();
    }

    if (m_bone_shield_root) {
        m_bone_shield_root->setVisible(m_bone_shield_timer > 0.0f && !m_dead);
        if (m_bone_shield_root->isVisible()) {
            m_bone_shield_root->setPosition(irr::core::vector3df(0.0f, 1.05f + std::sin(static_cast<float>(m_elapsed_sec) * 5.0f) * 0.04f, 0.34f));
        }
    }

    if (m_dead) {
        m_respawn_timer -= delta;
        if (m_player_anim && m_necro_asset.clips.count("death") > 0) {
            const ModelAdjustment p_adj = get_model_adjustment("necromancer");
            const float death_y = -m_necro_asset.death_min_y * m_player_base_scale + p_adj.ground_offset + 0.02f;
            const float fall = smoothstep_val(2.5f, 1.9f, m_respawn_timer);
            m_player_anim->setPosition(irr::core::vector3df(0.0f, lerpf(m_player_base_y, death_y, fall), 0.0f));
        }
        if (m_respawn_timer <= 0.0f) {
            m_dead = false;
            m_hp = m_max_hp;
            m_mana = m_max_mana;
            m_player_pos.set(0.0f, effective_ground_y(0.0f, 0.0f), 0.0f);
            m_player_vel.set(0, 0, 0);
            if (m_player_root) m_player_root->setPosition(m_player_pos);
            if (m_player_anim) m_player_anim->setPosition(irr::core::vector3df(0.0f, m_player_base_y, 0.0f));
            play_player_clip("idle", 1.0f, true);
            push_toast("Некромант возрождён в Святилище");
        }
        return;
    }

    const float radial_dist = std::sqrt(m_player_pos.X * m_player_pos.X + m_player_pos.Z * m_player_pos.Z);
    const bool in_safe = (radial_dist <= SAFE_ZONE_RADIUS);
    m_mana = std::min(m_max_mana, m_mana + m_mana_regen * (in_safe ? 2.2f : 1.0f) * delta);
    if (in_safe && m_hp < m_max_hp) {
        m_hp = std::min(m_max_hp, m_hp + 22.0f * delta);
    }

    const float terrain_y = WorldData::get_terrain_height(m_player_pos.X, m_player_pos.Z);
    const float water_y = WorldData::get_water_level_at(m_player_pos.X, m_player_pos.Z);
    const float water_depth = (water_y > -500.0f) ? (water_y - terrain_y) : 0.0f;
    const bool in_shallow = (!m_on_raft && water_y > -500.0f && water_depth > 0.10f && m_player_pos.Y <= water_y + 0.25f);
    m_is_swimming = (!m_on_raft && water_y > -500.0f && water_depth > 0.90f && m_player_pos.Y <= water_y + 0.15f);

    const bool jump_held = !ui_blocks_world && key_down[keys.jump] && m_portal_cast_remaining <= 0.0f;
    if (m_on_raft) {
        if (jump_held) {
            m_on_raft = false;
            if (m_raft_node) m_raft_node->setVisible(false);
            set_minions_raft_state(false);
            m_player_vel.Y = JUMP_VELOCITY * 0.9f;
            m_on_floor = false;
            cancel_fishing(false);
        } else {
            m_player_vel.Y = 0.0f;
            m_on_floor = true;
        }
    } else if (m_is_swimming) {
        if (jump_held) {
            m_player_vel.Y = JUMP_VELOCITY * 0.85f;
            m_is_swimming = false;
            m_on_floor = false;
        } else {
            m_player_vel.Y = clampf(((water_y - 0.68f) - m_player_pos.Y) * 8.5f, -5.0f, 5.0f);
        }
    } else if (m_on_floor) {
        m_player_vel.Y = jump_held ? JUMP_VELOCITY : 0.0f;
        if (jump_held) m_on_floor = false;
    } else {
        m_player_vel.Y -= GRAVITY * delta;
    }

    float fb_input = 0.0f;
    float lr_input = 0.0f;
    if (!ui_blocks_world && m_portal_cast_remaining <= 0.0f) {
        if (key_down[keys.move_forward]) fb_input += 1.0f;
        if (key_down[keys.move_back]) fb_input -= 1.0f;
        if (key_down[keys.move_right]) lr_input += 1.0f;
        if (key_down[keys.move_left]) lr_input -= 1.0f;
    }

    const irr::core::vector3df cam_fwd(std::sin(m_cam_yaw), 0.0f, std::cos(m_cam_yaw));
    const irr::core::vector3df cam_right(std::cos(m_cam_yaw), 0.0f, -std::sin(m_cam_yaw));

    irr::core::vector3df direction(0, 0, 0);
    bool is_turning = false;
    if (m_mouse_look) {
        direction = cam_fwd * fb_input + cam_right * lr_input;
    } else {
        if (std::fabs(lr_input) > 0.01f) {
            m_cam_yaw += lr_input * TURN_SPEED * delta;
            is_turning = true;
        }
        const irr::core::vector3df fwd_new(std::sin(m_cam_yaw), 0.0f, std::cos(m_cam_yaw));
        direction = fwd_new * fb_input;
    }

    if (direction.getLengthSQ() > 0.0001f) direction.normalize();
    else direction.set(0, 0, 0);

    const bool is_sprinting = !ui_blocks_world && (key_down[keys.sprint] || key_down[irr::KEY_LSHIFT] || key_down[irr::KEY_RSHIFT]);
    const float shield_boost = (m_bone_shield_timer > 0.0f)
        ? ((m_bone_shield_rank >= 3) ? 1.26f : ((m_bone_shield_rank >= 2) ? 1.22f : 1.18f))
        : 1.0f;
    const float water_mult = m_is_swimming ? 0.70f : (in_shallow ? 0.84f : 1.0f);
    const float target_speed = m_on_raft
        ? (is_sprinting ? 13.4f : 10.2f)
        : ((is_sprinting ? RUN_SPEED : WALK_SPEED) * shield_boost * water_mult);
    const bool grounded_or_swim = m_on_floor || m_is_swimming || m_on_raft;

    if (direction.getLengthSQ() > 0.0f) {
        if (grounded_or_swim) {
            m_player_vel.X = direction.X * target_speed;
            m_player_vel.Z = direction.Z * target_speed;
        } else {
            m_player_vel.X = lerpf(m_player_vel.X, direction.X * target_speed, std::min(1.0f, delta * 5.2f));
            m_player_vel.Z = lerpf(m_player_vel.Z, direction.Z * target_speed, std::min(1.0f, delta * 5.2f));
        }
        const float desired_yaw = std::atan2(direction.X, direction.Z);
        m_model_yaw = lerp_angle(m_model_yaw, desired_yaw, std::min(1.0f, delta * 14.0f));
    } else {
        if (grounded_or_swim) {
            m_player_vel.X = move_toward_f(m_player_vel.X, 0.0f, target_speed * 8.0f * delta);
            m_player_vel.Z = move_toward_f(m_player_vel.Z, 0.0f, target_speed * 8.0f * delta);
        } else {
            m_player_vel.X = move_toward_f(m_player_vel.X, 0.0f, 2.2f * delta);
            m_player_vel.Z = move_toward_f(m_player_vel.Z, 0.0f, 2.2f * delta);
        }
        if (m_mouse_look || is_turning) {
            m_model_yaw = lerp_angle(m_model_yaw, m_cam_yaw, std::min(1.0f, delta * 14.0f));
        }
    }

    // Integrate motion + slope slide + island bounds + cylinder collisions
    float nx = m_player_pos.X + m_player_vel.X * delta;
    float nz = m_player_pos.Z + m_player_vel.Z * delta;
    resolve_cylinder_collisions(nx, nz, 0.45f);

    const float nr = std::sqrt(nx * nx + nz * nz);
    if (nr > ARENA_RADIUS - 2.0f) {
        const float sc = (ARENA_RADIUS - 2.0f) / nr;
        nx *= sc;
        nz *= sc;
    }

    const float next_ground_y = effective_ground_y(nx, nz);
    const float next_water_y = WorldData::get_water_level_at(nx, nz);
    const float next_water_depth = (next_water_y > -500.0f) ? (next_water_y - next_ground_y) : 0.0f;
    m_player_pos.X = nx;
    m_player_pos.Z = nz;
    if (m_on_raft) {
        if (next_water_y < -500.0f || next_water_depth < 0.06f) {
            m_on_raft = false;
            if (m_raft_node) m_raft_node->setVisible(false);
            set_minions_raft_state(false);
            m_player_pos.Y = next_ground_y;
            m_player_vel.Y = 0.0f;
            m_on_floor = true;
            cancel_fishing(false);
            push_toast("Вы сошли с плота на берег");
        } else {
            const float bob = std::sin(static_cast<float>(m_elapsed_sec) * 2.8f) * 0.045f;
            const float pitch_w = std::sin(static_cast<float>(m_elapsed_sec) * 2.2f) * 2.1f;
            const float roll_w = std::cos(static_cast<float>(m_elapsed_sec) * 1.9f) * 1.8f;
            m_raft_pos.set(nx, next_water_y + 0.06f + bob, nz);
            m_raft_yaw = lerp_angle(m_raft_yaw, m_model_yaw, std::min(1.0f, delta * 9.0f));
            m_player_pos.Y = next_water_y + 0.21f + bob;
            m_player_vel.Y = 0.0f;
            m_on_floor = true;
            m_is_swimming = false;
            if (m_raft_node) {
                m_raft_node->setVisible(true);
                m_raft_node->setPosition(m_raft_pos);
                m_raft_node->setRotation(irr::core::vector3df(pitch_w, m_raft_yaw * (180.0f / PI_F), roll_w));
            }
        }
    } else if (m_is_swimming) {
        m_player_pos.Y += m_player_vel.Y * delta;
        if (m_player_pos.Y < next_ground_y) m_player_pos.Y = next_ground_y;
        m_on_floor = false;
    } else if (m_on_floor) {
        m_player_pos.Y = next_ground_y;
        m_player_vel.Y = 0.0f;
    } else {
        m_player_pos.Y += m_player_vel.Y * delta;
        if (m_player_pos.Y <= next_ground_y + 0.03f && m_player_vel.Y <= 0.0f) {
            m_player_pos.Y = next_ground_y;
            m_player_vel.Y = 0.0f;
            m_on_floor = true;
        }
    }
    if (!m_on_raft && m_raft_node && m_raft_node->isVisible()) {
        m_raft_node->setVisible(false);
    }

    if (m_player_root) m_player_root->setPosition(m_player_pos);
    if (m_player_visual) m_player_visual->setRotation(irr::core::vector3df(0.0f, m_model_yaw * (180.0f / PI_F) + 180.0f, 0.0f));

    const float horiz_spd = std::sqrt(m_player_vel.X * m_player_vel.X + m_player_vel.Z * m_player_vel.Z);
    const bool airborne_now = (!m_on_floor && !m_is_swimming && !m_on_raft);
    if (m_was_airborne && !airborne_now) m_landing_squash = 0.16f;
    m_was_airborne = airborne_now;
    m_landing_squash = std::max(0.0f, m_landing_squash - delta);

    if (m_fishing_phase != FishingPhase::Idle && (horiz_spd > 0.35f || airborne_now || m_is_swimming || m_portal_cast_remaining > 0.0f)) {
        if (m_auto_fishing_enabled) {
            m_auto_fishing_enabled = false;
            m_auto_fishing_restart_timer = 0.0f;
        }
        cancel_fishing(true);
    }

    if (m_on_raft && horiz_spd > 0.7f) {
        m_raft_wake_timer -= delta;
        if (m_raft_wake_timer <= 0.0f) {
            m_raft_wake_timer = 0.28f;
            m_raft_audio_timer -= 0.28f;
            if (m_raft_audio_timer <= 0.0f) {
                m_raft_audio_timer = 1.8f;
                if (m_audio) m_audio->play_raft_move();
            }
            const float wake_x = m_player_pos.X - std::sin(m_raft_yaw) * 1.15f;
            const float wake_z = m_player_pos.Z - std::cos(m_raft_yaw) * 1.15f;
            spawn_pulse_ring(irr::core::vector3df(wake_x, next_water_y + 0.04f, wake_z), color_f(0.68f, 0.94f, 1.0f, 0.62f), 2.5f);
        }
    } else {
        m_raft_audio_timer = 0.0f;
    }

    if ((m_is_swimming || in_shallow) && horiz_spd > 0.6f) {
        m_water_ripple_timer -= delta;
        if (m_water_ripple_timer <= 0.0f) {
            m_water_ripple_timer = m_is_swimming ? 0.34f : 0.42f;
            spawn_pulse_ring(irr::core::vector3df(m_player_pos.X, water_y + 0.04f, m_player_pos.Z), color_f(0.55f, 0.90f, 0.98f, 0.55f), 2.2f);
        }
    }

    if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
        if (m_enemies[static_cast<size_t>(m_selected_enemy_idx)].pos.getDistanceFromSQ(m_player_pos) > 3025.0f) {
            m_selected_enemy_idx = -1;
        }
    }

    // Automatic staff melee / necrotic bolt combat when auto-attack is enabled (or low mana)
    if (m_auto_attack_enabled && !in_safe && m_fishing_phase == FishingPhase::Idle &&
        m_staff_swing_cd <= 0.0f && m_action_lock_timer <= 0.0f && m_portal_cast_remaining <= 0.0f) {
        float frenzy_mult = 1.0f;
        if (m_blood_frenzy_timer > 0.0f) {
            frenzy_mult += (m_blood_frenzy_rank >= 3) ? 0.45f : ((m_blood_frenzy_rank == 2) ? 0.35f : 0.25f);
        }
        int melee_idx = -1;
        if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
            const EnemyUnit& sel = m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
            const float reach = 3.35f + sel.tier_scale * 0.45f;
            if (!sel.dead && !sel.is_culled && sel.pos.getDistanceFromSQ(m_player_pos) <= reach * reach) {
                melee_idx = m_selected_enemy_idx;
            }
        }
        if (melee_idx < 0) {
            melee_idx = nearest_enemy_within(m_player_pos, 3.35f);
        }
        if (melee_idx >= 0) {
            const EnemyUnit& tgt = m_enemies[static_cast<size_t>(melee_idx)];
            m_model_yaw = std::atan2(tgt.pos.X - m_player_pos.X, tgt.pos.Z - m_player_pos.Z);
            if (m_player_visual) m_player_visual->setRotation(irr::core::vector3df(0.0f, m_model_yaw * (180.0f / PI_F) + 180.0f, 0.0f));
            m_staff_swing_cd = 1.05f / frenzy_mult;
            m_action_lock_timer = 0.36f;
            play_player_clip("attack", 1.35f, true);
            const bool is_crit = (m_spell_crit_chance > 0.0f && randf01() < m_spell_crit_chance);
            if (m_audio && !m_audio->play_custom_sound("necromancer.auto_attack")) m_audio->play_staff_hit(is_crit);
            const float staff_dmg = static_cast<float>(m_staff_attack_damage) * (is_crit ? m_crit_damage_mult : 1.0f);
            spawn_pulse_ring(tgt.pos, color_f(0.92f, 0.88f, 0.72f), 1.35f);
            damage_enemy(melee_idx, staff_dmg, 0, is_crit);
        } else if (horiz_spd < 1.5f) {
            int ranged_idx = -1;
            if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
                const EnemyUnit& sel = m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
                if (!sel.dead && !sel.is_culled && sel.pos.getDistanceFromSQ(m_player_pos) <= 22.0f * 22.0f) {
                    ranged_idx = m_selected_enemy_idx;
                }
            }
            if (ranged_idx >= 0) {
                const EnemyUnit& tgt = m_enemies[static_cast<size_t>(ranged_idx)];
                m_model_yaw = std::atan2(tgt.pos.X - m_player_pos.X, tgt.pos.Z - m_player_pos.Z);
                if (m_player_visual) m_player_visual->setRotation(irr::core::vector3df(0.0f, m_model_yaw * (180.0f / PI_F) + 180.0f, 0.0f));
                m_staff_swing_cd = 1.25f / frenzy_mult;
                m_action_lock_timer = 0.32f;
                play_player_clip("attack", 1.25f, true);
                if (m_audio && !m_audio->play_custom_sound("necromancer.auto_attack")) m_audio->play_bolt_shot();
                const bool is_crit = (m_spell_crit_chance > 0.0f && randf01() < m_spell_crit_chance);
                const float bolt_dmg = static_cast<float>(m_staff_attack_damage) * 0.75f * (is_crit ? m_crit_damage_mult : 1.0f);
                const irr::core::vector3df sp = m_player_pos + irr::core::vector3df(0.0f, 1.35f, 0.0f);
                const irr::core::vector3df ep = tgt.pos + irr::core::vector3df(0.0f, tgt.target_height * tgt.tier_scale * 0.5f, 0.0f);
                irr::scene::ISceneNode* bn = m_smgr ? m_smgr->addMeshSceneNode(create_sphere_mesh(0.14f, 8, color_f(0.42f, 0.92f, 0.74f), true)) : nullptr;
                if (bn) {
                    bn->getMaterial(0).EmissiveColor = color_f(0.28f, 0.85f, 0.65f);
                    bn->setPosition(sp);
                }
                const float dist = sp.getDistanceFrom(ep);
                m_projectiles.push_back({bn, sp, ep, 0.0f, clampf(dist / 36.0f, 0.14f, 0.65f), 3, ranged_idx, -1, false, bolt_dmg, is_crit});
            }
        }
    }

    if (m_player_anim) {
        const ModelAdjustment p_adj = get_model_adjustment("necromancer");
        float target_pitch = 0.0f;
        float target_y_off = 0.0f;
        irr::core::vector3df target_sm(1, 1, 1);
        if (m_on_raft) {
            target_pitch = 0.0f;
            target_y_off = 0.0f;
            target_sm.set(1, 1, 1);
        } else if (m_is_swimming) {
            target_pitch = (horiz_spd > 0.4f) ? 14.0f : 4.5f;
            target_y_off = std::sin(static_cast<float>(m_elapsed_sec) * 6.0f) * 0.06f;
        } else if (airborne_now) {
            target_pitch = clampf(-m_player_vel.Y * 1.15f, -10.0f, 8.0f);
            const float st = clampf(std::fabs(m_player_vel.Y) / JUMP_VELOCITY, 0.0f, 1.0f) * 0.05f;
            target_sm.set(1.0f - st * 0.4f, 1.0f + st, 1.0f - st * 0.4f);
        } else if (m_landing_squash > 0.0f) {
            const float sq = m_landing_squash / 0.16f;
            target_sm.set(1.0f + sq * 0.06f, 1.0f - sq * 0.10f, 1.0f + sq * 0.06f);
        }
        m_player_anim->setRotation(compose_model_rotation(0.0f, m_necro_asset, p_adj, target_pitch, 0.0f));
        m_player_anim->setPosition(irr::core::vector3df(0.0f, m_player_base_y + target_y_off, 0.0f));
        m_player_anim->setScale(target_sm * m_player_base_scale);

        if (m_fishing_phase != FishingPhase::Idle) {
            play_player_clip("idle", 0.85f);
        } else if (m_action_lock_timer <= 0.0f) {
            if (m_on_raft) {
                play_player_clip("idle", 0.90f);
            } else if (airborne_now) {
                play_player_clip((horiz_spd > 1.4f) ? "run" : "idle", (horiz_spd > 1.4f) ? 0.50f : 0.65f);
            } else if (m_is_swimming) {
                play_player_clip((horiz_spd > 0.4f) ? "run" : "idle", (horiz_spd > 0.4f) ? 0.85f : 0.75f);
            } else if (horiz_spd <= 0.35f) {
                play_player_clip(is_turning ? "walk" : "idle", is_turning ? 0.9f : 1.0f);
            } else if (is_sprinting || horiz_spd > 8.6f) {
                play_player_clip("run", clampf(horiz_spd / 7.2f, 0.85f, 1.55f));
            } else {
                play_player_clip("walk", clampf(horiz_spd / 4.2f, 0.85f, 1.65f));
            }
        }
        const bool missing_idle = m_necro_asset.clips.count("idle") == 0;
        const bool missing_walk = m_necro_asset.clips.count("walk") == 0 && m_necro_asset.clips.count("run") == 0;
        if (!m_on_raft && (missing_idle || (horiz_spd > 0.35f && missing_walk))) {
            m_player_anim_phase = std::fmod(m_player_anim_phase + delta * (horiz_spd > 0.35f ? 7.0f : 1.8f), TAU_F);
            const float bob = horiz_spd > 0.35f ? std::fabs(std::sin(m_player_anim_phase)) * 0.025f : std::sin(m_player_anim_phase) * 0.012f;
            m_player_anim->setPosition(irr::core::vector3df(0.0f, m_player_base_y + target_y_off + bob, 0.0f));
            m_player_anim->setRotation(compose_model_rotation(0.0f, m_necro_asset, p_adj, target_pitch, std::sin(m_player_anim_phase) * 1.8f));
        }
    }
}

void GameWorld::update_camera(float delta) {
    if (!m_camera) return;
    const float target_y = m_player_pos.Y + 1.65f;
    if (!m_cam_y_init || std::fabs(target_y - m_cam_smooth_y) > 4.0f) {
        m_cam_smooth_y = target_y;
        m_cam_y_init = true;
    } else {
        m_cam_smooth_y = lerpf(m_cam_smooth_y, target_y, std::min(1.0f, delta * 16.0f));
    }
    m_current_zoom = lerpf(m_current_zoom, m_target_zoom, std::min(1.0f, delta * 14.0f));

    if (!m_orbit_look && !m_mouse_look && std::hypot(m_player_vel.X, m_player_vel.Z) > 0.4f) {
        m_orbit_offset_yaw = lerp_angle(m_orbit_offset_yaw, 0.0f, std::min(1.0f, delta * 7.5f));
    }

    const float view_yaw = m_cam_yaw + m_orbit_offset_yaw;
    const irr::core::vector3df pivot(m_player_pos.X, m_cam_smooth_y, m_player_pos.Z);
    const irr::core::vector3df cam_fwd(std::sin(view_yaw), 0.0f, std::cos(view_yaw));
    const float horiz_d = std::cos(m_cam_pitch) * m_current_zoom;
    const float vert_d = -std::sin(m_cam_pitch) * m_current_zoom;
    irr::core::vector3df cam_pos = pivot - cam_fwd * horiz_d + irr::core::vector3df(0.0f, vert_d, 0.0f);

    // Prevent camera from clipping below terrain surface
    const float cam_ground = WorldData::get_terrain_height(cam_pos.X, cam_pos.Z) + 0.55f;
    if (cam_pos.Y < cam_ground) cam_pos.Y = cam_ground;

    m_camera->setPosition(cam_pos);
    m_camera->setTarget(pivot);
}

void GameWorld::set_mouse_look(bool active) {
    if (active && !m_mouse_look && std::fabs(m_orbit_offset_yaw) > 0.0001f) {
        m_cam_yaw += m_orbit_offset_yaw;
        m_orbit_offset_yaw = 0.0f;
    }
    m_mouse_look = active;
}

void GameWorld::set_orbit_look(bool active) {
    m_orbit_look = active;
}

void GameWorld::on_mouse_delta(float dx, float dy) {
    if (!m_mouse_look && !m_orbit_look) return;
    if (m_mouse_look) {
        m_cam_yaw += dx * 0.0045f;
    } else if (m_orbit_look) {
        m_orbit_offset_yaw += dx * 0.0045f;
    }
    m_cam_pitch = clampf(m_cam_pitch - dy * 0.0035f, -1.05f, 0.28f);
}

void GameWorld::on_mouse_wheel(float wheel_delta) {
    if (wheel_delta > 0.0f) m_target_zoom = std::max(3.2f, m_target_zoom - 0.95f);
    else if (wheel_delta < 0.0f) m_target_zoom = std::min(22.0f, m_target_zoom + 0.95f);
}

void GameWorld::handle_world_left_click(int screen_x, int screen_y) {
    if (!m_smgr || !m_camera) return;
    const irr::core::line3df ray = m_smgr->getSceneCollisionManager()->getRayFromScreenCoordinates(
        irr::core::position2di(screen_x, screen_y), m_camera
    );

    float best_t = 65.0f;
    int hit_kind = 0; // 1=merchant, 2=pickup, 3=enemy, 4=minion, 5=quest_npc, 6=angler_npc
    int hit_idx = -1;

    // 1. Quartermaster Morgain NPC
    {
        const float t = ray_sphere_t(ray, m_merchant_pos + irr::core::vector3df(0.0f, 1.15f, 0.0f), 1.35f);
        if (t >= 0.0f && t < best_t) {
            best_t = t;
            hit_kind = 1;
        }
    }

    // 1b. Quest Giver NPC
    {
        const float t = ray_sphere_t(ray, m_quest_npc_pos + irr::core::vector3df(0.0f, 1.15f, 0.0f), 1.40f);
        if (t >= 0.0f && t < best_t) {
            best_t = t;
            hit_kind = 5;
        }
    }

    // 1c. Old Angler Trainer NPC
    {
        const float t = ray_sphere_t(ray, m_angler_npc_pos + irr::core::vector3df(0.0f, 1.15f, 0.0f), 1.45f);
        if (t >= 0.0f && t < best_t) {
            best_t = t;
            hit_kind = 6;
        }
    }

    // 2. Loot pickups
    for (int i = 0; i < static_cast<int>(m_pickups.size()); ++i) {
        const auto& pk = m_pickups[static_cast<size_t>(i)];
        if (pk.collected) continue;
        const float t = ray_sphere_t(ray, pk.pos + irr::core::vector3df(0.0f, 0.5f, 0.0f), 1.0f);
        if (t >= 0.0f && t < best_t) {
            best_t = t;
            hit_kind = 2;
            hit_idx = i;
        }
    }

    // 3. Active enemies
    for (int idx : m_active_enemy_indices) {
        if (idx < 0 || idx >= static_cast<int>(m_enemies.size())) continue;
        const EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        if (e.dead || e.is_culled) continue;
        const float h = e.target_height * e.tier_scale;
        const float r = clampf(0.65f * e.tier_scale, 0.5f, 1.6f);
        const float t = ray_sphere_t(ray, e.pos + irr::core::vector3df(0.0f, h * 0.5f, 0.0f), r);
        if (t >= 0.0f && t < best_t) {
            best_t = t;
            hit_kind = 3;
            hit_idx = idx;
        }
    }

    // 4. Living minions (lowest click priority)
    if (hit_kind == 0) {
        for (int i = 0; i < static_cast<int>(m_minions.size()); ++i) {
            const MinionUnit& u = m_minions[static_cast<size_t>(i)];
            const float t = ray_sphere_t(ray, u.pos + irr::core::vector3df(0.0f, 0.72f, 0.0f), 0.75f);
            if (t >= 0.0f && t < best_t) {
                best_t = t;
                hit_kind = 4;
                hit_idx = u.id;
            }
        }
    }

    if (hit_kind == 1) {
        m_shop_open_req = true;
    } else if (hit_kind == 5) {
        if (!is_near_quest_npc()) {
            push_toast("Подойдите ближе к Хранителю Заветов!");
        } else {
            m_quest_open_req = true;
        }
    } else if (hit_kind == 6) {
        if (!is_near_angler_npc()) {
            push_toast("Подойдите ближе к Старому Рыболову!");
        } else {
            m_angler_open_req = true;
        }
    } else if (hit_kind == 2 && hit_idx >= 0) {
        if (m_pickups[static_cast<size_t>(hit_idx)].pos.getDistanceFromSQ(m_player_pos) > 256.0f) {
            push_toast("Подойдите ближе, чтобы забрать трофей!");
        } else {
            collect_pickup(static_cast<size_t>(hit_idx));
        }
    } else if (hit_kind == 3 && hit_idx >= 0) {
        m_selected_enemy_idx = hit_idx;
    } else if (hit_kind == 4 && hit_idx > 0) {
        select_minion(hit_idx);
    }
}

void GameWorld::cycle_visible_target() {
    const float vis_yaw = m_cam_yaw + m_orbit_offset_yaw;
    const float cam_fx = std::sin(vis_yaw);
    const float cam_fz = std::cos(vis_yaw);
    struct TargetCand {
        int idx;
        float dist_sq;
        float screen_ang;
    };
    std::vector<TargetCand> forward_cands;
    std::vector<TargetCand> fallback_cands;
    for (int idx : m_active_enemy_indices) {
        if (idx < 0 || idx >= static_cast<int>(m_enemies.size())) continue;
        const EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        if (e.dead || e.is_culled) continue;
        const float dx = e.pos.X - m_player_pos.X;
        const float dz = e.pos.Z - m_player_pos.Z;
        const float d_sq = dx * dx + dz * dz;
        if (d_sq > 42.0f * 42.0f) continue;
        const float dist = std::sqrt(std::max(0.001f, d_sq));
        const float fwd = (dx * cam_fx + dz * cam_fz) / dist;
        const float right = (dx * cam_fz - dz * cam_fx) / dist;
        const float ang = std::atan2(right, fwd);
        fallback_cands.push_back({idx, d_sq, ang});
        if (fwd >= 0.20f) {
            forward_cands.push_back({idx, d_sq, ang});
        }
    }
    auto& pool = forward_cands.empty() ? fallback_cands : forward_cands;
    if (pool.empty()) {
        push_toast("Нет видимых врагов для переключения [Tab]");
        return;
    }
    std::sort(pool.begin(), pool.end(), [](const TargetCand& a, const TargetCand& b) {
        if (std::fabs(a.dist_sq - b.dist_sq) > 12.0f) return a.dist_sq < b.dist_sq;
        return a.screen_ang < b.screen_ang;
    });
    int next_pos = 0;
    for (size_t i = 0; i < pool.size(); ++i) {
        if (pool[i].idx == m_selected_enemy_idx) {
            next_pos = static_cast<int>((i + 1) % pool.size());
            break;
        }
    }
    m_selected_enemy_idx = pool[static_cast<size_t>(next_pos)].idx;
    if (m_audio) m_audio->play_ui_click();
}

void GameWorld::select_minion(int minion_id) {
    m_selected_minion_id = (m_selected_minion_id == minion_id) ? -1 : minion_id;
}

void GameWorld::command_minions_attack() {
    if (m_dead) return;
    if (m_minions.empty()) {
        push_toast("Нет призванных миньонов!");
        return;
    }
    if (m_selected_enemy_idx < 0 || m_selected_enemy_idx >= static_cast<int>(m_enemies.size())) {
        push_toast("Сначала выберите цель (ЛКМ по врагу)!");
        return;
    }
    const EnemyUnit& tgt = m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
    if (tgt.dead || tgt.is_culled) {
        push_toast("Выбранная цель мертва или вне зоны видимости!");
        return;
    }
    if (tgt.pos.getDistanceFromSQ(m_player_pos) > 52.0f * 52.0f) {
        push_toast("Цель слишком далеко для атаки!");
        return;
    }
    m_forced_target_enemy_idx = m_selected_enemy_idx;
    m_minion_command_mode = MinionCommandMode::FocusTarget;
    for (auto& u : m_minions) {
        u.cached_target_idx = m_forced_target_enemy_idx;
        u.ai_timer = 0.0f;
    }
    spawn_pulse_ring(tgt.pos, color_f(0.98f, 0.28f, 0.22f), 1.45f);
    push_toast("Миньоны атакуют: " + tgt.enemy_name);
}

void GameWorld::set_minion_command_mode(MinionCommandMode mode) {
    if (mode == MinionCommandMode::FocusTarget) {
        command_minions_attack();
        return;
    }
    if (m_dead) return;

    m_minion_command_mode = mode;
    m_forced_target_enemy_idx = -1;
    for (auto& u : m_minions) {
        u.cached_target_idx = -1;
        u.ai_timer = 0.0f;
        u.pending_target_idx = -1;
        u.windup_timer = 0.0f;
    }
    if (m_audio) m_audio->play_ui_click();

    if (mode == MinionCommandMode::AutoAggro) {
        push_toast(m_minions.empty()
            ? "Режим миньонов: Автоагрессия (призовите отряд)"
            : "Режим миньонов: Автоагрессия — каждый атакует ближайшего врага");
    } else if (mode == MinionCommandMode::DefendNecromancer) {
        push_toast(m_minions.empty()
            ? "Режим миньонов: Защита некроманта (призовите отряд)"
            : "Режим миньонов: Защита — атакуют только врагов, нацеленных на вас");
    } else {
        push_toast(m_minions.empty()
            ? "Режим миньонов: Бездействие (призовите отряд)"
            : "Режим миньонов: Бездействие — следуют за некромантом и не атакуют");
    }
}

void GameWorld::update_minions(float delta) {
    if (m_on_raft) return;
    const float p_yaw = m_model_yaw;
    const float pr_sq = m_player_pos.X * m_player_pos.X + m_player_pos.Z * m_player_pos.Z;
    const bool in_safe = (pr_sq <= SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS);

    if (m_forced_target_enemy_idx >= 0) {
        if (m_forced_target_enemy_idx >= static_cast<int>(m_enemies.size()) ||
            m_enemies[static_cast<size_t>(m_forced_target_enemy_idx)].dead ||
            m_enemies[static_cast<size_t>(m_forced_target_enemy_idx)].is_culled ||
            m_enemies[static_cast<size_t>(m_forced_target_enemy_idx)].pos.getDistanceFromSQ(m_player_pos) > 52.0f * 52.0f) {
            m_forced_target_enemy_idx = -1;
            m_minion_command_mode = MinionCommandMode::AutoAggro;
        }
    }

    const int legion_rank = get_talent_rank("legion");
    const float move_speed_mult = 1.0f + static_cast<float>(m_skeletal_swiftness_rank) * 0.12f;
    float atk_speed_mult = 1.0f + static_cast<float>(m_skeletal_swiftness_rank) * 0.10f + ((legion_rank > 0) ? 0.15f : 0.0f);
    float frenzy_lifesteal = 0.0f;
    if (m_blood_frenzy_timer > 0.0f) {
        atk_speed_mult += (m_blood_frenzy_rank >= 3) ? 0.45f : ((m_blood_frenzy_rank == 2) ? 0.35f : 0.25f);
        frenzy_lifesteal = 0.15f;
    }

    std::vector<int> melee_slot_total(m_enemies.size(), 0);
    std::vector<int> ranged_slot_total(m_enemies.size(), 0);
    std::vector<int> minion_slot_idx(m_minions.size(), 0);

    for (size_t i = 0; i < m_minions.size(); ++i) {
        MinionUnit& u = m_minions[i];
        const bool is_ranged = (u.unit_type == "mage" || u.unit_type == "crossbow");
        const float search_lim = is_ranged ? 17.5f : 14.5f;
        const float combat_leash_sq = 28.0f * 28.0f;

        u.attack_cooldown = std::max(0.0f, u.attack_cooldown - delta);
        u.action_lock_timer = std::max(0.0f, u.action_lock_timer - delta);
        u.clip_hold_timer = std::max(0.0f, u.clip_hold_timer - delta);
        u.ai_timer -= delta;

        if (m_minion_command_mode == MinionCommandMode::FollowOnly) {
            u.cached_target_idx = -1;
            u.pending_target_idx = -1;
            u.windup_timer = 0.0f;
        } else if (m_minion_command_mode == MinionCommandMode::DefendNecromancer) {
            if (u.cached_target_idx >= 0) {
                const EnemyUnit& current = m_enemies[static_cast<size_t>(u.cached_target_idx)];
                if (current.dead || current.is_culled ||
                    (current.cached_target_kind != 1 && current.player_threat_memory_timer <= 0.0f) ||
                    current.pos.getDistanceFromSQ(m_player_pos) > combat_leash_sq) {
                    u.cached_target_idx = -1;
                }
            }
            if (!in_safe && u.cached_target_idx < 0 && u.ai_timer <= 0.0f) {
                u.ai_timer = 0.22f;
                int best_enemy = -1;
                float best_dist_sq = combat_leash_sq;
                for (int enemy_idx : m_active_enemy_indices) {
                    if (enemy_idx < 0 || enemy_idx >= static_cast<int>(m_enemies.size())) continue;
                    const EnemyUnit& enemy = m_enemies[static_cast<size_t>(enemy_idx)];
                    if (enemy.dead || enemy.is_culled ||
                        (enemy.cached_target_kind != 1 && enemy.player_threat_memory_timer <= 0.0f)) continue;
                    if (enemy.pos.getDistanceFromSQ(m_player_pos) > combat_leash_sq) continue;
                    const float dist_sq = enemy.pos.getDistanceFromSQ(u.pos);
                    if (dist_sq < best_dist_sq) {
                        best_dist_sq = dist_sq;
                        best_enemy = enemy_idx;
                    }
                }
                u.cached_target_idx = best_enemy;
            }
        } else if (m_forced_target_enemy_idx >= 0) {
            u.cached_target_idx = m_forced_target_enemy_idx;
        } else if (in_safe) {
            u.cached_target_idx = -1;
        } else {
            if (u.cached_target_idx >= 0) {
                if (u.cached_target_idx >= static_cast<int>(m_enemies.size()) ||
                    m_enemies[static_cast<size_t>(u.cached_target_idx)].dead ||
                    m_enemies[static_cast<size_t>(u.cached_target_idx)].is_culled ||
                    m_enemies[static_cast<size_t>(u.cached_target_idx)].pos.getDistanceFromSQ(m_player_pos) > combat_leash_sq) {
                    u.cached_target_idx = -1;
                }
            }
            if (u.cached_target_idx < 0 && u.ai_timer <= 0.0f) {
                u.ai_timer = 0.22f;
                u.cached_target_idx = nearest_enemy_within(u.pos, search_lim);
                if (u.cached_target_idx < 0) {
                    u.cached_target_idx = nearest_enemy_within(m_player_pos, search_lim);
                }
            }
        }

        if (u.cached_target_idx >= 0 && u.cached_target_idx < static_cast<int>(m_enemies.size())) {
            const size_t ti = static_cast<size_t>(u.cached_target_idx);
            if (is_ranged) minion_slot_idx[i] = ranged_slot_total[ti]++;
            else minion_slot_idx[i] = melee_slot_total[ti]++;
        }
    }

    std::vector<bool> want_run_arr(m_minions.size(), false);

    for (size_t i = 0; i < m_minions.size(); ++i) {
        MinionUnit& u = m_minions[i];
        if (u.hp <= 0.0f) continue;

        if (u.ring_node) {
            const bool is_sel = (u.id == m_selected_minion_id);
            u.ring_node->setScale(is_sel ? irr::core::vector3df(1.38f, 0.24f, 1.38f) : irr::core::vector3df(1.0f, 0.16f, 1.0f));
        }

        if (u.hp < u.max_hp) {
            float regen = in_safe ? 14.0f : 0.0f;
            if (m_grave_resilience_rank > 0) {
                regen += u.max_hp * (0.02f * static_cast<float>(m_grave_resilience_rank));
            }
            if (regen > 0.0f) {
                u.hp = std::min(u.max_hp, u.hp + regen * delta);
            }
        }

        if (u.windup_timer > 0.0f) {
            u.windup_timer = std::max(0.0f, u.windup_timer - delta);
            if (u.windup_timer <= 0.0f && u.pending_target_idx >= 0 && u.pending_target_idx < static_cast<int>(m_enemies.size())) {
                EnemyUnit& tgt = m_enemies[static_cast<size_t>(u.pending_target_idx)];
                if (!tgt.dead) {
                    const bool m_crit = (u.crit_chance > 0.0f && randf01() < u.crit_chance);
                    const float eff_hit = u.damage * (m_crit ? m_crit_damage_mult : 1.0f);
                    if (u.unit_type == "mage") {
                        spawn_minion_proj(u.pos + irr::core::vector3df(0, 0.92f, 0), tgt.pos + irr::core::vector3df(0, 0.85f, 0), color_f(0.75f, 0.52f, 0.99f), false, u.pending_target_idx, eff_hit);
                        if (m_audio && !m_audio->play_custom_sound("skeleton_mage.cast")) m_audio->play_minion_hit(true);
                    } else if (u.unit_type == "crossbow") {
                        spawn_minion_proj(u.pos + irr::core::vector3df(0, 0.92f, 0), tgt.pos + irr::core::vector3df(0, 0.85f, 0), color_f(0.18f, 0.88f, 0.72f), true, u.pending_target_idx, eff_hit);
                        if (m_audio && !m_audio->play_custom_sound("skeleton_crossbow.shot")) m_audio->play_bolt_shot();
                    } else if (u.pos.getDistanceFrom(tgt.pos) <= u.attack_range + 1.35f) {
                        damage_enemy(u.pending_target_idx, eff_hit, 1, m_crit);
                        if (m_audio) {
                            const std::string sound_key = (u.unit_type == "tank") ? "skeleton_tank.melee" : "skeleton_minion.melee";
                            if (!m_audio->play_custom_sound(sound_key)) m_audio->play_minion_hit(false);
                        }
                        float total_dealt = eff_hit;
                        if (legion_rank > 0) {
                            const float cleave_dmg = eff_hit * 0.40f;
                            for (int oidx : m_active_enemy_indices) {
                                if (oidx == u.pending_target_idx || oidx < 0 || oidx >= static_cast<int>(m_enemies.size())) continue;
                                EnemyUnit& other = m_enemies[static_cast<size_t>(oidx)];
                                if (!other.dead && other.pos.getDistanceFromSQ(tgt.pos) <= 3.4f * 3.4f) {
                                    damage_enemy(oidx, cleave_dmg, 1, false);
                                    total_dealt += cleave_dmg;
                                }
                            }
                        }
                        if (!m_dead && m_minion_vampirism_ratio > 0.0f) {
                            m_hp = std::min(m_max_hp, m_hp + total_dealt * m_minion_vampirism_ratio);
                        }
                        const float self_leech = u.lifesteal_ratio + frenzy_lifesteal;
                        if (self_leech > 0.0f) {
                            u.hp = std::min(u.max_hp, u.hp + total_dealt * self_leech);
                        }
                    }
                }
                u.pending_target_idx = -1;
            }
        }

        const bool is_ranged = (u.unit_type == "mage" || u.unit_type == "crossbow");
        const irr::core::vector3df slot_offset(
            std::sin(p_yaw) * u.form_local_z + std::cos(p_yaw) * u.form_local_x,
            0.0f,
            std::cos(p_yaw) * u.form_local_z - std::sin(p_yaw) * u.form_local_x
        );
        const irr::core::vector3df formation_pos = m_player_pos + slot_offset;
        irr::core::vector3df desired_pos = formation_pos;
        bool want_run = false;
        bool should_move = false;
        float desired_move_speed = u.move_speed * move_speed_mult;
        const float eff_run_speed = u.run_speed * move_speed_mult;

        if (u.cached_target_idx >= 0 && u.action_lock_timer <= 0.0f) {
            const EnemyUnit& tgt = m_enemies[static_cast<size_t>(u.cached_target_idx)];
            const size_t ti = static_cast<size_t>(u.cached_target_idx);
            const int total_slots = std::max(1, is_ranged ? ranged_slot_total[ti] : melee_slot_total[ti]);
            const int my_slot = minion_slot_idx[i];

            float base_ang = std::atan2(m_player_pos.Z - tgt.pos.Z, m_player_pos.X - tgt.pos.X);
            if (is_ranged) {
                const float arc_span = std::min(1.8f, static_cast<float>(total_slots - 1) * 0.42f);
                const float t_ang = (total_slots <= 1) ? 0.0f : ((static_cast<float>(my_slot) / static_cast<float>(total_slots - 1)) - 0.5f) * arc_span;
                const float surround_ang = base_ang + t_ang;
                const float surround_r = std::max(6.2f, u.attack_range * 0.72f);
                desired_pos.set(tgt.pos.X + std::cos(surround_ang) * surround_r, tgt.pos.Y, tgt.pos.Z + std::sin(surround_ang) * surround_r);
            } else {
                const float step = TAU_F / static_cast<float>(total_slots);
                const float role_bias = (u.unit_type == "tank") ? 0.0f : 0.35f;
                const float surround_ang = base_ang + role_bias + static_cast<float>(my_slot) * step;
                const float surround_r = std::max(1.30f, u.attack_range * 0.74f + (tgt.tier_scale - 1.0f) * 0.45f);
                desired_pos.set(tgt.pos.X + std::cos(surround_ang) * surround_r, tgt.pos.Y, tgt.pos.Z + std::sin(surround_ang) * surround_r);
            }

            const float dx = tgt.pos.X - u.pos.X;
            const float dz = tgt.pos.Z - u.pos.Z;
            const float d_tgt = std::sqrt(dx * dx + dz * dz);
            const float d_slot = std::hypot(desired_pos.X - u.pos.X, desired_pos.Z - u.pos.Z);
            if (d_tgt <= u.attack_range && (is_ranged || d_slot <= 1.25f || u.attack_cooldown <= 0.15f)) {
                u.model_yaw = lerp_angle(u.model_yaw, std::atan2(dx, dz), std::min(1.0f, delta * 12.0f));
                if (u.attack_cooldown <= 0.0f) {
                    u.attack_cooldown = u.attack_interval / atk_speed_mult;
                    u.action_lock_timer = 0.52f;
                    u.windup_timer = 0.24f;
                    u.pending_target_idx = u.cached_target_idx;
                    play_minion_clip(u, is_ranged ? "attack_ranged" : "attack", 1.25f * atk_speed_mult, true);
                } else if (!is_ranged && d_slot > 0.65f && u.attack_cooldown > 0.25f) {
                    want_run = false;
                    should_move = true;
                }
            } else {
                want_run = (d_tgt > (is_ranged ? u.attack_range + 1.8f : 2.8f));
                desired_move_speed = want_run ? eff_run_speed : (u.move_speed * move_speed_mult);
                should_move = true;
            }
        } else if (u.action_lock_timer <= 0.0f) {
            const float d_slot = std::hypot(formation_pos.X - u.pos.X, formation_pos.Z - u.pos.Z);
            const float start_thresh = (u.cur_clip == "idle" || u.cur_clip.empty()) ? 1.05f : 0.45f;
            if (d_slot > 55.0f) {
                u.pos.set(formation_pos.X, effective_ground_y(formation_pos.X, formation_pos.Z), formation_pos.Z);
                u.vel.set(0, 0, 0);
            } else if (d_slot > start_thresh) {
                want_run = (d_slot > 2.4f) || (u.cur_clip == "run" && d_slot > 1.35f);
                desired_move_speed = want_run ? eff_run_speed : clampf(d_slot * 4.2f, 4.4f, u.move_speed * move_speed_mult);
                should_move = true;
            } else {
                u.model_yaw = lerp_angle(u.model_yaw, p_yaw, std::min(1.0f, delta * 6.0f));
            }
        }

        want_run_arr[i] = want_run;

        if (should_move && u.action_lock_timer <= 0.0f) {
            const float dx = desired_pos.X - u.pos.X;
            const float dz = desired_pos.Z - u.pos.Z;
            const float dist = std::sqrt(dx * dx + dz * dz);
            if (dist > 0.15f) {
                const float tvx = (dx / dist) * desired_move_speed;
                const float tvz = (dz / dist) * desired_move_speed;
                u.vel.X = lerpf(u.vel.X, tvx, std::min(1.0f, delta * 12.0f));
                u.vel.Z = lerpf(u.vel.Z, tvz, std::min(1.0f, delta * 12.0f));
                u.model_yaw = lerp_angle(u.model_yaw, std::atan2(dx, dz), std::min(1.0f, delta * 10.0f));
            }
        } else {
            u.vel.X = move_toward_f(u.vel.X, 0.0f, 26.0f * delta);
            u.vel.Z = move_toward_f(u.vel.Z, 0.0f, 26.0f * delta);
        }

        u.pos.X += u.vel.X * delta;
        u.pos.Z += u.vel.Z * delta;
    }

    // Remove fallen minions after windups/timers
    for (int i = static_cast<int>(m_minions.size()) - 1; i >= 0; --i) {
        if (m_minions[static_cast<size_t>(i)].hp <= 0.0f) {
            if (m_minions[static_cast<size_t>(i)].id == m_selected_minion_id) m_selected_minion_id = -1;
            if (m_minions[static_cast<size_t>(i)].root) m_minions[static_cast<size_t>(i)].root->remove();
            m_minions.erase(m_minions.begin() + i);
            want_run_arr.erase(want_run_arr.begin() + i);
        }
    }

    // Pairwise horizontal separation so minions never stack into a single overlapping model
    for (size_t a = 0; a < m_minions.size(); ++a) {
        for (size_t b = a + 1; b < m_minions.size(); ++b) {
            float sx = m_minions[a].pos.X - m_minions[b].pos.X;
            float sz = m_minions[a].pos.Z - m_minions[b].pos.Z;
            float d2 = sx * sx + sz * sz;
            const float min_sep = 1.12f;
            if (d2 < min_sep * min_sep) {
                if (d2 < 0.0001f) {
                    const float ang = static_cast<float>((a * 7 + b * 13) % 12) * (TAU_F / 12.0f);
                    sx = std::cos(ang);
                    sz = std::sin(ang);
                    d2 = 1.0f;
                }
                const float d = std::sqrt(d2);
                const float push = (min_sep - d) * 0.5f;
                m_minions[a].pos.X += (sx / d) * push;
                m_minions[a].pos.Z += (sz / d) * push;
                m_minions[b].pos.X -= (sx / d) * push;
                m_minions[b].pos.Z -= (sz / d) * push;
            }
        }
        MinionUnit& u = m_minions[a];
        if (u.cached_target_idx >= 0 && u.cached_target_idx < static_cast<int>(m_enemies.size())) {
            const EnemyUnit& tgt = m_enemies[static_cast<size_t>(u.cached_target_idx)];
            if (!tgt.dead) {
                float tx = u.pos.X - tgt.pos.X;
                float tz = u.pos.Z - tgt.pos.Z;
                float td2 = tx * tx + tz * tz;
                const float min_e = 1.05f;
                if (td2 < min_e * min_e) {
                    if (td2 < 0.0001f) { tx = std::cos(static_cast<float>(u.id)); tz = std::sin(static_cast<float>(u.id)); td2 = 1.0f; }
                    const float td = std::sqrt(td2);
                    const float p = min_e - td;
                    u.pos.X += (tx / td) * p;
                    u.pos.Z += (tz / td) * p;
                }
            }
        }
        u.pos.Y = effective_ground_y(u.pos.X, u.pos.Z);

        const auto anim_asset = m_minion_assets.find(u.unit_type);
        const SkinnedModelAsset dummy_asset;
        const SkinnedModelAsset& u_asset = (anim_asset != m_minion_assets.end()) ? anim_asset->second : dummy_asset;
        const ModelAdjustment u_adj = get_model_adjustment("skeleton_" + u.unit_type);

        if (u.root) u.root->setPosition(u.pos);
        if (u.anim_node) {
            u.anim_node->setRotation(compose_model_rotation(u.model_yaw * (180.0f / PI_F) + 180.0f, u_asset, u_adj));
        }

        const float hspd = std::hypot(u.vel.X, u.vel.Z);
        std::string requested_clip = "idle";
        float clip_speed_scale = 1.0f;
        if (u.action_lock_timer > 0.0f) {
            requested_clip = (u.unit_type == "mage" || u.unit_type == "crossbow") ? "attack_ranged" : "attack";
        } else if (hspd > 0.35f) {
            const bool use_run = (want_run_arr[a] || hspd > 5.8f || (u.cur_clip == "run" && hspd > 4.2f));
            if (use_run) {
                requested_clip = "run";
                clip_speed_scale = clampf(hspd / 8.0f, 0.85f, 1.45f);
            } else {
                requested_clip = (u.unit_type == "crossbow") ? "walk_alt" : "walk";
                clip_speed_scale = clampf(hspd / 4.2f, 0.80f, 1.35f);
            }
        }
        if (u.action_lock_timer <= 0.0f) {
            if (requested_clip == u.cur_clip) {
                play_minion_clip(u, requested_clip, clip_speed_scale);
            } else if (u.clip_hold_timer <= 0.0f || requested_clip == "idle" || u.cur_clip == "idle" || u.cur_clip.empty()) {
                play_minion_clip(u, requested_clip, clip_speed_scale);
                u.clip_hold_timer = 0.22f;
            }
        }
        const bool has_requested_clip = u_asset.valid && u_asset.clips.count(requested_clip) > 0;
        if (u.anim_node) {
            if (!has_requested_clip) {
                u.anim_phase = std::fmod(u.anim_phase + delta * (hspd > 0.35f ? 8.0f : 2.0f), TAU_F);
                const float bob = hspd > 0.35f ? std::fabs(std::sin(u.anim_phase)) * 0.035f : std::sin(u.anim_phase) * 0.012f;
                const float yaw_deg = u.model_yaw * (180.0f / PI_F) + 180.0f;
                const float attack_phase = clampf(1.0f - u.action_lock_timer / 0.52f, 0.0f, 1.0f);
                const float attack_lean = (u.action_lock_timer > 0.0f) ? std::sin(attack_phase * PI_F) * 11.0f : 0.0f;
                u.anim_node->setPosition(irr::core::vector3df(0.0f, u.base_y + bob, 0.0f));
                u.anim_node->setRotation(compose_model_rotation(yaw_deg, u_asset, u_adj, -attack_lean + std::sin(u.anim_phase) * 2.2f, std::sin(u.anim_phase) * 1.4f));
            } else {
                u.anim_node->setPosition(irr::core::vector3df(0.0f, u.base_y, 0.0f));
            }
        }
    }
}

void GameWorld::update_enemies_and_culling(float delta) {
    (void)delta;

    // 1. Nature spatial grid culling (32m cells -> check +/-2 cells around player)
    for (uint32_t idx : m_visible_nature_indices) {
        NaturePlacement& np = m_nature[idx];
        const float dx = np.x - m_player_pos.X;
        const float dz = np.z - m_player_pos.Z;
        if (dx * dx + dz * dz > np.cull_dist_sq && np.node) {
            np.node->setVisible(false);
        }
    }
    m_visible_nature_indices.clear();

    const int32_t ncx = static_cast<int32_t>(std::floor(m_player_pos.X / 32.0f));
    const int32_t ncz = static_cast<int32_t>(std::floor(m_player_pos.Z / 32.0f));
    for (int32_t dz = -2; dz <= 2; ++dz) {
        for (int32_t dx = -2; dx <= 2; ++dx) {
            const int64_t key = (static_cast<int64_t>(ncx + dx) << 32) | static_cast<uint32_t>(ncz + dz);
            auto it = m_nature_grid.find(key);
            if (it == m_nature_grid.end()) continue;
            for (uint32_t idx : it->second) {
                NaturePlacement& np = m_nature[idx];
                const float ddx = np.x - m_player_pos.X;
                const float ddz = np.z - m_player_pos.Z;
                if (ddx * ddx + ddz * ddz <= np.cull_dist_sq) {
                    if (!np.node && m_smgr) {
                        auto it_as = m_nature_assets.find(np.asset_id);
                        if (it_as != m_nature_assets.end() && it_as->second.valid) {
                            np.node = m_smgr->addMeshSceneNode(it_as->second.mesh);
                            if (np.node) {
                                np.node->setPosition(irr::core::vector3df(np.x, np.y, np.z));
                                np.node->setRotation(irr::core::vector3df(0.0f, np.rot_y_deg, 0.0f));
                                np.node->setScale(irr::core::vector3df(np.scale));
                            }
                        }
                    }
                    if (np.node) {
                        np.node->setVisible(true);
                        m_visible_nature_indices.push_back(idx);
                    }
                }
            }
        }
    }

    // 2. Enemy spatial + view-cone culling & visible cap (keeps primitive count <= ~90K)
    const float enemy_vis_r = clampf(m_render_distance * 0.56f, 28.0f, 44.0f);
    const float enemy_vis_sq = enemy_vis_r * enemy_vis_r;
    const int32_t enemy_grid_span = static_cast<int32_t>(std::ceil(enemy_vis_r / 32.0f));
    const float vis_yaw = m_cam_yaw + m_orbit_offset_yaw;
    const float cam_fx = std::sin(vis_yaw);
    const float cam_fz = std::cos(vis_yaw);

    for (int idx : m_active_enemy_indices) {
        EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        e.is_culled = true;
        if (e.root) e.root->setVisible(false);
    }
    m_active_enemy_indices.clear();

    struct EnemyVisCand {
        int idx;
        float d_sq;
        bool priority;
    };
    std::vector<EnemyVisCand> candidates;
    candidates.reserve(32);

    for (int32_t dz = -enemy_grid_span; dz <= enemy_grid_span; ++dz) {
        for (int32_t dx = -enemy_grid_span; dx <= enemy_grid_span; ++dx) {
            const int64_t key = (static_cast<int64_t>(ncx + dx) << 32) | static_cast<uint32_t>(ncz + dz);
            auto it = m_enemy_grid.find(key);
            if (it == m_enemy_grid.end()) continue;
            for (int idx : it->second) {
                EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
                const auto it_ma = m_monster_assets.find(e.variant_id);
                const SkinnedModelAsset dummy_asset;
                const SkinnedModelAsset& m_asset = (it_ma != m_monster_assets.end()) ? it_ma->second : dummy_asset;
                const std::string adjustment_id = e.is_boss ? ("boss_" + e.variant_id) : e.variant_id;
                const ModelAdjustment adj = get_model_adjustment(adjustment_id);

                if (e.dead && m_elapsed_sec >= e.respawn_at_sec) {
                    e.dead = false;
                    e.death_elapsed = 0.0f;
                    e.corpse_visible_until_sec = 0.0;
                    e.hp = e.max_hp;
                    e.slow_timer = 0.0f;
                    e.curse_timer = 0.0f;
                    e.curse_vuln = 0.0f;
                    e.curse_weaken = 0.0f;
                    e.root_timer = 0.0f;
                    e.player_aggro_timer = 0.0f;
                    e.player_threat_memory_timer = 0.0f;
                    e.cached_target_kind = 0;
                    e.pos = e.home_pos;
                    e.patrol_anchor = e.home_pos;
                    e.vel.set(0, 0, 0);
                    if (e.ring_node) e.ring_node->setVisible(true);
                    if (e.anim_node) {
                        e.anim_node->setRotation(compose_model_rotation(e.model_yaw * (180.0f / PI_F) + 180.0f, m_asset, adj));
                        e.anim_node->setPosition(irr::core::vector3df(0.0f, e.model_base_y, 0.0f));
                    }
                    play_enemy_clip(e, "idle", 1.0f, true);
                }

                const float ddx = e.pos.X - m_player_pos.X;
                const float ddz = e.pos.Z - m_player_pos.Z;
                const float d_sq = ddx * ddx + ddz * ddz;
                if (d_sq <= enemy_vis_sq) {
                    const bool is_prio = (idx == m_selected_enemy_idx || e.is_boss || e.is_miniboss || e.cached_target_kind != 0 || e.player_aggro_timer > 0.0f);
                    const float dist = std::sqrt(std::max(0.0001f, d_sq));
                    const float fwd_dot = (ddx * cam_fx + ddz * cam_fz) / dist;
                    if (d_sq <= 144.0f || fwd_dot >= -0.15f || is_prio) {
                        candidates.push_back({idx, d_sq, is_prio});
                    }
                }
            }
        }
    }

    std::sort(candidates.begin(), candidates.end(), [](const EnemyVisCand& a, const EnemyVisCand& b) {
        if (a.priority != b.priority) return a.priority > b.priority;
        return a.d_sq < b.d_sq;
    });

    constexpr size_t MAX_VISIBLE_ENEMIES = 7;
    const size_t vis_limit = std::min(candidates.size(), MAX_VISIBLE_ENEMIES);
    for (size_t ci = 0; ci < vis_limit; ++ci) {
        const int idx = candidates[ci].idx;
        EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        const auto it_ma = m_monster_assets.find(e.variant_id);
        const SkinnedModelAsset dummy_asset;
        const SkinnedModelAsset& m_asset = (it_ma != m_monster_assets.end()) ? it_ma->second : dummy_asset;
        const std::string adjustment_id = e.is_boss ? ("boss_" + e.variant_id) : e.variant_id;
        const ModelAdjustment adj = get_model_adjustment(adjustment_id);

        if (!e.visual_built && m_smgr) {
            e.visual_built = true;
            e.root = m_smgr->addEmptySceneNode();
            e.root->setPosition(e.pos);
            if (m_asset.valid) {
                e.anim_node = m_smgr->addAnimatedMeshSceneNode(m_asset.mesh, e.root);
                if (e.anim_node) {
                    const float desired_h = e.target_height * e.tier_scale;
                    const float sc = (desired_h / std::max(0.05f, m_asset.height)) * adj.scale;
                    e.anim_node->setScale(irr::core::vector3df(sc));
                    e.model_base_y = model_ground_offset(m_asset, sc, adj) + e.hover_offset + adj.ground_offset;
                    e.anim_node->setPosition(irr::core::vector3df(0.0f, e.model_base_y, 0.0f));
                    e.anim_node->setRotation(compose_model_rotation(e.model_yaw * (180.0f / PI_F) + 180.0f, m_asset, adj));
                    play_enemy_clip(e, "idle", 1.0f, true);
                }
            }
            const float r_out = ((e.is_boss || e.is_miniboss) ? 1.15f : 0.68f) * e.tier_scale * 0.85f;
            irr::video::SColor rc = e.tier_color;
            rc.setAlpha(200);
            irr::scene::IMesh* rm = create_torus_mesh(r_out * 0.85f, r_out, 14, 5, rc, true);
            e.ring_node = m_smgr->addMeshSceneNode(rm, e.root);
            rm->drop();
            if (e.ring_node) {
                e.ring_node->setPosition(irr::core::vector3df(0.0f, 0.06f, 0.0f));
                e.ring_node->setScale(irr::core::vector3df(1.0f, 0.18f, 1.0f));
            }
            if (e.is_boss || e.is_miniboss) {
                irr::video::SColor cc = e.is_boss ? color_f(0.98f, 0.75f, 0.14f) : color_f(0.98f, 0.45f, 0.09f);
                irr::scene::IMesh* cm = create_torus_mesh(0.34f, 0.44f, 12, 5, cc, true);
                e.crown_node = m_smgr->addMeshSceneNode(cm, e.root);
                cm->drop();
                if (e.crown_node) {
                    e.crown_node->setPosition(irr::core::vector3df(0.0f, e.target_height * e.tier_scale + 0.25f, 0.0f));
                }
            }
        }
        e.is_culled = false;
        if (e.root) {
            e.root->setPosition(e.pos);
            e.root->setVisible(!e.dead || m_elapsed_sec < e.corpse_visible_until_sec);
        }
        if (e.ring_node) e.ring_node->setVisible(!e.dead);
        m_active_enemy_indices.push_back(idx);
    }
}

void GameWorld::update_projectiles_and_vfx(float delta) {
    for (int i = static_cast<int>(m_projectiles.size()) - 1; i >= 0; --i) {
        ProjectileVfx& p = m_projectiles[static_cast<size_t>(i)];
        p.elapsed += delta;
        const float t = clampf(p.elapsed / std::max(0.01f, p.duration), 0.0f, 1.0f);
        const irr::core::vector3df cur = p.start_pos + (p.end_pos - p.start_pos) * t;
        if (p.node) p.node->setPosition(cur);
        if (p.kind == 4 && m_audio && p.elapsed >= p.duration * 0.30f && p.elapsed - delta < p.duration * 0.30f) {
            m_audio->play_custom_sound("skeleton_crossbow.arrow");
        }
        if (t >= 1.0f) {
            if (p.node) p.node->remove();
            if (p.kind == 0) {
                float hit_total = 0.0f;
                if (p.target_enemy_idx >= 0 && p.target_enemy_idx < static_cast<int>(m_enemies.size()) &&
                    !m_enemies[static_cast<size_t>(p.target_enemy_idx)].dead) {
                    damage_enemy(p.target_enemy_idx, p.damage, 0, p.is_crit);
                    hit_total += p.damage;
                }
                if (m_audio) m_audio->play_skull_impact(p.is_crit);
                if (m_frost_nova_skull_rank > 0) {
                    spawn_pulse_ring(p.end_pos, color_f(0.22f, 0.74f, 0.97f), 4.5f);
                    for (int idx : m_active_enemy_indices) {
                        if (idx == p.target_enemy_idx) continue;
                        EnemyUnit& other = m_enemies[static_cast<size_t>(idx)];
                        if (!other.dead && other.pos.getDistanceFromSQ(p.end_pos) <= 21.16f) {
                            other.slow_timer = std::max(other.slow_timer, 3.0f);
                            const float splash = p.damage * 0.55f;
                            damage_enemy(idx, splash, 0, p.is_crit);
                            hit_total += splash;
                        }
                    }
                } else {
                    spawn_pulse_ring(p.end_pos, color_f(0.22f, 0.74f, 0.97f), 1.6f);
                }
                if (m_dark_pact_rank > 0 && hit_total > 0.0f && !m_dead) {
                    const float pact_pct = (m_dark_pact_rank >= 2) ? 0.35f : 0.20f;
                    m_hp = std::min(m_max_hp, m_hp + hit_total * pact_pct);
                }
            } else if (p.kind == 1 || p.kind == 4) {
                if (p.target_enemy_idx >= 0 && p.target_enemy_idx < static_cast<int>(m_enemies.size()) &&
                    !m_enemies[static_cast<size_t>(p.target_enemy_idx)].dead) {
                    EnemyUnit& tgt = m_enemies[static_cast<size_t>(p.target_enemy_idx)];
                    float hit_dmg = p.damage;
                    if (p.kind == 1) {
                        // Skeleton mages apply frost-chill slow on impact.
                        tgt.slow_timer = std::max(tgt.slow_timer, 1.8f);
                    } else if (p.kind == 4 && (tgt.curse_timer > 0.0f || tgt.slow_timer > 0.0f)) {
                        // Crossbow bolts pierce cursed or slowed enemies for +15% damage.
                        hit_dmg *= 1.15f;
                    }
                    damage_enemy(p.target_enemy_idx, hit_dmg, 1, p.is_crit);
                    if (!m_dead && m_minion_vampirism_ratio > 0.0f) {
                        m_hp = std::min(m_max_hp, m_hp + hit_dmg * m_minion_vampirism_ratio);
                    }
                }
            } else if (p.kind == 2) {
                if (p.target_is_player) {
                    damage_player(p.damage, -1);
                } else if (p.target_minion_idx >= 0 && p.target_minion_idx < static_cast<int>(m_minions.size())) {
                    damage_minion(p.target_minion_idx, p.damage, -1);
                }
            } else if (p.kind == 3) {
                if (p.target_enemy_idx >= 0 && p.target_enemy_idx < static_cast<int>(m_enemies.size()) &&
                    !m_enemies[static_cast<size_t>(p.target_enemy_idx)].dead) {
                    damage_enemy(p.target_enemy_idx, p.damage, 0, p.is_crit);
                }
            }
            m_projectiles.erase(m_projectiles.begin() + i);
        }
    }

    for (int i = static_cast<int>(m_pulse_rings.size()) - 1; i >= 0; --i) {
        PulseRingVfx& pr = m_pulse_rings[static_cast<size_t>(i)];
        pr.elapsed += delta;
        const float k = clampf(pr.elapsed / std::max(0.01f, pr.duration), 0.0f, 1.0f);
        if (pr.node) {
            const float sc = lerpf(0.3f, pr.max_radius, k);
            pr.node->setScale(irr::core::vector3df(sc, 0.15f, sc));
        }
        if (k >= 1.0f) {
            if (pr.node) pr.node->remove();
            m_pulse_rings.erase(m_pulse_rings.begin() + i);
        }
    }
}

void GameWorld::update_pickups(float delta) {
    for (int i = static_cast<int>(m_pickups.size()) - 1; i >= 0; --i) {
        LootPickupEntity& pk = m_pickups[static_cast<size_t>(i)];
        if (pk.collected) {
            if (pk.root) pk.root->remove();
            m_pickups.erase(m_pickups.begin() + i);
            continue;
        }
        pk.age += delta;
        if (pk.age >= pk.lifetime) {
            if (pk.root) pk.root->remove();
            m_pickups.erase(m_pickups.begin() + i);
            continue;
        }
        if (pk.bob_node) {
            const float bob_base = pk.items.empty() ? 0.10f : 0.36f;
            const float bob_amplitude = pk.items.empty() ? 0.02f : 0.08f;
            pk.bob_node->setPosition(irr::core::vector3df(0.0f, bob_base + std::sin(pk.age * 3.4f) * bob_amplitude, 0.0f));
            irr::core::vector3df r = pk.bob_node->getRotation();
            r.Y += delta * 92.0f;
            pk.bob_node->setRotation(r);
        }
        if (m_auto_loot_enabled && pk.age >= 0.35f && pk.pos.getDistanceFromSQ(m_player_pos) <= 100.0f) {
            collect_pickup(static_cast<size_t>(i));
        }
    }
}

void GameWorld::refresh_minimap_blips() {
    m_minimap_blips.clear();
    for (const auto& u : m_minions) {
        m_minimap_blips.push_back({0, "ally", u.pos.X, u.pos.Z});
    }
    const int32_t ncx = static_cast<int32_t>(std::floor(m_player_pos.X / 32.0f));
    const int32_t ncz = static_cast<int32_t>(std::floor(m_player_pos.Z / 32.0f));
    for (int32_t dz = -7; dz <= 7; ++dz) {
        for (int32_t dx = -7; dx <= 7; ++dx) {
            const int64_t key = (static_cast<int64_t>(ncx + dx) << 32) | static_cast<uint32_t>(ncz + dz);
            auto it = m_enemy_grid.find(key);
            if (it == m_enemy_grid.end()) continue;
            for (int idx : it->second) {
                const EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
                if (e.dead || e.is_boss || e.is_miniboss) continue;
                const float ddx = e.pos.X - m_player_pos.X;
                const float ddz = e.pos.Z - m_player_pos.Z;
                if (ddx * ddx + ddz * ddz <= 220.0f * 220.0f) {
                    m_minimap_blips.push_back({1, e.tier, e.pos.X, e.pos.Z});
                }
            }
        }
    }
    for (int idx : m_boss_miniboss_indices) {
        const EnemyUnit& b = m_enemies[static_cast<size_t>(idx)];
        if (!b.dead) {
            m_minimap_blips.push_back({b.is_boss ? 3 : 2, b.tier, b.pos.X, b.pos.Z});
        }
    }
    m_minimap_blips.push_back({4, "quest_npc", m_quest_npc_pos.X, m_quest_npc_pos.Z});
    m_minimap_blips.push_back({6, "angler_npc", m_angler_npc_pos.X, m_angler_npc_pos.Z});
    for (const auto& aq : m_active_quests) {
        if (aq.ready_to_turn_in) continue;
        if (const QuestDef* def = find_quest_def(aq.quest_id)) {
            float target_r = 120.0f;
            if (def->target_zone >= 1 && def->target_zone <= 6) {
                const auto& specs = WorldData::get_zone_specs();
                const auto& zs = specs[static_cast<size_t>(def->target_zone - 1)];
                target_r = (zs.min_radius + zs.max_radius) * 0.5f;
            } else if (def->target_zone >= 7) {
                target_r = 2784.0f;
            }
            const float pr = std::hypot(m_player_pos.X, m_player_pos.Z);
            const float ang = (pr > 8.0f) ? std::atan2(m_player_pos.Z, m_player_pos.X) : 0.0f;
            m_minimap_blips.push_back({5, "quest_target", std::cos(ang) * target_r, std::sin(ang) * target_r});
            break;
        }
    }
}

void GameWorld::play_player_clip(const std::string& clip, float speed_scale, bool force) {
    if (!m_player_anim || !m_necro_asset.valid) return;
    auto it = m_necro_asset.clips.find(clip);
    if (it == m_necro_asset.clips.end()) it = m_necro_asset.clips.find("idle");
    if (it == m_necro_asset.clips.end()) return;
    if (force || m_player_cur_clip != clip) {
        m_player_cur_clip = clip;
        m_player_anim->setFrameLoop(static_cast<irr::s32>(it->second.start_frame), static_cast<irr::s32>(it->second.end_frame));
        m_player_anim->setLoopMode(it->second.loop);
    }
    m_player_anim->setAnimationSpeed(it->second.fps * speed_scale);
}

void GameWorld::play_minion_clip(MinionUnit& u, const std::string& clip, float speed_scale, bool force) {
    if (!u.anim_node) return;
    auto it_ma = m_minion_assets.find(u.unit_type);
    if (it_ma == m_minion_assets.end() || !it_ma->second.valid) return;
    auto it = it_ma->second.clips.find(clip);
    if (it == it_ma->second.clips.end()) it = it_ma->second.clips.find("idle");
    if (it == it_ma->second.clips.end()) return;
    if (force || u.cur_clip != clip) {
        u.cur_clip = clip;
        u.anim_node->setFrameLoop(static_cast<irr::s32>(it->second.start_frame), static_cast<irr::s32>(it->second.end_frame));
        u.anim_node->setLoopMode(it->second.loop);
    }
    u.anim_node->setAnimationSpeed(it->second.fps * speed_scale);
}

void GameWorld::play_enemy_clip(EnemyUnit& e, const std::string& clip, float speed_scale, bool force) {
    if (!e.anim_node) return;
    auto it_ma = m_monster_assets.find(e.variant_id);
    if (it_ma == m_monster_assets.end() || !it_ma->second.valid) return;
    auto it = it_ma->second.clips.find(clip);
    if (it == it_ma->second.clips.end()) it = it_ma->second.clips.find("idle");
    if (it == it_ma->second.clips.end()) return;
    if (force || e.cur_clip != clip) {
        e.cur_clip = clip;
        e.anim_node->setFrameLoop(static_cast<irr::s32>(it->second.start_frame), static_cast<irr::s32>(it->second.end_frame));
        e.anim_node->setLoopMode(it->second.loop);
    }
    e.anim_node->setAnimationSpeed(it->second.fps * speed_scale);
}

bool GameWorld::spend_mana(float amount) {
    const float r_sq = m_player_pos.X * m_player_pos.X + m_player_pos.Z * m_player_pos.Z;
    if (r_sq <= SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS) return true;
    const float final_cost = amount * m_mana_cost_mult;
    if (m_mana < final_cost) {
        push_toast("Недостаточно маны!");
        return false;
    }
    m_mana -= final_cost;
    return true;
}

void GameWorld::cast_skull() {
    if (m_dead || m_skull_cd > 0.0f) return;
    const float cost = std::max(4.0f, 12.0f - static_cast<float>(m_skull_mastery_rank) * 1.5f);
    if (!spend_mana(cost)) return;
    m_skull_cd = std::max(0.28f, 0.6f * m_cooldown_mult);
    m_action_lock_timer = 0.42f;
    play_player_clip("spell", 1.35f, true);
    if (m_audio) m_audio->play_skull_cast();

    int target_idx = -1;
    if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
        const EnemyUnit& sel = m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
        if (!sel.dead && !sel.is_culled && sel.pos.getDistanceFromSQ(m_player_pos) <= 900.0f) {
            target_idx = m_selected_enemy_idx;
        }
    }
    if (target_idx < 0) {
        target_idx = nearest_enemy_within(m_player_pos, 24.0f);
        if (target_idx >= 0) m_selected_enemy_idx = target_idx;
    }

    irr::core::vector3df target_pos;
    if (target_idx >= 0) {
        target_pos = m_enemies[static_cast<size_t>(target_idx)].pos;
        m_model_yaw = std::atan2(target_pos.X - m_player_pos.X, target_pos.Z - m_player_pos.Z);
        if (m_player_visual) m_player_visual->setRotation(irr::core::vector3df(0.0f, m_model_yaw * (180.0f / PI_F) + 180.0f, 0.0f));
    } else {
        target_pos = m_player_pos + irr::core::vector3df(std::sin(m_model_yaw), 0.0f, std::cos(m_model_yaw)) * 16.0f;
    }

    const bool is_crit = (m_spell_crit_chance > 0.0f && randf01() < m_spell_crit_chance);
    const float dmg = m_spell_power * 0.2875f * m_admin_ability_damage * (is_crit ? m_crit_damage_mult : 1.0f);
    if (is_crit && target_idx >= 0) {
        char buf[96];
        snprintf(buf, sizeof(buf), "Крит! Синий череп (%d)", static_cast<int>(std::lround(dmg)));
        push_toast(buf);
        push_log(std::string("[Бой] ") + buf, "combat");
    }
    spawn_blue_skull_proj(target_idx, target_pos, dmg, is_crit);
}

void GameWorld::cast_bone_blast() {
    if (m_dead || m_nova_cd > 0.0f) return;
    if (!spend_mana(26.0f)) return;
    m_nova_cd = std::max(0.28f, 0.5f * m_cooldown_mult);
    m_action_lock_timer = 0.42f;
    play_player_clip("spell", 1.35f, true);
    if (m_audio) m_audio->play_bone_blast();
    const float blast_r = 7.8f + m_nova_radius_bonus;
    spawn_pulse_ring(m_player_pos, color_f(0.51f, 0.55f, 0.97f), blast_r);

    const bool is_crit = (m_spell_crit_chance > 0.0f && randf01() < m_spell_crit_chance);
    const float dmg = m_spell_power * 0.3625f * m_nova_power_mult * m_admin_ability_damage * (is_crit ? m_crit_damage_mult : 1.0f);
    float hit_total = 0.0f;
    const float r_sq = blast_r * blast_r;
    for (int idx : m_active_enemy_indices) {
        EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        if (!e.dead && e.pos.getDistanceFromSQ(m_player_pos) <= r_sq) {
            e.slow_timer = std::max(e.slow_timer, 4.0f);
            damage_enemy(idx, dmg, 0, is_crit);
            hit_total += dmg;
        }
    }
    if (is_crit && hit_total > 0.0f) {
        char buf[96];
        snprintf(buf, sizeof(buf), "Крит! Костяной взрыв (%d)", static_cast<int>(std::lround(dmg)));
        push_toast(buf);
        push_log(std::string("[Бой] ") + buf, "combat");
    }
    if (m_dark_pact_rank > 0 && hit_total > 0.0f) {
        const float pact_pct = (m_dark_pact_rank >= 2) ? 0.35f : 0.20f;
        m_hp = std::min(m_max_hp, m_hp + hit_total * pact_pct);
    }
}

void GameWorld::cast_bone_shield() {
    if (m_dead) return;
    if (m_bone_shield_rank <= 0) {
        push_toast("Сначала изучите талант «Костяной щит» [N]!");
        return;
    }
    if (m_shield_cd > 0.0f) return;
    if (!spend_mana(18.0f)) return;
    m_shield_cd = std::max(5.0f, 12.0f * m_cooldown_mult);
    m_bone_shield_timer = 6.5f;
    activate_buff_slot("bone_shield");
    if (m_syn_magic_blood) apply_player_stats(false);
    if (m_audio) m_audio->play_bone_shield();
    spawn_pulse_ring(m_player_pos, color_f(0.88f, 0.92f, 0.98f), 3.6f);
    push_toast("Костяной щит активен!");
    push_log("[Бой] Костяной щит активен!", "combat");
}

void GameWorld::cast_dark_heal() {
    if (m_dead || m_heal_cd > 0.0f) return;
    if (!spend_mana(22.0f)) return;
    const int heal_rank = get_talent_rank("heal_mastery");
    m_heal_cd = std::max(2.5f, (8.0f - static_cast<float>(heal_rank) * 0.8f) * m_cooldown_mult);
    m_action_lock_timer = 0.42f;
    play_player_clip("spell", 1.35f, true);
    if (m_audio) m_audio->play_dark_heal();
    const float heal_amt = (m_max_hp * 0.35f + m_spell_power * 0.8f) * m_heal_mult;
    m_hp = std::min(m_max_hp, m_hp + heal_amt);
    const float minion_syn = m_syn_army_blood ? 1.25f : 1.0f;
    for (auto& u : m_minions) {
        u.hp = std::min(u.max_hp, u.hp + u.max_hp * 0.45f * m_heal_mult * minion_syn);
    }
    spawn_pulse_ring(m_player_pos, color_f(0.29f, 0.87f, 0.50f), 4.4f);
    push_toast("Тёмное лечение применено");
}

void GameWorld::cast_curse_weakness() {
    if (m_dead) return;
    if (m_curse_weakness_rank <= 0) {
        push_toast("Изучите талант «Проклятие немощи» в ветке Повелителя нежити [N]!");
        return;
    }
    if (m_curse_cd > 0.0f) return;
    if (!spend_mana(20.0f)) return;
    m_curse_cd = std::max(4.5f, 10.0f * m_cooldown_mult);
    m_action_lock_timer = 0.38f;
    play_player_clip("spell", 1.35f, true);
    if (m_audio) m_audio->play_curse_cast();

    irr::core::vector3df center = m_player_pos;
    if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
        const EnemyUnit& sel = m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
        if (!sel.dead && !sel.is_culled && sel.pos.getDistanceFromSQ(m_player_pos) <= 20.0f * 20.0f) {
            center = sel.pos;
        }
    }
    spawn_pulse_ring(center, color_f(0.72f, 0.28f, 0.92f), 10.5f);
    const float weaken = (m_curse_weakness_rank >= 2) ? 0.35f : 0.25f;
    const float vuln = (m_curse_weakness_rank >= 2) ? 0.32f : 0.22f;
    int affected = 0;
    for (int idx : m_active_enemy_indices) {
        EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        if (!e.dead && e.pos.getDistanceFromSQ(center) <= 10.5f * 10.5f) {
            e.curse_timer = 10.0f;
            e.curse_weaken = weaken;
            e.curse_vuln = vuln;
            e.slow_timer = std::max(e.slow_timer, 3.5f);
            e.player_aggro_timer = std::max(e.player_aggro_timer, 12.0f);
            ++affected;
        }
    }
    if (affected > 0) push_toast("Проклятие немощи поразило врагов (" + std::to_string(affected) + ")");
    else push_toast("Проклятие немощи применено");
}

void GameWorld::cast_corpse_explosion() {
    if (m_dead) return;
    if (m_corpse_explosion_rank <= 0) {
        push_toast("Изучите талант «Взрыв трупа» в ветке Тёмной магии [N]!");
        return;
    }
    if (m_corpse_cd > 0.0f) return;
    if (!spend_mana(24.0f)) return;
    m_corpse_cd = std::max(2.5f, 6.0f * m_cooldown_mult);
    m_action_lock_timer = 0.42f;
    play_player_clip("spell", 1.35f, true);
    if (m_audio) m_audio->play_corpse_explosion();

    std::vector<irr::core::vector3df> blast_points;
    for (int idx : m_active_enemy_indices) {
        EnemyUnit& dead_e = m_enemies[static_cast<size_t>(idx)];
        if (dead_e.dead && m_elapsed_sec < dead_e.corpse_visible_until_sec &&
            dead_e.pos.getDistanceFromSQ(m_player_pos) <= 14.0f * 14.0f) {
            dead_e.corpse_visible_until_sec = 0.0;
            if (dead_e.root) dead_e.root->setVisible(false);
            blast_points.push_back(dead_e.pos);
            if (blast_points.size() >= 3) break;
        }
    }

    bool fallback_blast = false;
    if (blast_points.empty()) {
        fallback_blast = true;
        if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size()) &&
            !m_enemies[static_cast<size_t>(m_selected_enemy_idx)].dead) {
            blast_points.push_back(m_enemies[static_cast<size_t>(m_selected_enemy_idx)].pos);
        } else {
            blast_points.push_back(m_player_pos + irr::core::vector3df(std::sin(m_model_yaw), 0.0f, std::cos(m_model_yaw)) * 5.0f);
        }
    }

    const bool is_crit = (m_spell_crit_chance > 0.0f && randf01() < m_spell_crit_chance);
    const float base_blast = (m_spell_power * (0.48f + 0.14f * static_cast<float>(m_corpse_explosion_rank)) +
                              28.0f * static_cast<float>(m_corpse_explosion_rank)) * m_admin_ability_damage;
    const float dmg = base_blast * (fallback_blast ? 0.65f : 1.0f) * (is_crit ? m_crit_damage_mult : 1.0f);

    float hit_total = 0.0f;
    for (const auto& bp : blast_points) {
        spawn_pulse_ring(bp, color_f(0.95f, 0.34f, 0.18f), 5.5f);
        for (int idx : m_active_enemy_indices) {
            EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
            if (!e.dead && e.pos.getDistanceFromSQ(bp) <= 5.5f * 5.5f) {
                damage_enemy(idx, dmg, 0, is_crit);
                hit_total += dmg;
            }
        }
    }
    if (m_dark_pact_rank > 0 && hit_total > 0.0f) {
        const float pact_pct = (m_dark_pact_rank >= 2) ? 0.35f : 0.20f;
        m_hp = std::min(m_max_hp, m_hp + hit_total * pact_pct);
    }
    push_toast(fallback_blast ? "Тёмный подрыв области!" : ("Взрыв трупов x" + std::to_string(blast_points.size()) + "!"));
}

void GameWorld::cast_death_grip() {
    if (m_dead) return;
    if (m_death_grip_rank <= 0) {
        push_toast("Изучите талант «Хватка смерти» в ветке Крови и Кости [N]!");
        return;
    }
    if (m_grip_cd > 0.0f) return;

    int target_idx = -1;
    if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
        const EnemyUnit& sel = m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
        if (!sel.dead && !sel.is_culled && sel.pos.getDistanceFromSQ(m_player_pos) <= 26.0f * 26.0f) {
            target_idx = m_selected_enemy_idx;
        }
    }
    if (target_idx < 0) target_idx = nearest_enemy_within(m_player_pos, 26.0f);
    if (target_idx < 0) {
        push_toast("Нет цели в радиусе 26 м для Хватки смерти!");
        return;
    }
    if (!spend_mana(18.0f)) return;

    m_grip_cd = std::max(5.0f, 11.0f * m_cooldown_mult);
    m_action_lock_timer = 0.36f;
    play_player_clip("spell", 1.35f, true);
    if (m_audio) m_audio->play_death_grip();

    EnemyUnit& e = m_enemies[static_cast<size_t>(target_idx)];
    m_selected_enemy_idx = target_idx;
    m_forced_target_enemy_idx = target_idx;
    const float pull_yaw = std::atan2(e.pos.X - m_player_pos.X, e.pos.Z - m_player_pos.Z);
    float px = m_player_pos.X + std::sin(pull_yaw) * 2.8f;
    float pz = m_player_pos.Z + std::cos(pull_yaw) * 2.8f;
    if (px * px + pz * pz <= (SAFE_ZONE_RADIUS + 1.2f) * (SAFE_ZONE_RADIUS + 1.2f)) {
        const float r = std::max(0.01f, std::hypot(px, pz));
        px = (px / r) * (SAFE_ZONE_RADIUS + 1.4f);
        pz = (pz / r) * (SAFE_ZONE_RADIUS + 1.4f);
    }
    e.pos.set(px, effective_ground_y(px, pz), pz);
    e.vel.set(0, 0, 0);
    if (e.root) e.root->setPosition(e.pos);
    e.root_timer = (m_death_grip_rank >= 2) ? 4.0f : 2.5f;
    e.slow_timer = std::max(e.slow_timer, 4.0f);
    spawn_pulse_ring(e.pos, color_f(0.92f, 0.22f, 0.42f), 2.8f);
    damage_enemy(target_idx, (m_spell_power * 0.22f + 18.0f) * m_admin_ability_damage, 0, false);
    for (auto& u : m_minions) {
        u.cached_target_idx = target_idx;
        u.ai_timer = 0.0f;
    }
    push_toast("Хватка смерти притянула врага!");
}

void GameWorld::cast_blood_frenzy() {
    if (m_dead) return;
    if (m_blood_frenzy_rank <= 0) {
        push_toast("Изучите талант «Кровавое неистовство» в ветке Крови и Кости [N]!");
        return;
    }
    if (m_frenzy_cd > 0.0f) return;
    if (!spend_mana(22.0f)) return;
    m_frenzy_cd = std::max(7.0f, 16.0f * m_cooldown_mult);
    m_blood_frenzy_timer = 10.0f;
    activate_buff_slot("blood_frenzy");
    if (m_audio) m_audio->play_blood_frenzy();
    spawn_pulse_ring(m_player_pos, color_f(0.96f, 0.20f, 0.28f), 5.0f);
    push_toast("Кровавое неистовство: армия в ярости (10 с)!");
    push_log("[Бой] Кровавое неистовство активно (10 с)!", "combat");
}

void GameWorld::toggle_auto_attack() {
    m_auto_attack_enabled = !m_auto_attack_enabled;
    if (m_audio) m_audio->play_ui_click();
    push_toast(m_auto_attack_enabled ? "Автоатака посохом: ВКЛ" : "Автоатака посохом: ВЫКЛ");
}

bool GameWorld::is_ability_unlocked(const std::string& id) const {
    if (id == "bone_shield") return m_bone_shield_rank > 0;
    if (id == "curse_weakness") return m_curse_weakness_rank > 0;
    if (id == "corpse_explosion") return m_corpse_explosion_rank > 0;
    if (id == "death_grip") return m_death_grip_rank > 0;
    if (id == "blood_frenzy") return m_blood_frenzy_rank > 0;
    if (id == "summon_tank") return compute_squad_caps().tank > 0;
    if (id == "summon_mage") return compute_squad_caps().mage > 0;
    if (id == "summon_crossbow") return compute_squad_caps().crossbow > 0;
    if (id == "fishing_rod" || id == "auto_fishing") return m_learned_fishing;
    if (id == "summon_raft") return m_learned_raft;
    return true;
}

int GameWorld::get_branch_points(const std::string& branch) const {
    int sum = 0;
    for (const auto& td : WorldData::get_talent_defs()) {
        if (td.branch == branch) sum += get_talent_rank(td.id);
    }
    return sum;
}

void GameWorld::spawn_floating_damage(const irr::core::vector3df& world_pos, float amount, irr::video::SColor col, bool is_crit) {
    const int val = std::max(1, static_cast<int>(std::lround(amount)));
    FloatingCombatText ft;
    ft.world_pos = world_pos;
    ft.drift_x = randf_range(-0.42f, 0.42f);
    ft.text = is_crit ? (std::to_string(val) + "!") : std::to_string(val);
    ft.color = col;
    ft.age = 0.0f;
    ft.duration = is_crit ? 1.25f : 1.05f;
    ft.is_crit = is_crit;
    m_floating_texts.push_back(std::move(ft));
    if (m_floating_texts.size() > 56) {
        m_floating_texts.erase(m_floating_texts.begin());
    }
}

void GameWorld::damage_player(float amount, int attacker_enemy_idx) {
    if (m_dead) return;
    if (m_player_pos.X * m_player_pos.X + m_player_pos.Z * m_player_pos.Z <= SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS) return;
    float final_dmg = amount;
    if (m_armor_rating > 0) {
        const float mit = std::min(0.65f, static_cast<float>(m_armor_rating) / (static_cast<float>(m_armor_rating) + 120.0f));
        final_dmg *= (1.0f - mit);
    }
    if (m_bone_shield_timer > 0.0f) {
        const float dr = (m_bone_shield_rank >= 3) ? 0.60f : ((m_bone_shield_rank == 2) ? 0.52f : 0.45f);
        final_dmg *= (1.0f - dr);
    }
    const float applied = std::max(1.0f, final_dmg);
    m_hp = std::max(0.0f, m_hp - applied);
    spawn_floating_damage(m_player_pos + irr::core::vector3df(0.0f, 2.05f, 0.0f), applied, color_f(0.98f, 0.22f, 0.22f), false);

    if (m_crimson_fortitude_rank > 0 && attacker_enemy_idx >= 0 && attacker_enemy_idx < static_cast<int>(m_enemies.size())) {
        const float reflect_ratio = 0.15f * static_cast<float>(m_crimson_fortitude_rank);
        damage_enemy(attacker_enemy_idx, applied * reflect_ratio, 0, false);
    }

    if (m_hp <= 0.0f) {
        cancel_fishing(false);
        m_on_raft = false;
        if (m_raft_node) m_raft_node->setVisible(false);
        set_minions_raft_state(false);
        m_dead = true;
        m_respawn_timer = 2.5f;
        play_player_clip("death", 1.0f, true);
        push_toast("Некромант пал! Возрождение в Святилище...");
        push_log("[Бой] Некромант пал!", "combat");
    } else if (m_action_lock_timer <= 0.0f) {
        m_action_lock_timer = 0.25f;
        play_player_clip("hit", 1.2f, true);
    }
}

void GameWorld::damage_minion(int minion_idx, float amount, int attacker_enemy_idx) {
    if (minion_idx < 0 || minion_idx >= static_cast<int>(m_minions.size())) return;
    MinionUnit& u = m_minions[static_cast<size_t>(minion_idx)];
    if (u.pos.X * u.pos.X + u.pos.Z * u.pos.Z <= SAFE_ZONE_RADIUS * SAFE_ZONE_RADIUS) return;
    const float tank_dr = (u.unit_type == "tank") ? 0.85f : 1.0f;
    const float res_mult = std::max(0.55f, 1.0f - static_cast<float>(m_grave_resilience_rank) * 0.10f) * tank_dr;
    const float applied = std::max(1.0f, amount * res_mult);
    u.hp = std::max(0.0f, u.hp - applied);
    spawn_floating_damage(u.pos + irr::core::vector3df(0.0f, 1.55f, 0.0f), applied, color_f(0.98f, 0.22f, 0.22f), false);
    if (u.unit_type == "tank" && attacker_enemy_idx >= 0 && attacker_enemy_idx < static_cast<int>(m_enemies.size())) {
        if (m_audio && !m_audio->play_custom_sound("skeleton_tank.shield")) m_audio->play_minion_hit(false);
        // Armored tank reflects 15% melee damage back onto its attacker.
        damage_enemy(attacker_enemy_idx, applied * 0.15f, 1, false);
    }
}

void GameWorld::damage_enemy(int enemy_idx, float amount, int source_kind, bool is_crit) {
    if (enemy_idx < 0 || enemy_idx >= static_cast<int>(m_enemies.size())) return;
    EnemyUnit& e = m_enemies[static_cast<size_t>(enemy_idx)];
    if (e.dead) return;
    const float curse_army_bonus = (e.curse_timer > 0.0f && source_kind == 1) ? 0.20f : 0.0f;
    const float curse_mult = (e.curse_timer > 0.0f) ? (1.0f + e.curse_vuln + curse_army_bonus) : 1.0f;
    const float applied = std::max(1.0f, amount * curse_mult);
    e.hp = std::max(0.0f, e.hp - applied);
    e.hit_flash_timer = 0.22f;
    e.player_aggro_timer = std::max(e.player_aggro_timer, (source_kind == 0) ? 14.0f : 12.0f);
    if (is_crit && !m_dead) {
        if (m_soul_conduit_rank > 0) {
            m_mana = std::min(m_max_mana, m_mana + static_cast<float>(m_soul_conduit_rank) * 8.0f);
        }
        if (m_syn_magic_blood && source_kind == 0) {
            m_hp = std::min(m_max_hp, m_hp + m_max_hp * 0.04f);
        }
    }
    const irr::video::SColor dmg_col = (source_kind == 1)
        ? color_f(0.28f, 0.68f, 1.0f)
        : (is_crit ? color_f(1.0f, 0.58f, 0.14f) : color_f(1.0f, 0.90f, 0.28f));
    spawn_floating_damage(
        e.pos + irr::core::vector3df(0.0f, e.target_height * e.tier_scale + e.hover_offset + 0.35f, 0.0f),
        applied, dmg_col, is_crit
    );
    if (e.hp <= 0.0f) {
        e.dead = true;
        e.death_elapsed = 0.0f;
        e.corpse_visible_until_sec = m_elapsed_sec + 3.0;
        e.player_aggro_timer = 0.0f;
        e.cached_target_kind = 0;
        e.respawn_at_sec = m_elapsed_sec + static_cast<double>(randf_range(35.0f, 45.0f));
        e.vel.set(0, 0, 0);
        if (e.ring_node) e.ring_node->setVisible(false);
        if (m_audio) m_audio->play_enemy_death(e.is_boss || e.is_miniboss);
        play_enemy_clip(e, "death", 1.0f, true);
        on_enemy_killed(e);
    } else {
        if (m_audio) m_audio->play_enemy_hit();
        play_enemy_clip(e, "hit", 1.15f, true);
    }
}

void GameWorld::on_enemy_killed(EnemyUnit& e) {
    m_kills_count += 1;
    update_quests_on_kill(e);
    award_xp(e.xp_reward);
    const int harvest_rank = get_talent_rank("soul_harvest");
    if (harvest_rank > 0) {
        m_mana = std::min(m_max_mana, m_mana + static_cast<float>(harvest_rank) * 14.0f);
        m_hp = std::min(m_max_hp, m_hp + static_cast<float>(harvest_rank) * 18.0f);
    }
    const int gold = LootSystem::roll_gold_for_kill(e.zone_level, e.tier);
    const auto drops = LootSystem::roll_drops_for_kill(e.zone_level, e.tier, e.mob_level);
    if (gold <= 0 && drops.empty()) return;

    if (m_auto_loot_enabled) {
        auto leftover = grant_loot_bundle(gold, drops);
        if (!leftover.empty()) {
            spawn_loot_pickup(e.pos, 0, leftover);
        }
    } else {
        spawn_loot_pickup(e.pos, gold, drops);
    }
}

void GameWorld::award_xp(int amount) {
    if (m_player_level >= MAX_PLAYER_LEVEL) {
        m_player_xp = m_player_xp_next;
        return;
    }
    m_player_xp += amount * clampi(m_xp_multiplier, 1, 100);
    bool leveled = false;
    while (m_player_level < MAX_PLAYER_LEVEL && m_player_xp >= m_player_xp_next) {
        m_player_xp -= m_player_xp_next;
        m_player_level += 1;
        m_talent_points += 1;
        m_player_xp_next = static_cast<int>(std::lround(static_cast<float>(m_player_xp_next) * 1.42f + 87.75f));
        leveled = true;
    }
    if (m_player_level >= MAX_PLAYER_LEVEL) {
        m_player_level = MAX_PLAYER_LEVEL;
        m_player_xp = m_player_xp_next;
    }
    if (leveled) {
        m_merchant_stock = LootSystem::generate_merchant_stock(m_player_level);
        apply_player_stats(true);
        if (m_audio) m_audio->play_level_up();
        char buf[96];
        snprintf(buf, sizeof(buf), "Новый уровень %d! +1 очко талантов [N]", m_player_level);
        push_toast(buf);
        push_log(std::string("[Система] Достигнут уровень ") + std::to_string(m_player_level) + "!", "system");
    }
}

void GameWorld::trigger_ability(const std::string& ability_id) {
    if (ability_id == "auto_fishing") {
        if (!m_learned_fishing) {
            push_toast("Изучите умение «Рыбалка» у Старого Рыболова в Святилище!");
            return;
        }
        m_auto_fishing_enabled = !m_auto_fishing_enabled;
        m_auto_fishing_restart_timer = 0.0f;
        if (m_audio) m_audio->play_ui_click();
        if (m_auto_fishing_enabled) {
            push_toast("Авторыбалка ВКЛ — заброс и подсечка выполняются автоматически");
            if (m_fishing_phase == FishingPhase::Idle) start_fishing();
        } else {
            push_toast("Авторыбалка ВЫКЛ — рыбалка в ручном режиме");
        }
        return;
    }
    if (ability_id == "fishing_rod") {
        if (m_auto_fishing_enabled) {
            m_auto_fishing_enabled = false;
            m_auto_fishing_restart_timer = 0.0f;
            push_toast("Авторыбалка выключена — ручное управление удочкой");
        }
        if (!m_learned_fishing) {
            push_toast("Изучите умение «Рыбалка» у Старого Рыболова в Святилище!");
            return;
        }
        if (m_fishing_phase == FishingPhase::Biting) {
            try_reel_fish();
        } else if (m_fishing_phase == FishingPhase::Casting || m_fishing_phase == FishingPhase::Waiting) {
            cancel_fishing(true);
        } else if (m_fishing_phase == FishingPhase::Idle) {
            start_fishing();
        }
        return;
    }
    if (ability_id == "summon_raft") {
        toggle_raft();
        return;
    }

    if (m_fishing_phase != FishingPhase::Idle && ability_id != "auto_attack") {
        m_auto_fishing_enabled = false;
        m_auto_fishing_restart_timer = 0.0f;
        cancel_fishing(false);
    }

    if (ability_id == "summon_minion") summon_unit_type("minion", true);
    else if (ability_id == "summon_tank") summon_unit_type("tank", true);
    else if (ability_id == "summon_mage") summon_unit_type("mage", true);
    else if (ability_id == "summon_crossbow") summon_unit_type("crossbow", true);
    else if (ability_id == "summon_squad") summon_squad();
    else if (ability_id == "blue_skull") cast_skull();
    else if (ability_id == "bone_blast") cast_bone_blast();
    else if (ability_id == "bone_shield") cast_bone_shield();
    else if (ability_id == "dark_heal") cast_dark_heal();
    else if (ability_id == "curse_weakness") cast_curse_weakness();
    else if (ability_id == "corpse_explosion") cast_corpse_explosion();
    else if (ability_id == "death_grip") cast_death_grip();
    else if (ability_id == "blood_frenzy") cast_blood_frenzy();
    else if (ability_id == "auto_attack") toggle_auto_attack();
    else if (ability_id == "attack_target") command_minions_attack();
    else if (ability_id == "recall_sanctuary") {
        if (m_recall_cd > 0.0f || m_portal_cast_remaining > 0.0f) return;
        if (m_portal_pair_active) {
            push_toast("Парные порталы уже открыты");
            return;
        }
        m_recall_cd = 8.0f;
        m_portal_cast_remaining = 3.0f;
        m_portal_return_pos = m_player_pos;
        m_portal_field_pos = m_player_pos;
        m_player_vel.X = 0.0f;
        m_player_vel.Z = 0.0f;
        if (m_audio) m_audio->play_cast();
        push_toast("Создание порталов: не двигайтесь 3 секунды");
    }
}

SquadCaps GameWorld::compute_squad_caps() const {
    const GearBonuses gear = LootSystem::compute_gear_bonuses(m_equipped_gear);
    SquadCaps c;
    c.tank = std::min(2, get_talent_rank("tank_ranks"));
    c.crossbow = std::min(5, get_talent_rank("crossbow_ranks"));
    c.mage = std::min(5, get_talent_rank("mage_ranks"));
    const int m_rank = get_talent_rank("minion_ranks");
    const int base_minions = (m_rank == 0) ? 1 : (2 + m_rank);
    const int legion_bonus = (get_talent_rank("legion") > 0) ? 2 : 0;
    const int triad_bonus = m_syn_triad ? 1 : 0;
    const int non_minion = c.tank + c.crossbow + c.mage;
    c.minion = std::min(base_minions + legion_bonus + triad_bonus + gear.max_minions, std::max(0, MAX_ARMY - non_minion));
    c.total = std::min(MAX_ARMY, non_minion + c.minion);
    return c;
}

float GameWorld::minion_hp_mult() const {
    const int armor_rank = get_talent_rank("bone_armor");
    const GearBonuses gear = LootSystem::compute_gear_bonuses(m_equipped_gear);
    const float syn_hp = m_syn_army_blood ? 0.20f : 0.0f;
    const float triad_hp = m_syn_triad ? 0.10f : 0.0f;
    return 1.0f + static_cast<float>(armor_rank) * 0.15f + syn_hp + triad_hp + static_cast<float>(m_player_level - 1) * 0.05f + static_cast<float>(gear.stamina) * 0.015f;
}

float GameWorld::minion_dmg_mult() const {
    const int unholy_rank = get_talent_rank("unholy_might");
    const int legion_rank = get_talent_rank("legion");
    const GearBonuses gear = LootSystem::compute_gear_bonuses(m_equipped_gear);
    const float scroll_bonus = (m_scroll_power_timer > 0.0f) ? 0.25f : 0.0f;
    const float triad_dmg = m_syn_triad ? 0.10f : 0.0f;
    const float magic_scale = m_syn_army_magic ? (static_cast<float>(gear.spell_power) * 0.0020f) : 0.0f;
    return 1.0f + static_cast<float>(unholy_rank) * 0.15f + (legion_rank > 0 ? 0.35f : 0.0f) +
           static_cast<float>(m_player_level - 1) * 0.04f + static_cast<float>(gear.spell_power) * 0.008f +
           scroll_bonus + triad_dmg + magic_scale;
}

static void configure_minion_stats(MinionUnit& u, float hp_mult, float dmg_mult, float admin_hp_mult, float admin_dmg_mult,
                                   bool syn_army_magic, int grave_rank, int unholy_rank, int vamp_rank, bool heal_partial) {
    float base_hp = 155.0f;
    float base_dmg = 22.0f;
    float extra_ranged = 1.0f;
    if (u.unit_type == "tank") {
        base_hp = 230.0f; base_dmg = 24.0f; u.attack_range = 2.3f; u.attack_interval = 1.35f;
    } else if (u.unit_type == "mage") {
        base_hp = 115.0f; base_dmg = 28.0f; u.attack_range = 14.0f; u.attack_interval = 1.55f;
        if (syn_army_magic) extra_ranged = 1.20f;
    } else if (u.unit_type == "crossbow") {
        base_hp = 130.0f; base_dmg = 26.0f; u.attack_range = 13.0f; u.attack_interval = 1.05f;
        if (syn_army_magic) extra_ranged = 1.20f;
    } else {
        u.attack_range = 2.1f; u.attack_interval = 1.25f;
    }
    const float old_max = u.max_hp;
    u.base_max_hp = std::round(base_hp * hp_mult);
    u.base_damage = std::round(base_dmg * dmg_mult * extra_ranged);
    u.max_hp = std::max(1.0f, std::round(u.base_max_hp * admin_hp_mult));
    u.damage = std::max(1.0f, std::round(u.base_damage * admin_dmg_mult));
    u.crit_chance = std::min(0.45f, static_cast<float>(grave_rank) * 0.06f + static_cast<float>(unholy_rank) * 0.01f);
    u.lifesteal_ratio = static_cast<float>(vamp_rank) * 0.08f;
    u.hp = heal_partial ? std::min(u.max_hp, u.hp + std::max(25.0f, u.max_hp - old_max)) : u.max_hp;
}

void GameWorld::reconcile_squad_caps() {
    const SquadCaps caps = compute_squad_caps();
    m_known_minions = clampi(m_known_minions, 1, caps.minion);
    m_known_tanks = clampi(m_known_tanks, 0, caps.tank);
    m_known_crossbows = clampi(m_known_crossbows, 0, caps.crossbow);
    m_known_mages = clampi(m_known_mages, 0, caps.mage);

    const auto slots = build_formation_slots(caps);
    const float hp_m = minion_hp_mult();
    const float dmg_m = minion_dmg_mult();
    const int vamp_rank = get_talent_rank("minion_vampirism");
    const int unholy_rank = get_talent_rank("unholy_might");

    std::unordered_map<std::string, std::vector<MinionUnit>> buckets;
    for (auto& u : m_minions) {
        buckets[u.unit_type].push_back(u);
    }

    std::vector<MinionUnit> updated;
    for (const auto& sl : slots) {
        auto& vec = buckets[sl.kind];
        if (!vec.empty()) {
            MinionUnit u = vec.front();
            vec.erase(vec.begin());
            u.form_local_x = sl.lx;
            u.form_local_z = sl.lz;
            configure_minion_stats(u, hp_m, dmg_m, m_admin_minion_hp, m_admin_minion_damage,
                                   m_syn_army_magic, m_grave_resilience_rank, unholy_rank, vamp_rank, true);
            updated.push_back(u);
        }
    }
    for (auto& kv : buckets) {
        for (auto& extra : kv.second) {
            if (extra.id == m_selected_minion_id) m_selected_minion_id = -1;
            if (extra.root) extra.root->remove();
        }
    }
    m_minions = std::move(updated);
}

void GameWorld::summon_squad() {
    if (m_dead) return;
    if (m_on_raft) {
        push_toast("На плоту некромант путешествует один. Сойдите на берег, чтобы восстановить отряд.");
        return;
    }
    const SquadCaps caps = compute_squad_caps();
    m_known_minions = clampi(m_known_minions, 1, caps.minion);
    m_known_tanks = clampi(m_known_tanks, 0, caps.tank);
    m_known_crossbows = clampi(m_known_crossbows, 0, caps.crossbow);
    m_known_mages = clampi(m_known_mages, 0, caps.mage);

    const auto slots = build_formation_slots(caps);
    const float hp_m = minion_hp_mult();
    const float dmg_m = minion_dmg_mult();
    const int vamp_rank = get_talent_rank("minion_vampirism");
    const int unholy_rank = get_talent_rank("unholy_might");

    auto known_limit = [&](const std::string& kind) -> int {
        if (kind == "tank") return m_known_tanks;
        if (kind == "crossbow") return m_known_crossbows;
        if (kind == "mage") return m_known_mages;
        return m_known_minions;
    };

    std::unordered_map<std::string, std::vector<MinionUnit>> buckets;
    for (auto& u : m_minions) {
        buckets[u.unit_type].push_back(u);
    }

    std::unordered_map<std::string, int> count_for_kind;
    int resurrected = 0;
    std::vector<MinionUnit> updated;
    for (const auto& sl : slots) {
        int& cnt = count_for_kind[sl.kind];
        auto& vec = buckets[sl.kind];
        if (!vec.empty()) {
            MinionUnit u = vec.front();
            vec.erase(vec.begin());
            u.form_local_x = sl.lx;
            u.form_local_z = sl.lz;
            configure_minion_stats(u, hp_m, dmg_m, m_admin_minion_hp, m_admin_minion_damage,
                                   m_syn_army_magic, m_grave_resilience_rank, unholy_rank, vamp_rank, true);
            updated.push_back(u);
            ++cnt;
        } else if (cnt < known_limit(sl.kind) && static_cast<int>(updated.size()) < MAX_ARMY) {
            MinionUnit u;
            u.id = m_next_minion_id++;
            u.unit_type = sl.kind;
            u.form_local_x = sl.lx;
            u.form_local_z = sl.lz;
            u.ai_timer = randf_range(0.0f, 0.22f);
            configure_minion_stats(u, hp_m, dmg_m, m_admin_minion_hp, m_admin_minion_damage,
                                   m_syn_army_magic, m_grave_resilience_rank, unholy_rank, vamp_rank, false);
            const float sx = m_player_pos.X + std::sin(m_model_yaw) * sl.lz + std::cos(m_model_yaw) * sl.lx;
            const float sz = m_player_pos.Z + std::cos(m_model_yaw) * sl.lz - std::sin(m_model_yaw) * sl.lx;
            u.pos.set(sx, effective_ground_y(sx, sz), sz);
            if (m_smgr) {
                u.root = m_smgr->addEmptySceneNode();
                u.root->setPosition(u.pos);
                auto it_ma = m_minion_assets.find(sl.kind);
                if (it_ma != m_minion_assets.end() && it_ma->second.valid) {
                    u.anim_node = m_smgr->addAnimatedMeshSceneNode(it_ma->second.mesh, u.root);
                    if (u.anim_node) {
                        const float desired_h = (sl.kind == "tank") ? 1.44f : ((sl.kind == "mage") ? 1.34f : ((sl.kind == "crossbow") ? 1.30f : 1.28f));
                        const std::string model_id = "skeleton_" + u.unit_type;
                        const ModelAdjustment adj = get_model_adjustment(model_id);
                        u.base_scale = (desired_h / std::max(0.05f, it_ma->second.height)) * adj.scale;
                        u.base_y = model_ground_offset(it_ma->second, u.base_scale, adj) + adj.ground_offset;
                        u.anim_node->setScale(irr::core::vector3df(u.base_scale));
                        u.anim_node->setPosition(irr::core::vector3df(0.0f, u.base_y, 0.0f));
                        u.anim_node->setRotation(compose_model_rotation(u.model_yaw * (180.0f / PI_F) + 180.0f, it_ma->second, adj));
                        u.action_lock_timer = 0.55f;
                        play_minion_clip(u, "spawn", 1.0f, true);
                    }
                }
                const irr::video::SColor rc = (sl.kind == "tank")
                    ? color_f(0.22f, 0.74f, 0.97f, 0.72f)
                    : ((sl.kind == "mage") ? color_f(0.75f, 0.52f, 0.99f, 0.72f)
                    : ((sl.kind == "crossbow") ? color_f(0.20f, 0.83f, 0.60f, 0.72f) : color_f(0.18f, 0.83f, 0.75f, 0.65f)));
                irr::scene::IMesh* rm = create_torus_mesh(0.40f, 0.46f, 14, 5, rc, true);
                u.ring_node = m_smgr->addMeshSceneNode(rm, u.root);
                rm->drop();
                if (u.ring_node) {
                    u.ring_node->setPosition(irr::core::vector3df(0.0f, 0.06f, 0.0f));
                    u.ring_node->setScale(irr::core::vector3df(1.0f, 0.16f, 1.0f));
                }
            }
            updated.push_back(u);
            ++cnt;
            ++resurrected;
        }
    }

    for (auto& kv : buckets) {
        for (auto& extra : kv.second) {
            if (extra.root) extra.root->remove();
        }
    }

    m_minions = std::move(updated);
    if (resurrected > 0) {
        m_action_lock_timer = 0.42f;
        play_player_clip("spell", 1.35f, true);
        if (m_audio) m_audio->play_summon();
        push_toast("Восстановлен строй: поднято павших миньонов (" + std::to_string(resurrected) + ")");
    } else {
        push_toast("Все ранее призванные миньоны уже в строю");
    }
}

void GameWorld::summon_unit_type(const std::string& kind, bool consume_mana) {
    if (m_on_raft) {
        push_toast("На плоту нельзя призывать миньонов. Сойдите на берег.");
        return;
    }
    const SquadCaps caps = compute_squad_caps();
    const int cap_for_kind = (kind == "tank") ? caps.tank : ((kind == "mage") ? caps.mage : ((kind == "crossbow") ? caps.crossbow : caps.minion));
    if (cap_for_kind <= 0) {
        push_toast("Откройте этот тип войск в окне талантов [N]!");
        return;
    }

    int existing_count = 0;
    for (const auto& u : m_minions) {
        if (u.unit_type == kind) ++existing_count;
    }
    if (existing_count >= cap_for_kind || static_cast<int>(m_minions.size()) >= MAX_ARMY) {
        push_toast("Достигнут лимит этого типа миньонов!");
        return;
    }

    if (consume_mana) {
        const float cost = (kind == "tank") ? 18.0f : ((kind == "mage" || kind == "crossbow") ? 16.0f : 12.0f);
        if (!spend_mana(cost)) return;
        m_action_lock_timer = 0.42f;
        play_player_clip("spell", 1.35f, true);
        if (m_audio) m_audio->play_summon();
    }

    const auto slots = build_formation_slots(caps);
    std::vector<SquadSlotSpec> kind_slots;
    for (const auto& s : slots) {
        if (s.kind == kind) kind_slots.push_back(s);
    }
    const float hp_m = minion_hp_mult();
    const float dmg_m = minion_dmg_mult();
    const int vamp_rank = get_talent_rank("minion_vampirism");
    const int unholy_rank = get_talent_rank("unholy_might");

    size_t next_slot = 0;
    for (size_t i = 0; i < m_minions.size() && next_slot < kind_slots.size(); ++i) {
        MinionUnit& u = m_minions[i];
        if (u.unit_type != kind) continue;
        u.form_local_x = kind_slots[next_slot].lx;
        u.form_local_z = kind_slots[next_slot].lz;
        configure_minion_stats(u, hp_m, dmg_m, m_admin_minion_hp, m_admin_minion_damage,
                               m_syn_army_magic, m_grave_resilience_rank, unholy_rank, vamp_rank, true);
        ++next_slot;
    }

    if (next_slot < kind_slots.size()) {
        MinionUnit u;
        u.id = m_next_minion_id++;
        u.unit_type = kind;
        u.form_local_x = kind_slots[next_slot].lx;
        u.form_local_z = kind_slots[next_slot].lz;
        u.ai_timer = randf_range(0.0f, 0.22f);
        configure_minion_stats(u, hp_m, dmg_m, m_admin_minion_hp, m_admin_minion_damage,
                               m_syn_army_magic, m_grave_resilience_rank, unholy_rank, vamp_rank, false);
        const float sx = m_player_pos.X + std::sin(m_model_yaw) * u.form_local_z + std::cos(m_model_yaw) * u.form_local_x;
        const float sz = m_player_pos.Z + std::cos(m_model_yaw) * u.form_local_z - std::sin(m_model_yaw) * u.form_local_x;
        u.pos.set(sx, effective_ground_y(sx, sz), sz);
        if (m_smgr) {
            u.root = m_smgr->addEmptySceneNode();
            u.root->setPosition(u.pos);
            auto it_ma = m_minion_assets.find(kind);
            if (it_ma != m_minion_assets.end() && it_ma->second.valid) {
                u.anim_node = m_smgr->addAnimatedMeshSceneNode(it_ma->second.mesh, u.root);
                if (u.anim_node) {
                    const float desired_h = (kind == "tank") ? 1.44f : ((kind == "mage") ? 1.34f : ((kind == "crossbow") ? 1.30f : 1.28f));
                    const std::string model_id = "skeleton_" + u.unit_type;
                    const ModelAdjustment adj = get_model_adjustment(model_id);
                    u.base_scale = (desired_h / std::max(0.05f, it_ma->second.height)) * adj.scale;
                    u.base_y = model_ground_offset(it_ma->second, u.base_scale, adj) + adj.ground_offset;
                    u.anim_node->setScale(irr::core::vector3df(u.base_scale));
                    u.anim_node->setPosition(irr::core::vector3df(0.0f, u.base_y, 0.0f));
                    u.anim_node->setRotation(compose_model_rotation(u.model_yaw * (180.0f / PI_F) + 180.0f, it_ma->second, adj));
                    u.action_lock_timer = 0.55f;
                    play_minion_clip(u, "spawn", 1.0f, true);
                }
            }
            const irr::video::SColor rc = (kind == "tank")
                ? color_f(0.22f, 0.74f, 0.97f, 0.72f)
                : ((kind == "mage") ? color_f(0.75f, 0.52f, 0.99f, 0.72f)
                : ((kind == "crossbow") ? color_f(0.20f, 0.83f, 0.60f, 0.72f) : color_f(0.18f, 0.83f, 0.75f, 0.65f)));
            irr::scene::IMesh* rm = create_torus_mesh(0.40f, 0.46f, 14, 5, rc, true);
            u.ring_node = m_smgr->addMeshSceneNode(rm, u.root);
            rm->drop();
            if (u.ring_node) {
                u.ring_node->setPosition(irr::core::vector3df(0.0f, 0.06f, 0.0f));
                u.ring_node->setScale(irr::core::vector3df(1.0f, 0.16f, 1.0f));
            }
        }
        m_minions.push_back(u);
    }

    const int new_alive = existing_count + 1;
    if (kind == "tank") m_known_tanks = clampi(std::max(m_known_tanks, new_alive), 0, cap_for_kind);
    else if (kind == "crossbow") m_known_crossbows = clampi(std::max(m_known_crossbows, new_alive), 0, cap_for_kind);
    else if (kind == "mage") m_known_mages = clampi(std::max(m_known_mages, new_alive), 0, cap_for_kind);
    else m_known_minions = clampi(std::max(m_known_minions, new_alive), 1, cap_for_kind);
}

int GameWorld::get_talent_rank(const std::string& id) const {
    auto it = m_talent_ranks.find(id);
    return (it != m_talent_ranks.end()) ? it->second : 0;
}

void GameWorld::allocate_talent(const std::string& talent_id) {
    if (m_talent_points <= 0) return;
    const auto& defs = WorldData::get_talent_defs();
    const TalentDef* found = nullptr;
    for (const auto& td : defs) {
        if (td.id == talent_id) { found = &td; break; }
    }
    if (!found) return;
    const int cur = get_talent_rank(talent_id);
    if (cur >= found->max_rank || m_player_level < found->min_level) return;
    if (!found->req_id.empty() && get_talent_rank(found->req_id) < found->req_rank) return;

    m_talent_ranks[talent_id] = cur + 1;
    m_talent_points -= 1;
    if (m_audio) m_audio->play_ui_click();
    apply_player_stats(false);
    reconcile_squad_caps();
}

void GameWorld::respec_talents() {
    int spent = 0;
    for (const auto& kv : m_talent_ranks) spent += kv.second;
    if (spent == 0) return;
    const int cost = get_respec_cost();
    if (m_player_gold < cost) {
        char buf[96];
        snprintf(buf, sizeof(buf), "Недостаточно золота для сброса (%d зол.)!", cost);
        push_toast(buf);
        return;
    }
    m_player_gold -= cost;
    for (auto& kv : m_talent_ranks) kv.second = 0;
    m_talent_points += spent;
    if (m_audio) m_audio->play_ui_click();
    if (cost == 0) push_toast("Таланты сброшены!");
    else {
        char buf[96];
        snprintf(buf, sizeof(buf), "Таланты сброшены (-%d зол.)", cost);
        push_toast(buf);
    }
    apply_player_stats(false);
    reconcile_squad_caps();
}

void GameWorld::apply_player_stats(bool restore_full) {
    const int lvl_bonus = std::max(0, m_player_level - 1);
    const int skull_rank = get_talent_rank("skull_mastery");
    const int mana_rank = get_talent_rank("mana_well");
    const int dark_crit_rank = get_talent_rank("dark_crit");
    const int nova_rank = get_talent_rank("bone_nova_power");
    const int imbue_rank = get_talent_rank("arcane_imbue");
    const int eff_rank = get_talent_rank("mana_efficiency");
    const int conduit_rank = get_talent_rank("soul_conduit");
    const int armor_rank = get_talent_rank("bone_armor");
    const int heal_rank = get_talent_rank("heal_mastery");
    const int fort_rank = get_talent_rank("crimson_fortitude");
    const int vamp_rank = get_talent_rank("minion_vampirism");
    const int pact_rank = get_talent_rank("dark_pact");

    const int pts_army = get_branch_points("army");
    const int pts_magic = get_branch_points("magic");
    const int pts_blood = get_branch_points("blood");
    m_syn_army_magic = (pts_army >= 6 && pts_magic >= 6);
    m_syn_army_blood = (pts_army >= 6 && pts_blood >= 6);
    m_syn_magic_blood = (pts_magic >= 6 && pts_blood >= 6);
    m_syn_triad = (pts_army >= 5 && pts_magic >= 5 && pts_blood >= 5);

    const GearBonuses gear = LootSystem::compute_gear_bonuses(m_equipped_gear);

    const int intellect = 10 + lvl_bonus * 2 + gear.intellect;
    const int stamina = 12 + lvl_bonus * 2 + gear.stamina;
    const int armor_val = gear.armor + armor_rank * 16 + ((m_scroll_armor_timer > 0.0f) ? 65 : 0);

    const float prev_hp = m_max_hp;
    const float prev_mana = m_max_mana;
    const float triad_mult = m_syn_triad ? 1.10f : 1.0f;
    const float hp_mult = (1.0f + static_cast<float>(armor_rank) * 0.08f) * ((m_scroll_armor_timer > 0.0f) ? 1.20f : 1.0f) * triad_mult;
    const float hp_flat = ((pact_rank == 1) ? 120.0f : ((pact_rank >= 2) ? 220.0f : 0.0f)) + static_cast<float>(fort_rank) * 45.0f;

    m_max_hp = std::round((28.0f + static_cast<float>(stamina) * 3.0f + hp_flat) * hp_mult * m_admin_player_hp);
    m_max_mana = (40.0f + static_cast<float>(intellect) * 12.0f + static_cast<float>(mana_rank) * 45.0f) * 0.80f * triad_mult;
    m_mana_regen = (4.5f + static_cast<float>(intellect) * 0.12f + static_cast<float>(lvl_bonus) * 0.25f) * (1.0f + static_cast<float>(mana_rank) * 0.25f);

    const float sp_scroll = (m_scroll_power_timer > 0.0f) ? 1.25f : 1.0f;
    const float sp_shield_syn = (m_syn_magic_blood && m_bone_shield_timer > 0.0f) ? 1.15f : 1.0f;
    m_spell_power = std::round((36.0f + static_cast<float>(intellect) * 1.2f + static_cast<float>(gear.spell_power) + static_cast<float>(lvl_bonus) * 3.5f) *
                               (1.0f + static_cast<float>(skull_rank) * 0.16f + static_cast<float>(imbue_rank) * 0.10f) *
                               sp_scroll * sp_shield_syn * triad_mult);
    m_armor_rating = armor_val;
    m_skull_mastery_rank = skull_rank;
    m_frost_nova_skull_rank = get_talent_rank("frost_nova_skull");
    m_bone_shield_rank = get_talent_rank("bone_shield");
    m_dark_pact_rank = pact_rank;
    m_curse_weakness_rank = get_talent_rank("curse_weakness");
    m_corpse_explosion_rank = get_talent_rank("corpse_explosion");
    m_death_grip_rank = get_talent_rank("death_grip");
    m_blood_frenzy_rank = get_talent_rank("blood_frenzy");
    m_soul_conduit_rank = conduit_rank;
    m_crimson_fortitude_rank = fort_rank;
    m_grave_resilience_rank = get_talent_rank("grave_resilience");
    m_arcane_imbue_rank = imbue_rank;
    m_skeletal_swiftness_rank = get_talent_rank("skeletal_swiftness");

    m_spell_crit_chance = std::min(0.65f, 0.05f + static_cast<float>(dark_crit_rank) * 0.06f);
    m_crit_damage_mult = 1.75f + static_cast<float>(conduit_rank) * 0.12f;
    m_mana_cost_mult = std::max(0.50f, 1.0f - static_cast<float>(eff_rank) * 0.08f);
    m_cooldown_mult = std::max(0.55f, (1.0f - static_cast<float>(eff_rank) * 0.07f) * (m_syn_army_magic ? 0.90f : 1.0f));
    m_nova_power_mult = 1.0f + static_cast<float>(nova_rank) * 0.22f;
    m_nova_radius_bonus = static_cast<float>(nova_rank) * 0.5f;
    m_nova_cd_reduction = 0.0f;
    m_heal_mult = 1.0f + static_cast<float>(heal_rank) * 0.20f;
    m_minion_vampirism_ratio = static_cast<float>(vamp_rank) * 0.06f;

    m_stats.intellect = intellect;
    m_stats.stamina = stamina;
    m_stats.spell_power = m_spell_power;
    m_stats.armor = armor_val;
    m_stats.crit_pct = static_cast<int>(std::lround(m_spell_crit_chance * 100.0f));
    m_stats.max_minions_bonus = gear.max_minions;
    const float staff_imbue_mult = 1.0f + static_cast<float>(imbue_rank) * 0.14f;
    m_staff_attack_damage = std::max(6, static_cast<int>(std::lround(
        (6.0f + static_cast<float>(lvl_bonus) * 2.0f + static_cast<float>(gear.attack_damage)) * sp_scroll * staff_imbue_mult * sp_shield_syn
    )));
    m_stats.attack_damage = m_staff_attack_damage;

    if (restore_full) {
        m_hp = m_max_hp;
        m_mana = m_max_mana;
    } else {
        m_hp = std::min(m_max_hp, m_hp + std::max(0.0f, m_max_hp - prev_hp));
        m_mana = std::min(m_max_mana, m_mana + std::max(0.0f, m_max_mana - prev_mana));
    }
}

void GameWorld::activate_buff_slot(const std::string& id) {
    if (std::find(m_active_buff_order.begin(), m_active_buff_order.end(), id) == m_active_buff_order.end()) {
        m_active_buff_order.push_back(id);
    }
}

std::vector<ActiveBuffDisplay> GameWorld::get_active_buffs() const {
    std::vector<ActiveBuffDisplay> out;
    for (const auto& id : m_active_buff_order) {
        if (out.size() >= 4) break;
        if (id == "scroll_power" && m_scroll_power_timer > 0.0f) {
            out.push_back({
                "scroll_power",
                "Тёмная мощь",
                "+25% к силе заклинаний и урону армии и посоха.",
                m_scroll_power_timer, 60.0f,
                color_f(0.75f, 0.42f, 0.98f)
            });
        } else if (id == "scroll_armor" && m_scroll_armor_timer > 0.0f) {
            out.push_back({
                "scroll_armor",
                "Костяная броня",
                "+65 к броне и +20% к максимальному здоровью.",
                m_scroll_armor_timer, 60.0f,
                color_f(0.95f, 0.76f, 0.24f)
            });
        } else if (id == "bone_shield" && m_bone_shield_timer > 0.0f) {
            out.push_back({
                "bone_shield",
                "Костяной щит",
                (m_bone_shield_rank >= 3) ? "-60% урона и +26% скорости." : ((m_bone_shield_rank == 2) ? "-52% урона и +22% скорости." : "-45% урона и +18% скорости."),
                m_bone_shield_timer, 6.5f,
                color_f(0.32f, 0.84f, 0.98f)
            });
        } else if (id == "blood_frenzy" && m_blood_frenzy_timer > 0.0f) {
            out.push_back({
                "blood_frenzy",
                "Кровавое неистовство",
                "Ускорение атак армии/посоха и +15% вампиризма.",
                m_blood_frenzy_timer, 10.0f,
                color_f(0.95f, 0.26f, 0.34f)
            });
        }
    }
    return out;
}

void GameWorld::update_portals(float delta) {
    m_portal_touch_cooldown = std::max(0.0f, m_portal_touch_cooldown - delta);
    if (m_portal_cast_remaining > 0.0f) {
        m_portal_cast_remaining = std::max(0.0f, m_portal_cast_remaining - delta);
        if (m_portal_cast_remaining <= 0.0f) create_portal_pair();
    }
    if (!m_portal_pair_active) return;

    m_portal_lifetime = std::max(0.0f, m_portal_lifetime - delta);
    if (m_portal_lifetime <= 0.0f) {
        if (m_portal_field_root) { m_portal_field_root->remove(); m_portal_field_root = nullptr; }
        if (m_portal_sanctuary_root) { m_portal_sanctuary_root->remove(); m_portal_sanctuary_root = nullptr; }
        m_portal_pair_active = false;
        m_portal_entry_armed = false;
        push_toast("Парные порталы закрылись");
        return;
    }

    const float field_d2 = m_player_pos.getDistanceFromSQ(m_portal_field_pos);
    const float sanctuary_d2 = m_player_pos.getDistanceFromSQ(m_portal_sanctuary_pos);
    if (!m_portal_entry_armed) {
        if (field_d2 > 9.0f && sanctuary_d2 > 9.0f) m_portal_entry_armed = true;
        return;
    }
    if (m_portal_touch_cooldown > 0.0f) return;
    if (field_d2 <= 3.24f) {
        teleport_to_portal_destination(m_portal_sanctuary_pos, irr::core::vector3df(0.0f, 0.0f, 2.8f));
        m_portal_touch_cooldown = 1.25f;
        push_toast("Переход через портал в Святилище");
    } else if (sanctuary_d2 <= 3.24f) {
        teleport_to_portal_destination(m_portal_return_pos, irr::core::vector3df(0.0f, 0.0f, 0.0f));
        m_portal_touch_cooldown = 1.25f;
        push_toast("Переход через портал в исходную зону");
    }
}

void GameWorld::create_portal_pair() {
    // Place the field gate a short step in front of the caster so the cast
    // cannot count as entering the portal on the same frame it appears.
    const irr::core::vector3df forward(std::sin(m_cam_yaw), 0.0f, std::cos(m_cam_yaw));
    m_portal_field_pos = m_portal_return_pos + forward * 2.2f;
    m_portal_field_pos.Y = WorldData::get_terrain_height(m_portal_field_pos.X, m_portal_field_pos.Z);
    const float sanctuary_gate_z = SAFE_ZONE_RADIUS * 0.55f;
    m_portal_sanctuary_pos.set(0.0f, WorldData::get_terrain_height(0.0f, sanctuary_gate_z), sanctuary_gate_z);
    auto make_portal = [&](const irr::core::vector3df& pos, irr::video::SColor color) -> irr::scene::ISceneNode* {
        if (!m_smgr) return nullptr;
        irr::scene::ISceneNode* root = m_smgr->addEmptySceneNode();
        if (!root) return nullptr;
        root->setPosition(pos + irr::core::vector3df(0.0f, 0.02f, 0.0f));
        irr::scene::IMesh* ring_mesh = create_torus_mesh(0.70f, 0.88f, 32, 8, color, true);
        if (ring_mesh) {
            irr::scene::IMeshSceneNode* ring = m_smgr->addMeshSceneNode(ring_mesh, root);
            ring_mesh->drop();
            if (ring) {
                ring->setPosition(irr::core::vector3df(0.0f, 1.15f, 0.0f));
                ring->setRotation(irr::core::vector3df(90.0f, 0.0f, 0.0f));
                ring->setScale(irr::core::vector3df(1.0f, 1.65f, 1.0f));
            }
        }
        irr::scene::IMesh* inner_mesh = create_torus_mesh(0.48f, 0.57f, 28, 6, color, true);
        if (inner_mesh) {
            irr::scene::IMeshSceneNode* inner = m_smgr->addMeshSceneNode(inner_mesh, root);
            inner_mesh->drop();
            if (inner) {
                inner->setPosition(irr::core::vector3df(0.0f, 1.15f, 0.0f));
                inner->setRotation(irr::core::vector3df(90.0f, 0.0f, 0.0f));
                inner->setScale(irr::core::vector3df(1.0f, 1.65f, 1.0f));
            }
        }
        return root;
    };
    if (m_portal_field_root) m_portal_field_root->remove();
    if (m_portal_sanctuary_root) m_portal_sanctuary_root->remove();
    m_portal_field_root = make_portal(m_portal_field_pos, color_f(0.18f, 0.74f, 0.98f));
    m_portal_sanctuary_root = make_portal(m_portal_sanctuary_pos, color_f(0.36f, 0.92f, 0.72f));
    m_portal_pair_active = true;
    m_portal_entry_armed = true;
    m_portal_lifetime = 300.0f;
    push_toast("Парные порталы открыты на 5 минут");
}

void GameWorld::teleport_to_portal_destination(const irr::core::vector3df& destination, const irr::core::vector3df& exit_offset) {
    cancel_fishing(false);
    if (m_on_raft) {
        m_on_raft = false;
        if (m_raft_node) m_raft_node->setVisible(false);
    }
    const float tx = destination.X + exit_offset.X;
    const float tz = destination.Z + exit_offset.Z;
    m_player_pos.set(tx, effective_ground_y(tx, tz), tz);
    m_player_vel.set(0.0f, 0.0f, 0.0f);
    m_on_floor = true;
    if (m_player_root) m_player_root->setPosition(m_player_pos);
    for (auto& u : m_minions) {
        const float sx = m_player_pos.X + std::sin(m_model_yaw) * u.form_local_z + std::cos(m_model_yaw) * u.form_local_x;
        const float sz = m_player_pos.Z + std::cos(m_model_yaw) * u.form_local_z - std::sin(m_model_yaw) * u.form_local_x;
        u.pos.set(sx, effective_ground_y(sx, sz), sz);
        u.vel.set(0.0f, 0.0f, 0.0f);
        if (u.root) u.root->setPosition(u.pos);
    }
    update_enemies_and_culling(0.0f);
    refresh_minimap_blips();
}

void GameWorld::teleport_to_zone(int zone_level) {
    if (m_dead) return;
    cancel_fishing(false);
    if (m_on_raft) {
        m_on_raft = false;
        if (m_raft_node) m_raft_node->setVisible(false);
    }
    float target_r = 0.0f;
    if (zone_level >= 1 && zone_level <= 6) {
        const auto& specs = WorldData::get_zone_specs();
        target_r = specs[static_cast<size_t>(zone_level - 1)].min_radius + 8.0f;
    } else if (zone_level == 7) {
        target_r = BOSS_ZONE_MIN_RADIUS + 8.0f;
    }
    const float ty = effective_ground_y(0.0f, target_r);
    m_player_pos.set(0.0f, ty, target_r);
    m_player_vel.set(0, 0, 0);
    m_on_floor = true;
    if (m_player_root) m_player_root->setPosition(m_player_pos);

    for (auto& u : m_minions) {
        const float sx = m_player_pos.X + std::sin(m_model_yaw) * u.form_local_z + std::cos(m_model_yaw) * u.form_local_x;
        const float sz = m_player_pos.Z + std::cos(m_model_yaw) * u.form_local_z - std::sin(m_model_yaw) * u.form_local_x;
        u.pos.set(sx, effective_ground_y(sx, sz), sz);
        u.vel.set(0.0f, 0.0f, 0.0f);
        if (u.root) u.root->setPosition(u.pos);
    }
    update_enemies_and_culling(0.0f);
    refresh_minimap_blips();
}

int GameWorld::get_inventory_capacity() const {
    int total = BASE_BAG_SLOTS;
    for (const auto& b : m_bag_slots) {
        if (b.valid) total += b.bag_capacity;
    }
    return total;
}

void GameWorld::sync_inventory_size() {
    const size_t cap = static_cast<size_t>(get_inventory_capacity());
    while (m_inventory.size() < cap) {
        Item empty;
        empty.valid = false;
        m_inventory.push_back(empty);
    }
    if (m_inventory.size() > cap) {
        m_inventory.resize(cap);
    }
}

bool GameWorld::add_item_to_inventory(Item item) {
    sync_inventory_size();
    const size_t cap = m_inventory.size();
    if (item.kind == "consumable") {
        int add_cnt = std::max(1, item.count);
        for (size_t i = 0; i < cap; ++i) {
            if (m_inventory[i].valid && m_inventory[i].kind == "consumable" && m_inventory[i].effect_id == item.effect_id) {
                const int cur_cnt = m_inventory[i].count;
                if (cur_cnt < 20) {
                    const int take = std::min(add_cnt, 20 - cur_cnt);
                    m_inventory[i].count = cur_cnt + take;
                    add_cnt -= take;
                    if (add_cnt <= 0) return true;
                }
            }
        }
        item.count = add_cnt;
    }
    for (size_t i = 0; i < cap; ++i) {
        if (!m_inventory[i].valid) {
            m_inventory[i] = item;
            return true;
        }
    }
    return false;
}

std::vector<Item> GameWorld::grant_loot_bundle(int gold, const std::vector<Item>& items) {
    std::vector<Item> leftover;
    if (gold > 0) m_player_gold += gold;
    std::string names;
    for (const auto& it : items) {
        if (add_item_to_inventory(it)) {
            if (!names.empty()) names += ", ";
            names += it.name;
        } else {
            leftover.push_back(it);
        }
    }
    if (gold > 0 || !names.empty()) {
        if (m_audio) m_audio->play_loot();
        if (!names.empty()) {
            push_toast("Получено: " + names + " (+" + std::to_string(gold) + " зол.)");
        } else if (gold > 0 && !m_auto_loot_enabled) {
            push_toast("Получено золото: +" + std::to_string(gold));
        }
    }
    return leftover;
}

void GameWorld::spawn_loot_pickup(const irr::core::vector3df& pos, int gold, const std::vector<Item>& items) {
    LootPickupEntity pk;
    pk.id = m_next_pickup_id++;
    pk.pos.set(pos.X, WorldData::get_terrain_height(pos.X, pos.Z) + 0.02f, pos.Z);
    pk.gold_amount = gold;
    pk.items = items;

    std::string best_rarity = "common";
    bool has_bag = false;
    auto rarity_rank = [](const std::string& r) -> int {
        if (r == "poor") return 0;
        if (r == "common") return 1;
        if (r == "uncommon") return 2;
        if (r == "rare") return 3;
        if (r == "epic") return 4;
        return 5;
    };
    for (const auto& it : items) {
        if (it.kind == "bag") {
            has_bag = true;
            best_rarity = "epic";
        } else if (rarity_rank(it.rarity) > rarity_rank(best_rarity)) {
            best_rarity = it.rarity;
        }
    }
    pk.color = items.empty() ? color_f(0.98f, 0.80f, 0.22f) : LootSystem::get_rarity_color(best_rarity);
    pk.label = items.empty() ? (std::to_string(gold) + " зол.") : items.front().name;

    if (m_smgr) {
        pk.root = m_smgr->addEmptySceneNode();
        pk.root->setPosition(pk.pos);
        irr::scene::IMesh* bm = items.empty()
            ? create_cylinder_mesh(0.044f, 0.048f, 0.028f, 12, pk.color, true)
            : create_box_mesh(has_bag ? irr::core::vector3df(0.52f, 0.38f, 0.42f) : irr::core::vector3df(0.46f, 0.34f, 0.36f), pk.color, true);
        pk.bob_node = m_smgr->addMeshSceneNode(bm, pk.root);
        bm->drop();
        if (pk.bob_node) pk.bob_node->setPosition(irr::core::vector3df(0.0f, items.empty() ? 0.10f : 0.34f, 0.0f));

        if (!items.empty()) {
            irr::video::SColor bc = pk.color;
            bc.setAlpha(95);
            irr::scene::IMesh* beam_m = create_cylinder_mesh(0.04f, 0.14f, 1.85f, 10, bc, true);
            beam_m->getMeshBuffer(0)->getMaterial().MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
            pk.beam_node = m_smgr->addMeshSceneNode(beam_m, pk.root);
            beam_m->drop();
            if (pk.beam_node) pk.beam_node->setPosition(irr::core::vector3df(0.0f, 0.95f, 0.0f));
        }
    }
    m_pickups.push_back(pk);
}

void GameWorld::collect_pickup(size_t pickup_idx) {
    if (pickup_idx >= m_pickups.size()) return;
    LootPickupEntity& pk = m_pickups[pickup_idx];
    if (pk.collected) return;
    auto leftover = grant_loot_bundle(pk.gold_amount, pk.items);
    if (leftover.empty()) {
        pk.collected = true;
    } else {
        pk.gold_amount = 0;
        pk.items = leftover;
        push_toast("Инвентарь переполнен!");
    }
}

void GameWorld::collect_nearby_loot() {
    bool any = false;
    for (int i = static_cast<int>(m_pickups.size()) - 1; i >= 0; --i) {
        if (m_pickups[static_cast<size_t>(i)].collected) continue;
        if (m_pickups[static_cast<size_t>(i)].pos.getDistanceFromSQ(m_player_pos) <= 144.0f) {
            collect_pickup(static_cast<size_t>(i));
            any = true;
        }
    }
    if (!any) push_toast("Рядом нет трофеев для сбора");
}

void GameWorld::equip_or_use_item(int inv_idx) {
    if (inv_idx < 0 || inv_idx >= static_cast<int>(m_inventory.size())) return;
    Item& item = m_inventory[static_cast<size_t>(inv_idx)];
    if (!item.valid) return;

    if (item.kind == "consumable") {
        if (m_dead) return;
        bool used = false;
        if (item.effect_id == "potion_hp") {
            m_hp = std::min(m_max_hp, m_hp + m_max_hp * 0.55f);
            spawn_pulse_ring(m_player_pos, color_f(0.92f, 0.24f, 0.30f), 2.5f);
            push_toast("Здоровье восстановлено зельем!");
            used = true;
        } else if (item.effect_id == "potion_mana") {
            m_mana = std::min(m_max_mana, m_mana + m_max_mana * 0.60f);
            spawn_pulse_ring(m_player_pos, color_f(0.22f, 0.62f, 0.98f), 2.5f);
            push_toast("Мана восстановлена флаконом!");
            used = true;
        } else if (item.effect_id == "scroll_power") {
            m_scroll_power_timer = 60.0f;
            activate_buff_slot("scroll_power");
            spawn_pulse_ring(m_player_pos, color_f(0.75f, 0.42f, 0.98f), 3.0f);
            push_toast("Свиток тёмной мощи активен (60с)!");
            used = true;
        } else if (item.effect_id == "scroll_armor") {
            m_scroll_armor_timer = 60.0f;
            activate_buff_slot("scroll_armor");
            spawn_pulse_ring(m_player_pos, color_f(0.92f, 0.78f, 0.28f), 3.0f);
            push_toast("Свиток костяной брони активен (60с)!");
            used = true;
        }
        if (used) {
            item.count -= 1;
            if (item.count <= 0) item.valid = false;
            if (m_audio) m_audio->play_cast();
            apply_player_stats(false);
            reconcile_squad_caps();
        }
        return;
    }

    if (item.kind == "bag") {
        int empty_bag = -1;
        for (int i = 0; i < EXTRA_BAG_SLOTS; ++i) {
            if (!m_bag_slots[static_cast<size_t>(i)].valid) { empty_bag = i; break; }
        }
        if (empty_bag == -1) {
            push_toast("Все 8 слотов сумок уже заняты!");
            return;
        }
        m_bag_slots[static_cast<size_t>(empty_bag)] = item;
        item.valid = false;
        sync_inventory_size();
        if (m_audio) m_audio->play_loot();
        char buf[96];
        snprintf(buf, sizeof(buf), "Надета сумка +%d яч. (всего %d)", m_bag_slots[static_cast<size_t>(empty_bag)].bag_capacity, get_inventory_capacity());
        push_toast(buf);
        return;
    }

    if (item.kind == "fish") {
        push_toast("Улов можно выгодно продать Интенданту Моргрейну!");
        return;
    }

    if (item.item_level > m_player_level) {
        push_toast("Нельзя надеть предмет выше вашего уровня!");
        return;
    }
    auto it_eq = m_equipped_gear.find(item.slot);
    if (it_eq == m_equipped_gear.end()) return;
    Item prev = it_eq->second;
    it_eq->second = item;
    m_inventory[static_cast<size_t>(inv_idx)] = prev;
    if (m_audio) m_audio->play_ui_click();
    m_char_equip_anim_req = true;
    apply_player_stats(false);
    reconcile_squad_caps();
}

void GameWorld::unequip_gear(const std::string& slot_id) {
    auto it = m_equipped_gear.find(slot_id);
    if (it == m_equipped_gear.end() || !it->second.valid) return;
    if (!add_item_to_inventory(it->second)) {
        push_toast("Нет свободного места в сумках!");
        return;
    }
    it->second.valid = false;
    if (m_audio) m_audio->play_ui_click();
    apply_player_stats(false);
    reconcile_squad_caps();
}

void GameWorld::unequip_bag(int bag_idx) {
    if (bag_idx < 0 || bag_idx >= EXTRA_BAG_SLOTS) return;
    Item& b = m_bag_slots[static_cast<size_t>(bag_idx)];
    if (!b.valid) return;
    const int new_cap = get_inventory_capacity() - b.bag_capacity;
    std::vector<Item> non_empty;
    for (const auto& it : m_inventory) {
        if (it.valid) non_empty.push_back(it);
    }
    if (static_cast<int>(non_empty.size()) >= new_cap) {
        push_toast("Освободите место, чтобы снять эту сумку!");
        return;
    }
    Item removed = b;
    b.valid = false;
    m_inventory.clear();
    for (const auto& it : non_empty) m_inventory.push_back(it);
    m_inventory.push_back(removed);
    sync_inventory_size();
    if (m_audio) m_audio->play_ui_click();
}

void GameWorld::sell_item(int inv_idx) {
    if (inv_idx < 0 || inv_idx >= static_cast<int>(m_inventory.size())) return;
    Item& it = m_inventory[static_cast<size_t>(inv_idx)];
    if (!it.valid) return;
    const int val = std::max(1, it.gold_value);
    m_player_gold += val;
    const std::string nm = it.name;
    it.valid = false;
    if (m_audio) m_audio->play_loot();
    push_toast("Продано: " + nm + " (+" + std::to_string(val) + " зол.)");
}

void GameWorld::discard_item(int inv_idx) {
    if (inv_idx < 0 || inv_idx >= static_cast<int>(m_inventory.size())) return;
    if (!m_inventory[static_cast<size_t>(inv_idx)].valid) return;
    m_inventory[static_cast<size_t>(inv_idx)].valid = false;
    if (m_audio) m_audio->play_ui_click();
}

void GameWorld::buy_merchant_item(int stock_idx) {
    if (stock_idx < 0 || stock_idx >= static_cast<int>(m_merchant_stock.size())) {
        push_toast("Этот товар больше недоступен. Обновите лавку.");
        return;
    }
    Item& stock_item = m_merchant_stock[static_cast<size_t>(stock_idx)];
    if (!stock_item.valid) {
        push_toast("Этот товар уже продан.");
        return;
    }
    const Item it = stock_item;
    const int price = std::max(1, it.buy_price);
    if (m_player_gold < price) {
        push_toast("Недостаточно золота (" + std::to_string(price) + " зол.)!");
        return;
    }
    if (!add_item_to_inventory(it)) {
        push_toast("Нет свободного места в сумках!");
        return;
    }
    m_player_gold -= price;
    // Keep the slot stable: UI click zones refer to stock indices for the current frame.
    // Marking a purchased item as sold avoids index shifts and accidental stale clicks.
    stock_item.valid = false;
    if (m_audio) m_audio->play_loot();
    push_toast("Куплено: " + it.name + " (-" + std::to_string(price) + " зол.)");
}

void GameWorld::buy_consumable(const std::string& effect_id) {
    const Item it = LootSystem::make_consumable(effect_id, 1);
    const int price = std::max(1, it.buy_price);
    if (m_player_gold < price) {
        push_toast("Недостаточно золота (" + std::to_string(price) + " зол.)!");
        return;
    }
    if (!add_item_to_inventory(it)) {
        push_toast("Нет свободного места в сумках!");
        return;
    }
    m_player_gold -= price;
    if (m_audio) m_audio->play_loot();
    push_toast("Куплено: " + it.name + " (-" + std::to_string(price) + " зол.)");
}

void GameWorld::refresh_merchant() {
    const int cost = 15;
    if (m_player_gold < cost) {
        push_toast("Нужно 15 золота для обновления лавки!");
        return;
    }
    m_player_gold -= cost;
    m_merchant_stock = LootSystem::generate_merchant_stock(m_player_level);
    if (m_audio) m_audio->play_ui_click();
    push_toast("Ассортимент лавки обновлён (-15 зол.)");
}

void GameWorld::upgrade_equipped(const std::string& slot_id) {
    auto it = m_equipped_gear.find(slot_id);
    if (it == m_equipped_gear.end() || !it->second.valid) return;
    if (it->second.upgrade_level >= 3) {
        push_toast("Предмет уже улучшен до максимума (+3)!");
        return;
    }
    const int cost = LootSystem::get_upgrade_cost(it->second);
    if (m_player_gold < cost) {
        push_toast("Недостаточно золота для заточки (" + std::to_string(cost) + " зол.)!");
        return;
    }
    m_player_gold -= cost;
    LootSystem::apply_upgrade_to_item(it->second);
    if (m_audio) m_audio->play_level_up();
    apply_player_stats(false);
    reconcile_squad_caps();
    push_toast("Улучшено: " + it->second.name + " (-" + std::to_string(cost) + " зол.)");
}

void GameWorld::sell_all_junk() {
    int gained = 0;
    int cnt = 0;
    for (auto& it : m_inventory) {
        if (it.valid && it.kind == "equipment" && (it.rarity == "poor" || it.rarity == "common")) {
            gained += std::max(1, it.gold_value);
            it.valid = false;
            cnt += 1;
        }
    }
    if (cnt == 0) {
        push_toast("В сумках нет серых/белых вещей для продажи");
        return;
    }
    m_player_gold += gained;
    if (m_audio) m_audio->play_loot();
    char buf[96];
    snprintf(buf, sizeof(buf), "Продано %d вещей (+%d зол.)", cnt, gained);
    push_toast(buf);
}

void GameWorld::set_auto_loot(bool enabled) {
    m_auto_loot_enabled = enabled;
    if (m_audio) m_audio->play_ui_click();
}

ModelAdjustment GameWorld::get_model_adjustment(const std::string& model_id) const {
    const auto it = m_model_adjustments.find(model_id);
    return (it != m_model_adjustments.end()) ? it->second : ModelAdjustment{};
}

void GameWorld::set_xp_multiplier(int multiplier) {
    m_xp_multiplier = clampi(multiplier, 1, 100);
    std::ofstream settings("admin_settings.ini", std::ios::trunc);
    if (settings) {
        settings << m_xp_multiplier << "\n"
                 << "ability_damage " << m_admin_ability_damage << "\n"
                 << "enemy_damage " << m_admin_enemy_damage << "\n"
                 << "enemy_hp " << m_admin_enemy_hp << "\n"
                 << "player_hp " << m_admin_player_hp << "\n"
                 << "minion_hp " << m_admin_minion_hp << "\n"
                 << "minion_damage " << m_admin_minion_damage << "\n";
    }
}

void GameWorld::set_admin_balance(float ability_damage, float enemy_damage, float enemy_hp, float player_hp, float minion_hp, float minion_damage) {
    m_admin_ability_damage = clampf(ability_damage, 0.25f, 3.0f);
    m_admin_enemy_damage = clampf(enemy_damage, 0.25f, 3.0f);
    m_admin_enemy_hp = clampf(enemy_hp, 0.25f, 3.0f);
    m_admin_player_hp = clampf(player_hp, 0.25f, 3.0f);
    m_admin_minion_hp = clampf(minion_hp, 0.25f, 3.0f);
    m_admin_minion_damage = clampf(minion_damage, 0.25f, 3.0f);
    for (auto& e : m_enemies) {
        const float ratio = clampf(e.hp / std::max(1.0f, e.max_hp), 0.0f, 1.0f);
        e.max_hp = std::max(1.0f, std::round(e.base_max_hp * m_admin_enemy_hp));
        e.hp = e.max_hp * ratio;
        e.damage = std::max(1.0f, std::round(e.base_damage * m_admin_enemy_damage));
    }
    for (auto& u : m_minions) {
        const float ratio = clampf(u.hp / std::max(1.0f, u.max_hp), 0.0f, 1.0f);
        u.max_hp = std::max(1.0f, std::round(u.base_max_hp * m_admin_minion_hp));
        u.hp = u.max_hp * ratio;
        u.damage = std::max(1.0f, std::round(u.base_damage * m_admin_minion_damage));
    }
    apply_player_stats(false);
    std::ofstream settings("admin_settings.ini", std::ios::trunc);
    if (settings) {
        settings << m_xp_multiplier << "\n"
                 << "ability_damage " << m_admin_ability_damage << "\n"
                 << "enemy_damage " << m_admin_enemy_damage << "\n"
                 << "enemy_hp " << m_admin_enemy_hp << "\n"
                 << "player_hp " << m_admin_player_hp << "\n"
                 << "minion_hp " << m_admin_minion_hp << "\n"
                 << "minion_damage " << m_admin_minion_damage << "\n";
    }
}

void GameWorld::set_model_adjustment(const std::string& model_id, const ModelAdjustment& next) {
    if (model_id.empty()) return;
    const ModelAdjustment adj{
        clampf(next.scale, 0.35f, 3.0f),
        clampf(next.ground_offset, -2.0f, 2.0f),
        wrap_deg_360(next.rot_x_deg),
        wrap_deg_360(next.rot_y_deg),
        wrap_deg_360(next.rot_z_deg)
    };
    m_model_adjustments[model_id] = adj;

    std::ofstream settings("model_settings.ini", std::ios::trunc);
    if (settings) {
        for (const auto& entry : m_model_adjustments) {
            settings << entry.first << " "
                     << entry.second.scale << " "
                     << entry.second.ground_offset << " "
                     << entry.second.rot_x_deg << " "
                     << entry.second.rot_y_deg << " "
                     << entry.second.rot_z_deg << "\n";
        }
    }

    if (model_id == "necromancer" && m_necro_asset.valid) {
        m_player_portrait_dirty = true;
        m_player_base_scale = (2.05f / std::max(0.1f, m_necro_asset.height)) * adj.scale;
        m_player_base_y = model_ground_offset(m_necro_asset, m_player_base_scale, adj) + adj.ground_offset;
        if (m_player_anim) {
            m_player_anim->setScale(irr::core::vector3df(m_player_base_scale));
            m_player_anim->setPosition(irr::core::vector3df(0.0f, m_player_base_y, 0.0f));
            m_player_anim->setRotation(compose_model_rotation(0.0f, m_necro_asset, adj));
        }
        if (m_rtt_necro) {
            const float paper_scale = m_player_base_scale * (2.0f / 2.05f);
            m_rtt_necro->setScale(irr::core::vector3df(paper_scale));
            m_rtt_necro->setPosition(irr::core::vector3df(0.0f, model_ground_offset(m_necro_asset, paper_scale, adj) + adj.ground_offset, 0.0f));
            m_rtt_necro->setRotation(compose_model_rotation(180.0f, m_necro_asset, adj));
        }
        return;
    }

    if (model_id == "quest_npc") {
        if (!m_quest_npc_asset.valid || !m_quest_npc_node) return;
        const float yaw_deg = std::atan2(-m_quest_npc_pos.X, -m_quest_npc_pos.Z) * (180.0f / PI_F) + 180.0f;
        const float sc = (1.92f / std::max(0.1f, m_quest_npc_asset.height)) * adj.scale;
        const float gy = model_ground_offset(m_quest_npc_asset, sc, adj) + adj.ground_offset;
        m_quest_npc_node->setScale(irr::core::vector3df(sc));
        m_quest_npc_node->setPosition(irr::core::vector3df(m_quest_npc_pos.X, m_quest_npc_pos.Y + gy, m_quest_npc_pos.Z));
        m_quest_npc_node->setRotation(compose_model_rotation(yaw_deg, m_quest_npc_asset, adj));
        return;
    }

    if (model_id == "angler_npc") {
        if (!m_angler_npc_asset.valid || !m_angler_npc_node) return;
        const float yaw_deg = std::atan2(-m_angler_npc_pos.X, -m_angler_npc_pos.Z) * (180.0f / PI_F) + 180.0f;
        const float sc = (1.86f / std::max(0.1f, m_angler_npc_asset.height)) * adj.scale;
        const float gy = model_ground_offset(m_angler_npc_asset, sc, adj) + adj.ground_offset;
        m_angler_npc_node->setScale(irr::core::vector3df(sc));
        m_angler_npc_node->setPosition(irr::core::vector3df(m_angler_npc_pos.X, m_angler_npc_pos.Y + gy, m_angler_npc_pos.Z));
        m_angler_npc_node->setRotation(compose_model_rotation(yaw_deg, m_angler_npc_asset, adj));
        return;
    }

    if (model_id.rfind("skeleton_", 0) == 0) {
        const std::string kind = model_id.substr(9);
        auto asset_it = m_minion_assets.find(kind);
        if (asset_it == m_minion_assets.end() || !asset_it->second.valid) return;
        for (auto& u : m_minions) {
            if (u.unit_type != kind || !u.anim_node) continue;
            const float desired_h = (kind == "tank") ? 1.44f : ((kind == "mage") ? 1.34f : ((kind == "crossbow") ? 1.30f : 1.28f));
            u.base_scale = (desired_h / std::max(0.05f, asset_it->second.height)) * adj.scale;
            u.base_y = model_ground_offset(asset_it->second, u.base_scale, adj) + adj.ground_offset;
            u.anim_node->setScale(irr::core::vector3df(u.base_scale));
            u.anim_node->setPosition(irr::core::vector3df(0.0f, u.base_y, 0.0f));
            u.anim_node->setRotation(compose_model_rotation(u.model_yaw * (180.0f / PI_F) + 180.0f, asset_it->second, adj));
        }
        if (kind == "mage" && m_merchant_node) {
            const float yaw_deg = std::atan2(-m_merchant_pos.X, -m_merchant_pos.Z) * (180.0f / PI_F) + 180.0f;
            const float sc = (1.38f / std::max(0.1f, asset_it->second.height)) * adj.scale;
            const float gy = model_ground_offset(asset_it->second, sc, adj) + adj.ground_offset;
            m_merchant_node->setScale(irr::core::vector3df(sc));
            m_merchant_node->setPosition(irr::core::vector3df(m_merchant_pos.X, m_merchant_pos.Y + gy, m_merchant_pos.Z));
            m_merchant_node->setRotation(compose_model_rotation(yaw_deg, asset_it->second, adj));
        }
        return;
    }

    const bool boss_only = model_id.rfind("boss_", 0) == 0;
    const std::string variant_id = boss_only ? model_id.substr(5) : model_id;
    m_monster_portrait_dirty[(boss_only ? "boss_" : "mob_") + variant_id] = true;
    auto asset_it = m_monster_assets.find(variant_id);
    if (asset_it == m_monster_assets.end() || !asset_it->second.valid) return;
    for (auto& e : m_enemies) {
        if (e.variant_id != variant_id || (boss_only && !e.is_boss) || (!boss_only && e.is_boss) || !e.anim_node) continue;
        const float desired_h = e.target_height * e.tier_scale;
        const float sc = (desired_h / std::max(0.05f, asset_it->second.height)) * adj.scale;
        e.model_base_y = model_ground_offset(asset_it->second, sc, adj) + e.hover_offset + adj.ground_offset;
        e.anim_node->setScale(irr::core::vector3df(sc));
        e.anim_node->setPosition(irr::core::vector3df(0.0f, e.model_base_y, 0.0f));
        e.anim_node->setRotation(compose_model_rotation(e.model_yaw * (180.0f / PI_F) + 180.0f, asset_it->second, adj));
    }
}

bool GameWorld::replace_model_file(const std::string& model_id, const std::string& path) {
    if (model_id.empty() || path.empty()) return false;
    std::string asset_id = model_id;
    if (asset_id.rfind("boss_", 0) == 0) asset_id = asset_id.substr(5);

    std::string ext;
    const size_t dot = path.find_last_of('.');
    if (dot != std::string::npos) {
        ext = path.substr(dot);
        std::transform(ext.begin(), ext.end(), ext.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    }
    if (ext != ".fbx" && ext != ".gltf" && ext != ".glb") return false;
    const bool is_fbx = (ext == ".fbx");
    auto load_asset = [&](irr::video::SColor tint, const std::vector<ClipRequest>& clips) {
        return is_fbx ? m_loader.load_skinned_fbx(path, tint, clips) : m_loader.load_skinned_gltf(path, clips);
    };

    if (asset_id == "necromancer") {
        SkinnedModelAsset fresh = load_asset(color_f(0.72f, 0.72f, 0.78f), ModelLoader::necromancer_clips());
        if (!fresh.valid) return false;
        irr::scene::ISkinnedMesh* old_mesh = m_necro_asset.mesh;
        m_necro_asset = fresh;
        m_player_portrait_dirty = true;
        if (m_player_anim) m_player_anim->setMesh(m_necro_asset.mesh);
        if (m_rtt_necro) m_rtt_necro->setMesh(m_necro_asset.mesh);
        const ModelAdjustment adj = get_model_adjustment("necromancer");
        m_player_base_scale = (2.05f / std::max(0.1f, m_necro_asset.height)) * adj.scale;
        m_player_base_y = model_ground_offset(m_necro_asset, m_player_base_scale, adj) + adj.ground_offset;
        if (m_player_anim) {
            m_player_anim->setScale(irr::core::vector3df(m_player_base_scale));
            m_player_anim->setPosition(irr::core::vector3df(0.0f, m_player_base_y, 0.0f));
            m_player_anim->setRotation(compose_model_rotation(0.0f, m_necro_asset, adj));
            m_player_cur_clip.clear();
            play_player_clip("idle", 1.0f, true);
        }
        if (m_rtt_necro) {
            const float paper_scale = m_player_base_scale * (2.0f / 2.05f);
            m_rtt_necro->setScale(irr::core::vector3df(paper_scale));
            m_rtt_necro->setPosition(irr::core::vector3df(0.0f, model_ground_offset(m_necro_asset, paper_scale, adj) + adj.ground_offset, 0.0f));
            m_rtt_necro->setRotation(compose_model_rotation(180.0f, m_necro_asset, adj));
            auto it_idle = m_necro_asset.clips.find("idle");
            if (it_idle != m_necro_asset.clips.end()) {
                const irr::f32 f = it_idle->second.start_frame;
                m_rtt_necro->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_rtt_necro->setAnimationSpeed(0.0f);
                m_rtt_necro->setLoopMode(false);
                m_rtt_necro->setCurrentFrame(f);
            }
        }
        if (old_mesh) old_mesh->drop();
    } else if (asset_id.rfind("skeleton_", 0) == 0) {
        const std::string kind = asset_id.substr(9);
        auto old_it = m_minion_assets.find(kind);
        irr::scene::ISkinnedMesh* old_mesh = (old_it != m_minion_assets.end()) ? old_it->second.mesh : nullptr;
        SkinnedModelAsset fresh = load_asset(color_f(0.82f, 0.84f, 0.88f), ModelLoader::skeleton_clips());
        if (!fresh.valid) return false;
        m_minion_assets[kind] = fresh;
        const ModelAdjustment adj = get_model_adjustment(asset_id);
        for (auto& u : m_minions) {
            if (u.unit_type != kind || !u.anim_node) continue;
            u.anim_node->setMesh(fresh.mesh);
            const float desired_h = (kind == "tank") ? 1.44f : ((kind == "mage") ? 1.34f : ((kind == "crossbow") ? 1.30f : 1.28f));
            u.base_scale = (desired_h / std::max(0.05f, fresh.height)) * adj.scale;
            u.base_y = model_ground_offset(fresh, u.base_scale, adj) + adj.ground_offset;
            u.anim_node->setScale(irr::core::vector3df(u.base_scale));
            u.anim_node->setPosition(irr::core::vector3df(0.0f, u.base_y, 0.0f));
            u.anim_node->setRotation(compose_model_rotation(u.model_yaw * (180.0f / PI_F) + 180.0f, fresh, adj));
            u.cur_clip.clear();
            play_minion_clip(u, "idle", 1.0f, true);
        }
        if (kind == "mage" && m_merchant_node) {
            m_merchant_node->setMesh(fresh.mesh);
            const float yaw_deg = std::atan2(-m_merchant_pos.X, -m_merchant_pos.Z) * (180.0f / PI_F) + 180.0f;
            const float sc = (1.38f / std::max(0.1f, fresh.height)) * adj.scale;
            const float gy = model_ground_offset(fresh, sc, adj) + adj.ground_offset;
            m_merchant_node->setScale(irr::core::vector3df(sc));
            m_merchant_node->setPosition(irr::core::vector3df(m_merchant_pos.X, m_merchant_pos.Y + gy, m_merchant_pos.Z));
            m_merchant_node->setRotation(compose_model_rotation(yaw_deg, fresh, adj));
            auto it_clip = fresh.clips.find("idle");
            if (it_clip != fresh.clips.end()) {
                const irr::f32 f = it_clip->second.start_frame;
                m_merchant_node->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_merchant_node->setAnimationSpeed(0.0f);
                m_merchant_node->setLoopMode(false);
                m_merchant_node->setCurrentFrame(f);
            }
        }
        if (old_mesh) old_mesh->drop();
    } else if (asset_id == "quest_npc") {
        SkinnedModelAsset fresh = load_asset(color_f(0.46f, 0.72f, 0.68f), ModelLoader::monster_clips());
        if (!fresh.valid) return false;
        irr::scene::ISkinnedMesh* old_mesh = m_quest_npc_asset.mesh;
        m_quest_npc_asset = fresh;
        const ModelAdjustment qadj = get_model_adjustment("quest_npc");
        if (m_quest_npc_node) {
            m_quest_npc_node->setMesh(fresh.mesh);
            const float yaw_deg = std::atan2(-m_quest_npc_pos.X, -m_quest_npc_pos.Z) * (180.0f / PI_F) + 180.0f;
            const float sc = (1.92f / std::max(0.1f, fresh.height)) * qadj.scale;
            const float gy = model_ground_offset(fresh, sc, qadj) + qadj.ground_offset;
            m_quest_npc_node->setScale(irr::core::vector3df(sc));
            m_quest_npc_node->setPosition(irr::core::vector3df(m_quest_npc_pos.X, m_quest_npc_pos.Y + gy, m_quest_npc_pos.Z));
            m_quest_npc_node->setRotation(compose_model_rotation(yaw_deg, fresh, qadj));
            auto it_clip = fresh.clips.find("idle");
            if (it_clip != fresh.clips.end()) {
                const irr::f32 f = it_clip->second.start_frame;
                m_quest_npc_node->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_quest_npc_node->setAnimationSpeed(0.0f);
                m_quest_npc_node->setLoopMode(false);
                m_quest_npc_node->setCurrentFrame(f);
            }
        }
        if (old_mesh) old_mesh->drop();
    } else if (asset_id == "angler_npc") {
        SkinnedModelAsset fresh = load_asset(color_f(0.46f, 0.72f, 0.88f), ModelLoader::monster_clips());
        if (!fresh.valid) return false;
        irr::scene::ISkinnedMesh* old_mesh = m_angler_npc_asset.mesh;
        m_angler_npc_asset = fresh;
        const ModelAdjustment aadj = get_model_adjustment("angler_npc");
        if (m_angler_npc_node) {
            m_angler_npc_node->setMesh(fresh.mesh);
            const float yaw_deg = std::atan2(-m_angler_npc_pos.X, -m_angler_npc_pos.Z) * (180.0f / PI_F) + 180.0f;
            const float sc = (1.86f / std::max(0.1f, fresh.height)) * aadj.scale;
            const float gy = model_ground_offset(fresh, sc, aadj) + aadj.ground_offset;
            m_angler_npc_node->setScale(irr::core::vector3df(sc));
            m_angler_npc_node->setPosition(irr::core::vector3df(m_angler_npc_pos.X, m_angler_npc_pos.Y + gy, m_angler_npc_pos.Z));
            m_angler_npc_node->setRotation(compose_model_rotation(yaw_deg, fresh, aadj));
            auto it_clip = fresh.clips.find("idle");
            if (it_clip != fresh.clips.end()) {
                const irr::f32 f = it_clip->second.start_frame;
                m_angler_npc_node->setFrameLoop(static_cast<irr::s32>(f), static_cast<irr::s32>(f));
                m_angler_npc_node->setAnimationSpeed(0.0f);
                m_angler_npc_node->setLoopMode(false);
                m_angler_npc_node->setCurrentFrame(f);
            }
        }
        if (old_mesh) old_mesh->drop();
    } else {
        const auto defs = WorldData::get_monster_defs();
        auto def_it = defs.find(asset_id);
        const irr::video::SColor tint = (def_it != defs.end()) ? def_it->second.color : color_f(0.82f, 0.82f, 0.82f);
        auto old_it = m_monster_assets.find(asset_id);
        irr::scene::ISkinnedMesh* old_mesh = (old_it != m_monster_assets.end()) ? old_it->second.mesh : nullptr;
        SkinnedModelAsset fresh = load_asset(tint, ModelLoader::monster_clips());
        if (!fresh.valid) return false;
        m_monster_assets[asset_id] = fresh;
        m_monster_portrait_dirty["mob_" + asset_id] = true;
        m_monster_portrait_dirty["boss_" + asset_id] = true;
        for (auto& e : m_enemies) {
            if (e.variant_id != asset_id || !e.anim_node) continue;
            e.anim_node->setMesh(fresh.mesh);
            const std::string adj_id = e.is_boss ? ("boss_" + asset_id) : asset_id;
            const ModelAdjustment adj = get_model_adjustment(adj_id);
            const float desired_h = e.target_height * e.tier_scale;
            const float sc = (desired_h / std::max(0.05f, fresh.height)) * adj.scale;
            e.model_base_y = model_ground_offset(fresh, sc, adj) + e.hover_offset + adj.ground_offset;
            e.anim_node->setScale(irr::core::vector3df(sc));
            e.anim_node->setPosition(irr::core::vector3df(0.0f, e.model_base_y, 0.0f));
            e.anim_node->setRotation(compose_model_rotation(e.model_yaw * (180.0f / PI_F) + 180.0f, fresh, adj));
            e.cur_clip.clear();
            play_enemy_clip(e, "idle", 1.0f, true);
        }
        if (old_mesh) old_mesh->drop();
    }

    m_model_paths[asset_id] = path;
    std::ofstream path_file("model_paths.ini", std::ios::trunc);
    if (path_file) {
        for (const auto& entry : m_model_paths) path_file << entry.first << " " << std::quoted(entry.second) << "\n";
    }
    return true;
}

void GameWorld::apply_graphics_settings(float render_dist, bool shadows_on, int fps_limit) {
    (void)shadows_on;
    (void)fps_limit;
    m_render_distance = clampf(render_dist, 48.0f, 160.0f);
    if (m_camera) m_camera->setFarValue(m_render_distance);
    if (m_driver) {
        m_driver->setFog(
            irr::video::SColor(255, 86, 112, 132),
            irr::video::EFT_FOG_LINEAR,
            std::max(24.0f, m_render_distance - 26.0f),
            m_render_distance,
            0.015f,
            false,
            false
        );
    }
}

float GameWorld::get_ability_cooldown(const std::string& id) const {
    if (id == "blue_skull") return m_skull_cd;
    if (id == "bone_blast") return m_nova_cd;
    if (id == "bone_shield") return m_shield_cd;
    if (id == "dark_heal") return m_heal_cd;
    if (id == "curse_weakness") return m_curse_cd;
    if (id == "corpse_explosion") return m_corpse_cd;
    if (id == "death_grip") return m_grip_cd;
    if (id == "blood_frenzy") return m_frenzy_cd;
    if (id == "recall_sanctuary") return m_recall_cd;
    return 0.0f;
}

float GameWorld::get_ability_max_cooldown(const std::string& id) const {
    if (id == "blue_skull") return std::max(0.28f, 0.6f * m_cooldown_mult);
    if (id == "bone_blast") return std::max(0.28f, 0.5f * m_cooldown_mult);
    if (id == "bone_shield") return std::max(5.0f, 12.0f * m_cooldown_mult);
    if (id == "dark_heal") return std::max(2.5f, (8.0f - static_cast<float>(get_talent_rank("heal_mastery")) * 0.8f) * m_cooldown_mult);
    if (id == "curse_weakness") return std::max(4.5f, 10.0f * m_cooldown_mult);
    if (id == "corpse_explosion") return std::max(2.5f, 6.0f * m_cooldown_mult);
    if (id == "death_grip") return std::max(5.0f, 11.0f * m_cooldown_mult);
    if (id == "blood_frenzy") return std::max(7.0f, 16.0f * m_cooldown_mult);
    if (id == "recall_sanctuary") return 8.0f;
    return 0.0f;
}

const EnemyUnit* GameWorld::get_selected_target() const {
    if (m_selected_enemy_idx >= 0 && m_selected_enemy_idx < static_cast<int>(m_enemies.size())) {
        return &m_enemies[static_cast<size_t>(m_selected_enemy_idx)];
    }
    return nullptr;
}

std::vector<std::string> GameWorld::consume_pending_toasts() {
    auto out = std::move(m_pending_toasts);
    m_pending_toasts.clear();
    return out;
}

bool GameWorld::pop_shop_open_request() {
    const bool r = m_shop_open_req;
    m_shop_open_req = false;
    return r;
}

bool GameWorld::pop_quest_open_request() {
    const bool r = m_quest_open_req;
    m_quest_open_req = false;
    return r;
}

bool GameWorld::pop_angler_open_request() {
    const bool r = m_angler_open_req;
    m_angler_open_req = false;
    return r;
}

bool GameWorld::is_near_angler_npc() const {
    return m_player_pos.getDistanceFromSQ(m_angler_npc_pos) <= (9.5f * 9.5f);
}

bool GameWorld::buy_fishing_skill() {
    if (!is_near_angler_npc()) {
        push_toast("Подойдите ближе к Старому Рыболову!");
        return false;
    }
    if (m_learned_fishing) {
        push_toast("Умение «Рыбалка» уже изучено!");
        return false;
    }
    const int cost = get_fishing_skill_cost();
    if (m_player_gold < cost) {
        push_toast("Недостаточно золота (" + std::to_string(cost) + " зол.)!");
        return false;
    }
    m_player_gold -= cost;
    m_learned_fishing = true;
    m_pending_auto_slots.push_back("fishing_rod");
    if (m_audio) m_audio->play_level_up();
    push_toast("Изучено умение: Рыбалка (Удочка)!");
    push_log("[Обучение] Изучено умение «Рыбалка» (" + std::to_string(cost) + " зол.).", "system");
    return true;
}

bool GameWorld::buy_raft_skill() {
    if (!is_near_angler_npc()) {
        push_toast("Подойдите ближе к Старому Рыболову!");
        return false;
    }
    if (m_learned_raft) {
        push_toast("Умение «Плот» уже изучено!");
        return false;
    }
    const int cost = get_raft_skill_cost();
    if (m_player_gold < cost) {
        push_toast("Недостаточно золота (" + std::to_string(cost) + " зол.)!");
        return false;
    }
    m_player_gold -= cost;
    m_learned_raft = true;
    m_pending_auto_slots.push_back("summon_raft");
    if (m_audio) m_audio->play_level_up();
    push_toast("Изучено умение: Плот!");
    push_log("[Обучение] Изучено умение «Плот» (" + std::to_string(cost) + " зол.).", "system");
    return true;
}

std::vector<std::string> GameWorld::consume_pending_auto_slots() {
    auto out = std::move(m_pending_auto_slots);
    m_pending_auto_slots.clear();
    return out;
}

bool GameWorld::pop_char_equip_anim_trigger() {
    const bool r = m_char_equip_anim_req;
    m_char_equip_anim_req = false;
    return r;
}

const QuestDef* GameWorld::find_quest_def(const std::string& quest_id) {
    for (const auto& q : WorldData::get_quest_defs()) {
        if (q.id == quest_id) return &q;
    }
    return nullptr;
}

bool GameWorld::is_near_quest_npc() const {
    return m_player_pos.getDistanceFromSQ(m_quest_npc_pos) <= (9.5f * 9.5f);
}

bool GameWorld::is_quest_completed(const std::string& quest_id) const {
    return std::find(m_completed_quests.begin(), m_completed_quests.end(), quest_id) != m_completed_quests.end();
}

std::vector<QuestDef> GameWorld::get_available_quests() const {
    std::vector<QuestDef> out;
    for (const auto& q : WorldData::get_quest_defs()) {
        if (m_player_level < q.min_level || m_player_level > q.max_level) continue;
        if (is_quest_completed(q.id)) continue;
        bool active = false;
        for (const auto& aq : m_active_quests) {
            if (aq.quest_id == q.id) {
                active = true;
                break;
            }
        }
        if (!active) out.push_back(q);
    }
    return out;
}

int GameWorld::get_quest_npc_marker_state() const {
    for (const auto& aq : m_active_quests) {
        if (aq.ready_to_turn_in) return 2;
    }
    if (!get_available_quests().empty()) return 1;
    if (!m_active_quests.empty()) return 3;
    return 0;
}

bool GameWorld::accept_quest(const std::string& quest_id) {
    if (!is_near_quest_npc()) {
        push_toast("Подойдите к Хранителю Заветов в Святилище!");
        return false;
    }
    const QuestDef* def = find_quest_def(quest_id);
    if (!def) return false;
    if (m_player_level < def->min_level || m_player_level > def->max_level) return false;
    if (is_quest_completed(quest_id)) return false;
    for (const auto& aq : m_active_quests) {
        if (aq.quest_id == quest_id) return false;
    }
    ActiveQuestState st;
    st.quest_id = quest_id;
    st.progress.assign(def->objectives.size(), 0);
    st.ready_to_turn_in = def->objectives.empty();
    m_active_quests.push_back(std::move(st));
    if (m_audio) m_audio->play_ui_click();
    push_toast("Принят квест: " + def->title);
    push_log("[Квест] Принят: " + def->title, "system");
    refresh_minimap_blips();
    return true;
}

bool GameWorld::turn_in_quest(const std::string& quest_id) {
    if (!is_near_quest_npc()) {
        push_toast("Сдать квест можно только лично у Хранителя Заветов!");
        return false;
    }
    for (size_t i = 0; i < m_active_quests.size(); ++i) {
        if (m_active_quests[i].quest_id != quest_id) continue;
        if (!m_active_quests[i].ready_to_turn_in) return false;
        const QuestDef* def = find_quest_def(quest_id);
        if (!def) return false;
        m_active_quests.erase(m_active_quests.begin() + static_cast<std::ptrdiff_t>(i));
        m_completed_quests.push_back(quest_id);
        m_player_gold += def->reward_gold;
        if (!def->reward_rarity.empty()) {
            const Item reward_item = LootSystem::make_quest_reward_item(def->target_zone, def->reward_rarity, def->reward_item_level);
            if (!add_item_to_inventory(reward_item)) {
                spawn_loot_pickup(m_player_pos + irr::core::vector3df(0.8f, 0.0f, 0.8f), 0, {reward_item});
            } else {
                push_log("[Квест] Получена награда: " + reward_item.name, "loot");
            }
        }
        award_xp(def->reward_xp);
        if (m_audio) m_audio->play_level_up();
        char tbuf[128];
        snprintf(tbuf, sizeof(tbuf), "Квест сдан: %s (+%d оп., +%d зол.)",
                      def->title.c_str(), def->reward_xp, def->reward_gold);
        push_toast(tbuf);
        push_log(std::string("[Квест] Выполнен: ") + def->title, "loot");
        refresh_minimap_blips();
        return true;
    }
    return false;
}

bool GameWorld::cancel_quest(const std::string& quest_id) {
    for (size_t i = 0; i < m_active_quests.size(); ++i) {
        if (m_active_quests[i].quest_id != quest_id) continue;
        const QuestDef* def = find_quest_def(quest_id);
        const std::string title = def ? def->title : quest_id;
        m_active_quests.erase(m_active_quests.begin() + static_cast<std::ptrdiff_t>(i));
        if (m_audio) m_audio->play_ui_click();
        push_toast("Квест отменён: " + title);
        push_log("[Квест] Отменён: " + title, "system");
        refresh_minimap_blips();
        return true;
    }
    return false;
}

void GameWorld::update_quests_on_kill(const EnemyUnit& e) {
    for (auto& aq : m_active_quests) {
        if (aq.ready_to_turn_in) continue;
        const QuestDef* def = find_quest_def(aq.quest_id);
        if (!def || aq.progress.size() != def->objectives.size()) continue;
        bool updated_this_quest = false;
        for (size_t oi = 0; oi < def->objectives.size(); ++oi) {
            const QuestObjectiveDef& obj = def->objectives[oi];
            if (aq.progress[oi] >= obj.required_count) continue;
            if (e.zone_level < obj.min_zone || e.zone_level > obj.max_zone) continue;

            bool variant_match = false;
            for (const auto& tv : obj.target_variants) {
                if (tv == e.variant_id || (tv == "any_boss" && e.is_boss)) {
                    variant_match = true;
                    break;
                }
            }
            if (!variant_match) continue;

            if (obj.kind == "kill") {
                aq.progress[oi] = std::min(obj.required_count, aq.progress[oi] + 1);
                updated_this_quest = true;
            } else if (obj.kind == "collect") {
                const float eff_chance = e.is_boss ? 1.0f : (e.is_miniboss ? std::min(1.0f, obj.drop_chance * 1.35f) : obj.drop_chance);
                if (randf01() <= eff_chance) {
                    aq.progress[oi] = std::min(obj.required_count, aq.progress[oi] + 1);
                    updated_this_quest = true;
                    char lbuf[128];
                    snprintf(lbuf, sizeof(lbuf), "[Квест] %s (%d/%d)", obj.label.c_str(), aq.progress[oi], obj.required_count);
                    push_log(lbuf, "loot");
                }
            }
        }
        if (updated_this_quest) {
            bool all_done = true;
            for (size_t oi = 0; oi < def->objectives.size(); ++oi) {
                if (aq.progress[oi] < def->objectives[oi].required_count) {
                    all_done = false;
                    break;
                }
            }
            if (all_done) {
                aq.ready_to_turn_in = true;
                if (m_audio) m_audio->play_loot();
                push_toast("Квест готов: " + def->title + "! Вернитесь к Хранителю Заветов.");
                push_log("[Квест] Все цели выполнены: " + def->title + " — вернитесь в Святилище.", "system");
            }
        }
    }
}

void GameWorld::push_toast(const std::string& text) {
    m_pending_toasts.push_back(text);
}

void GameWorld::push_log(const std::string& text, const std::string& cat) {
    m_chat_log.push_back({text, cat});
    while (m_chat_log.size() > 36) m_chat_log.pop_front();
}

void GameWorld::resolve_cylinder_collisions(float& x, float& z, float actor_radius) const {
    const int32_t cx = static_cast<int32_t>(std::floor(x / 16.0f));
    const int32_t cz = static_cast<int32_t>(std::floor(z / 16.0f));
    for (int32_t dz = -1; dz <= 1; ++dz) {
        for (int32_t dx = -1; dx <= 1; ++dx) {
            const int64_t key = (static_cast<int64_t>(cx + dx) << 32) | static_cast<uint32_t>(cz + dz);
            auto it = m_collider_grid.find(key);
            if (it == m_collider_grid.end()) continue;
            for (uint32_t cid : it->second) {
                const CylinderCollider& col = m_colliders[cid];
                const float vx = x - col.x;
                const float vz = z - col.z;
                const float min_d = col.radius + actor_radius;
                const float d_sq = vx * vx + vz * vz;
                if (d_sq < min_d * min_d && d_sq > 0.00001f) {
                    const float d = std::sqrt(d_sq);
                    const float push = (min_d - d) / d;
                    x += vx * push;
                    z += vz * push;
                }
            }
        }
    }
}

int GameWorld::nearest_enemy_within(const irr::core::vector3df& origin, float max_dist) const {
    int best = -1;
    float best_d_sq = max_dist * max_dist;
    for (int idx : m_active_enemy_indices) {
        const EnemyUnit& e = m_enemies[static_cast<size_t>(idx)];
        if (e.dead || e.is_culled) continue;
        const float d_sq = origin.getDistanceFromSQ(e.pos);
        if (d_sq < best_d_sq) {
            best_d_sq = d_sq;
            best = idx;
        }
    }
    return best;
}

void GameWorld::spawn_pulse_ring(const irr::core::vector3df& center, irr::video::SColor col, float max_radius) {
    if (!m_smgr) return;
    irr::video::SColor c = col;
    c.setAlpha(210);
    irr::scene::IMesh* rm = create_torus_mesh(0.82f, 1.0f, 24, 6, c, true);
    rm->getMeshBuffer(0)->getMaterial().MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
    auto* node = m_smgr->addMeshSceneNode(rm);
    rm->drop();
    if (!node) return;
    const float gy = WorldData::ground_height_at(center.X, center.Z);
    node->setPosition(irr::core::vector3df(center.X, gy + 0.12f, center.Z));
    node->setScale(irr::core::vector3df(0.3f, 0.15f, 0.3f));
    m_pulse_rings.push_back({node, 0.0f, 0.48f, max_radius, col});
}

void GameWorld::spawn_blue_skull_proj(int target_enemy_idx, const irr::core::vector3df& target_pos, float dmg, bool is_crit) {
    if (!m_smgr) return;
    auto* root = m_smgr->addEmptySceneNode();
    irr::scene::IMesh* cran = create_sphere_mesh(0.28f, 10, color_f(0.88f, 0.95f, 1.0f), true);
    m_smgr->addMeshSceneNode(cran, root);
    cran->drop();

    irr::scene::IMesh* eye_m = create_sphere_mesh(0.06f, 6, color_f(0.22f, 0.78f, 1.0f), true);
    if (auto* el = m_smgr->addMeshSceneNode(eye_m, root)) el->setPosition(irr::core::vector3df(-0.10f, 0.04f, 0.25f));
    if (auto* er = m_smgr->addMeshSceneNode(eye_m, root)) er->setPosition(irr::core::vector3df(0.10f, 0.04f, 0.25f));
    eye_m->drop();

    irr::scene::IMesh* flame = create_cylinder_mesh(0.02f, 0.26f, 0.95f, 10, color_f(0.15f, 0.65f, 1.0f, 0.78f), true);
    flame->getMeshBuffer(0)->getMaterial().MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
    if (auto* tn = m_smgr->addMeshSceneNode(flame, root)) {
        tn->setRotation(irr::core::vector3df(90.0f, 0.0f, 0.0f));
        tn->setPosition(irr::core::vector3df(0.0f, 0.0f, -0.48f));
    }
    flame->drop();

    const irr::core::vector3df sp = m_player_pos + irr::core::vector3df(0.0f, 1.35f, 0.0f);
    const irr::core::vector3df ep = target_pos + irr::core::vector3df(0.0f, 1.0f, 0.0f);
    root->setPosition(sp);
    const irr::core::vector3df dir = ep - sp;
    if (dir.getLengthSQ() > 0.001f) {
        root->setRotation(irr::core::vector3df(0.0f, std::atan2(dir.X, dir.Z) * (180.0f / PI_F), 0.0f));
    }

    const float dur = clampf(sp.getDistanceFrom(ep) / 22.0f, 0.12f, 0.75f);
    m_projectiles.push_back({root, sp, ep, 0.0f, dur, 0, target_enemy_idx, -1, false, dmg, is_crit});
}

void GameWorld::spawn_minion_proj(const irr::core::vector3df& start, const irr::core::vector3df& end, irr::video::SColor col, bool is_bolt, int target_enemy_idx, float dmg) {
    if (!m_smgr) return;
    irr::scene::IMesh* pm = is_bolt
        ? create_cylinder_mesh(0.03f, 0.03f, 0.65f, 8, col, true)
        : create_sphere_mesh(0.16f, 8, col, true);
    auto* node = m_smgr->addMeshSceneNode(pm);
    pm->drop();
    if (!node) return;
    node->setPosition(start);
    if (is_bolt) {
        const irr::core::vector3df d = end - start;
        if (d.getLengthSQ() > 0.001f) {
            node->setRotation(irr::core::vector3df(90.0f, std::atan2(d.X, d.Z) * (180.0f / PI_F), 0.0f));
        }
    }
    const float dur = clampf(start.getDistanceFrom(end) / (is_bolt ? 24.0f : 18.0f), 0.10f, 0.75f);
    m_projectiles.push_back({node, start, end, 0.0f, dur, is_bolt ? 4 : 1, target_enemy_idx, -1, false, dmg, false});
}

void GameWorld::spawn_enemy_orb(const irr::core::vector3df& start, const irr::core::vector3df& end, int target_kind, int target_minion_idx, float dmg) {
    if (!m_smgr) return;
    irr::scene::IMesh* pm = create_sphere_mesh(0.22f, 8, color_f(0.96f, 0.25f, 0.37f), true);
    auto* node = m_smgr->addMeshSceneNode(pm);
    pm->drop();
    if (!node) return;
    node->setPosition(start);
    const float dur = clampf(start.getDistanceFrom(end) / 16.0f, 0.15f, 0.8f);
    m_projectiles.push_back({node, start, end, 0.0f, dur, 2, -1, target_minion_idx, (target_kind == 1), dmg, false});
}

irr::scene::IMesh* GameWorld::create_torus_mesh(float inner_r, float outer_r, int rings, int segs, irr::video::SColor col, bool unlit) {
    auto* buf = new irr::scene::SMeshBuffer();
    const float mid_r = (inner_r + outer_r) * 0.5f;
    const float tube_r = std::max(0.01f, (outer_r - inner_r) * 0.5f);
    const int stride = segs + 1;
    for (int i = 0; i <= rings; ++i) {
        const float u = (static_cast<float>(i % rings) / static_cast<float>(rings)) * TAU_F;
        const float cu = std::cos(u);
        const float su = std::sin(u);
        for (int j = 0; j < stride; ++j) {
            const float v = (static_cast<float>(j % segs) / static_cast<float>(segs)) * TAU_F;
            const float cv = std::cos(v);
            const float sv = std::sin(v);
            const float r = mid_r + tube_r * cv;
            const irr::core::vector3df pos(cu * r, tube_r * sv, su * r);
            irr::core::vector3df nrm(cu * cv, sv, su * cv);
            nrm.normalize();
            buf->Vertices.push_back(irr::video::S3DVertex(pos, nrm, col, irr::core::vector2df(0, 0)));
        }
    }
    for (int i = 0; i < rings; ++i) {
        for (int j = 0; j < segs; ++j) {
            const irr::u16 a = static_cast<irr::u16>(i * stride + j);
            const irr::u16 b = static_cast<irr::u16>((i + 1) * stride + j);
            const irr::u16 c = static_cast<irr::u16>((i + 1) * stride + j + 1);
            const irr::u16 d = static_cast<irr::u16>(i * stride + j + 1);
            buf->Indices.push_back(a); buf->Indices.push_back(b); buf->Indices.push_back(d);
            buf->Indices.push_back(b); buf->Indices.push_back(c); buf->Indices.push_back(d);
        }
    }
    buf->recalculateBoundingBox();
    buf->Material.Lighting = !unlit;
    buf->Material.BackfaceCulling = true;
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    if (col.getAlpha() < 250) buf->Material.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;

    auto* mesh = new irr::scene::SMesh();
    mesh->addMeshBuffer(buf);
    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    buf->drop();
    return mesh;
}

irr::scene::IMesh* GameWorld::create_cylinder_mesh(float top_r, float bot_r, float height, int segs, irr::video::SColor col, bool unlit) {
    auto* buf = new irr::scene::SMeshBuffer();
    const float hy = height * 0.5f;
    for (int i = 0; i <= segs; ++i) {
        const float a = (static_cast<float>(i % segs) / static_cast<float>(segs)) * TAU_F;
        const float cs = std::cos(a);
        const float sn = std::sin(a);
        buf->Vertices.push_back(irr::video::S3DVertex(cs * top_r, hy, sn * top_r, cs, 0, sn, col, 0, 0));
        buf->Vertices.push_back(irr::video::S3DVertex(cs * bot_r, -hy, sn * bot_r, cs, 0, sn, col, 0, 1));
    }
    for (int i = 0; i < segs; ++i) {
        const irr::u16 t0 = static_cast<irr::u16>(i * 2);
        const irr::u16 b0 = static_cast<irr::u16>(i * 2 + 1);
        const irr::u16 t1 = static_cast<irr::u16>(i * 2 + 2);
        const irr::u16 b1 = static_cast<irr::u16>(i * 2 + 3);
        buf->Indices.push_back(t0); buf->Indices.push_back(t1); buf->Indices.push_back(b0);
        buf->Indices.push_back(b0); buf->Indices.push_back(t1); buf->Indices.push_back(b1);
    }
    // Top & bottom caps
    const irr::u16 tc = static_cast<irr::u16>(buf->Vertices.size());
    buf->Vertices.push_back(irr::video::S3DVertex(0, hy, 0, 0, 1, 0, col, 0.5f, 0.5f));
    const irr::u16 bc = static_cast<irr::u16>(buf->Vertices.size());
    buf->Vertices.push_back(irr::video::S3DVertex(0, -hy, 0, 0, -1, 0, col, 0.5f, 0.5f));
    for (int i = 0; i < segs; ++i) {
        buf->Indices.push_back(tc); buf->Indices.push_back(static_cast<irr::u16>(i * 2 + 2)); buf->Indices.push_back(static_cast<irr::u16>(i * 2));
        buf->Indices.push_back(bc); buf->Indices.push_back(static_cast<irr::u16>(i * 2 + 1)); buf->Indices.push_back(static_cast<irr::u16>(i * 2 + 3));
    }
    buf->recalculateBoundingBox();
    buf->Material.Lighting = !unlit;
    buf->Material.BackfaceCulling = true;
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    if (col.getAlpha() < 250) buf->Material.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;

    auto* mesh = new irr::scene::SMesh();
    mesh->addMeshBuffer(buf);
    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    buf->drop();
    return mesh;
}

irr::scene::IMesh* GameWorld::create_sphere_mesh(float radius, int poly, irr::video::SColor col, bool unlit) {
    if (!m_smgr) return new irr::scene::SMesh();
    irr::scene::IMesh* sm = m_smgr->getGeometryCreator()->createSphereMesh(radius, static_cast<irr::u32>(poly), static_cast<irr::u32>(poly));
    m_smgr->getMeshManipulator()->setVertexColors(sm, col);
    for (irr::u32 b = 0; b < sm->getMeshBufferCount(); ++b) {
        auto& mt = sm->getMeshBuffer(b)->getMaterial();
        mt.Lighting = !unlit;
        mt.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        if (col.getAlpha() < 250) mt.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
    }
    sm->setHardwareMappingHint(irr::scene::EHM_STATIC);
    return sm;
}

irr::scene::IMesh* GameWorld::create_box_mesh(const irr::core::vector3df& sz, irr::video::SColor col, bool unlit) {
    if (!m_smgr) return new irr::scene::SMesh();
    irr::scene::IMesh* bm = m_smgr->getGeometryCreator()->createCubeMesh(sz);
    m_smgr->getMeshManipulator()->setVertexColors(bm, col);
    for (irr::u32 b = 0; b < bm->getMeshBufferCount(); ++b) {
        auto& mt = bm->getMeshBuffer(b)->getMaterial();
        mt.Lighting = !unlit;
        mt.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        if (col.getAlpha() < 250) mt.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;
    }
    bm->setHardwareMappingHint(irr::scene::EHM_STATIC);
    return bm;
}

namespace {

void append_mesh_with_offset(irr::scene::SMeshBuffer* dst,
                             irr::scene::IMesh* src,
                             const irr::core::vector3df& offset,
                             const irr::core::vector3df& rot_deg) {
    if (!dst || !src) return;
    irr::core::matrix4 mat;
    mat.setRotationDegrees(rot_deg);
    mat.setTranslation(offset);
    irr::core::matrix4 nmat;
    nmat.setRotationDegrees(rot_deg);

    for (irr::u32 b = 0; b < src->getMeshBufferCount(); ++b) {
        irr::scene::IMeshBuffer* sb = src->getMeshBuffer(b);
        if (!sb) continue;
        const irr::u16 base_v = static_cast<irr::u16>(dst->Vertices.size());
        const irr::u32 vcnt = sb->getVertexCount();
        const irr::video::S3DVertex* verts = static_cast<const irr::video::S3DVertex*>(sb->getVertices());
        for (irr::u32 i = 0; i < vcnt; ++i) {
            irr::video::S3DVertex v = verts[i];
            mat.transformVect(v.Pos);
            nmat.rotateVect(v.Normal);
            v.Normal.normalize();
            dst->Vertices.push_back(v);
        }
        const irr::u32 icnt = sb->getIndexCount();
        const irr::u16* idx = sb->getIndices();
        for (irr::u32 i = 0; i < icnt; ++i) {
            dst->Indices.push_back(static_cast<irr::u16>(base_v + idx[i]));
        }
    }
}

void rotate_bone_around_world_axis(irr::scene::IBoneSceneNode* bone,
                                   const irr::core::vector3df& world_axis,
                                   float angle_deg) {
    if (!bone || !bone->getParent()) return;
    irr::core::matrix4 parent_abs = bone->getParent()->getAbsoluteTransformation();
    irr::core::matrix4 parent_inv;
    if (!parent_abs.getInverse(parent_inv)) return;
    irr::core::vector3df local_axis;
    parent_inv.rotateVect(local_axis, world_axis);
    if (local_axis.getLengthSQ() < 0.00001f) return;
    local_axis.normalize();

    irr::core::matrix4 d_rot;
    d_rot.setRotationAxisRadians(angle_deg * (PI_F / 180.0f), local_axis);
    irr::core::matrix4 cur_local;
    cur_local.setRotationDegrees(bone->getRotation());
    const irr::core::matrix4 combined = d_rot * cur_local;
    bone->setRotation(combined.getRotationDegrees());
}

} // namespace

irr::scene::IMesh* GameWorld::create_raft_mesh() {
    auto* buf = new irr::scene::SMeshBuffer();
    // 5 longitudinal timber logs along Z (rotated from Y cylinder by +90 X)
    const float log_x[5] = {-0.72f, -0.36f, 0.0f, 0.36f, 0.72f};
    const irr::video::SColor log_cols[5] = {
        color_f(0.45f, 0.28f, 0.14f),
        color_f(0.52f, 0.34f, 0.18f),
        color_f(0.49f, 0.31f, 0.16f),
        color_f(0.54f, 0.35f, 0.19f),
        color_f(0.44f, 0.27f, 0.14f)
    };
    for (int i = 0; i < 5; ++i) {
        irr::scene::IMesh* lm = create_cylinder_mesh(0.155f, 0.16f, 2.55f, 10, log_cols[i], false);
        append_mesh_with_offset(buf, lm, irr::core::vector3df(log_x[i], 0.0f, 0.0f), irr::core::vector3df(90.0f, 0.0f, 0.0f));
        lm->drop();
    }
    // Two transverse crossbeams binding the logs together
    const float beam_z[2] = {-0.82f, 0.82f};
    irr::scene::IMesh* bm = create_box_mesh(irr::core::vector3df(1.86f, 0.11f, 0.16f), color_f(0.36f, 0.22f, 0.10f), false);
    for (int i = 0; i < 2; ++i) {
        append_mesh_with_offset(buf, bm, irr::core::vector3df(0.0f, 0.11f, beam_z[i]), irr::core::vector3df(0, 0, 0));
    }
    bm->drop();
    // Hemp rope lashings at corners
    irr::scene::IMesh* rm = create_box_mesh(irr::core::vector3df(0.14f, 0.14f, 0.22f), color_f(0.76f, 0.66f, 0.42f), false);
    for (int zi = 0; zi < 2; ++zi) {
        append_mesh_with_offset(buf, rm, irr::core::vector3df(-0.72f, 0.12f, beam_z[zi]), irr::core::vector3df(0, 0, 0));
        append_mesh_with_offset(buf, rm, irr::core::vector3df(0.72f, 0.12f, beam_z[zi]), irr::core::vector3df(0, 0, 0));
    }
    rm->drop();
    // Bow lantern post + warm glowing amber lantern
    irr::scene::IMesh* post_m = create_cylinder_mesh(0.04f, 0.05f, 0.68f, 8, color_f(0.40f, 0.25f, 0.12f), false);
    append_mesh_with_offset(buf, post_m, irr::core::vector3df(-0.56f, 0.42f, 1.05f), irr::core::vector3df(0, 0, 0));
    post_m->drop();
    irr::scene::IMesh* lant_m = create_sphere_mesh(0.09f, 8, color_f(0.98f, 0.80f, 0.30f), true);
    append_mesh_with_offset(buf, lant_m, irr::core::vector3df(-0.56f, 0.78f, 1.05f), irr::core::vector3df(0, 0, 0));
    lant_m->drop();

    buf->recalculateBoundingBox();
    buf->Material.Lighting = true;
    buf->Material.BackfaceCulling = true;
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    auto* mesh = new irr::scene::SMesh();
    mesh->addMeshBuffer(buf);
    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    buf->drop();
    return mesh;
}

irr::scene::IMesh* GameWorld::create_fishing_rod_mesh() {
    auto* buf = new irr::scene::SMeshBuffer();
    // Cork handle at origin extending +Z
    irr::scene::IMesh* handle_m = create_cylinder_mesh(0.036f, 0.032f, 0.36f, 8, color_f(0.62f, 0.42f, 0.24f), false);
    append_mesh_with_offset(buf, handle_m, irr::core::vector3df(0.0f, 0.0f, 0.18f), irr::core::vector3df(90.0f, 0.0f, 0.0f));
    handle_m->drop();
    // Reel spool under handle
    irr::scene::IMesh* reel_m = create_cylinder_mesh(0.048f, 0.048f, 0.08f, 10, color_f(0.74f, 0.78f, 0.84f), false);
    append_mesh_with_offset(buf, reel_m, irr::core::vector3df(0.0f, -0.055f, 0.28f), irr::core::vector3df(0.0f, 0.0f, 90.0f));
    reel_m->drop();
    // Lower bamboo/oak shaft (z = 0.36 -> 1.24)
    irr::scene::IMesh* lower_m = create_cylinder_mesh(0.020f, 0.030f, 0.88f, 8, color_f(0.46f, 0.30f, 0.15f), false);
    append_mesh_with_offset(buf, lower_m, irr::core::vector3df(0.0f, 0.0f, 0.80f), irr::core::vector3df(90.0f, 0.0f, 0.0f));
    lower_m->drop();
    // Upper flexible rod blank (z = 1.24 -> 2.10)
    irr::scene::IMesh* upper_m = create_cylinder_mesh(0.008f, 0.020f, 0.86f, 8, color_f(0.76f, 0.62f, 0.34f), false);
    append_mesh_with_offset(buf, upper_m, irr::core::vector3df(0.0f, 0.0f, 1.67f), irr::core::vector3df(90.0f, 0.0f, 0.0f));
    upper_m->drop();
    // Glowing silver tip eyelet at z = 2.10
    irr::scene::IMesh* tip_m = create_sphere_mesh(0.024f, 6, color_f(0.88f, 0.96f, 1.0f), true);
    append_mesh_with_offset(buf, tip_m, irr::core::vector3df(0.0f, 0.0f, 2.10f), irr::core::vector3df(0, 0, 0));
    tip_m->drop();

    buf->recalculateBoundingBox();
    buf->Material.Lighting = true;
    buf->Material.BackfaceCulling = true;
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    auto* mesh = new irr::scene::SMesh();
    mesh->addMeshBuffer(buf);
    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    buf->drop();
    return mesh;
}

irr::scene::IMesh* GameWorld::create_fishing_bobber_mesh() {
    auto* buf = new irr::scene::SMeshBuffer();
    // Red-orange upper float + white lower bulb
    irr::scene::IMesh* top_m = create_sphere_mesh(0.115f, 8, color_f(0.95f, 0.24f, 0.16f), true);
    append_mesh_with_offset(buf, top_m, irr::core::vector3df(0.0f, 0.06f, 0.0f), irr::core::vector3df(0, 0, 0));
    top_m->drop();
    irr::scene::IMesh* bot_m = create_sphere_mesh(0.105f, 8, color_f(0.95f, 0.96f, 0.98f), true);
    append_mesh_with_offset(buf, bot_m, irr::core::vector3df(0.0f, -0.02f, 0.0f), irr::core::vector3df(0, 0, 0));
    bot_m->drop();
    // Antenna peg on top
    irr::scene::IMesh* ant_m = create_cylinder_mesh(0.015f, 0.018f, 0.18f, 6, color_f(0.98f, 0.88f, 0.24f), true);
    append_mesh_with_offset(buf, ant_m, irr::core::vector3df(0.0f, 0.17f, 0.0f), irr::core::vector3df(0, 0, 0));
    ant_m->drop();
    // Submerged line leader & curved metallic hook below the float
    irr::scene::IMesh* shank_m = create_cylinder_mesh(0.008f, 0.008f, 0.28f, 6, color_f(0.84f, 0.88f, 0.94f), true);
    append_mesh_with_offset(buf, shank_m, irr::core::vector3df(0.0f, -0.22f, 0.0f), irr::core::vector3df(0, 0, 0));
    shank_m->drop();
    irr::scene::IMesh* hook_bend_m = create_cylinder_mesh(0.012f, 0.012f, 0.09f, 6, color_f(0.86f, 0.90f, 0.96f), true);
    append_mesh_with_offset(buf, hook_bend_m, irr::core::vector3df(0.035f, -0.35f, 0.0f), irr::core::vector3df(0.0f, 0.0f, -60.0f));
    append_mesh_with_offset(buf, hook_bend_m, irr::core::vector3df(0.070f, -0.32f, 0.0f), irr::core::vector3df(0.0f, 0.0f, 20.0f));
    hook_bend_m->drop();

    buf->recalculateBoundingBox();
    buf->Material.Lighting = false;
    buf->Material.BackfaceCulling = false;
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    auto* mesh = new irr::scene::SMesh();
    mesh->addMeshBuffer(buf);
    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    buf->drop();
    return mesh;
}

void GameWorld::create_fishing_nodes() {
    if (!m_smgr) return;
    if (!m_raft_node) {
        irr::scene::IMesh* rm = create_raft_mesh();
        m_raft_node = m_smgr->addMeshSceneNode(rm);
        rm->drop();
        if (m_raft_node) {
            m_raft_node->setVisible(false);
            m_raft_node->setAutomaticCulling(irr::scene::EAC_OFF);
        }
    }
    if (!m_fishing_rod_node) {
        irr::scene::IMesh* rdm = create_fishing_rod_mesh();
        m_fishing_rod_node = m_smgr->addMeshSceneNode(rdm);
        rdm->drop();
        if (m_fishing_rod_node) {
            m_fishing_rod_node->setVisible(false);
            m_fishing_rod_node->setAutomaticCulling(irr::scene::EAC_OFF);
        }
    }
    if (!m_fishing_bobber_node) {
        irr::scene::IMesh* bbm = create_fishing_bobber_mesh();
        m_fishing_bobber_node = m_smgr->addMeshSceneNode(bbm);
        bbm->drop();
        if (m_fishing_bobber_node) {
            m_fishing_bobber_node->setVisible(false);
            m_fishing_bobber_node->setAutomaticCulling(irr::scene::EAC_OFF);
        }
    }
    if (!m_fishing_line_node) {
        m_fishing_line_buf = new irr::scene::SMeshBuffer();
        const int segs = 16;
        const irr::video::SColor line_col(230, 226, 240, 255);
        for (int i = 0; i <= segs; ++i) {
            m_fishing_line_buf->Vertices.push_back(irr::video::S3DVertex(0, 0, 0, 0, 1, 0, line_col, 0, 0));
            m_fishing_line_buf->Vertices.push_back(irr::video::S3DVertex(0, 0, 0, 0, 1, 0, line_col, 1, 0));
        }
        for (int i = 0; i < segs; ++i) {
            const irr::u16 i0 = static_cast<irr::u16>(i * 2);
            const irr::u16 i1 = static_cast<irr::u16>(i * 2 + 1);
            const irr::u16 i2 = static_cast<irr::u16>(i * 2 + 2);
            const irr::u16 i3 = static_cast<irr::u16>(i * 2 + 3);
            m_fishing_line_buf->Indices.push_back(i0);
            m_fishing_line_buf->Indices.push_back(i2);
            m_fishing_line_buf->Indices.push_back(i1);
            m_fishing_line_buf->Indices.push_back(i1);
            m_fishing_line_buf->Indices.push_back(i2);
            m_fishing_line_buf->Indices.push_back(i3);
        }
        m_fishing_line_buf->recalculateBoundingBox();
        m_fishing_line_buf->Material.Lighting = false;
        m_fishing_line_buf->Material.BackfaceCulling = false;
        m_fishing_line_buf->Material.FogEnable = true;
        m_fishing_line_buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        m_fishing_line_buf->Material.MaterialType = irr::video::EMT_TRANSPARENT_VERTEX_ALPHA;

        m_fishing_line_mesh = new irr::scene::SMesh();
        m_fishing_line_mesh->addMeshBuffer(m_fishing_line_buf);
        m_fishing_line_mesh->recalculateBoundingBox();
        m_fishing_line_mesh->setHardwareMappingHint(irr::scene::EHM_DYNAMIC);
        m_fishing_line_buf->drop();

        m_fishing_line_node = m_smgr->addMeshSceneNode(m_fishing_line_mesh);
        m_fishing_line_mesh->drop();
        if (m_fishing_line_node) {
            m_fishing_line_node->setVisible(false);
            m_fishing_line_node->setAutomaticCulling(irr::scene::EAC_OFF);
        }
    }
}

bool GameWorld::find_fishing_water_target(irr::core::vector3df& out_water_pos, int& out_zone) const {
    const float offsets_deg[9] = {0.0f, 18.0f, -18.0f, 38.0f, -38.0f, 68.0f, -68.0f, 110.0f, -110.0f};
    for (int oi = 0; oi < 9; ++oi) {
        const float yaw = m_model_yaw + offsets_deg[oi] * (PI_F / 180.0f);
        const float dx = std::sin(yaw);
        const float dz = std::cos(yaw);
        for (float d = 4.2f; d <= 14.5f; d += 0.85f) {
            const float tx = m_player_pos.X + dx * d;
            const float tz = m_player_pos.Z + dz * d;
            const float wy = WorldData::get_water_level_at(tx, tz);
            if (wy > -500.0f) {
                const float ty = WorldData::get_terrain_height(tx, tz);
                if (wy - ty > 0.14f) {
                    out_water_pos.set(tx, wy, tz);
                    const int z = WorldData::get_zone_info_by_radius(std::hypot(tx, tz)).level;
                    out_zone = clampi((z <= 0) ? 1 : z, 1, 7);
                    return true;
                }
            }
        }
    }
    return false;
}

void GameWorld::start_fishing() {
    if (m_dead || !m_learned_fishing) return;
    if (m_is_swimming && !m_on_raft) {
        push_toast("Для рыбалки выйдите на берег или встаньте на плот!");
        return;
    }
    if (m_portal_cast_remaining > 0.0f) {
        push_toast("Завершите создание порталов перед рыбалкой!");
        return;
    }
    irr::core::vector3df target_water;
    int zone_lvl = 1;
    if (!find_fishing_water_target(target_water, zone_lvl)) {
        push_toast("Подойдите к озеру или морю, чтобы забросить удочку!");
        return;
    }

    m_model_yaw = std::atan2(target_water.X - m_player_pos.X, target_water.Z - m_player_pos.Z);
    if (m_player_visual) m_player_visual->setRotation(irr::core::vector3df(0.0f, m_model_yaw * (180.0f / PI_F) + 180.0f, 0.0f));
    m_player_vel.X = 0.0f;
    m_player_vel.Z = 0.0f;

    m_auto_fishing_restart_timer = 0.0f;
    m_fishing_zone_level = zone_lvl;
    m_fishing_bobber_pos = target_water;
    m_fishing_cast_start = m_player_pos + irr::core::vector3df(std::sin(m_model_yaw) * 1.1f, 2.2f, std::cos(m_model_yaw) * 1.1f);
    m_fishing_phase = FishingPhase::Casting;
    m_fishing_phase_timer = 0.42f;
    m_fishing_wait_duration = randf_range(2.6f, 6.2f);
    m_fishing_bite_remaining = 0.0f;
    m_fishing_splash_timer = 0.0f;

    if (m_player_anim) {
        m_player_anim->setJointMode(irr::scene::EJUOR_CONTROL);
    }
    if (m_audio) m_audio->play_fishing_cast();
    push_toast("Заброс удочки... Ждите поклёвки!");
}

void GameWorld::cancel_fishing(bool with_toast) {
    if (m_fishing_phase == FishingPhase::Idle) return;
    m_fishing_phase = FishingPhase::Idle;
    m_fishing_phase_timer = 0.0f;
    m_fishing_bite_remaining = 0.0f;
    if (m_player_anim) {
        if (auto* staff = m_player_anim->getJointNode("Cleric_Staff")) {
            staff->setScale(irr::core::vector3df(1.0f, 1.0f, 1.0f));
        }
        m_player_anim->setJointMode(irr::scene::EJUOR_NONE);
    }
    if (m_fishing_rod_node) m_fishing_rod_node->setVisible(false);
    if (m_fishing_bobber_node) m_fishing_bobber_node->setVisible(false);
    if (m_fishing_line_node) m_fishing_line_node->setVisible(false);
    if (with_toast) push_toast("Рыбалка прервана");
}

void GameWorld::try_reel_fish() {
    if (m_fishing_phase != FishingPhase::Biting) return;
    const Item fish = LootSystem::make_caught_fish(m_fishing_zone_level);
    if (m_audio) { m_audio->play_fishing_hook(); m_audio->play_fishing_catch(); }
    spawn_pulse_ring(m_fishing_bobber_pos, color_f(0.45f, 0.94f, 1.0f, 0.85f), 2.8f);

    if (add_item_to_inventory(fish)) {
        push_toast("Улов: " + fish.name + " (" + std::to_string(fish.gold_value) + " зол.)!");
        push_log("[Рыбалка] Поймана рыба: " + fish.name + " (цена " + std::to_string(fish.gold_value) + " зол.)", "loot");
    } else {
        spawn_loot_pickup(m_player_pos + irr::core::vector3df(0.6f, 0.0f, 0.6f), 0, {fish});
        push_toast("Улов: " + fish.name + " (сумки полны — упало рядом)!");
    }
    award_xp(15 + m_fishing_zone_level * 10);

    m_fishing_phase = FishingPhase::Reeling;
    m_fishing_phase_timer = 0.42f;
    m_fishing_bite_remaining = 0.0f;
}

void GameWorld::set_minions_raft_state(bool aboard) {
    if (aboard) {
        m_forced_target_enemy_idx = -1;
        m_minion_command_mode = MinionCommandMode::AutoAggro;
        m_selected_minion_id = -1;

        for (auto& u : m_minions) {
            u.vel.set(0.0f, 0.0f, 0.0f);
            u.cached_target_idx = -1;
            u.pending_target_idx = -1;
            u.windup_timer = 0.0f;
            if (u.root) u.root->setVisible(false);
        }
        for (auto& enemy : m_enemies) {
            if (enemy.cached_target_kind == 2) {
                enemy.cached_target_kind = 0;
                enemy.cached_target_minion = -1;
            }
        }
        return;
    }

    // Restore the preserved army in formation beside the Necromancer.
    for (size_t i = 0; i < m_minions.size(); ++i) {
        MinionUnit& u = m_minions[i];
        const float ox = std::sin(m_model_yaw) * u.form_local_z + std::cos(m_model_yaw) * u.form_local_x;
        const float oz = std::cos(m_model_yaw) * u.form_local_z - std::sin(m_model_yaw) * u.form_local_x;
        float sx = m_player_pos.X + ox;
        float sz = m_player_pos.Z + oz;

        if (WorldData::get_water_level_at(sx, sz) > -500.0f) {
            bool found_dry = false;
            for (int ring = 0; ring < 8 && !found_dry; ++ring) {
                const float radius = (ring == 0) ? 0.0f : 0.9f + static_cast<float>(ring - 1) * 0.8f;
                for (int step = 0; step < 16; ++step) {
                    const float angle = (static_cast<float>(step) / 16.0f) * TAU_F;
                    const float tx = sx + std::cos(angle) * radius;
                    const float tz = sz + std::sin(angle) * radius;
                    if (std::sqrt(tx * tx + tz * tz) >= ARENA_RADIUS - 2.5f) continue;
                    if (WorldData::get_water_level_at(tx, tz) < -500.0f) {
                        sx = tx;
                        sz = tz;
                        found_dry = true;
                        break;
                    }
                }
            }
        }

        u.pos.set(sx, effective_ground_y(sx, sz), sz);
        u.vel.set(0.0f, 0.0f, 0.0f);
        u.model_yaw = m_model_yaw;
        u.cached_target_idx = -1;
        u.pending_target_idx = -1;
        u.windup_timer = 0.0f;
        u.ai_timer = 0.0f;
        if (u.root) {
            u.root->setPosition(u.pos);
            u.root->setVisible(true);
        }
    }
}

void GameWorld::toggle_raft() {
    if (m_dead) return;
    if (!m_learned_raft) {
        push_toast("Изучите умение «Плот» у Старого Рыболова в Святилище!");
        return;
    }
    if (m_portal_cast_remaining > 0.0f) return;

    if (m_on_raft) {
        m_on_raft = false;
        if (m_raft_node) m_raft_node->setVisible(false);
        set_minions_raft_state(false);
        cancel_fishing(false);
        if (m_audio) m_audio->play_water_splash();
        push_toast("Плот убран");
        return;
    }

    const float cur_wy = WorldData::get_water_level_at(m_player_pos.X, m_player_pos.Z);
    const float cur_ty = WorldData::get_terrain_height(m_player_pos.X, m_player_pos.Z);
    float mount_x = m_player_pos.X;
    float mount_z = m_player_pos.Z;
    float mount_wy = cur_wy;
    bool found_water = (cur_wy > -500.0f && (cur_wy - cur_ty) > 0.08f);

    if (!found_water) {
        const float dists[4] = {2.4f, 4.2f, 5.8f, 7.2f};
        for (int di = 0; di < 4 && !found_water; ++di) {
            for (int ai = 0; ai < 9; ++ai) {
                const float ang = m_model_yaw + static_cast<float>((ai % 2 == 0) ? ai / 2 : -(ai + 1) / 2) * (PI_F / 4.0f);
                const float tx = m_player_pos.X + std::sin(ang) * dists[di];
                const float tz = m_player_pos.Z + std::cos(ang) * dists[di];
                const float wy = WorldData::get_water_level_at(tx, tz);
                if (wy > -500.0f && (wy - WorldData::get_terrain_height(tx, tz)) > 0.14f) {
                    mount_x = tx;
                    mount_z = tz;
                    mount_wy = wy;
                    found_water = true;
                    break;
                }
            }
        }
    }

    if (!found_water) {
        push_toast("Подойдите ближе к воде, чтобы спустить плот!");
        return;
    }

    cancel_fishing(false);
    m_on_raft = true;
    set_minions_raft_state(true);
    m_raft_yaw = m_model_yaw;
    m_raft_pos.set(mount_x, mount_wy + 0.06f, mount_z);
    m_player_pos.set(mount_x, mount_wy + 0.21f, mount_z);
    m_player_vel.set(0.0f, 0.0f, 0.0f);
    m_on_floor = true;
    m_is_swimming = false;
    if (m_player_root) m_player_root->setPosition(m_player_pos);
    if (m_raft_node) {
        m_raft_node->setPosition(m_raft_pos);
        m_raft_node->setRotation(irr::core::vector3df(0.0f, m_raft_yaw * (180.0f / PI_F), 0.0f));
        m_raft_node->setVisible(true);
    }
    if (m_audio) m_audio->play_water_splash();
    spawn_pulse_ring(irr::core::vector3df(mount_x, mount_wy + 0.05f, mount_z), color_f(0.55f, 0.90f, 1.0f, 0.72f), 2.8f);
    push_toast("Плот спущен на воду!");
}

void GameWorld::update_fishing(float delta) {
    if (m_fishing_phase == FishingPhase::Idle) {
        if (m_auto_fishing_enabled && m_auto_fishing_restart_timer > 0.0f) {
            m_auto_fishing_restart_timer = std::max(0.0f, m_auto_fishing_restart_timer - delta);
            if (m_auto_fishing_restart_timer <= 0.0f) start_fishing();
        }
        return;
    }

    if (m_fishing_phase == FishingPhase::Biting && m_auto_fishing_enabled) {
        try_reel_fish();
        return;
    }

    if (m_fishing_phase == FishingPhase::Casting) {
        m_fishing_phase_timer -= delta;
        if (m_fishing_phase_timer <= 0.0f) {
            m_fishing_phase = FishingPhase::Waiting;
            m_fishing_phase_timer = m_fishing_wait_duration;
            if (m_audio) m_audio->play_water_splash();
            spawn_pulse_ring(m_fishing_bobber_pos, color_f(0.62f, 0.92f, 1.0f, 0.65f), 2.1f);
        }
    } else if (m_fishing_phase == FishingPhase::Waiting) {
        m_fishing_phase_timer -= delta;
        if (m_fishing_phase_timer <= 0.0f) {
            m_fishing_phase = FishingPhase::Biting;
            m_fishing_bite_remaining = 3.2f;
            m_fishing_splash_timer = 0.0f;
            if (m_audio) m_audio->play_fishing_bite();
            spawn_pulse_ring(m_fishing_bobber_pos, color_f(0.98f, 0.84f, 0.24f, 0.88f), 2.5f);
            push_toast(m_auto_fishing_enabled
                ? "КЛЮЁТ! Автоматическая подсечка..."
                : "КЛЮЁТ! Нажмите кнопку Удочки!");
        }
    } else if (m_fishing_phase == FishingPhase::Biting) {
        m_fishing_bite_remaining -= delta;
        m_fishing_splash_timer -= delta;
        if (m_fishing_splash_timer <= 0.0f) {
            m_fishing_splash_timer = 0.42f;
            spawn_pulse_ring(m_fishing_bobber_pos, color_f(0.75f, 0.95f, 1.0f, 0.72f), 1.8f);
        }
        if (m_fishing_bite_remaining <= 0.0f) {
            if (m_auto_fishing_enabled) {
                push_toast("Рыба сорвалась — повторный заброс...");
                cancel_fishing(false);
                m_auto_fishing_restart_timer = 0.75f;
            } else {
                push_toast("Рыба сорвалась...");
                cancel_fishing(false);
            }
        }
    } else if (m_fishing_phase == FishingPhase::Reeling) {
        m_fishing_phase_timer -= delta;
        if (m_fishing_phase_timer <= 0.0f) {
            const bool repeat_auto_cast = m_auto_fishing_enabled;
            if (m_audio) m_audio->play_fishing_reel();
            cancel_fishing(false);
            if (repeat_auto_cast) m_auto_fishing_restart_timer = 0.40f;
        }
    }
}

void GameWorld::update_fishing_line_geometry(const irr::core::vector3df& rod_tip, const irr::core::vector3df& bobber_top) {
    if (!m_fishing_line_buf || !m_fishing_line_mesh || !m_fishing_line_node) return;
    const int segs = 16;
    const irr::core::vector3df cam_pos = m_camera ? m_camera->getAbsolutePosition() : (m_player_pos + irr::core::vector3df(0.0f, 6.0f, -8.0f));
    irr::core::vector3df line_dir = bobber_top - rod_tip;
    if (line_dir.getLengthSQ() < 0.0001f) line_dir.set(0.0f, -1.0f, 0.0f);
    line_dir.normalize();

    const irr::core::vector3df mid = (rod_tip + bobber_top) * 0.5f;
    irr::core::vector3df to_cam = cam_pos - mid;
    if (to_cam.getLengthSQ() < 0.0001f) to_cam.set(0.0f, 0.0f, -1.0f);
    to_cam.normalize();

    irr::core::vector3df side = line_dir.crossProduct(to_cam);
    if (side.getLengthSQ() < 0.0001f) side.set(1.0f, 0.0f, 0.0f);
    side.normalize();
    const irr::core::vector3df half_w = side * 0.011f;

    const float dist = rod_tip.getDistanceFrom(bobber_top);
    const float sag = (m_fishing_phase == FishingPhase::Waiting)
        ? clampf(dist * 0.11f, 0.20f, 0.95f)
        : ((m_fishing_phase == FishingPhase::Biting) ? clampf(dist * 0.045f, 0.08f, 0.45f) : 0.06f);

    for (int i = 0; i <= segs; ++i) {
        const float t = static_cast<float>(i) / static_cast<float>(segs);
        irr::core::vector3df p = rod_tip + (bobber_top - rod_tip) * t;
        p.Y -= std::sin(t * PI_F) * sag;
        m_fishing_line_buf->Vertices[static_cast<irr::u32>(i * 2 + 0)].Pos = p - half_w;
        m_fishing_line_buf->Vertices[static_cast<irr::u32>(i * 2 + 1)].Pos = p + half_w;
    }
    m_fishing_line_buf->recalculateBoundingBox();
    m_fishing_line_buf->setDirty(irr::scene::EBT_VERTEX);
    m_fishing_line_mesh->recalculateBoundingBox();
}

void GameWorld::update_fishing_visuals() {
    if (m_fishing_phase == FishingPhase::Idle || !m_player_anim) {
        if (m_fishing_rod_node && m_fishing_rod_node->isVisible()) m_fishing_rod_node->setVisible(false);
        if (m_fishing_bobber_node && m_fishing_bobber_node->isVisible()) m_fishing_bobber_node->setVisible(false);
        if (m_fishing_line_node && m_fishing_line_node->isVisible()) m_fishing_line_node->setVisible(false);
        return;
    }

    m_player_anim->setJointMode(irr::scene::EJUOR_CONTROL);
    m_player_anim->animateJoints(false);
    if (auto* staff = m_player_anim->getJointNode("Cleric_Staff")) {
        staff->setScale(irr::core::vector3df(0.0001f, 0.0001f, 0.0001f));
    }

    if (m_player_root) m_player_root->updateAbsolutePosition();
    if (m_player_visual) m_player_visual->updateAbsolutePosition();
    m_player_anim->updateAbsolutePosition();
    if (auto* root_j = m_player_anim->getJointNode("Root")) {
        root_j->updateAbsolutePositionOfAllChildren();
    }

    const float t_elapsed = static_cast<float>(m_elapsed_sec);
    float arm_swing_deg = 0.0f;
    float rod_pitch_deg = 36.0f;
    if (m_fishing_phase == FishingPhase::Casting) {
        const float k = clampf(1.0f - m_fishing_phase_timer / 0.42f, 0.0f, 1.0f);
        arm_swing_deg = lerpf(-22.0f, 24.0f, k);
        rod_pitch_deg = lerpf(66.0f, 24.0f, k);
    } else if (m_fishing_phase == FishingPhase::Waiting) {
        arm_swing_deg = std::sin(t_elapsed * 2.1f) * 2.0f;
        rod_pitch_deg = 36.0f + std::sin(t_elapsed * 2.1f) * 1.6f;
    } else if (m_fishing_phase == FishingPhase::Biting) {
        const float tug = std::fabs(std::sin(t_elapsed * 16.0f));
        arm_swing_deg = 10.0f * tug;
        rod_pitch_deg = 33.0f - 11.0f * tug;
    } else if (m_fishing_phase == FishingPhase::Reeling) {
        const float k = clampf(1.0f - m_fishing_phase_timer / 0.42f, 0.0f, 1.0f);
        arm_swing_deg = lerpf(6.0f, -24.0f, k);
        rod_pitch_deg = lerpf(34.0f, 64.0f, k);
    }

    const irr::core::vector3df player_right(std::cos(m_model_yaw), 0.0f, -std::sin(m_model_yaw));
    auto* upper = m_player_anim->getJointNode("UpperArm.R");
    auto* lower = m_player_anim->getJointNode("LowerArm.R");
    auto* fist = m_player_anim->getJointNode("Fist.R");
    auto* weapon = m_player_anim->getJointNode("Weapon.R");

    if (upper) {
        rotate_bone_around_world_axis(upper, player_right, -34.0f + arm_swing_deg * 0.45f);
        upper->updateAbsolutePositionOfAllChildren();
    }
    if (lower) {
        rotate_bone_around_world_axis(lower, player_right, -48.0f + arm_swing_deg * 0.55f);
        lower->updateAbsolutePositionOfAllChildren();
    }
    if (fist) {
        rotate_bone_around_world_axis(fist, player_right, -12.0f + arm_swing_deg * 0.20f);
        fist->updateAbsolutePositionOfAllChildren();
    }

    irr::core::vector3df hand_pos = m_player_pos + irr::core::vector3df(std::cos(m_model_yaw) * 0.42f, 1.18f, -std::sin(m_model_yaw) * 0.42f);
    if (weapon) hand_pos = weapon->getAbsolutePosition();
    else if (fist) hand_pos = fist->getAbsolutePosition();

    const float dx = m_fishing_bobber_pos.X - hand_pos.X;
    const float dz = m_fishing_bobber_pos.Z - hand_pos.Z;
    const float yaw_rad = std::atan2(dx, dz);
    const float yaw_deg = yaw_rad * (180.0f / PI_F);
    const float pitch_rad = rod_pitch_deg * (PI_F / 180.0f);

    if (m_fishing_rod_node) {
        m_fishing_rod_node->setPosition(hand_pos);
        m_fishing_rod_node->setRotation(irr::core::vector3df(-rod_pitch_deg, yaw_deg, 0.0f));
        m_fishing_rod_node->setVisible(true);
    }

    const irr::core::vector3df rod_dir(
        std::cos(pitch_rad) * std::sin(yaw_rad),
        std::sin(pitch_rad),
        std::cos(pitch_rad) * std::cos(yaw_rad)
    );
    const irr::core::vector3df rod_tip = hand_pos + rod_dir * 2.10f;

    irr::core::vector3df cur_bobber = m_fishing_bobber_pos;
    if (m_fishing_phase == FishingPhase::Casting) {
        const float k = clampf(1.0f - m_fishing_phase_timer / 0.42f, 0.0f, 1.0f);
        cur_bobber = rod_tip + (m_fishing_bobber_pos - rod_tip) * k;
        cur_bobber.Y += std::sin(k * PI_F) * 1.45f;
    } else if (m_fishing_phase == FishingPhase::Waiting) {
        cur_bobber.Y += std::sin(t_elapsed * 3.4f) * 0.032f;
    } else if (m_fishing_phase == FishingPhase::Biting) {
        cur_bobber.Y -= 0.05f + std::fabs(std::sin(t_elapsed * 18.0f)) * 0.14f;
        cur_bobber.X += std::sin(t_elapsed * 23.0f) * 0.06f;
        cur_bobber.Z += std::cos(t_elapsed * 19.0f) * 0.06f;
    } else if (m_fishing_phase == FishingPhase::Reeling) {
        const float k = clampf(1.0f - m_fishing_phase_timer / 0.42f, 0.0f, 1.0f);
        cur_bobber = m_fishing_bobber_pos + (rod_tip + irr::core::vector3df(0.0f, -0.45f, 0.0f) - m_fishing_bobber_pos) * k;
    }

    if (m_fishing_bobber_node) {
        m_fishing_bobber_node->setPosition(cur_bobber);
        m_fishing_bobber_node->setRotation(irr::core::vector3df(
            (m_fishing_phase == FishingPhase::Biting) ? std::sin(t_elapsed * 16.0f) * 16.0f : 0.0f,
            yaw_deg,
            0.0f
        ));
        m_fishing_bobber_node->setVisible(true);
    }

    if (m_fishing_line_node) {
        update_fishing_line_geometry(rod_tip, cur_bobber + irr::core::vector3df(0.0f, 0.16f, 0.0f));
        m_fishing_line_node->setVisible(true);
    }
}

} // namespace necro
