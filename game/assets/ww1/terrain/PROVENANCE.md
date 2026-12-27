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
| `chalk_clay` | hero | 1 | Chalk / limestone clay wall | ambientCG `Rock023` | ambientCG (Lennart Demes) | CC0-1.0 | https://ambientcg.com/view?id=Rock023 |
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
| `hero_albedo_rough.png` | 11193667 | `46b93c2c6c636c3833925871d0be35a619c4d7be28ab28c688bf93e8cb9b7f38` |
| `hero_albedo_rough.png.import` | 1084 | `66a3006d1c2de1b787dcbeefd92addf5f286ca96c1a26a28821cef08a872d332` |
| `hero_normal_height_ao.png` | 11143544 | `34a939fd9c4cc5f60023180efccb7eccff1504fdadd25bda8e847b46f95f9df2` |
| `hero_normal_height_ao.png.import` | 1095 | `79151e607c2f5096cc5424079d33fe8fb6e8fdbeb88f2764b243618d11a0a3dd` |
| `sec_albedo_rough.png` | 10051746 | `3be45a7ce1f5b45bc0387fd933366bb66593469c7073815caeeabba14c505158` |
| `sec_albedo_rough.png.import` | 1081 | `e8504806b7045b6b0d5c7929a02017c12f0e9809475a706660c04754b15952ed` |
| `sky_overcast_soil_2k.hdr` | 4568000 | `5414e1ac0c35e451d28595b2a2cba05e2ca301fdeb755b0a469408443093dafc` |
| `sky_overcast_soil_2k.hdr.import` | 1093 | `81bec5507835f9a000431d1f3640c95bb21de18e36063176e15cc8208fa62871` |
| `terrain_patch_128m.apron.bin` | 136204 | `af3dcb6785a151902537fb38c62c65f5df0444de046488dfd8c717cd84d17451` |
| `terrain_patch_128m.fixtures.json` | 6166 | `3d65ab84fb3bd67dc78f1b3478f78ce8f24812b79937d23a1d523b1c82a4679d` |
| `terrain_patch_128m.height16.bin` | 132098 | `9155641bdab417b9193b984fecb9a46269bee40250381338b32016b1cf83a55a` |
| `terrain_patch_128m.mesh.bin` | 4193788 | `7bc5686af5610efa49a7d84708bc185065e61c77755b3804c8436b21710bcefd` |
| `terrain_patch_128m.meta.json` | 4955 | `cae06c1b2df63efcdca5207a55dbc8e424681c22d4c6302d02759fc4b2ae51f7` |
| `terrain_patch_128m.noise.bin` | 262144 | `fc0df462c87f9d61ccc06d737ba6ced5dc72cd23554cdf1c0991ff0f5dcc2bda` |
| `terrain_patch_128m.shadow.bin` | 1052772 | `715a77db68356b2c0c1ce8876854f0cd8680f3b13b8b5e1ac143e1e6caea1f3c` |
| `terrain_patch_128m.splat_extra.bin` | 1048576 | `21f5da291f25a99c07ac77cad9dfba330793b8b793b629c4c5e2f22da706dac8` |
| `terrain_patch_128m.splat_hero.bin` | 1048576 | `6c8c437f8f532fcc273f65e3c3446a8f8945abf234ecbbfe6856662ca726b61b` |
| `terrain_patch_128m.strip.bin` | 309068 | `6d971d83da1e05e52a38dc34508e7f0f325d6b60e74e963d5703187633087b7e` |
| `terrain_patch_128m.water.bin` | 99636 | `aa5d5c4e714be0ea4bb98e929b5bd8ec1fb7f04a4ce23205f811923362420b82` |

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
