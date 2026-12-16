# Status dos 55 modelos do dono (lotes A01–A06) — 0.7.4a

Gerado por `lune run tools/assets/status_table.luau` (rode de novo depois da importação no Studio).

**Legenda.** *disponível*: o FBX original está no repositório, sem uso no jogo ainda. *preparado*: registrado em `src/shared/Assets/AssetRegistry.luau`, ligado ao mapa, aos itens e às prateleiras; aparece no jogo assim que o modelo importado estiver em `assets/roblox/OwnerAssets`. *importado*: o `.rbxm` com MeshParts enviadas existe; ainda precisa ser conferido no Studio. *integrado*: visto no jogo, no Studio. *bloqueado*: não dá para seguir sem uma decisão ou ação de alguém.

**Resumo.** 55 disponíveis, 55 preparados, 0 importados, 0 integrados. Nenhum modelo está bloqueado por código; **a importação em si está bloqueada no ambiente de nuvem** porque MeshParts precisam de ids de asset enviados pelo Studio ou pela chave Open Cloud do dono (veja `docs/ASSET_IMPORT.md`). Nenhum id foi inventado.

As contagens entre parênteses são quantos volumes de prateleira usam aquele grupo (pool). Coletáveis que também aparecem nas prateleiras são só decoração lá: sem prompt, sem ItemId, sem colisão, sem foco, criados no cliente. A quantidade de loot (24 slots no supermercado) e a economia não mudam.

Pré-visualização de todos os modelos (render Cycles dos FBX originais, frente para a câmera): [owner_models_contact_sheet.jpg](owner_models_contact_sheet.jpg).

| Modelo | Lote | Tipo | Onde aparece no jogo | Status |
|---|---|---|---|---|
| A01_01_CannedBeans | A01 | Coletável | item `canned_beans` (onde o item aparece no mundo + prévia no inventário); prateleiras: canned (75) | preparado |
| A01_02_WaterBottle | A01 | Coletável | item `water_bottle` (onde o item aparece no mundo + prévia no inventário); prateleiras: beverages (73), water (51) | preparado |
| A01_03_CannedSoup | A01 | Coletável | item `canned_soup` (onde o item aparece no mundo + prévia no inventário); prateleiras: canned (75), soup_dry (41) | preparado |
| A01_04_WaterGallon | A01 | Coletável | item `water_gallon` (onde o item aparece no mundo + prévia no inventário); prateleiras: water (51) | preparado |
| A01_05_CerealBox | A01 | Decoração | prateleiras: soup_dry (41), snacks (63) | preparado |
| A01_06_CannedMeat | A01 | Decoração | prateleiras: canned (75) | preparado |
| A01_07_Bread | A01 | Decoração | prateleiras: soup_dry (41), bakery (1) | preparado |
| A01_08_FoodRation | A01 | Coletável | item `emergency_ration` (onde o item aparece no mundo + prévia no inventário); prateleiras: pharmacy (15) | preparado |
| A02_01_Chocolate | A02 | Coletável | item `chocolate_bar` (onde o item aparece no mundo + prévia no inventário); prateleiras: snacks (63), checkout (6) | preparado |
| A02_02_Coffee | A02 | Coletável | item `coffee_tin` (onde o item aparece no mundo + prévia no inventário); prateleiras: snacks (63) | preparado |
| A02_03_SodaCan | A02 | Decoração | prateleiras: beverages (73), checkout (6) | preparado |
| A02_04_CandyBag | A02 | Coletável | item `candy_pack` (onde o item aparece no mundo + prévia no inventário); prateleiras: snacks (63), checkout (6) | preparado |
| A02_05_TeddyBear | A02 | Decoração | prateleiras: household (72), personal (8) | preparado |
| A02_06_Book | A02 | Decoração | prateleiras: household (72), personal (8) | preparado |
| A02_07_PlayingCards | A02 | Decoração | prateleiras: household (72), checkout (6), personal (8); suporte a animação: Hinges | preparado |
| A02_08_CassetteTape | A02 | Decoração | prateleiras: household (72), personal (8) | preparado |
| A03_01_Toolbox | A03 | Coletável | item `toolbox` (onde o item aparece no mundo + prévia no inventário); prateleiras: hardware (25); suporte a animação: Hinges | preparado |
| A03_02_Hammer | A03 | Coletável | item `hammer` (onde o item aparece no mundo + prévia no inventário); prateleiras: hardware (25) | preparado |
| A03_03_Screwdriver | A03 | Decoração | prateleiras: hardware (25) | preparado |
| A03_04_Wrench | A03 | Decoração | prateleiras: hardware (25) | preparado |
| A03_05_Crowbar | A03 | Decoração | prateleiras: hardware (25) | preparado |
| A03_06_WoodenPlank | A03 | Coletável | item `wood_planks` (onde o item aparece no mundo + prévia no inventário) | preparado |
| A03_07_NailsBox | A03 | Coletável | item `nails_box` (onde o item aparece no mundo + prévia no inventário); prateleiras: hardware (25); suporte a animação: Hinges | preparado |
| A03_08_DuctTape | A03 | Decoração | prateleiras: hardware (25), household (72) | preparado |
| A03_09_MetalScrap | A03 | Coletável | item `metal_scrap` (onde o item aparece no mundo + prévia no inventário) | preparado |
| A03_10_Rope | A03 | Decoração | prateleiras: hardware (25), household (72) | preparado |
| A04_01_BasicBackpack | A04 | Equipamento | prateleiras: equipment (8) | preparado |
| A04_02_AdvancedBackpack | A04 | Equipamento | prateleiras: equipment (8) | preparado |
| A04_03_Flashlight | A04 | Decoração | prateleiras: household (72) | preparado |
| A04_04_Lantern | A04 | Equipamento | prateleiras: equipment (8); suporte a animação: Hinges | preparado |
| A04_05_FirstAidKit | A04 | Decoração | prateleiras: pharmacy (15); suporte a animação: Hinges | preparado |
| A04_06_Battery | A04 | Decoração | prateleiras: household (72), pharmacy (15) | preparado |
| A04_07_WalkieTalkie | A04 | Decoração | prateleiras: household (72), equipment (8) | preparado |
| A04_08_SleepingBag | A04 | Equipamento | prateleiras: equipment (8) | preparado |
| A04_09_TravelerPack | A04 | Equipamento | prateleiras: equipment (8) | preparado |
| A04_10_MilitaryBackpack | A04 | Equipamento | prateleiras: equipment (8) | preparado |
| A04_11_GoldenBackpack | A04 | Equipamento | prateleiras: equipment (8) | preparado |
| A05_01_Sofa | A05 | Móvel | `prop_furniture_couch` (1 no mapa) | preparado |
| A05_02_DiningTable | A05 | Móvel | `prop_furniture_dining_table` (2 no mapa) | preparado |
| A05_03_WoodenChair | A05 | Móvel | `prop_furniture_chair` (11 no mapa) | preparado |
| A05_04_SingleBed | A05 | Móvel | `prop_furniture_bed` (3 no mapa) | preparado |
| A05_05_Bookshelf | A05 | Móvel | `prop_furniture_bookshelf` (1 no mapa) | preparado |
| A05_06_KitchenCabinet | A05 | Móvel | `prop_furniture_kitchen_counter` (2 no mapa); `prop_shelter_food_cabinet` (1 no mapa); suporte a animação: Hinges | preparado |
| A05_07_Refrigerator | A05 | Móvel | `prop_shelter_refrigerator` (1 no mapa); suporte a animação: Hinges | preparado |
| A05_08_Wardrobe | A05 | Móvel | `prop_furniture_wardrobe` (1 no mapa); suporte a animação: Hinges | preparado |
| A05_09_CoffeeTable | A05 | Móvel | `prop_furniture_coffee_table` (1 no mapa) | preparado |
| A05_10_FloorLamp | A05 | Móvel | `prop_furniture_floor_lamp` (1 no mapa) | preparado |
| A06_01_CRTTelevision | A06 | Eletrônico | `prop_electronics_crt_tv` (1 no mapa) | preparado |
| A06_02_AnalogRadio | A06 | Eletrônico | `prop_electronics_radio` (1 no mapa) | preparado |
| A06_03_VHSPlayer | A06 | Eletrônico | `prop_electronics_vhs_player` (1 no mapa); suporte a animação: Vcr | preparado |
| A06_04_VHSTape | A06 | Decoração | prateleiras: household (72), personal (8) | preparado |
| A06_05_LandlineTelephone | A06 | Eletrônico | `prop_electronics_telephone` (1 no mapa) | preparado |
| A06_06_WallClock | A06 | Eletrônico | `prop_electronics_wall_clock` (1 no mapa); suporte a animação: Clock | preparado |
| A06_07_SecurityCamera | A06 | Eletrônico | `prop_electronics_security_camera` (2 no mapa) | preparado |
| A06_08_EmergencySpeaker | A06 | Eletrônico | `prop_electronics_emergency_speaker` (1 no mapa) | preparado |

Itens do jogo sem modelo do dono (continuam com o placeholder): `baseball_bat`, `kitchen_knife`, `seed_packet`, `fresh_vegetables`, `collected_water`.
