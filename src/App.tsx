import { useCallback, useEffect, useRef, useState } from 'react';
import { HudOverlay } from './components/HudOverlay';
import { soundSynth } from './scene/audio';
import {
  BASE_INVENTORY_SLOTS,
  DEFAULT_ACTION_SLOTS,
  MAX_EXTRA_BAG_SLOTS,
} from './scene/constants';
import { GameEngine } from './scene/GameEngine';
import {
  computeNecromancerStats,
  createDefaultEquipped,
  createDefaultTalents,
} from './scene/lootAndTalents';
import {
  AbilityId,
  ActionSlotConfig,
  AppMode,
  ArenaHudState,
  EquipSlotId,
  GraphicsQuality,
  InspectorState,
  InspectorSubjectId,
  LoadingState,
  MinimapSnapshot,
  TalentId,
} from './types/game';

const ACTION_SLOTS_STORAGE_KEY = 'gpu_city_action_slots_v2';

function loadSavedActionSlots(): ActionSlotConfig[] {
  try {
    const raw = localStorage.getItem(ACTION_SLOTS_STORAGE_KEY);
    if (!raw) return DEFAULT_ACTION_SLOTS;
    const parsed = JSON.parse(raw);
    if (
      Array.isArray(parsed) &&
      parsed.length === 10 &&
      parsed.every(
        (s) =>
          s &&
          typeof s === 'object' &&
          typeof s.slotIndex === 'number' &&
          typeof s.keyLabel === 'string' &&
          typeof s.customLabel === 'string' &&
          typeof s.abilityId === 'string'
      )
    ) {
      return parsed;
    }
  } catch {
    // ignore storage read errors
  }
  return DEFAULT_ACTION_SLOTS;
}

const DEFAULT_TALENTS = createDefaultTalents();
const DEFAULT_EQUIPPED = createDefaultEquipped();
const DEFAULT_STATS = computeNecromancerStats(DEFAULT_TALENTS, DEFAULT_EQUIPPED);

const INITIAL_ARENA: ArenaHudState = {
  playerHp: DEFAULT_STATS.maxHp,
  playerMaxHp: DEFAULT_STATS.maxHp,
  playerMana: DEFAULT_STATS.maxMana,
  playerMaxMana: DEFAULT_STATS.maxMana,
  playerLevel: 1,
  playerXp: 0,
  playerXpNext: 55,
  talentPoints: 0,
  talents: DEFAULT_TALENTS,
  stats: DEFAULT_STATS,
  equipped: DEFAULT_EQUIPPED,
  inventory: Array(BASE_INVENTORY_SLOTS + MAX_EXTRA_BAG_SLOTS).fill(null),
  baseSlots: BASE_INVENTORY_SLOTS,
  unlockedExtraSlots: 0,
  maxExtraSlots: MAX_EXTRA_BAG_SLOTS,
  playerState: 'Idle_Weapon',
  currentLevel: 0,
  currentZoneName: 'Безопасная зона (Святилище)',
  inSafeZone: true,
  mobsAlive: 0,
  miniBossesAlive: 0,
  bossesAlive: 0,
  defeatedCount: 0,
  bossesDefeated: 0,
  companions: [],
  target: null,
  spellCooldownPct: 0,
  summonCooldownPct: 0,
  abilityCooldowns: {},
  boneShieldTimer: 0,
  gameTimeHours: 9.5,
  lastLootText: null,
  levelUpBanner: null,
  gameOver: false,
};

const INITIAL_MINIMAP: MinimapSnapshot = {
  playerX: 0,
  playerZ: 0,
  playerYaw: 0,
  entities: [],
};

const INITIAL_INSPECTOR: InspectorState = {
  selectedSubject: 'necromancer',
  isSkeletalAsset: true,
  availableClips: [],
  activeClip: '',
  isPlaying: true,
  playbackSpeed: 1.0,
  showBones: false,
  boneCount: 0,
};

export function App() {
  const canvasMountRef = useRef<HTMLDivElement | null>(null);
  const engineRef = useRef<GameEngine | null>(null);

  const [mode, setMode] = useState<AppMode>('arena');
  const [quality, setQuality] = useState<GraphicsQuality>('low');
  const [fogEnabled, setFogEnabled] = useState<boolean>(() => {
    try {
      const saved = localStorage.getItem('gpu_city_fog_enabled');
      return saved === null ? true : saved === '1';
    } catch {
      return true;
    }
  });
  const [visibilityDistance, setVisibilityDistance] = useState<number>(() => {
    try {
      const saved = localStorage.getItem('gpu_city_visibility_distance');
      const num = saved ? parseInt(saved, 10) : 68;
      return Number.isFinite(num) ? Math.max(40, Math.min(200, num)) : 68;
    } catch {
      return 68;
    }
  });
  const [muted, setMuted] = useState(() => soundSynth.isMuted());
  const [musicVolume, setMusicVolume] = useState(() => soundSynth.getMusicVolume());
  const [sfxVolume, setSfxVolume] = useState(() => soundSynth.getSfxVolume());
  const [actionSlots, setActionSlots] = useState<ActionSlotConfig[]>(
    loadSavedActionSlots
  );
  const actionSlotsRef = useRef<ActionSlotConfig[]>(actionSlots);
  actionSlotsRef.current = actionSlots;

  const [talentsOpen, setTalentsOpen] = useState(false);
  const [inventoryOpen, setInventoryOpen] = useState(false);
  const [worldMapOpen, setWorldMapOpen] = useState(false);
  const [wowMenuOpen, setWowMenuOpen] = useState(false);
  const [contextLost, setContextLost] = useState(false);

  const modalOpenRef = useRef(false);
  modalOpenRef.current =
    talentsOpen || inventoryOpen || worldMapOpen || wowMenuOpen;

  const [loading, setLoading] = useState<LoadingState>({
    ready: false,
    progress: 0,
    loadedCount: 0,
    totalCount: 5,
    error: null,
  });
  const [arenaHud, setArenaHud] = useState<ArenaHudState>(INITIAL_ARENA);
  const arenaHudRef = useRef<ArenaHudState>(INITIAL_ARENA);
  const handleArenaHud = useCallback((nextState: ArenaHudState) => {
    // The engine emits a throttled HUD snapshot; avoid React renders when its values are unchanged.
    if (JSON.stringify(arenaHudRef.current) === JSON.stringify(nextState)) return;
    arenaHudRef.current = nextState;
    setArenaHud(nextState);
  }, []);
  const [minimap, setMinimap] = useState<MinimapSnapshot>(INITIAL_MINIMAP);
  const [inspectorHud, setInspectorHud] =
    useState<InspectorState>(INITIAL_INSPECTOR);

  useEffect(() => {
    try {
      localStorage.setItem(
        ACTION_SLOTS_STORAGE_KEY,
        JSON.stringify(actionSlots)
      );
    } catch {
      // ignore storage errors
    }
  }, [actionSlots]);

  useEffect(() => {
    const mount = canvasMountRef.current;
    if (!mount) return;

    let engine: GameEngine;
    try {
      engine = new GameEngine(mount, {
        onLoading: setLoading,
        onArenaHud: handleArenaHud,
        onInspectorHud: setInspectorHud,
        onMinimap: setMinimap,
        onContextLostChange: setContextLost,
      });
      engine.setFogEnabled(fogEnabled);
      engine.setVisibilityDistance(visibilityDistance);
      engineRef.current = engine;
    } catch (err) {
      const msg =
        err instanceof Error
          ? err.message
          : 'Не удалось инициализировать 3D-сцену WebGL.';
      setLoading({
        ready: false,
        progress: 0,
        loadedCount: 0,
        totalCount: 1,
        error: msg,
      });
      return;
    }

    const digitCodes = [
      'Digit1',
      'Digit2',
      'Digit3',
      'Digit4',
      'Digit5',
      'Digit6',
      'Digit7',
      'Digit8',
      'Digit9',
      'Digit0',
    ];

    const onKey = (e: KeyboardEvent) => {
      const target = e.target as HTMLElement | null;
      const isEditingText =
        target &&
        (target.tagName === 'INPUT' ||
          target.tagName === 'TEXTAREA' ||
          target.tagName === 'SELECT');

      if (e.code === 'Escape') {
        if (modalOpenRef.current) {
          setTalentsOpen(false);
          setInventoryOpen(false);
          setWorldMapOpen(false);
          setWowMenuOpen(false);
        } else {
          setWowMenuOpen(true);
        }
        return;
      }

      if (isEditingText) return;

      if (e.code === 'KeyT') {
        setTalentsOpen((prev) => !prev);
        setInventoryOpen(false);
        setWorldMapOpen(false);
        setWowMenuOpen(false);
      } else if (e.code === 'KeyI' || e.code === 'KeyC') {
        setInventoryOpen((prev) => !prev);
        setTalentsOpen(false);
        setWorldMapOpen(false);
        setWowMenuOpen(false);
      } else if (e.code === 'KeyM') {
        setWorldMapOpen((prev) => !prev);
        setTalentsOpen(false);
        setInventoryOpen(false);
        setWowMenuOpen(false);
      } else {
        // Проверка нажатия клавиш панели умений (по пользовательскому названию клавиши или 1..0)
        const slots = actionSlotsRef.current;
        const pressedKey = e.key.toLowerCase();
        const customMatched = slots.find(
          (s) => s.keyLabel.trim().toLowerCase() === pressedKey
        );
        const digitIdx = digitCodes.indexOf(e.code);
        const matchedSlot =
          customMatched || (digitIdx >= 0 ? slots[digitIdx] : undefined);
        if (matchedSlot) {
          e.preventDefault();
          engineRef.current?.triggerAbility(matchedSlot.abilityId);
        }
      }
    };
    window.addEventListener('keydown', onKey);

    return () => {
      window.removeEventListener('keydown', onKey);
      engine.dispose();
      engineRef.current = null;
    };
  }, []);

  const handleModeChange = (nextMode: AppMode) => {
    setMode(nextMode);
    engineRef.current?.setMode(nextMode);
  };

  const handleQualityChange = (nextQuality: GraphicsQuality) => {
    setQuality(nextQuality);
    engineRef.current?.setQuality(nextQuality);
  };

  const handleToggleFog = useCallback(() => {
    setFogEnabled((prev) => {
      const next = !prev;
      engineRef.current?.setFogEnabled(next);
      try {
        localStorage.setItem('gpu_city_fog_enabled', next ? '1' : '0');
      } catch {
        // ignore storage errors
      }
      return next;
    });
  }, []);

  const handleVisibilityDistanceChange = useCallback((meters: number) => {
    const clamped = Math.max(40, Math.min(200, meters));
    setVisibilityDistance(clamped);
    engineRef.current?.setVisibilityDistance(clamped);
    try {
      localStorage.setItem('gpu_city_visibility_distance', String(clamped));
    } catch {
      // ignore storage errors
    }
  }, []);

  const handleToggleMute = () => {
    setMuted((prev) => {
      const next = !prev;
      soundSynth.setMuted(next);
      return next;
    });
  };

  const handleMusicVolumeChange = (v: number) => {
    setMusicVolume(v);
    soundSynth.setMusicVolume(v);
  };

  const handleSfxVolumeChange = (v: number) => {
    setSfxVolume(v);
    soundSynth.setSfxVolume(v);
  };

  const handleTriggerAbility = useCallback((abilityId: AbilityId) => {
    engineRef.current?.triggerAbility(abilityId);
  }, []);

  const handleUpdateActionSlot = useCallback(
    (slotIndex: number, patch: Partial<ActionSlotConfig>) => {
      setActionSlots((prev) =>
        prev.map((s) => (s.slotIndex === slotIndex ? { ...s, ...patch } : s))
      );
    },
    []
  );

  const handleSwapActionSlots = useCallback(
    (fromSlotIndex: number, toSlotIndex: number) => {
      if (fromSlotIndex === toSlotIndex) return;
      setActionSlots((prev) => {
        const fromSlot = prev.find((s) => s.slotIndex === fromSlotIndex);
        const toSlot = prev.find((s) => s.slotIndex === toSlotIndex);
        if (!fromSlot || !toSlot) return prev;
        return prev.map((s) => {
          if (s.slotIndex === fromSlotIndex) {
            return {
              ...s,
              abilityId: toSlot.abilityId,
              customLabel: toSlot.customLabel,
            };
          }
          if (s.slotIndex === toSlotIndex) {
            return {
              ...s,
              abilityId: fromSlot.abilityId,
              customLabel: fromSlot.customLabel,
            };
          }
          return s;
        });
      });
    },
    []
  );

  const handleResetActionSlots = useCallback(() => {
    setActionSlots(DEFAULT_ACTION_SLOTS);
  }, []);

  const renderPortrait = useCallback((yaw: number) => {
    return engineRef.current?.renderNecromancerPortrait(yaw) ?? null;
  }, []);

  return (
    <main className="relative h-screen w-screen overflow-hidden bg-[#132944]">
      <div
        ref={canvasMountRef}
        className="fixed inset-0 h-full w-full"
        aria-label="3D-сцена острова некроманта и просмотра моделей скелетов"
      />

      <HudOverlay
        mode={mode}
        onModeChange={handleModeChange}
        quality={quality}
        onQualityChange={handleQualityChange}
        fogEnabled={fogEnabled}
        onToggleFog={handleToggleFog}
        visibilityDistance={visibilityDistance}
        onVisibilityDistanceChange={handleVisibilityDistanceChange}
        loading={loading}
        contextLost={contextLost}
        muted={muted}
        musicVolume={musicVolume}
        sfxVolume={sfxVolume}
        onMusicVolumeChange={handleMusicVolumeChange}
        onSfxVolumeChange={handleSfxVolumeChange}
        onToggleMute={handleToggleMute}
        arena={arenaHud}
        minimap={minimap}
        inspector={inspectorHud}
        actionSlots={actionSlots}
        onTriggerAbility={handleTriggerAbility}
        onUpdateActionSlot={handleUpdateActionSlot}
        onSwapActionSlots={handleSwapActionSlots}
        onResetActionSlots={handleResetActionSlots}
        talentsOpen={talentsOpen}
        onToggleTalents={() => {
          setTalentsOpen((v) => !v);
          setInventoryOpen(false);
          setWorldMapOpen(false);
          setWowMenuOpen(false);
        }}
        inventoryOpen={inventoryOpen}
        onToggleInventory={() => {
          setInventoryOpen((v) => !v);
          setTalentsOpen(false);
          setWorldMapOpen(false);
          setWowMenuOpen(false);
        }}
        worldMapOpen={worldMapOpen}
        onToggleWorldMap={() => {
          setWorldMapOpen((v) => !v);
          setTalentsOpen(false);
          setInventoryOpen(false);
          setWowMenuOpen(false);
        }}
        wowMenuOpen={wowMenuOpen}
        onToggleWowMenu={() => {
          setWowMenuOpen((v) => !v);
          setTalentsOpen(false);
          setInventoryOpen(false);
          setWorldMapOpen(false);
        }}
        onTeleportLevel={(lvl: number) =>
          engineRef.current?.teleportToLevel(lvl)
        }
        onResetArena={() => engineRef.current?.resetArena()}
        onAllocateTalent={(id: TalentId) =>
          engineRef.current?.allocateTalent(id)
        }
        onRespecTalents={() => engineRef.current?.respecTalents()}
        onEquipOrUse={(index: number) =>
          engineRef.current?.useOrEquipInventoryItem(index)
        }
        onDisassembleItem={(index: number) =>
          engineRef.current?.disassembleInventoryItem(index)
        }
        onUnequipSlot={(slot: EquipSlotId) =>
          engineRef.current?.unequipSlot(slot)
        }
        onDiscardItem={(index: number) =>
          engineRef.current?.discardInventoryItem(index)
        }
        renderPortrait={renderPortrait}
        onSelectSubject={(id: InspectorSubjectId) =>
          engineRef.current?.selectInspectorSubject(id)
        }
        onSelectClip={(clip: string) =>
          engineRef.current?.playInspectorClip(clip)
        }
        onTogglePlay={() => engineRef.current?.toggleInspectorPlay()}
        onSpeedChange={(speed: number) =>
          engineRef.current?.setInspectorSpeed(speed)
        }
        onToggleBones={() => engineRef.current?.toggleInspectorBones()}
      />
    </main>
  );
}

export default App;
