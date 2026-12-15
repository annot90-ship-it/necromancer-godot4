import * as THREE from 'three';

function createSeededRandom(seed: number) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

export interface ProceduralTextureSet {
  flagstoneAlbedo: THREE.CanvasTexture;
  flagstoneBump: THREE.CanvasTexture;
  daisRunes: THREE.CanvasTexture;
  pillarStone: THREE.CanvasTexture;
  contactShadow: THREE.CanvasTexture;
  toonGradient: THREE.DataTexture;
  dispose: () => void;
}

export function createProceduralTextures(
  maxAnisotropy: number
): ProceduralTextureSet {
  const rand = createSeededRandom(4219);

  // Мультяшная ступенчатая карта градиента (cel-shading)
  const gradBytes = new Uint8Array([92, 148, 208, 255]);
  const toonGradient = new THREE.DataTexture(
    gradBytes,
    4,
    1,
    THREE.RedFormat
  );
  toonGradient.minFilter = THREE.NearestFilter;
  toonGradient.magFilter = THREE.NearestFilter;
  toonGradient.generateMipmaps = false;
  toonGradient.needsUpdate = true;

  // 1. Flagstone Courtyard Albedo + Bump (256x256 для экономии видеопамяти)
  const flagCanvas = document.createElement('canvas');
  flagCanvas.width = 256;
  flagCanvas.height = 256;
  const fctx = flagCanvas.getContext('2d')!;

  const bumpCanvas = document.createElement('canvas');
  bumpCanvas.width = 256;
  bumpCanvas.height = 256;
  const bctx = bumpCanvas.getContext('2d')!;

  fctx.fillStyle = '#4c5a70';
  fctx.fillRect(0, 0, 256, 256);
  bctx.fillStyle = '#202020';
  bctx.fillRect(0, 0, 256, 256);

  const rows = 8;
  const rowH = 256 / rows;
  for (let r = 0; r < rows; r++) {
    const cols = r % 2 === 0 ? 4 : 5;
    const offset = r % 2 === 0 ? 0 : 24;
    const colW = 256 / cols;
    for (let c = -1; c <= cols; c++) {
      const x = c * colW + offset;
      const y = r * rowH;
      const shade = 92 + Math.floor(rand() * 34);
      const blueTint = 16 + Math.floor(rand() * 14);
      fctx.fillStyle = `rgb(${shade}, ${shade + 8}, ${shade + blueTint})`;
      fctx.fillRect(x + 2, y + 2, colW - 4, rowH - 4);

      const bumpVal = 135 + Math.floor(rand() * 60);
      bctx.fillStyle = `rgb(${bumpVal}, ${bumpVal}, ${bumpVal})`;
      bctx.fillRect(x + 2, y + 2, colW - 4, rowH - 4);

      for (let i = 0; i < 10; i++) {
        const sx = x + 3 + rand() * (colW - 6);
        const sy = y + 3 + rand() * (rowH - 6);
        const sz = 1 + rand() * 2;
        fctx.fillStyle =
          rand() > 0.5 ? 'rgba(255,255,255,0.08)' : 'rgba(0,0,0,0.12)';
        fctx.fillRect(sx, sy, sz, sz);
      }
    }
  }

  const flagstoneAlbedo = new THREE.CanvasTexture(flagCanvas);
  flagstoneAlbedo.colorSpace = THREE.SRGBColorSpace;
  flagstoneAlbedo.wrapS = THREE.RepeatWrapping;
  flagstoneAlbedo.wrapT = THREE.RepeatWrapping;
  flagstoneAlbedo.repeat.set(24, 24);
  flagstoneAlbedo.anisotropy = maxAnisotropy;

  const flagstoneBump = new THREE.CanvasTexture(bumpCanvas);
  flagstoneBump.wrapS = THREE.RepeatWrapping;
  flagstoneBump.wrapT = THREE.RepeatWrapping;
  flagstoneBump.repeat.set(24, 24);
  flagstoneBump.anisotropy = maxAnisotropy;

  // 2. Central Summoning Dais Rune Texture
  const daisCanvas = document.createElement('canvas');
  daisCanvas.width = 512;
  daisCanvas.height = 512;
  const dctx = daisCanvas.getContext('2d')!;
  dctx.fillStyle = '#334155';
  dctx.fillRect(0, 0, 512, 512);

  dctx.save();
  dctx.translate(256, 256);

  // Outer carved stone ring
  dctx.strokeStyle = '#64748b';
  dctx.lineWidth = 8;
  dctx.beginPath();
  dctx.arc(0, 0, 230, 0, Math.PI * 2);
  dctx.stroke();

  // Glowing arcane teal rune ring
  dctx.strokeStyle = 'rgba(45, 212, 191, 0.88)';
  dctx.lineWidth = 4;
  dctx.beginPath();
  dctx.arc(0, 0, 206, 0, Math.PI * 2);
  dctx.stroke();

  dctx.beginPath();
  dctx.arc(0, 0, 154, 0, Math.PI * 2);
  dctx.stroke();

  // Geometric necromancy star + glyphs
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * Math.PI * 2;
    dctx.save();
    dctx.rotate(a);
    dctx.strokeStyle = 'rgba(94, 234, 212, 0.78)';
    dctx.lineWidth = 3;
    dctx.beginPath();
    dctx.moveTo(0, -162);
    dctx.lineTo(0, -198);
    dctx.moveTo(-8, -180);
    dctx.lineTo(8, -172);
    dctx.stroke();
    dctx.restore();
  }

  dctx.strokeStyle = 'rgba(245, 158, 11, 0.65)';
  dctx.lineWidth = 2.5;
  for (let k = 0; k < 2; k++) {
    dctx.beginPath();
    for (let i = 0; i <= 4; i++) {
      const a = (i / 4) * Math.PI * 2 + (k * Math.PI) / 4;
      const x = Math.cos(a) * 145;
      const y = Math.sin(a) * 145;
      if (i === 0) dctx.moveTo(x, y);
      else dctx.lineTo(x, y);
    }
    dctx.stroke();
  }
  dctx.restore();

  const daisRunes = new THREE.CanvasTexture(daisCanvas);
  daisRunes.colorSpace = THREE.SRGBColorSpace;
  daisRunes.anisotropy = maxAnisotropy;

  // 3. Weathered Pillar Stone Texture (светлый камень для контраста на алтаре)
  const pillarCanvas = document.createElement('canvas');
  pillarCanvas.width = 256;
  pillarCanvas.height = 256;
  const pctx = pillarCanvas.getContext('2d')!;
  pctx.fillStyle = '#aebcd0';
  pctx.fillRect(0, 0, 256, 256);
  for (let i = 0; i < 420; i++) {
    const x = rand() * 256;
    const y = rand() * 256;
    const w = 2 + rand() * 14;
    const h = 1 + rand() * 5;
    pctx.fillStyle =
      rand() > 0.45 ? 'rgba(255,255,255,0.12)' : 'rgba(15,23,42,0.16)';
    pctx.fillRect(x, y, w, h);
  }
  const pillarStone = new THREE.CanvasTexture(pillarCanvas);
  pillarStone.colorSpace = THREE.SRGBColorSpace;
  pillarStone.wrapS = THREE.RepeatWrapping;
  pillarStone.wrapT = THREE.RepeatWrapping;
  pillarStone.repeat.set(2, 3);
  pillarStone.anisotropy = maxAnisotropy;

  // 4. Soft Radial Contact Shadow
  const shadowCanvas = document.createElement('canvas');
  shadowCanvas.width = 128;
  shadowCanvas.height = 128;
  const sctx = shadowCanvas.getContext('2d')!;
  const grad = sctx.createRadialGradient(64, 64, 4, 64, 64, 60);
  grad.addColorStop(0, 'rgba(0, 0, 0, 0.72)');
  grad.addColorStop(0.55, 'rgba(0, 0, 0, 0.35)');
  grad.addColorStop(1, 'rgba(0, 0, 0, 0)');
  sctx.fillStyle = grad;
  sctx.fillRect(0, 0, 128, 128);
  const contactShadow = new THREE.CanvasTexture(shadowCanvas);

  return {
    flagstoneAlbedo,
    flagstoneBump,
    daisRunes,
    pillarStone,
    contactShadow,
    toonGradient,
    dispose: () => {
      flagstoneAlbedo.dispose();
      flagstoneBump.dispose();
      daisRunes.dispose();
      pillarStone.dispose();
      contactShadow.dispose();
      toonGradient.dispose();
    },
  };
}
