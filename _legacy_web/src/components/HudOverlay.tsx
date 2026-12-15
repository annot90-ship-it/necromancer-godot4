import React, { useMemo, useState } from 'react';
import {
  Backpack,
  GitBranch,
  Map as MapIcon,
  Menu,
  Pause,
  Play,
  RotateCcw,
  Shield,
  Swords,
} from 'lucide-react';
import {
  MOB_LEVEL_SPECS,
  MOB_SPEC_MAP,
  MOB_TIER_SPECS,
  MODEL_ORDER,
  MODEL_SPECS,
} from '../scene/constants';
import { soundSynth } from '../scene/audio';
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
  MobTypeId,
  ModelId,
  TalentId,
} from '../types/game';
import { ActionBar } from './ActionBar';
import { CharacterInventoryModal } from './CharacterInventoryModal';
import { Minimap } from './Minimap';
import { TalentTreeModal } from './TalentTreeModal';
import { WowMenuModal } from './WowMenuModal';

const CLIP_LABELS_RU: Record<string, string> = {
  Death: 'Смерть',
  Idle: 'Покой',
  Idle_Weapon: 'Боевая стойка с посохом',
  PickUp: 'Подбор предмета',
  Punch: 'Удар рукой',
  RecieveHit: 'Получение удара',
  RecieveHit_Attacking: 'Ответный удар',
  Run: 'Бег',
  Spell1: 'Заклинание',
  Staff_Attack: 'Удар посохом',
  Walk: 'Ходьба',
  General_Death_A: 'Смерть А',
  General_Death_B: 'Смерть Б',
  General_Hit_A: 'Попадание А',
  General_Idle_A: 'Покой А',
  General_Spawn_Ground: 'Восстание из земли',
  MovementBasic_Running_A: 'Бег А',
  MovementBasic_Walking_A: 'Ходьба А',
  MovementBasic_Walking_B: 'Ходьба Б',
  Weapon_Ready: 'Боевая стойка',
  Weapon_Attack_Slash: 'Рубящий удар',
  Weapon_Attack_Thrust: 'Выстрел / выпад',
  Weapon_Attack_Ranged: 'Дальний выстрел',
  Weapon_Attack_Overhead: 'Удар сверху',
  Shield_Block: 'Блок щитом',
  Shield_Bash: 'Удар щитом',
};

function getClipLabelRu(clipName: string): string {
  return CLIP_LABELS_RU[clipName] || clipName;
}

const CLIP_FILTER_LABELS: Record<'all' | 'combat' | 'movement' | 'other', string> = {
  all: 'Все',
  combat: 'Бой',
  movement: 'Движение',
  other: 'Прочее',
};

interface HudOverlayProps {
  mode: AppMode;
  onModeChange: (mode: AppMode) => void;
  quality: GraphicsQuality;
  onQualityChange: (q: GraphicsQuality) => void;
  fogEnabled: boolean;
  onToggleFog: () => void;
  visibilityDistance: number;
  onVisibilityDistanceChange: (meters: number) => void;
  loading: LoadingState;
  contextLost: boolean;
  muted: boolean;
  musicVolume: number;
  sfxVolume: number;
  onMusicVolumeChange: (v: number) => void;
  onSfxVolumeChange: (v: number) => void;
  onToggleMute: () => void;
  arena: ArenaHudState;
  minimap: MinimapSnapshot;
  inspector: InspectorState;
  actionSlots: ActionSlotConfig[];
  onTriggerAbility: (id: AbilityId) => void;
  onUpdateActionSlot: (slotIndex: number, patch: Partial<ActionSlotConfig>) => void;
  onSwapActionSlots: (fromSlotIndex: number, toSlotIndex: number) => void;
  onResetActionSlots: () => void;
  talentsOpen: boolean;
  onToggleTalents: () => void;
  inventoryOpen: boolean;
  onToggleInventory: () => void;
  worldMapOpen: boolean;
  onToggleWorldMap: () => void;
  wowMenuOpen: boolean;
  onToggleWowMenu: () => void;
  onTeleportLevel: (level: number) => void;
  onResetArena: () => void;
  onAllocateTalent: (id: TalentId) => void;
  onRespecTalents: () => void;
  onEquipOrUse: (index: number) => void;
  onDisassembleItem: (index: number) => void;
  onUnequipSlot: (slot: EquipSlotId) => void;
  onDiscardItem: (index: number) => void;
  renderPortrait: (yaw: number) => string | null;
  onSelectSubject: (id: InspectorSubjectId) => void;
  onSelectClip: (clip: string) => void;
  onTogglePlay: () => void;
  onSpeedChange: (speed: number) => void;
  onToggleBones: () => void;
}

export const HudOverlay: React.FC<HudOverlayProps> = ({
  mode,
  onModeChange,
  quality,
  onQualityChange,
  fogEnabled,
  onToggleFog,
  visibilityDistance,
  onVisibilityDistanceChange,
  loading,
  contextLost,
  muted,
  musicVolume,
  sfxVolume,
  onMusicVolumeChange,
  onSfxVolumeChange,
  onToggleMute,
  arena,
  minimap,
  inspector,
  actionSlots,
  onTriggerAbility,
  onUpdateActionSlot,
  onSwapActionSlots,
  onResetActionSlots,
  talentsOpen,
  onToggleTalents,
  inventoryOpen,
  onToggleInventory,
  worldMapOpen,
  onToggleWorldMap,
  wowMenuOpen,
  onToggleWowMenu,
  onTeleportLevel,
  onResetArena,
  onAllocateTalent,
  onRespecTalents,
  onEquipOrUse,
  onDisassembleItem,
  onUnequipSlot,
  onDiscardItem,
  renderPortrait,
  onSelectSubject,
  onSelectClip,
  onTogglePlay,
  onSpeedChange,
  onToggleBones,
}) => {
  const [clipFilter, setClipFilter] = useState<
    'all' | 'combat' | 'movement' | 'other'
  >('all');

  const filteredClips = useMemo(() => {
    const clips = inspector.availableClips;
    if (clipFilter === 'all') return clips;
    if (clipFilter === 'combat') {
      return clips.filter(
        (c) =>
          c.includes('Weapon') ||
          c.includes('Shield') ||
          c.includes('Attack') ||
          c.includes('Spell') ||
          c.includes('Punch') ||
          c.includes('Idle')
      );
    }
    if (clipFilter === 'movement') {
      return clips.filter(
        (c) =>
          c.includes('Walk') ||
          c.includes('Run') ||
          c.includes('Jump') ||
          c.includes('Movement')
      );
    }
    return clips.filter(
      (c) =>
        c.includes('Death') ||
        c.includes('Hit') ||
        c.includes('Spawn') ||
        c.includes('PickUp') ||
        c.includes('Interact') ||
        c.includes('Throw') ||
        c.includes('T-Pose') ||
        c.includes('Use_Item')
    );
  }, [inspector.availableClips, clipFilter]);

  const subjectInfo = useMemo(() => {
    if (inspector.selectedSubject in MODEL_SPECS) {
      const spec = MODEL_SPECS[inspector.selectedSubject as ModelId];
      return {
        title: spec.name,
        subtitle: `${spec.loadout} · Клипов: ${inspector.availableClips.length} · Костей: ${inspector.boneCount}`,
      };
    }
    const mobSpec = MOB_SPEC_MAP[inspector.selectedSubject as MobTypeId];
    return {
      title: mobSpec.name,
      subtitle: mobSpec.description,
    };
  }, [
    inspector.selectedSubject,
    inspector.availableClips.length,
    inspector.boneCount,
  ]);

  const hpPct =
    arena.playerMaxHp > 0
      ? Math.max(0, Math.min(100, (arena.playerHp / arena.playerMaxHp) * 100))
      : 0;
  const manaPct =
    arena.playerMaxMana > 0
      ? Math.max(
          0,
          Math.min(100, (arena.playerMana / arena.playerMaxMana) * 100)
        )
      : 0;
  const xpPct =
    arena.playerXpNext > 0
      ? Math.max(0, Math.min(100, (arena.playerXp / arena.playerXpNext) * 100))
      : 0;

  // Сводка по живым союзникам в отряде
  const squadCounts = useMemo(() => {
    const counts = { warrior: 0, minion: 0, rogue: 0, mage: 0 };
    for (const c of arena.companions) {
      if (c.state !== 'dead' && c.modelId in counts) {
        counts[c.modelId as keyof typeof counts] += 1;
      }
    }
    return counts;
  }, [arena.companions]);

  const bagUnlockedTotal = arena.baseSlots + arena.unlockedExtraSlots;
  const bagUsedCount = useMemo(() => {
    let n = 0;
    for (let i = 0; i < bagUnlockedTotal; i++) {
      if (arena.inventory[i]) n++;
    }
    return n;
  }, [arena.inventory, bagUnlockedTotal]);

  return (
    <div className="pointer-events-none fixed inset-0 z-10 flex flex-col justify-between">
      {/* Верхняя панель: Слева Некромант + Цель рядом с ним, Центр уведомления, Справа миникарта */}
      <header className="flex items-start justify-between gap-4 px-3.5 pt-2.5">
        {/* Левый блок: компактный юнит-фрейм Некроманта и сразу справа от него — окно выбранного моба */}
        <div className="pointer-events-auto flex flex-col gap-1.5">
          <div className="flex items-baseline gap-2.5">
            <h1 className="font-display text-lg font-bold tracking-wider text-amber-300 drop-shadow whitespace-nowrap">
              GPU CITY
            </h1>
            <span className="text-[11px] font-medium text-stone-200 whitespace-nowrap">
              Некромант · Ур. {arena.playerLevel}
            </span>
          </div>

          {mode === 'arena' && loading.ready && (
            <div className="flex items-start gap-2.5">
              {/* Компактное окно здоровья и маны Некроманта */}
              <div className="w-[222px] rounded-xl border-2 border-amber-500/70 bg-[#121622]/95 px-2.5 py-2 shadow-xl">
                <div className="flex items-center justify-between text-[11px]">
                  <span className="font-semibold text-stone-100">ОЗ</span>
                  <span className="font-mono-tabular text-emerald-300">
                    {arena.playerHp} / {arena.playerMaxHp}
                  </span>
                </div>
                <div className="mt-0.5 h-2 w-full overflow-hidden rounded-sm border border-stone-700 bg-stone-900">
                  <div
                    className="h-full bg-emerald-500 transition-[width] duration-150"
                    style={{ width: `${hpPct}%` }}
                  />
                </div>

                <div className="mt-1.5 flex items-center justify-between text-[11px]">
                  <span className="font-semibold text-stone-100">Мана</span>
                  <span className="font-mono-tabular text-sky-300">
                    {arena.playerMana} / {arena.playerMaxMana}
                  </span>
                </div>
                <div className="mt-0.5 h-2 w-full overflow-hidden rounded-sm border border-stone-700 bg-stone-900">
                  <div
                    className="h-full bg-sky-500 transition-[width] duration-150"
                    style={{ width: `${manaPct}%` }}
                  />
                </div>

                <div className="mt-1.5 flex items-center justify-between text-[10px] text-stone-300">
                  <span>Опыт</span>
                  <span className="font-mono-tabular text-amber-300">
                    {arena.playerXp} / {arena.playerXpNext}
                  </span>
                </div>
                <div className="mt-0.5 h-1.5 w-full overflow-hidden rounded-sm bg-stone-900">
                  <div
                    className="h-full bg-amber-400 transition-[width] duration-150"
                    style={{ width: `${xpPct}%` }}
                  />
                </div>

                {arena.boneShieldTimer > 0 && (
                  <div className="mt-1.5 flex items-center justify-between rounded border border-slate-400/50 bg-slate-700/40 px-1.5 py-0.5 text-[10px] font-medium text-slate-200">
                    <span>
                      Костяной щит (-
                      {Math.round(arena.stats.boneShieldReduction * 100)}%)
                    </span>
                    <span className="font-mono-tabular text-amber-200">
                      {Math.ceil(arena.boneShieldTimer)} с
                    </span>
                  </div>
                )}

                <div className="mt-1.5 grid grid-cols-2 gap-x-2 gap-y-0.5 border-t border-stone-700/80 pt-1 text-[10px] text-stone-300 font-mono-tabular">
                  <span>Танки: {squadCounts.warrior}/{arena.stats.tankCount}</span>
                  <span>Мин.: {squadCounts.minion}/{arena.stats.minionCount}</span>
                  <span>Арб.: {squadCounts.rogue}/{arena.stats.crossbowCount}</span>
                  <span>Маги: {squadCounts.mage}/{arena.stats.mageCount}</span>
                </div>
              </div>

              {/* Окно выбранного моба — справа от окна некроманта + полоса применяемого навыка */}
              {arena.target && (
                <div className="w-[228px] rounded-xl border-2 border-red-500/75 bg-[#121622]/95 px-2.5 py-2 shadow-xl">
                  <div className="flex items-center justify-between gap-1.5 text-[11px]">
                    <span className="truncate font-semibold text-stone-100">
                      {arena.target.name}
                    </span>
                    <span
                      className="shrink-0 text-[10px] font-semibold"
                      style={{
                        color: MOB_TIER_SPECS[arena.target.tier].badgeColor,
                      }}
                    >
                      {MOB_TIER_SPECS[arena.target.tier].label}
                    </span>
                  </div>
                  <div className="mt-1 h-2 w-full overflow-hidden rounded-sm border border-stone-700 bg-stone-900">
                    <div
                      className="h-full bg-red-500 transition-[width] duration-100"
                      style={{
                        width: `${Math.max(
                          0,
                          Math.min(
                            100,
                            (arena.target.hp / arena.target.maxHp) * 100
                          )
                        )}%`,
                      }}
                    />
                  </div>
                  <div className="mt-1 flex justify-between text-[10px] text-stone-300 font-mono-tabular">
                    <span>
                      {arena.target.hp} / {arena.target.maxHp} ОЗ
                    </span>
                    <span>Дист: {arena.target.distance} м</span>
                  </div>

                  {/* Шкала умения / атаки, которое применяет враг */}
                  {arena.target.activeSkillName && (
                    <div className="mt-1.5 border-t border-stone-700/70 pt-1">
                      <div className="flex items-center justify-between text-[10px] font-semibold text-amber-300">
                        <span className="truncate">
                          Навык: {arena.target.activeSkillName}
                        </span>
                      </div>
                      <div className="mt-0.5 h-1.5 w-full overflow-hidden rounded-sm bg-stone-900">
                        <div
                          className="h-full bg-amber-500 transition-[width] duration-75"
                          style={{
                            width: `${Math.round(
                              arena.target.castProgressPct * 100
                            )}%`,
                          }}
                        />
                      </div>
                    </div>
                  )}
                </div>
              )}
            </div>
          )}

          {mode === 'inspector' && loading.ready && (
            <div className="rounded-xl border-2 border-amber-500/70 bg-[#121622]/95 px-3.5 py-2 text-xs text-stone-300 shadow-lg">
              <div className="font-semibold text-amber-200">
                {subjectInfo.title}
              </div>
              <div className="mt-0.5 text-stone-300">{subjectInfo.subtitle}</div>
            </div>
          )}
        </div>

        {/* Центр сверху: Уведомления о повышении уровня и добыче */}
        {mode === 'arena' && loading.ready && (
          <div className="flex flex-col items-center gap-1.5 pt-1">
            {arena.levelUpBanner && (
              <div className="rounded-lg border-2 border-amber-400 bg-[#1c160b]/95 px-4 py-1.5 text-xs font-semibold text-amber-200 shadow-xl">
                {arena.levelUpBanner}
              </div>
            )}

            {arena.lastLootText && (
              <div className="rounded-lg border border-amber-500/75 bg-[#181410]/95 px-3 py-1 text-xs font-medium text-amber-300 shadow-lg">
                {arena.lastLootText}
              </div>
            )}
          </div>
        )}

        {/* Правый верхний угол: Круглая миникарта + часы + кнопка возврата в инспекторе */}
        <div className="flex flex-col items-end gap-2">
          {mode === 'arena' && loading.ready ? (
            <Minimap
              snapshot={minimap}
              currentZoneName={arena.currentZoneName}
              gameTimeHours={arena.gameTimeHours}
              worldMapOpen={worldMapOpen}
              onOpenWorldMap={onToggleWorldMap}
              onCloseWorldMap={onToggleWorldMap}
              onTeleportLevel={onTeleportLevel}
            />
          ) : (
            loading.ready && (
              <div className="pointer-events-auto flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onModeChange('arena');
                  }}
                  className="flex items-center gap-1.5 rounded-lg border-2 border-amber-500/70 bg-[#121622] px-3 py-1.5 text-xs font-semibold text-amber-200 hover:border-amber-300 cursor-pointer"
                >
                  <Swords className="h-3.5 w-3.5" />
                  Вернуться на Арену
                </button>
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onToggleWowMenu();
                  }}
                  className="flex items-center gap-1.5 rounded-lg border-2 border-amber-500/70 bg-[#121622] px-3 py-1.5 text-xs font-semibold text-stone-200 hover:border-amber-300 cursor-pointer"
                >
                  <Menu className="h-3.5 w-3.5" />
                  Меню (Esc)
                </button>
              </div>
            )
          )}
        </div>
      </header>

      {/* Окно загрузки / контекста / поражения */}
      {(!loading.ready || contextLost || (mode === 'arena' && arena.gameOver)) && (
        <div className="pointer-events-auto mx-auto my-auto flex max-w-md flex-col items-center rounded-2xl border-2 border-amber-500/75 bg-[#121622]/95 px-7 py-6 text-center shadow-2xl">
          {contextLost ? (
            <>
              <h2 className="font-display text-xl font-semibold text-amber-400">
                Графика WebGL приостановлена
              </h2>
              <p className="mt-2 text-sm text-stone-300">
                Браузер временно приостановил графический контекст. Ожидается
                восстановление.
              </p>
            </>
          ) : loading.error ? (
            <>
              <h2 className="font-display text-xl font-semibold text-red-400">
                Ошибка загрузки моделей
              </h2>
              <p className="mt-2 text-sm text-stone-300">{loading.error}</p>
            </>
          ) : !loading.ready ? (
            <>
              <h2 className="font-display text-xl font-semibold text-amber-200">
                Загрузка 3D-острова и моделей
              </h2>
              <p className="mt-1.5 text-xs text-stone-300 font-mono-tabular">
                Загружено {loading.loadedCount} из {loading.totalCount} (
                {loading.progress}%)
              </p>
              <div className="mt-4 h-2.5 w-64 overflow-hidden rounded bg-stone-800">
                <div
                  className="h-full bg-amber-400 transition-[width] duration-150"
                  style={{ width: `${loading.progress}%` }}
                />
              </div>
            </>
          ) : (
            <>
              <h2 className="font-display text-2xl font-bold text-red-400">
                Некромант пал
              </h2>
              <p className="mt-2 text-sm text-stone-300 font-mono-tabular">
                Повержено мобов: {arena.defeatedCount} · Боссов:{' '}
                {arena.bossesDefeated}
              </p>
              <button
                type="button"
                onClick={onResetArena}
                className="mt-5 flex items-center gap-2 rounded-lg bg-amber-500 px-5 py-2.5 text-sm font-bold text-slate-950 transition-colors hover:bg-amber-400 cursor-pointer"
              >
                <RotateCcw className="h-4 w-4" />
                Возродиться в святилище
              </button>
            </>
          )}
        </div>
      )}

      {/* Нижняя зона HUD */}
      {loading.ready && (
        <div className="pointer-events-none relative flex items-end justify-center px-4 pb-3">
          {mode === 'arena' ? (
            <>
              {/* Нижняя панель из 10 кнопок в стиле WoW (1..4..0) */}
              <ActionBar
                slots={actionSlots}
                cooldowns={arena.abilityCooldowns}
                playerMana={arena.playerMana}
                boneShieldUnlocked={arena.stats.boneShieldUnlocked}
                disabled={arena.gameOver}
                onTriggerAbility={onTriggerAbility}
                onUpdateSlot={onUpdateActionSlot}
                onSwapSlots={onSwapActionSlots}
                onOpenWowMenu={onToggleWowMenu}
              />

              {/* Правая сторона: Сумочка инвентаря + Микро-меню WoW (Таланты, Карта, Модели, Меню) */}
              <div className="pointer-events-auto fixed bottom-3 right-4 flex flex-col items-end gap-2">
                {/* Сумочка справа — открывает окно Персонажа и Инвентаря */}
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onToggleInventory();
                  }}
                  title="Персонаж и инвентарь (I / C)"
                  className={`group relative flex h-14 w-14 flex-col items-center justify-center rounded-2xl border-2 shadow-2xl transition-transform hover:scale-105 active:scale-95 cursor-pointer ${
                    inventoryOpen
                      ? 'border-amber-300 bg-amber-600/35 text-amber-200'
                      : 'border-amber-500/80 bg-[#151a2a] text-amber-300 hover:border-amber-300'
                  }`}
                >
                  <Backpack className="h-7 w-7 drop-shadow" />
                  <span className="mt-0.5 text-[10px] font-bold leading-none text-stone-100 font-mono-tabular">
                    {bagUsedCount}/{bagUnlockedTotal}
                  </span>
                  <span className="absolute -top-1.5 -left-1.5 rounded border border-amber-500/70 bg-[#0d111b] px-1 text-[9px] font-bold text-amber-200">
                    I
                  </span>
                </button>

                {/* Компактное микро-меню WoW */}
                <div className="flex items-center gap-1 rounded-xl border-2 border-amber-500/70 bg-[#121622] p-1 shadow-xl">
                  <button
                    type="button"
                    title="Ветка талантов (T)"
                    onClick={() => {
                      soundSynth.playUiClick();
                      onToggleTalents();
                    }}
                    className={`relative flex h-8 items-center gap-1 rounded-lg px-2 text-[11px] font-semibold transition-colors cursor-pointer ${
                      arena.talentPoints > 0
                        ? 'bg-amber-500 text-slate-950 hover:bg-amber-400'
                        : talentsOpen
                        ? 'bg-stone-700 text-amber-200'
                        : 'text-stone-200 hover:bg-stone-800'
                    }`}
                  >
                    <GitBranch className="h-3.5 w-3.5" />
                    <span className="hidden md:inline">Таланты</span>
                    {arena.talentPoints > 0 && (
                      <span className="rounded-full bg-slate-950/80 px-1 text-[10px] text-amber-300">
                        +{arena.talentPoints}
                      </span>
                    )}
                  </button>

                  <button
                    type="button"
                    title="Карта острова (M)"
                    onClick={() => {
                      soundSynth.playUiClick();
                      onToggleWorldMap();
                    }}
                    className={`flex h-8 items-center gap-1 rounded-lg px-2 text-[11px] font-semibold transition-colors cursor-pointer ${
                      worldMapOpen
                        ? 'bg-stone-700 text-amber-200'
                        : 'text-stone-200 hover:bg-stone-800'
                    }`}
                  >
                    <MapIcon className="h-3.5 w-3.5" />
                    <span className="hidden md:inline">Карта</span>
                  </button>

                  <button
                    type="button"
                    title="Просмотр 3D моделей"
                    onClick={() => {
                      soundSynth.playUiClick();
                      onModeChange('inspector');
                    }}
                    className="flex h-8 items-center gap-1 rounded-lg px-2 text-[11px] font-semibold text-stone-200 hover:bg-stone-800 cursor-pointer"
                  >
                    <Shield className="h-3.5 w-3.5" />
                    <span className="hidden lg:inline">Модели</span>
                  </button>

                  <button
                    type="button"
                    title="Меню WoW: громкость музыки, эффектов и настройка кнопок (Esc)"
                    onClick={() => {
                      soundSynth.playUiClick();
                      onToggleWowMenu();
                    }}
                    className={`flex h-8 items-center gap-1 rounded-lg px-2 text-[11px] font-semibold transition-colors cursor-pointer ${
                      wowMenuOpen
                        ? 'bg-amber-500 text-slate-950'
                        : 'bg-[#1b2234] text-amber-300 hover:bg-stone-700'
                    }`}
                  >
                    <Menu className="h-3.5 w-3.5" />
                    <span>Меню</span>
                  </button>
                </div>
              </div>
            </>
          ) : (
            /* Нижняя панель просмотра моделей в режиме инспектора */
            <div className="pointer-events-auto w-[min(980px,95vw)] rounded-xl border-2 border-amber-500/70 bg-[#121622]/95 px-4 py-2.5 shadow-2xl">
              <div className="flex flex-col gap-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex flex-wrap items-center gap-1 rounded-lg bg-stone-900/90 p-1">
                    {MODEL_ORDER.map((id) => {
                      const spec = MODEL_SPECS[id];
                      const active = inspector.selectedSubject === id;
                      return (
                        <button
                          key={id}
                          type="button"
                          onClick={() => onSelectSubject(id)}
                          className={`rounded-md px-2.5 py-1 text-xs font-medium transition-colors whitespace-nowrap shrink-0 cursor-pointer ${
                            active
                              ? 'bg-amber-500 text-slate-950 font-semibold'
                              : 'text-stone-300 hover:bg-stone-800 hover:text-white'
                          }`}
                        >
                          {spec.name}
                        </button>
                      );
                    })}
                  </div>

                  {inspector.isSkeletalAsset && (
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={onTogglePlay}
                        className="flex items-center gap-1 rounded-md border border-stone-600 bg-stone-800 px-2.5 py-1.5 text-xs font-medium text-stone-100 hover:bg-stone-700 whitespace-nowrap shrink-0 cursor-pointer"
                      >
                        {inspector.isPlaying ? (
                          <>
                            <Pause className="h-3.5 w-3.5" />
                            Пауза
                          </>
                        ) : (
                          <>
                            <Play className="h-3.5 w-3.5" />
                            Играть
                          </>
                        )}
                      </button>

                      <label className="flex items-center gap-2 text-xs text-stone-300 whitespace-nowrap">
                        <span className="font-mono-tabular">
                          {inspector.playbackSpeed.toFixed(2)}x
                        </span>
                        <input
                          type="range"
                          min={0.25}
                          max={2.0}
                          step={0.05}
                          value={inspector.playbackSpeed}
                          onChange={(e) =>
                            onSpeedChange(parseFloat(e.target.value))
                          }
                          className="w-20 accent-amber-400 cursor-pointer"
                        />
                      </label>

                      <button
                        type="button"
                        onClick={onToggleBones}
                        className={`rounded-md border px-2.5 py-1.5 text-xs font-medium transition-colors whitespace-nowrap shrink-0 cursor-pointer ${
                          inspector.showBones
                            ? 'border-amber-500/70 bg-amber-500/20 text-amber-300'
                            : 'border-stone-700 bg-stone-800 text-stone-300 hover:text-white'
                        }`}
                      >
                        {inspector.showBones
                          ? 'Скрыть скелет'
                          : 'Показать скелет'}
                      </button>
                    </div>
                  )}
                </div>

                <div className="flex flex-wrap items-center gap-1 border-t border-stone-800 pt-2">
                  <span className="mr-1 text-[11px] text-stone-400">
                    Мобы (круги 1–6):
                  </span>
                  {MOB_LEVEL_SPECS.map((spec) => {
                    const active = inspector.selectedSubject === spec.typeId;
                    return (
                      <button
                        key={spec.typeId}
                        type="button"
                        onClick={() => onSelectSubject(spec.typeId)}
                        className={`rounded px-2 py-1 text-[11px] font-medium transition-colors whitespace-nowrap cursor-pointer ${
                          active
                            ? 'bg-amber-500 text-slate-950 font-semibold'
                            : 'bg-stone-800/90 text-stone-300 hover:bg-stone-700'
                        }`}
                      >
                        {spec.level}. {spec.biomeName}: {spec.name}
                      </button>
                    );
                  })}
                </div>

                {inspector.isSkeletalAsset && (
                  <div className="flex flex-col gap-2 border-t border-stone-800 pt-2">
                    <div className="flex flex-wrap items-center justify-between gap-2 text-xs">
                      <div className="flex items-center gap-1">
                        {(['all', 'combat', 'movement', 'other'] as const).map(
                          (cat) => (
                            <button
                              key={cat}
                              type="button"
                              onClick={() => setClipFilter(cat)}
                              className={`rounded px-2 py-0.5 text-[11px] font-medium transition-colors cursor-pointer ${
                                clipFilter === cat
                                  ? 'bg-stone-700 text-white'
                                  : 'text-stone-400 hover:text-stone-200'
                              }`}
                            >
                              {CLIP_FILTER_LABELS[cat]}
                            </button>
                          )
                        )}
                      </div>
                      <span className="text-[11px] text-stone-400">
                        Анимация:{' '}
                        <span className="text-stone-200 font-medium">
                          {getClipLabelRu(inspector.activeClip)}
                        </span>
                      </span>
                    </div>

                    <div className="thin-scroll flex max-h-20 flex-wrap gap-1.5 overflow-y-auto pr-1">
                      {filteredClips.map((clip) => {
                        const isActive = inspector.activeClip === clip;
                        return (
                          <button
                            key={clip}
                            type="button"
                            title={clip}
                            onClick={() => onSelectClip(clip)}
                            className={`rounded px-2 py-1 text-[11px] transition-colors whitespace-nowrap cursor-pointer ${
                              isActive
                                ? 'bg-amber-500 text-slate-950 font-semibold'
                                : 'bg-stone-800/90 text-stone-300 hover:bg-stone-700 hover:text-white'
                            }`}
                          >
                            {getClipLabelRu(clip)}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                )}
              </div>
            </div>
          )}
        </div>
      )}

      {/* Модальные окна Талантов, Персонажа/Инвентаря и Главного меню WoW */}
      <TalentTreeModal
        open={talentsOpen}
        onClose={onToggleTalents}
        playerLevel={arena.playerLevel}
        talentPoints={arena.talentPoints}
        talents={arena.talents}
        stats={arena.stats}
        onAllocate={onAllocateTalent}
        onRespec={onRespecTalents}
      />

      <CharacterInventoryModal
        open={inventoryOpen}
        onClose={onToggleInventory}
        playerLevel={arena.playerLevel}
        stats={arena.stats}
        equipped={arena.equipped}
        inventory={arena.inventory}
        baseSlots={arena.baseSlots}
        unlockedExtraSlots={arena.unlockedExtraSlots}
        maxExtraSlots={arena.maxExtraSlots}
        onEquipOrUse={onEquipOrUse}
        onDisassembleItem={onDisassembleItem}
        onUnequipSlot={onUnequipSlot}
        onDiscardItem={onDiscardItem}
        renderPortrait={renderPortrait}
      />

      <WowMenuModal
        open={wowMenuOpen}
        onClose={onToggleWowMenu}
        musicVolume={musicVolume}
        sfxVolume={sfxVolume}
        muted={muted}
        onMusicVolumeChange={onMusicVolumeChange}
        onSfxVolumeChange={onSfxVolumeChange}
        onToggleMute={onToggleMute}
        quality={quality}
        onQualityChange={onQualityChange}
        fogEnabled={fogEnabled}
        onToggleFog={onToggleFog}
        visibilityDistance={visibilityDistance}
        onVisibilityDistanceChange={onVisibilityDistanceChange}
        mode={mode}
        onModeChange={onModeChange}
        onResetArena={onResetArena}
        actionSlots={actionSlots}
        onUpdateSlot={onUpdateActionSlot}
        onResetSlots={onResetActionSlots}
      />
    </div>
  );
};
