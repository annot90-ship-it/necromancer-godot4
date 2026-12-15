#include "AudioSystem.hpp"
#include "Common.hpp"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <cwchar>
#include <fstream>
#include <iomanip>
#include <string>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <commdlg.h>
#include <mmsystem.h>
#endif

namespace necro {

namespace {
constexpr int AUDIO_SAMPLE_RATE = 22050;
constexpr int AUDIO_BUF_FRAMES = 1024;
constexpr int AUDIO_NUM_BUFS = 4;

std::wstring custom_sound_path_to_wide(const std::string& value) {
#ifdef _WIN32
    if (value.empty()) return {};
    const int count = MultiByteToWideChar(CP_UTF8, 0, value.c_str(), -1, nullptr, 0);
    if (count <= 1) return std::wstring(value.begin(), value.end());
    std::wstring out(static_cast<size_t>(count), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, value.c_str(), -1, out.data(), count);
    if (!out.empty() && out.back() == L'\0') out.pop_back();
    return out;
#else
    return std::wstring(value.begin(), value.end());
#endif
}

float sample_wave(SfxWave w, float p) {
    const float fp = p - std::floor(p);
    switch (w) {
        case SfxWave::Triangle:
            return 1.0f - 4.0f * std::fabs(fp - 0.5f);
        case SfxWave::Saw:
            return 2.0f * fp - 1.0f;
        case SfxWave::SoftSquare:
            return std::tanh(2.4f * std::sin(fp * TAU_F));
        case SfxWave::Sine:
        default:
            return std::sin(fp * TAU_F);
    }
}
} // namespace

struct AudioSystem::PlatformState {
#ifdef _WIN32
    HWAVEOUT h_wave = nullptr;
    WAVEHDR headers[AUDIO_NUM_BUFS]{};
    int16_t buffers[AUDIO_NUM_BUFS][AUDIO_BUF_FRAMES * 2]{};
    bool active = false;
#else
    int dummy = 0;
#endif
};

AudioSystem::AudioSystem() = default;

AudioSystem::~AudioSystem() {
    shutdown();
}

void AudioSystem::init() {
    if (m_platform) return;
    {
        std::ifstream in("custom_sounds.ini");
        std::string key, path;
        while (in >> std::quoted(key) >> std::quoted(path)) {
            if (!key.empty() && !path.empty()) m_custom_sounds[key] = path;
        }
    }
    m_platform = new PlatformState();
#ifdef _WIN32
    WAVEFORMATEX wfx{};
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = 2;
    wfx.nSamplesPerSec = AUDIO_SAMPLE_RATE;
    wfx.wBitsPerSample = 16;
    wfx.nBlockAlign = static_cast<WORD>(wfx.nChannels * (wfx.wBitsPerSample / 8));
    wfx.nAvgBytesPerSec = wfx.nSamplesPerSec * wfx.nBlockAlign;

    if (waveOutOpen(&m_platform->h_wave, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
        m_platform->h_wave = nullptr;
        return;
    }

    m_platform->active = true;
    for (int i = 0; i < AUDIO_NUM_BUFS; ++i) {
        WAVEHDR& hdr = m_platform->headers[i];
        std::memset(&hdr, 0, sizeof(hdr));
        hdr.lpData = reinterpret_cast<LPSTR>(m_platform->buffers[i]);
        hdr.dwBufferLength = static_cast<DWORD>(AUDIO_BUF_FRAMES * 2 * sizeof(int16_t));
        waveOutPrepareHeader(m_platform->h_wave, &hdr, sizeof(WAVEHDR));
        synthesize_frames(m_platform->buffers[i], AUDIO_BUF_FRAMES);
        waveOutWrite(m_platform->h_wave, &hdr, sizeof(WAVEHDR));
    }
#endif
}

void AudioSystem::shutdown() {
#ifdef _WIN32
    mciSendStringW(L"stop necro_user_music", nullptr, 0, nullptr);
    mciSendStringW(L"close necro_user_music", nullptr, 0, nullptr);
    for (const auto& entry : m_custom_sound_aliases) {
        const std::wstring alias(entry.second.begin(), entry.second.end());
        const std::wstring stop = L"stop " + alias;
        const std::wstring close = L"close " + alias;
        mciSendStringW(stop.c_str(), nullptr, 0, nullptr);
        mciSendStringW(close.c_str(), nullptr, 0, nullptr);
    }
#endif
    m_custom_sound_aliases.clear();
    if (!m_platform) return;
#ifdef _WIN32
    if (m_platform->h_wave) {
        m_platform->active = false;
        waveOutReset(m_platform->h_wave);
        for (int i = 0; i < AUDIO_NUM_BUFS; ++i) {
            if (m_platform->headers[i].dwFlags & WHDR_PREPARED) {
                waveOutUnprepareHeader(m_platform->h_wave, &m_platform->headers[i], sizeof(WAVEHDR));
            }
        }
        waveOutClose(m_platform->h_wave);
        m_platform->h_wave = nullptr;
    }
#endif
    delete m_platform;
    m_platform = nullptr;
}

void AudioSystem::update(float delta) {
    (void)delta;
    if (!m_platform) return;
#ifdef _WIN32
    if (!m_platform->active || !m_platform->h_wave) return;
    for (int i = 0; i < AUDIO_NUM_BUFS; ++i) {
        WAVEHDR& hdr = m_platform->headers[i];
        if (hdr.dwFlags & WHDR_DONE) {
            synthesize_frames(m_platform->buffers[i], AUDIO_BUF_FRAMES);
            waveOutWrite(m_platform->h_wave, &hdr, sizeof(WAVEHDR));
        }
    }
#endif
}

void AudioSystem::set_custom_sound(const std::string& event_id, const std::string& path) {
    if (event_id.empty()) return;
#ifdef _WIN32
    const auto alias_it = m_custom_sound_aliases.find(event_id);
    if (alias_it != m_custom_sound_aliases.end()) {
        const std::wstring alias(alias_it->second.begin(), alias_it->second.end());
        const std::wstring stop = L"stop " + alias;
        const std::wstring close = L"close " + alias;
        mciSendStringW(stop.c_str(), nullptr, 0, nullptr);
        mciSendStringW(close.c_str(), nullptr, 0, nullptr);
        m_custom_sound_aliases.erase(alias_it);
    }
#endif
    if (path.empty()) m_custom_sounds.erase(event_id);
    else m_custom_sounds[event_id] = path;
    std::ofstream out("custom_sounds.ini", std::ios::trunc);
    for (const auto& entry : m_custom_sounds)
        out << std::quoted(entry.first) << ' ' << std::quoted(entry.second) << '\n';
}

std::string AudioSystem::get_custom_sound_path(const std::string& event_id) const {
    const auto it = m_custom_sounds.find(event_id);
    return (it == m_custom_sounds.end()) ? std::string() : it->second;
}

bool AudioSystem::play_custom_sound(const std::string& event_id) {
    const auto it = m_custom_sounds.find(event_id);
    if (it == m_custom_sounds.end() || it->second.empty() || m_muted.load()) return false;
#ifdef _WIN32
    std::string alias_name;
    auto alias_it = m_custom_sound_aliases.find(event_id);
    if (alias_it == m_custom_sound_aliases.end()) {
        alias_name = "necro_custom_" + std::to_string(m_next_custom_sound_alias++);
        const std::wstring alias(alias_name.begin(), alias_name.end());
        const std::wstring path = custom_sound_path_to_wide(it->second);
        const std::wstring open = L"open \"" + path + L"\" type waveaudio alias " + alias;
        if (mciSendStringW(open.c_str(), nullptr, 0, nullptr) != 0) return false;
        m_custom_sound_aliases[event_id] = alias_name;
    } else {
        alias_name = alias_it->second;
    }
    const std::wstring alias(alias_name.begin(), alias_name.end());
    const std::wstring stop = L"stop " + alias;
    const std::wstring volume = L"setaudio " + alias + L" volume to " +
        std::to_wstring(static_cast<int>(std::lround(m_sfx_volume.load() * 1000.0f)));
    const std::wstring play = L"play " + alias + L" from 0";
    mciSendStringW(stop.c_str(), nullptr, 0, nullptr);
    mciSendStringW(volume.c_str(), nullptr, 0, nullptr);
    return mciSendStringW(play.c_str(), nullptr, 0, nullptr) == 0;
#else
    return false;
#endif
}

void AudioSystem::set_music_volume(float v) {
    m_music_volume.store(clampf(v, 0.0f, 1.0f));
    apply_music_volume();
}

void AudioSystem::set_sfx_volume(float v) {
    m_sfx_volume.store(clampf(v, 0.0f, 1.0f));
}

void AudioSystem::set_muted(bool muted) {
    m_muted.store(muted);
    apply_music_volume();
}

void AudioSystem::apply_music_volume() {
#ifdef _WIN32
    const int volume = m_muted.load() ? 0 : static_cast<int>(std::lround(m_music_volume.load() * 1000.0f));
    wchar_t cmd[96];
    swprintf_s(cmd, L"setaudio necro_user_music volume to %d", volume);
    mciSendStringW(cmd, nullptr, 0, nullptr);
#endif
}

bool AudioSystem::choose_music_file() {
#ifdef _WIN32
    wchar_t path[MAX_PATH * 4] = {};
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.lpstrFile = path;
    ofn.nMaxFile = static_cast<DWORD>(sizeof(path) / sizeof(path[0]));
    ofn.lpstrFilter = L"Музыка (*.mp3;*.wav;*.wma;*.mid)\0*.mp3;*.wav;*.wma;*.mid\0Все файлы (*.*)\0*.*\0";
    ofn.nFilterIndex = 1;
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
    if (!GetOpenFileNameW(&ofn)) return false;
    mciSendStringW(L"stop necro_user_music", nullptr, 0, nullptr);
    mciSendStringW(L"close necro_user_music", nullptr, 0, nullptr);
    std::wstring cmd = L"open \"";
    cmd += path;
    cmd += L"\" alias necro_user_music";
    if (mciSendStringW(cmd.c_str(), nullptr, 0, nullptr) != 0) {
        m_music_file_name = "Не удалось открыть файл";
        return false;
    }
    if (mciSendStringW(L"play necro_user_music repeat", nullptr, 0, nullptr) != 0) {
        mciSendStringW(L"close necro_user_music", nullptr, 0, nullptr);
        m_music_file_name = "Формат файла не поддерживается";
        return false;
    }
    const wchar_t* base = wcsrchr(path, L'\\');
    if (!base) base = wcsrchr(path, L'/');
    base = base ? base + 1 : path;
    const int n = WideCharToMultiByte(CP_UTF8, 0, base, -1, nullptr, 0, nullptr, nullptr);
    if (n > 1) {
        std::string name(static_cast<size_t>(n), '\0');
        WideCharToMultiByte(CP_UTF8, 0, base, -1, name.data(), n, nullptr, nullptr);
        name.resize(static_cast<size_t>(n - 1));
        m_music_file_name = name;
    }
    apply_music_volume();
    return true;
#else
    return false;
#endif
}

void AudioSystem::push_voice(const SfxVoice& v) {
    std::lock_guard<std::mutex> lock(m_sfx_mutex);
    if (m_active_sfx.size() >= 22) {
        m_active_sfx.erase(m_active_sfx.begin());
    }
    SfxVoice copy = v;
    copy.dur = std::max(0.015f, copy.dur);
    copy.t = 0.0f;
    copy.phase = 0.0f;
    copy.lp_state = 0.0f;
    m_active_sfx.push_back(copy);
}

void AudioSystem::play_tone(float f0, float f1, float dur, float amp) {
    SfxVoice v;
    v.f0 = f0;
    v.f1 = f1;
    v.dur = dur;
    v.amp = amp;
    v.wave = SfxWave::Triangle;
    v.harm2 = 0.18f;
    v.env_decay = 1.4f;
    push_voice(v);
}

void AudioSystem::play_ui_click() {
    SfxVoice v1;
    v1.f0 = 740.0f;
    v1.f1 = 520.0f;
    v1.dur = 0.045f;
    v1.amp = 0.13f;
    v1.wave = SfxWave::Triangle;
    v1.env_decay = 2.2f;
    v1.noise_mix = 0.12f;
    v1.lp_alpha = 0.55f;
    push_voice(v1);
}

void AudioSystem::play_cast() {
    SfxVoice whoosh;
    whoosh.f0 = 260.0f;
    whoosh.f1 = 580.0f;
    whoosh.dur = 0.18f;
    whoosh.amp = 0.16f;
    whoosh.wave = SfxWave::Triangle;
    whoosh.harm2 = 0.25f;
    whoosh.noise_mix = 0.35f;
    whoosh.lp_alpha = 0.32f;
    whoosh.pitch_curve = 1.4f;
    push_voice(whoosh);

    SfxVoice chime;
    chime.f0 = 520.0f;
    chime.f1 = 780.0f;
    chime.dur = 0.14f;
    chime.delay = 0.04f;
    chime.amp = 0.11f;
    chime.wave = SfxWave::Sine;
    chime.pan = 0.15f;
    push_voice(chime);
}

void AudioSystem::play_skull_cast() {
    if (play_custom_sound("necromancer.skull_cast")) return;
    SfxVoice air;
    air.f0 = 420.0f;
    air.f1 = 960.0f;
    air.dur = 0.17f;
    air.amp = 0.16f;
    air.wave = SfxWave::Sine;
    air.harm2 = 0.25f;
    air.noise_mix = 0.42f;
    air.lp_alpha = 0.46f;
    air.pitch_curve = 1.6f;
    air.pan = -0.15f;
    push_voice(air);

    SfxVoice frost;
    frost.f0 = 880.0f;
    frost.f1 = 620.0f;
    frost.dur = 0.15f;
    frost.delay = 0.03f;
    frost.amp = 0.12f;
    frost.wave = SfxWave::Triangle;
    frost.harm2 = 0.30f;
    frost.env_decay = 1.8f;
    frost.pan = 0.18f;
    push_voice(frost);
}

void AudioSystem::play_skull_impact(bool is_crit) {
    if (play_custom_sound("necromancer.skull_impact")) return;
    SfxVoice thud;
    thud.f0 = is_crit ? 190.0f : 165.0f;
    thud.f1 = 48.0f;
    thud.dur = is_crit ? 0.20f : 0.16f;
    thud.amp = is_crit ? 0.28f : 0.22f;
    thud.wave = SfxWave::Sine;
    thud.pitch_curve = 0.32f;
    thud.env_decay = 1.7f;
    thud.noise_mix = 0.38f;
    thud.lp_alpha = 0.28f;
    push_voice(thud);

    SfxVoice shatter;
    shatter.f0 = is_crit ? 1120.0f : 780.0f;
    shatter.f1 = 360.0f;
    shatter.dur = is_crit ? 0.22f : 0.14f;
    shatter.amp = is_crit ? 0.18f : 0.13f;
    shatter.wave = SfxWave::Triangle;
    shatter.harm2 = 0.40f;
    shatter.noise_mix = 0.45f;
    shatter.lp_alpha = 0.62f;
    shatter.env_decay = 2.0f;
    shatter.pan = 0.12f;
    push_voice(shatter);

    if (is_crit) {
        SfxVoice ring;
        ring.f0 = 1320.0f;
        ring.f1 = 1760.0f;
        ring.dur = 0.20f;
        ring.delay = 0.025f;
        ring.amp = 0.14f;
        ring.wave = SfxWave::Sine;
        ring.env_decay = 2.1f;
        ring.pan = -0.18f;
        push_voice(ring);
    }
}

void AudioSystem::play_bone_blast() {
    if (play_custom_sound("necromancer.bone_blast")) return;
    SfxVoice boom;
    boom.f0 = 165.0f;
    boom.f1 = 38.0f;
    boom.dur = 0.36f;
    boom.amp = 0.34f;
    boom.wave = SfxWave::Sine;
    boom.harm2 = 0.25f;
    boom.pitch_curve = 0.28f;
    boom.env_decay = 1.35f;
    boom.noise_mix = 0.55f;
    boom.lp_alpha = 0.22f;
    push_voice(boom);

    SfxVoice crack;
    crack.f0 = 640.0f;
    crack.f1 = 190.0f;
    crack.dur = 0.24f;
    crack.delay = 0.02f;
    crack.amp = 0.20f;
    crack.wave = SfxWave::SoftSquare;
    crack.noise_mix = 0.50f;
    crack.lp_alpha = 0.48f;
    crack.env_decay = 1.9f;
    crack.pan = -0.20f;
    push_voice(crack);

    SfxVoice bone_rattle;
    bone_rattle.f0 = 960.0f;
    bone_rattle.f1 = 440.0f;
    bone_rattle.dur = 0.16f;
    bone_rattle.delay = 0.06f;
    bone_rattle.amp = 0.13f;
    bone_rattle.wave = SfxWave::Triangle;
    bone_rattle.harm2 = 0.35f;
    bone_rattle.pan = 0.22f;
    push_voice(bone_rattle);
}

void AudioSystem::play_curse_cast() {
    SfxVoice drone_a;
    drone_a.f0 = 233.0f;
    drone_a.f1 = 155.0f;
    drone_a.dur = 0.38f;
    drone_a.amp = 0.18f;
    drone_a.wave = SfxWave::Saw;
    drone_a.lp_alpha = 0.20f;
    drone_a.noise_mix = 0.30f;
    drone_a.env_decay = 1.3f;
    drone_a.pan = -0.25f;
    push_voice(drone_a);

    SfxVoice drone_b;
    drone_b.f0 = 330.0f; // eerie tritone above ~233
    drone_b.f1 = 220.0f;
    drone_b.dur = 0.36f;
    drone_b.delay = 0.04f;
    drone_b.amp = 0.15f;
    drone_b.wave = SfxWave::Triangle;
    drone_b.harm2 = 0.30f;
    drone_b.lp_alpha = 0.28f;
    drone_b.pan = 0.25f;
    push_voice(drone_b);
}

void AudioSystem::play_corpse_explosion() {
    SfxVoice blast;
    blast.f0 = 140.0f;
    blast.f1 = 34.0f;
    blast.dur = 0.44f;
    blast.amp = 0.36f;
    blast.wave = SfxWave::SoftSquare;
    blast.pitch_curve = 0.25f;
    blast.env_decay = 1.25f;
    blast.noise_mix = 0.65f;
    blast.lp_alpha = 0.19f;
    push_voice(blast);

    SfxVoice crunch;
    crunch.f0 = 480.0f;
    crunch.f1 = 110.0f;
    crunch.dur = 0.28f;
    crunch.delay = 0.03f;
    crunch.amp = 0.21f;
    crunch.wave = SfxWave::Saw;
    crunch.noise_mix = 0.55f;
    crunch.lp_alpha = 0.42f;
    crunch.env_decay = 1.8f;
    push_voice(crunch);
}

void AudioSystem::play_death_grip() {
    SfxVoice chain;
    chain.f0 = 920.0f;
    chain.f1 = 420.0f;
    chain.dur = 0.14f;
    chain.amp = 0.16f;
    chain.wave = SfxWave::SoftSquare;
    chain.harm2 = 0.45f;
    chain.noise_mix = 0.35f;
    chain.lp_alpha = 0.65f;
    chain.pan = -0.2f;
    push_voice(chain);

    SfxVoice yank;
    yank.f0 = 280.0f;
    yank.f1 = 95.0f;
    yank.dur = 0.26f;
    yank.delay = 0.05f;
    yank.amp = 0.24f;
    yank.wave = SfxWave::Saw;
    yank.lp_alpha = 0.26f;
    yank.pitch_curve = 0.4f;
    yank.noise_mix = 0.40f;
    yank.pan = 0.2f;
    push_voice(yank);
}

void AudioSystem::play_blood_frenzy() {
    SfxVoice horn1;
    horn1.f0 = 146.8f;
    horn1.f1 = 220.0f;
    horn1.dur = 0.42f;
    horn1.amp = 0.22f;
    horn1.wave = SfxWave::Saw;
    horn1.harm2 = 0.35f;
    horn1.lp_alpha = 0.26f;
    horn1.pitch_curve = 0.6f;
    horn1.pan = -0.2f;
    push_voice(horn1);

    SfxVoice horn2;
    horn2.f0 = 220.0f;
    horn2.f1 = 293.6f;
    horn2.dur = 0.36f;
    horn2.delay = 0.06f;
    horn2.amp = 0.18f;
    horn2.wave = SfxWave::Saw;
    horn2.lp_alpha = 0.30f;
    horn2.pan = 0.2f;
    push_voice(horn2);
}

void AudioSystem::play_dark_heal() {
    static constexpr float notes[3] = {392.0f, 493.88f, 587.33f};
    for (int i = 0; i < 3; ++i) {
        SfxVoice v;
        v.f0 = notes[i];
        v.f1 = notes[i] * 1.04f;
        v.dur = 0.24f;
        v.delay = static_cast<float>(i) * 0.055f;
        v.amp = 0.15f;
        v.wave = SfxWave::Sine;
        v.harm2 = 0.20f;
        v.env_decay = 1.6f;
        v.pan = (i == 0) ? -0.22f : ((i == 2) ? 0.22f : 0.0f);
        push_voice(v);
    }
}

void AudioSystem::play_bone_shield() {
    SfxVoice plate;
    plate.f0 = 240.0f;
    plate.f1 = 380.0f;
    plate.dur = 0.22f;
    plate.amp = 0.20f;
    plate.wave = SfxWave::Triangle;
    plate.harm2 = 0.45f;
    plate.noise_mix = 0.25f;
    plate.lp_alpha = 0.45f;
    push_voice(plate);

    SfxVoice lock;
    lock.f0 = 620.0f;
    lock.f1 = 440.0f;
    lock.dur = 0.18f;
    lock.delay = 0.05f;
    lock.amp = 0.15f;
    lock.wave = SfxWave::Sine;
    lock.harm2 = 0.30f;
    push_voice(lock);
}

void AudioSystem::play_staff_hit(bool is_crit) {
    const float jitter = static_cast<float>((m_hit_variation++ % 5) - 2) * 0.06f;
    SfxVoice swing;
    swing.f0 = (195.0f + jitter * 120.0f);
    swing.f1 = 62.0f;
    swing.dur = is_crit ? 0.18f : 0.14f;
    swing.amp = is_crit ? 0.28f : 0.22f;
    swing.wave = SfxWave::Triangle;
    swing.pitch_curve = 0.30f;
    swing.env_decay = 1.8f;
    swing.noise_mix = 0.48f;
    swing.lp_alpha = is_crit ? 0.42f : 0.32f;
    swing.pan = (m_hit_variation % 2 == 0) ? -0.14f : 0.14f;
    push_voice(swing);

    if (is_crit) {
        SfxVoice crit_ping;
        crit_ping.f0 = 880.0f;
        crit_ping.f1 = 1240.0f;
        crit_ping.dur = 0.16f;
        crit_ping.amp = 0.15f;
        crit_ping.wave = SfxWave::Sine;
        crit_ping.env_decay = 2.1f;
        push_voice(crit_ping);
    }
}

void AudioSystem::play_bolt_shot() {
    const float jitter = static_cast<float>((m_hit_variation++ % 4) - 1) * 0.05f;
    SfxVoice twang;
    twang.f0 = 540.0f * (1.0f + jitter);
    twang.f1 = 210.0f;
    twang.dur = 0.10f;
    twang.amp = 0.14f;
    twang.wave = SfxWave::Triangle;
    twang.pitch_curve = 0.45f;
    twang.noise_mix = 0.30f;
    twang.lp_alpha = 0.52f;
    twang.env_decay = 2.2f;
    push_voice(twang);
}

void AudioSystem::play_minion_hit(bool ranged) {
    const float jitter = static_cast<float>((m_hit_variation++ % 5) - 2) * 0.07f;
    SfxVoice v;
    if (ranged) {
        v.f0 = 420.0f * (1.0f + jitter);
        v.f1 = 150.0f;
        v.dur = 0.09f;
        v.amp = 0.12f;
        v.wave = SfxWave::Triangle;
        v.noise_mix = 0.35f;
        v.lp_alpha = 0.48f;
    } else {
        v.f0 = 175.0f * (1.0f + jitter);
        v.f1 = 64.0f;
        v.dur = 0.11f;
        v.amp = 0.15f;
        v.wave = SfxWave::Sine;
        v.pitch_curve = 0.35f;
        v.noise_mix = 0.45f;
        v.lp_alpha = 0.30f;
    }
    v.env_decay = 2.0f;
    v.pan = (m_hit_variation % 2 == 0) ? -0.18f : 0.18f;
    push_voice(v);
}

void AudioSystem::play_enemy_hit() {
    const float jitter = static_cast<float>((m_hit_variation++ % 3) - 1) * 0.08f;
    SfxVoice v;
    v.f0 = 135.0f * (1.0f + jitter);
    v.f1 = 55.0f;
    v.dur = 0.10f;
    v.amp = 0.13f;
    v.wave = SfxWave::SoftSquare;
    v.pitch_curve = 0.38f;
    v.noise_mix = 0.30f;
    v.lp_alpha = 0.24f;
    v.env_decay = 2.2f;
    push_voice(v);
}

void AudioSystem::play_enemy_death(bool is_boss) {
    SfxVoice fall;
    fall.f0 = is_boss ? 190.0f : 260.0f;
    fall.f1 = is_boss ? 42.0f : 65.0f;
    fall.dur = is_boss ? 0.46f : 0.24f;
    fall.amp = is_boss ? 0.28f : 0.18f;
    fall.wave = SfxWave::Saw;
    fall.lp_alpha = 0.24f;
    fall.noise_mix = 0.45f;
    fall.pitch_curve = 0.55f;
    fall.env_decay = 1.5f;
    push_voice(fall);

    if (is_boss) {
        SfxVoice chime;
        chime.f0 = 440.0f;
        chime.f1 = 660.0f;
        chime.dur = 0.32f;
        chime.delay = 0.12f;
        chime.amp = 0.18f;
        chime.wave = SfxWave::Triangle;
        chime.harm2 = 0.3f;
        push_voice(chime);
    }
}

void AudioSystem::play_summon() {
    SfxVoice portal;
    portal.f0 = 110.0f;
    portal.f1 = 235.0f;
    portal.dur = 0.26f;
    portal.amp = 0.20f;
    portal.wave = SfxWave::Saw;
    portal.lp_alpha = 0.24f;
    portal.noise_mix = 0.30f;
    portal.pitch_curve = 1.25f;
    push_voice(portal);

    SfxVoice bone;
    bone.f0 = 540.0f;
    bone.f1 = 380.0f;
    bone.dur = 0.14f;
    bone.delay = 0.08f;
    bone.amp = 0.14f;
    bone.wave = SfxWave::Triangle;
    bone.harm2 = 0.35f;
    bone.pan = 0.15f;
    push_voice(bone);
}

void AudioSystem::play_loot() {
    static constexpr float notes[2] = {659.25f, 987.77f};
    for (int i = 0; i < 2; ++i) {
        SfxVoice v;
        v.f0 = notes[i];
        v.f1 = notes[i] * 1.03f;
        v.dur = 0.15f;
        v.delay = static_cast<float>(i) * 0.06f;
        v.amp = 0.17f;
        v.wave = SfxWave::Triangle;
        v.harm2 = 0.25f;
        v.env_decay = 1.8f;
        v.pan = (i == 0) ? -0.15f : 0.15f;
        push_voice(v);
    }
}

void AudioSystem::play_level_up() {
    static constexpr float notes[4] = {392.0f, 493.88f, 587.33f, 783.99f};
    for (int i = 0; i < 4; ++i) {
        SfxVoice v;
        v.f0 = notes[i];
        v.f1 = notes[i] * 1.02f;
        v.dur = 0.28f;
        v.delay = static_cast<float>(i) * 0.07f;
        v.amp = 0.17f;
        v.wave = SfxWave::Triangle;
        v.harm2 = 0.30f;
        v.env_decay = 1.3f;
        v.pan = (i % 2 == 0) ? -0.20f : 0.20f;
        push_voice(v);
    }
}

void AudioSystem::play_fishing_cast() {
    if (play_custom_sound("fishing.cast")) return;
    SfxVoice swish;
    swish.f0 = 320.0f;
    swish.f1 = 860.0f;
    swish.dur = 0.20f;
    swish.amp = 0.16f;
    swish.wave = SfxWave::Triangle;
    swish.noise_mix = 0.45f;
    swish.lp_alpha = 0.48f;
    swish.pitch_curve = 1.5f;
    push_voice(swish);

    SfxVoice plop;
    plop.f0 = 540.0f;
    plop.f1 = 220.0f;
    plop.dur = 0.12f;
    plop.delay = 0.16f;
    plop.amp = 0.18f;
    plop.wave = SfxWave::Sine;
    plop.pitch_curve = 0.45f;
    push_voice(plop);
}

void AudioSystem::play_water_splash() {
    SfxVoice splash;
    splash.f0 = 420.0f;
    splash.f1 = 150.0f;
    splash.dur = 0.22f;
    splash.amp = 0.16f;
    splash.wave = SfxWave::Sine;
    splash.noise_mix = 0.72f;
    splash.lp_alpha = 0.34f;
    splash.env_decay = 1.6f;
    push_voice(splash);

    SfxVoice bubble;
    bubble.f0 = 620.0f;
    bubble.f1 = 920.0f;
    bubble.dur = 0.09f;
    bubble.delay = 0.04f;
    bubble.amp = 0.12f;
    bubble.wave = SfxWave::Sine;
    push_voice(bubble);
}

void AudioSystem::play_fishing_bite() {
    if (play_custom_sound("fishing.bite")) return;
    play_water_splash();
    static constexpr float notes[2] = {880.0f, 1174.66f};
    for (int i = 0; i < 2; ++i) {
        SfxVoice ping;
        ping.f0 = notes[i];
        ping.f1 = notes[i] * 1.04f;
        ping.dur = 0.14f;
        ping.delay = static_cast<float>(i) * 0.07f;
        ping.amp = 0.19f;
        ping.wave = SfxWave::Triangle;
        ping.harm2 = 0.28f;
        ping.env_decay = 2.0f;
        push_voice(ping);
    }
}

void AudioSystem::play_fishing_hook() {
    if (play_custom_sound("fishing.hook")) return;
    play_tone(520.0f, 190.0f, 0.12f, 0.16f);
}

void AudioSystem::play_fishing_reel() {
    if (play_custom_sound("fishing.reel")) return;
    play_tone(280.0f, 640.0f, 0.16f, 0.14f);
}

void AudioSystem::play_raft_move() {
    if (play_custom_sound("raft.move")) return;
    play_water_splash();
}

void AudioSystem::play_fishing_catch() {
    if (play_custom_sound("fishing.catch")) return;
    play_water_splash();
    static constexpr float notes[3] = {523.25f, 659.25f, 1046.50f};
    for (int i = 0; i < 3; ++i) {
        SfxVoice chime;
        chime.f0 = notes[i];
        chime.f1 = notes[i] * 1.02f;
        chime.dur = 0.20f;
        chime.delay = static_cast<float>(i) * 0.055f;
        chime.amp = 0.18f;
        chime.wave = SfxWave::Triangle;
        chime.harm2 = 0.24f;
        chime.env_decay = 1.6f;
        chime.pan = (i == 0) ? -0.15f : ((i == 2) ? 0.15f : 0.0f);
        push_voice(chime);
    }
}

void AudioSystem::synthesize_frames(int16_t* stereo_pcm, int num_frames) {
    const bool muted = m_muted.load();
    const float s_vol = muted ? 0.0f : m_sfx_volume.load();
    const float f_step = 1.0f / static_cast<float>(AUDIO_SAMPLE_RATE);

    std::lock_guard<std::mutex> lock(m_sfx_mutex);
    for (int i = 0; i < num_frames; ++i) {
        // Xorshift32 white noise [-1..1]
        m_noise_rng ^= m_noise_rng << 13;
        m_noise_rng ^= m_noise_rng >> 17;
        m_noise_rng ^= m_noise_rng << 5;
        const float white = (static_cast<float>(m_noise_rng & 0xFFFFu) / 32767.5f) - 1.0f;

        float out_l = 0.0f;
        float out_r = 0.0f;

        for (int j = static_cast<int>(m_active_sfx.size()) - 1; j >= 0; --j) {
            SfxVoice& v = m_active_sfx[static_cast<size_t>(j)];
            if (v.delay > 0.0f) {
                v.delay -= f_step;
                continue;
            }
            if (v.t >= v.dur) {
                m_active_sfx.erase(m_active_sfx.begin() + j);
                continue;
            }
            const float k = clampf(v.t / v.dur, 0.0f, 1.0f);
            const float pk = (v.pitch_curve == 1.0f) ? k : std::pow(k, v.pitch_curve);
            const float freq = lerpf(v.f0, v.f1, pk);
            const float attack = clampf(v.t / 0.005f, 0.0f, 1.0f);
            const float decay = std::pow(std::max(0.0f, 1.0f - k), v.env_decay);
            const float amp = v.amp * attack * decay;

            v.phase += freq * f_step;
            if (v.phase >= 1024.0f) v.phase -= std::floor(v.phase);
            v.t += f_step;

            float sig = sample_wave(v.wave, v.phase);
            if (v.harm2 > 0.0f) {
                sig += v.harm2 * sample_wave(SfxWave::Sine, v.phase * 2.0f);
                sig /= (1.0f + v.harm2);
            }

            if (v.noise_mix > 0.0f) {
                v.lp_state += v.lp_alpha * (white - v.lp_state);
                sig = lerpf(sig, v.lp_state, v.noise_mix);
            } else if (v.lp_alpha < 0.99f) {
                v.lp_state += v.lp_alpha * (sig - v.lp_state);
                sig = v.lp_state;
            }

            const float val = sig * amp;
            const float gain_l = 1.0f - std::max(0.0f, v.pan) * 0.45f;
            const float gain_r = 1.0f - std::max(0.0f, -v.pan) * 0.45f;
            out_l += val * gain_l;
            out_r += val * gain_r;
        }

        out_l = std::tanh(out_l * 1.15f) * 0.85f * s_vol;
        out_r = std::tanh(out_r * 1.15f) * 0.85f * s_vol;
        stereo_pcm[i * 2 + 0] = static_cast<int16_t>(clampf(out_l, -0.95f, 0.95f) * 32760.0f);
        stereo_pcm[i * 2 + 1] = static_cast<int16_t>(clampf(out_r, -0.95f, 0.95f) * 32760.0f);
    }
}

} // namespace necro
