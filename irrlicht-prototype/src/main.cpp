#include <irrlicht.h>

#include <cstdio>
#include <vector>

using namespace irr;

int main() {
    SIrrlichtCreationParameters params;
    params.DriverType = video::EDT_DIRECT3D9;
    params.WindowSize = core::dimension2du(1280, 720);
    params.Bits = 32;
    params.ZBufferBits = 16;
    params.Fullscreen = false;
    params.Stencilbuffer = false;
    params.Vsync = false;
    params.AntiAlias = 0;
    params.EventReceiver = nullptr;

    IrrlichtDevice* device = createDeviceEx(params);
    if (!device) {
        std::fprintf(stderr,
            "Could not create the Direct3D 9 device. "
            "Check that the linked Irrlicht build includes D3D9 support.\n");
        return 1;
    }

    device->setWindowCaption(L"Necromancer — Irrlicht / Direct3D 9 prototype");
    device->getCursorControl()->setVisible(false);

    video::IVideoDriver* driver = device->getVideoDriver();
    scene::ISceneManager* smgr = device->getSceneManager();

    // Simple untextured ground: deliberately cheap geometry for the first test.
    scene::ISceneNode* ground = smgr->addCubeSceneNode(
        1.0f, nullptr, -1, core::vector3df(0.0f, -1.0f, 0.0f),
        core::vector3df(0.0f, 0.0f, 0.0f),
        core::vector3df(220.0f, 2.0f, 220.0f));
    if (ground) {
        ground->setMaterialFlag(video::EMF_LIGHTING, false);
        ground->setMaterialFlag(video::EMF_BACK_FACE_CULLING, false);
        ground->getMaterial(0).DiffuseColor = video::SColor(255, 65, 75, 62);
    }

    // Placeholder units. Later benchmark stages will replace these with
    // shared animated meshes and instanced/batched rendering where possible.
    constexpr int unitCount = 30;
    std::vector<scene::ISceneNode*> units;
    units.reserve(unitCount);

    for (int i = 0; i < unitCount; ++i) {
        const int row = i / 6;
        const int col = i % 6;
        auto* unit = smgr->addCubeSceneNode(
            1.0f, nullptr, -1,
            core::vector3df(static_cast<f32>(col) * 5.0f - 12.5f,
                            1.0f,
                            static_cast<f32>(row) * 5.0f + 12.0f),
            core::vector3df(0.0f, 0.0f, 0.0f),
            core::vector3df(1.2f, 2.0f, 1.2f));
        if (unit) {
            unit->setMaterialFlag(video::EMF_LIGHTING, false);
            unit->getMaterial(0).DiffuseColor =
                video::SColor(255, 105, 115, 145);
            units.push_back(unit);
        }
    }

    scene::ICameraSceneNode* camera = smgr->addCameraSceneNodeFPS(
        nullptr, 100.0f, 0.5f);
    if (camera) {
        camera->setPosition(core::vector3df(0.0f, 8.0f, -28.0f));
        camera->setTarget(core::vector3df(0.0f, 0.0f, 10.0f));
        camera->setFarValue(500.0f);
    }

    u32 lastCaptionUpdate = device->getTimer()->getTime();
    while (device->run()) {
        if (device->isWindowActive()) {
            driver->beginScene(true, true, video::SColor(255, 92, 125, 155));
            smgr->drawAll();
            driver->endScene();
        }

        const u32 now = device->getTimer()->getTime();
        if (now - lastCaptionUpdate >= 500) {
            const s32 fps = driver->getFPS();
            core::stringw caption = L"Necromancer Irrlicht D3D9 | FPS: ";
            caption += core::stringw(fps);
            caption += L" | Units: ";
            caption += core::stringw(static_cast<s32>(units.size()));
            caption += L" | Primitives: ";
            caption += core::stringw(static_cast<s32>(driver->getPrimitiveCountDrawn()));
            device->setWindowCaption(caption.c_str());
            lastCaptionUpdate = now;
        }
    }

    device->drop();
    return 0;
}
