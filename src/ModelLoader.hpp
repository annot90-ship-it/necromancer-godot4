#pragma once

#include "Common.hpp"
#include <string>
#include <unordered_map>
#include <vector>

namespace necro {

struct AnimClipRange {
    irr::f32 start_frame = 0.0f;
    irr::f32 end_frame = 0.0f;
    irr::f32 fps = 30.0f;
    bool loop = true;
    bool valid = false;
};

struct ClipRequest {
    std::string logical_name;
    std::vector<std::string> candidate_names; // exact or substring match
    bool loop = true;
};

struct SkinnedModelAsset {
    irr::scene::ISkinnedMesh* mesh = nullptr;
    std::unordered_map<std::string, AnimClipRange> clips;
    float min_y = 0.0f;
    float height = 1.6f;
    irr::core::aabbox3df bounds{{-0.5f, 0.0f, -0.5f}, {0.5f, 1.5f, 0.5f}};
    float death_min_y = 0.0f;
    irr::core::aabbox3df death_bounds{{-0.5f, 0.0f, -0.5f}, {0.5f, 1.5f, 0.5f}};
    bool flip_x_180 = false;
    bool valid = false;
};

struct StaticModelAsset {
    irr::scene::SMesh* mesh = nullptr;
    float min_y = 0.0f;
    float height = 1.0f;
    bool valid = false;
};

class ModelLoader {
public:
    ModelLoader(irr::IrrlichtDevice* device);
    ~ModelLoader();

    ModelLoader(const ModelLoader&) = delete;
    ModelLoader& operator=(const ModelLoader&) = delete;

    irr::video::ITexture* load_texture_file(const std::string& path);
    irr::video::ITexture* load_texture_memory(const uint8_t* data, size_t size, const std::string& cache_key);

    SkinnedModelAsset load_skinned_gltf(const std::string& path, const std::vector<ClipRequest>& clips);
    SkinnedModelAsset load_skinned_fbx(const std::string& path, irr::video::SColor tint, const std::vector<ClipRequest>& clips);
    StaticModelAsset load_static_fbx_nature(const std::string& path, irr::video::SColor trunk_col, irr::video::SColor foliage_col);

    static const std::vector<ClipRequest>& necromancer_clips();
    static const std::vector<ClipRequest>& skeleton_clips();
    static const std::vector<ClipRequest>& monster_clips();

private:
    irr::video::ITexture* create_texture_from_rgba(const uint8_t* rgba, int w, int h, const std::string& key);

    irr::IrrlichtDevice* m_device = nullptr;
    irr::video::IVideoDriver* m_driver = nullptr;
    irr::scene::ISceneManager* m_smgr = nullptr;
    std::unordered_map<std::string, irr::video::ITexture*> m_textures;
};

} // namespace necro
