#include "AudioSystem.hpp"
#include "Common.hpp"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <string>
#include <cwchar>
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

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <mmsystem.h>
#endif

namespace necro {

namespace {
constexpr int AUDIO_SAMPLE_RATE = 22050;
constexpr int AUDIO_BUF_FRAMES = 1024;
constexpr int AUDIO_NUM_BUFS = 4;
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
    mciSendStringW(L"stop necro_user_music",nullptr,0,nullptr);
    mciSendStringW(L"close necro_user_music",nullptr,0,nullptr);
#endif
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

void AudioSystem::set_music_volume(float v) {
    m_music_volume.store(clampf(v, 0.0f, 1.0f));
    apply_music_volume();
}

void AudioSystem::set_sfx_volume(float v) {
    m_sfx_volume.store(clampf(v, 0.0f, 1.0f));
}

void AudioSystem::set_muted(bool muted) {
    m_muted.store(muted); apply_music_volume();
}
void AudioSystem::apply_music_volume() {
#ifdef _WIN32
    const int volume=m_muted.load()?0:static_cast<int>(std::lround(m_music_volume.load()*1000.0f));
    wchar_t cmd[96]; swprintf_s(cmd,L"setaudio necro_user_music volume to %d",volume);
    mciSendStringW(cmd,nullptr,0,nullptr);
#endif
}
bool AudioSystem::choose_music_file() {
#ifdef _WIN32
    wchar_t path[MAX_PATH*4]={}; OPENFILENAMEW ofn{};
    ofn.lStructSize=sizeof(ofn); ofn.lpstrFile=path; ofn.nMaxFile=static_cast<DWORD>(sizeof(path)/sizeof(path[0]));
    ofn.lpstrFilter=L"Музыка (*.mp3;*.wav;*.wma;*.mid)\0*.mp3;*.wav;*.wma;*.mid\0Все файлы (*.*)\0*.*\0";
    ofn.nFilterIndex=1; ofn.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
    if(!GetOpenFileNameW(&ofn)) return false;
    mciSendStringW(L"stop necro_user_music",nullptr,0,nullptr);
    mciSendStringW(L"close necro_user_music",nullptr,0,nullptr);
    std::wstring cmd=L"open \""; cmd+=path; cmd+=L"\" alias necro_user_music";
    if(mciSendStringW(cmd.c_str(),nullptr,0,nullptr)!=0){m_music_file_name="Не удалось открыть файл";return false;}
    if(mciSendStringW(L"play necro_user_music repeat",nullptr,0,nullptr)!=0){
        mciSendStringW(L"close necro_user_music",nullptr,0,nullptr);m_music_file_name="Формат файла не поддерживается";return false;}
    const wchar_t* base=wcsrchr(path,L'\\'); if(!base)base=wcsrchr(path,L'/'); base=base?base+1:path;
    const int n=WideCharToMultiByte(CP_UTF8,0,base,-1,nullptr,0,nullptr,nullptr);
    if(n>1){std::string name(static_cast<size_t>(n),'\0');WideCharToMultiByte(CP_UTF8,0,base,-1,name.data(),n,nullptr,nullptr);name.resize(static_cast<size_t>(n-1));m_music_file_name=name;}
    apply_music_volume(); return true;
#else
    return false;
#endif
}

void AudioSystem::play_tone(float f0, float f1, float dur, float amp) {
    std::lock_guard<std::mutex> lock(m_sfx_mutex);
    if (m_active_sfx.size() >= 10) {
        m_active_sfx.erase(m_active_sfx.begin());
    }
    SfxVoice v;
    v.f0 = f0;
    v.f1 = f1;
    v.dur = std::max(0.01f, dur);
    v.amp = amp;
    v.t = 0.0f;
    v.phase = 0.0f;
    m_active_sfx.push_back(v);
}

void AudioSystem::play_ui_click() { play_tone(640.0f, 480.0f, 0.06f, 0.15f); }
void AudioSystem::play_cast() { play_tone(240.0f, 560.0f, 0.18f, 0.22f); }
void AudioSystem::play_summon() { play_tone(150.0f, 290.0f, 0.22f, 0.20f); }
void AudioSystem::play_loot() { play_tone(520.0f, 880.0f, 0.16f, 0.20f); }
void AudioSystem::play_level_up() { play_tone(330.0f, 660.0f, 0.28f, 0.24f); }

void AudioSystem::synthesize_frames(int16_t* stereo_pcm, int num_frames) {
    const bool muted = m_muted.load();
    const float m_vol = muted ? 0.0f : m_music_volume.load();
    const float s_vol = muted ? 0.0f : m_sfx_volume.load();
    const double step = 1.0 / static_cast<double>(AUDIO_SAMPLE_RATE);
    const float f_step = static_cast<float>(step);
    static constexpr double kRoots[4] = {110.0, 98.0, 87.31, 82.41};

    std::lock_guard<std::mutex> lock(m_sfx_mutex);
    for (int i = 0; i < num_frames; ++i) {
        const double music_s = 0.0;

        float sfx_s = 0.0f;
        for (int j = static_cast<int>(m_active_sfx.size()) - 1; j >= 0; --j) {
            SfxVoice& v = m_active_sfx[static_cast<size_t>(j)];
            if (v.t >= v.dur) {
                m_active_sfx.erase(m_active_sfx.begin() + j);
                continue;
            }
            const float k = v.t / v.dur;
            const float freq = lerpf(v.f0, v.f1, k);
            const float amp = v.amp * (1.0f - k);
            v.phase += freq * f_step;
            v.t += f_step;
            sfx_s += std::sin(v.phase * TAU_F) * amp;
        }
        sfx_s = clampf(sfx_s, -0.8f, 0.8f) * s_vol;

        const float combined = clampf(static_cast<float>(music_s) + sfx_s, -0.95f, 0.95f);
        const int16_t pcm = static_cast<int16_t>(combined * 32760.0f);
        stereo_pcm[i * 2 + 0] = pcm;
        stereo_pcm[i * 2 + 1] = pcm;
    }
}

} // namespace necro
