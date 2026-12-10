import React from 'react';
import {
  Music,
  RotateCcw,
  Shield,
  SlidersHorizontal,
  Swords,
  Volume2,
  VolumeX,
  X,
} from 'lucide-react';
import { ABILITY_CATALOG } from '../scene/constants';
import { soundSynth } from '../scene/audio';
import {
  ActionSlotConfig,
  AppMode,
  GraphicsQuality,
  AbilityId,
} from '../types/game';

interface WowMenuModalProps {
  open: boolean;
  onClose: () => void;
  musicVolume: number;
  sfxVolume: number;
  muted: boolean;
  onMusicVolumeChange: (v: number) => void;
  onSfxVolumeChange: (v: number) => void;
  onToggleMute: () => void;
  quality: GraphicsQuality;
  onQualityChange: (q: GraphicsQuality) => void;
  fogEnabled: boolean;
  onToggleFog: () => void;
  visibilityDistance: number;
  onVisibilityDistanceChange: (meters: number) => void;
  mode: AppMode;
  onModeChange: (m: AppMode) => void;
  onResetArena: () => void;
  actionSlots: ActionSlotConfig[];
  onUpdateSlot: (slotIndex: number, patch: Partial<ActionSlotConfig>) => void;
  onResetSlots: () => void;
}

const QUALITY_LABELS: Record<GraphicsQuality, string> = {
  low: 'Эконом (Pentium)',
  medium: 'Стандарт',
  high: 'Высокое',
};

export const WowMenuModal: React.FC<WowMenuModalProps> = ({
  open,
  onClose,
  musicVolume,
  sfxVolume,
  muted,
  onMusicVolumeChange,
  onSfxVolumeChange,
  onToggleMute,
  quality,
  onQualityChange,
  fogEnabled,
  onToggleFog,
  visibilityDistance,
  onVisibilityDistanceChange,
  mode,
  onModeChange,
  onResetArena,
  actionSlots,
  onUpdateSlot,
  onResetSlots,
}) => {
  if (!open) return null;

  return (
    <div className="pointer-events-auto fixed inset-0 z-40 flex items-center justify-center bg-black/70 p-4">
      <div className="flex max-h-[90vh] w-full max-w-3xl flex-col overflow-hidden rounded-2xl border-2 border-amber-500/80 bg-[#121622] text-stone-100 shadow-2xl">
        {/* Заголовок меню в стиле WoW */}
        <div className="flex items-center justify-between border-b border-amber-500/40 bg-[#192033] px-5 py-3">
          <div className="flex items-center gap-2.5">
            <SlidersHorizontal className="h-5 w-5 text-amber-400" />
            <div>
              <h2 className="font-display text-lg font-bold tracking-wide text-amber-300">
                Главное меню и настройки (WoW)
              </h2>
              <p className="text-xs text-stone-400">
                Громкость музыки, спецэффектов и настройка 10 кнопок панели
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={() => {
              soundSynth.playUiClick();
              onClose();
            }}
            className="rounded-lg border border-stone-600 bg-stone-800 p-1.5 text-stone-300 hover:bg-stone-700 hover:text-white cursor-pointer"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="thin-scroll flex-1 overflow-y-auto p-5 space-y-5">
          {/* Блок 1: Звук (Музыка + Спецэффекты игры) */}
          <section className="rounded-xl border border-stone-700 bg-[#161c2c] p-4">
            <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
              <h3 className="text-sm font-bold text-amber-300">
                Аудио: Музыка и звуки игры
              </h3>
              <button
                type="button"
                onClick={() => {
                  soundSynth.playUiClick();
                  onToggleMute();
                }}
                className={`flex items-center gap-1.5 rounded-lg border px-3 py-1.5 text-xs font-semibold cursor-pointer ${
                  muted
                    ? 'border-red-500/70 bg-red-950/50 text-red-200'
                    : 'border-emerald-500/60 bg-emerald-950/40 text-emerald-200'
                }`}
              >
                {muted ? (
                  <>
                    <VolumeX className="h-4 w-4" />
                    Звук выключен
                  </>
                ) : (
                  <>
                    <Volume2 className="h-4 w-4" />
                    Звук включён
                  </>
                )}
              </button>
            </div>

            <div className="grid gap-4 sm:grid-cols-2">
              <label className="flex flex-col gap-1.5 text-xs text-stone-200">
                <div className="flex items-center justify-between">
                  <span className="flex items-center gap-1.5 font-medium">
                    <Music className="h-3.5 w-3.5 text-amber-400" />
                    Громкость музыки
                  </span>
                  <span className="font-mono-tabular text-amber-300">
                    {Math.round(musicVolume * 100)}%
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.02}
                  value={musicVolume}
                  onChange={(e) => onMusicVolumeChange(parseFloat(e.target.value))}
                  className="w-full accent-amber-400 cursor-pointer"
                />
              </label>

              <label className="flex flex-col gap-1.5 text-xs text-stone-200">
                <div className="flex items-center justify-between">
                  <span className="flex items-center gap-1.5 font-medium">
                    <Volume2 className="h-3.5 w-3.5 text-sky-400" />
                    Громкость спецэффектов игры
                  </span>
                  <span className="font-mono-tabular text-sky-300">
                    {Math.round(sfxVolume * 100)}%
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.02}
                  value={sfxVolume}
                  onChange={(e) => onSfxVolumeChange(parseFloat(e.target.value))}
                  className="w-full accent-sky-400 cursor-pointer"
                />
              </label>
            </div>
          </section>

          {/* Блок 2: Графика, Режим и Действия */}
          <section className="rounded-xl border border-stone-700 bg-[#161c2c] p-4">
            <h3 className="text-sm font-bold text-amber-300 mb-3">
              Система, графика и режим просмотра
            </h3>
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex flex-wrap items-center gap-1.5">
                {(['low', 'medium', 'high'] as const).map((q) => (
                  <button
                    key={q}
                    type="button"
                    onClick={() => {
                      soundSynth.playUiClick();
                      onQualityChange(q);
                    }}
                    className={`rounded-lg border px-3 py-1.5 text-xs font-medium cursor-pointer ${
                      quality === q
                        ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                        : 'border-stone-700 bg-[#111624] text-stone-300 hover:bg-stone-800'
                    }`}
                  >
                    {QUALITY_LABELS[q]}
                  </button>
                ))}
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onToggleFog();
                  }}
                  className={`rounded-lg border px-3 py-1.5 text-xs font-medium cursor-pointer ${
                    fogEnabled
                      ? 'border-sky-400/80 bg-sky-950/50 text-sky-200'
                      : 'border-stone-700 bg-[#111624] text-stone-400 hover:bg-stone-800'
                  }`}
                >
                  Туман по зонам: {fogEnabled ? 'Вкл' : 'Выкл'}
                </button>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onModeChange('arena');
                    onClose();
                  }}
                  className={`flex items-center gap-1.5 rounded-lg border px-3 py-1.5 text-xs font-semibold cursor-pointer ${
                    mode === 'arena'
                      ? 'border-teal-400 bg-teal-600 text-white'
                      : 'border-stone-700 bg-[#111624] text-stone-300 hover:bg-stone-800'
                  }`}
                >
                  <Swords className="h-3.5 w-3.5" />
                  Арена
                </button>
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onModeChange('inspector');
                    onClose();
                  }}
                  className={`flex items-center gap-1.5 rounded-lg border px-3 py-1.5 text-xs font-semibold cursor-pointer ${
                    mode === 'inspector'
                      ? 'border-teal-400 bg-teal-600 text-white'
                      : 'border-stone-700 bg-[#111624] text-stone-300 hover:bg-stone-800'
                  }`}
                >
                  <Shield className="h-3.5 w-3.5" />
                  Модели
                </button>
                <button
                  type="button"
                  onClick={() => {
                    soundSynth.playUiClick();
                    onResetArena();
                    onClose();
                  }}
                  className="flex items-center gap-1.5 rounded-lg border border-stone-600 bg-stone-800 px-3 py-1.5 text-xs font-medium text-stone-200 hover:bg-stone-700 cursor-pointer"
                >
                  <RotateCcw className="h-3.5 w-3.5" />
                  Сбросить арену
                </button>
              </div>
            </div>

            <div className="mt-3 pt-3 border-t border-stone-700/70">
              <label className="flex flex-col gap-1.5 text-xs text-stone-200">
                <div className="flex items-center justify-between">
                  <span className="font-medium">
                    Дальность видимости и тумана (для слабых ПК)
                  </span>
                  <span className="font-mono-tabular text-sky-300 font-semibold">
                    {visibilityDistance} м
                  </span>
                </div>
                <input
                  type="range"
                  min={40}
                  max={200}
                  step={5}
                  value={visibilityDistance}
                  onChange={(e) =>
                    onVisibilityDistanceChange(parseInt(e.target.value, 10))
                  }
                  className="w-full accent-sky-400 cursor-pointer"
                />
                <span className="text-[11px] text-stone-400">
                  Меньше дальность — выше FPS на ноутбуках; небо, Солнце, Луна и облака видны при любой дальности.
                </span>
              </label>
            </div>
          </section>

          {/* Блок 3: Редактор 10 кнопок панели (1–4..0) */}
          <section className="rounded-xl border border-stone-700 bg-[#161c2c] p-4">
            <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
              <div>
                <h3 className="text-sm font-bold text-amber-300">
                  Панель кнопок (1–4 .. 0): названия, клавиши и умения
                </h3>
                <p className="text-[11px] text-stone-400">
                  Вы можете переименовать любую кнопку, назначить умение или оставить свободный слот для будущих навыков.
                </p>
              </div>
              <button
                type="button"
                onClick={() => {
                  soundSynth.playUiClick();
                  onResetSlots();
                }}
                className="rounded-lg border border-stone-600 bg-stone-800 px-2.5 py-1 text-[11px] font-medium text-stone-200 hover:bg-stone-700 cursor-pointer"
              >
                По умолчанию (1–0)
              </button>
            </div>

            <div className="grid gap-2 sm:grid-cols-2">
              {actionSlots.map((slot) => (
                <div
                  key={slot.slotIndex}
                  className="flex items-center gap-2 rounded-lg border border-stone-700 bg-[#101522] p-2"
                >
                  <span className="w-6 shrink-0 text-center text-[11px] font-bold text-stone-400">
                    #{slot.slotIndex + 1}
                  </span>

                  <input
                    type="text"
                    maxLength={3}
                    title="Клавиша"
                    value={slot.keyLabel}
                    onChange={(e) =>
                      onUpdateSlot(slot.slotIndex, {
                        keyLabel: e.target.value.slice(0, 3),
                      })
                    }
                    className="w-10 shrink-0 rounded border border-stone-600 bg-[#0a0d16] px-1.5 py-1 text-center text-xs font-bold text-amber-300 outline-none focus:border-amber-400"
                  />

                  <input
                    type="text"
                    maxLength={18}
                    title="Название кнопки"
                    placeholder="Название..."
                    value={slot.customLabel}
                    onChange={(e) =>
                      onUpdateSlot(slot.slotIndex, {
                        customLabel: e.target.value,
                      })
                    }
                    className="min-w-0 flex-1 rounded border border-stone-600 bg-[#0a0d16] px-2 py-1 text-xs text-stone-100 outline-none focus:border-amber-400"
                  />

                  <select
                    value={slot.abilityId}
                    onChange={(e) => {
                      const nextId = e.target.value as AbilityId;
                      const found = ABILITY_CATALOG.find((a) => a.id === nextId);
                      onUpdateSlot(slot.slotIndex, {
                        abilityId: nextId,
                        customLabel: found ? found.defaultLabel : slot.customLabel,
                      });
                    }}
                    className="w-36 shrink-0 rounded border border-stone-600 bg-[#0a0d16] px-1.5 py-1 text-[11px] text-stone-200 outline-none focus:border-amber-400 cursor-pointer"
                  >
                    {ABILITY_CATALOG.map((ab) => (
                      <option key={ab.id} value={ab.id}>
                        {ab.defaultLabel}
                      </option>
                    ))}
                  </select>
                </div>
              ))}
            </div>
          </section>
        </div>

        {/* Нижняя кнопка вернуться в игру */}
        <div className="flex justify-end border-t border-stone-700 bg-[#192033] px-5 py-3">
          <button
            type="button"
            onClick={() => {
              soundSynth.playUiClick();
              onClose();
            }}
            className="rounded-lg bg-amber-500 px-5 py-2 text-xs font-bold text-slate-950 hover:bg-amber-400 cursor-pointer"
          >
            Вернуться в игру (Esc)
          </button>
        </div>
      </div>
    </div>
  );
};
