# WW1 Terrain Look-Dev Asset Provenance

All external texture and sky sources below are **CC0-1.0** (public domain
dedication). They were downloaded by `tools/ww1_art/fetch_terrain_textures.py`
from the official provider endpoints and packed into runtime atlases by
`tools/ww1_art/pack_terrain_atlases.gd`. Raw downloads are not committed;
`manifest.json` records every source URL, author, byte count and SHA-256.

## Material layers

| Layer | Role | Atlas cell | Source set | Provider | Author(s) | Licence | Source URL |
|---|---|---|---|---|---|---|---|
| `wet_mud` | hero | 0 | Wet churned mud | Poly Haven `brown_mud_03` | Rob Tuytel | CC0-1.0 | https://polyhaven.com/a/brown_mud_03 |
| `chalk_clay` | hero | 1 | Churned clay / wet earth wall | Poly Haven `excavated_soil_wall` | Amal Kumar | CC0-1.0 | https://polyhaven.com/a/excavated_soil_wall |
| `broken_earth` | hero | 2 | Broken earth / ejecta clods | ambientCG `Ground048` | ambientCG (Lennart Demes) | CC0-1.0 | https://ambientcg.com/view?id=Ground048 |
| `residual_grass` | hero | 3 | Residual dry grass / weeds | Poly Haven `grass_path_2` | Rob Tuytel | CC0-1.0 | https://polyhaven.com/a/grass_path_2 |
| `scorched_earth` | secondary | 0 | Scorched / burned earth | Poly Haven `burned_ground_01` | Rob Tuytel | CC0-1.0 | https://polyhaven.com/a/burned_ground_01 |
| `gravel_ballast` | secondary | 1 | Stony track / ballast | Poly Haven `stony_dirt_path` | eye-candy.xyz | CC0-1.0 | https://polyhaven.com/a/stony_dirt_path |
| `brick_rubble` | secondary | 2 | Plaster / brick rubble | Poly Haven `rubble` | Amal Kumar | CC0-1.0 | https://polyhaven.com/a/rubble |
| `clay_subsoil` | secondary | 3 | Ochre clay subsoil | Poly Haven `excavated_soil_wall` | Amal Kumar | CC0-1.0 | https://polyhaven.com/a/excavated_soil_wall |

## Sky / HDRI

- `sky_overcast_soil_2k.hdr` — Poly Haven `overcast_soil_puresky` (Jarod Guest, Sergej Majboroda), CC0-1.0, 2k Radiance HDR, https://polyhaven.com/a/overcast_soil_puresky.

## Generated outputs

| File | Bytes | SHA-256 |
|---|---:|---|
| `hero_albedo_rough.png` | 10357158 | `d385334304cb627b341174320889d2cba6479496417e679a89259d098ad0dca4` |
| `hero_normal_height_ao.png` | 11636052 | `33000985cdf78501ad30a01c852f8a28fca28e7d3731ffde81fb37948ae40717` |
| `sec_albedo_rough.png` | 10051746 | `3be45a7ce1f5b45bc0387fd933366bb66593469c7073815caeeabba14c505158` |
| `sky_overcast_soil_2k.hdr` | 4568000 | `5414e1ac0c35e451d28595b2a2cba05e2ca301fdeb755b0a469408443093dafc` |
| `terrain_patch_128m.apron.bin` | 139884 | `8bfc934994311f04e80e40a22e76dc7d631da79ac66d271b9949f0d17fb0b0de` |
| `terrain_patch_128m.fixtures.json` | 6163 | `dfe48ff50a261bf3b4b4fb0166236fab6d73835fb98fe88c4925d56381914169` |
| `terrain_patch_128m.height16.bin` | 132098 | `866bc86cdd157f839e2c3856ce1260c6a478fb577d3452878244d3a9b3a503e1` |
| `terrain_patch_128m.mesh.bin` | 4193788 | `52ab9aad905bf799b78f5d4c33ede9739ae92f7c07ceefff3d9e61f1a1a89a8d` |
| `terrain_patch_128m.meta.json` | 5539 | `a2349f193a06976f26befc7cd95a3555ec464bdc71d0c91f945cbec774c6945c` |
| `terrain_patch_128m.noise.bin` | 1048576 | `a2433fdf8bd4cae30a56581aa28fe69a1973d6cb4cb4710ed63ad1f1a11d623e` |
| `terrain_patch_128m.shadow.bin` | 1052772 | `091f8a53527d6cd0899214d0dfa5ab9250b5b423a06d7a65e0a6cf995fc4726e` |
| `terrain_patch_128m.splat_extra.bin` | 1048576 | `9c0077ac38902c0cb9ff674e7b5400bff9a6da79cae4dd49086aa2bd38a8f2d1` |
| `terrain_patch_128m.splat_hero.bin` | 1048576 | `45774ce06ad586d71ee940ca0ce7b40cc31981899ddc83dde0c4f752a970a534` |
| `terrain_patch_128m.strip.bin` | 309068 | `9f6a8ab88436d5da4e30aa73aa317268903c66b1c9c60f019c8237444f11e1b2` |
| `terrain_patch_128m.water.bin` | 105252 | `51779d3e1634e40c0731ed29ebe645fe53e58db6527da3aca0e4576a53ea517f` |

Packing notes: source sets are resized to a 992 px tileable core inside a
1024 px atlas cell with a 16 px wrapped border (prevents mip bleed across
cells); four cells form each 2048 px atlas. Art-direction pack grading
(per-layer linear RGB tint and desaturation recorded above) plus secondary
AO bake keep the palette grounded in overcast Somme mud/chalk tones; the
grading is deterministic in `terrain_sources.json`. Hero albedo stores
plus linear roughness in alpha. Hero normal stores OpenGL normal XY
(reconstructed Z in the shader), displacement height and AO. Secondary
albedo has AO multiplied in and roughness in alpha; no secondary normal
map is sampled by the 8-sample terrain shader.

No paid, cloud, CC-BY or unverified assets are used. Tools (Godot 4.8,
Blender 4.2) are development tools only.
