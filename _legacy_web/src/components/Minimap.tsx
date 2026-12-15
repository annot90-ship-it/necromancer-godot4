import React, { useEffect, useRef, useState } from 'react';
import { Compass, Maximize2, Minus, Moon, Plus, Sun, X } from 'lucide-react';
import {
  BOSS_ZONE_MIN_RADIUS,
  ISLAND_SHORE_RADIUS,
  MOB_LEVEL_SPECS,
  SAFE_ZONE_RADIUS,
} from '../scene/constants';
import { MinimapSnapshot } from '../types/game';

interface MinimapProps {
  snapshot: MinimapSnapshot;
  currentZoneName: string;
  gameTimeHours: number;
  worldMapOpen: boolean;
  onOpenWorldMap: () => void;
  onCloseWorldMap: () => void;
  onTeleportLevel: (level: number) => void;
}

const BIOME_FILLS = [
  { r: ISLAND_SHORE_RADIUS, color: '#a88b58' }, // 7. Пляж
  { r: 2668, color: '#454842' }, // 6. Берег
  { r: 2188, color: '#47515f' }, // 5. Горы
  { r: 1708, color: '#3b4350' }, // 4. Предгорье
  { r: 1228, color: '#1b3626' }, // 3. Болото
  { r: 748, color: '#382521' }, // 2. Пустошь
  { r: 268, color: '#4c542b' }, // 1. Зелёное предгорье
  { r: SAFE_ZONE_RADIUS, color: '#1d2d3d' }, // Святилище
];

function formatGameClock(hours: number): { timeStr: string; period: string; isDay: boolean } {
  const norm = ((hours % 24) + 24) % 24;
  const hh = Math.floor(norm);
  const mm = Math.floor((norm - hh) * 60);
  const timeStr = `${String(hh).padStart(2, '0')}:${String(mm).padStart(2, '0')}`;
  const isDay = norm >= 6 && norm < 20;
  const period =
    norm >= 6 && norm < 11
      ? 'Утро'
      : norm >= 11 && norm < 17
      ? 'День'
      : norm >= 17 && norm < 21
      ? 'Вечер'
      : 'Ночь';
  return { timeStr, period, isDay };
}

export const Minimap: React.FC<MinimapProps> = ({
  snapshot,
  currentZoneName,
  gameTimeHours,
  worldMapOpen,
  onOpenWorldMap,
  onCloseWorldMap,
  onTeleportLevel,
}) => {
  const miniCanvasRef = useRef<HTMLCanvasElement | null>(null);
  const worldCanvasRef = useRef<HTMLCanvasElement | null>(null);
  const [zoom, setZoom] = useState<number>(2.4);

  // Отрисовка круглой миникарты (приближена к игроку и мобам)
  useEffect(() => {
    const canvas = miniCanvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const size = 156;
    const cx = size / 2;
    const cy = size / 2;
    // Приближение к игроку и мобам; при уменьшении zoom видны границы расширенных биомов
    const viewRadiusMeters = 200 / zoom;
    const scale = cx / viewRadiusMeters;

    ctx.clearRect(0, 0, size, size);
    ctx.save();
    ctx.beginPath();
    ctx.arc(cx, cy, cx - 1, 0, Math.PI * 2);
    ctx.clip();

    ctx.fillStyle = '#0c2b3d'; // океан
    ctx.fillRect(0, 0, size, size);

    // Смещение мира относительно игрока (игрок всегда в центре круглой миникарты)
    const worldCenterX = cx - snapshot.playerX * scale;
    const worldCenterY = cy - snapshot.playerZ * scale;

    for (const b of BIOME_FILLS) {
      ctx.beginPath();
      ctx.arc(worldCenterX, worldCenterY, b.r * scale, 0, Math.PI * 2);
      ctx.fillStyle = b.color;
      ctx.fill();
    }

    // Границы биомов
    ctx.lineWidth = 1;
    ctx.strokeStyle = 'rgba(45, 212, 191, 0.45)';
    ctx.beginPath();
    ctx.arc(worldCenterX, worldCenterY, SAFE_ZONE_RADIUS * scale, 0, Math.PI * 2);
    ctx.stroke();

    ctx.strokeStyle = 'rgba(245, 158, 11, 0.45)';
    ctx.beginPath();
    ctx.arc(
      worldCenterX,
      worldCenterY,
      BOSS_ZONE_MIN_RADIUS * scale,
      0,
      Math.PI * 2
    );
    ctx.stroke();

    // Сущности
    for (const ent of snapshot.entities) {
      const dx = (ent.x - snapshot.playerX) * scale;
      const dy = (ent.z - snapshot.playerZ) * scale;
      if (dx * dx + dy * dy > cx * cx) continue;
      const sx = cx + dx;
      const sy = cy + dy;

      if (ent.kind === 'ally') {
        ctx.fillStyle = '#2dd4bf';
        ctx.beginPath();
        ctx.arc(sx, sy, 2.3, 0, Math.PI * 2);
        ctx.fill();
      } else if (ent.kind === 'loot') {
        ctx.fillStyle = '#facc15';
        ctx.fillRect(sx - 2.2, sy - 2.2, 4.4, 4.4);
      } else if (ent.kind === 'boss') {
        ctx.fillStyle = '#fbbf24';
        ctx.beginPath();
        ctx.arc(sx, sy, 4.5, 0, Math.PI * 2);
        ctx.fill();
        ctx.strokeStyle = '#78350f';
        ctx.lineWidth = 1;
        ctx.stroke();
      } else if (ent.kind === 'miniboss') {
        ctx.fillStyle = '#fb923c';
        ctx.beginPath();
        ctx.arc(sx, sy, 3.6, 0, Math.PI * 2);
        ctx.fill();
      } else {
        ctx.fillStyle =
          ent.tier === 'elite'
            ? '#c084fc'
            : ent.tier === 'heavy'
            ? '#38bdf8'
            : '#ef4444';
        ctx.beginPath();
        ctx.arc(sx, sy, ent.tier === 'elite' ? 3.0 : 2.3, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    // Стрелка игрока в центре
    ctx.save();
    ctx.translate(cx, cy);
    // В Three.js yaw=0 смотрит по +Z (вниз на карте), при росте yaw вращается к +X
    ctx.rotate(-snapshot.playerYaw + Math.PI);
    ctx.fillStyle = '#fef08a';
    ctx.beginPath();
    ctx.moveTo(0, -6);
    ctx.lineTo(4.5, 5);
    ctx.lineTo(0, 2.5);
    ctx.lineTo(-4.5, 5);
    ctx.closePath();
    ctx.fill();
    ctx.restore();

    ctx.restore();
  }, [snapshot, zoom]);

  // Отрисовка полной карты острова (Максимальная карта)
  useEffect(() => {
    if (!worldMapOpen) return;
    const canvas = worldCanvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const size = 500;
    const cx = size / 2;
    const cy = size / 2;
    const scale = (cx - 14) / ISLAND_SHORE_RADIUS;

    ctx.fillStyle = '#092436';
    ctx.fillRect(0, 0, size, size);

    for (const b of BIOME_FILLS) {
      ctx.beginPath();
      ctx.arc(cx, cy, b.r * scale, 0, Math.PI * 2);
      ctx.fillStyle = b.color;
      ctx.fill();
    }

    // Кольца границ зон
    ctx.lineWidth = 1;
    MOB_LEVEL_SPECS.forEach((spec) => {
      ctx.strokeStyle = 'rgba(255,255,255,0.16)';
      ctx.beginPath();
      ctx.arc(cx, cy, spec.maxRadius * scale, 0, Math.PI * 2);
      ctx.stroke();
    });

    ctx.strokeStyle = 'rgba(45, 212, 191, 0.7)';
    ctx.beginPath();
    ctx.arc(cx, cy, SAFE_ZONE_RADIUS * scale, 0, Math.PI * 2);
    ctx.stroke();

    // Подписи биомов на карте
    ctx.font = '600 11px Plus Jakarta Sans, sans-serif';
    ctx.fillStyle = 'rgba(241, 245, 249, 0.85)';
    ctx.textAlign = 'center';
    MOB_LEVEL_SPECS.forEach((spec) => {
      const midR = (spec.minRadius + spec.maxRadius) * 0.5 * scale;
      ctx.fillText(`${spec.level}. ${spec.biomeName}`, cx, cy - midR);
    });
    ctx.fillStyle = '#fcd34d';
    ctx.fillText(
      '7. Пляж (Боссы)',
      cx,
      cy - ((BOSS_ZONE_MIN_RADIUS + ISLAND_SHORE_RADIUS) * 0.5) * scale
    );

    // Мобы, мини-боссы, боссы и лут по всему острову
    for (const ent of snapshot.entities) {
      const sx = cx + ent.x * scale;
      const sy = cy + ent.z * scale;
      if (ent.kind === 'boss') {
        ctx.fillStyle = '#fbbf24';
        ctx.beginPath();
        ctx.arc(sx, sy, 4.5, 0, Math.PI * 2);
        ctx.fill();
      } else if (ent.kind === 'miniboss') {
        ctx.fillStyle = '#fb923c';
        ctx.beginPath();
        ctx.arc(sx, sy, 2.8, 0, Math.PI * 2);
        ctx.fill();
      } else if (ent.kind === 'loot') {
        ctx.fillStyle = '#fde047';
        ctx.fillRect(sx - 2, sy - 2, 4, 4);
      } else if (ent.kind === 'mob') {
        ctx.fillStyle = 'rgba(239, 68, 68, 0.72)';
        ctx.fillRect(sx - 1, sy - 1, 2, 2);
      }
    }

    // Позиция игрока на большой карте
    const px = cx + snapshot.playerX * scale;
    const py = cy + snapshot.playerZ * scale;
    ctx.fillStyle = '#2dd4bf';
    ctx.beginPath();
    ctx.arc(px, py, 5, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = '#ffffff';
    ctx.lineWidth = 1.5;
    ctx.stroke();
  }, [snapshot, worldMapOpen]);

  const clock = formatGameClock(gameTimeHours);

  return (
    <>
      {/* Круглая миникарта в правом верхнем углу */}
      <div className="pointer-events-auto flex flex-col items-center gap-1 pr-1">
        <div className="relative h-[164px] w-[164px] rounded-full border-2 border-stone-600/90 bg-[#0b1522] p-0.5 shadow-2xl">
          <button
            type="button"
            onClick={onOpenWorldMap}
            title="Нажмите, чтобы открыть полную карту острова (M)"
            className="block h-full w-full overflow-hidden rounded-full cursor-pointer"
          >
            <canvas
              ref={miniCanvasRef}
              width={156}
              height={156}
              className="h-full w-full rounded-full"
            />
          </button>

          {/* Кнопки приближения по правой дуге круглого обода миникарты (в стиле WoW) */}
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              setZoom((z) => Math.min(4.5, Number((z + 0.5).toFixed(1))));
            }}
            title="Приблизить миникарту"
            className="absolute -right-2 top-8 flex h-6 w-6 items-center justify-center rounded-full border border-amber-500/70 bg-[#0f131c] text-stone-200 hover:bg-stone-700 cursor-pointer"
          >
            <Plus className="h-3.5 w-3.5" />
          </button>
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              setZoom((z) => Math.max(1.0, Number((z - 0.5).toFixed(1))));
            }}
            title="Отдалить миникарту"
            className="absolute -right-2.5 top-[64px] flex h-6 w-6 items-center justify-center rounded-full border border-amber-500/70 bg-[#0f131c] text-stone-200 hover:bg-stone-700 cursor-pointer"
          >
            <Minus className="h-3.5 w-3.5" />
          </button>
          <button
            type="button"
            onClick={onOpenWorldMap}
            title="Максимальная карта (M)"
            className="absolute bottom-1 right-0.5 flex h-6 w-6 items-center justify-center rounded-full border border-stone-600 bg-[#0f131c] text-teal-300 hover:bg-stone-700 cursor-pointer"
          >
            <Maximize2 className="h-3 w-3" />
          </button>
        </div>

        <span className="max-w-[176px] truncate text-center text-[11px] font-medium text-stone-200">
          {currentZoneName} · {zoom.toFixed(1)}x
        </span>

        {/* Игровые часы под миникартой */}
        <div className="flex items-center gap-1.5 rounded-md border border-stone-700/80 bg-[#0f131c]/95 px-2.5 py-0.5 text-[11px] font-mono-tabular text-amber-200 shadow">
          {clock.isDay ? (
            <Sun className="h-3 w-3 text-amber-400" />
          ) : (
            <Moon className="h-3 w-3 text-sky-300" />
          )}
          <span>{clock.timeStr}</span>
          <span className="text-[10px] font-sans text-stone-400">
            ({clock.period})
          </span>
        </div>
      </div>

      {/* Максимальная (полная) карта острова */}
      {worldMapOpen && (
        <div className="pointer-events-auto fixed inset-0 z-40 flex items-center justify-center bg-black/75 p-4">
          <div className="flex w-full max-w-3xl flex-col gap-4 rounded-xl border border-stone-700 bg-[#0f141e] p-5 shadow-2xl">
            <div className="flex items-center justify-between border-b border-stone-800 pb-3">
              <div className="flex items-center gap-2">
                <Compass className="h-5 w-5 text-teal-400" />
                <h2 className="font-display text-xl font-bold text-stone-100">
                  Карта острова (7 кругов и Святилище)
                </h2>
              </div>
              <button
                type="button"
                onClick={onCloseWorldMap}
                className="flex h-8 w-8 items-center justify-center rounded-lg border border-stone-700 bg-stone-800 text-stone-300 hover:text-white cursor-pointer"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="flex flex-col items-center gap-4 md:flex-row md:items-start">
              <canvas
                ref={worldCanvasRef}
                width={500}
                height={500}
                className="w-full max-w-[460px] rounded-lg border border-stone-700"
              />

              <div className="flex flex-1 flex-col gap-3 text-xs text-stone-300">
                <div className="font-semibold text-stone-100">
                  Обозначения на карте
                </div>
                <div className="flex flex-col gap-1.5">
                  <div className="flex items-center gap-2">
                    <span className="h-3 w-3 rounded-full bg-teal-400" />
                    <span>Некромант (вы)</span>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="h-2.5 w-2.5 rounded-full bg-red-500" />
                    <span>Мобы (лёгкие, средние, тяжёлые, элитные)</span>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="h-3 w-3 rounded-full bg-orange-400" />
                    <span>Мини-боссы по периметру (4–7 в зоне)</span>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="h-3.5 w-3.5 rounded-full bg-amber-400" />
                    <span>Боссы пляжа (зона 7)</span>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="h-2.5 w-2.5 bg-yellow-300" />
                    <span>Выпавшая добыча / сумки</span>
                  </div>
                </div>

                <div className="mt-2 border-t border-stone-800 pt-3 font-semibold text-stone-100">
                  Быстрый переход в зону
                </div>
                <div className="grid grid-cols-2 gap-1.5">
                  <button
                    type="button"
                    onClick={() => {
                      onTeleportLevel(0);
                      onCloseWorldMap();
                    }}
                    className="rounded border border-teal-700/70 bg-teal-900/40 px-2.5 py-1.5 text-left text-teal-200 hover:bg-teal-800/60 cursor-pointer"
                  >
                    0. Святилище
                  </button>
                  {MOB_LEVEL_SPECS.map((s) => (
                    <button
                      key={s.level}
                      type="button"
                      onClick={() => {
                        onTeleportLevel(s.level);
                        onCloseWorldMap();
                      }}
                      className="rounded border border-stone-700 bg-stone-800/80 px-2.5 py-1.5 text-left text-stone-200 hover:bg-stone-700 cursor-pointer"
                    >
                      {s.level}. {s.biomeName}
                    </button>
                  ))}
                  <button
                    type="button"
                    onClick={() => {
                      onTeleportLevel(7);
                      onCloseWorldMap();
                    }}
                    className="rounded border border-amber-600/70 bg-amber-900/40 px-2.5 py-1.5 text-left text-amber-200 hover:bg-amber-800/60 cursor-pointer"
                  >
                    7. Пляж (Боссы)
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}
    </>
  );
};
