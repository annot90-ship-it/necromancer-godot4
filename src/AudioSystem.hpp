#pragma once

#include <atomic>
#include <cstdint>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace necro {

enum class SfxWave {
    Sine = 0,
    Triangle = 1,
    Saw = 2,
    SoftSquare = 3
};

class AudioSystem {
public:
    AudioSystem();
    ~AudioSystem();

    AudioSystem(const AudioSystem&) = delete;
    AudioSystem& operator=(const AudioSystem&) = delete;

    void init();
    void shutdown();
    void update(float delta);

    void set_music_volume(float v);
    void set_sfx_volume(float v);
    void set_muted(bool muted);
    bool choose_music_file();
    const std::string& get_music_file_name() const { return m_music_file_name; }
    void set_custom_sound(const std::string& event_id, const std::string& path);
    std::string get_custom_sound_path(const std::string& event_id) const;
    bool play_custom_sound(const std::string& event_id);

    float get_music_volume() const { return m_music_volume.load(); }
    float get_sfx_volume() const { return m_sfx_volume.load(); }
    bool is_muted() const { return m_muted.load(); }

    void play_tone(float f0, float f1, float dur, float amp = 0.22f);
    void play_ui_click();
    void play_cast();
    void play_skull_cast();
    void play_skull_impact(bool is_crit);
    void play_bone_blast();
    void play_curse_cast();
    void play_corpse_explosion();
    void play_death_grip();
    void play_blood_frenzy();
    void play_dark_heal();
    void play_bone_shield();
    void play_staff_hit(bool is_crit);
    void play_bolt_shot();
    void play_minion_hit(bool ranged);
    void play_enemy_hit();
    void play_enemy_death(bool is_boss);
    void play_summon();
    void play_loot();
    void play_level_up();
    void play_fishing_cast();
    void play_water_splash();
    void play_fishing_bite();
    void play_fishing_hook();
    void play_fishing_reel();
    void play_fishing_catch();
    void play_raft_move();

private:
    struct SfxVoice {
        float f0 = 440.0f;
        float f1 = 440.0f;
        float dur = 0.1f;
        float amp = 0.2f;
        float t = 0.0f;
        float phase = 0.0f;
        float delay = 0.0f;
        float pitch_curve = 1.0f;
        float env_decay = 1.5f;
        SfxWave wave = SfxWave::Sine;
        float harm2 = 0.0f;
        float noise_mix = 0.0f;
        float lp_alpha = 0.35f;
        float lp_state = 0.0f;
        float pan = 0.0f;
    };

    void push_voice(const SfxVoice& v);
    void synthesize_frames(int16_t* stereo_pcm, int num_frames);
    void apply_music_volume();

    std::atomic<float> m_music_volume{0.45f};
    std::atomic<float> m_sfx_volume{0.70f};
    std::atomic<bool> m_muted{false};

    std::string m_music_file_name = "Файл не выбран";
    std::unordered_map<std::string, std::string> m_custom_sounds;
    std::unordered_map<std::string, std::string> m_custom_sound_aliases;
    int m_next_custom_sound_alias = 0;

    std::mutex m_sfx_mutex;
    std::vector<SfxVoice> m_active_sfx;
    uint32_t m_noise_rng = 0x13579BDFu;
    int m_hit_variation = 0;

    struct PlatformState;
    PlatformState* m_platform = nullptr;
};

} // namespace necro
