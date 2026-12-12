#pragma once

#include <atomic>
#include <cstdint>
#include <mutex>
#include <string>
#include <vector>

namespace necro {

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

    float get_music_volume() const { return m_music_volume.load(); }
    float get_sfx_volume() const { return m_sfx_volume.load(); }
    bool is_muted() const { return m_muted.load(); }

    void play_tone(float f0, float f1, float dur, float amp = 0.22f);
    void play_ui_click();
    void play_cast();
    void play_summon();
    void play_loot();
    void play_level_up();

private:
    struct SfxVoice {
        float f0 = 440.0f;
        float f1 = 440.0f;
        float dur = 0.1f;
        float amp = 0.2f;
        float t = 0.0f;
        float phase = 0.0f;
    };

    void synthesize_frames(int16_t* stereo_pcm, int num_frames);
    void apply_music_volume();

    std::atomic<float> m_music_volume{0.45f};
    std::atomic<float> m_sfx_volume{0.70f};
    std::atomic<bool> m_muted{false};

    std::string m_music_file_name = "Файл не выбран";

    std::mutex m_sfx_mutex;
    std::vector<SfxVoice> m_active_sfx;

    struct PlatformState;
    PlatformState* m_platform = nullptr;
};

} // namespace necro
