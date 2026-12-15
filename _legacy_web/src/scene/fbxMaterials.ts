import * as THREE from 'three';

type FbxMaterialProperties = THREE.Material & {
  color?: THREE.Color;
  map?: THREE.Texture | null;
  emissive?: THREE.Color;
  emissiveMap?: THREE.Texture | null;
  alphaMap?: THREE.Texture | null;
  aoMap?: THREE.Texture | null;
  aoMapIntensity?: number;
  flatShading?: boolean;
  wireframe?: boolean;
};

function getDiffuseColor(
  sourceColor: THREE.Color | undefined,
  fallbackColor: THREE.ColorRepresentation
): THREE.Color {
  const color = sourceColor?.clone() ?? new THREE.Color(0x000000);
  const brightness = color.r + color.g + color.b;
  if (!Number.isFinite(brightness) || brightness < 0.15) {
    return new THREE.Color(fallbackColor);
  }
  return color;
}

/** Create a lit Lambert material with an explicit fallback tint for black FBX materials. */
export function createFbxLambertMaterial(
  source: THREE.Material,
  _geometry?: THREE.BufferGeometry,
  fallbackColor: THREE.ColorRepresentation = 0xffffff
): THREE.MeshLambertMaterial {
  const input = source as FbxMaterialProperties;
  const map = input.map ?? null;
  const emissiveMap = input.emissiveMap ?? null;
  if (map) map.colorSpace = THREE.SRGBColorSpace;
  if (emissiveMap) emissiveMap.colorSpace = THREE.SRGBColorSpace;

  const color = map
    ? new THREE.Color(0xffffff)
    : getDiffuseColor(input.color, fallbackColor);
  const emissive = input.emissive?.clone() ?? new THREE.Color(0x000000);
  if (emissive.r + emissive.g + emissive.b < 0.025 && !emissiveMap) {
    emissive.copy(color).multiplyScalar(0.06);
  }

  return new THREE.MeshLambertMaterial({
    name: source.name,
    color,
    map,
    emissive,
    emissiveMap,
    emissiveIntensity: 0.15,
    alphaMap: input.alphaMap ?? null,
    aoMap: input.aoMap ?? null,
    aoMapIntensity: input.aoMapIntensity ?? 1,
    transparent: source.transparent,
    opacity: source.opacity,
    alphaTest: source.alphaTest,
    side: source.side,
    depthWrite: source.depthWrite,
    flatShading: input.flatShading ?? false,
    wireframe: input.wireframe ?? false,
    vertexColors: false,
  });
}

/** Replace Mesh and SkinnedMesh materials, including arrays of FBX sub-materials. */
export function normalizeFbxMeshMaterials(
  mesh: THREE.Mesh,
  fallbackColor: THREE.ColorRepresentation = 0xffffff
): void {
  mesh.geometry.deleteAttribute('color');

  const converted = new Map<THREE.Material, THREE.MeshLambertMaterial>();
  const convert = (source: THREE.Material): THREE.MeshLambertMaterial => {
    let result = converted.get(source);
    if (!result) {
      result = createFbxLambertMaterial(source, mesh.geometry, fallbackColor);
      result.vertexColors = false;
      converted.set(source, result);
    }
    return result;
  };

  mesh.material = Array.isArray(mesh.material)
    ? mesh.material.map(convert)
    : convert(mesh.material);

  if ((mesh as THREE.SkinnedMesh).isSkinnedMesh) {
    const assigned = Array.isArray(mesh.material) ? mesh.material : [mesh.material];
    console.debug(
      `[FBX] SkinnedMesh "${mesh.name}" now uses ${assigned.length} MeshLambertMaterial(s).`
    );
  }
}
