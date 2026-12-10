import React from 'react';
import { Lock, RotateCcw, Shield, Sparkles, Users, X } from 'lucide-react';
import { MAX_SUMMON_CAP, TALENT_DEFS } from '../scene/constants';
import { canAllocateTalent } from '../scene/lootAndTalents';
import { ComputedStats, TalentDef, TalentId, TalentRanks } from '../types/game';

interface TalentTreeModalProps {
  open: boolean;
  onClose: () => void;
  playerLevel: number;
  talentPoints: number;
  talents: TalentRanks;
  stats: ComputedStats;
  onAllocate: (id: TalentId) => void;
  onRespec: () => void;
}

export const TalentTreeModal: React.FC<TalentTreeModalProps> = ({
  open,
  onClose,
  playerLevel,
  talentPoints,
  talents,
  stats,
  onAllocate,
  onRespec,
}) => {
  if (!open) return null;

  const byId = Object.fromEntries(
    TALENT_DEFS.map((t) => [t.id, t])
  ) as Record<TalentId, TalentDef>;

  const renderNode = (id: TalentId, compact = false) => {
    const def = byId[id];
    const rank = talents[def.id];
    const maxed = rank >= def.maxRank;
    const canAlloc = canAllocateTalent(
      talents,
      def.id,
      playerLevel,
      talentPoints
    );
    const levelBlocked = playerLevel < def.minPlayerLevel;
    const reqBlocked =
      def.requires && talents[def.requires.id] < def.requires.minRank;

    return (
      <div
        key={def.id}
        className={`relative flex flex-col justify-between rounded-xl border-2 transition-colors ${
          compact ? 'p-2.5' : 'p-3'
        } ${
          maxed
            ? 'border-amber-400 bg-amber-950/35 shadow-[0_0_12px_rgba(251,191,36,0.18)]'
            : rank > 0
            ? 'border-teal-500 bg-teal-950/35'
            : canAlloc
            ? 'border-sky-500/80 bg-[#151d2e]'
            : 'border-stone-700/85 bg-[#111521] opacity-85'
        }`}
      >
        <div>
          <div className="flex items-start justify-between gap-2">
            <span className="text-xs font-bold leading-tight text-stone-100">
              {def.name}
            </span>
            <span
              className={`shrink-0 rounded border px-1.5 py-0.5 font-mono-tabular text-[10px] font-bold ${
                maxed
                  ? 'border-amber-500/70 bg-amber-500/20 text-amber-200'
                  : rank > 0
                  ? 'border-teal-500/60 bg-teal-500/20 text-teal-200'
                  : 'border-stone-700 bg-stone-900 text-stone-300'
              }`}
            >
              {rank}/{def.maxRank}
            </span>
          </div>
          <p className="mt-1.5 text-[11px] leading-snug text-stone-300">
            {def.description}
          </p>
        </div>

        <div className="mt-2.5 flex items-center justify-between gap-1.5 border-t border-stone-800/90 pt-2">
          <span className="flex items-center gap-1 text-[10px] text-stone-400">
            {levelBlocked ? (
              <>
                <Lock className="h-3 w-3 text-amber-400" />
                <span>Нужен ур. {def.minPlayerLevel}</span>
              </>
            ) : reqBlocked ? (
              <>
                <Lock className="h-3 w-3 text-stone-400" />
                <span>Нужен пред. талант</span>
              </>
            ) : maxed ? (
              <span className="text-amber-300">Макс. ранг</span>
            ) : (
              <span className="text-teal-300">Готово</span>
            )}
          </span>
          <button
            type="button"
            disabled={!canAlloc}
            onClick={() => onAllocate(def.id)}
            className="rounded-md bg-teal-600 px-2.5 py-1 text-[11px] font-semibold text-white transition-colors hover:bg-teal-500 disabled:bg-stone-800 disabled:text-stone-500 whitespace-nowrap cursor-pointer"
          >
            {maxed ? 'Макс.' : '+ Изучить'}
          </button>
        </div>
      </div>
    );
  };

  const lineColor = (unlocked: boolean) =>
    unlocked ? '#2dd4bf' : '#475569';

  return (
    <div className="pointer-events-auto fixed inset-0 z-40 flex items-center justify-center bg-black/75 p-3">
      <div className="flex max-h-[92vh] w-full max-w-6xl flex-col gap-3.5 overflow-hidden rounded-2xl border-2 border-amber-500/75 bg-[#0f141e] p-5 shadow-2xl">
        {/* Шапка дерева талантов */}
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-stone-800 pb-3">
          <div>
            <h2 className="font-display text-xl font-bold text-amber-200">
              Дерево талантов (Уровень {playerLevel})
            </h2>
            <p className="mt-0.5 text-xs text-stone-300">
              Свободные очки:{' '}
              <strong className="text-amber-300">{talentPoints}</strong>
              {' · '}
              Отряд: Танки {stats.tankCount}/2 · Миньоны {stats.minionCount} ·
              Арбалетчики {stats.crossbowCount}/5 · Маги {stats.mageCount}/5 ·{' '}
              <strong className="text-teal-300">
                {stats.totalSummonCap}/{MAX_SUMMON_CAP}
              </strong>
            </p>
          </div>
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={onRespec}
              className="flex items-center gap-1.5 rounded-lg border border-stone-700 bg-stone-800 px-3 py-1.5 text-xs font-medium text-stone-200 hover:bg-stone-700 cursor-pointer"
            >
              <RotateCcw className="h-3.5 w-3.5" />
              Сбросить таланты
            </button>
            <button
              type="button"
              onClick={onClose}
              className="flex h-8 w-8 items-center justify-center rounded-lg border border-stone-700 bg-stone-800 text-stone-300 hover:text-white cursor-pointer"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        {/* Визуальное дерево из 3 веток с линиями зависимостей */}
        <div className="thin-scroll grid gap-4 overflow-y-auto pr-1 lg:grid-cols-[1.55fr_1fr_1fr]">
          {/* ВЕТКА I: ЛЕГИОН НЕЖИТИ */}
          <div className="flex flex-col rounded-xl border border-teal-800/60 bg-[#0b1019] p-3.5">
            <div className="mb-3 flex items-center gap-2 border-b border-stone-800 pb-2 text-sm font-bold text-teal-300">
              <Users className="h-4 w-4" />
              <span>Ветка I: Легион Нежити</span>
            </div>

            {/* Ступень 1: Корень ветки (Призыв миньонов) */}
            <div className="mx-auto w-full max-w-[270px]">
              {renderNode('minion_ranks', true)}
            </div>

            {/* SVG разветвление от Призыва миньонов к 3 родам войск */}
            <svg
              viewBox="0 0 300 28"
              className="h-7 w-full shrink-0"
              preserveAspectRatio="none"
            >
              <path
                d="M150 0 V14 M50 14 H250 M50 14 V28 M150 14 V28 M250 14 V28"
                fill="none"
                stroke={lineColor(talents.minion_ranks >= 1)}
                strokeWidth="2.5"
              />
            </svg>

            {/* Ступень 2: Танки | Арбалетчики | Маги */}
            <div className="grid grid-cols-3 gap-2">
              {renderNode('tank_ranks', true)}
              {renderNode('crossbow_ranks', true)}
              {renderNode('mage_ranks', true)}
            </div>

            {/* Линия от Танков к Костяному бастиону */}
            <svg viewBox="0 0 300 24" className="h-6 w-full shrink-0">
              <path
                d="M50 0 V12 H150 V24"
                fill="none"
                stroke={lineColor(talents.tank_ranks >= 1)}
                strokeWidth="2.5"
              />
            </svg>

            {/* Ступень 3: Костяной бастион */}
            <div className="mx-auto w-full max-w-[270px]">
              {renderNode('bone_armor', true)}
            </div>

            <svg viewBox="0 0 100 20" className="mx-auto h-5 w-24 shrink-0">
              <line
                x1="50"
                y1="0"
                x2="50"
                y2="20"
                stroke={lineColor(talents.bone_armor >= 1)}
                strokeWidth="2.5"
              />
            </svg>

            {/* Ступень 4: Финал ветки — Легион */}
            <div className="mx-auto w-full max-w-[290px]">
              {renderNode('legion', true)}
            </div>
          </div>

          {/* ВЕТКА II: СОВМЕСТНАЯ (КОСТЯНОЙ ЩИТ, ЖАТВА, ПАКТ) */}
          <div className="flex flex-col rounded-xl border border-amber-700/60 bg-[#0b1019] p-3.5">
            <div className="mb-3 flex items-center gap-2 border-b border-stone-800 pb-2 text-sm font-bold text-amber-300">
              <Shield className="h-4 w-4" />
              <span>Ветка II: Совместная</span>
            </div>

            <div className="flex flex-1 flex-col justify-start">
              {renderNode('bone_shield')}

              <svg viewBox="0 0 100 24" className="mx-auto h-6 w-20 shrink-0">
                <line
                  x1="50"
                  y1="0"
                  x2="50"
                  y2="24"
                  stroke={lineColor(talents.bone_shield >= 1)}
                  strokeWidth="2.5"
                />
              </svg>

              {renderNode('soul_harvest')}

              <svg viewBox="0 0 100 24" className="mx-auto h-6 w-20 shrink-0">
                <line
                  x1="50"
                  y1="0"
                  x2="50"
                  y2="24"
                  stroke={lineColor(talents.soul_harvest >= 1)}
                  strokeWidth="2.5"
                />
              </svg>

              {renderNode('dark_pact')}
            </div>
          </div>

          {/* ВЕТКА III: ТЁМНАЯ МАГИЯ НЕКРОМАНТА */}
          <div className="flex flex-col rounded-xl border border-sky-700/60 bg-[#0b1019] p-3.5">
            <div className="mb-3 flex items-center gap-2 border-b border-stone-800 pb-2 text-sm font-bold text-sky-300">
              <Sparkles className="h-4 w-4" />
              <span>Ветка III: Тёмная магия</span>
            </div>

            <div className="flex flex-1 flex-col justify-start">
              {renderNode('skull_mastery')}

              <svg viewBox="0 0 100 24" className="mx-auto h-6 w-20 shrink-0">
                <line
                  x1="50"
                  y1="0"
                  x2="50"
                  y2="24"
                  stroke={lineColor(talents.skull_mastery >= 1)}
                  strokeWidth="2.5"
                />
              </svg>

              {renderNode('mana_well')}

              <svg viewBox="0 0 100 24" className="mx-auto h-6 w-20 shrink-0">
                <line
                  x1="50"
                  y1="0"
                  x2="50"
                  y2="24"
                  stroke={lineColor(talents.mana_well >= 1)}
                  strokeWidth="2.5"
                />
              </svg>

              {renderNode('frost_nova_skull')}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
