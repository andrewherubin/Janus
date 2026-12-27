# Provenance — Gewehr 98 (`gewehr_98`)

Status: Gate 1 look-dev hero candidate. Not integrated into gameplay code
or mission content yet. See `docs/lookdev/WEAPONS_LAB.md`.

## Authorship and licence

- Geometry, UV atlas, baked PBR maps, node/socket layout and manifest were
  generated in-house by the scripted Blender 4.2.9 LTS pipeline under
  `tools/ww1_art/` (original work, committed with the repository licence).
- The only external inputs are the CC0-1.0 ambientCG texture sources listed
  below. CC0 requires no attribution; credits are recorded for traceability.
  No paid, CC-BY, cloud or account-gated assets were used.
- Raw 2K JPG source downloads are cached outside the repository and are not
  committed; the committed runtime PNGs below are baked, packed and
  downsampled derivatives (albedo sRGB + OpenGL tangent normal + ORM).

## CC0 source maps

| Asset | Role | Licence | Source | 2K zip SHA-256 |
|---|---|---|---|---|
| ambientCG Wood067 | walnut stock base Color/Roughness | CC0-1.0 | https://ambientcg.com/view?id=Wood067 | `cace817abff41053c8a5781609baca1dcaec769148bccf47f4e2cb56613d7c96` |
| ambientCG Wood049 | worn beech/lighter wood variation | CC0-1.0 | https://ambientcg.com/view?id=Wood049 | `a9dd578788a1e05434d126f5cb66b15520f98f5108ac535790145905fc176c54` |
| ambientCG Metal032 | fine blued steel micro-surface | CC0-1.0 | https://ambientcg.com/view?id=Metal032 | `4b8884843c490963d5734be036c35639d064e7a817eb61145322f69c6c19895a` |
| ambientCG Metal046B | oxidised/aged steel base | CC0-1.0 | https://ambientcg.com/view?id=Metal046B | `b10bffa3d74ce925ee12b9425b077609a1775e1aeebdc2dab2a750c55b882521` |
| ambientCG Metal055A | scratched bare-steel wear edges | CC0-1.0 | https://ambientcg.com/view?id=Metal055A | `f3d4d3e7b5fbe47ee311f760b22d81fbd677a824f04c2c93a9d9aaa57fc4614f` |
| ambientCG Metal048A | brass fittings | CC0-1.0 | https://ambientcg.com/view?id=Metal048A | `9de59c0c606592aa8ae13f35bf298cd9ff24efa08f72852e499208139cead1ec` |
| ambientCG Leather030 | leather sling | CC0-1.0 | https://ambientcg.com/view?id=Leather030 | `4060fd715c5afac0ddebf4675f9e2fd02fd53592d00731fbe214f6367eeeafd6` |

## Generated files (measured)

| File | Kind | Resolution | Bytes | SHA-256 (prefix) |
|---|---|---:|---:|---|
| `gewehr_98_lod0.glb` | LOD0 GLB | - | 990,884 | `c7ffedce56f67f2e...` |
| `gewehr_98_lod1.glb` | LOD1 GLB | - | 405,656 | `8cae8991734e69eb...` |
| `gewehr_98_world.glb` | world GLB | - | 144,348 | `378fd7d0e26908b4...` |
| `textures/gewehr_98_lod0_albedo.png` | lod0 albedo | 2048x2048 | 2,665,374 | `c7bd26166c117dee...` |
| `textures/gewehr_98_lod0_normal.png` | lod0 normal | 2048x2048 | 2,981,510 | `6e18b7ee36cdf593...` |
| `textures/gewehr_98_lod0_orm.png` | lod0 orm | 2048x2048 | 2,682,769 | `906e2215e42e21f6...` |
| `textures/gewehr_98_lod1_albedo.png` | lod1 albedo | 1024x1024 | 791,272 | `14dcfb85584a16c5...` |
| `textures/gewehr_98_lod1_normal.png` | lod1 normal | 1024x1024 | 713,869 | `55502438c555ba74...` |
| `textures/gewehr_98_lod1_orm.png` | lod1 orm | 1024x1024 | 906,194 | `adcf54480ebf9f4d...` |
| `textures/gewehr_98_world_albedo.png` | world albedo | 512x512 | 248,537 | `bb5d9b9de3e00110...` |
| `textures/gewehr_98_world_normal.png` | world normal | 512x512 | 175,262 | `e4a2f6d4604122a5...` |
| `textures/gewehr_98_world_orm.png` | world orm | 512x512 | 288,065 | `712ab7996777ab0b...` |

## Dimensions and budgets

- Bounds (m, glTF Y-up): min [-0.0295, -0.1376, -0.914] max [0.0734, 0.04, 0.3523]
- LOD0: 29,928 tris, 1 material slot, 2048 px maps
- LOD1: 10,178 tris, 1 material slot, 1024 px maps
- World: 2,668 tris, 1 material slot, 512 px maps
- Node hierarchy and sockets: see `manifest.json`.

## Regeneration

1. `python tools/ww1_art/fetch_cc0_textures.py`
2. `blender --background --python tools/ww1_art/build_weapons.py -- --out game/assets/ww1/weapons --only gewehr_98`
3. `python tools/ww1_art/validate_assets.py`
