#include "AudioSystem.hpp"
#include "Common.hpp"
#include "GameHUD.hpp"
#include "GameWorld.hpp"

#include <chrono>
#include <cstdio>
#include <thread>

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

namespace {

void ensure_assets_working_directory() {
#ifdef _WIN32
    wchar_t exe_path[MAX_PATH] = {};
    const DWORD len = GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) return;

    std::wstring dir(exe_path, len);
    const size_t slash = dir.find_last_of(L"\\/");
    if (slash == std::wstring::npos) return;
    dir.resize(slash);

    auto has_assets = [](const std::wstring& base) -> bool {
        const std::wstring probe = base + L"\\assets\\ui\\font\\font_ru_14.xml";
        const DWORD attrs = GetFileAttributesW(probe.c_str());
        return attrs != INVALID_FILE_ATTRIBUTES && !(attrs & FILE_ATTRIBUTE_DIRECTORY);
    };

    if (has_assets(dir)) {
        SetCurrentDirectoryW(dir.c_str());
        return;
    }

    // Check up to 2 parent directories when launched from IDE build/Release folder
    std::wstring cur = dir;
    for (int i = 0; i < 2; ++i) {
        const size_t pslash = cur.find_last_of(L"\\/");
        if (pslash == std::wstring::npos) break;
        cur.resize(pslash);
        if (has_assets(cur)) {
            SetCurrentDirectoryW(cur.c_str());
            return;
        }
    }
    SetCurrentDirectoryW(dir.c_str());
#endif
}

} // namespace

#ifdef _WIN32
int WINAPI WinMain(HINSTANCE, HINSTANCE, LPSTR, int)
#else
int main()
#endif
{
    ensure_assets_working_directory();

#ifdef _WIN32
    timeBeginPeriod(1);
#endif

    irr::SIrrlichtCreationParameters params;
    params.DriverType = irr::video::EDT_DIRECT3D9;
    params.WindowSize = irr::core::dimension2du(1280, 720);
    params.Bits = 32;
    params.ZBufferBits = 24;
    params.Fullscreen = false;
    params.Stencilbuffer = false;
    params.Vsync = false;
    params.AntiAlias = 0;

    irr::IrrlichtDevice* device = irr::createDeviceEx(params);
    if (!device) {
        params.DriverType = irr::video::EDT_OPENGL;
        device = irr::createDeviceEx(params);
    }
    if (!device) {
#ifdef _WIN32
        timeEndPeriod(1);
#endif
        return 1;
    }

    device->setResizable(true);
    device->setWindowCaption(necro::to_irr_wstr("Некромант: Повелитель Плети — Irrlicht Direct3D 9").c_str());

    irr::video::IVideoDriver* driver = device->getVideoDriver();
    irr::scene::ISceneManager* smgr = device->getSceneManager();

    if (driver) {
        driver->setTextureCreationFlag(irr::video::ETCF_ALWAYS_32_BIT, true);
    }

    necro::AudioSystem audio;
    audio.init();

    necro::GameWorld world(device, &audio);
    world.init();

    necro::GameHUD hud(device, &world, &audio);
    hud.init();
    device->setEventReceiver(&hud);

    auto prev_clock = std::chrono::steady_clock::now();
    irr::s32 last_fps_title = -1;
    double title_timer = 0.0;

    const irr::video::SColor sky_bg(255, 118, 134, 152);

    while (device->run()) {
        const auto frame_start = std::chrono::steady_clock::now();
        float delta = std::chrono::duration<float>(frame_start - prev_clock).count();
        prev_clock = frame_start;
        delta = necro::clampf(delta, 0.0005f, 0.05f);

        if (device->isWindowActive()) {
            audio.update(delta);
            world.update(delta, hud.get_keybinds(), hud.get_key_down_state(), hud.is_ui_blocking_world());
            hud.update(delta);

            if (driver && smgr) {
                driver->beginScene(true, true, sky_bg);
                smgr->drawAll();
                hud.render();
                driver->endScene();

                title_timer += delta;
                if (title_timer >= 0.4) {
                    title_timer = 0.0;
                    const irr::s32 fps = driver->getFPS();
                    if (fps != last_fps_title) {
                        last_fps_title = fps;
                        char title_buf[160];
                        std::snprintf(title_buf, sizeof(title_buf),
                                      "Некромант: Повелитель Плети (Irrlicht D3D9) | FPS: %d | Примитивы: %u | Армия: %d",
                                      fps, driver->getPrimitiveCountDrawn(), world.get_army_count());
                        device->setWindowCaption(necro::to_irr_wstr(title_buf).c_str());
                    }
                }
            }
        } else {
            device->yield();
        }

        const int fps_lim = hud.get_fps_limit();
        if (fps_lim > 0) {
            const auto target_dur = std::chrono::duration<double>(1.0 / static_cast<double>(fps_lim));
            const auto elapsed = std::chrono::steady_clock::now() - frame_start;
            if (elapsed < target_dur) {
                const auto rem_ms = std::chrono::duration_cast<std::chrono::milliseconds>(target_dur - elapsed).count();
                if (rem_ms > 1) {
                    std::this_thread::sleep_for(std::chrono::milliseconds(rem_ms - 1));
                }
            }
        }
    }

    device->setEventReceiver(nullptr);
    audio.shutdown();
    device->drop();

#ifdef _WIN32
    timeEndPeriod(1);
#endif
    return 0;
}
