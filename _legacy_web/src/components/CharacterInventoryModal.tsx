import React, { useEffect, useState } from 'react';
import { Backpack, Lock, RotateCw, Shield, Sparkles, Trash2, X } from 'lucide-react';
import {
  EQUIP_SLOT_LABELS,
  EQUIP_SLOT_LEFT,
  EQUIP_SLOT_RIGHT,
  RARITY_META,
} from '../scene/constants';
import { evaluateItemUpgrade, getItemDisassembleXp } from '../scene/lootAndTalents';
import {
  ComputedStats,
  EquipSlotId,
  EquippedGear,
  InventoryItem,
  ItemRarity,
} from '../types/game';

interface CharacterInventoryModalProps {
  open: boolean;
  onClose: () => void;
  playerLevel: number;
  stats: ComputedStats;
  equipped: EquippedGear;
  inventory: (InventoryItem | null)[];
  baseSlots: number;
  unlockedExtraSlots: number;
  maxExtraSlots: number;
  onEquipOrUse: (index: number) => void;
  onDisassembleItem: (index: number) => void;
  onUnequipSlot: (slot: EquipSlotId) => void;
  onDiscardItem: (index: number) => void;
  renderPortrait: (yaw: number) => string | null;
}

const RARITY_STROKE: Record<ItemRarity, string> = {
  common: '#cbd5e1',
  uncommon: '#34d399',
  rare: '#38bdf8',
  epic: '#c084fc',
  legendary: '#fbbf24',
};

const RARITY_FILL: Record<ItemRarity, string> = {
  common: '#475569',
  uncommon: '#065f46',
  rare: '#075985',
  epic: '#581c87',
  legendary: '#78350f',
};

const ItemIllustration: React.FC<{
  item: InventoryItem;
  sizeClass?: string;
}> = ({ item, sizeClass = 'h-8 w-8' }) => {
  const stroke = RARITY_STROKE[item.rarity];
  const fill = RARITY_FILL[item.rarity];

  if (item.kind === 'boss_bag') {
    return (
      <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
        <path
          d="M11 8 L21 8 L19 11 L13 11 Z"
          fill="#92400e"
          stroke={stroke}
          strokeWidth="1.5"
        />
        <path
          d="M9 12 C6 15 6 26 11 27 L21 27 C26 26 26 15 23 12 Z"
          fill={fill}
          stroke={stroke}
          strokeWidth="1.6"
        />
        <circle cx="16" cy="19" r="3" fill="#fbbf24" />
      </svg>
    );
  }

  switch (item.slot) {
    case 'head':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <path
            d="M7 25 L8 13 C9 7 14 5 16 5 C18 5 23 7 24 13 L25 25 L20 23 L16 26 L12 23 Z"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
          <circle cx="13" cy="16" r="1.7" fill="#38bdf8" />
          <circle cx="19" cy="16" r="1.7" fill="#38bdf8" />
        </svg>
      );
    case 'neck':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <path
            d="M8 7 C8 15 12 19 16 19 C20 19 24 15 24 7"
            fill="none"
            stroke={stroke}
            strokeWidth="1.8"
          />
          <polygon
            points="16,16 21,22 16,28 11,22"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
          <circle cx="16" cy="22" r="2" fill={stroke} />
        </svg>
      );
    case 'chest':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <path
            d="M6 10 L11 6 L16 9 L21 6 L26 10 L23 15 L22 27 L10 27 L9 15 Z"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
          <line x1="16" y1="9" x2="16" y2="27" stroke={stroke} strokeWidth="1.2" />
        </svg>
      );
    case 'waist':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <rect
            x="4"
            y="13"
            width="24"
            height="6"
            rx="2"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
          <rect
            x="12"
            y="11"
            width="8"
            height="10"
            rx="1.5"
            fill="#1e293b"
            stroke={stroke}
            strokeWidth="1.6"
          />
        </svg>
      );
    case 'legs':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <path
            d="M9 6 L23 6 L24 26 L18 26 L16 15 L14 26 L8 26 Z"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
        </svg>
      );
    case 'hands':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <path
            d="M8 14 L8 9 L11 9 L11 14 L13 8 L16 8 L16 14 L18 8 L21 8 L21 14 L24 12 L24 22 L19 26 L11 26 L8 21 Z"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.5"
          />
        </svg>
      );
    case 'ring1':
    case 'ring2':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <circle
            cx="16"
            cy="18"
            r="8"
            fill="none"
            stroke={stroke}
            strokeWidth="3"
          />
          <polygon
            points="16,5 20,10 16,13 12,10"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.4"
          />
        </svg>
      );
    case 'trinket1':
    case 'trinket2':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <rect
            x="8"
            y="6"
            width="16"
            height="20"
            rx="2"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
          <circle cx="16" cy="16" r="4" fill="#38bdf8" />
          <line x1="11" y1="6" x2="11" y2="26" stroke={stroke} strokeWidth="1.2" />
        </svg>
      );
    case 'staff':
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <line
            x1="8"
            y1="27"
            x2="21"
            y2="9"
            stroke="#94a3b8"
            strokeWidth="2.4"
            strokeLinecap="round"
          />
          <circle
            cx="22"
            cy="8"
            r="4.5"
            fill={fill}
            stroke={stroke}
            strokeWidth="1.6"
          />
          <circle cx="22" cy="8" r="1.8" fill="#38bdf8" />
        </svg>
      );
    case 'wand':
    default:
      return (
        <svg viewBox="0 0 32 32" className={sizeClass} aria-hidden="true">
          <line
            x1="7"
            y1="25"
            x2="21"
            y2="11"
            stroke={stroke}
            strokeWidth="2.2"
            strokeLinecap="round"
          />
          <polygon
            points="23,5 25,9 29,9 26,12 27,16 23,13 19,16 20,12 17,9 21,9"
            fill="#38bdf8"
          />
        </svg>
      );
  }
};

function formatItemStats(item: InventoryItem): string {
  const parts: string[] = [];
  if (item.stats.spellPower) parts.push(`+${item.stats.spellPower} сила закл.`);
  if (item.stats.maxMana) parts.push(`+${item.stats.maxMana} макс. мана`);
  if (item.stats.manaRegen) parts.push(`+${item.stats.manaRegen} реген маны/с`);
  if (item.stats.maxHp) parts.push(`+${item.stats.maxHp} ОЗ`);
  if (item.stats.armor) parts.push(`+${item.stats.armor} броня`);
  if (item.stats.minionDamagePct)
    parts.push(`+${item.stats.minionDamagePct}% урон нежити`);
  return parts.join(' · ') || item.description;
}

export const CharacterInventoryModal: React.FC<CharacterInventoryModalProps> = ({
  open,
  onClose,
  playerLevel,
  stats,
  equipped,
  inventory,
  baseSlots,
  unlockedExtraSlots,
  maxExtraSlots,
  onEquipOrUse,
  onDisassembleItem,
  onUnequipSlot,
  onDiscardItem,
  renderPortrait,
}) => {
  const [portraitYaw, setPortraitYaw] = useState(0.25);
  const [portraitSrc, setPortraitSrc] = useState<string | null>(null);
  const [selectedIdx, setSelectedIdx] = useState<number | null>(null);
  const [hoveredItem, setHoveredItem] = useState<{
    item: InventoryItem;
    comparison?: { status: 'upgrade' | 'downgrade'; delta: number };
  } | null>(null);

  useEffect(() => {
    if (!open) {
      setSelectedIdx(null);
      return;
    }
    setPortraitSrc(renderPortrait(portraitYaw));
  }, [open, portraitYaw, renderPortrait, equipped]);

  if (!open) return null;

  const totalUnlocked = baseSlots + unlockedExtraSlots;
  const totalCapacity = baseSlots + maxExtraSlots;
  const selectedItem =
    selectedIdx !== null && selectedIdx < totalUnlocked
      ? inventory[selectedIdx]
      : null;

  const renderEquipSlot = (slot: EquipSlotId) => {
    const item = equipped[slot];
    const meta = item ? RARITY_META[item.rarity] : null;
    return (
      <button
        key={slot}
        type="button"
        onClick={() => item && onUnequipSlot(slot)}
        onMouseEnter={() => item && setHoveredItem({ item })}
        onMouseLeave={() => setHoveredItem(null)}
        className={`flex h-12 w-full items-center gap-2 rounded-lg border px-2 text-left transition-colors cursor-pointer ${
          item && meta
            ? `${meta.border} ${meta.bg}`
            : 'border-stone-700/80 bg-stone-900/70 hover:border-stone-600'
        }`}
      >
        <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded border border-stone-700/70 bg-black/35">
          {item ? (
            <ItemIllustration item={item} sizeClass="h-6 w-6" />
          ) : (
            <span className="text-[10px] text-stone-600">—</span>
          )}
        </div>
        <div className="min-w-0 flex-1">
          <div className="text-[10px] text-stone-400">
            {EQUIP_SLOT_LABELS[slot]}
          </div>
          <div
            className={`truncate text-xs font-medium ${
              meta ? meta.text : 'text-stone-500'
            }`}
          >
            {item ? item.name : 'Пусто'}
          </div>
        </div>
      </button>
    );
  };

  return (
    <div className="pointer-events-auto fixed inset-0 z-40 flex items-center justify-center bg-black/75 p-4">
      <div className="flex max-h-[92vh] w-full max-w-6xl flex-col gap-4 overflow-hidden rounded-xl border border-stone-700 bg-[#0f141e] p-5 shadow-2xl">
        <div className="flex items-center justify-between border-b border-stone-800 pb-3">
          <div className="flex items-center gap-2.5">
            <Shield className="h-5 w-5 text-amber-400" />
            <h2 className="font-display text-xl font-bold text-stone-100">
              Персонаж, экипировка и инвентарь (Уровень {playerLevel})
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="flex h-8 w-8 items-center justify-center rounded-lg border border-stone-700 bg-stone-800 text-stone-300 hover:text-white cursor-pointer"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="grid gap-5 overflow-y-auto pr-1 lg:grid-cols-[1.15fr_1fr]">
          {/* Левая половина: Окно персонажа (как в WoW) */}
          <div className="flex flex-col gap-3 rounded-xl border border-stone-800 bg-[#0b0f17] p-3.5">
            <div className="grid grid-cols-[1fr_210px_1fr] items-start gap-3">
              <div className="flex flex-col gap-2">
                {EQUIP_SLOT_LEFT.map(renderEquipSlot)}
              </div>

              <div className="flex flex-col items-center gap-2">
                <div className="relative flex h-[280px] w-full items-center justify-center overflow-hidden rounded-lg border border-stone-700/80 bg-[#111724]">
                  {portraitSrc ? (
                    <img
                      src={portraitSrc}
                      alt="3D модель Некроманта"
                      className="h-full w-full object-contain"
                    />
                  ) : (
                    <span className="text-xs text-stone-500">Загрузка...</span>
                  )}
                  <button
                    type="button"
                    onClick={() => setPortraitYaw((y) => y + 0.6)}
                    title="Повернуть модель"
                    className="absolute bottom-2 right-2 flex h-7 w-7 items-center justify-center rounded-md border border-stone-600 bg-stone-900/90 text-stone-200 hover:bg-stone-700 cursor-pointer"
                  >
                    <RotateCw className="h-3.5 w-3.5" />
                  </button>
                </div>

                <div className="w-full rounded-lg border border-stone-800 bg-stone-900/75 p-2.5 text-[11px] text-stone-300 font-mono-tabular">
                  <div className="flex justify-between">
                    <span>Сила закл.</span>
                    <span className="text-sky-300">{stats.spellPower}</span>
                  </div>
                  <div className="flex justify-between">
                    <span>Макс. ОЗ / Броня</span>
                    <span className="text-teal-300">
                      {stats.maxHp} / {stats.armor}
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span>Макс. мана / Реген</span>
                    <span className="text-blue-300">
                      {stats.maxMana} (+{stats.manaRegen.toFixed(1)}/с)
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span>Урон нежити</span>
                    <span className="text-amber-300">
                      {Math.round(stats.minionDamageMult * 100)}%
                    </span>
                  </div>
                </div>
              </div>

              <div className="flex flex-col gap-2">
                {EQUIP_SLOT_RIGHT.map(renderEquipSlot)}
              </div>
            </div>
          </div>

          {/* Правая половина: Инвентарь (30 базовых ячеек + 8 ячеек сумок босса) */}
          <div className="flex flex-col gap-3 rounded-xl border border-stone-800 bg-[#0b0f17] p-3.5">
            <div className="flex items-center justify-between text-xs">
              <div className="flex items-center gap-1.5 font-semibold text-stone-200">
                <Backpack className="h-4 w-4 text-amber-400" />
                <span>
                  Сумка ({totalUnlocked} / {totalCapacity} ячеек)
                </span>
              </div>
              <span className="text-stone-400">
                Сумки босса: {unlockedExtraSlots} / {maxExtraSlots} (0.5%)
              </span>
            </div>

            {/* 8 слотов для сумок босса */}
            <div className="grid grid-cols-8 gap-1.5 rounded-lg border border-stone-800 bg-stone-900/60 p-2">
              {Array.from({ length: maxExtraSlots }).map((_, idx) => {
                const opened = idx < unlockedExtraSlots;
                return (
                  <div
                    key={idx}
                    title={
                      opened
                        ? 'Дополнительная сумка босса активирована (+1 ячейка)'
                        : 'Закрыто: выбивается только с босса (шанс 0.5%)'
                    }
                    className={`flex h-8 items-center justify-center rounded border text-[10px] font-semibold ${
                      opened
                        ? 'border-purple-500/80 bg-purple-950/50 text-purple-200'
                        : 'border-stone-700/70 bg-stone-900 text-stone-600'
                    }`}
                  >
                    {opened ? '+1' : <Lock className="h-3 w-3" />}
                  </div>
                );
              })}
            </div>

            {/* Сетка инвентаря с прорисовкой предметов, зелёным + (лучше) и красным - (хуже) */}
            <div className="grid grid-cols-6 gap-1.5">
              {inventory.slice(0, totalCapacity).map((item, idx) => {
                const locked = idx >= totalUnlocked;
                const meta = item ? RARITY_META[item.rarity] : null;
                const comparison = item
                  ? evaluateItemUpgrade(
                      item,
                      equipped,
                      unlockedExtraSlots,
                      maxExtraSlots
                    )
                  : null;

                const isSelected = selectedIdx === idx;
                return (
                  <div
                    key={idx}
                    className={`group relative flex h-14 items-center justify-center rounded-md border transition-colors ${
                      locked
                        ? 'border-stone-800 bg-stone-950/80 text-stone-700'
                        : isSelected && item
                        ? 'border-amber-300 bg-amber-950/40 ring-1 ring-amber-400'
                        : item && meta
                        ? `${meta.border} ${meta.bg} hover:brightness-110`
                        : 'border-stone-800 bg-stone-900/60'
                    }`}
                    onMouseEnter={() =>
                      item &&
                      comparison &&
                      setHoveredItem({ item, comparison })
                    }
                    onMouseLeave={() => setHoveredItem(null)}
                  >
                    {locked ? (
                      <Lock className="h-3.5 w-3.5" />
                    ) : item ? (
                      <>
                        <button
                          type="button"
                          onClick={() =>
                            setSelectedIdx((prev) => (prev === idx ? null : idx))
                          }
                          onDoubleClick={() => {
                            onEquipOrUse(idx);
                            setSelectedIdx(null);
                          }}
                          title={`${item.name} — нажмите, чтобы выбрать (надеть или разобрать на опыт)`}
                          className="flex h-full w-full flex-col items-center justify-center p-1 cursor-pointer"
                        >
                          <ItemIllustration item={item} sizeClass="h-8 w-8" />
                          <span
                            className={`mt-0.5 w-full truncate text-center text-[9px] leading-none ${
                              meta ? meta.text : 'text-stone-300'
                            }`}
                          >
                            {item.name.split(' ')[0]}
                          </span>
                        </button>

                        {/* Зелёный плюсик справа, если предмет лучше надетого */}
                        {comparison?.status === 'upgrade' && (
                          <span
                            title="Вещь лучше надетой"
                            className="pointer-events-none absolute right-1 top-1 flex h-3.5 w-3.5 items-center justify-center rounded-sm bg-emerald-600 text-[11px] font-bold leading-none text-white shadow"
                          >
                            +
                          </span>
                        )}

                        {/* Красный минус в нижней части, если предмет уже не актуален */}
                        {comparison?.status === 'downgrade' && (
                          <span
                            title="Вещь слабее текущей"
                            className="pointer-events-none absolute bottom-0.5 right-1 flex h-3.5 w-3.5 items-center justify-center rounded-sm bg-red-600 text-[11px] font-bold leading-none text-white shadow"
                          >
                            −
                          </span>
                        )}

                        <button
                          type="button"
                          onClick={() => {
                            if (selectedIdx === idx) setSelectedIdx(null);
                            onDiscardItem(idx);
                          }}
                          title="Выбросить предмет"
                          className="absolute left-0.5 top-0.5 hidden rounded bg-black/75 p-0.5 text-stone-400 hover:text-red-400 group-hover:block cursor-pointer"
                        >
                          <Trash2 className="h-3 w-3" />
                        </button>
                      </>
                    ) : null}
                  </div>
                );
              })}
            </div>

            {/* Панель выбора действия над нажатым предметом: Надеть или Разобрать на опыт */}
            {selectedItem && selectedIdx !== null && (
              <div className="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-amber-500/70 bg-[#151b2b] px-3 py-2 text-xs">
                <div className="min-w-0 flex-1">
                  <div
                    className={`truncate font-semibold ${
                      RARITY_META[selectedItem.rarity].text
                    }`}
                  >
                    {selectedItem.name}
                  </div>
                  <div className="truncate text-[11px] text-stone-300">
                    {formatItemStats(selectedItem)}
                  </div>
                </div>
                <div className="flex items-center gap-1.5 shrink-0">
                  <button
                    type="button"
                    onClick={() => {
                      onEquipOrUse(selectedIdx);
                      setSelectedIdx(null);
                    }}
                    className="rounded-md bg-emerald-600 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-emerald-500 cursor-pointer"
                  >
                    {selectedItem.kind === 'boss_bag' ? 'Открыть сумку' : 'Надеть'}
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      onDisassembleItem(selectedIdx);
                      setSelectedIdx(null);
                    }}
                    className="flex items-center gap-1 rounded-md bg-amber-600 px-2.5 py-1 text-[11px] font-semibold text-slate-950 hover:bg-amber-500 cursor-pointer"
                  >
                    <Sparkles className="h-3 w-3" />
                    Разобрать (+{getItemDisassembleXp(selectedItem)} опыта)
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      onDiscardItem(selectedIdx);
                      setSelectedIdx(null);
                    }}
                    title="Выбросить предмет"
                    className="rounded-md border border-stone-700 bg-stone-800 p-1 text-stone-300 hover:text-red-400 cursor-pointer"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                  </button>
                </div>
              </div>
            )}

            {/* Подсказка по предмету под курсором */}
            <div className="min-h-[60px] rounded-lg border border-stone-800 bg-stone-900/70 px-3 py-2 text-xs">
              {hoveredItem ? (
                <div>
                  <div className="flex items-center justify-between gap-2">
                    <span
                      className={`font-semibold ${
                        RARITY_META[hoveredItem.item.rarity].text
                      }`}
                    >
                      {hoveredItem.item.name} (ур. предм.{' '}
                      {hoveredItem.item.itemLevel})
                    </span>
                    {hoveredItem.comparison && (
                      <span
                        className={`text-[11px] font-semibold ${
                          hoveredItem.comparison.status === 'upgrade'
                            ? 'text-emerald-400'
                            : 'text-red-400'
                        }`}
                      >
                        {hoveredItem.comparison.status === 'upgrade'
                          ? `▲ Лучше текущей (+${hoveredItem.comparison.delta})`
                          : `▼ Слабее текущей (${hoveredItem.comparison.delta})`}
                      </span>
                    )}
                  </div>
                  <div className="mt-0.5 text-stone-300">
                    {formatItemStats(hoveredItem.item)}
                  </div>
                </div>
              ) : (
                <div className="text-stone-500">
                  Зелёный «+» справа — предмет сильнее надетого; красный «−»
                  внизу — слабее. Нажмите на предмет, чтобы надеть или разобрать
                  на опыт.
                </div>
              )}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
