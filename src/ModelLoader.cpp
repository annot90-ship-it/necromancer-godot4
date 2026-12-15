#include "ModelLoader.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstring>
#include <fstream>
#include <functional>

#if defined(_MSC_VER)
#pragma warning(push, 0)
#elif defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wunused-function"
#pragma GCC diagnostic ignored "-Wunused-parameter"
#pragma GCC diagnostic ignored "-Wsign-compare"
#pragma GCC diagnostic ignored "-Wmissing-field-initializers"
#endif

#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

#define CGLTF_IMPLEMENTATION
#include "cgltf.h"

#include "ufbx.h"

#if defined(_MSC_VER)
#pragma warning(pop)
#elif defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic pop
#endif

namespace necro {

namespace {

std::string to_lower_ascii(std::string s) {
    for (char& ch : s) {
        ch = static_cast<char>(std::tolower(static_cast<unsigned char>(ch)));
    }
    return s;
}

std::string tail_after_pipe(const std::string& s) {
    const size_t pos = s.find_last_of('|');
    return (pos == std::string::npos) ? s : s.substr(pos + 1);
}

std::string dir_of_path(const std::string& p) {
    const size_t pos = p.find_last_of("/\\");
    return (pos == std::string::npos) ? std::string() : p.substr(0, pos + 1);
}

bool decode_base64_uri(const char* uri, std::vector<uint8_t>& out) {
    if (!uri) return false;
    const char* comma = std::strchr(uri, ',');
    if (!comma || std::strncmp(uri, "data:", 5) != 0) return false;
    const std::string header(uri, static_cast<size_t>(comma - uri));
    if (header.find(";base64") == std::string::npos) return false;
    static const char* alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    int val = 0, bits = -8;
    for (const unsigned char* p = reinterpret_cast<const unsigned char*>(comma + 1); *p; ++p) {
        if (*p == '=') break;
        if (std::isspace(*p)) continue;
        const char* found = std::strchr(alphabet, *p);
        if (!found) return false;
        val = (val << 6) | static_cast<int>(found - alphabet);
        bits += 6;
        if (bits >= 0) { out.push_back(static_cast<uint8_t>((val >> bits) & 0xff)); bits -= 8; }
    }
    return !out.empty();
}

bool read_file_bytes(const std::string& path, std::vector<uint8_t>& out) {
    std::ifstream f(path, std::ios::binary | std::ios::ate);
    if (!f) return false;
    const std::streamsize sz = f.tellg();
    if (sz <= 0) return false;
    out.resize(static_cast<size_t>(sz));
    f.seekg(0, std::ios::beg);
    return static_cast<bool>(f.read(reinterpret_cast<char*>(out.data()), sz));
}

irr::core::matrix4 make_lh_trs_matrix(const irr::core::vector3df& pos,
                                      const irr::core::quaternion& rot_lh,
                                      const irr::core::vector3df& scl) {
    irr::core::matrix4 m_t;
    m_t.setTranslation(pos);
    irr::core::matrix4 m_r;
    rot_lh.getMatrix(m_r);
    irr::core::matrix4 m_s;
    m_s.setScale(scl);
    return m_t * m_r * m_s;
}

void compute_skinned_bounds(irr::scene::ISkinnedMesh* mesh,
                            const std::unordered_map<std::string, AnimClipRange>& clips,
                            float& out_min_y,
                            float& out_height,
                            irr::core::aabbox3df& out_bounds,
                            float& out_death_min_y,
                            irr::core::aabbox3df& out_death_bounds) {
    if (!mesh) {
        out_min_y = 0.0f;
        out_height = 1.5f;
        out_bounds = irr::core::aabbox3df(-0.5f, 0.0f, -0.5f, 0.5f, 1.5f, 0.5f);
        out_death_min_y = 0.0f;
        out_death_bounds = out_bounds;
        return;
    }

    auto measure_frame = [&](float frame, irr::core::aabbox3df& box) -> bool {
        mesh->animateMesh(frame, 1.0f);
        mesh->skinMesh();
        bool any_vert = false;
        auto& skin_bufs = mesh->getMeshBuffers();
        const irr::u32 buf_cnt = skin_bufs.size();
        for (irr::u32 b = 0; b < buf_cnt; ++b) {
            irr::scene::SSkinMeshBuffer* sb = skin_bufs[b];
            if (!sb) continue;
            const bool has_xform = !sb->Transformation.isIdentity();
            const irr::u32 vcnt = sb->getVertexCount();
            for (irr::u32 v = 0; v < vcnt; ++v) {
                irr::core::vector3df p = sb->getPosition(v);
                if (has_xform) sb->Transformation.transformVect(p);
                if (!any_vert) {
                    box.reset(p);
                    any_vert = true;
                } else {
                    box.addInternalPoint(p);
                }
            }
        }
        return any_vert;
    };

    float idle_start = 0.0f;
    float idle_mid = 0.0f;
    float idle_end = 0.0f;
    const auto idle_it = clips.find("idle");
    if (idle_it != clips.end() && idle_it->second.valid) {
        idle_start = idle_it->second.start_frame;
        idle_end = idle_it->second.end_frame;
        idle_mid = (idle_start + idle_end) * 0.5f;
    }

    irr::core::aabbox3df box;
    bool any_vert = measure_frame(idle_start, box);
    if (idle_end > idle_start + 0.5f) {
        irr::core::aabbox3df b_mid, b_end;
        if (measure_frame(idle_mid, b_mid)) {
            if (!any_vert) { box = b_mid; any_vert = true; }
            else box.addInternalBox(b_mid);
        }
        if (measure_frame(idle_end, b_end)) {
            if (!any_vert) { box = b_end; any_vert = true; }
            else box.addInternalBox(b_end);
        }
    }

    if (any_vert && box.MaxEdge.Y > box.MinEdge.Y) {
        out_bounds = box;
        out_min_y = box.MinEdge.Y;
        out_height = std::max(0.05f, box.MaxEdge.Y - box.MinEdge.Y);
        mesh->setBoundingBox(out_bounds);
    } else {
        out_min_y = 0.0f;
        out_height = 1.5f;
        out_bounds = irr::core::aabbox3df(-0.5f, 0.0f, -0.5f, 0.5f, 1.5f, 0.5f);
    }

    out_death_min_y = out_min_y;
    out_death_bounds = out_bounds;
    const auto death_it = clips.find("death");
    if (death_it != clips.end() && death_it->second.valid) {
        irr::core::aabbox3df dbox;
        if (measure_frame(death_it->second.end_frame, dbox) && dbox.MaxEdge.Y > dbox.MinEdge.Y) {
            out_death_bounds = dbox;
            out_death_min_y = dbox.MinEdge.Y;
        }
    }

    // Leave the mesh cleanly in its initial idle pose.
    mesh->animateMesh(idle_start, 1.0f);
    mesh->skinMesh();
}

void setup_wotlk_material(irr::video::SMaterial& mat, irr::video::ITexture* tex, irr::video::SColor diffuse) {
    mat.Lighting = true;
    mat.NormalizeNormals = true;
    mat.BackfaceCulling = true;
    mat.GouraudShading = true;
    mat.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    mat.FogEnable = true;
    mat.Shininess = 0.0f;
    mat.SpecularColor = irr::video::SColor(255, 14, 14, 14);
    mat.DiffuseColor = diffuse;
    mat.AmbientColor = diffuse;
    mat.EmissiveColor = irr::video::SColor(
        255,
        static_cast<irr::u32>(diffuse.getRed() * 0.14f),
        static_cast<irr::u32>(diffuse.getGreen() * 0.14f),
        static_cast<irr::u32>(diffuse.getBlue() * 0.14f)
    );
    if (tex) {
        mat.setTexture(0, tex);
        mat.MaterialType = irr::video::EMT_SOLID;
    } else {
        mat.MaterialType = irr::video::EMT_SOLID;
    }
}

bool name_has_trunk_keyword(const std::string& raw) {
    const std::string s = to_lower_ascii(raw);
    return s.find("trunk") != std::string::npos ||
           s.find("bark") != std::string::npos ||
           s.find("wood") != std::string::npos ||
           s.find("stem") != std::string::npos ||
           s.find("stalk") != std::string::npos ||
           s.find("branch") != std::string::npos;
}

bool is_left_upper_arm(const std::string& raw) {
    const std::string s = to_lower_ascii(raw);
    return s.find("leftarm") != std::string::npos || s.find("left_arm") != std::string::npos ||
           s.find("upperarm_l") != std::string::npos || s.find("upperarm.l") != std::string::npos || s.find("arm.l") != std::string::npos ||
           s.find("l_upperarm") != std::string::npos || s.find("shoulder_l") != std::string::npos || s.find("shoulder.l") != std::string::npos || s.find("lshoulder") != std::string::npos ||
           s.find("bip01 l upperarm") != std::string::npos;
}

bool is_right_upper_arm(const std::string& raw) {
    const std::string s = to_lower_ascii(raw);
    return s.find("rightarm") != std::string::npos || s.find("right_arm") != std::string::npos ||
           s.find("upperarm_r") != std::string::npos || s.find("upperarm.r") != std::string::npos || s.find("arm.r") != std::string::npos ||
           s.find("r_upperarm") != std::string::npos || s.find("shoulder_r") != std::string::npos || s.find("shoulder.r") != std::string::npos || s.find("rshoulder") != std::string::npos ||
           s.find("bip01 r upperarm") != std::string::npos;
}

} // namespace

ModelLoader::ModelLoader(irr::IrrlichtDevice* device) : m_device(device) {
    if (m_device) {
        m_driver = m_device->getVideoDriver();
        m_smgr = m_device->getSceneManager();
    }
}

ModelLoader::~ModelLoader() = default;

irr::video::ITexture* ModelLoader::create_texture_from_rgba(const uint8_t* rgba, int w, int h, const std::string& key) {
    if (!m_driver || !rgba || w <= 0 || h <= 0) return nullptr;
    auto it = m_textures.find(key);
    if (it != m_textures.end()) return it->second;

    irr::video::IImage* img = m_driver->createImage(
        irr::video::ECF_A8R8G8B8,
        irr::core::dimension2du(static_cast<irr::u32>(w), static_cast<irr::u32>(h))
    );
    if (!img) return nullptr;

    irr::u32* dst = static_cast<irr::u32*>(img->lock());
    if (dst) {
        const size_t total = static_cast<size_t>(w) * static_cast<size_t>(h);
        for (size_t i = 0; i < total; ++i) {
            const irr::u32 r = rgba[i * 4 + 0];
            const irr::u32 g = rgba[i * 4 + 1];
            const irr::u32 b = rgba[i * 4 + 2];
            const irr::u32 a = rgba[i * 4 + 3];
            dst[i] = (a << 24) | (r << 16) | (g << 8) | b;
        }
        img->unlock();
    }

    const bool old_mip = m_driver->getTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS);
    const bool old_np2 = m_driver->getTextureCreationFlag(irr::video::ETCF_ALLOW_NON_POWER_2);
    m_driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, true);
    m_driver->setTextureCreationFlag(irr::video::ETCF_ALLOW_NON_POWER_2, true);
    irr::video::ITexture* tex = m_driver->addTexture(key.c_str(), img);
    m_driver->setTextureCreationFlag(irr::video::ETCF_CREATE_MIP_MAPS, old_mip);
    m_driver->setTextureCreationFlag(irr::video::ETCF_ALLOW_NON_POWER_2, old_np2);

    img->drop();
    m_textures[key] = tex;
    return tex;
}

irr::video::ITexture* ModelLoader::load_texture_file(const std::string& path) {
    auto it = m_textures.find(path);
    if (it != m_textures.end()) return it->second;
    int w = 0, h = 0, comp = 0;
    uint8_t* px = stbi_load(path.c_str(), &w, &h, &comp, 4);
    if (!px) return nullptr;
    irr::video::ITexture* tex = create_texture_from_rgba(px, w, h, path);
    stbi_image_free(px);
    return tex;
}

irr::video::ITexture* ModelLoader::load_texture_memory(const uint8_t* data, size_t size, const std::string& cache_key) {
    auto it = m_textures.find(cache_key);
    if (it != m_textures.end()) return it->second;
    if (!data || size == 0) return nullptr;
    int w = 0, h = 0, comp = 0;
    uint8_t* px = stbi_load_from_memory(data, static_cast<int>(size), &w, &h, &comp, 4);
    if (!px) return nullptr;
    irr::video::ITexture* tex = create_texture_from_rgba(px, w, h, cache_key);
    stbi_image_free(px);
    return tex;
}

const std::vector<ClipRequest>& ModelLoader::necromancer_clips() {
    static const std::vector<ClipRequest> clips = {
        {"idle", {"Idle_Weapon", "Idle"}, true},
        {"walk", {"Walk", "Run"}, true},
        {"run", {"Run", "Walk"}, true},
        {"spell", {"Spell1", "Staff_Attack", "Punch"}, false},
        {"attack", {"Staff_Attack", "Punch", "Spell1"}, false},
        {"hit", {"RecieveHit", "RecieveHit_Attacking"}, false},
        {"death", {"Death"}, false}
    };
    return clips;
}

const std::vector<ClipRequest>& ModelLoader::skeleton_clips() {
    static const std::vector<ClipRequest> clips = {
        {"idle", {"General_Idle_A", "General_Idle_B", "Weapon_Ready", "Idle", "idle", "Stand", "Breathing"}, true},
        {"walk", {"MovementBasic_Walking_A", "MovementBasic_Walking_B", "Walk", "Walking", "Locomotion", "Move"}, true},
        {"walk_alt", {"MovementBasic_Walking_B", "MovementBasic_Walking_A", "Walk", "Walking"}, true},
        {"run", {"MovementBasic_Running_A", "MovementBasic_Running_B", "Run", "Running"}, true},
        {"attack", {"Weapon_Attack_Slash", "Weapon_Attack_Overhead", "Attack", "Attack1", "Melee", "Strike", "Slash", "Swing", "Bite", "Punch"}, false},
        {"attack_ranged", {"Weapon_Attack_Ranged", "RangedAttack", "Shoot", "Bow", "Projectile"}, false},
        {"hit", {"General_Hit_A", "General_Hit_B", "Hit", "Hurt", "Damage"}, false},
        {"spawn", {"General_Spawn_Ground", "General_Spawn_Air", "Spawn", "Weapon_Ready"}, false},
        {"death", {"General_Death_A", "General_Death_B", "Death", "Die"}, false}
    };
    return clips;
}

const std::vector<ClipRequest>& ModelLoader::monster_clips() {
    static const std::vector<ClipRequest> clips = {
        {"idle", {"flying_idle", "idle", "stand", "breathing", "rest"}, true},
        {"walk", {"walk", "walking", "locomotion", "movement", "move", "run", "fast_flying"}, true},
        {"move", {"run", "fast_flying", "walk", "walking", "running", "locomotion", "movement", "move"}, true},
        {"attack", {"headbutt", "bite_front", "punch", "weapon", "attack", "attack1", "attack_01", "melee", "melee_attack", "strike", "slash", "swing", "bite", "claw", "attack_melee", "attack_1h", "attack_2h", "sword_attack"}, false},
        {"attack_ranged", {"ranged_attack", "shoot", "bow", "spit", "projectile", "magic_attack", "cast"}, false},
        {"hit", {"hitreact", "hitrecieve", "hit", "hurt", "damage"}, false},
        {"death", {"death"}, false}
    };
    return clips;
}

SkinnedModelAsset ModelLoader::load_skinned_gltf(const std::string& path, const std::vector<ClipRequest>& clips) {
    SkinnedModelAsset asset;
    if (!m_smgr || !m_driver) return asset;

    cgltf_options opts{};
    cgltf_data* data = nullptr;
    if (cgltf_parse_file(&opts, path.c_str(), &data) != cgltf_result_success) {
        return asset;
    }
    if (cgltf_load_buffers(&opts, data, path.c_str()) != cgltf_result_success) {
        cgltf_free(data);
        return asset;
    }

    // Load images into Irrlicht textures
    std::vector<irr::video::ITexture*> gltf_images(data->images_count, nullptr);
    const std::string base_dir = dir_of_path(path);
    for (cgltf_size i = 0; i < data->images_count; ++i) {
        const cgltf_image& img = data->images[i];
        const std::string key = path + "#img" + std::to_string(static_cast<unsigned long long>(i));
        if (img.buffer_view && img.buffer_view->buffer && img.buffer_view->buffer->data) {
            const uint8_t* ptr = static_cast<const uint8_t*>(img.buffer_view->buffer->data) + img.buffer_view->offset;
            gltf_images[i] = load_texture_memory(ptr, static_cast<size_t>(img.buffer_view->size), key);
        } else if (img.uri && std::strncmp(img.uri, "data:", 5) == 0) {
            std::vector<uint8_t> embedded;
            if (decode_base64_uri(img.uri, embedded)) gltf_images[i] = load_texture_memory(embedded.data(), embedded.size(), key);
        } else if (img.uri) {
            gltf_images[i] = load_texture_file(base_dir + img.uri);
        }
    }

    irr::scene::ISkinnedMesh* mesh = m_smgr->createSkinnedMesh();
    if (!mesh) {
        cgltf_free(data);
        return asset;
    }

    // Build the Irrlicht joint hierarchy recursively. SJoint has no public
    // Parent member in Irrlicht 1.8.5; addJoint(parent) establishes Children.
    std::vector<irr::scene::ISkinnedMesh::SJoint*> node_joints(data->nodes_count, nullptr);
    std::function<void(cgltf_size, irr::scene::ISkinnedMesh::SJoint*)> add_gltf_joint =
        [&](cgltf_size index, irr::scene::ISkinnedMesh::SJoint* parent) {
            if (index >= data->nodes_count || node_joints[index]) return;
            auto* jnt = mesh->addJoint(parent);
            node_joints[index] = jnt;
            const cgltf_node& node = data->nodes[index];
            jnt->Name = node.name ? node.name : ("node_" + std::to_string(index)).c_str();
            for (cgltf_size child = 0; child < node.children_count; ++child) {
                const cgltf_size child_index = static_cast<cgltf_size>(node.children[child] - data->nodes);
                add_gltf_joint(child_index, jnt);
            }
        };
    for (cgltf_size i = 0; i < data->nodes_count; ++i) {
        if (!data->nodes[i].parent) add_gltf_joint(i, nullptr);
    }
    for (cgltf_size i = 0; i < data->nodes_count; ++i) {
        if (!node_joints[i]) add_gltf_joint(i, nullptr);
    }

    // Assign local bind transforms
    struct BindTRS {
        irr::core::vector3df pos{0, 0, 0};
        irr::core::quaternion rot_lh{0, 0, 0, 1};
        irr::core::quaternion rot_key{0, 0, 0, 1}; // conjugate for Irrlicht getMatrix_transposed()
        irr::core::vector3df scl{1, 1, 1};
    };
    std::vector<BindTRS> bind_trs(data->nodes_count);

    for (cgltf_size i = 0; i < data->nodes_count; ++i) {
        const cgltf_node& node = data->nodes[i];
        irr::scene::ISkinnedMesh::SJoint* jnt = node_joints[i];
        BindTRS trs;
        if (node.has_translation) {
            trs.pos.set(node.translation[0], node.translation[1], -node.translation[2]);
        }
        if (node.has_rotation) {
            trs.rot_lh.set(-node.rotation[0], -node.rotation[1], node.rotation[2], node.rotation[3]);
            trs.rot_lh.normalize();
            trs.rot_key.set(node.rotation[0], node.rotation[1], -node.rotation[2], node.rotation[3]);
            trs.rot_key.normalize();
        }
        if (node.has_scale) {
            trs.scl.set(node.scale[0], node.scale[1], node.scale[2]);
        }
        if (node.has_matrix) {
            cgltf_float wm[16];
            std::memcpy(wm, node.matrix, sizeof(wm));
            irr::core::matrix4 m_lh;
            // F * M * F where F = diag(1,1,-1,1)
            for (int c = 0; c < 4; ++c) {
                for (int r = 0; r < 4; ++r) {
                    const float sign = ((r == 2) != (c == 2)) ? -1.0f : 1.0f;
                    m_lh[c * 4 + r] = wm[c * 4 + r] * sign;
                }
            }
            jnt->LocalMatrix = m_lh;
            trs.pos = m_lh.getTranslation();
            trs.scl = m_lh.getScale();
        } else {
            jnt->LocalMatrix = make_lh_trs_matrix(trs.pos, trs.rot_lh, trs.scl);
        }
        bind_trs[i] = trs;
    }

    // Extract glTF skin inverseBindMatrices (converted RH -> LH via F*M*F)
    // so skinned meshes bound in T-pose deform cleanly into authored animations.
    std::vector<irr::core::matrix4> custom_ibm_lh(data->nodes_count);
    std::vector<bool> has_custom_ibm(data->nodes_count, false);
    std::vector<bool> node_has_ibm(data->nodes_count, false);
    for (cgltf_size n_idx = 0; n_idx < data->nodes_count; ++n_idx) {
        const cgltf_node& node = data->nodes[n_idx];
        if (!node.skin || !node.skin->inverse_bind_matrices) continue;
        const cgltf_accessor* ibm_acc = node.skin->inverse_bind_matrices;
        if (ibm_acc->count < node.skin->joints_count) continue;
        node_has_ibm[n_idx] = true;
        for (cgltf_size j = 0; j < node.skin->joints_count; ++j) {
            const cgltf_node* jnode = node.skin->joints[j];
            if (!jnode) continue;
            const cgltf_size j_idx = static_cast<cgltf_size>(jnode - data->nodes);
            if (j_idx >= data->nodes_count || has_custom_ibm[j_idx]) continue;
            cgltf_float raw_m[16]{};
            if (!cgltf_accessor_read_float(ibm_acc, j, raw_m, 16)) continue;
            irr::core::matrix4 ibm_lh;
            for (int c = 0; c < 4; ++c) {
                for (int r = 0; r < 4; ++r) {
                    const float sign = ((r == 2) != (c == 2)) ? -1.0f : 1.0f;
                    ibm_lh[c * 4 + r] = raw_m[c * 4 + r] * sign;
                }
            }
            custom_ibm_lh[j_idx] = ibm_lh;
            has_custom_ibm[j_idx] = true;
            if (node_joints[j_idx]) {
                node_joints[j_idx]->GlobalInversedMatrix = ibm_lh;
            }
        }
    }

    // Build mesh buffers from mesh nodes
    for (cgltf_size n_idx = 0; n_idx < data->nodes_count; ++n_idx) {
        const cgltf_node& node = data->nodes[n_idx];
        if (!node.mesh) continue;

        irr::core::matrix4 node_world_lh;
        irr::core::matrix4 node_world_norm_lh;
        const bool is_skinned = (node.skin != nullptr);
        const bool apply_node_world = (is_skinned && !node_has_ibm[n_idx]);
        if (apply_node_world) {
            cgltf_float wm[16];
            cgltf_node_transform_world(&node, wm);
            for (int c = 0; c < 4; ++c) {
                for (int r = 0; r < 4; ++r) {
                    const float sign = ((r == 2) != (c == 2)) ? -1.0f : 1.0f;
                    node_world_lh[c * 4 + r] = wm[c * 4 + r] * sign;
                }
            }
            node_world_norm_lh = node_world_lh;
            node_world_norm_lh.setTranslation(irr::core::vector3df(0, 0, 0));
        }

        const cgltf_mesh& gm = *node.mesh;
        for (cgltf_size p_idx = 0; p_idx < gm.primitives_count; ++p_idx) {
            const cgltf_primitive& prim = gm.primitives[p_idx];
            if (prim.type != cgltf_primitive_type_triangles) continue;

            const cgltf_accessor* acc_pos = nullptr;
            const cgltf_accessor* acc_norm = nullptr;
            const cgltf_accessor* acc_uv = nullptr;
            const cgltf_accessor* acc_joints = nullptr;
            const cgltf_accessor* acc_weights = nullptr;

            for (cgltf_size a = 0; a < prim.attributes_count; ++a) {
                const cgltf_attribute& attr = prim.attributes[a];
                if (attr.type == cgltf_attribute_type_position) acc_pos = attr.data;
                else if (attr.type == cgltf_attribute_type_normal) acc_norm = attr.data;
                else if (attr.type == cgltf_attribute_type_texcoord && attr.index == 0) acc_uv = attr.data;
                else if (attr.type == cgltf_attribute_type_joints && attr.index == 0) acc_joints = attr.data;
                else if (attr.type == cgltf_attribute_type_weights && attr.index == 0) acc_weights = attr.data;
            }
            if (!acc_pos || acc_pos->count == 0) continue;

            // Material & texture
            irr::video::ITexture* tex = nullptr;
            irr::video::SColor diff_col(255, 235, 235, 235);
            if (prim.material) {
                const cgltf_material& mt = *prim.material;
                if (mt.has_pbr_metallic_roughness) {
                    const float* bf = mt.pbr_metallic_roughness.base_color_factor;
                    diff_col = color_f(bf[0], bf[1], bf[2], bf[3]);
                    if (mt.pbr_metallic_roughness.base_color_texture.texture &&
                        mt.pbr_metallic_roughness.base_color_texture.texture->image) {
                        const cgltf_size img_idx = static_cast<cgltf_size>(
                            mt.pbr_metallic_roughness.base_color_texture.texture->image - data->images);
                        if (img_idx < gltf_images.size()) {
                            tex = gltf_images[img_idx];
                            diff_col = irr::video::SColor(255, 255, 255, 255);
                        }
                    }
                }
            }

            irr::scene::SSkinMeshBuffer* sb = mesh->addMeshBuffer();
            const irr::u16 buf_id = static_cast<irr::u16>(mesh->getMeshBufferCount() - 1);
            setup_wotlk_material(sb->Material, tex, diff_col);

            const cgltf_size vcnt = std::min<cgltf_size>(acc_pos->count, 65530);
            sb->Vertices_Standard.reallocate(static_cast<irr::u32>(vcnt));
            for (cgltf_size v = 0; v < vcnt; ++v) {
                cgltf_float p[3] = {0, 0, 0};
                cgltf_float n[3] = {0, 1, 0};
                cgltf_float uv[2] = {0, 0};
                cgltf_accessor_read_float(acc_pos, v, p, 3);
                if (acc_norm) cgltf_accessor_read_float(acc_norm, v, n, 3);
                if (acc_uv) cgltf_accessor_read_float(acc_uv, v, uv, 2);

                irr::core::vector3df pos(p[0], p[1], -p[2]);
                irr::core::vector3df nrm(n[0], n[1], -n[2]);
                if (apply_node_world) {
                    node_world_lh.transformVect(pos);
                    node_world_norm_lh.transformVect(nrm);
                }
                nrm.normalize();

                irr::video::S3DVertex vert(pos, nrm, diff_col, irr::core::vector2df(uv[0], uv[1]));
                sb->Vertices_Standard.push_back(vert);

                if (is_skinned && acc_joints && acc_weights) {
                    cgltf_uint jids[4] = {0, 0, 0, 0};
                    cgltf_float wts[4] = {0, 0, 0, 0};
                    cgltf_accessor_read_uint(acc_joints, v, jids, 4);
                    cgltf_accessor_read_float(acc_weights, v, wts, 4);
                    for (int k = 0; k < 4; ++k) {
                        if (wts[k] > 0.0001f && jids[k] < node.skin->joints_count) {
                            const cgltf_node* bnode = node.skin->joints[jids[k]];
                            const cgltf_size b_idx = static_cast<cgltf_size>(bnode - data->nodes);
                            if (b_idx < node_joints.size()) {
                                irr::scene::ISkinnedMesh::SWeight* sw = mesh->addWeight(node_joints[b_idx]);
                                sw->buffer_id = buf_id;
                                sw->vertex_id = static_cast<irr::u32>(v);
                                sw->strength = wts[k];
                            }
                        }
                    }
                }
            }

            if (prim.indices && prim.indices->count >= 3) {
                const cgltf_size icnt = prim.indices->count;
                sb->Indices.reallocate(static_cast<irr::u32>(icnt));
                for (cgltf_size idx = 0; idx + 2 < icnt; idx += 3) {
                    const irr::u32 i0 = static_cast<irr::u32>(cgltf_accessor_read_index(prim.indices, idx + 0));
                    const irr::u32 i1 = static_cast<irr::u32>(cgltf_accessor_read_index(prim.indices, idx + 1));
                    const irr::u32 i2 = static_cast<irr::u32>(cgltf_accessor_read_index(prim.indices, idx + 2));
                    if (i0 < vcnt && i1 < vcnt && i2 < vcnt) {
                        // Flip winding for Z-flip RH -> LH
                        sb->Indices.push_back(static_cast<irr::u16>(i0));
                        sb->Indices.push_back(static_cast<irr::u16>(i2));
                        sb->Indices.push_back(static_cast<irr::u16>(i1));
                    }
                }
            } else {
                for (cgltf_size idx = 0; idx + 2 < vcnt; idx += 3) {
                    sb->Indices.push_back(static_cast<irr::u16>(idx + 0));
                    sb->Indices.push_back(static_cast<irr::u16>(idx + 2));
                    sb->Indices.push_back(static_cast<irr::u16>(idx + 1));
                }
            }

            if (!is_skinned) {
                node_joints[n_idx]->AttachedMeshes.push_back(buf_id);
            }
        }
    }

    // Pack animations sequentially at 30 FPS
    constexpr float ANIM_FPS = 30.0f;
    float cursor_frame = 0.0f;

    auto find_gltf_anim = [&](const std::vector<std::string>& cands) -> const cgltf_animation* {
        for (const auto& kw : cands) {
            const std::string lkw = to_lower_ascii(kw);
            for (cgltf_size a = 0; a < data->animations_count; ++a) {
                if (!data->animations[a].name) continue;
                if (to_lower_ascii(data->animations[a].name) == lkw) return &data->animations[a];
            }
        }
        for (const auto& kw : cands) {
            const std::string lkw = to_lower_ascii(kw);
            for (cgltf_size a = 0; a < data->animations_count; ++a) {
                if (!data->animations[a].name) continue;
                if (to_lower_ascii(data->animations[a].name).find(lkw) != std::string::npos) return &data->animations[a];
            }
        }
        return nullptr;
    };

    for (const auto& req : clips) {
        const cgltf_animation* anim = find_gltf_anim(req.candidate_names);
        // Some bundled models use exporter-generated animation names. Keep at least
        // their first real animation as idle instead of leaving the rig in T-pose.
        if (!anim && req.logical_name == "idle" && data->animations_count > 0) {
            anim = &data->animations[0];
        }
        if (!anim) continue;

        float max_t = 0.0f;
        std::vector<bool> has_pos(data->nodes_count, false);
        std::vector<bool> has_rot(data->nodes_count, false);
        std::vector<bool> has_scl(data->nodes_count, false);

        for (cgltf_size c = 0; c < anim->channels_count; ++c) {
            const cgltf_animation_channel& ch = anim->channels[c];
            if (!ch.sampler || !ch.sampler->input || ch.sampler->input->count == 0) continue;
            cgltf_float t_end = 0.0f;
            cgltf_accessor_read_float(ch.sampler->input, ch.sampler->input->count - 1, &t_end, 1);
            if (t_end > max_t) max_t = t_end;
        }

        const float clip_start = cursor_frame;
        const float span_frames = std::max(2.0f, std::ceil(max_t * ANIM_FPS));
        const float clip_end = clip_start + span_frames;

        for (cgltf_size c = 0; c < anim->channels_count; ++c) {
            const cgltf_animation_channel& ch = anim->channels[c];
            if (!ch.target_node || !ch.sampler || !ch.sampler->input || !ch.sampler->output) continue;
            const cgltf_size n_idx = static_cast<cgltf_size>(ch.target_node - data->nodes);
            if (n_idx >= data->nodes_count) continue;
            irr::scene::ISkinnedMesh::SJoint* jnt = node_joints[n_idx];

            const cgltf_size kcnt = ch.sampler->input->count;
            if (kcnt == 0) continue;
            const bool is_cubic = (ch.sampler->interpolation == cgltf_interpolation_type_cubic_spline);

            float prev_f = -1.0f;
            float first_f = -1.0f;
            float last_f = -1.0f;
            irr::core::vector3df first_pos, last_pos;
            irr::core::quaternion first_rot, last_rot;
            irr::core::vector3df first_scl, last_scl;
            bool wrote_key = false;

            for (cgltf_size k = 0; k < kcnt; ++k) {
                cgltf_float t_sec = 0.0f;
                cgltf_accessor_read_float(ch.sampler->input, k, &t_sec, 1);
                float f = (max_t > 0.0001f)
                    ? lerpf(clip_start, clip_end, clampf(t_sec / max_t, 0.0f, 1.0f))
                    : clip_start;
                if (prev_f >= 0.0f && f <= prev_f + 0.0005f) {
                    if (k + 1 < kcnt) continue;
                    f = std::max(clip_end, prev_f + 0.001f);
                }
                f = std::min(f, clip_end);
                if (prev_f >= 0.0f && f <= prev_f + 0.0005f) continue;

                const cgltf_size out_idx = is_cubic ? (k * 3 + 1) : k;
                if (out_idx >= ch.sampler->output->count) continue;

                if (ch.target_path == cgltf_animation_path_type_translation) {
                    cgltf_float v[3] = {0, 0, 0};
                    cgltf_accessor_read_float(ch.sampler->output, out_idx, v, 3);
                    if (!ch.target_node->parent) v[1] = bind_trs[n_idx].pos.Y;
                    const irr::core::vector3df val(v[0], v[1], -v[2]);
                    auto* pk = mesh->addPositionKey(jnt);
                    pk->frame = f;
                    pk->position = val;
                    if (!wrote_key) { first_f = f; first_pos = val; }
                    last_f = f; last_pos = val; wrote_key = true; prev_f = f;
                    has_pos[n_idx] = true;
                } else if (ch.target_path == cgltf_animation_path_type_rotation) {
                    cgltf_float q[4] = {0, 0, 0, 1};
                    cgltf_accessor_read_float(ch.sampler->output, out_idx, q, 4);
                    irr::core::quaternion val(q[0], q[1], -q[2], q[3]);
                    val.normalize();
                    if (wrote_key && last_rot.dotProduct(val) < 0.0f) {
                        val.set(-val.X, -val.Y, -val.Z, -val.W);
                    }
                    auto* rk = mesh->addRotationKey(jnt);
                    rk->frame = f;
                    rk->rotation = val;
                    if (!wrote_key) { first_f = f; first_rot = val; }
                    last_f = f; last_rot = val; wrote_key = true; prev_f = f;
                    has_rot[n_idx] = true;
                } else if (ch.target_path == cgltf_animation_path_type_scale) {
                    cgltf_float s[3] = {1, 1, 1};
                    cgltf_accessor_read_float(ch.sampler->output, out_idx, s, 3);
                    const irr::core::vector3df val(s[0], s[1], s[2]);
                    auto* sk = mesh->addScaleKey(jnt);
                    sk->frame = f;
                    sk->scale = val;
                    if (!wrote_key) { first_f = f; first_scl = val; }
                    last_f = f; last_scl = val; wrote_key = true; prev_f = f;
                    has_scl[n_idx] = true;
                }
            }

            // Ensure channel covers [clip_start, clip_end] without cross-clip blending
            if (wrote_key) {
                if (first_f > clip_start + 0.001f) {
                    if (ch.target_path == cgltf_animation_path_type_translation) {
                        auto* pk = mesh->addPositionKey(jnt); pk->frame = clip_start; pk->position = first_pos;
                    } else if (ch.target_path == cgltf_animation_path_type_rotation) {
                        auto* rk = mesh->addRotationKey(jnt); rk->frame = clip_start; rk->rotation = first_rot;
                    } else if (ch.target_path == cgltf_animation_path_type_scale) {
                        auto* sk = mesh->addScaleKey(jnt); sk->frame = clip_start; sk->scale = first_scl;
                    }
                }
                if (last_f < clip_end - 0.001f) {
                    if (ch.target_path == cgltf_animation_path_type_translation) {
                        auto* pk = mesh->addPositionKey(jnt); pk->frame = clip_end; pk->position = last_pos;
                    } else if (ch.target_path == cgltf_animation_path_type_rotation) {
                        auto* rk = mesh->addRotationKey(jnt); rk->frame = clip_end; rk->rotation = last_rot;
                    } else if (ch.target_path == cgltf_animation_path_type_scale) {
                        auto* sk = mesh->addScaleKey(jnt); sk->frame = clip_end; sk->scale = last_scl;
                    }
                }
            }
        }

        // Anchor missing channels to bind TRS so adjacent clips don't bleed across frames
        for (cgltf_size i = 0; i < data->nodes_count; ++i) {
            irr::scene::ISkinnedMesh::SJoint* jnt = node_joints[i];
            const BindTRS& trs = bind_trs[i];
            if (!has_pos[i]) {
                auto* k0 = mesh->addPositionKey(jnt); k0->frame = clip_start; k0->position = trs.pos;
                auto* k1 = mesh->addPositionKey(jnt); k1->frame = clip_end;   k1->position = trs.pos;
            }
            if (!has_rot[i]) {
                auto* k0 = mesh->addRotationKey(jnt); k0->frame = clip_start; k0->rotation = trs.rot_key;
                auto* k1 = mesh->addRotationKey(jnt); k1->frame = clip_end;   k1->rotation = trs.rot_key;
            }
            if (!has_scl[i]) {
                auto* k0 = mesh->addScaleKey(jnt); k0->frame = clip_start; k0->scale = trs.scl;
                auto* k1 = mesh->addScaleKey(jnt); k1->frame = clip_end;   k1->scale = trs.scl;
            }
        }

        AnimClipRange rng;
        rng.start_frame = clip_start;
        rng.end_frame = clip_end;
        rng.fps = ANIM_FPS;
        rng.loop = req.loop;
        rng.valid = true;
        asset.clips[req.logical_name] = rng;
        cursor_frame = clip_end + 1.0f;
    }

    mesh->setInterpolationMode(irr::scene::EIM_LINEAR);
    mesh->updateNormalsWhenAnimating(false);
    mesh->finalize();

    // Restore custom inverse bind matrices after finalize(), which overwrites identity IBMs.
    for (cgltf_size i = 0; i < data->nodes_count; ++i) {
        if (has_custom_ibm[i] && node_joints[i]) {
            node_joints[i]->GlobalInversedMatrix = custom_ibm_lh[i];
        }
    }

    compute_skinned_bounds(mesh, asset.clips, asset.min_y, asset.height, asset.bounds, asset.death_min_y, asset.death_bounds);
    asset.mesh = mesh;
    asset.valid = (mesh->getMeshBufferCount() > 0);
    cgltf_free(data);
    return asset;
}

SkinnedModelAsset ModelLoader::load_skinned_fbx(const std::string& path, irr::video::SColor tint, const std::vector<ClipRequest>& clips) {
    SkinnedModelAsset asset;
    // ufbx already converts the scene to Irrlicht's left-handed Y-up axes.
    // Do not apply a second 180-degree X rotation: it inverts the model vertically.
    if (!m_smgr || !m_driver) return asset;

    ufbx_load_opts opts{};
    opts.target_axes = ufbx_axes_left_handed_y_up;
    opts.target_unit_meters = 1.0f;
    opts.space_conversion = UFBX_SPACE_CONVERSION_MODIFY_GEOMETRY;

    ufbx_error err{};
    ufbx_scene* scene = ufbx_load_file(path.c_str(), &opts, &err);
    if (!scene) return asset;

    irr::scene::ISkinnedMesh* mesh = m_smgr->createSkinnedMesh();
    if (!mesh) {
        ufbx_free_scene(scene);
        return asset;
    }

    // Build the FBX hierarchy through addJoint(parent), which is the supported
    // Irrlicht 1.8.5 API for linking child joints.
    std::vector<irr::scene::ISkinnedMesh::SJoint*> node_joints(scene->nodes.count, nullptr);
    std::function<void(const ufbx_node*, irr::scene::ISkinnedMesh::SJoint*)> add_fbx_joint =
        [&](const ufbx_node* node, irr::scene::ISkinnedMesh::SJoint* parent) {
            if (!node || node->typed_id >= scene->nodes.count || node_joints[node->typed_id]) return;
            auto* jnt = mesh->addJoint(parent);
            node_joints[node->typed_id] = jnt;
            jnt->Name = node->name.data ? node->name.data : ("fbx_node_" + std::to_string(node->typed_id)).c_str();
            for (size_t child = 0; child < node->children.count; ++child) {
                add_fbx_joint(node->children.data[child], jnt);
            }
        };
    for (size_t i = 0; i < scene->nodes.count; ++i) {
        const ufbx_node* node = scene->nodes.data[i];
        if (node && !node->parent) add_fbx_joint(node, nullptr);
    }
    for (size_t i = 0; i < scene->nodes.count; ++i) {
        if (!node_joints[i]) add_fbx_joint(scene->nodes.data[i], nullptr);
    }

    for (size_t i = 0; i < scene->nodes.count; ++i) {
        const ufbx_node* node = scene->nodes.data[i];
        irr::scene::ISkinnedMesh::SJoint* jnt = node_joints[node->typed_id];
        const ufbx_transform& lt = node->local_transform;
        const irr::core::vector3df pos(static_cast<float>(lt.translation.x), static_cast<float>(lt.translation.y), static_cast<float>(lt.translation.z));
        irr::core::quaternion rot_lh(static_cast<float>(lt.rotation.x), static_cast<float>(lt.rotation.y), static_cast<float>(lt.rotation.z), static_cast<float>(lt.rotation.w));
        rot_lh.normalize();
        // Some shipped FBX monsters contain a rig but only a bind-pose T-stance.
        // Relax recognizable upper-arm joints so they no longer stand with both arms horizontal.
        const std::string joint_name = node->name.data ? node->name.data : "";
        float arm_angle = is_left_upper_arm(joint_name) ? 58.0f : (is_right_upper_arm(joint_name) ? -58.0f : 0.0f);
        // Handle exporter-specific joint names such as "Arm.L", "upper_arm.R",
        // or unnamed side-specific arm bones by using their local lateral offset.
        if (std::fabs(arm_angle) < 0.01f) {
            const std::string lower_joint = to_lower_ascii(joint_name);
            const bool arm_like = lower_joint.find("arm") != std::string::npos ||
                                  lower_joint.find("shoulder") != std::string::npos;
            const bool side_tag = lower_joint.find(".l") != std::string::npos ||
                                  lower_joint.find(".r") != std::string::npos ||
                                  lower_joint.find("_l") != std::string::npos ||
                                  lower_joint.find("_r") != std::string::npos;
            if (arm_like && (side_tag || std::fabs(lt.translation.x) > 0.04)) {
                arm_angle = (lt.translation.x >= 0.0) ? 58.0f : -58.0f;
            }
        }
        if (std::fabs(arm_angle) > 0.01f) {
            irr::core::quaternion arm_pose;
            arm_pose.fromAngleAxis(arm_angle, irr::core::vector3df(0.0f, 0.0f, 1.0f));
            rot_lh = rot_lh * arm_pose;
            rot_lh.normalize();
        }
        const irr::core::vector3df scl(static_cast<float>(lt.scale.x), static_cast<float>(lt.scale.y), static_cast<float>(lt.scale.z));
        jnt->LocalMatrix = make_lh_trs_matrix(pos, rot_lh, scl);
    }

    // Load embedded FBX textures if present (monsters/*.fbx reference Atlas_Monsters.png which isn't shipped on disk, so fallback tint handles cleanly)
    const std::string base_dir = dir_of_path(path);
    std::unordered_map<const ufbx_texture*, irr::video::ITexture*> fbx_tex_map;
    for (size_t t = 0; t < scene->textures.count; ++t) {
        const ufbx_texture* tx = scene->textures.data[t];
        if (!tx) continue;
        irr::video::ITexture* loaded = nullptr;
        if (tx->content.size > 0 && tx->content.data) {
            const std::string key = path + "#tex" + std::to_string(t);
            loaded = load_texture_memory(static_cast<const uint8_t*>(tx->content.data), tx->content.size, key);
        } else if (tx->filename.length > 0) {
            std::ifstream test_f(tx->filename.data, std::ios::binary);
            if (test_f.good()) {
                test_f.close();
                loaded = load_texture_file(tx->filename.data);
            } else {
                const std::string fn(tx->filename.data);
                const size_t slash = fn.find_last_of("/\\");
                const std::string leaf = (slash == std::string::npos) ? fn : fn.substr(slash + 1);
                std::ifstream test_local((base_dir + leaf).c_str(), std::ios::binary);
                if (test_local.good()) {
                    test_local.close();
                    loaded = load_texture_file(base_dir + leaf);
                }
            }
        }
        if (loaded) fbx_tex_map[tx] = loaded;
    }

    // Build mesh buffers
    std::vector<uint32_t> tri_indices;
    for (size_t n_idx = 0; n_idx < scene->nodes.count; ++n_idx) {
        const ufbx_node* node = scene->nodes.data[n_idx];
        const ufbx_mesh* fm = node->mesh;
        if (!fm || fm->num_faces == 0) continue;

        const bool is_skinned = (fm->skin_deformers.count > 0);
        const ufbx_skin_deformer* skin = is_skinned ? fm->skin_deformers.data[0] : nullptr;

        // Precompute vertex bone influences per original control point
        struct VertWeights {
            uint16_t bone_node[4]{};
            float weight[4]{};
            uint8_t count = 0;
        };
        std::vector<VertWeights> cp_weights;
        if (skin) {
            cp_weights.resize(fm->num_vertices);
            for (size_t v = 0; v < fm->num_vertices; ++v) {
                const ufbx_skin_vertex sv = skin->vertices.data[v];
                const uint32_t wcnt = std::min<uint32_t>(sv.num_weights, 4);
                float sum_w = 0.0f;
                for (uint32_t k = 0; k < wcnt; ++k) {
                    const ufbx_skin_weight sw = skin->weights.data[sv.weight_begin + k];
                    if (sw.cluster_index < skin->clusters.count) {
                        const ufbx_skin_cluster* cl = skin->clusters.data[sw.cluster_index];
                        if (cl->bone_node && cl->bone_node->typed_id < scene->nodes.count) {
                            cp_weights[v].bone_node[cp_weights[v].count] = static_cast<uint16_t>(cl->bone_node->typed_id);
                            cp_weights[v].weight[cp_weights[v].count] = static_cast<float>(sw.weight);
                            sum_w += static_cast<float>(sw.weight);
                            cp_weights[v].count++;
                        }
                    }
                }
                if (sum_w > 0.0001f) {
                    for (uint8_t k = 0; k < cp_weights[v].count; ++k) {
                        cp_weights[v].weight[k] /= sum_w;
                    }
                }
            }
        }

        const ufbx_matrix geom_mat = is_skinned ? node->geometry_to_world : ufbx_transform_to_matrix(&node->geometry_transform);
        const ufbx_matrix norm_mat = ufbx_matrix_for_normals(&geom_mat);

        // Determine texture & material tint
        irr::video::ITexture* tex = nullptr;
        irr::video::SColor base_col = tint;
        if (fm->materials.count > 0 && fm->materials.data[0]) {
            const ufbx_material* mt = fm->materials.data[0];
            if (mt->fbx.diffuse_color.texture) {
                auto it = fbx_tex_map.find(mt->fbx.diffuse_color.texture);
                if (it != fbx_tex_map.end()) tex = it->second;
            }
            if (tex) {
                base_col = irr::video::SColor(255, 255, 255, 255);
            }
        }

        irr::scene::SSkinMeshBuffer* sb = mesh->addMeshBuffer();
        irr::u16 buf_id = static_cast<irr::u16>(mesh->getMeshBufferCount() - 1);
        setup_wotlk_material(sb->Material, tex, base_col);
        if (!tex) {
            sb->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
        }
        if (!is_skinned) {
            node_joints[n_idx]->AttachedMeshes.push_back(buf_id);
        }

        const size_t max_corners_per_face = fm->max_face_triangles * 3;
        tri_indices.resize(std::max<size_t>(max_corners_per_face, 12));

        for (size_t f = 0; f < fm->num_faces; ++f) {
            const ufbx_face face = fm->faces.data[f];
            const uint32_t num_tris = ufbx_triangulate_face(tri_indices.data(), tri_indices.size(), fm, face);
            if (sb->Vertices_Standard.size() + num_tris * 3 >= 65500) {
                sb = mesh->addMeshBuffer();
                buf_id = static_cast<irr::u16>(mesh->getMeshBufferCount() - 1);
                setup_wotlk_material(sb->Material, tex, base_col);
                if (!tex) {
                    sb->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
                }
                if (!is_skinned) {
                    node_joints[n_idx]->AttachedMeshes.push_back(buf_id);
                }
            }

            for (uint32_t t = 0; t < num_tris * 3; ++t) {
                const uint32_t c_idx = tri_indices[t];
                const uint32_t v_idx = fm->vertex_indices.data[c_idx];

                const ufbx_vec3 vp = ufbx_transform_position(&geom_mat, fm->vertex_position.values.data[fm->vertex_position.indices.data[c_idx]]);
                ufbx_vec3 vn{0, 1, 0};
                if (fm->vertex_normal.exists) {
                    vn = ufbx_transform_direction(&norm_mat, ufbx_get_vertex_vec3(&fm->vertex_normal, c_idx));
                }
                ufbx_vec2 vuv{0, 0};
                if (fm->vertex_uv.exists) {
                    vuv = ufbx_get_vertex_vec2(&fm->vertex_uv, c_idx);
                }

                irr::core::vector3df nrm(static_cast<float>(vn.x), static_cast<float>(vn.y), static_cast<float>(vn.z));
                nrm.normalize();
                // Subtle diffuse normal shading in vertex color so untextured FBX monsters show depth
                const float shade = tex ? 1.0f : clampf(0.84f + 0.16f * nrm.Y, 0.72f, 1.08f);
                const irr::video::SColor vcol(
                    255,
                    static_cast<irr::u32>(clampi(static_cast<int>(base_col.getRed() * shade), 0, 255)),
                    static_cast<irr::u32>(clampi(static_cast<int>(base_col.getGreen() * shade), 0, 255)),
                    static_cast<irr::u32>(clampi(static_cast<int>(base_col.getBlue() * shade), 0, 255))
                );

                const irr::u32 out_v = sb->Vertices_Standard.size();
                sb->Vertices_Standard.push_back(irr::video::S3DVertex(
                    irr::core::vector3df(static_cast<float>(vp.x), static_cast<float>(vp.y), static_cast<float>(vp.z)),
                    nrm,
                    vcol,
                    irr::core::vector2df(static_cast<float>(vuv.x), 1.0f - static_cast<float>(vuv.y))
                ));
                sb->Indices.push_back(static_cast<irr::u16>(out_v));

                if (skin && v_idx < cp_weights.size()) {
                    const VertWeights& vw = cp_weights[v_idx];
                    for (uint8_t k = 0; k < vw.count; ++k) {
                        auto* sw = mesh->addWeight(node_joints[vw.bone_node[k]]);
                        sw->buffer_id = buf_id;
                        sw->vertex_id = out_v;
                        sw->strength = vw.weight[k];
                    }
                }
            }
        }
    }

    // Evaluate and pack monster FBX animation stacks at 24 FPS
    constexpr float FBX_SAMPLE_FPS = 24.0f;
    float cursor_frame = 0.0f;

    auto find_fbx_anim = [&](const std::vector<std::string>& cands) -> const ufbx_anim_stack* {
        for (const auto& kw : cands) {
            const std::string lkw = to_lower_ascii(kw);
            for (size_t a = 0; a < scene->anim_stacks.count; ++a) {
                const ufbx_anim_stack* st = scene->anim_stacks.data[a];
                if (!st || !st->name.data) continue;
                if (to_lower_ascii(tail_after_pipe(st->name.data)) == lkw) return st;
            }
        }
        for (const auto& kw : cands) {
            const std::string lkw = to_lower_ascii(kw);
            for (size_t a = 0; a < scene->anim_stacks.count; ++a) {
                const ufbx_anim_stack* st = scene->anim_stacks.data[a];
                if (!st || !st->name.data) continue;
                if (to_lower_ascii(st->name.data).find(lkw) != std::string::npos) return st;
            }
        }
        return nullptr;
    };

    for (const auto& req : clips) {
        const ufbx_anim_stack* stack = find_fbx_anim(req.candidate_names);
        // Fall back to the first authored FBX take for idle when its exported name
        // differs from the aliases used by the game.
        if (!stack && req.logical_name == "idle" && scene->anim_stacks.count > 0) {
            stack = scene->anim_stacks.data[0];
        }
        if (!stack || !stack->anim) continue;

        const double dur = std::max(0.05, stack->time_end - stack->time_begin);
        const int num_samples = clampi(static_cast<int>(std::ceil(dur * FBX_SAMPLE_FPS)) + 1, 2, 48);
        const float clip_start = cursor_frame;
        const float span_frames = static_cast<float>(dur * FBX_SAMPLE_FPS);
        const float clip_end = clip_start + std::max(1.0f, span_frames);

        std::vector<irr::core::quaternion> prev_fbx_rot(scene->nodes.count);
        std::vector<bool> has_prev_fbx_rot(scene->nodes.count, false);

        for (int s = 0; s < num_samples; ++s) {
            const double frac = static_cast<double>(s) / static_cast<double>(num_samples - 1);
            const double t = stack->time_begin + dur * frac;
            const float f = lerpf(clip_start, clip_end, static_cast<float>(frac));

            ufbx_evaluate_opts eopts{};
            ufbx_scene* eval_sc = ufbx_evaluate_scene(scene, stack->anim, t, &eopts, nullptr);
            if (!eval_sc) continue;

            for (size_t n = 0; n < scene->nodes.count && n < eval_sc->nodes.count; ++n) {
                const ufbx_transform& lt = eval_sc->nodes.data[n]->local_transform;
                irr::scene::ISkinnedMesh::SJoint* jnt = node_joints[n];
                auto* pk = mesh->addPositionKey(jnt);
                pk->frame = f;
                const float root_y = scene->nodes[n]->parent ? static_cast<float>(lt.translation.y)
                    : static_cast<float>(scene->nodes[n]->local_transform.translation.y);
                pk->position.set(static_cast<float>(lt.translation.x), root_y, static_cast<float>(lt.translation.z));

                auto* rk = mesh->addRotationKey(jnt);
                rk->frame = f;
                // Apply the same bind-pose arm relaxation to every sampled FBX
                // animation key; otherwise walk/idle keys restore the exported F-pose.
                irr::core::quaternion anim_rot(
                    static_cast<float>(lt.rotation.x), static_cast<float>(lt.rotation.y),
                    static_cast<float>(lt.rotation.z), static_cast<float>(lt.rotation.w));
                const std::string anim_joint_name = scene->nodes[n]->name.data ? scene->nodes[n]->name.data : "";
                float anim_arm_angle = is_left_upper_arm(anim_joint_name) ? 58.0f
                    : (is_right_upper_arm(anim_joint_name) ? -58.0f : 0.0f);
                if (std::fabs(anim_arm_angle) < 0.01f) {
                    const std::string lower_joint = to_lower_ascii(anim_joint_name);
                    const bool arm_like = lower_joint.find("arm") != std::string::npos ||
                                          lower_joint.find("shoulder") != std::string::npos;
                    const bool side_tag = lower_joint.find(".l") != std::string::npos ||
                                          lower_joint.find(".r") != std::string::npos ||
                                          lower_joint.find("_l") != std::string::npos ||
                                          lower_joint.find("_r") != std::string::npos;
                    if (arm_like && (side_tag || std::fabs(scene->nodes[n]->local_transform.translation.x) > 0.04)) {
                        anim_arm_angle = (scene->nodes[n]->local_transform.translation.x >= 0.0) ? 58.0f : -58.0f;
                    }
                }
                if (std::fabs(anim_arm_angle) > 0.01f) {
                    irr::core::quaternion arm_pose;
                    arm_pose.fromAngleAxis(anim_arm_angle, irr::core::vector3df(0.0f, 0.0f, 1.0f));
                    anim_rot = anim_rot * arm_pose;
                    anim_rot.normalize();
                }
                // Conjugate for Irrlicht getMatrix_transposed()
                rk->rotation.set(-anim_rot.X, -anim_rot.Y, -anim_rot.Z, anim_rot.W);
                rk->rotation.normalize();
                if (has_prev_fbx_rot[n] && prev_fbx_rot[n].dotProduct(rk->rotation) < 0.0f) {
                    rk->rotation.set(-rk->rotation.X, -rk->rotation.Y, -rk->rotation.Z, -rk->rotation.W);
                }
                prev_fbx_rot[n] = rk->rotation;
                has_prev_fbx_rot[n] = true;

                auto* sk = mesh->addScaleKey(jnt);
                sk->frame = f;
                sk->scale.set(static_cast<float>(lt.scale.x), static_cast<float>(lt.scale.y), static_cast<float>(lt.scale.z));
            }
            ufbx_free_scene(eval_sc);
        }

        AnimClipRange rng;
        rng.start_frame = clip_start;
        rng.end_frame = clip_end;
        rng.fps = FBX_SAMPLE_FPS;
        rng.loop = req.loop;
        rng.valid = true;
        asset.clips[req.logical_name] = rng;
        cursor_frame = clip_end + 1.0f;
    }

    mesh->setInterpolationMode(irr::scene::EIM_LINEAR);
    mesh->updateNormalsWhenAnimating(false);
    mesh->finalize();

    compute_skinned_bounds(mesh, asset.clips, asset.min_y, asset.height, asset.bounds, asset.death_min_y, asset.death_bounds);
    asset.mesh = mesh;
    asset.valid = (mesh->getMeshBufferCount() > 0);
    ufbx_free_scene(scene);
    return asset;
}

StaticModelAsset ModelLoader::load_static_fbx_nature(const std::string& path,
                                                     irr::video::SColor trunk_col,
                                                     irr::video::SColor foliage_col) {
    StaticModelAsset asset;
    ufbx_load_opts opts{};
    opts.target_axes = ufbx_axes_left_handed_y_up;
    opts.target_unit_meters = 1.0f;
    opts.space_conversion = UFBX_SPACE_CONVERSION_MODIFY_GEOMETRY;

    ufbx_error err{};
    ufbx_scene* scene = ufbx_load_file(path.c_str(), &opts, &err);
    if (!scene) return asset;

    irr::scene::SMesh* mesh = new irr::scene::SMesh();
    auto* buf = new irr::scene::SMeshBuffer();
    setup_wotlk_material(buf->Material, nullptr, irr::video::SColor(255, 255, 255, 255));
    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
    buf->Material.BackfaceCulling = false; // Nature foliage & grass blades visible both sides

    std::vector<uint32_t> tri_indices;
    float min_y = 999999.0f;
    float max_y = -999999.0f;

    for (size_t n_idx = 0; n_idx < scene->nodes.count; ++n_idx) {
        const ufbx_node* node = scene->nodes.data[n_idx];
        const ufbx_mesh* fm = node->mesh;
        if (!fm || fm->num_faces == 0) continue;

        const ufbx_matrix geom_mat = node->geometry_to_world;
        const ufbx_matrix norm_mat = ufbx_matrix_for_normals(&geom_mat);
        const std::string node_name = node->name.data ? node->name.data : "";

        // Determine per-material color for this FBX mesh
        std::vector<irr::video::SColor> mat_cols(std::max<size_t>(1, fm->materials.count), foliage_col);
        for (size_t m = 0; m < fm->materials.count; ++m) {
            const ufbx_material* mt = fm->materials.data[m];
            const std::string mname = (mt && mt->name.data) ? mt->name.data : "";
            mat_cols[m] = (name_has_trunk_keyword(mname) || name_has_trunk_keyword(node_name))
                ? trunk_col : foliage_col;
        }
        if (fm->materials.count == 0 && name_has_trunk_keyword(node_name)) {
            mat_cols[0] = trunk_col;
        }

        tri_indices.resize(std::max<size_t>(fm->max_face_triangles * 3, 12));

        for (size_t f = 0; f < fm->num_faces; ++f) {
            const ufbx_face face = fm->faces.data[f];
            const uint32_t num_tris = ufbx_triangulate_face(tri_indices.data(), tri_indices.size(), fm, face);
            size_t mat_id = 0;
            if (fm->face_material.count > f) {
                mat_id = static_cast<size_t>(fm->face_material.data[f]);
                if (mat_id >= mat_cols.size()) mat_id = 0;
            }
            const irr::video::SColor base_c = mat_cols[mat_id];

            for (uint32_t t = 0; t < num_tris * 3; ++t) {
                if (buf->Vertices.size() >= 65500) {
                    buf->recalculateBoundingBox();
                    mesh->addMeshBuffer(buf);
                    buf->drop();
                    buf = new irr::scene::SMeshBuffer();
                    setup_wotlk_material(buf->Material, nullptr, irr::video::SColor(255, 255, 255, 255));
                    buf->Material.ColorMaterial = irr::video::ECM_DIFFUSE_AND_AMBIENT;
                    buf->Material.BackfaceCulling = false;
                }
                const uint32_t c_idx = tri_indices[t];
                const ufbx_vec3 vp = ufbx_transform_position(&geom_mat, fm->vertex_position.values.data[fm->vertex_position.indices.data[c_idx]]);
                ufbx_vec3 vn{0, 1, 0};
                if (fm->vertex_normal.exists) {
                    vn = ufbx_transform_direction(&norm_mat, ufbx_get_vertex_vec3(&fm->vertex_normal, c_idx));
                }
                irr::core::vector3df pos(static_cast<float>(vp.x), -static_cast<float>(vp.y), -static_cast<float>(vp.z));
                irr::core::vector3df nrm(static_cast<float>(vn.x), -static_cast<float>(vn.y), -static_cast<float>(vn.z));
                nrm.normalize();

                if (pos.Y < min_y) min_y = pos.Y;
                if (pos.Y > max_y) max_y = pos.Y;

                const float shade = clampf(0.80f + 0.22f * nrm.Y, 0.65f, 1.12f);
                const irr::video::SColor vcol(
                    255,
                    static_cast<irr::u32>(clampi(static_cast<int>(base_c.getRed() * shade), 0, 255)),
                    static_cast<irr::u32>(clampi(static_cast<int>(base_c.getGreen() * shade), 0, 255)),
                    static_cast<irr::u32>(clampi(static_cast<int>(base_c.getBlue() * shade), 0, 255))
                );

                const irr::u16 vi = static_cast<irr::u16>(buf->Vertices.size());
                buf->Vertices.push_back(irr::video::S3DVertex(pos, nrm, vcol, irr::core::vector2df(0, 0)));
                buf->Indices.push_back(vi);
            }
        }
    }

    if (buf->Vertices.size() > 0) {
        buf->recalculateBoundingBox();
        mesh->addMeshBuffer(buf);
    }
    buf->drop();

    mesh->recalculateBoundingBox();
    mesh->setHardwareMappingHint(irr::scene::EHM_STATIC);
    asset.mesh = mesh;
    if (max_y > min_y) {
        asset.min_y = min_y;
        asset.height = std::max(0.05f, max_y - min_y);
    } else {
        asset.min_y = 0.0f;
        asset.height = 1.0f;
    }
    asset.valid = (mesh->getMeshBufferCount() > 0);
    ufbx_free_scene(scene);
    return asset;
}

} // namespace necro
