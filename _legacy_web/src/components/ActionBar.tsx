import React, { useEffect, useRef, useState } from 'react';
import { Lock, SlidersHorizontal, X } from 'lucide-react';
import { ABILITY_CATALOG } from '../scene/constants';
import { soundSynth } from '../scene/audio';
import { AbilityId, ActionSlotConfig } from '../types/game';

interface ActionBarProps {
  slots: ActionSlotConfig[];
  cooldowns: Record<string, number>;
  playerMana: number;
  boneShieldUnlocked: boolean;
  disabled: boolean;
  onTriggerAbility: (abilityId: AbilityId) => void;
  onUpdateSlot: (slotIndex: number, patch: Partial<ActionSlotConfig>) => void;
  onSwapSlots: (fromSlotIndex: number, toSlotIndex: number) => void;
  onOpenWowMenu: () => void;
}

function getAbilityMeta(id: AbilityId) {
  return ABILITY_CATALOG.find((a) => a.id === id) || ABILITY_CATALOG[ABILITY_CATALOG.length - 1];
}

const AbilityIcon: React.FC<{ abilityId: AbilityId; color: string }> = ({
  abilityId,
  color,
}) => {
  switch (abilityId) {
    case 'blue_skull':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path
            d="M16 4c-5.5 0-9.5 3.9-9.5 9 0 3.1 1.5 5.6 3.5 7.2V24a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2v-3.8c2-1.6 3.5-4.1 3.5-7.2 0-5.1-4-9-9.5-9Z"
            fill="#e0f2fe"
            stroke={color}
            strokeWidth="2"
          />
          <circle cx="12.2" cy="13.5" r="2.2" fill="#0284c7" />
          <circle cx="19.8" cy="13.5" r="2.2" fill="#0284c7" />
          <path d="M13 22v4M16 22v4M19 22v4" stroke="#0f172a" strokeWidth="1.6" />
        </svg>
      );
    case 'wand_shot':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path
            d="M7 25L21 11"
            stroke="#cbd5e1"
            strokeWidth="3"
            strokeLinecap="round"
          />
          <path
            d="M22 4l1.5 3.5L27 9l-3.5 1.5L22 14l-1.5-3.5L17 9l3.5-1.5L22 4Z"
            fill={color}
          />
          <circle cx="22" cy="9" r="2" fill="#ffffff" />
        </svg>
      );
    case 'summon_minion':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <circle cx="16" cy="11" r="5" fill="#e2e8f0" stroke={color} strokeWidth="2" />
          <circle cx="14" cy="10.5" r="1.2" fill="#0f172a" />
          <circle cx="18" cy="10.5" r="1.2" fill="#0f172a" />
          <path
            d="M10 26c0-4 2.5-7 6-7s6 3 6 7"
            fill="none"
            stroke={color}
            strokeWidth="2.6"
            strokeLinecap="round"
          />
          <path d="M23 19l4-5M25 22l3-2" stroke="#94a3b8" strokeWidth="2" strokeLinecap="round" />
        </svg>
      );
    case 'summon_tank':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path
            d="M16 4l9 3.5v8.2c0 6-3.8 10.6-9 12.8-5.2-2.2-9-6.8-9-12.8V7.5L16 4Z"
            fill="#1e293b"
            stroke={color}
            strokeWidth="2.4"
          />
          <path d="M16 9v13M11.5 14h9" stroke="#e0f2fe" strokeWidth="2.4" strokeLinecap="round" />
        </svg>
      );
    case 'summon_mage':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path d="M16 4l9 18H7L16 4Z" fill="#312e81" stroke={color} strokeWidth="2" />
          <circle cx="16" cy="16" r="3.4" fill="#e9d5ff" />
          <path d="M6 26h20" stroke={color} strokeWidth="2.5" strokeLinecap="round" />
        </svg>
      );
    case 'summon_crossbow':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path
            d="M8 10c6-4 10-4 16 0"
            fill="none"
            stroke={color}
            strokeWidth="2.6"
            strokeLinecap="round"
          />
          <path d="M16 5v22" stroke="#e2e8f0" strokeWidth="2.4" strokeLinecap="round" />
          <path d="M8 10l8 5 8-5" fill="none" stroke="#94a3b8" strokeWidth="1.5" />
          <path d="M16 4l-3 4h6l-3-4Z" fill={color} />
        </svg>
      );
    case 'staff_strike':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path d="M7 26L23 7" stroke="#fbbf24" strokeWidth="3" strokeLinecap="round" />
          <circle cx="23.5" cy="7" r="3.5" fill="#fde68a" stroke="#d97706" strokeWidth="1.6" />
          <path d="M13 8c5-2 10 0 12 5" fill="none" stroke="#f59e0b" strokeWidth="2" strokeLinecap="round" />
        </svg>
      );
    case 'dark_heal':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <circle cx="16" cy="16" r="10.5" fill="#052e16" stroke={color} strokeWidth="2" />
          <path d="M16 10v12M10 16h12" stroke="#86efac" strokeWidth="3.2" strokeLinecap="round" />
        </svg>
      );
    case 'bone_shield':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <path
            d="M16 4l9 4v7c0 6.2-4 10.6-9 12.6C11 25.6 7 21.2 7 15V8l9-4Z"
            fill="#334155"
            stroke="#e2e8f0"
            strokeWidth="2.2"
          />
          <circle cx="16" cy="15" r="3.8" fill="#cbd5e1" />
        </svg>
      );
    case 'soul_nova':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <circle cx="16" cy="16" r="9.5" fill="none" stroke={color} strokeWidth="2.4" />
          <circle cx="16" cy="16" r="4" fill="#c7d2fe" />
          <path
            d="M16 3v4M16 25v4M3 16h4M25 16h4"
            stroke={color}
            strokeWidth="2.2"
            strokeLinecap="round"
          />
        </svg>
      );
    case 'summon_squad':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <circle cx="16" cy="10" r="3.5" fill="#99f6e4" />
          <circle cx="9" cy="13" r="3" fill="#5eead4" />
          <circle cx="23" cy="13" r="3" fill="#5eead4" />
          <path
            d="M5 25c0-3 2-5 4.5-5M27 25c0-3-2-5-4.5-5M11 26c0-4 2.2-6.5 5-6.5s5 2.5 5 6.5"
            fill="none"
            stroke={color}
            strokeWidth="2.4"
            strokeLinecap="round"
          />
        </svg>
      );
    case 'recall_sanctuary':
      return (
        <svg viewBox="0 0 32 32" className="h-6 w-6">
          <circle cx="16" cy="16" r="9.5" fill="#1e293b" stroke="#fbbf24" strokeWidth="2.2" />
          <path
            d="M16 10c2.2 2.4 3.5 4.3 3.5 6.5a3.5 3.5 0 1 1-7 0c0-2.2 1.3-4.1 3.5-6.5Z"
            fill="#38bdf8"
          />
        </svg>
      );
    default:
      return (
        <svg viewBox="0 0 32 32" className="h-5 w-5 opacity-45">
          <rect
            x="6"
            y="6"
            width="20"
            height="20"
            rx="4"
            fill="none"
            stroke="#64748b"
            strokeWidth="1.8"
            strokeDasharray="3 3"
          />
        </svg>
      );
  }
};

export const ActionBar: React.FC<ActionBarProps> = ({
  slots,
  cooldowns,
  playerMana,
  boneShieldUnlocked,
  disabled,
  onTriggerAbility,
  onUpdateSlot,
  onSwapSlots,
  onOpenWowMenu,
}) => {
  const [editingSlot, setEditingSlot] = useState<number | null>(null);
  const [dragFromSlot, setDragFromSlot] = useState<number | null>(null);
  const [dragOverSlot, setDragOverSlot] = useState<number | null>(null);
  const popoverRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (editingSlot === null) return;
    const onOutside = (e: MouseEvent) => {
      if (popoverRef.current && !popoverRef.current.contains(e.target as Node)) {
        setEditingSlot(null);
      }
    };
    window.addEventListener('mousedown', onOutside);
    return () => window.removeEventListener('mousedown', onOutside);
  }, [editingSlot]);

  const activeEditSlot =
    editingSlot !== null ? slots.find((s) => s.slotIndex === editingSlot) : null;

  return (
    <div className="pointer-events-auto relative flex flex-col items-center">
      {/* Всплывающее меню настройки слота (по ПКМ на кнопке) */}
      {activeEditSlot && (
        <div
          ref={popoverRef}
          className="mb-2.5 w-[330px] rounded-xl border-2 border-amber-500/80 bg-[#141824] p-3 shadow-2xl"
        >
          <div className="flex items-center justify-between border-b border-stone-700 pb-1.5">
            <span className="text-xs font-bold text-amber-300">
              Кнопка #{activeEditSlot.slotIndex + 1} (клавиша {activeEditSlot.keyLabel})
            </span>
            <button
              type="button"
              onClick={() => setEditingSlot(null)}
              className="rounded p-0.5 text-stone-400 hover:bg-stone-800 hover:text-white cursor-pointer"
            >
              <X className="h-3.5 w-3.5" />
            </button>
          </div>

          <div className="mt-2 grid grid-cols-3 gap-2">
            <label className="col-span-2 flex flex-col gap-1 text-[11px] text-stone-300">
              Название кнопки
              <input
                type="text"
                maxLength={18}
                value={activeEditSlot.customLabel}
                onChange={(e) =>
                  onUpdateSlot(activeEditSlot.slotIndex, {
                    customLabel: e.target.value,
                  })
                }
                className="rounded border border-stone-600 bg-[#0c101a] px-2 py-1 text-xs text-stone-100 outline-none focus:border-amber-400"
              />
            </label>
            <label className="flex flex-col gap-1 text-[11px] text-stone-300">
              Клавиша
              <input
                type="text"
                maxLength={3}
                value={activeEditSlot.keyLabel}
                onChange={(e) =>
                  onUpdateSlot(activeEditSlot.slotIndex, {
                    keyLabel: e.target.value.slice(0, 3),
                  })
                }
                className="rounded border border-stone-600 bg-[#0c101a] px-2 py-1 text-center text-xs font-bold text-amber-300 outline-none focus:border-amber-400"
              />
            </label>
          </div>

          <div className="mt-2.5">
            <div className="mb-1 text-[11px] font-medium text-stone-300">
              Выбрать умение на кнопку:
            </div>
            <div className="thin-scroll grid max-h-44 grid-cols-2 gap-1 overflow-y-auto pr-1">
              {ABILITY_CATALOG.map((ab) => {
                const selected = activeEditSlot.abilityId === ab.id;
                return (
                  <button
                    key={ab.id}
                    type="button"
                    onClick={() => {
                      soundSynth.playUiClick();
                      onUpdateSlot(activeEditSlot.slotIndex, {
                        abilityId: ab.id,
                        customLabel: ab.defaultLabel,
                      });
                    }}
                    className={`flex items-center gap-1.5 rounded border px-2 py-1.5 text-left text-[11px] transition-colors cursor-pointer ${
                      selected
                        ? 'border-amber-400 bg-amber-500/20 text-amber-200 font-semibold'
                        : 'border-stone-700 bg-[#1a2030] text-stone-200 hover:border-stone-500'
                    }`}
                  >
                    <span
                      className="h-2 w-2 shrink-0 rounded-full"
                      style={{ backgroundColor: ab.accentColor }}
                    />
                    <span className="truncate">{ab.defaultLabel}</span>
                  </button>
                );
              })}
            </div>
          </div>
        </div>
      )}

      {/* Основная панель из 10 кнопок в стиле World of Warcraft */}
      <div className="flex items-end gap-1.5 rounded-xl border-2 border-amber-500/75 bg-[#121622] px-2.5 py-2 shadow-2xl">
        {/* Левая декоративная заглушка в стиле WoW грифона */}
        <div className="hidden sm:flex h-12 w-3 items-center justify-center rounded-l border border-amber-600/50 bg-gradient-to-b from-amber-600/30 to-stone-900 text-[10px] font-bold text-amber-300">
          ✦
        </div>

        <div className="flex items-center gap-1 sm:gap-1.5">
          {slots.map((slot) => {
            const meta = getAbilityMeta(slot.abilityId);
            const cd = cooldowns[slot.abilityId] || 0;
            const totalCd = meta.cooldown || 1;
            const cdPct = cd > 0 ? Math.min(100, (cd / totalCd) * 100) : 0;
            const notEnoughMana =
              meta.manaCost > 0 && playerMana < meta.manaCost;
            const isEmpty = slot.abilityId === 'empty';
            const isTalentLocked =
              slot.abilityId === 'bone_shield' && !boneShieldUnlocked;
            const isDragTarget = dragOverSlot === slot.slotIndex;

            return (
              <div
                key={slot.slotIndex}
                draggable
                onDragStart={(e) => {
                  setDragFromSlot(slot.slotIndex);
                  e.dataTransfer.setData('text/plain', String(slot.slotIndex));
                  e.dataTransfer.effectAllowed = 'move';
                }}
                onDragOver={(e) => {
                  e.preventDefault();
                  e.dataTransfer.dropEffect = 'move';
                  if (dragOverSlot !== slot.slotIndex) {
                    setDragOverSlot(slot.slotIndex);
                  }
                }}
                onDragLeave={() => {
                  if (dragOverSlot === slot.slotIndex) {
                    setDragOverSlot(null);
                  }
                }}
                onDrop={(e) => {
                  e.preventDefault();
                  const fromStr = e.dataTransfer.getData('text/plain');
                  const fromIdx =
                    dragFromSlot !== null ? dragFromSlot : Number(fromStr);
                  setDragFromSlot(null);
                  setDragOverSlot(null);
                  if (!Number.isNaN(fromIdx) && fromIdx !== slot.slotIndex) {
                    soundSynth.playUiClick();
                    onSwapSlots(fromIdx, slot.slotIndex);
                  }
                }}
                onDragEnd={() => {
                  setDragFromSlot(null);
                  setDragOverSlot(null);
                }}
                className="flex flex-col items-center"
              >
                <button
                  type="button"
                  title={`${slot.customLabel} [${slot.keyLabel}] — ${meta.description} (Перетащите иконку для смены места · ПКМ — настроить)`}
                  disabled={disabled}
                  onClick={() => onTriggerAbility(slot.abilityId)}
                  onContextMenu={(e) => {
                    e.preventDefault();
                    soundSynth.playUiClick();
                    setEditingSlot((prev) =>
                      prev === slot.slotIndex ? null : slot.slotIndex
                    );
                  }}
                  className={`group relative flex h-12 w-12 items-center justify-center rounded-lg border-2 transition-transform active:scale-95 cursor-pointer ${
                    isDragTarget
                      ? 'border-teal-300 bg-[#22304a] scale-105'
                      : editingSlot === slot.slotIndex
                      ? 'border-amber-300 bg-[#1e263b]'
                      : isEmpty
                      ? 'border-stone-700 bg-[#0d111b] hover:border-stone-500'
                      : isTalentLocked
                      ? 'border-stone-600 bg-[#141925] opacity-70'
                      : notEnoughMana
                      ? 'border-sky-800 bg-[#141a2b] opacity-75'
                      : 'border-amber-500/70 bg-[#1a2234] hover:border-amber-300'
                  }`}
                >
                  {/* Иконка умения */}
                  <AbilityIcon
                    abilityId={slot.abilityId}
                    color={meta.accentColor}
                  />

                  {/* Цифра клавиши (1..4..0) в левом верхнем углу */}
                  <span className="absolute left-1 top-0.5 text-[10px] font-bold leading-none text-amber-200 drop-shadow">
                    {slot.keyLabel}
                  </span>

                  {/* Замок таланта (если Костяной щит ещё не открыт в ветке талантов) */}
                  {isTalentLocked && (
                    <span className="absolute right-0.5 top-0.5 rounded bg-black/75 p-0.5 text-amber-300">
                      <Lock className="h-2.5 w-2.5" />
                    </span>
                  )}

                  {/* Расход маны в правом нижнем углу */}
                  {meta.manaCost > 0 && (
                    <span
                      className={`absolute bottom-0.5 right-1 text-[9px] font-bold leading-none ${
                        notEnoughMana ? 'text-red-400' : 'text-sky-300'
                      }`}
                    >
                      {meta.manaCost}
                    </span>
                  )}

                  {/* Наложение перезарядки */}
                  {cd > 0.05 && (
                    <div className="absolute inset-0 flex items-center justify-center overflow-hidden rounded-md bg-black/65">
                      <div
                        className="absolute bottom-0 left-0 right-0 bg-amber-500/20"
                        style={{ height: `${cdPct}%` }}
                      />
                      <span className="relative text-xs font-bold text-amber-200 font-mono-tabular">
                        {cd >= 1 ? Math.ceil(cd) : cd.toFixed(1)}
                      </span>
                    </div>
                  )}
                </button>

                {/* Редактируемое название кнопки */}
                <span
                  onClick={() => {
                    soundSynth.playUiClick();
                    setEditingSlot(slot.slotIndex);
                  }}
                  title="Нажмите или ПКМ по кнопке, чтобы изменить название"
                  className="mt-0.5 max-w-[54px] truncate text-center text-[9px] font-medium text-stone-300 hover:text-amber-300 cursor-pointer"
                >
                  {slot.customLabel || meta.defaultLabel}
                </span>
              </div>
            );
          })}
        </div>

        {/* Быстрая кнопка настройки панели */}
        <button
          type="button"
          title="Настроить названия кнопок, умения и громкость в меню WoW (Esc)"
          onClick={() => {
            soundSynth.playUiClick();
            onOpenWowMenu();
          }}
          className="mb-3.5 ml-1 flex h-9 w-8 shrink-0 items-center justify-center rounded-lg border border-amber-500/60 bg-[#1a2234] text-amber-300 hover:border-amber-300 hover:text-white cursor-pointer"
        >
          <SlidersHorizontal className="h-4 w-4" />
        </button>
      </div>
    </div>
  );
};
